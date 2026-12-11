import Foundation

// MARK: - Pure UI Model (Slice 1)

enum UIMode: Int, Equatable {
    case normal = 0
    /// Delete is pending confirmation — no mutation happens until the user confirms.
    case confirm = 1
    /// Single-line input — the host routes keys through the input parser.
    case input = 2
    /// Field picker for the edit flow — normal reducer routes keys; the host
    /// suspends the TUI for $VISUAL on confirm.
    case fieldPicker = 3
}

/// A single display row: a task plus the section it belongs to (pinned rows
/// always come first, matching the CLI's pin/section split).
struct UIRow {
    let task: Task
    /// True when the task carries one of the pin tags — drawn in the pinned
    /// section at the top with a red '* ' marker.
    let pinned: Bool
}

/// Filters tasks to what the TUI should show, applying the exact rules the
/// CLI list applies via filterListTasks (backlog hidden unless showBacklog,
/// completed hidden unless showCompleted).
func visibleTasksFor(_ tasks: [Task], backlogTags: [String], showBacklog: Bool, showCompleted: Bool) -> [Task] {
    filterListTasks(tasks: tasks, backlogTags: backlogTags, showBacklog: showBacklog, showCompleted: showCompleted)
}

/// Mirrors TaskStore's sortTasks (private in TaskStore.swift, same target).
/// Same rules:
///   - completed: uncompleted first (createdDate asc, id tiebreak), then
///     completed (completedDate desc, id tiebreak)
///   - title: title asc      id: id asc      description: description asc
///   - anything else: unsorted
func sortUITasks(_ tasks: [Task], by field: String) -> [Task] {
    switch field {
    case "completed":
        let uncompleted = sortUncompletedUI(tasks.filter { !$0.completed })
        let completed = sortCompletedUI(tasks.filter { $0.completed })
        return uncompleted + completed
    case "title":
        return tasks.sorted { $0.title < $1.title }
    case "description":
        return tasks.sorted { $0.description < $1.description }
    case "id":
        return tasks.sorted { $0.id < $1.id }
    default:
        return tasks
    }
}

private func sortUncompletedUI(_ tasks: [Task]) -> [Task] {
    tasks.sorted { taskA, taskB in
        if taskA.createdDate == 0.0 && taskB.createdDate == 0.0 {
            return taskA.id < taskB.id
        }
        if taskA.createdDate == 0.0 { return false }
        if taskB.createdDate == 0.0 { return true }
        return taskA.createdDate < taskB.createdDate
    }
}

private func sortCompletedUI(_ tasks: [Task]) -> [Task] {
    tasks.sorted { taskA, taskB in
        if taskA.completedDate == nil && taskB.completedDate == nil {
            return taskA.id < taskB.id
        }
        if taskA.completedDate == nil { return false }
        if taskB.completedDate == nil { return true }
        return taskA.completedDate! > taskB.completedDate!
    }
}

/// Splits visible tasks into a flat row list: pinned rows first (in visible
/// order), then unpinned rows (in visible order). Selection indexes into this
/// flat list.
func splitRows(_ visible: [Task], pinTags: [String]) -> [UIRow] {
    let pinned = visible.filter { task in
        !pinTags.isEmpty && task.tags.contains(where: { pinTags.contains($0) })
    }
    let pinnedIds = Set(pinned.map { $0.id })
    let unpinned = visible.filter { !pinnedIds.contains($0.id) }
    return pinned.map { UIRow(task: $0, pinned: true) } + unpinned.map { UIRow(task: $0, pinned: false) }
}

/// Pure selection/scroll/visibility state. No I/O, no store access — the
/// host feeds it fresh tasks and config, then renders from this value.
struct TaskUI {
    // Config snapshot (loaded by the host from TaskStore at entry/refresh)
    var tasks: [Task] = []
    var sortField: String = "completed"
    var pinTags: [String] = []
    var backlogTags: [String] = []
    var agentTags: [String] = []

    // In-memory visibility overrides (default from the store's config)
    var showBacklog: Bool = false
    var showCompleted: Bool = true

    // Search filter — unused in slice 1; kept for slice 5.
    var searchText: String = ""

    // Input line text — in-memory only; reset when leaving input mode.
    var inputText: String = ""

    // Field picker index — 0 = title, 1 = description. In-memory only; reset
    // to 0 when the picker closes.
    var fieldPickerIndex: Int = 0

    // Transient error line in the status bar (e.g. a failed edit). In-memory
    // only; cleared on the next key press by the reducer — no timers.
    var transientMessage: String?

    // Selection/scroll/overlay state
    var selection: Int = 0
    var scrollOffset: Int = 0
    var showHelp: Bool = false
    var quit: Bool = false
    var mode: UIMode = .normal

    /// Tasks after visibility filtering and sorting — the full ordered list.
    var visibleTasks: [Task] {
        sortUITasks(
            visibleTasksFor(tasks, backlogTags: backlogTags, showBacklog: showBacklog, showCompleted: showCompleted),
            by: sortField
        )
    }

    /// Flattened, pinned-first row list. Selection indexes into this.
    var rows: [UIRow] {
        splitRows(visibleTasks, pinTags: pinTags)
    }

    var count: Int { rows.count }

    /// The selected row's task, or nil when the list is empty. Pure.
    var selectedTask: Task? {
        guard selection >= 0, selection < rows.count else { return nil }
        return rows[selection].task
    }

    /// Clamp the selection into [0, count). Empty list keeps it at 0.
    mutating func clampSelection() {
        if rows.isEmpty {
            selection = 0
            return
        }
        selection = min(selection, rows.count - 1)
    }

    /// Clamp the scroll window so it covers the selection and is within
    /// [0, maxOffset]. Pure; call before rendering.
    mutating func ensureSelectionVisible(viewportRows: Int) {
        clampSelection()
        guard viewportRows > 0, !rows.isEmpty else { scrollOffset = 0; return }

        if selection < scrollOffset {
            scrollOffset = selection
        } else if selection >= scrollOffset + viewportRows {
            scrollOffset = selection - viewportRows + 1
        }
        let maxOffset = max(0, count - viewportRows)
        scrollOffset = min(scrollOffset, maxOffset)
    }

    /// Returns the row slice currently visible in the viewport. Pure.
    func visibleRows(viewportRows: Int) -> [UIRow] {
        let all = rows
        guard viewportRows > 0, !all.isEmpty else { return [] }
        let start = min(scrollOffset, all.count - 1)
        let end = min(all.count, start + viewportRows)
        return Array(all[start..<end])
    }

    /// Swaps in fresh data from the store (tasks + config snapshot), keeping
    /// all in-memory state — visibility overrides, search text, input text,
    /// fieldPickerIndex + transientMessage (the edit flow's transient state),
    /// selection/scroll, overlay, quit, mode — and re-clamping the selection
    /// against the new row count. Pass the fresh agentTags from the store —
    /// there is no in-memory agentTags override.
    mutating func refreshed(tasks: [Task], sortField: String, pinTags: [String], backlogTags: [String], agentTags: [String]) {
        self.tasks = tasks
        self.sortField = sortField
        self.pinTags = pinTags
        self.backlogTags = backlogTags
        self.agentTags = agentTags
        clampSelection()
    }
}
