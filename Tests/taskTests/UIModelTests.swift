import XCTest
@testable import task

private func makeTask(
    id: Int,
    title: String = "title",
    completed: Bool = false,
    tags: [String] = [],
    createdDate: Double = 0,
    completedDate: Double? = nil
) -> Task {
    var task = Task(id: id, title: title, description: "", tags: tags)
    task.completed = completed
    task.createdDate = createdDate
    task.completedDate = completedDate
    return task
}

final class VisibleTasksTests: XCTestCase {
    func testBacklogHiddenByDefault() {
        let tasks = [makeTask(id: 1, tags: ["#backlog"]), makeTask(id: 2)]
        let visible = visibleTasksFor(tasks, backlogTags: ["#backlog"], showBacklog: false, showCompleted: true)

        XCTAssertEqual(visible.map { $0.id }, [2])
    }

    func testBacklogShownWhenToggledOn() {
        let tasks = [makeTask(id: 1, tags: ["#backlog"]), makeTask(id: 2)]
        let visible = visibleTasksFor(tasks, backlogTags: ["#backlog"], showBacklog: true, showCompleted: true)

        XCTAssertEqual(visible.map { $0.id }, [1, 2])
    }

    func testCompletedHiddenWhenToggledOff() {
        let tasks = [makeTask(id: 1, completed: true, completedDate: 5), makeTask(id: 2)]
        let visible = visibleTasksFor(tasks, backlogTags: [], showBacklog: false, showCompleted: false)

        XCTAssertEqual(visible.map { $0.id }, [2])
    }

    func testCompletedShownByDefault() {
        let tasks = [makeTask(id: 1, completed: true, completedDate: 5), makeTask(id: 2)]
        let visible = visibleTasksFor(tasks, backlogTags: [], showBacklog: false, showCompleted: true)

        XCTAssertEqual(visible.map { $0.id }, [1, 2].sorted())
    }

    func testModelDefaultsMatchCLIDefaults() {
        let model = TaskUI()
        XCTAssertFalse(model.showBacklog)
        XCTAssertTrue(model.showCompleted)
    }
}

final class SortUITasksTests: XCTestCase {
    func testSortByCompletedGroupsUncompletedFirstThenCompleted() {
        let tasks = [
            makeTask(id: 1, title: "a", createdDate: 3),
            makeTask(id: 2, title: "b", createdDate: 1),
            makeTask(id: 3, title: "c", completed: true, completedDate: 9),
            makeTask(id: 4, title: "d", completed: true, completedDate: 10)
        ]

        let sorted = sortUITasks(tasks, by: "completed")

        // Uncompleted by createdDate asc, then completed by completedDate desc.
        XCTAssertEqual(sorted.map { $0.id }, [2, 1, 4, 3])
    }

    func testSortByTitleSortsAlphabetically() {
        let tasks = [
            makeTask(id: 1, title: "zebra"),
            makeTask(id: 2, title: "alpha"),
            makeTask(id: 3, title: "mango")
        ]

        let sorted = sortUITasks(tasks, by: "title")

        XCTAssertEqual(sorted.map { $0.title }, ["alpha", "mango", "zebra"])
    }
}

final class SplitRowsTests: XCTestCase {
    func testPinnedRowsComeFirstKeepingVisibleOrder() {
        let visible = [
            makeTask(id: 1, tags: []),
            makeTask(id: 2, tags: ["#pin"]),
            makeTask(id: 3, tags: []),
            makeTask(id: 4, tags: ["#pin"])
        ]

        let rows = splitRows(visible, pinTags: ["#pin"])

        XCTAssertEqual(rows.map { $0.task.id }, [2, 4, 1, 3])
        XCTAssertEqual(rows.filter { $0.pinned }.map { $0.task.id }, [2, 4])
        XCTAssertEqual(rows.filter { !$0.pinned }.map { $0.task.id }, [1, 3])
    }

