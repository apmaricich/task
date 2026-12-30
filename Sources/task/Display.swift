import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Terminal Width Detection

func getTerminalWidth(override width: Int? = nil) -> Int {
    if width != nil && width! > 0 {
        return width!
    }
    #if canImport(Darwin) || canImport(Glibc)
    var size = winsize()
    if ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0 && size.ws_col > 0 {
        let terminalWidth = Int(size.ws_col)
        return terminalWidth > 80 ? 80 : terminalWidth
    }
    #endif
    return 80
}

// MARK: - Visible Width Helpers

/// Returns the number of visible characters in `text`, ignoring ANSI CSI escape
/// sequences (ESC [ ... final-byte 0x40-0x7E). Each remaining UnicodeScalar counts as 1.
func visibleWidth(_ text: String) -> Int {
    let scalars = Array(text.unicodeScalars)
    var width = 0
    var index = 0
    while index < scalars.count {
        if scalars[index].value == 0x1b {
            if index + 1 < scalars.count && scalars[index + 1].value == 0x5b {
                // Found an ESC [ — scan for the final byte (0x40-0x7E)
                var scannedIdx = index + 2
                while scannedIdx < scalars.count {
                    let byteValue = scalars[scannedIdx].value
                    if byteValue >= 0x40 && byteValue <= 0x7e { break }
                    scannedIdx += 1
                }
                if scannedIdx < scalars.count { scannedIdx += 1 }
                index = scannedIdx
                continue
            }
        }
        width += 1
        index += 1
    }
    return width
}

/// Splits `text` into (head, tail) such that head's visible width does not exceed
/// `maxWidth`. Prefers to break at the last visible space in the head (the space is
/// excluded from the head and stripped from the tail). Never splits inside an ANSI CSI
/// escape sequence. Escape sequences attached to the head are kept with the head.
func splitVisible(_ text: String, maxWidth: Int) -> (head: String, tail: String) {
    let scalars = Array(text.unicodeScalars)
    var width = 0
    var lastSpace: Int?
    var index = 0
    while index < scalars.count {
        if scalars[index].value == 0x1b && index + 1 < scalars.count && scalars[index + 1].value == 0x5b {
            var scannedIdx = index + 2
            while scannedIdx < scalars.count {
                let byteValue = scalars[scannedIdx].value
                if byteValue >= 0x40 && byteValue <= 0x7e { break }
                scannedIdx += 1
            }
            if scannedIdx < scalars.count { scannedIdx += 1 }
            index = scannedIdx
            continue
        }
        if width + 1 > maxWidth {
            // Would exceed the limit — cut at the last space (exclusive) or here
            var cut = lastSpace ?? index
            if cut == 0 { cut = 1 } // never produce an empty head (degenerate maxWidth)
            return (String(scalars[..<cut].map(Character.init)), String(scalars[cut...].map(Character.init)).trimmingCharacters(in: .whitespaces))
        }
        if scalars[index].value == 0x20 { // space
            lastSpace = index
        }
        width += 1
        index += 1
    }
    let cut = lastSpace ?? scalars.count
    return (String(scalars[..<cut].map(Character.init)), String(scalars[cut...].map(Character.init)).trimmingCharacters(in: .whitespaces))
}

// MARK: - Display Formatting

func printHeader(_ title: String, separatorSize: Int = 13) {
    print(title)
    print(String(repeating: "-", count: separatorSize))
}

func printAsciiTable(rows: [[String]], headers: [String]) {
    guard !rows.isEmpty && !headers.isEmpty else { return }

    // Calculate column widths
    var columnWidths = headers.map { visibleWidth($0) }
    for row in rows {
        for (index, cell) in row.enumerated() where index < columnWidths.count {
            columnWidths[index] = max(columnWidths[index], visibleWidth(cell))
        }
    }

    // Print header
    printTableBorder(columnWidths: columnWidths)
    printTableRow(headers, columnWidths: columnWidths, isHeader: true)
    printTableBorder(columnWidths: columnWidths)

    // Print rows
    for row in rows {
        printTableRow(row, columnWidths: columnWidths, isHeader: false)
    }

    // Print footer
    printTableBorder(columnWidths: columnWidths)
}

private func printTableBorder(columnWidths: [Int]) {
    let border = "+" + columnWidths.map { String(repeating: "-", count: $0 + 2) }.joined(separator: "+") + "+"
    print(border)
}

