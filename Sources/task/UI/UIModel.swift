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

/// The purpose of the inline single-line input mode. The input reducer is
/// purpose-aware: the add prompt enters a one-shot title; the backlog-add
/// prompt enters a one-shot title tagged with the first configured backlog
/// tag; the search prompt drives the live search filter (searchText stays in
/// sync as you type).
enum InputPurpose: Equatable {
    /// Slice 3 — the add prompt: Enter normalizes and emits .addTask.
    case add
    /// Task #136 — the backlog-add prompt: Enter normalizes and emits .addTask
    /// with the first configured backlog tag.
    case addBacklog
    /// Slice 5 — the search filter: every keystroke re-filters the list live.
    case search
}

/// A single display row: a task plus the section it belongs to (pinned rows
/// come first, then working rows, then the rest — matching the CLI's
/// pin/working/section split).
struct UIRow {
    let task: Task
    /// True when the task carries one of the pin tags — drawn in the pinned
    /// section at the top with a red '* ' marker.
    let pinned: Bool
    /// True when the task carries one of the agent tags — drawn with the
    /// working treatment wherever the row appears (including inside the
    /// pinned section).
    let working: Bool

    /// Explicit memberwise initializer: the struct-synthesized one does not
    /// accept a defaulted `working` parameter, so the default is declared
    /// here — construction sites that don't set it keep compiling and get
    /// `working: false`.
    init(task: Task, pinned: Bool, working: Bool = false) {
        self.task = task
        self.pinned = pinned
        self.working = working
    }
}

/// Filters tasks to what the TUI should show, applying the exact rules the
/// CLI list applies via filterListTasks (backlog hidden unless showBacklog,
/// completed hidden unless showCompleted).
func visibleTasksFor(_ tasks: [Task], backlogTags: [String], showBacklog: Bool, showCompleted: Bool) -> [Task] {
    filterListTasks(tasks: tasks, backlogTags: backlogTags, showBacklog: showBacklog, showCompleted: showCompleted)
}

/// Backlog predicate — a task is backlog when it carries at least one of the
/// configured backlog tags. Shares the exact rule with the CLI's backlog
/// visibility filter so the two never disagree.
func isBacklogTask(_ task: Task, backlogTags: [String]) -> Bool {
    !backlogTags.isEmpty && task.tags.contains(where: { backlogTags.contains($0) })
}

/// Single-pass derived state for one frame: the filter→search→sort→split pipeline
/// is run exactly once and every renderer reads its slice of this value instead of
/// re-deriving from the model. Pure — no I/O, no store access.
struct UIFrameDerived {
    /// Tasks after visibility filtering, the search filter and sorting.
    let visibleTasks: [Task]
    /// Flattened, pinned-first row list (selection indexes into this).
    let rows: [UIRow]
    /// Index into `rows` where the backlog section starts (number of normal rows),
    /// nil when no backlog tasks are visible.
    let backlogSectionStart: Int?
    /// Number of rows whose task is backlog (the backlog section's row count).
    let backlogRows: Int
    /// Number of rows whose task is pinned.
    let pinCount: Int
    /// The selected row's task, or nil when the list is empty.
    let selectedTask: Task?
    /// Total row count.
    let count: Int
}

/// Computes the derived frame data for `model` in one pass. Values are identical
/// to the model's computed accessors (visibleTasks / rows / backlogSectionStart /
/// backlogRows / selectedTask / pinCount / count) — this is the same pipeline,
/// run once instead of per access.
func uiFrameDerived(model: TaskUI) -> UIFrameDerived {
    let visible = model.visibleTasks
    let isBacklog = { (task: Task) -> Bool in isBacklogTask(task, backlogTags: model.backlogTags) }
    let backlogCount = visible.filter(isBacklog).count
    let normal = visible.filter { !isBacklog($0) }
    let backlog = visible.filter(isBacklog)
    let rows = splitRows(normal, pinTags: model.pinTags, agentTags: model.agentTags)
        + splitRows(backlog, pinTags: model.pinTags, agentTags: model.agentTags)

    let backlogSectionStart: Int? = backlogCount > 0 ? visible.count - backlogCount : nil
    let selectedTask: Task? = model.selection >= 0 && model.selection < rows.count
        ? rows[model.selection].task
        : nil

    return UIFrameDerived(
        visibleTasks: visible,
        rows: rows,
        backlogSectionStart: backlogSectionStart,
        backlogRows: backlogCount,
        pinCount: rows.filter { $0.pinned }.count,
        selectedTask: selectedTask,
        count: rows.count
    )
}

