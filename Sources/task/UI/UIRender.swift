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
/// When a search filter is active, a dim `filter: <query>` suffix is appended
/// after the counts (the whole right-aligned block) — truncated, never split
/// at an ANSI escape. Empty query → no suffix (byte-identical to the
/// no-search behavior).
func uiHeaderLine(headerCounts: ListHeaderCounts, pinCount: Int, width: Int, searchText: String = "") -> String {
    let title = "task ui"
    var counts = uiHeaderCounts(
        uncompleted: headerCounts.uncompleted,
        completed: headerCounts.completed,
        pinCount: pinCount,
        hiddenBacklog: headerCounts.hiddenBacklog
    )
    if !searchText.isEmpty {
        counts += "  \(taskUIDim)filter: \(searchText)\(taskUIReset)"
    }
    let gap = max(1, width - visibleWidth(title) - visibleWidth(counts))
    return truncateLine(title + String(repeating: " ", count: gap) + counts, width: width)
}

/// Width threshold between the full and compact hint sets. At or above this
/// width the status bar shows every key with its verb (the ~142-col string);
/// below it the status bar shows the compact set instead, so the tail of the
/// hints (help / quit) survives narrow panes.
let uiFullHintsWidthThreshold = 100

/// The honest normal-mode key hints: every key that actually does something,
/// in a fixed order. At width >= uiFullHintsWidthThreshold the full wording
/// is used; below it a compact single-letter set — every key still listed,
/// just with the verbs dropped (the compact form is ~55 cols, so it survives
/// narrow panes). The whole string is truncated at the call site (the hints
/// are dimmed) — nothing in it is hidden or faked.
func uiNormalModeHints(width: Int) -> String {
    if width >= uiFullHintsWidthThreshold {
        return "j/k move   Enter edit   Space done   p pin   w work   a add   b backlog   d delete   / search   r reminders   B/C visibility   ? help   q quit"
    }
    return "j/k   Enter   Space   p   w   a   b   d   /   r   ?   q"
}

/// The status bar at the bottom — the honest hints for the current mode:
/// the full or compact normal-mode hint set (width-aware) in normal mode, the
/// confirm prompt in confirm mode, or the close hints while the help overlay
/// is open. A transient error line replaces all of these.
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
        : uiNormalModeHints(width: width)
    return truncateLine("\(taskUIDim)\(hints)\(taskUIReset)", width: width)
}

/// The status-bar line drawn in the last row when the model is in the field
/// picker: the two selectable fields with a `> ` on the selected one, then the
/// `h/l choose   Enter edit   Esc cancel` hints. Truncates to `width` (never
/// splitting an ANSI escape). Does not depend on any selected task — safe with
/// an empty list (the reducer simply will not enter this mode then).
func uiFieldPickerLine(model: TaskUI, width: Int) -> String {
    let options = ["title", "description"]
    let selected = max(0, min(model.fieldPickerIndex, options.count - 1))
    let fields = options.enumerated().map { index, option in
        (index == selected ? "> " : "  ") + option
    }.joined(separator: "   ")
    let line = "Edit:  \(fields)   |   \(taskUIDim)h/l choose   Enter edit   Esc cancel\(taskUIReset)"
    return truncateLine(line, width: width)
}

