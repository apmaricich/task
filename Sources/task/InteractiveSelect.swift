import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Picker Model

/// A task plus no extra context — reused as the selection payload.
enum PickerOutcome {
    case selected(Task)
    case cancelled
    case noTasks
    case notTTY
}

// swiftlint:disable identifier_name
enum PickerKey {
    case up
    case down
    case enter
    case cancel
    case other
}
// swiftlint:enable identifier_name

enum PickerAction {
    case move(Int)
    case confirm
    case cancel
    case ignore
}

// MARK: - Pure Helpers

/// Returns the tasks the picker should show: tasks that `task list` would show
/// (respecting the backlog tags filter) that are still uncompleted.
///
/// Does NOT apply the showCompleted or displayLimit filters — the picker only
/// ever shows uncompleted tasks and shows all of them.
func pickerTasks(store: TaskStore) -> [Task] {
    let tasks = store.list()
    let backlogTags = store.getBacklogTags()
    let showBacklog = store.getShowBacklog()

    let nonBacklogTasks = tasks.filter { task in
        if backlogTags.isEmpty {
            return true
        }
        let hasBacklogTag = task.tags.contains(where: { backlogTags.contains($0) })
        return !hasBacklogTag || showBacklog
    }

    return nonBacklogTasks.filter { !$0.completed }
}

/// Reduces a key press to a picker action. Pure and total: any key is handled.
///
/// Rules (count > 0):
///   .up    -> move to max(0, currentIndex - 1)
///   .down  -> move to min(count - 1, currentIndex + 1)
///   .enter -> confirm
///   .cancel -> cancel
///   .other -> ignore
///
/// If count <= 0, any key other than .cancel maps to .ignore; .cancel -> .cancel.
func reducePickerKey(_ key: PickerKey, currentIndex: Int, count: Int) -> PickerAction {
    guard count > 0 else {
        return key == .cancel ? .cancel : .ignore
    }

    switch key {
    case .up:
        return .move(max(0, currentIndex - 1))
    case .down:
        return .move(min(count - 1, currentIndex + 1))
    case .enter:
        return .confirm
    case .cancel:
        return .cancel
    case .other:
        return .ignore
    }
}

/// Parses a chunk of bytes read from stdin into a PickerKey.
///
/// Returns the decoded key and how many bytes it consumed from the front of
/// the array. Handles:
///   ESC [ A          -> .up     (3 bytes)
///   ESC [ B          -> .down   (3 bytes)
///   k / j            -> .up/.down
///   CR / LF          -> .enter
///   ESC alone        -> .cancel
///   q / Q            -> .cancel
///   anything else    -> .other
func parsePickerKey(_ bytes: [UInt8]) -> (PickerKey, Int) {
    guard let first = bytes.first else { return (.other, 0) }

    if first == 0x1B { // ESC
        if bytes.count >= 3 && bytes[1] == 0x5B { // ESC [ ...
            if bytes[2] == 0x41 { return (.up, 3) }      // 'A'
            if bytes[2] == 0x42 { return (.down, 3) }    // 'B'
            return (.other, 3)
        }
        if bytes.count >= 2 { return (.other, 2) }
        return (.cancel, 1)
    }

    switch first {
    case 0x6B: return (.up, 1)     // 'k'
    case 0x6A: return (.down, 1)   // 'j'
    case 0x0D, 0x0A: return (.enter, 1)
    case 0x71, 0x51: return (.cancel, 1) // 'q', 'Q'
    default: return (.other, 1)
    }
}

