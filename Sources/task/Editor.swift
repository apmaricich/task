import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Model

/// The editable task fields exposed by the interactive edit session.
enum EditField {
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
enum EditResult {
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

/// Spawns the editor subprocess inheriting stdin/stdout/stderr and waits for it.
/// Returns false only when the editor binary cannot be resolved/found; otherwise the
/// editor runs to completion or fails in its own right (vim is the user's responsibility).
private func runEditor(editorCommand: String, filePath: String) -> Bool {
    let parts = editorCommand.split(separator: " ").map(String.init)
    guard let editorName = parts.first, !editorName.isEmpty else { return false }
    guard let editorPath = resolveEditorPath(editorName) else { return false }

    let editorArgs = Array(parts.dropFirst())
    let process = Process()
    process.launchPath = editorPath
    process.arguments = editorArgs + [filePath]
    // vim spawned via Process hangs silently when the ambient locale env is set
    // (verified on this machine: LC_ALL=en_US.UTF-8 / LC_CTYPE / LANG cause zero
    // output; the C locale renders fine). Force the editor into the C locale.
    var editorEnv = ProcessInfo.processInfo.environment
    editorEnv["LC_ALL"] = "C"
    editorEnv["LC_CTYPE"] = "C"
    editorEnv["LANG"] = "C"
    process.environment = editorEnv
    process.launch()
    process.waitUntilExit()
    return true
}

/// Runs the interactive edit session for a task: field picker → editor →
/// read-back → normalize → validate → save.
///
/// Returns the result of the session. Never exits the process; all error
/// printing and exit codes are the caller's responsibility. Always attempts
/// to clean up the temp file.
func editTaskField(store: TaskStore, task: Task) -> EditResult {
    guard let field = selectFieldToEdit() else { return .cancelled }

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
    guard runEditor(editorCommand: editorCommand, filePath: filePath) else {
        return .error("could not launch editor '\(editorName)'")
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