private func printTableRow(_ row: [String], columnWidths: [Int], isHeader: Bool) {
    var cells = row
    // Pad row with empty cells if necessary
    while cells.count < columnWidths.count {
        cells.append("")
    }

    let formatted = cells.enumerated().map { (index, cell) in
        let width = columnWidths[index]
        let padding = " ".padding(toLength: width - visibleWidth(cell), withPad: " ", startingAt: 0)
        return " \(cell)\(padding) "
    }

    print("|" + formatted.joined(separator: "|") + "|")
}

// MARK: - Task Detail Display

func displayTaskDetail(task: Task, maxWidth: Int? = nil) {
    let effectiveWidth = maxWidth ?? getTerminalWidth()
    let borderWidth = effectiveWidth - 2

    // Print top box
    print("+\(String(repeating: "-", count: borderWidth))+")

    // Determine completion status
    let status = task.completed ? "[x]" : "[ ]"

    // Format title line with ID right-aligned
    let titleText = "\(status) \(task.title)"
    let idText = "#\(task.id)"
    let contentLength = visibleWidth(titleText) + visibleWidth(idText) + 1  // +1 for space
    let padding = String(repeating: " ", count: max(0, borderWidth - 2 - contentLength))
    print("| \(titleText) \(padding)\(idText) |")

    // Print bottom box
    print("+\(String(repeating: "-", count: borderWidth))+")

    // Print tags
    if !task.tags.isEmpty {
        let cyan = "\u{1b}[38;5;73m"
        let reset = "\u{1b}[0m"
        print("  \(cyan)\(task.tags.joined(separator: " "))\(reset)")
    }

    // Print description with word wrapping
    if task.description.isEmpty {
        print("")
        print("  No description provided.")
    } else {
        print("")
        printWrappedText(task.description, maxWidth: borderWidth + 2, indent: "  ")
    }

    // Format and print dates
    let createdFormatted = formatDate(task.createdDate)
    let updatedFormatted = task.updatedDate != nil ? formatDate(task.updatedDate!) : "N/A"
    let completedFormatted = task.completedDate != nil ? formatDate(task.completedDate!) : "N/A"

    print("")
    print("  C: \(createdFormatted)")
    print("  U: \(updatedFormatted)")
    print("  D: \(completedFormatted)")
}

/// One shared, lazily-created DateFormatter per format string. DateFormatter construction is
/// measurably expensive; the CLI is effectively single-threaded, so a plain cache keyed by
/// format keeps every caller correct without re-allocating per call. The lock protects the
/// cache itself; formatters are never mutated after creation.
private final class SharedDateFormatters: @unchecked Sendable {
    private var formatters: [String: DateFormatter] = [:]
    private let lock = NSLock()

    func formatter(for format: String) -> DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        if let cached = formatters[format] { return cached }
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatters[format] = formatter
        return formatter
    }
}

private let sharedDateFormatterStore = SharedDateFormatters()

func sharedDateFormatter(format: String) -> DateFormatter {
    sharedDateFormatterStore.formatter(for: format)
}

func formatDate(_ timestamp: Double) -> String {
    let date = Date(timeIntervalSince1970: timestamp)
    return sharedDateFormatter(format: "MM/dd/yy h:mm a").string(from: date)
}

func printWrappedText(_ text: String, maxWidth: Int, indent: String) {
    let words = text.split(separator: " ", omittingEmptySubsequences: false)
    var line = ""

    for word in words {
        if line.isEmpty {
            line = word.description
        } else if visibleWidth(line) + 1 + visibleWidth(word.description) <= maxWidth - visibleWidth(indent) {
            line = line + " " + word.description
        } else {
            print(indent + line)
            line = word.description
        }
    }

    if !line.isEmpty {
        print(indent + line)
    }
}

// MARK: - List Display

struct TaskDisplayOptions {
    let sortField: String
    let displayLimit: Int
    let tagDisplayLimit: Int
    let pinTags: [String]
    let agentTags: [String]
    let showDescription: Bool
    let width: Int?
}

func formatTaskTags(tags: [String], tagDisplayLimit: Int) -> String {
    if tags.isEmpty { return "" }
    let cyan = "\u{1b}[38;5;73m"
    let reset = "\u{1b}[0m"
    var displayTags = tags
    if tagDisplayLimit > 0 && tags.count > tagDisplayLimit {
        displayTags = Array(tags.prefix(tagDisplayLimit))
        return " \(cyan)" + displayTags.joined(separator: " ") + " ...\(reset)"
    }
    return " \(cyan)" + displayTags.joined(separator: " ") + "\(reset)"
}