    func testEmptyPinTagsMeansNothingPinned() {
        let visible = [makeTask(id: 1, tags: ["#pin"])]
        let rows = splitRows(visible, pinTags: [])

        XCTAssertEqual(rows.map { $0.task.id }, [1])
        XCTAssertFalse(rows[0].pinned)
    }

    func testRowsSplitIntoPinnedWorkingNormalSections() {
        let visible = [
            makeTask(id: 1, tags: []),
            makeTask(id: 2, tags: ["#working"]),
            makeTask(id: 3, tags: ["#pin"]),
            makeTask(id: 4, tags: ["#working"]),
            makeTask(id: 5, tags: [])
        ]

        let rows = splitRows(visible, pinTags: ["#pin"], agentTags: ["#working"])

        XCTAssertEqual(rows.map { $0.task.id }, [3, 2, 4, 1, 5])
        XCTAssertEqual(rows.filter { $0.pinned }.map { $0.task.id }, [3])
        XCTAssertEqual(rows.filter { $0.working }.map { $0.task.id }, [2, 4])
        let normal = rows.filter { !$0.pinned && !$0.working }
        XCTAssertEqual(normal.map { $0.task.id }, [1, 5])
        XCTAssertTrue(normal.allSatisfy { !$0.pinned && !$0.working })
    }

    func testPinnedAndWorkingTaskStaysInPinnedSection() {
        let visible = [
            makeTask(id: 1, tags: []),
            makeTask(id: 2, tags: ["#working", "#pin"]),
            makeTask(id: 3, tags: ["#working"])
        ]

        let rows = splitRows(visible, pinTags: ["#pin"], agentTags: ["#working"])

        XCTAssertEqual(rows.map { $0.task.id }, [2, 3, 1])
        XCTAssertTrue(rows[0].pinned)
        XCTAssertTrue(rows[0].working)
        XCTAssertFalse(rows[1].pinned)
        XCTAssertTrue(rows[1].working)
        XCTAssertEqual(rows.filter { $0.working }.map { $0.task.id }, [2, 3])
    }

    func testEmptyAgentTagsMeansNothingWorking() {
        let visible = [makeTask(id: 1, tags: ["#working"])]

        let rows = splitRows(visible, pinTags: [], agentTags: [])

        XCTAssertEqual(rows.map { $0.task.id }, [1])
        XCTAssertFalse(rows[0].working)
    }

    func testWorkingSectionKeepsVisibleOrder() {
        let visible = [
            makeTask(id: 1, tags: ["#working"]),
            makeTask(id: 2, tags: []),
            makeTask(id: 3, tags: ["#working"])
        ]

        let rows = splitRows(visible, pinTags: [], agentTags: ["#working"])

        XCTAssertEqual(rows.map { $0.task.id }, [1, 3, 2])
    }
}

final class TaskUITests: XCTestCase {
    private func fiveRowModel(selection: Int) -> TaskUI {
        var state = TaskUI()
        state.tasks = [
            makeTask(id: 1, createdDate: 1),
            makeTask(id: 2, createdDate: 2),
            makeTask(id: 3, createdDate: 3),
            makeTask(id: 4, createdDate: 4),
            makeTask(id: 5, createdDate: 5)
        ]
        state.selection = selection
        return state
    }

    func testSelectionClampsAfterListShrinks() {
        var state = fiveRowModel(selection: 4)

        state.refreshed(
            tasks: [makeTask(id: 1, createdDate: 1), makeTask(id: 2, createdDate: 2)],
            sortField: "completed",
            pinTags: [],
            backlogTags: [],
            agentTags: [],
            reminders: []
        )

        XCTAssertEqual(state.count, 2)
        XCTAssertEqual(state.selection, 1)
    }

