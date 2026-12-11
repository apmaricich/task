import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Model

/// The editable task fields exposed by the interactive edit session.
enum EditField: Equatable {
    case title
    case description

    /// The picker row label and the raw-value token used in temp file paths.
    var token: String {
        switch self {
        case .title: return "title"
        case .description: return "description"
        }
    }
}

/// The outcome of an interactive edit session.
enum EditResult: Equatable {
    /// The task was saved with the new value.
    case saved
    /// Normalized value equaled the old value; nothing was saved.
    case noChanges
    /// The user cancelled the picker or the session could not start.
    case cancelled
    /// A non-fatal failure occurred (details in the message). The caller prints
    /// "Error: <message>" and exits non-zero; no changes are saved.
    case error(String)
}

// MARK: - Pure Helpers

/// Returns the editor binary to use: $VISUAL → $EDITOR → "vim".
/// Empty or whitespace-only values are treated as unset.
func resolveEditorCommand() -> String {
    let env = ProcessInfo.processInfo.environment
    if let visual = env["VISUAL"], !visual.trimmingCharacters(in: .whitespaces).isEmpty {
        return visual.trimmingCharacters(in: .whitespaces)
    }
    if let editor = env["EDITOR"], !editor.trimmingCharacters(in: .whitespaces).isEmpty {
        return editor.trimmingCharacters(in: .whitespaces)
    }
    return "vim"
}

/// Resolves an editor command to an executable path.
///
/// If the command contains a slash it is treated as a path; otherwise it is
/// looked up in PATH. Returns nil when the binary cannot be found or is not
/// executable.
func resolveEditorPath(_ command: String) -> String? {
    if command.contains("/") {
        return FileManager.default.isExecutableFile(atPath: command) ? command : nil
    }
    let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
    for dir in path.split(separator: ":") {
        guard !dir.isEmpty else { continue }
        let candidate = (dir as NSString).appendingPathComponent(command)
        if FileManager.default.isExecutableFile(atPath: candidate) {
            return candidate
        }
    }
    return nil
}

/// Normalizes an editor-edited field value.
///
/// Always trims leading and trailing whitespace/newlines. For `title`, any
/// run of whitespace (including newlines) is joined with a single space, so
/// multi-line titles collapse onto one line. For `description`, internal
/// newlines are preserved.
func trimAndNormalizeFieldValue(_ text: String, forField field: EditField) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    switch field {
    case .title:
        return trimmed.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    case .description:
        // Preserve internal newlines; leading/trailing whitespace is already trimmed.
        return trimmed
    }
}

/// True when the normalized title is empty. Used to reject saves of an
/// effectively-blank title.
func isEmptyTitle(_ value: String) -> Bool {
    trimAndNormalizeFieldValue(value, forField: .title).isEmpty
}

/// Unique temp file path for a given task field, unique per invocation via PID.
func tempFilePath(forTaskId id: Int, field: EditField) -> String {
    let directory = NSTemporaryDirectory()
    let filename = "tasks-\(id)-\(field.token).\(ProcessInfo.processInfo.processIdentifier).edit"
    return (directory as NSString).appendingPathComponent(filename)
}

/// True when stdin is a TTY — the same gate the interactive pickers use.
func isInteractiveTTY() -> Bool {
    isatty(STDIN_FILENO) == 1
}

// MARK: - Editor Picker

