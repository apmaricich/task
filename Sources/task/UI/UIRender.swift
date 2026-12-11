import Foundation

// MARK: - Pure Render Helpers (Slice 1/2)

// Same colors the CLI uses (Display.swift / main.swift).
let taskUIYellow = "\u{1b}[38;5;208m"
let taskUIGreen = "\u{1b}[38;5;119m"
let taskUIRed = "\u{1b}[38;5;167m"
let taskUIDim = "\u{1b}[2m"
let taskUIReset = "\u{1b}[0m"
let taskUIEllipsis = "\u{2026}"
// The CLI's agent-tag highlight: green ">" indicator + orange title.
let uiAgentGreen = "\u{1b}[32m"
let uiAgentOrange = "\u{1b}[38;5;208m"

/// Wide-layout threshold (design §4): >= this width, the frame splits into a
/// list column on the left and a detail pane on the right.
let uiWideLayoutThreshold = 100

/// Gutter between the list column and the detail pane (design §4: 2 cols).
let uiGutterWidth = 2

/// The list column width in the wide layout (~44% of the pane, at least 40).
func uiListColumnWidth(totalWidth: Int) -> Int {
    max(40, Int(Double(totalWidth) * 0.44))
}

func isWideLayout(width: Int) -> Bool {
    width >= uiWideLayoutThreshold
}

/// Truncates a line to `maxWidth` visible columns, preferring to cut at the
/// last space and adding a trailing ellipsis. Never splits an ANSI escape.
func truncateLine(_ line: String, width: Int) -> String {
    guard width > 0 else { return "" }
    if visibleWidth(line) <= width { return line }
    let (head, _) = splitVisible(line, maxWidth: width - 1)
    return head + taskUIEllipsis
}

