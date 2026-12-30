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
    let snapshot = store.snapshot()
    return TaskUI(
        tasks: snapshot.tasks,
        sortField: snapshot.sortField,
        pinTags: snapshot.pinTags,
        backlogTags: snapshot.backlogTags,
        agentTags: snapshot.agentTags,
        showBacklog: store.getShowBacklog(),
        showCompleted: store.getShowCompleted(),
        reminders: snapshot.reminders
    )
}

private func makeFrame(_ model: inout TaskUI) -> String {
    let (width, height) = realTerminalSize()
    // Derive once, up front: the viewport math, ensureSelectionVisible clamping
    // and the renderer all read this value instead of re-running the pipeline
    // per access.
    let preDerived = uiFrameDerived(model: model)
    let viewportRows = uiListViewportRows(model: model, width: width, height: height, derived: preDerived)
    let preSelection = model.selection
    model.ensureSelectionVisible(viewportRows: viewportRows, derived: preDerived)
    // ensureSelectionVisible may move the selection (clamp), so the render pass
    // must see the post-clamp selection — re-derive only when it actually did
    // (rows are unchanged; only selectedTask can go stale).
    let derived: UIFrameDerived = model.selection == preSelection ? preDerived : uiFrameDerived(model: model)
    let headerCounts = computeListHeader(tasks: model.tasks, backlogTags: model.backlogTags, showBacklog: model.showBacklog)
    return renderTaskFrame(model: model, headerCounts: headerCounts, pinCount: derived.pinCount, width: width, height: height, derived: derived)
}

/// Restores the ORIGINAL termios and leaves the alternate screen + shows the
/// cursor — the suspend half of the editor hand-off (design §7). The editor
/// must own the foreground terminal: the TUI yields it during the spawn.
private func suspendForEditor(saved: termios) {
    var savedCopy = saved
    tcsetattr(STDIN_FILENO, TCSANOW, &savedCopy)
    writeUI("\u{1b}[?25h\u{1b}[?1049l") // show cursor, leave the alt screen
}

/// Re-enters raw mode and the alternate screen with the cursor hidden — the
/// resume half of the editor hand-off. The editor has exited; the TUI redraws.
private func resumeAfterEditor(raw: termios) {
    var rawCopy = raw
    tcsetattr(STDIN_FILENO, TCSANOW, &rawCopy)
    writeUI("\u{1b}[?1049h\u{1b}[?25l") // re-enter the alt screen, hide cursor
}

/// Handles one key press: parse, reduce, and apply the intent. Returns the
/// force-redraw flag (true only after the editor hand-off) and whether a key
/// was handled this tick.
private func handleKey(
    _ model: inout TaskUI,
    store: TaskStore,
    suspendForEditor: () -> Void,
    resumeAfterEditor: () -> Void
) -> (forceRedraw: Bool, keyHandled: Bool) {
    if model.mode == .input {
        // Input mode: the key stream is parsed with the INPUT parser, so
        // 'q'/'Q'/'a' type as characters, Escape cancels (not "quit"), and
        // Enter submits. No navigation key fires.
        guard let key = readUIInputKey() else { return (false, false) }
        let (reduced, intent) = reduceUIInputKey(key, model)
        model = reduced
        let force = applyUIIntent(
            intent,
            store: store,
            model: &model,
            suspendForEditor: suspendForEditor,
            resumeAfterEditor: resumeAfterEditor
        )
        return (force, true)
    }
    guard let key = readUIKey() else { return (false, false) }
    let (reduced, intent) = reduceUIKey(key, model, count: model.count)
    model = reduced
    let force = applyUIIntent(
        intent,
        store: store,
        model: &model,
        suspendForEditor: suspendForEditor,
        resumeAfterEditor: resumeAfterEditor
    )
    return (force, true)
}