    func testScrollKeepsSelectionVisible() {
        let tasks = (1...10).map { makeTask(id: $0, createdDate: Double($0)) }
        var state = TaskUI()
        state.tasks = tasks
        state.selection = 9

        state.ensureSelectionVisible(viewportRows: 3)

        XCTAssertEqual(state.scrollOffset, 7)
        XCTAssertEqual(state.visibleRows(viewportRows: 3).map { $0.task.id }, [8, 9, 10])
    }

    func testScrollClampsUpWhenSelectionMovesAboveWindow() {
        let tasks = (1...10).map { makeTask(id: $0, createdDate: Double($0)) }
        var state = TaskUI()
        state.tasks = tasks
        state.selection = 0
        state.scrollOffset = 5

        state.ensureSelectionVisible(viewportRows: 3)

        XCTAssertEqual(state.scrollOffset, 0)
        XCTAssertEqual(state.visibleRows(viewportRows: 3).map { $0.task.id }, [1, 2, 3])
    }

    func testSelectionAtDefaultViewportValues() {
        var state = fiveRowModel(selection: 4)

        state.ensureSelectionVisible(viewportRows: 3)

        XCTAssertEqual(state.scrollOffset, 2)
        XCTAssertEqual(state.visibleRows(viewportRows: 3).map { $0.task.id }, [3, 4, 5])
    }

    func testEmptyListStaysAtSelectionZero() {
        var state = TaskUI()
        state.scrollOffset = 9

        state.ensureSelectionVisible(viewportRows: 5)

        XCTAssertEqual(state.count, 0)
        XCTAssertEqual(state.selection, 0)
        XCTAssertEqual(state.scrollOffset, 0)
        XCTAssertTrue(state.visibleRows(viewportRows: 5).isEmpty)
    }

    func testRefreshPreservesSelectionAndState() {
        var state = fiveRowModel(selection: 3)
        state.showHelp = true
        state.searchText = ""

        state.refreshed(
            tasks: [
                makeTask(id: 1, createdDate: 1),
                makeTask(id: 2, createdDate: 2),
                makeTask(id: 3, createdDate: 3),
                makeTask(id: 4, createdDate: 4),
                makeTask(id: 6, createdDate: 6)
            ],
            sortField: "completed",
            pinTags: [],
            backlogTags: [],
            agentTags: [],
            reminders: []
        )

        XCTAssertEqual(state.selection, 3)
        XCTAssertTrue(state.showHelp)
        XCTAssertEqual(state.count, 5)
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [1, 2, 3, 4, 6])
    }

    func testRefreshPreservesInputText() {
        var state = fiveRowModel(selection: 1)
        state.inputText = "draft title"
        state.mode = .input

        state.refreshed(
            tasks: [makeTask(id: 1, createdDate: 1), makeTask(id: 2, createdDate: 2)],
            sortField: "completed",
            pinTags: [],
            backlogTags: [],
            agentTags: [],
            reminders: []
        )

        XCTAssertEqual(state.inputText, "draft title")
        XCTAssertEqual(state.mode, .input)
    }

    func testRowsReflectPinnedSectionOrdering() {
        var state = TaskUI()
        state.sortField = "id"
        state.pinTags = ["#pin"]
        state.tasks = [
            makeTask(id: 1),
            makeTask(id: 2, tags: ["#pin"]),
            makeTask(id: 3)
        ]

        let rows = state.rows

        XCTAssertEqual(rows.map { $0.task.id }, [2, 1, 3])
        XCTAssertEqual(rows[0].pinned, true)
        XCTAssertEqual(rows[1].pinned, false)
        XCTAssertEqual(rows[2].pinned, false)
    }
}

// MARK: - Slice 5: search filter (matchesSearch + visibleTasks)

final class MatchesSearchTests: XCTestCase {
    private func task(title: String = "", description: String = "", tags: [String] = []) -> Task {
        var model = Task(id: 1, title: title, description: description, tags: tags)
        model.createdDate = 1
        return model
    }

    func testTitleMatch() {
        XCTAssertTrue(matchesSearch(task(title: "Ship the search filter"), query: "search"))
    }