/// Formats one picker row, truncated so it never exceeds `maxWidth` columns.
///
/// Prefers the form `#N  <title>  <tags>`; if that would wrap, drops tags so
/// the title stays readable; if the title alone still exceeds the budget,
/// truncates the title with a trailing ellipsis. Empty-width budgets yield "".
func pickerRowText(task: Task, maxWidth: Int) -> String {
    guard maxWidth > 0 else { return "" }

    let tags = task.tags.joined(separator: " ")
    let base = "#\(task.id)  \(task.title)"
    let withTags = tags.isEmpty ? base : "\(base)  \(tags)"

    if withTags.count <= maxWidth { return withTags }
    if base.count <= maxWidth { return base }

    // Title alone exceeds the budget: truncate it with a trailing ellipsis.
    let ellipsis = "\u{2026}"
    let keep = max(maxWidth - 1, 0)
    guard keep > 0 else { return ellipsis }
    return String(base.prefix(keep)) + ellipsis
}

/// Builds one rendered row per task, truncated to `maxRowWidth` columns.
private func buildPickerRows(tasks: [Task], maxRowWidth: Int) -> [String] {
    tasks.map { pickerRowText(task: $0, maxWidth: maxRowWidth) }
}

// MARK: - Interactive Picker

/// Reads one key from stdin. ESC sequences arrive as a small burst of bytes,
/// so after an ESC we wait briefly for the remainder of the sequence.
private func readPickerKey() -> PickerKey {
    var first = UInt8(0)
    if read(STDIN_FILENO, &first, 1) <= 0 { return .cancel }

    if first != 0x1B {
        return parsePickerKey([first]).0
    }

    var pfd = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    guard poll(&pfd, 1, 50) > 0 && (pfd.revents & Int16(POLLIN)) != 0 else {
        return .cancel // ESC alone
    }

    var bytes = [UInt8](repeating: 0, count: 2)
    var count = 0
    for _ in 0..<2 {
        var pfd2 = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        guard poll(&pfd2, 1, 0) > 0 && (pfd2.revents & Int16(POLLIN)) != 0 else { break }
        var byte = UInt8(0)
        if read(STDIN_FILENO, &byte, 1) != 1 { break }
        bytes[count] = byte
        count += 1
    }
    return parsePickerKey([0x1B] + Array(bytes[0..<count])).0
}

private func writeRaw(_ string: String) {
    FileHandle.standardOutput.write(Data(string.utf8))
}

/// Prompts the user to pick an uncompleted task by arrow keys.
///
/// Requires stdin to be a TTY; returns `.notTTY` otherwise. Restores the
/// terminal state on every exit path.
func selectTaskToComplete(store: TaskStore) -> PickerOutcome {
    guard isatty(STDIN_FILENO) == 1 else { return .notTTY }

    let tasks = pickerTasks(store: store)
    if tasks.isEmpty {
        print("No uncompleted tasks.")
        return .noTasks
    }

    var saved = termios()
    guard tcgetattr(STDIN_FILENO, &saved) == 0 else { return .notTTY }
    var raw = saved
    cfmakeraw(&raw)
    tcsetattr(STDIN_FILENO, TCSANOW, &raw)

    defer {
        tcsetattr(STDIN_FILENO, TCSANOW, &saved)
        writeRaw("\u{1b}[?25h")
    }

    var index = 0

    // Always reserve 2 columns for the "> " / "  " prefix before the row.
    let terminalWidth = getTerminalWidth()
    let rows = buildPickerRows(tasks: tasks, maxRowWidth: terminalWidth - 2)

    func draw() {
        for (rowIndex, row) in rows.enumerated() {
            let prefix = rowIndex == index ? "> " : "  "
            writeRaw("\r\u{1b}[2K\(prefix)\(row)\r\n")
        }
    }

    func redraw() {
        writeRaw("\u{1b}[\(rows.count)A")
        draw()
    }

    // Hide the cursor, then print the full list once. The defer above restores
    // the terminal and re-shows the cursor on every exit path.
    writeRaw("\u{1b}[?25l")
    draw()

    while true {
        let key = readPickerKey()
        let action = reducePickerKey(key, currentIndex: index, count: rows.count)

        switch action {
        case .move(let newIndex):
            if newIndex != index {
                index = newIndex
                redraw()
            }
        case .confirm:
            return .selected(tasks[index])
        case .cancel:
            writeRaw("\r\n")
            return .cancelled
        case .ignore:
            break
        }
    }
}