/// Drives the key/refresh/render cycle until quit. Owns the render/refresh
/// state; the caller owns the raw-mode + alternate-screen lifecycle and the
/// editor hand-off (suspend/resume are injected here).
private func runUIEventLoop(
    store: TaskStore,
    model: inout TaskUI,
    suspendForEditor: () -> Void,
    resumeAfterEditor: () -> Void
) {
    var lastFrame = ""
    var lastRefresh = Date()
    var lastSize = realTerminalSize()

    func render(force: Bool = false) {
        let current = makeFrame(&model)
        if force || current != lastFrame {
            lastFrame = current
            writeUI("\u{1b}[H\u{1b}[2J\(current)")
        }
    }

    render(force: true)

    while !model.quit {
        // Per-iteration autorelease pool: each 5-second refresh parses the
        // store into an NS-object graph (NSDictionary/NSArray/NSString) that
        // would otherwise accumulate forever — the loop has no drain of its own.
        autoreleasepool {
            let (forceRedraw, keyHandled) = handleKey(
                &model,
                store: store,
                suspendForEditor: suspendForEditor,
                resumeAfterEditor: resumeAfterEditor
            )

            var refreshed = false
            if Date().timeIntervalSince(lastRefresh) >= uiRefreshInterval {
                reloadFromStore(store: store, model: &model)
                lastRefresh = Date()
                refreshed = true
            }

            // Cheap TIOCGWINSZ check per tick — the only other source of frame
            // changes besides keys and the periodic refresh.
            let size = realTerminalSize()
            let sizeChanged = size.width != lastSize.width || size.height != lastSize.height
            lastSize = size

            // Skip the whole frame build when nothing changed this tick — the
            // frame is byte-identical to lastFrame, so neither makeFrame (dozens
            // of pipeline re-derivations) nor the write is needed. Returning
            // from the pool closure skips the rest of this tick, same as continue.
            guard forceRedraw || keyHandled || refreshed || sizeChanged else { return }

            // After an edit the alt screen has been discarded — a full frame
            // must be re-drawn even though the frame is byte-identical, or the
            // screen is left blank.
            render(force: forceRedraw)
        }
    }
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

    // The suspend/resume pair around the editor. The saved termios and the
    // raw copy stay here in runTaskUI; the hand-off is just two closures so
    // applyUIIntent can drive it without duplicating that state.
    runUIEventLoop(
        store: store,
        model: &model,
        suspendForEditor: { suspendForEditor(saved: saved) },
        resumeAfterEditor: { resumeAfterEditor(raw: raw) }
    )
}

/// Reloads the model from the store, keeping all in-memory state (visibility
/// overrides, search text, selection/scroll, overlay, mode). Used by the
/// post-mutation reload in applyUIIntent and directly for the periodic refresh
/// in the main loop.
private func reloadFromStore(store: TaskStore, model: inout TaskUI) {
    let snapshot = store.snapshot()
    model.refreshed(
        tasks: snapshot.tasks,
        sortField: snapshot.sortField,
        pinTags: snapshot.pinTags,
        backlogTags: snapshot.backlogTags,
        agentTags: snapshot.agentTags,
        reminders: snapshot.reminders
    )
}

/// Applies the intent the reducer returned: performs the store mutation (if
/// any) and reloads the model from the store. The pure core stays pure; this
/// is the only place intents touch the store.
///
/// Returns true when the frame must be force-redrawn — after a successful
/// `.editTask` the editor has left the alt screen, so the byte-compare redraw
/// skip would leave a blank frame.
@discardableResult
private func applyUIIntent(
    _ intent: UIIntent,
    store: TaskStore,
    model: inout TaskUI,
    suspendForEditor: () -> Void,
    resumeAfterEditor: () -> Void
) -> Bool {
    switch intent {
    case .none:
        return false
    case .quit:
        return false // model.quit is already set by the reducer — the loop exits
    case .toggleDone(let id):
        _ = store.done(id: id)
        reloadFromStore(store: store, model: &model)
        return false
    case .togglePin(let id):
        _ = store.pinTask(id: id)
        reloadFromStore(store: store, model: &model)
        return false
    case .toggleWorking(let id):
        _ = store.toggleAgentTag(id: id)
        reloadFromStore(store: store, model: &model)
        return false
    case .deleteTask(let id):
        _ = store.delete(id: id)
        reloadFromStore(store: store, model: &model)
        return false
    case .addTask(let title, let tags):
        // Description is intentionally empty — the optional description
        // prompt is deferred to a later slice (editable via the edit flow).
        let added = store.add(title: title, description: "", tags: tags)
        reloadFromStore(store: store, model: &model)
        // Select the newly added task when it is visible — it may be hidden
        // by visibility filters (backlog/completed), never crash then.
        if let index = model.rows.firstIndex(where: { $0.task.id == added.id }) {
            model.selection = index
        }
        return false
    case .editTask(let taskId, let field):
        // Re-read the task fresh — the list may have changed since the reducer
        // captured the id. A stale id must not crash the session; the error is
        // reported as a transient message instead of aborting.
        guard let task = store.getTask(id: taskId) else {
            model.transientMessage = "task #\(taskId) not found"
            return false
        }
        suspendForEditor()
        // If anything throws or exits between suspend and resume, the
        // deferred resume still runs — the terminal is put back exactly once.
        defer { resumeAfterEditor() }
        let outcome = runEditSession(store: store, task: task, field: field)
        switch outcome {
        case .saved:
            // Fresh data, same selection contract as every other mutation.
            reloadFromStore(store: store, model: &model)
        case .noChanges, .cancelled:
            break // nothing changed — nothing to reload
        case .error(let message):
            model.transientMessage = "Error: \(message)"
        }
        return true // the alt screen is discarded by the suspend — force a redraw
    }
}