    func testDescriptionMatch() {
        XCTAssertTrue(matchesSearch(task(description: "Add a search input line"), query: "input line"))
    }

    func testTagMatch() {
        XCTAssertTrue(matchesSearch(task(tags: ["#search"]), query: "search"))
    }

    func testMatchIsCaseInsensitive() {
        XCTAssertTrue(matchesSearch(task(title: "Filter Tasks", tags: ["#FILTER"]), query: "filter"))
    }

    func testTagStringsMatchWithHashPrefixStored() {
        // Tags are matched as stored — the query matches both "work" and "#work"
        // against a tag stored as "#working".
        XCTAssertTrue(matchesSearch(task(tags: ["#working"]), query: "work"))
        XCTAssertTrue(matchesSearch(task(tags: ["#working"]), query: "#work"))
    }

    func testNoMatch() {
        XCTAssertFalse(matchesSearch(task(title: "Ship it", description: "body", tags: ["#ui"]), query: "zebra"))
    }

    func testEmptyQueryMatchesEverything() {
        XCTAssertTrue(matchesSearch(task(title: "anything"), query: ""))
    }

    func testWhitespaceOnlyQueryMatchesEverything() {
        // Whitespace-only queries are treated as no filter at all.
        XCTAssertTrue(matchesSearch(task(title: "anything"), query: "   \n  "))
    }

    func testQueryIsTrimmedBeforeMatching() {
        XCTAssertTrue(matchesSearch(task(title: "Ship it"), query: "  ship  "))
    }

    func testMultiWordQueriesAreCaseInsensitiveContain() {
        XCTAssertTrue(matchesSearch(task(description: "The live filter is now sync"), query: "live FILTER"))
    }
}

final class SearchFilterVisibleTasksTests: XCTestCase {
    private func makeVisible(tasks: [Task], searchText: String) -> TaskUI {
        var state = TaskUI()
        state.tasks = tasks
        state.searchText = searchText
        return state
    }

    func testVisibleTasksFiltersByTitle() {
        let tasks = [makeTask(id: 1, title: "Ship search"), makeTask(id: 2, title: "Jump backlog")]
        let visible = makeVisible(tasks: tasks, searchText: "search").visibleTasks
        XCTAssertEqual(visible.map { $0.id }, [1])
    }

    func testVisibleTasksFiltersByDescription() {
        var taskRow = makeTask(id: 1, title: "Alpha")
        taskRow.description = "search across the whole task"
        let visible = makeVisible(tasks: [taskRow], searchText: "across").visibleTasks
        XCTAssertEqual(visible.map { $0.id }, [1])
    }

    func testVisibleTasksFiltersByTag() {
        let tasks = [makeTask(id: 1, tags: ["#search"]), makeTask(id: 2, tags: ["#backlog"])]
        let visible = makeVisible(tasks: tasks, searchText: "search").visibleTasks
        XCTAssertEqual(visible.map { $0.id }, [1])
    }

