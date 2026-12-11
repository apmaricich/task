import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - TUI Host (Slice 1)

/// The refresh cadence: re-read the store every ~5s to pick up changes from
/// other windows/CLIs (e.g. `task done 7` in another pane). list() is
/// lock-free, so this is cheap. (Design §6.)
let uiRefreshInterval: TimeInterval = 5.0

/// How long poll() waits for a key before the loop ticks.
let uiPollMilliseconds: Int = 50

private func writeUI(_ string: String) {
    FileHandle.standardOutput.write(Data(string.utf8))
    fflush(stdout)
}

private func writeUIStderr(_ message: String) {
    FileHandle.standardError.write(Data(message.utf8))
}

/// Queries the real pane size directly (TIOCGWINSZ) — never the CLI's 80-col
/// cap (Display.getTerminalWidth()).
private func realTerminalSize() -> (width: Int, height: Int) {
    var size = winsize()
    if ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0 && size.ws_col > 0 && size.ws_row > 0 {
        return (Int(size.ws_col), Int(size.ws_row))
    }
    return (80, 24)
}

/// Reads one key from stdin, or nil when no key arrives within the poll window.
/// ESC sequences arrive as a small burst, so after an ESC we poll briefly for
/// the remainder of the sequence.
private func readUIKey() -> UIKey? {
    var pointer = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    guard poll(&pointer, 1, Int32(uiPollMilliseconds)) > 0 && (pointer.revents & Int16(POLLIN)) != 0 else {
        return nil
    }

    var first = UInt8(0)
    guard read(STDIN_FILENO, &first, 1) == 1 else { return nil }

    if first != 0x1B {
        return parseUIKey([first]).0
    }

    var sequence = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    guard poll(&sequence, 1, Int32(uiPollMilliseconds)) > 0 && (sequence.revents & Int16(POLLIN)) != 0 else {
        return parseUIKey([0x1B]).0 // ESC alone
    }

    var bytes = [UInt8](repeating: 0, count: 2)
    var count = 0
    for _ in 0..<2 {
        var next = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        guard poll(&next, 1, Int32(0)) > 0 && (next.revents & Int16(POLLIN)) != 0 else { break }
        var byte = UInt8(0)
        guard read(STDIN_FILENO, &byte, 1) == 1 else { break }
        bytes[count] = byte
        count += 1
    }
    return parseUIKey([0x1B] + Array(bytes[0..<count])).0
}

private func initialTaskUI(store: TaskStore) -> TaskUI {
    TaskUI(
        tasks: store.list(),
        sortField: store.getSortField(),
        pinTags: store.getPinTags(),
        backlogTags: store.getBacklogTags(),
        showBacklog: store.getShowBacklog(),
        showCompleted: store.getShowCompleted()
    )
}

private func makeFrame(_ model: inout TaskUI) -> String {
    let (width, height) = realTerminalSize()
    let viewportRows = max(0, height - 3)
    model.ensureSelectionVisible(viewportRows: viewportRows)
    let headerCounts = computeListHeader(tasks: model.tasks, backlogTags: model.backlogTags, showBacklog: model.showBacklog)
    let pinCount = model.rows.filter { $0.pinned }.count
    return renderTaskFrame(model: model, headerCounts: headerCounts, pinCount: pinCount, width: width, height: height)
}

/// Runs the full-screen task list. Owns the raw-mode + alternate-screen
/// lifecycle: restores the terminal on every exit path via defer.
func runTaskUI(store: TaskStore) {
    guard isatty(STDIN_FILENO) == 1 else {
        writeUIStderr("Error: task ui requires a terminal (stdin is not a TTY)\n")
        exit(1)
    }

    var saved = termios()
    guard tcgetattr(STDIN_FILENO, &saved) == 0 else {
        writeUIStderr("Error: could not save terminal state\n")
        exit(1)
    }

    var raw = saved
    cfmakeraw(&raw)
    guard tcsetattr(STDIN_FILENO, TCSANOW, &raw) == 0 else {
        writeUIStderr("Error: could not enter raw mode\n")
        exit(1)
    }

    // Alternate screen + hide cursor. Restored on every exit path below.
    writeUI("\u{1b}[?1049h\u{1b}[?25l")

    defer {
        tcsetattr(STDIN_FILENO, TCSANOW, &saved)
        writeUI("\u{1b}[?25h\u{1b}[?1049l")
    }

    var model = initialTaskUI(store: store)
    var lastFrame = ""
    var lastRefresh = Date()

    func render(force: Bool = false) {
        let current = makeFrame(&model)
        if force || current != lastFrame {
            lastFrame = current
            writeUI("\u{1b}[H\u{1b}[2J\(current)")
        }
    }

    render(force: true)

    while !model.quit {
        if let key = readUIKey() {
            model = reduceUIKey(key, model, count: model.count)
        }

        if Date().timeIntervalSince(lastRefresh) >= uiRefreshInterval {
            model.refreshed(
                tasks: store.list(),
                sortField: store.getSortField(),
                pinTags: store.getPinTags(),
                backlogTags: store.getBacklogTags()
            )
            lastRefresh = Date()
        }

        render()
    }
}
