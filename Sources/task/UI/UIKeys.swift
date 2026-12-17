import Foundation

// MARK: - Pure Keys (Slice 1/2)

// swiftlint:disable identifier_name
enum UIKey: Int, Equatable {
    case up = 0
    case down = 1
    case top = 2
    case bottom = 3
    case help = 4
    case quit = 5
    case escape = 6
    case other = 7
    case space = 8
    case pin = 9
    case delete = 10
    case confirm = 11
    case cancel = 12
    case add = 13
    case enter = 14
    case edit = 15
    // Slice 5 — search/filter + reminders + visibility toggles.
    case search = 16
    case reminders = 17
    case toggleBacklog = 18
    case toggleCompleted = 19
    case work = 20
    case left = 21
    case right = 22
    // Slice 6 — the backlog add prompt.
    case backlogAdd = 23
}
// swiftlint:enable identifier_name

/// What the host should do about the current selection. Pure and Equatable —
/// the pure core never touches the store; the host performs the mutation and
/// re-renders. Mirrors the picker's PickerAction shape.
enum UIIntent: Equatable {
    case none
    case toggleDone(taskId: Int)
    case togglePin(taskId: Int)
    case toggleWorking(taskId: Int)
    case deleteTask(taskId: Int)
    case addTask(title: String, tags: [String] = [])
    case editTask(taskId: Int, field: EditField)
    case quit
}

/// Parses a chunk of bytes read from stdin into a UIKey. Mirrors parsePickerKey.
///
/// Handles:
///   ESC [ A          -> .up     (3 bytes)
///   ESC [ B          -> .down   (3 bytes)
///   ESC [ D          -> .left   (3 bytes)
///   ESC [ C          -> .right  (3 bytes)
///   k / j            -> .up/.down
///   h / l            -> .left/.right
///   g / G            -> .top/.bottom
///   Space            -> .space
///   p                -> .pin
///   d                -> .delete
///   y / Y            -> .confirm
///   n / N / c        -> .cancel
///   (capital C is re-bound to .toggleCompleted — slice 5)
///   ?                -> .help
///   q / Q            -> .quit
///   a                -> .add
///   b                -> .backlogAdd
///   Enter (CR/LF)    -> .enter
///   e                 -> .edit
///   /                 -> .search
///   r                 -> .reminders
///   B                 -> .toggleBacklog
///   C                 -> .toggleCompleted
///   w                 -> .work
///   ESC alone        -> .escape (1 byte)
///   anything else    -> .other (1 byte)
func parseUIKey(_ bytes: [UInt8]) -> (UIKey, Int) {
    guard let first = bytes.first else { return (.other, 0) }

    if first == 0x1B { // ESC
        if bytes.count >= 3 && bytes[1] == 0x5B { // ESC [ ...
            if bytes[2] == 0x41 { return (.up, 3) }     // 'A'
            if bytes[2] == 0x42 { return (.down, 3) }   // 'B'
            if bytes[2] == 0x44 { return (.left, 3) }    // 'D'
            if bytes[2] == 0x43 { return (.right, 3) }   // 'C'
            return (.other, 3)
        }
        if bytes.count >= 2 { return (.other, 2) }
        return (.escape, 1)
    }

    switch first {
    case 0x6B: return (.up, 1)      // 'k'
    case 0x6A: return (.down, 1)    // 'j'
    case 0x67: return (.top, 1)     // 'g'
    case 0x47: return (.bottom, 1)  // 'G'
    case 0x20: return (.space, 1)   // ' '
    case 0x70: return (.pin, 1)     // 'p'
    case 0x64: return (.delete, 1)  // 'd'
    case 0x79, 0x59: return (.confirm, 1) // 'y', 'Y'
    case 0x6E, 0x4E, 0x63: return (.cancel, 1) // 'n', 'N', 'c'
    case 0x3F: return (.help, 1)    // '?'
    case 0x61: return (.add, 1)     // 'a'
    case 0x62: return (.backlogAdd, 1) // 'b'
    case 0x65: return (.edit, 1)    // 'e'
    case 0x2F: return (.search, 1)  // '/'
    case 0x72: return (.reminders, 1) // 'r'
    case 0x42: return (.toggleBacklog, 1) // 'B'
    case 0x43: return (.toggleCompleted, 1) // 'C'
    case 0x68: return (.left, 1)      // 'h'
    case 0x6C: return (.right, 1)     // 'l'
    case 0x77: return (.work, 1)      // 'w'
    case 0x71, 0x51: return (.quit, 1) // 'q', 'Q'
    case 0x0D, 0x0A: return (.enter, 1) // CR / LF
    default: return (.other, 1)
    }
}