    func testEmptyQueryIsANoOp() {
        let tasks = [makeTask(id: 1, title: "A"), makeTask(id: 2, title: "B")]
        let state = makeVisible(tasks: tasks, searchText: "")
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [1, 2])
    }

    func testFilteredResultKeepsSortOrder() {
        // Sort by title ascending, filter to a 2-out-of-3 subset — the sort
        // applies AFTER the filter.
        var state = makeVisible(
            tasks: [
                makeTask(id: 1, title: "Zebra", createdDate: 1),
                makeTask(id: 2, title: "Alpha", createdDate: 2),
                makeTask(id: 3, title: "Mango", createdDate: 3)
            ],
            searchText: ""
        )
        state.sortField = "title"
        XCTAssertEqual(state.visibleTasks.map { $0.title }, ["Alpha", "Mango", "Zebra"])
        state.searchText = "m"
        XCTAssertEqual(state.visibleTasks.map { $0.title }, ["Mango"].sorted())
    }

    func testFilteredResultKeepsPinSplit() {
        // Pinned-first ordering survives the search filter.
        var state = TaskUI()
        state.tasks = [
            makeTask(id: 1, title: "unpinned"),
            makeTask(id: 2, title: "pinned", tags: ["#pin"]),
            makeTask(id: 3, title: "unpinned")
        ]
        state.pinTags = ["#pin"]
        state.searchText = "unpinned"
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [1, 3])
        XCTAssertEqual(state.rows.map { $0.task.id }, [1, 3])
        XCTAssertFalse(state.rows[0].pinned)
    }

    func testFilterAndVisibilityTogglesInteract() {
        // Backlog still hidden; search narrows within the visible set.
        var state = TaskUI()
        state.tasks = [
            makeTask(id: 1, title: "backlog search", tags: ["#backlog"]),
            makeTask(id: 2, title: "search"),
            makeTask(id: 3, title: "unrelated")
        ]
        state.backlogTags = ["#backlog"]
        state.searchText = "search"
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [2])
        // Show backlog: the backlog task now matches too (the filter still applies).
        state.showBacklog = true
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [1, 2])
    }
}

final class RefreshPreservesInMemoryStateTests: XCTestCase {
    /// The host must reload reminders from the store on refresh while keeping
    /// the in-memory panel visibility and the search filter.
    func testRefreshKeepsSearchAndRemindersFlagsAndLoadsNewReminders() {
        var state = TaskUI()
        state.tasks = [makeTask(id: 1, createdDate: 1)]
        state.searchText = "ship"
        state.showReminders = true
        state.showBacklog = true
        state.showCompleted = false

        state.refreshed(
            tasks: [makeTask(id: 1, createdDate: 1), makeTask(id: 2, createdDate: 2)],
            sortField: "completed",
            pinTags: [],
            backlogTags: [],
            agentTags: [],
            reminders: [Reminder(id: 1, text: "buy milk"), Reminder(id: 2, text: "call Mom")]
        )

        XCTAssertEqual(state.searchText, "ship")
        XCTAssertTrue(state.showReminders)
        XCTAssertTrue(state.showBacklog)
        XCTAssertFalse(state.showCompleted)
        XCTAssertEqual(state.reminders.count, 2)
        XCTAssertEqual(state.reminders[0].text, "buy milk")
    }

    func testRefreshWithoutSearchKeepsSearchEmpty() {
        var state = TaskUI()
        state.tasks = [makeTask(id: 1, createdDate: 1)]
        state.searchText = ""
        state.refreshed(
            tasks: [makeTask(id: 1, createdDate: 1)],
            sortField: "completed",
            pinTags: [],
            backlogTags: [],
            agentTags: [],
            reminders: []
        )
        XCTAssertEqual(state.searchText, "")
    }
}

// MARK: - Backlog section

final class BacklogSectionTests: XCTestCase {
    private func model(
        tasks: [Task],
        sortField: String = "id",
        pinTags: [String] = [],
        backlogTags: [String] = ["#backlog"],
        agentTags: [String] = [],
        showBacklog: Bool = true
    ) -> TaskUI {
        var state = TaskUI()
        state.tasks = tasks
        state.sortField = sortField
        state.pinTags = pinTags
        state.backlogTags = backlogTags
        state.agentTags = agentTags
        state.showBacklog = showBacklog
        return state
    }