/// Pads `line` on the right with spaces so its visible width is exactly `width`.
func padRight(_ line: String, width: Int) -> String {
    let pad = width - visibleWidth(line)
    guard pad > 0 else { return line }
    return line + String(repeating: " ", count: pad)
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

/// The status bar at the bottom — hints for the current mode: the honest
/// hints for this slice (move / done / pin / delete / help / quit) in normal
/// mode, or the confirm prompt in confirm mode.
func uiStatusBarLine(model: TaskUI, width: Int) -> String {
    // A transient error line (e.g. a failed edit) replaces the status bar
    // hints, in normal mode and in confirm mode alike — red, truncated.
    if let message = model.transientMessage {
        return truncateLine("\(taskUIRed)\(message)\(taskUIReset)", width: width)
    }
    if model.mode == .confirm {
        if let task = model.selectedTask {
            let prompt = "Delete task #\(task.id)?  y confirm / Esc cancel"
            return truncateLine("\(taskUIRed)\(prompt)\(taskUIReset)", width: width)
        }
        return truncateLine("\(taskUIRed)Delete task?  y confirm / Esc cancel\(taskUIReset)", width: width)
    }
    let hints = model.showHelp
        ? "Esc/? close   q quit"
        : "j/k move   Enter edit   Space done   p pin   a add   d delete   ? help   q quit"
    return truncateLine("\(taskUIDim)\(hints)\(taskUIReset)", width: width)
}

/// The status-bar line drawn in the last row when the model is in the field
/// picker: the two selectable fields with a `> ` on the selected one, then the
/// `Enter choose   Esc cancel` hints. Truncates to `width` (never splitting an
/// ANSI escape). Does not depend on any selected task — safe with an empty
/// list (the reducer simply will not enter this mode then).
func uiFieldPickerLine(model: TaskUI, width: Int) -> String {
    let options = ["title", "description"]
    let selected = max(0, min(model.fieldPickerIndex, options.count - 1))
    let fields = options.enumerated().map { index, option in
        (index == selected ? "> " : "  ") + option
    }.joined(separator: "   ")
    let line = "Edit:  \(fields)   |   \(taskUIDim)Enter choose   Esc cancel\(taskUIReset)"
    return truncateLine(line, width: width)
}

/// The input line drawn in the last row of the frame when the model is in
/// input mode: "Title: " + the typed text + a dim cursor block + a dim,
/// left-aligned hints suffix. Truncates to `width` (never splitting an ANSI
/// escape). When the input text normalizes to empty, a red "(title required)"
/// hint replaces the empty prompt — honest feedback, no extra state.
func uiInputLine(model: TaskUI, width: Int) -> String {
    let hints = "\(taskUIDim)Enter save   Esc cancel\(taskUIReset)"
    let cursor = "\(taskUIDim)\u{258f}\(taskUIReset)"
    let normalized = trimAndNormalizeFieldValue(model.inputText, forField: .title)
    let line: String
    if normalized.isEmpty {
        let hint = "\(taskUIRed)(title required)\(taskUIReset)"
        line = "Title: \(hint) \(cursor)  \(hints)"
    } else {
        line = "Title: \(model.inputText)\(cursor)  \(hints)"
    }
    return truncateLine(line, width: width)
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

// MARK: - Detail Pane (Slice 2)

/// Word-wraps `text` into lines of at most `maxWidth` visible columns.
/// Mirrors the CLI's wrapping (split on words, never break inside a word —
/// an over-long word still overflows, same as the CLI).
func wrapDetailLines(_ text: String, maxWidth: Int) -> [String] {
    guard maxWidth > 0 else { return [] }
    let words = text.split(separator: " ", omittingEmptySubsequences: false).map { String($0) }
    var lines: [String] = []
    var current = ""
    for word in words {
        if current.isEmpty {
            current = word
        } else if visibleWidth(current) + 1 + visibleWidth(word) <= maxWidth {
            current = current + " " + word
        } else {
            lines.append(current)
            current = word
        }
    }
    if !current.isEmpty { lines.append(current) }
    return lines
}

/// The detail pane for one task, as lines (pure). Mirrors the CLI's
/// displayTaskDetail structure: title line (with status marker and the CLI's
/// orange agent-tag coloring), blank line, tags line, wrapped description
/// (or a placeholder when empty), blank line, then C/U/D date lines.
func uiDetailLines(task: Task, agentTags: [String], width: Int) -> [String] {
    guard width > 0 else { return [] }

    var lines: [String] = []
    let isAgent = !agentTags.isEmpty && task.tags.contains(where: { agentTags.contains($0) })

    // Title line: "#<id>  <title>" on the left, status marker right-aligned.
    let status = task.completed ? "[x]" : "[ ]"
    let titleContent = isAgent
        ? "\(uiAgentGreen)> \(uiAgentOrange)\(task.title)\(taskUIReset)"
        : task.title
    let left = "#\(task.id)  \(titleContent)"
    let leftWidth = width - visibleWidth(status) - 2
    let truncatedLeft = truncateLine(left, width: max(1, leftWidth))
    let gap = max(2, width - visibleWidth(truncatedLeft) - visibleWidth(status))
    lines.append(truncatedLeft + String(repeating: " ", count: gap) + status)

    lines.append("")

    if !task.tags.isEmpty {
        lines.append("Tags:" + formatTaskTags(tags: task.tags, tagDisplayLimit: 0))
    }

    let description = task.description.isEmpty ? "(no description)" : task.description
    let descriptionLines = wrapDetailLines(description, maxWidth: max(1, width - 2))
    for line in descriptionLines {
        let content = task.description.isEmpty
            ? "\(taskUIDim)\(line)\(taskUIReset)"
            : line
        lines.append("  " + content)
    }

    lines.append("")

    let created = formatDate(task.createdDate)
    let updated = task.updatedDate != nil ? formatDate(task.updatedDate!) : "N/A"
    let completed = task.completedDate != nil ? formatDate(task.completedDate!) : "N/A"
    lines.append("  C: \(created)")
    lines.append("  U: \(updated)")
    lines.append("  D: \(completed)")

    return lines
}

/// The detail lines for the current selection — empty when there is nothing
/// to show. The single source of truth used by both the scroll-window math
/// (the host) and the frame renderer, so the list window always matches what
/// is drawn.
func uiDetailBlock(model: TaskUI, width: Int) -> [String] {
    guard let task = model.selectedTask else { return [] }
    return uiDetailLines(task: task, agentTags: model.agentTags, width: width)
}

/// The number of list rows drawn: the pane body height in the wide layout,
/// or the body height minus the inline detail block (leaving at least one
/// list row) in the narrow layout. Both the host (scroll-window clamping)
/// and the renderer call this, so they can never disagree.
func uiListViewportRows(model: TaskUI, width: Int, height: Int) -> Int {
    guard height >= 3, width >= 4 else { return max(0, height - 3) }
    if isWideLayout(width: width) {
        return max(0, height - 3)
    }
    let detail = uiDetailBlock(model: model, width: width)
    let budget = max(0, height - 3 - 1) // leave at least one list row
    let detailCount = min(detail.count, budget)
    return max(1, height - 3 - detailCount)
}

/// A bordered box drawn on top of the frame in the middle rows.
func uiHelpOverlayLines(width: Int) -> [String] {
    let contents = [
        "Key help (slice 4)",
        "j/k, arrows   move selection",
        "g / G         first / last row",
        "Enter / e     edit the selected task",
        "Space         toggle done",
        "p             pin / unpin",
        "a             add: inline title prompt",
        "d             delete (inline confirm)",
        "?             toggle this help",
        "Esc           close this help",
        "q             quit",
        "",
        "Edit flow is live (Enter / e → field",
        "picker → temp file + $VISUAL).",
        "Later: search / reminders (5),",
        "polish (6)"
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

/// Builds the list-column lines for the current window (or the empty-state
/// line when there is nothing to show).
private func uiListLines(model: TaskUI, width: Int, viewportRows: Int) -> [String] {
    if model.rows.isEmpty {
        return [uiEmptyStateLine(model: model, width: width)]
    }
    return model.visibleRows(viewportRows: viewportRows).enumerated().map { offset, row in
        let absoluteIndex = model.scrollOffset + offset
        return uiRowLine(row: row, selected: absoluteIndex == model.selection, width: width)
    }
}

/// The body rows of the frame: the list column plus the detail pane, either
/// side-by-side (wide) or stacked (narrow).
private func renderBodyLines(model: TaskUI, width: Int, height: Int, viewportRows: Int) -> [String] {
    if isWideLayout(width: width) {
        let listWidth = uiListColumnWidth(totalWidth: width)
        let detailWidth = width - listWidth - uiGutterWidth
        let list = uiListLines(model: model, width: listWidth, viewportRows: viewportRows)
        let detail = uiDetailBlock(model: model, width: detailWidth)
        var lines: [String] = []
        for rowIndex in 0..<viewportRows {
            let left = padRight(rowIndex < list.count ? list[rowIndex] : "", width: listWidth)
            let right = rowIndex < detail.count ? padRight(detail[rowIndex], width: detailWidth) : ""
            lines.append(truncateLine(left + String(repeating: " ", count: uiGutterWidth) + right, width: width))
        }
        return lines
    }

    let detailAll = uiDetailBlock(model: model, width: width)
    let budget = max(0, height - 3 - 1) // at least one list row
    let detailLines = Array(detailAll.prefix(budget))
    let list = uiListLines(model: model, width: width, viewportRows: viewportRows)
    var lines: [String] = []
    for rowIndex in 0..<viewportRows {
        lines.append(rowIndex < list.count ? list[rowIndex] : "")
    }
    lines.append(contentsOf: detailLines)
    return lines
}

/// Picks the bottom status-bar line for the current mode: input line in
/// input mode, the field-picker line in the field picker, otherwise the status
/// bar (which itself honours the transient error line and the confirm prompt).
func uiStatusLine(model: TaskUI, width: Int) -> String {
    switch model.mode {
    case .input:
        return uiInputLine(model: model, width: width)
    case .fieldPicker:
        return uiFieldPickerLine(model: model, width: width)
    default:
        return uiStatusBarLine(model: model, width: width)
    }
}

/// Builds the full-screen frame: header, divider, the selected window of rows
/// with the detail pane (right column in wide layout, block below the list in
/// narrow), and a status bar — exactly `height` lines. When the help overlay
/// is open, the middle rows are replaced with a key-help box.
func renderTaskFrame(model: TaskUI, headerCounts: ListHeaderCounts, pinCount: Int, width: Int, height: Int) -> String {
    if height < 3 || width < 4 {
        // Degenerate tiny pane — header + status bar only.
        let status = uiStatusLine(model: model, width: width)
        return "\(truncateLine("task ui", width: width))\r\n\(status)"
    }

    let header = uiHeaderLine(headerCounts: headerCounts, pinCount: pinCount, width: width)
    let separator = truncateLine(String(repeating: "-", count: width), width: width)
    let status = uiStatusLine(model: model, width: width)
    let viewportRows = uiListViewportRows(model: model, width: width, height: height)
    let body = renderBodyLines(model: model, width: width, height: height, viewportRows: viewportRows)

    var final = [header, separator] + body
    final.append(status)

    // Pad or truncate to exactly `height` lines; the overlay replaces middle rows.
    while final.count < height {
        final.append("")
    }
    if final.count > height {
        final = Array(final.prefix(height))
    }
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
