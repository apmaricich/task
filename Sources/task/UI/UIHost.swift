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

/// Reads one key in input mode (UTF-8-aware). Mirrors readUIKey's raw-mode
/// discipline, but: multi-byte UTF-8 sequences are polled for their full
/// length (same poll pattern as ESC handling) before parsing, so a decoded
/// key is always a whole character — never a truncated sequence. ESC handling
/// is unchanged in shape: poll briefly for the remainder, else treat ESC alone.
private func readUIInputKey() -> UIInputKey? {
    var pointer = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    guard poll(&pointer, 1, Int32(uiPollMilliseconds)) > 0 && (pointer.revents & Int16(POLLIN)) != 0 else {
        return nil
    }

    var first = UInt8(0)
    guard read(STDIN_FILENO, &first, 1) == 1 else { return nil }

    if first == 0x1B { // ESC — same pattern as readUIKey
        var sequence = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        guard poll(&sequence, 1, Int32(uiPollMilliseconds)) > 0 && (sequence.revents & Int16(POLLIN)) != 0 else {
            return parseUIInputKey([0x1B]).0 // ESC alone
        }

        var bytes = [UInt8](repeating: 0, count: 3)
        var count = 0
        for _ in 0..<3 {
            var next = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            guard poll(&next, 1, Int32(0)) > 0 && (next.revents & Int16(POLLIN)) != 0 else { break }
            var byte = UInt8(0)
            guard read(STDIN_FILENO, &byte, 1) == 1 else { break }
            bytes[count] = byte
            count += 1
        }
        return parseUIInputKey([0x1B] + Array(bytes[0..<count])).0
    }

    if first >= 0xC0 {
        // Multi-byte UTF-8: poll briefly for the first continuation byte
        // (same pattern as ESC), then read the rest non-blockingly.
        let length = utf8SequenceLength(lead: first)
        var bytes = [first]
        var expect = 1
        while expect < length {
            var next = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            let timeout = expect == 1 ? Int32(uiPollMilliseconds) : Int32(0)
            guard poll(&next, 1, timeout) > 0 && (next.revents & Int16(POLLIN)) != 0 else { break }
            var byte = UInt8(0)
            guard read(STDIN_FILENO, &byte, 1) == 1 else { break }
            bytes.append(byte)
            expect += 1
        }
        return parseUIInputKey(bytes).0
    }

    return parseUIInputKey([first]).0
}

private func initialTaskUI(store: TaskStore) -> TaskUI {
    TaskUI(
        tasks: store.list(),
        sortField: store.getSortField(),
        pinTags: store.getPinTags(),
        backlogTags: store.getBacklogTags(),
        agentTags: store.getAgentTags(),
        showBacklog: store.getShowBacklog(),
        showCompleted: store.getShowCompleted()
    )
}

private func makeFrame(_ model: inout TaskUI) -> String {
    let (width, height) = realTerminalSize()
    let viewportRows = uiListViewportRows(model: model, width: width, height: height)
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
        if model.mode == .input {
            // Input mode: the key stream is parsed with the INPUT parser, so
            // 'q'/'Q'/'a' type as characters, Escape cancels (not "quit"), and
            // Enter submits. No navigation key fires.
            if let key = readUIInputKey() {
                let (reduced, intent) = reduceUIInputKey(key, model)
                model = reduced
                applyUIIntent(intent, store: store, model: &model)
            }
        } else if let key = readUIKey() {
            let (reduced, intent) = reduceUIKey(key, model, count: model.count)
            model = reduced
            applyUIIntent(intent, store: store, model: &model)
        }

        if Date().timeIntervalSince(lastRefresh) >= uiRefreshInterval {
            reloadFromStore(store: store, model: &model)
            lastRefresh = Date()
        }

        render()
    }
}

/// Reloads the model from the store, keeping all in-memory state (visibility
/// overrides, search text, selection/scroll, overlay, mode). Used by the
/// post-mutation reload in applyUIIntent and directly for the periodic refresh
/// in the main loop.
private func reloadFromStore(store: TaskStore, model: inout TaskUI) {
    model.refreshed(
        tasks: store.list(),
        sortField: store.getSortField(),
        pinTags: store.getPinTags(),
        backlogTags: store.getBacklogTags(),
        agentTags: store.getAgentTags()
    )
}

/// Applies the intent the reducer returned: performs the store mutation (if
/// any) and reloads the model from the store. The pure core stays pure; this
/// is the only place intents touch the store.
private func applyUIIntent(_ intent: UIIntent, store: TaskStore, model: inout TaskUI) {
    switch intent {
    case .none:
        return
    case .quit:
        return // model.quit is already set by the reducer — the loop exits
    case .toggleDone(let id):
        _ = store.done(id: id)
        reloadFromStore(store: store, model: &model)
    case .togglePin(let id):
        _ = store.pinTask(id: id)
        reloadFromStore(store: store, model: &model)
    case .deleteTask(let id):
        _ = store.delete(id: id)
        reloadFromStore(store: store, model: &model)
    case .addTask(let title):
        // Description is intentionally empty — the optional description
        // prompt is deferred to a later slice (editable via the edit flow).
        let added = store.add(title: title, description: "")
        reloadFromStore(store: store, model: &model)
        // Select the newly added task when it is visible — it may be hidden
        // by visibility filters (backlog/completed), never crash then.
        if let index = model.rows.firstIndex(where: { $0.task.id == added.id }) {
            model.selection = index
        }
    }
}