/// Pure search match: a task matches when (case-insensitive) its title, its
/// description, OR any of its tags contains the trimmed query. Tags are
/// matched as stored — including the "#" prefix — so both "work" and "#work"
/// match a tag stored as "#working". An empty (or whitespace-only) query
/// matches everything ("no filter"), which keeps the no-filter behavior byte-
/// identical to before the search existed.
func matchesSearch(_ task: Task, query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !trimmed.isEmpty else { return true }
    if task.title.lowercased().contains(trimmed) { return true }
    if task.description.lowercased().contains(trimmed) { return true }
    if task.tags.contains(where: { $0.lowercased().contains(trimmed) }) { return true }
    return false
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
/// order), then working rows that are not pinned (in visible order), then the
/// remaining rows (in visible order). A task that is both pinned and working
/// stays in the pinned section but carries `working: true`, so the renderer
/// can still show the working treatment on the row. Selection indexes into
/// this flat list.
func splitRows(_ visible: [Task], pinTags: [String], agentTags: [String] = []) -> [UIRow] {
    let isPinned = { (task: Task) in
        !pinTags.isEmpty && task.tags.contains(where: { pinTags.contains($0) })
    }
    let isWorking = { (task: Task) in
        !agentTags.isEmpty && task.tags.contains(where: { agentTags.contains($0) })
    }
    let pinned = visible.filter(isPinned)
    let pinnedIds = Set(pinned.map { $0.id })
    let workingNotPinned = visible.filter { isWorking($0) && !pinnedIds.contains($0.id) }
    let remaining = visible.filter { !pinnedIds.contains($0.id) && !isWorking($0) }
    return pinned.map { UIRow(task: $0, pinned: true, working: isWorking($0)) }
        + workingNotPinned.map { UIRow(task: $0, pinned: false, working: true) }
        + remaining.map { UIRow(task: $0, pinned: false, working: false) }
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

    // Search filter — in-memory; the host re-filters on every keystroke
    // (live filter) and on refresh. Cleared explicitly by Esc / cancel.
    var searchText: String = ""

    // Which inline prompt the host routes through the input parser. The
    // reducer sets this when entering input mode (.add or .search); never
    // drifted by the store.
    var inputPurpose: InputPurpose = .add

    // Reminders panel — the store's reminder list, reloaded per refresh.
    // The panel's visibility is in-memory (not read from the store).
    var reminders: [Reminder] = []
    var showReminders: Bool = false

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

    /// Tasks after visibility filtering, the search filter and sorting —
    /// the full ordered list. The search filter is applied before sorting so
    /// the sort + pin split always act on the already-filtered set; an empty
    /// query is a no-op (byte-identical to the no-search behavior).
    var visibleTasks: [Task] {
        let visibilityFiltered = visibleTasksFor(tasks, backlogTags: backlogTags, showBacklog: showBacklog, showCompleted: showCompleted)
        let searched = visibilityFiltered.filter { matchesSearch($0, query: searchText) }
        return sortUITasks(searched, by: sortField)
    }

    /// Flattened, pinned-first row list. Selection indexes into this.
    /// Normal rows come first, then backlog rows: each group keeps the
    /// pin/working/rest ordering of `splitRows` (so a pinned backlog task
    /// lands inside the backlog section with its `pinned: true` flag intact).
    /// The sort is NOT applied across the boundary — it still applies within
    /// each group.
    var rows: [UIRow] {
        let normal = visibleTasks.filter { !isBacklogTask($0, backlogTags: backlogTags) }
        let backlog = visibleTasks.filter { isBacklogTask($0, backlogTags: backlogTags) }
        return splitRows(normal, pinTags: pinTags, agentTags: agentTags)
            + splitRows(backlog, pinTags: pinTags, agentTags: agentTags)
    }

    /// The index into the flat `rows` where the backlog section starts — the
    /// number of normal rows. Nil when no backlog tasks are visible.
    var backlogSectionStart: Int? {
        let visible = visibleTasks
        let backlogCount = visible.filter { isBacklogTask($0, backlogTags: backlogTags) }.count
        guard backlogCount > 0 else { return nil }
        return visible.count - backlogCount
    }

    /// Number of rows whose task is backlog — the row count of the backlog
    /// section (0 when no backlog tasks are visible).
    var backlogRows: Int {
        visibleTasks.filter { isBacklogTask($0, backlogTags: backlogTags) }.count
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
    /// [0, maxOffset]. Pure; call before rendering. When `derived` is provided
    /// the row list comes from it (computed once for the frame) instead of a
    /// per-call re-derivation — identical values, no re-filter/sort.
    mutating func ensureSelectionVisible(viewportRows: Int, derived: UIFrameDerived? = nil) {
        let derivedRows = derived?.rows ?? rows
        if derivedRows.isEmpty {
            selection = 0
        } else {
            selection = min(selection, derivedRows.count - 1)
        }
        guard viewportRows > 0, !derivedRows.isEmpty else { scrollOffset = 0; return }

        if selection < scrollOffset {
            scrollOffset = selection
        } else if selection >= scrollOffset + viewportRows {
            scrollOffset = selection - viewportRows + 1
        }
        let maxOffset = max(0, derivedRows.count - viewportRows)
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

    // The store snapshot is one responsibility; 6 parameters is the specified
    // contract (reminders joins the config snapshot).
    // swiftlint:disable function_parameter_count
    /// Swaps in fresh data from the store (tasks + config snapshot + reminders),
    /// keeping all in-memory state — visibility overrides (showBacklog /
    /// showCompleted), the search filter, the reminders panel VISIBILITY
    /// (showReminders), input text, fieldPickerIndex + transientMessage (the
    /// edit flow's transient state), selection/scroll, overlay, quit, mode —
    /// and re-clamping the selection against the new row count. The reminder
    /// payload always comes fresh from the store; only the panel's visibility
    /// is in-memory. Pass the fresh agentTags and reminders from the store —
    /// there is no in-memory agentTags/reminders override.
    mutating func refreshed(tasks: [Task], sortField: String, pinTags: [String], backlogTags: [String], agentTags: [String], reminders: [Reminder]) {
        self.tasks = tasks
        self.sortField = sortField
        self.pinTags = pinTags
        self.backlogTags = backlogTags
        self.agentTags = agentTags
        self.reminders = reminders
        clampSelection()
    }
    // swiftlint:enable function_parameter_count
}