func displayTaskLine(task: Task, pinStr: String, agentStr: String, options: TaskDisplayOptions, width: Int? = nil) {
    let status = task.completed ? "[x]" : "[ ]"
    // Agent tags are already conveyed by the orange highlight and '>' indicator,
    // so they are omitted from the tag list; the limit applies to remaining tags.
    let visibleTags = task.tags.filter { !options.agentTags.contains($0) }
    let tagStr = formatTaskTags(tags: visibleTags, tagDisplayLimit: options.tagDisplayLimit)
    let terminalWidth = getTerminalWidth(override: width)

    let prefix = "  \(status) \(pinStr)#\(task.id) "
    var content = task.title

    // Apply orange highlight for agent tasks
    if !agentStr.isEmpty {
        let orange = "\u{1b}[38;5;208m"
        let green = "\u{1b}[32m"
        let reset = "\u{1b}[0m"
        let agentIndicator = "\(green)\(agentStr) "
        content = agentIndicator + orange + content + reset
    }

    if options.showDescription {
        content += "\(tagStr) - " + task.description
    } else {
        content += tagStr
    }

    // Calculate available width for content (visible width, ignoring ANSI codes)
    let contentWidth = terminalWidth - visibleWidth(prefix)
    let wrapIndent = "      "

    if visibleWidth(content) <= contentWidth {
        print(prefix + content)
    } else {
        // Wrap the content onto multiple lines
        printWrappedTaskContent(content, availableWidth: contentWidth, prefix: prefix, wrapIndent: wrapIndent, terminalWidth: terminalWidth)
    }
}

func printWrappedTaskContent(_ content: String, availableWidth: Int, prefix: String, wrapIndent: String, terminalWidth: Int) {
    let words = content.split(separator: " ", omittingEmptySubsequences: false)
    var line = ""
    let continuationWidth = terminalWidth - visibleWidth(wrapIndent)
    var isFirstLine = true

    for word in words {
        if line.isEmpty {
            line = word.description
        } else if visibleWidth(line) + 1 + visibleWidth(word.description) <= availableWidth {
            line = line + " " + word.description
        } else {
            if isFirstLine {
                print(prefix + line)
                isFirstLine = false
            } else {
                print(wrapIndent + line)
            }
            line = word.description
        }

        // Chop a word that is too long for its position. Width depends on the
        // current line: the first line uses the available width, later lines the
        // continuation width (wrapIndent is narrower than prefix).
        let chopWidth = isFirstLine ? availableWidth : continuationWidth
        var firstChunkPrinted = false
        while visibleWidth(line) > chopWidth {
            let (chunk, remainder) = splitVisible(line, maxWidth: chopWidth)
            line = remainder
            if isFirstLine && !firstChunkPrinted {
                // First line chunks print with the prefix, like a line print.
                // Once printed, the first line is "used": later fragments
                // print as continuation lines with wrapIndent.
                print(prefix + chunk)
                isFirstLine = false
                firstChunkPrinted = true
            } else {
                print(wrapIndent + chunk)
            }
        }
    }

    if !line.isEmpty {
        if isFirstLine {
            print(prefix + line)
        } else {
            print(wrapIndent + line)
        }
    }
}

func displayTasksSection(_ tasksToShow: [Task], showPin: Bool, options: TaskDisplayOptions, width: Int? = nil) {
    let red = "\u{1b}[38;5;167m"
    let reset = "\u{1b}[0m"
    let pinStr = showPin ? "\(red)*\(reset) " : ""

    if options.sortField == "completed" {
        let uncompleted = tasksToShow.filter { !$0.completed }
        let completed = tasksToShow.filter { $0.completed }

        var displayedUncompleted = uncompleted
        var displayedCompleted = completed
        if options.displayLimit > 0 {
            displayedUncompleted = Array(uncompleted.prefix(options.displayLimit))
            displayedCompleted = Array(completed.prefix(options.displayLimit))
        }

        for task in displayedUncompleted {
            let agentStr = task.tags.contains(where: { options.agentTags.contains($0) }) ? ">" : ""
            displayTaskLine(task: task, pinStr: pinStr, agentStr: agentStr, options: options, width: width)
        }
        if uncompleted.count > displayedUncompleted.count {
            print("  ...")
        }

        if !displayedUncompleted.isEmpty && !displayedCompleted.isEmpty {
            print("")
        }

        for task in displayedCompleted {
            let agentStr = task.tags.contains(where: { options.agentTags.contains($0) }) ? ">" : ""
            displayTaskLine(task: task, pinStr: pinStr, agentStr: agentStr, options: options, width: width)
        }
        if completed.count > displayedCompleted.count {
            print("  ...")
        }
    } else {
        var displayedTasks = tasksToShow
        if options.displayLimit > 0 {
            displayedTasks = Array(tasksToShow.prefix(options.displayLimit))
        }

        for task in displayedTasks {
            let agentStr = task.tags.contains(where: { options.agentTags.contains($0) }) ? ">" : ""
            displayTaskLine(task: task, pinStr: pinStr, agentStr: agentStr, options: options, width: width)
        }

        if options.displayLimit > 0 && tasksToShow.count > displayedTasks.count {
            print("  ...")
        }
    }
}

