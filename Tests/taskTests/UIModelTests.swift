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
            agentTags: []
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
            agentTags: []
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
            agentTags: []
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