/// Reads one key from stdin. ESC sequences arrive as a small burst of bytes,
/// so after an ESC we wait briefly for the remainder of the sequence.
/// (Mirrors the raw-mode discipline of the done picker.)
private func readEditorFieldKey() -> PickerKey {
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

private func writeEditorRaw(_ string: String) {
    FileHandle.standardOutput.write(Data(string.utf8))
}

/// Prompts the user to choose which field to edit.
///
/// Requires stdin to be a TTY; returns nil otherwise, on cancel, or when the
/// terminal state cannot be saved/restored. Restores the terminal on every
/// exit path.
func selectFieldToEdit() -> EditField? {
    guard isInteractiveTTY() else { return nil }

    let options = ["title", "description"]

    var saved = termios()
    guard tcgetattr(STDIN_FILENO, &saved) == 0 else { return nil }
    var raw = saved
    cfmakeraw(&raw)
    tcsetattr(STDIN_FILENO, TCSANOW, &raw)

    defer {
        tcsetattr(STDIN_FILENO, TCSANOW, &saved)
        writeEditorRaw("\u{1b}[?25h")
    }

    var index = 0

    func draw() {
        for (rowIndex, option) in options.enumerated() {
            let prefix = rowIndex == index ? "> " : "  "
            writeEditorRaw("\r\u{1b}[2K\(prefix)\(option)\r\n")
        }
    }

    func redraw() {
        writeEditorRaw("\u{1b}[\(options.count)A")
        draw()
    }

    // Hide the cursor, then print the full list once. The defer above restores
    // the terminal and re-shows the cursor on every exit path.
    writeEditorRaw("\u{1b}[?25l")
    draw()

    while true {
        let key = readEditorFieldKey()
        let action = reducePickerKey(key, currentIndex: index, count: options.count)

        switch action {
        case .move(let newIndex):
            if newIndex != index {
                index = newIndex
                redraw()
            }
        case .confirm:
            return options[index] == "title" ? .title : .description
        case .cancel:
            writeEditorRaw("\r\n")
            return nil
        case .ignore:
            break
        }
    }
}

// MARK: - Interactive Edit Session

/// Writes the current value of the chosen field to the temp file for the user to edit.
private func writeEditFile(_ filePath: String, value: String) throws {
    // Write exactly the current value, then a single trailing newline if the
    // value is missing one (an empty value stays an empty file).
    let textToWrite = value.isEmpty
        ? ""
        : (value.hasSuffix("\n") ? value : value + "\n")
    try textToWrite.write(toFile: filePath, atomically: true, encoding: .utf8)
}

/// The outcome of a single editor launch attempt.
enum EditorRunOutcome {
    /// The editor launched and exited with status 0.
    case success
    /// The editor binary could not be resolved/found.
    case notFound
    /// The editor could not be launched, or exited non-zero or was killed by a
    /// signal. The message is human-readable and is surfaced to the user as-is.
    case failed(String)
}

/// Spawns the editor subprocess inheriting stdin/stdout/stderr and waits for it.
///
/// Uses `posix_spawn` (Darwin C API) rather than Foundation `Process`: Foundation
/// `Process` puts the child in its own process group, which leaves interactive TUI
/// editors without the foreground terminal — vim silently renders nothing and hangs.
/// `posix_spawn` keeps the child in the current process group, so the editor owns
/// the foreground terminal (verified working on this machine).
///
/// The null `envp` argument means the child inherits this process's environment, so
/// the editor sees the user's ambient locale settings (UTF-8). Do NOT force a C
/// locale here — forcing LC_ALL=C makes vim fail to parse UTF-8 content in the
/// user's .vimrc (E1512).
///
/// `argv` is built as [editorPath, editorArgs..., filePath], with argv[0] the
/// resolved editor path. The strdup'd argv buffers are kept alive for the lifetime
/// of the child process and freed once `waitpid` returns.
func runEditor(editorCommand: String, filePath: String) -> EditorRunOutcome {
    let parts = editorCommand.split(separator: " ").map(String.init)
    guard let editorName = parts.first, !editorName.isEmpty else { return .notFound }
    guard let editorPath = resolveEditorPath(editorName) else { return .notFound }

    let editorArgs = Array(parts.dropFirst())

    // Build the C argv buffer: [editorPath, editorArgs..., filePath, nil].
    let argvStrings = [editorPath] + editorArgs + [filePath]
    var argv = argvStrings.map { strdup($0) }
    argv.append(nil)

    var pid: pid_t = 0
    var status: Int32 = 0

    let spawnResult = posix_spawn(&pid, editorPath, nil, nil, &argv, nil)
    guard spawnResult == 0 else {
        for argument in argv { free(argument) }
        let reason = String(cString: strerror(spawnResult))
        return .failed("could not launch editor '\(editorName)': \(reason)")
    }

    let waitResult = waitpid(pid, &status, 0)
    for argument in argv { free(argument) }

    guard waitResult == pid else {
        return .failed("could not reap editor '\(editorName)'")
    }

    // Darwin wait-status decoding (sys/wait.h). The WIFEXITED/WEXITSTATUS macros
    // are not importable into Swift, so decode them manually:
    //   _WSTATUS(x) = x & 127
    //   WIFEXITED  = (_WSTATUS == 0)
    //   WEXITSTATUS = (x >> 8) & 0xff   (under __DARWIN_UNIX03)
    //   WIFSIGNALED = (_WSTATUS != 0 && _WSTATUS != _WSTOPPED(0177))
    //   WTERMSIG   = _WSTATUS
    let wStatus = status & 0x7f
    if wStatus == 0 {
        // Exited normally; extract the exit code.
        let exitStatus = (status >> 8) & 0xff
        if exitStatus == 0 {
            return .success
        }
        return .failed("editor exited with status \(exitStatus)")
    } else if wStatus != 0x7f {
        // Killed by a signal (wStatus == the signal number).
        return .failed("editor killed by signal \(wStatus)")
    }
    // Stopped state is unexpected (we pass no WUNTRACED flag) — treat as failure.
    return .failed("editor stopped unexpectedly")
}

/// Runs the spawn/read-back/normalize/validate/save core of an edit session
/// for one field. This is the reusable seam behind both the CLI-side
/// `editTaskField` wrapper (which adds the inline field picker) and the
/// TUI host (which picks the field itself).
///
/// `runEditor` receives `(editorCommand, filePath)` exactly like `runEditor`;
/// the default is the real `posix_spawn` launcher. Callers that must avoid
/// launching a real editor (tests) inject a fake.
///
/// Always attempts to clean up the temp file. Never exits the process; all
/// error printing and exit codes are the caller's responsibility.
func runEditSession(
    store: TaskStore,
    task: Task,
    field: EditField,
    runEditor: (String, String) -> EditorRunOutcome = { runEditor(editorCommand: $0, filePath: $1) }
) -> EditResult {
    let filePath = tempFilePath(forTaskId: task.id, field: field)
    defer {
        try? FileManager.default.removeItem(atPath: filePath)
    }

    let oldValue = field == .title ? task.title : task.description

    do {
        try writeEditFile(filePath, value: oldValue)
    } catch {
        return .error("could not create temp file '\(filePath)'")
    }

    let editorCommand = resolveEditorCommand()
    let editorName = editorCommand.split(separator: " ").first.map(String.init) ?? editorCommand
    switch runEditor(editorCommand, filePath) {
    case .success:
        break // continue to read-back
    case .notFound:
        return .error("could not launch editor '\(editorName)'")
    case .failed(let message):
        return .error(message)
    }

    if !FileManager.default.fileExists(atPath: filePath) {
        return .error("edited file '\(filePath)' was not found after editor exit")
    }

    let edited: String
    do {
        edited = try String(contentsOfFile: filePath, encoding: .utf8)
    } catch {
        return .error("could not read edited file '\(filePath)'")
    }

    let normalized = trimAndNormalizeFieldValue(edited, forField: field)

    if field == .title && isEmptyTitle(edited) {
        return .error("title cannot be empty")
    }

    if normalized == oldValue {
        return .noChanges
    }

    // Save via the store with the chosen field only.
    let updated: Bool
    switch field {
    case .title:
        updated = store.update(id: task.id, title: normalized, description: nil)
    case .description:
        updated = store.update(id: task.id, title: nil, description: normalized)
    }
    if updated {
        return .saved
    }
    return .error("task #\(task.id) not found")
}

/// Runs the interactive edit session for a task: field picker → editor →
/// read-back → normalize → validate → save.
///
/// Returns the result of the session. Never exits the process; all error
/// printing and exit codes are the caller's responsibility. Always attempts
/// to clean up the temp file.
func editTaskField(store: TaskStore, task: Task) -> EditResult {
    guard let field = selectFieldToEdit() else { return .cancelled }
    return runEditSession(store: store, task: task, field: field)
}