// MARK: - Reminder Display

func displayReminders(reminders: [Reminder]) {
    if reminders.isEmpty { return }

    print("")
    print("Reminders: (\(reminders.count))")
    print("--------------")
    for reminder in reminders {
        print("  • #\(reminder.id) \(reminder.text)")
    }
}

// MARK: - List Display

// MARK: - List Display

func displayTaskList(tasks: [Task], options: TaskDisplayOptions) {
    let width = options.width
    // Separate pinned tasks from the rest
    let pinnedTasks = tasks.filter { task in
        !options.pinTags.isEmpty && task.tags.contains(where: { options.pinTags.contains($0) })
    }
    let unpinnedTasks = tasks.filter { task in
        pinnedTasks.contains(where: { $0.id == task.id }) == false
    }

    if !pinnedTasks.isEmpty {
        displayTasksSection(pinnedTasks, showPin: true, options: options, width: width)
        print("")
    }

    if !unpinnedTasks.isEmpty {
        displayTasksSection(unpinnedTasks, showPin: false, options: options, width: width)
    }
}

// MARK: - Help Display

func showHelp() {
    print("Usage: task [COMMAND] [OPTIONS]")
    print("")
    print("Commands:")
    print("  init                    Initialize the task store")
    print("  list, ls                List all tasks")
    print("  list <ID>               Show details for a specific task")
    print("  add                     Add a new task")
    print("  track                   Track time spent (add and complete immediately)")
    print("  update <ID>             Update a task")
    print("  delete <ID>             Delete a task")
    print("  done [ID]               Toggle task completion status")
    print("  complete [ID]           Toggle task completion status")
    print("  pin <ID>                Pin or unpin a task")
    print("  ready <ID>              Remove a task from the backlog")
    print("  view <tag>              View tasks by tag")
    print("  tags                    List all tags and their usage counts")
    print("  stats                   Show task statistics")
    print("  progress [tag]          Monitor task progress (blocks until complete)")
    print("  tag <ID> <tag>          Add a tag to a task")
    print("  untag <ID> <tag>        Remove a tag from a task")
    print("  untag <tag>             Remove a tag from all tasks that have it")
    print("  work <ID>               Create or checkout the task's git branch")
    print("  merge <ID>              Merge the task's branch and complete the task")
    print("  doctor                  Validate tasks.json")
    print("  scan [path]             Print subdirectories with open non-backlog tasks")
    print("  config <key> <value>    Update configuration")
    print("  reminder add <text>       Add a reminder")
    print("  reminder delete <id>      Delete a reminder")
    print("")
    print("Options:")
    print("  --file, -f <path>       Path to tasks.json (default: ./tasks.json)")
    print("  --title, -t <title>     Task title")
    print("  --description, -d <desc> Task description")
    print("  --tag, -T <tag>         Tag (# prefix optional)")
    print("  --all, -a               Show all tasks (completed and backlog)")
    print("  --width, -W <chars>    Override terminal width (for plugins/CI)")
    print("  --help, -h              Show this help message")
    print("")
    print("Configuration Keys:")
    print("  sort                completed|title|description|id")
    print("  displayLimit        Max tasks to show (0 for all)")
    print("  tagDisplayLimit     Max tags to show per task (0 for all)")
    print("  pinTags             Tags that pin tasks to top (comma-separated)")
    print("  backlogTags         Tags that mark tasks as backlog (comma-separated)")
    print("  showBacklog         true|false - show backlog tasks in list")
    print("  showCompleted       true|false - show completed tasks in list")
}
