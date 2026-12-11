import Foundation

// MARK: - Pure Render Helpers (Slice 1)

// Same colors the CLI uses (Display.swift / main.swift).
let taskUIYellow = "\u{1b}[38;5;208m"
let taskUIGreen = "\u{1b}[38;5;119m"
let taskUIRed = "\u{1b}[38;5;167m"
let taskUIDim = "\u{1b}[2m"
let taskUIReset = "\u{1b}[0m"
let taskUIEllipsis = "\u{2026}"

/// Truncates a line to `maxWidth` visible columns, preferring to cut at the
/// last space and adding a trailing ellipsis. Never splits an ANSI escape.
func truncateLine(_ line: String, width: Int) -> String {
    guard width > 0 else { return "" }
    if visibleWidth(line) <= width { return line }
    let (head, _) = splitVisible(line, maxWidth: width - 1)
    return head + taskUIEllipsis
}

/// "Tasks: (uncompleted, completed) *<pin> b<hiddenBacklog>" — same shape and
/// colors as the CLI header (main.swift).
func uiHeaderCounts(uncompleted: Int, completed: Int, pinCount: Int, hiddenBacklog: Int) -> String {
    let base = "Tasks: (\(taskUIYellow)\(uncompleted)\(taskUIReset), \(taskUIGreen)\(completed)\(taskUIReset))"
    var suffix = ""
    if pinCount > 0 {
        suffix += " \(taskUIRed)*\(pinCount)\(taskUIReset)"
    }
    if hiddenBacklog > 0 {
        suffix += " \(taskUIRed)b\(hiddenBacklog)\(taskUIReset)"
    }
    return base + suffix
}

/// Builds the top header line: "task ui" at the left, counts at the right.
func uiHeaderLine(headerCounts: ListHeaderCounts, pinCount: Int, width: Int) -> String {
    let title = "task ui"
    let counts = uiHeaderCounts(
        uncompleted: headerCounts.uncompleted,
        completed: headerCounts.completed,
        pinCount: pinCount,
        hiddenBacklog: headerCounts.hiddenBacklog
    )
    let gap = max(1, width - visibleWidth(title) - visibleWidth(counts))
    return truncateLine(title + String(repeating: " ", count: gap) + counts, width: width)
}

/// The status bar at the bottom — key hints, reflecting whether the help
/// overlay is up.
func uiStatusBarLine(showHelp: Bool, width: Int) -> String {
    let hints = showHelp
        ? "Esc/? close   q quit"
        : "j/k move   g/G top/bottom   ? help   q quit"
    return truncateLine("\(taskUIDim)\(hints)\(taskUIReset)", width: width)
}

/// Friendly message when there is nothing to show.
func uiEmptyStateLine(model: TaskUI, width: Int) -> String {
    let message = model.tasks.isEmpty
        ? "No tasks yet."
        : "No visible tasks — everything is hidden (completed or backlog)."
    return truncateLine("\(taskUIDim)\(message)\(taskUIReset)", width: width)
}

/// One list row: `<green>></> [x]/[ ] <red>*</> #id  title <tags>`, truncated.
func uiRowLine(row: UIRow, selected: Bool, width: Int) -> String {
    guard width > 0 else { return "" }

    let task = row.task
    let status = task.completed ? "[x]" : "[ ]"
    let pinMarker = row.pinned ? "\(taskUIRed)*\(taskUIReset) " : ""
    let title = task.title
    let tagStr = formatTaskTags(tags: task.tags, tagDisplayLimit: 0)

    let prefix = selected ? "\(taskUIGreen)>\(taskUIReset) " : "  "
    let line = "\(prefix)\(status) \(pinMarker)#\(task.id)  \(title)\(tagStr)"
    return truncateLine(line, width: width)
}

/// A bordered box drawn on top of the frame in the middle rows.
func uiHelpOverlayLines(width: Int) -> [String] {
    let contents = [
        "Key help (slice 1)",
        "j/k, arrows   move selection",
        "g / G         first / last row",
        "?             toggle this help",
        "Esc           close this help",
        "q             quit",
        "",
        "Later slices: done / pin / delete (2),",
        "add (3), edit via $VISUAL (4),",
        "search / reminders (5), polish (6)"
    ]
    let innerWidth = contents.map { visibleWidth($0) }.max() ?? 0
    let boxWidth = min(max(innerWidth + 4, 16), max(width, 1))
    let leftPad = max(0, (width - boxWidth) / 2)

    let top = "+" + String(repeating: "-", count: boxWidth - 2) + "+"
    let bottom = top
    let body = contents.map { line in
        "| " + line + String(repeating: " ", count: max(0, innerWidth - visibleWidth(line))) + " |"
    }
    let left = String(repeating: " ", count: leftPad)
    return [left + top] + body.map { left + $0 } + [left + bottom]
}

/// Builds the full-screen frame: header, divider, the selected window of rows
/// (or the empty state), and a status bar — exactly `height` lines. When the
/// help overlay is open, the middle rows are replaced with a key-help box.
func renderTaskFrame(model: TaskUI, headerCounts: ListHeaderCounts, pinCount: Int, width: Int, height: Int) -> String {
    let lines: [String]

    if height < 3 || width < 4 {
        // Degenerate tiny pane — header + status bar only.
        let status = uiStatusBarLine(showHelp: model.showHelp, width: width)
        return "\(truncateLine("task ui", width: width))\r\n\(status)"
    }

    let header = uiHeaderLine(headerCounts: headerCounts, pinCount: pinCount, width: width)
    let separator = truncateLine(String(repeating: "-", count: width), width: width)
    let viewportRows = height - 3
    let status = uiStatusBarLine(showHelp: model.showHelp, width: width)

    var rows: [String]
    if model.rows.isEmpty {
        rows = [uiEmptyStateLine(model: model, width: width)]
    } else {
        let visible = model.visibleRows(viewportRows: viewportRows)
        rows = visible.enumerated().map { offset, row in
            let absoluteIndex = model.scrollOffset + offset
            return uiRowLine(row: row, selected: absoluteIndex == model.selection, width: width)
        }
    }
    // Pad to the full body height so the status bar lands on the last line.
    while rows.count < viewportRows {
        rows.append("")
    }
    if rows.count > viewportRows {
        rows = Array(rows.prefix(viewportRows))
    }

    lines = [header, separator] + rows + [status]

    var final = lines
    if model.showHelp {
        let overlay = uiHelpOverlayLines(width: width)
        let start = max(1, (height - overlay.count) / 2)
        for (lineIndex, line) in overlay.enumerated() {
            let row = start + lineIndex
            if row >= 2 && row < height {
                final[row] = truncateLine(line, width: width)
            }
        }
    }

    return final.joined(separator: "\r\n")
}