/// Reduces a key press against the model. Pure and total: any key is handled.
/// Clamping after every move guarantees the selection stays in [0, count)
/// (or 0 when the list is empty).
///
/// Normal mode (count > 0):
///   .up / .down / .top / .bottom -> move selection (slice-1 behavior)
///   .space                        -> toggle done on the selected task
///   .pin                          -> toggle pin on the selected task — only
///                                    when pinTags are configured (otherwise
///                                    the store would print an error and the
///                                    host would silently swallow it)
///   .work                         -> toggle working/agent tag on the selected
///                                    task — only when agentTags are configured
///                                    (otherwise the key is ignored)
///   .add                          -> open the inline title prompt (mode
///                                    .input, inputPurpose .add, inputText
///                                    cleared, help closed); no selected task
///                                    required
///   .backlogAdd                   -> open the inline title prompt exactly like .add (mode
///                                    .input, inputPurpose .addBacklog, inputText cleared,
///                                    help closed); only when backlogTags are configured —
///                                    otherwise ignored entirely; no selected task required
///   .search                       -> open the inline search prompt (mode
///                                    .input, inputPurpose .search, inputText
///                                    = current searchText, help closed);
///                                    selection frozen, no selected task required
///   .reminders                    -> toggle the reminders panel (in-memory)
///   .toggleBacklog                -> toggle backlog visibility (in-memory)
///   .toggleCompleted              -> toggle completed visibility (in-memory)
///   .delete                       -> enter confirm mode (no mutation yet)
///   .edit / .enter                -> open the field picker (mode .fieldPicker,
///                                    fieldPickerIndex 0, help closed);
///                                    requires a selected task — ignored with an
///                                    empty list
///   .help                         -> toggle the help overlay
///   .quit                         -> quit
///   .escape                       -> close the help overlay; else clear the
///                                    active search filter; else nothing
///   everything else               -> ignored
///
/// Confirm mode (after d):
///   .confirm                      -> delete the selected task; mode -> normal
///   .escape / .cancel              -> mode -> normal, no intent
///   .quit                         -> quit
///   .help / movement / anything   -> ignored (selection, help, mode untouched)
///
/// Field-picker mode (after .edit / .enter):
///   .left / .right (h/l, left/right arrows) -> move fieldPickerIndex
///                                    within [0, 1] (clamped); j/k and
///                                    arrow up/down are ignored here
///   .enter                        -> emit .editTask(taskId: selected, field:
///                                    chosen); mode -> normal, index reset to 0.
///                                    With no selected task: cancel out.
///   .escape / .cancel             -> mode -> normal, index reset to 0
///   .quit                         -> quit
///   everything else               -> ignored (selection frozen, help untouched,
///                                    mode unchanged, intent .none)
///
/// count == 0: .quit still quits, .help still toggles help, .escape still
/// closes help, .delete does nothing (no selected task); everything else is
/// ignored. In confirm mode with count == 0 (e.g. the list shrank while
/// confirming), .confirm falls back to cancel — there is nothing to delete.
func reduceUIKey(_ key: UIKey, _ model: TaskUI, count: Int) -> (TaskUI, UIIntent) {
    var next = model
    // The transient error line is cleared on every key press — pure, no timers.
    next.transientMessage = nil
    var intent: UIIntent = .none

    let selectedId: Int? = count > 0 && next.selection >= 0 && next.selection < next.rows.count
        ? next.rows[next.selection].task.id
        : nil

    switch next.mode {
    case .normal:
        (next, intent) = reduceNormalModeKey(key, next: next, count: count, selectedId: selectedId)
    case .confirm:
        (next, intent) = reduceConfirmModeKey(key, next: next, selectedId: selectedId)
    case .fieldPicker:
        (next, intent) = reduceFieldPickerModeKey(key, next: next, selectedId: selectedId)
    case .input:
        // Unreachable by construction — the host routes .input mode to the
        // input parser (reduceUIInputKey). Kept total: ignore, unchanged.
        (next, intent) = (next, .none)
    }

    // Clamp against the passed count, including when count == 0 (selection
    // stays 0). Done here with the explicit count rather than the model's
    // derived count so callers control the in-flight row count. Confirm mode
    // intentionally skips the range clamp: the selection must not move while
    // confirming.
    if count <= 0 {
        next.selection = 0
    } else if next.mode == .normal {
        next.selection = min(next.selection, count - 1)
    }
    return (next, intent)
}

/// Handles the normal-mode in-memory cases: opening an inline prompt (add /
/// backlog-add / search — no selected task required, help closes, the
/// selection stays put), the reminders panel + visibility toggles (pure
/// in-memory flips — no intent), and Esc (help closes first, then an active
/// search filter is cleared, then nothing). Returns the possibly-mutated
/// model; the caller keeps the returned intent (`.none` for all of these).
private func reduceNormalInMemoryKey(_ key: UIKey, _ model: inout TaskUI) -> TaskUI {
    var next = model
    switch key {
    case .add:
        // Open the inline title prompt.
        next.mode = .input
        next.inputPurpose = .add
        next.inputText = ""
        next.showHelp = false
    case .backlogAdd:
        // Open the inline title prompt for a backlog task — same shape as
        // .add, but ONLY when backlogTags are configured (otherwise the key is
        // ignored, exactly like pin/work with no tags configured).
        guard !next.backlogTags.isEmpty else { return next }
        next.mode = .input
        next.inputPurpose = .addBacklog
        next.inputText = ""
        next.showHelp = false
    case .search:
        // Open the inline search prompt. inputText starts from the CURRENT
        // filter (re-editing keeps the typed text); the input reducer syncs
        // searchText on every keystroke, so the filter stays live.
        next.mode = .input
        next.inputPurpose = .search
        next.inputText = next.searchText
        next.showHelp = false
    case .reminders:
        next.showReminders.toggle()
    case .toggleBacklog:
        next.showBacklog.toggle()
    case .toggleCompleted:
        next.showCompleted.toggle()
    case .escape:
        // Help closes first — it is the overlay that owns the screen. Then an
        // active search filter is cleared (Esc is the filter's off switch).
        // Neither → unchanged.
        if next.showHelp {
            next.showHelp = false
        } else if !next.searchText.isEmpty {
            next.searchText = ""
        }
    default:
        break
    }
    return next
}

