import Foundation

// MARK: - Pure Input (Slice 3)

/// One key press in single-line input mode. Plain enum (carries a payload,
/// mirrors PickerKey's style) rather than Int-indexed.
enum UIInputKey: Equatable {
    /// One decoded printable character (may be multi-byte UTF-8).
    case append(String)
    /// 0x7F or 0x08.
    case backspace
    /// CR (0x0D) or LF (0x0A).
    case enter
    /// ESC alone (1 byte).
    case cancel
    /// Everything else (arrow sequences, control bytes, corrupt UTF-8).
    case other
}

/// Pure: how many bytes a UTF-8 sequence has for a lead byte. Returns 0 for a
/// lead byte that can never start a valid sequence (0xC0/0xC1, 0xF5 and up,
/// ASCII, or any continuation byte).
func utf8SequenceLength(lead: UInt8) -> Int {
    switch lead {
    case 0xC2...0xDF: return 2
    case 0xE0...0xEF: return 3
    case 0xF0...0xF4: return 4
    default: return 0
    }
}

/// Parses a chunk of bytes read from stdin into a UIInputKey. Mirrors
/// parseUIKey. The host is responsible for handing us exactly the bytes that
/// form one key (a full UTF-8 sequence, a full ESC sequence) — the parser
/// never fabricates or splits a codepoint.
///
/// Returns the decoded key and how many bytes it consumed from the front of
/// the array. Handles:
///   ESC alone    -> .cancel (1 byte)
///   CR / LF      -> .enter  (1 byte)
///   0x7F / 0x08  -> .backspace (1 byte)
///   ESC [ letter -> .other  (3 bytes — arrow sequences are not input keys)
///   ESC + 1 byte -> .other  (2 bytes — partial sequence, corrupt)
///   lead >= 0xC0 -> the full UTF-8 sequence -> .append (consumed = length);
///                  corrupt/truncated -> .other (1 byte)
///   ASCII 0x20...0x7E -> .append (1 byte)
///   anything else -> .other (1 byte)
func parseUIInputKey(_ bytes: [UInt8]) -> (UIInputKey, Int) {
    guard let first = bytes.first else { return (.other, 0) }

    if first == 0x1B { // ESC
        if bytes.count >= 3 && bytes[1] == 0x5B { // ESC [ ...
            return (.other, 3) // arrow sequences: not input keys
        }
        if bytes.count >= 2 { return (.other, 2) }
        return (.cancel, 1)
    }

    switch first {
    case 0x0D, 0x0A: return (.enter, 1) // CR / LF
    case 0x7F, 0x08: return (.backspace, 1)
    default: break
    }

    if first >= 0xC0 {
        let length = utf8SequenceLength(lead: first)
        guard length > 0,
              bytes.count >= length,
              bytes[1..<length].allSatisfy({ $0 & 0xC0 == 0x80 }),
              let decoded = String(bytes: Array(bytes[0..<length]), encoding: .utf8),
              !decoded.isEmpty
        else {
            return (.other, 1) // corrupt/truncated — never split a codepoint
        }
        return (.append(decoded), length)
    }

    if first >= 0x20 && first <= 0x7E {
        if let char = String(bytes: [first], encoding: .utf8), !char.isEmpty {
            return (.append(char), 1)
        }
        return (.other, 1)
    }

    return (.other, 1)
}