    func testPinnedBacklogTaskLandsInBacklogSectionAfterNormalRows() {
        let state = model(
            tasks: [
                makeTask(id: 1, tags: ["#pin"]),
                makeTask(id: 2),
                makeTask(id: 3, tags: ["#working"]),
                makeTask(id: 4, tags: ["#pin", "#backlog"]),
                makeTask(id: 5, tags: ["#backlog"])
            ],
            pinTags: ["#pin"],
            agentTags: ["#working"]
        )

        // Normal group: pinned(1), working(3), rest(2) — backlog group:
        // pinned backlog(4), regular backlog(5).
        XCTAssertEqual(state.rows.map { $0.task.id }, [1, 3, 2, 4, 5])
        XCTAssertEqual(state.rows[3].task.id, 4)
        XCTAssertTrue(state.rows[3].pinned)
        XCTAssertFalse(state.rows[3].working)
        XCTAssertEqual(state.rows[4].task.id, 5)
        XCTAssertFalse(state.rows[4].pinned)
        XCTAssertEqual(state.backlogSectionStart, 3)
        XCTAssertEqual(state.backlogRows, 2)
    }

    func testBacklogSectionStartIsNilWhenNoBacklogTasks() {
        let state = model(tasks: [makeTask(id: 1), makeTask(id: 2)])

        XCTAssertNil(state.backlogSectionStart)
        XCTAssertEqual(state.backlogRows, 0)
    }

    func testBacklogSectionStartIsNilWhenUnconfiguredBacklogTags() {
        // No configured backlog tags — even tagged tasks are not backlog.
        let state = model(
            tasks: [makeTask(id: 1, tags: ["#backlog"]), makeTask(id: 2)],
            backlogTags: []
        )

        XCTAssertNil(state.backlogSectionStart)
        XCTAssertEqual(state.backlogRows, 0)
    }

    func testBacklogSectionStartEqualsNormalRowCountWhenBacklogExists() {
        let state = model(
            tasks: [
                makeTask(id: 1),
                makeTask(id: 2),
                makeTask(id: 3),
                makeTask(id: 4, tags: ["#backlog"])
            ]
        )

        XCTAssertEqual(state.backlogSectionStart, 3)
        XCTAssertEqual(state.backlogRows, 1)
    }

    func testBacklogSectionStartIsZeroWhenAllVisibleRowsAreBacklog() {
        let state = model(
            tasks: [
                makeTask(id: 1, tags: ["#backlog"]),
                makeTask(id: 2, tags: ["#backlog"])
            ]
        )

        XCTAssertEqual(state.backlogSectionStart, 0)
        XCTAssertEqual(state.rows.count, 2)
        XCTAssertEqual(state.backlogRows, 2)
    }

    func testBacklogSectionStartIsNilWhenListIsEmpty() {
        let state = model(tasks: [])

        XCTAssertNil(state.backlogSectionStart)
        XCTAssertEqual(state.backlogRows, 0)
        XCTAssertTrue(state.rows.isEmpty)
    }