/// Reduces a key in normal mode (no confirm pending).
private func reduceNormalModeKey(
    _ key: UIKey, next: TaskUI, count: Int, selectedId: Int?
) -> (TaskUI, UIIntent) {
    var next = next
    var intent: UIIntent = .none

    switch key {
    case .up:
        next.selection = max(0, next.selection - 1)
    case .down:
        next.selection = min(count > 0 ? count - 1 : 0, next.selection + 1)
    case .top:
        next.selection = 0
    case .bottom:
        next.selection = count > 0 ? count - 1 : 0
    case .space:
        if let id = selectedId { intent = .toggleDone(taskId: id) }
    case .pin:
        if let id = selectedId, !next.pinTags.isEmpty { intent = .togglePin(taskId: id) }
    case .work:
        if let id = selectedId, !next.agentTags.isEmpty { intent = .toggleWorking(taskId: id) }
    case .add, .backlogAdd, .search, .reminders, .toggleBacklog, .toggleCompleted, .escape:
        // The in-memory cases (prompt opening + panel/visibility toggles +
        // Esc) — see reduceNormalInMemoryKey.
        next = reduceNormalInMemoryKey(key, &next)
        return (next, intent)
    case .enter, .edit:
        // Open the field picker (title / description). Help overlay closes —
        // entering the picker must not draw it. Requires a selected task:
        // with an empty list the key is ignored.
        if selectedId != nil {
            next.mode = .fieldPicker
            next.fieldPickerIndex = 0
            next.showHelp = false
        }
    case .delete:
        if selectedId != nil { next.mode = .confirm }
    case .help:
        next.showHelp.toggle()
    case .quit:
        next.quit = true
        intent = .quit
    case .confirm, .cancel:
        break // not meaningful in normal mode — ignore
    default:
        // .other, .left, .right — ignored in normal mode.
        break
    }
    return (next, intent)
}

/// The two editable fields in picker order — title = index 0, description = 1.
let fieldPickerFields: [EditField] = [.title, .description]

/// Reduces a key in field-picker mode (edit flow pending). The selection is
/// frozen for the rest of the picker; the only thing that moves is the picker
/// index (left/right). Confirming closes the picker and emits the editTask intent;
/// cancel closes it silently; anything else is ignored.
private func reduceFieldPickerModeKey(
    _ key: UIKey, next: TaskUI, selectedId: Int?
) -> (TaskUI, UIIntent) {
    var next = next
    var intent: UIIntent = .none

    switch key {
    case .left:
        next.fieldPickerIndex = max(0, next.fieldPickerIndex - 1)
    case .right:
        next.fieldPickerIndex = min(fieldPickerFields.count - 1, next.fieldPickerIndex + 1)
    case .enter:
        // Confirm → edit intent for the selected field. If the list shrank
        // while the picker was open (no selected task), cancel out instead.
        if let id = selectedId {
            let field = fieldPickerFields[min(next.fieldPickerIndex, fieldPickerFields.count - 1)]
            next.mode = .normal
            next.fieldPickerIndex = 0
            intent = .editTask(taskId: id, field: field)
        } else {
            next.mode = .normal
            next.fieldPickerIndex = 0
        }
    case .escape, .cancel:
        next.mode = .normal
        next.fieldPickerIndex = 0
    case .quit:
        next.quit = true
        intent = .quit
    default:
        break
    }
    return (next, intent)
}

/// Reduces a key in confirm mode (delete pending). Anything that is not
/// .confirm / .escape / .cancel / .quit is ignored — the selection and the
/// help overlay stay put while confirming.
private func reduceConfirmModeKey(
    _ key: UIKey, next: TaskUI, selectedId: Int?
) -> (TaskUI, UIIntent) {
    var next = next
    var intent: UIIntent = .none

    switch key {
    case .confirm:
        if let id = selectedId {
            next.mode = .normal
            intent = .deleteTask(taskId: id)
        } else {
            // Nothing to delete — cancel out of confirm mode.
            next.mode = .normal
        }
    case .escape, .cancel:
        next.mode = .normal
    case .quit:
        next.quit = true
        intent = .quit
    default:
        break
    }
    return (next, intent)
}