/// Reduces a key press against the input-mode model. Pure and total: any key
/// is handled, and no task is ever created here — the `.addTask` intent is the
/// only channel, exactly like toggleDone/deleteTask.
///
/// Rules (the purpose of the input — .add, .addBacklog or .search — branches
/// everything):
/// .add purpose (slice 3 — unchanged):
///   .append(let ch) -> inputText += ch (intent .none)
///   .backspace      -> remove the last char (no-op when empty) (intent .none)
///   .enter          -> normalize with trimAndNormalizeFieldValue (.title):
///                       - empty -> stay in .input, inputText unchanged, .none
///                         (prompt stays open; the render shows the hint)
///                       - non-empty -> mode .normal, inputText "",
///                         intent .addTask(title: normalized)
///   .cancel         -> mode .normal, inputText "", .none
///   .other          -> everything unchanged, .none
/// .addBacklog purpose (task #136):
///   identical to .add — append/backspace/enter/cancel — except Enter emits
///   .addTask(title: normalized, tags: [first configured backlog tag]).
///   The only difference is the Enter intent; the prompt stays open on an
///   empty/whitespace title and cancel returns to normal with the input
///   cleared.
/// .search purpose (slice 5 — the filter is live):
///   .append(let ch) / .backspace -> inputText tracks the typed text AND
///                       searchText is synced to it on every keystroke, so
///                       the frame re-filters live (intent .none)
///   .enter          -> mode .normal, inputText "", searchText = the raw typed
///                       text (empty means no filter); the filter is already
///                       live — Enter only closes the prompt
///   .cancel         -> mode .normal, inputText "", searchText "" — the prompt
///                       evaporates and the full list comes back
///   .other          -> everything unchanged, .none
func reduceUIInputKey(_ key: UIInputKey, _ model: TaskUI) -> (TaskUI, UIIntent) {
    switch model.inputPurpose {
    case .search:
        return reduceSearchInputKey(key, model)
    case .add:
        return reduceAddInputKey(key, model)
    case .addBacklog:
        return reduceAddBacklogInputKey(key, model)
    }
}

/// Reduces a key press in search-purpose input mode (the live filter).
private func reduceSearchInputKey(_ key: UIInputKey, _ model: TaskUI) -> (TaskUI, UIIntent) {
    var next = model

    switch key {
    case .append(let character):
        next.inputText += character
        next.searchText = next.inputText
        return (next, .none)
    case .backspace:
        if !next.inputText.isEmpty {
            next.inputText.removeLast()
        }
        next.searchText = next.inputText
        return (next, .none)
    case .enter:
        // Enter only closes the prompt — the filter is ALREADY live. Keep
        // the raw typed text as the active filter (empty = no filter).
        next.searchText = next.inputText
        next.mode = .normal
        next.inputText = ""
        return (next, .none)
    case .cancel:
        // Cancel DROPS the filter: the prompt evaporates and the full list
        // comes back.
        next.mode = .normal
        next.inputText = ""
        next.searchText = ""
        return (next, .none)
    case .other:
        return (next, .none)
    }
}

/// Reduces a key press in add-purpose input mode (slice 3 — unchanged).
private func reduceAddInputKey(_ key: UIInputKey, _ model: TaskUI) -> (TaskUI, UIIntent) {
    reduceOneShotTitleInputKey(key, model, tags: [])
}

/// Reduces a key press in backlog-add-purpose input mode (task #136). Identical
/// to the add flow — the only difference is the Enter intent, which tags the
/// new task with the FIRST configured backlog tag (never more).
private func reduceAddBacklogInputKey(_ key: UIInputKey, _ model: TaskUI) -> (TaskUI, UIIntent) {
    let tags = model.backlogTags.first.map { [$0] } ?? []
    return reduceOneShotTitleInputKey(key, model, tags: tags)
}

/// Shared for the add and backlog-add purposes: a one-shot title prompt.
/// Append/backspace track the prompt; Enter normalizes and emits .addTask
/// with the given tags (staying in input mode on an empty title); cancel
/// returns to normal with the input cleared.
private func reduceOneShotTitleInputKey(_ key: UIInputKey, _ model: TaskUI, tags: [String]) -> (TaskUI, UIIntent) {
    var next = model

    switch key {
    case .append(let character):
        next.inputText += character
        return (next, .none)
    case .backspace:
        if !next.inputText.isEmpty {
            next.inputText.removeLast()
        }
        return (next, .none)
    case .enter:
        let normalized = trimAndNormalizeFieldValue(next.inputText, forField: .title)
        if normalized.isEmpty {
            // Title required — stay in input mode, prompt stays open.
            return (next, .none)
        }
        next.mode = .normal
        next.inputText = ""
        return (next, .addTask(title: normalized, tags: tags))
    case .cancel:
        next.mode = .normal
        next.inputText = ""
        return (next, .none)
    case .other:
        return (next, .none)
    }
}