    func testNormalRowsPrecedeBacklogRowsRegardlessOfSortOrder() {
        // The backlog task sorts FIRST under the active sort; the model must
        // still place it in the backlog section after the normal rows.
        var state = model(
            tasks: [
                makeTask(id: 1, title: "Zulu"),
                makeTask(id: 2, title: "Alpha", tags: ["#backlog"]),
                makeTask(id: 3, title: "Mango")
            ],
            sortField: "title"
        )

        // visibleTasks is unchanged: sort order, NOT normal-first grouped.
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [2, 3, 1])
        // rows: normal group (sort order within it) then backlog group.
        XCTAssertEqual(state.rows.map { $0.task.id }, [3, 1, 2])
        XCTAssertEqual(state.backlogSectionStart, 2)
        XCTAssertEqual(state.backlogRows, 1)
    }

    func testSortAppliesWithinEachGroup() {
        // Sort by title WITHIN each group: normal tasks keep title order, and
        // the backlog task (sorted first overall) still lands in the backlog
        // group — the sort never crosses the section boundary.
        var state = model(
            tasks: [
                makeTask(id: 1, title: "Zulu"),
                makeTask(id: 2, title: "Alpha", tags: ["#backlog"]),
                makeTask(id: 3, title: "Mango"),
                makeTask(id: 4, title: "Zebra", tags: ["#backlog"])
            ],
            sortField: "title"
        )

        // visible: Alpha(2), Mango(3), Zebra(4), Zulu(1)
        XCTAssertEqual(state.visibleTasks.map { $0.id }, [2, 3, 4, 1])
        // normal: Mango(3), Zulu(1); backlog: Alpha(2), Zebra(4)
        XCTAssertEqual(state.rows.map { $0.task.id }, [3, 1, 2, 4])
        XCTAssertEqual(state.backlogSectionStart, 2)
        XCTAssertEqual(state.backlogRows, 2)
    }

    func testBacklogRowCountNotAffectedByPinnedAndWorkingGrouping() {
        let state = model(
            tasks: [
                makeTask(id: 1, tags: ["#backlog", "#pin"]),
                makeTask(id: 2, tags: ["#backlog", "#working"]),
                makeTask(id: 3, tags: ["#backlog"])
            ],
            pinTags: ["#pin"],
            agentTags: ["#working"]
        )

        XCTAssertEqual(state.rows.map { $0.task.id }, [1, 2, 3])
        XCTAssertEqual(state.backlogSectionStart, 0)
        XCTAssertEqual(state.backlogRows, 3)
        // Pinned backlog row keeps the pinned flag and comes first within the group.
        XCTAssertTrue(state.rows[0].pinned)
        XCTAssertFalse(state.rows[0].working)
        XCTAssertFalse(state.rows[1].pinned)
        XCTAssertTrue(state.rows[1].working)
        XCTAssertFalse(state.rows[2].pinned)
        XCTAssertFalse(state.rows[2].working)
    }

    func testVisibleTasksKeepsSortSemanticsWithBacklogVisible() {
        let state = model(
            tasks: [
                makeTask(id: 1, title: "Zulu", tags: ["#backlog"]),
                makeTask(id: 2, title: "Alpha"),
                makeTask(id: 3, title: "Mango")
            ],
            sortField: "title"
        )

        XCTAssertEqual(state.visibleTasks.map { $0.title }, ["Alpha", "Mango", "Zulu"])
        // ...while the flat rows group normal first.
        XCTAssertEqual(state.rows.map { $0.task.id }, [2, 3, 1])
    }
}

// MARK: - UIFrameDerived (single-pass derived frame data)

final class UIFrameDerivedTests: XCTestCase {
    /// Builds a mixed state: normal rows (pinned + working + rest) and a
    /// backlog section, sorted by title, with an active search filter.
    private func richState(selection: Int = 0, searchText: String = "") -> TaskUI {
        var state = TaskUI()
        state.tasks = [
            makeTask(id: 1, title: "Zulu normal pinned", tags: ["#pin"]),
            makeTask(id: 2, title: "Mango normal working", tags: ["#working"]),
            makeTask(id: 3, title: "Apple normal rest"),
            makeTask(id: 4, title: "Avocado backlog pinned", tags: ["#backlog", "#pin"]),
            makeTask(id: 5, title: "Badger backlog rest", tags: ["#backlog"])
        ]
        state.sortField = "title"
        state.pinTags = ["#pin"]
        state.agentTags = ["#working"]
        state.backlogTags = ["#backlog"]
        state.showBacklog = true
        state.searchText = searchText
        state.selection = selection
        return state
    }

    private func sameRows(_ rowsA: [UIRow], _ rowsB: [UIRow]) -> Bool {
        rowsA.count == rowsB.count && rowsA.enumerated().allSatisfy { index, row in
            row.task.id == rowsB[index].task.id && row.pinned == rowsB[index].pinned && row.working == rowsB[index].working
        }
    }

