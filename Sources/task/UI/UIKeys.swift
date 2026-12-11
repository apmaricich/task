import Foundation

// MARK: - Pure Keys (Slice 1)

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
}
// swiftlint:enable identifier_name

/// Parses a chunk of bytes read from stdin into a UIKey. Mirrors parsePickerKey.
///
/// Handles:
///   ESC [ A          -> .up     (3 bytes)
///   ESC [ B          -> .down   (3 bytes)
///   k / j            -> .up/.down
///   g / G            -> .top/.bottom
///   ?                -> .help
///   q / Q            -> .quit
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
    case 0x3F: return (.help, 1)    // '?'
    case 0x71, 0x51: return (.quit, 1) // 'q', 'Q'
    default: return (.other, 1)
    }
}

/// Reduces a key press against the model. Pure and total: any key is handled.
/// Mirrors reducePickerKey. Clamping after every move guarantees the
/// selection stays in [0, count) (or 0 when the list is empty).
///
/// Rules (count > 0):
///   .up     -> move to max(0, selection - 1)
///   .down   -> move to min(count - 1, selection + 1)
///   .top    -> 0
///   .bottom -> count - 1
///   .help   -> toggle the help overlay
///   .quit   -> quit
///   .escape -> close the help overlay
///   .other  -> ignore
///
/// When count == 0: .quit still quits, .help still toggles help, .escape still
/// closes help; everything else is ignored and the selection stays 0.
func reduceUIKey(_ key: UIKey, _ model: TaskUI, count: Int) -> TaskUI {
    var next = model

    switch key {
    case .up:
        next.selection = max(0, next.selection - 1)
    case .down:
        next.selection = min(count > 0 ? count - 1 : 0, next.selection + 1)
    case .top:
        next.selection = 0
    case .bottom:
        next.selection = count > 0 ? count - 1 : 0
    case .help:
        next.showHelp.toggle()
    case .quit:
        next.quit = true
    case .escape:
        next.showHelp = false
    case .other:
        break
    }

    // Clamp against the passed count, including when count == 0 (selection
    // stays 0). Done here with the explicit count rather than the model's
    // derived count so callers control the in-flight row count.
    if count <= 0 {
        next.selection = 0
    } else {
        next.selection = min(next.selection, count - 1)
    }
    return next
}