/// The input line drawn in the last row of the frame when the model is in
/// input mode. Add purpose: "Title: " + the typed text + a dim cursor block
/// + a dim hints suffix (red "(title required)" when the text normalizes to
/// empty — honest feedback). Backlog-add purpose: the same "Title: " prompt
/// plus a dim "(backlog)" marker ahead of the typed text — the red
/// "(title required)" hint applies exactly as in the plain add case. Search
/// purpose: "Search: " + the typed text + the same cursor block + "Enter done
///   Esc clear" hints (an empty query is valid — it means "no filter", so no
/// required-hint). Truncates to `width` (never splitting an ANSI escape).
func uiInputLine(model: TaskUI, width: Int) -> String {
    let cursor = "\(taskUIDim)\u{258f}\(taskUIReset)"

    // Search purpose: the prompt reads "Search:" with the "Enter done / Esc
    // clear" hints — the live filter is already applied by the model. No
    // "(title required)" hint here: an empty query is a fully valid state
    // (it just means "no filter").
    if model.inputPurpose == .search {
        let hints = "\(taskUIDim)Enter done   Esc clear\(taskUIReset)"
        let line = "Search: \(model.inputText)\(cursor)  \(hints)"
        return truncateLine(line, width: width)
    }

    // Backlog-add purpose: same prompt as plain add, plus a dim "(backlog)"
    // marker ahead of the typed text — honest about what the prompt will
    // create. Plain add leaves the marker empty, byte-identical to before.
    let marker = model.inputPurpose == .addBacklog ? "\(taskUIDim)(backlog)\(taskUIReset) " : ""

    let hints = "\(taskUIDim)Enter save   Esc cancel\(taskUIReset)"
    let normalized = trimAndNormalizeFieldValue(model.inputText, forField: .title)
    let line: String
    if normalized.isEmpty {
        let hint = "\(taskUIRed)(title required)\(taskUIReset)"
        line = "Title: \(marker)\(hint) \(cursor)  \(hints)"
    } else {
        line = "Title: \(marker)\(model.inputText)\(cursor)  \(hints)"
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
/// A working row (task carries an agent tag) mirrors the CLI's agent treatment:
/// the title becomes green ">" + orange, and the agent tags are hidden from the
/// tag list (they are conveyed by the highlight itself). Non-working rows keep
/// every stored tag in the list, byte-identical to before.
func uiRowLine(row: UIRow, selected: Bool, width: Int, agentTags: [String] = []) -> String {
    guard width > 0 else { return "" }

    let task = row.task
    let status = task.completed ? "[x]" : "[ ]"
    let pinMarker = row.pinned ? "\(taskUIRed)*\(taskUIReset) " : ""
    let title: String
    let visibleTags: [String]
    if row.working {
        title = "\(uiAgentGreen)> \(uiAgentOrange)\(task.title)\(taskUIReset)"
        visibleTags = task.tags.filter { !agentTags.contains($0) }
    } else {
        title = task.title
        visibleTags = task.tags
    }
    let tagStr = formatTaskTags(tags: visibleTags, tagDisplayLimit: 0)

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
func uiDetailBlock(model: TaskUI, width: Int, derived: UIFrameDerived? = nil) -> [String] {
    let selected = derived?.selectedTask ?? model.selectedTask
    guard let task = selected else { return [] }
    return uiDetailLines(task: task, agentTags: model.agentTags, width: width)
}

// MARK: - Reminders panel (slice 5)

/// The reminders panel: dim "  Reminders" header, then at most 4 reminder
/// lines (`#<id>  <text>`, truncated via truncateLine — never splitting an
/// ANSI escape), or one dim "(no reminders yet)" line. Each line is padded to
/// full width. The panel draws between the body rows and the status bar and
/// survives the help overlay (the overlay replaces only the body rows).
/// Empty array when showReminders is off.
func uiRemindersPanelLines(model: TaskUI, width: Int) -> [String] {
    guard model.showReminders else { return [] }
    var lines = ["\(taskUIDim)  Reminders\(taskUIReset)"]
    if model.reminders.isEmpty {
        lines.append("\(taskUIDim)  (no reminders yet)\(taskUIReset)")
    } else {
        for reminder in model.reminders.prefix(4) {
            lines.append(truncateLine("  #\(reminder.id)  \(reminder.text)", width: width))
        }
    }
    return lines.map { padRight($0, width: width) }
}

/// Number of rows the reminders strip occupies (header + up to 4 reminder
/// lines, or one empty-state line). 0 when showReminders is off. The single
/// source of truth for the frame's row budget — renderTaskFrame and
/// uiListViewportRows both use it, so the panel height can never disagree
/// with the drawn lines.
func uiRemindersPanelHeight(model: TaskUI) -> Int {
    guard model.showReminders else { return 0 }
    return 1 + max(1, min(model.reminders.count, 4))
}

/// The panel height after the frame-level cap: the panel may never eat the
/// header + separator + status bar rows (and, in the narrow layout, never
/// leaves the list less than one row). Both the viewport math and the frame
/// renderer use this, so they stay in agreement.
private func uiPanelHeight(model: TaskUI, height: Int, leaveListRow: Bool) -> Int {
    guard model.showReminders else { return 0 }
    let full = uiRemindersPanelHeight(model: model)
    let cap = leaveListRow ? max(0, height - 4) : max(0, height - 3)
    return min(full, cap)
}

/// The number of list rows drawn: the pane body height in the wide layout,
/// or the body height minus the inline detail block (leaving at least one
/// list row) in the narrow layout. Both the host (scroll-window clamping)
/// and the renderer call this, so they can never disagree. The reminders
/// panel's rows are subtracted from the body height in both layouts.
func uiListViewportRows(model: TaskUI, width: Int, height: Int, derived: UIFrameDerived? = nil) -> Int {
    guard height >= 3, width >= 4 else { return max(0, height - 3) }
    let derivedData = derived ?? uiFrameDerived(model: model)
    let panelHeight = uiPanelHeight(model: model, height: height, leaveListRow: !isWideLayout(width: width))
    let base: Int
    if isWideLayout(width: width) {
        base = max(0, height - 3 - panelHeight)
    } else {
        let detail = uiDetailBlock(model: model, width: width, derived: derivedData)
        let budget = max(0, height - 3 - panelHeight - 1) // leave at least one list row
        let detailCount = min(detail.count, budget)
        base = max(1, height - 3 - panelHeight - detailCount)
    }
    // The backlog section renders a dim header line inside the list region, so
    // the list loses one row when the section exists — the header is never
    // drawn over a task row. Floor at 1 so a tiny pane never yields a negative
    // window. The single source of truth for the list viewport height: the
    // host (scroll-window clamping) and renderTaskFrame both call this, so the
    // two stay in agreement.
    guard derivedData.backlogSectionStart != nil else { return base }
    return max(1, base - 1)
}

/// A bordered box drawn on top of the frame's BODY rows. It is drawn over the
/// list + the detail block only — the header, divider, the reminders panel
/// and the status bar stay visible around it. When `searchActive` is true an
/// extra honest row shows the Esc shortcut that is currently useful. The
/// table is the whole copy: no slice-status footer.
func uiHelpOverlayLines(width: Int, searchActive: Bool = false) -> [String] {
    var contents = [
        "Key help",
        "j/k, arrows   move selection",
        "g / G         first / last row",
        "Enter / e     edit the selected task",
        "Space         toggle done",
        "p             pin / unpin",
        "w             toggle the working tag",
        "a             add: inline title prompt",
        "b             add to backlog",
        "d             delete (inline confirm)",
        "/             search: title/description/tags",
        "r             toggle reminders panel",
        "B / C         backlog / completed visibility",
        "?             toggle this help",
        "Esc           close this help",
        "q             quit"
    ]
    if searchActive {
        // Esc clears the active filter — shown only while a filter is live.
        let insertIndex = contents.firstIndex(of: "q             quit") ?? contents.count
        contents.insert("Esc           clear the active search filter", at: insertIndex)
    }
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
/// line when there is nothing to show). When the window includes the backlog
/// section, a dim header line (`  Backlog (n)`) is emitted BEFORE the first
/// backlog row in the window — a section divider, not a row, so it is never
/// selectable. The header truncates via truncateLine like every other line.
private func uiListLines(model: TaskUI, width: Int, viewportRows: Int, derived: UIFrameDerived? = nil) -> [String] {
    let derivedData = derived ?? uiFrameDerived(model: model)
    let rows = derivedData.rows
    if rows.isEmpty {
        return [uiEmptyStateLine(model: model, width: width)]
    }
    let start = min(model.scrollOffset, rows.count - 1)
    let end = min(rows.count, start + viewportRows)
    var lines: [String] = []
    for index in start..<end {
        // The first backlog row in the window is either the window's first row
        // (the window starts inside the backlog section) or the boundary row —
        // the header is emitted before either, and never elsewhere.
        if let boundary = derivedData.backlogSectionStart, index >= boundary {
            if index == start || index == boundary {
                lines.append(truncateLine("\(taskUIDim)  Backlog (\(derivedData.backlogRows))\(taskUIReset)", width: width))
            }
        }
        let row = rows[index]
        lines.append(uiRowLine(row: row, selected: index == model.selection, width: width, agentTags: model.agentTags))
    }
    return lines
}

/// The body rows of the frame: the list column plus the detail pane, either
/// side-by-side (wide) or stacked (narrow). The narrow layout subtracts the
/// reminders panel's rows from the body, leaving ≥1 list row. The list must
/// be allowed to return more lines than viewportRows (the header + task rows
/// when the backlog section is in the window); the frame-level bodyBudget
/// truncates the tail as a safety net, never the header.
private func renderBodyLines(model: TaskUI, width: Int, height: Int, viewportRows: Int, panelHeight: Int, derived: UIFrameDerived? = nil) -> [String] {
    let derivedData = derived ?? uiFrameDerived(model: model)
    if isWideLayout(width: width) {
        let listWidth = uiListColumnWidth(totalWidth: width)
        let detailWidth = width - listWidth - uiGutterWidth
        let list = uiListLines(model: model, width: listWidth, viewportRows: viewportRows, derived: derivedData)
        let detail = uiDetailBlock(model: model, width: detailWidth, derived: derivedData)
        var lines: [String] = []
        // Use every drawn line (header + task rows) — never pad the list to
        // viewportRows when uiListLines returned more (the header occupies
        // its own line). Pad to viewportRows only when the list came back
        // short (empty window, fewer rows than the viewport).
        for rowIndex in 0..<max(viewportRows, list.count) {
            let left = padRight(rowIndex < list.count ? list[rowIndex] : "", width: listWidth)
            let right = rowIndex < detail.count ? padRight(detail[rowIndex], width: detailWidth) : ""
            lines.append(truncateLine(left + String(repeating: " ", count: uiGutterWidth) + right, width: width))
        }
        return lines
    }

    let detailAll = uiDetailBlock(model: model, width: width, derived: derivedData)
    let budget = max(0, height - 3 - panelHeight - 1) // at least one list row
    let detailLines = Array(detailAll.prefix(budget))
    let list = uiListLines(model: model, width: width, viewportRows: viewportRows, derived: derivedData)
    var lines: [String] = []
    // See the wide branch: use every drawn line (header + task rows) instead
    // of clamping the list to viewportRows, padding only when it came back short.
    for rowIndex in 0..<max(viewportRows, list.count) {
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
/// narrow), then the reminders panel (a full-width strip), then the status
/// bar — exactly `height` lines. When the help overlay is open, ONLY the body
/// rows are replaced with the key-help box: the header, divider, reminders
/// panel and status bar all survive the overlay.
func renderTaskFrame(model: TaskUI, headerCounts: ListHeaderCounts, pinCount: Int, width: Int, height: Int, derived: UIFrameDerived? = nil) -> String {
    if height < 3 || width < 4 {
        // Degenerate tiny pane — header + status bar only (panel ignored —
        // the chrome does not fit).
        let status = uiStatusLine(model: model, width: width)
        return "\(truncateLine("task ui", width: width))\r\n\(status)"
    }

    let derivedData = derived ?? uiFrameDerived(model: model)
    let header = uiHeaderLine(headerCounts: headerCounts, pinCount: pinCount, width: width, searchText: model.searchText)
    let separator = truncateLine(String(repeating: "-", count: width), width: width)
    let status = uiStatusLine(model: model, width: width)
    let panelHeight = uiPanelHeight(model: model, height: height, leaveListRow: !isWideLayout(width: width))
    let bodyBudget = max(0, height - 3 - panelHeight)
    let viewportRows = uiListViewportRows(model: model, width: width, height: height, derived: derivedData)
    var body = renderBodyLines(model: model, width: width, height: height, viewportRows: viewportRows, panelHeight: panelHeight, derived: derivedData)
    if body.count > bodyBudget {
        body = Array(body.prefix(bodyBudget))
    }
    while body.count < bodyBudget {
        body.append("")
    }

    let panel = model.showReminders
        ? Array(uiRemindersPanelLines(model: model, width: width).prefix(panelHeight))
        : []

    var final = [header, separator] + body + panel
    final.append(status)

    // The overlay replaces ONLY the body region (rows 2 .. 2 + bodyBudget —
    // the header, divider, panel and status bar stay).
    if model.showHelp {
        let overlay = uiHelpOverlayLines(width: width, searchActive: !model.searchText.isEmpty)
        let bodyStart = 2
        let bodyEnd = 2 + bodyBudget
        let bodyRegion = max(0, bodyEnd - bodyStart)
        let start = bodyStart + max(0, (bodyRegion - overlay.count) / 2)
        // The body region is cleared first — the box sits alone in the region,
        // no list rows or detail lines bleed around it.
        for row in bodyStart..<bodyEnd where row < final.count {
            final[row] = ""
        }
        for (lineIndex, line) in overlay.enumerated() {
            let row = start + lineIndex
            if row >= bodyStart && row < bodyEnd {
                final[row] = truncateLine(line, width: width)
            }
        }
    }

    return final.joined(separator: "\r\n")
}