    func testDerivedMatchesEveryAccessorValue() {
        let state = richState(selection: 2)
        let derived = uiFrameDerived(model: state)

        XCTAssertEqual(derived.visibleTasks.map { $0.id }, state.visibleTasks.map { $0.id })
        XCTAssertTrue(sameRows(derived.rows, state.rows))
        XCTAssertEqual(derived.count, state.count)
        XCTAssertEqual(derived.backlogSectionStart, state.backlogSectionStart)
        XCTAssertEqual(derived.backlogRows, state.backlogRows)
        XCTAssertEqual(derived.pinCount, state.rows.filter { $0.pinned }.count)
        XCTAssertEqual(derived.selectedTask?.id, state.selectedTask?.id)
    }

    func testDerivedRowsAreIdenticalWithAndWithoutSearchFilter() {
        let plain = richState(selection: 0)
        let filtered = richState(selection: 0, searchText: "backlog")

        let plainDerived = uiFrameDerived(model: plain)
        XCTAssertEqual(plainDerived.visibleTasks.count, 5)

        let filteredDerived = uiFrameDerived(model: filtered)
        // Search keeps only the two backlog tasks.
        XCTAssertEqual(filteredDerived.visibleTasks.map { $0.id }, [4, 5])
        XCTAssertEqual(filteredDerived.rows.map { $0.task.id }, [4, 5])
        XCTAssertEqual(filteredDerived.backlogSectionStart, 0)
        XCTAssertEqual(filteredDerived.backlogRows, 2)
        // Normal rows never leak into the backlog view of a filtered state.
        XCTAssertTrue(filteredDerived.rows.allSatisfy { isBacklogTask($0.task, backlogTags: filtered.backlogTags) })
    }

    func testBacklogSectionBoundaryIsConsistentWithRows() {
        let state = richState()
        let derived = uiFrameDerived(model: state)

        XCTAssertEqual(derived.backlogSectionStart, 3)
        XCTAssertEqual(derived.backlogRows, 2)
        guard let boundary = derived.backlogSectionStart else {
            XCTFail("expected a backlog section boundary")
            return
        }
        // Rows before the boundary are normal; from it on, backlog.
        XCTAssertEqual(derived.rows.count, 5)
        XCTAssertTrue(derived.rows[..<boundary].allSatisfy { !isBacklogTask($0.task, backlogTags: state.backlogTags) })
        XCTAssertTrue(derived.rows[boundary...].allSatisfy { isBacklogTask($0.task, backlogTags: state.backlogTags) })
    }

    func testDerivedNilSectionWhenBacklogHiddenOrEmpty() {
        var state = richState()
        state.showBacklog = false
        let hidden = uiFrameDerived(model: state)
        XCTAssertNil(hidden.backlogSectionStart)
        XCTAssertEqual(hidden.backlogRows, 0)

        var empty = richState()
        empty.tasks = []
        let emptyDerived = uiFrameDerived(model: empty)
        XCTAssertNil(emptyDerived.backlogSectionStart)
        XCTAssertEqual(emptyDerived.count, 0)
        XCTAssertNil(emptyDerived.selectedTask)
    }

    func testDerivedSelectedTaskFollowsSelectionClamping() {
        var state = richState(selection: 4)
        let clamped = uiFrameDerived(model: state)
        XCTAssertEqual(clamped.selectedTask?.id, 5) // rows: [1, 2, 3, 4, 5] — backlog section

        state.selection = 99
        let outOfRange = uiFrameDerived(model: state)
        XCTAssertNil(outOfRange.selectedTask)

        state.selection = 0
        let atStart = uiFrameDerived(model: state)
        XCTAssertEqual(atStart.selectedTask?.id, 1) // pinned normal row first
    }

    func testEnsureSelectionVisibleUsesDerivedRows() {
        var state = richState(selection: 4)
        let derived = uiFrameDerived(model: state)
        state.ensureSelectionVisible(viewportRows: 3, derived: derived)
        // The rows are identical to the model's own; clamping matches the
        // model-local path.
        var local = richState(selection: 4)
        local.ensureSelectionVisible(viewportRows: 3)
        XCTAssertEqual(state.selection, local.selection)
        XCTAssertEqual(state.scrollOffset, local.scrollOffset)
    }
}
