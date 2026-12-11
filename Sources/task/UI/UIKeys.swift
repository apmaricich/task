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
}
// swiftlint:enable identifier_name

/// What the host should do about the current selection. Pure and Equatable —
/// the pure core never touches the store; the host performs the mutation and
/// re-renders. Mirrors the picker's PickerAction shape.
enum UIIntent: Equatable {
    case none
    case toggleDone(taskId: Int)
    case togglePin(taskId: Int)
    case deleteTask(taskId: Int)
    case addTask(title: String)
    case quit
}

/// Parses a chunk of bytes read from stdin into a UIKey. Mirrors parsePickerKey.
///
/// Handles:
///   ESC [ A          -> .up     (3 bytes)
///   ESC [ B          -> .down   (3 bytes)
///   k / j            -> .up/.down
///   g / G            -> .top/.bottom
///   Space            -> .space
///   p                -> .pin
///   d                -> .delete
///   y / Y            -> .confirm
///   n / N / c / C    -> .cancel
///   ?                -> .help
///   q / Q            -> .quit
///   a                -> .add
///   ESC alone        -> .escape (1 byte)
///   anything else    -> .other (1 byte)
func parseUIKey(_ bytes: [UInt8]) -> (UIKey, Int) {
    guard let first = bytes.first else { return (.other, 0) }

    if first == 0x1B { // ESC
        if bytes.count >= 3 && bytes[1] == 0x5B { // ESC [ ...
            if bytes[2] == 0x41 { return (.up, 3) }     // 'A'
            if bytes[2] == 0x42 { return (.down, 3) }   // 'B'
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
    case 0x6E, 0x4E, 0x63, 0x43: return (.cancel, 1) // 'n', 'N', 'c', 'C'
    case 0x3F: return (.help, 1)    // '?'
    case 0x61: return (.add, 1)     // 'a'
    case 0x71, 0x51: return (.quit, 1) // 'q', 'Q'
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
///   .add                          -> open the inline title prompt (mode
///                                    .input, inputText cleared, help closed);
///                                    no selected task required
///   .delete                       -> enter confirm mode (no mutation yet)
///   .help                         -> toggle the help overlay
///   .quit                         -> quit
///   .escape                       -> close the help overlay
///   everything else               -> ignored
///
/// Confirm mode (after d):
///   .confirm                      -> delete the selected task; mode -> normal
///   .escape / .cancel              -> mode -> normal, no intent
///   .quit                         -> quit
///   .help / movement / anything   -> ignored (selection, help, mode untouched)
///
/// count == 0: .quit still quits, .help still toggles help, .escape still
/// closes help, .delete does nothing (no selected task); everything else is
/// ignored. In confirm mode with count == 0 (e.g. the list shrank while
/// confirming), .confirm falls back to cancel — there is nothing to delete.
func reduceUIKey(_ key: UIKey, _ model: TaskUI, count: Int) -> (TaskUI, UIIntent) {
    var next = model
    var intent: UIIntent = .none

    let selectedId: Int? = count > 0 && next.selection >= 0 && next.selection < next.rows.count
        ? next.rows[next.selection].task.id
        : nil

    switch next.mode {
    case .normal:
        (next, intent) = reduceNormalModeKey(key, next: next, count: count, selectedId: selectedId)
    case .confirm:
        (next, intent) = reduceConfirmModeKey(key, next: next, selectedId: selectedId)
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
    case .add:
        // Open the inline title prompt. Help overlay closes — entering input
        // must not draw it. Requires no selected task: adding is the point,
        // even with an empty list.
        next.mode = .input
        next.inputText = ""
        next.showHelp = false
    case .delete:
        if selectedId != nil { next.mode = .confirm }
    case .help:
        next.showHelp.toggle()
    case .quit:
        next.quit = true
        intent = .quit
    case .escape:
        next.showHelp = false
    case .confirm, .cancel:
        break // not meaningful in normal mode — ignore
    case .other:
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
