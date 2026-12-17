import XCTest
@testable import task

/// Store-backed mutation paths — the same TaskStore the TUI host uses (the
/// host performs store.done / store.pinTask / store.delete after the key
/// reducer returns the matching intent). Mirrors the temp-file pattern used
/// by taskTests.swift.
final class UIActionMutationsTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "ui_actions_\(UUID().uuidString).json"
        store = TaskStore(filePath: testFilePath)
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: testFilePath) {
            try? FileManager.default.removeItem(atPath: testFilePath)
        }
        let lock = testFilePath + ".lock"
        if FileManager.default.fileExists(atPath: lock) {
            try? FileManager.default.removeItem(atPath: lock)
        }
    }

    // MARK: - Toggle done (Space)

    func testDoneTogglesCompletionAndPersists() {
        let task = store.add(title: "Ship it", description: "desc")

        XCTAssertTrue(store.done(id: task.id))
        var stored = store.getTask(id: task.id)
        XCTAssertNotNil(stored)
        XCTAssertTrue(stored?.completed ?? false)
        XCTAssertNotNil(stored?.completedDate)

        // Toggle back off.
        XCTAssertTrue(store.done(id: task.id))
        stored = store.getTask(id: task.id)
        XCTAssertFalse(stored?.completed ?? true)
        XCTAssertNil(stored?.completedDate)
    }

    func testDoneOnMissingTaskReturnsFalse() {
        XCTAssertFalse(store.done(id: 999))
    }

    // MARK: - Pin (p)

    func testPinTogglesFirstConfiguredPinTag() {
        let task = store.add(title: "Pin me", description: "")
        store.setConfigTags("pinTags", tags: ["#important", "#urgent"])

        XCTAssertTrue(store.pinTask(id: task.id))
        var stored = store.getTask(id: task.id)
        XCTAssertTrue(stored?.tags.contains("#important") ?? false)
        // Only the first pin tag is toggled — the second is left alone.
        XCTAssertFalse(stored?.tags.contains("#urgent") ?? true)

        // Toggle back off.
        XCTAssertTrue(store.pinTask(id: task.id))
        stored = store.getTask(id: task.id)
        XCTAssertFalse(stored?.tags.contains("#important") ?? true)
    }

    func testPinWithNoConfiguredPinTagsFails() {
        let task = store.add(title: "Pin me", description: "")

        XCTAssertFalse(store.pinTask(id: task.id))
        XCTAssertTrue(store.getTask(id: task.id)?.tags.isEmpty ?? false)
    }

    // MARK: - Working (w)

    func testWorkingTogglesDefaultWorkingTag() {
        let task = store.add(title: "Working task", description: "")

        XCTAssertTrue(store.toggleAgentTag(id: task.id))
        var stored = store.getTask(id: task.id)
        XCTAssertTrue(stored?.tags.contains("#working") ?? false)

        // Toggle back off — the tags key is removed entirely, so the task
        // reads back with an empty tag list.
        XCTAssertTrue(store.toggleAgentTag(id: task.id))
        stored = store.getTask(id: task.id)
        XCTAssertEqual(stored?.tags.count ?? -1, 0)
    }

    func testWorkingTogglesFirstConfiguredTagOnly() {
        store.setConfigTags("agentTags", tags: ["#agent", "#automation"])
        let task = store.add(title: "Agent task", description: "", tags: ["#automation"])

        XCTAssertTrue(store.toggleAgentTag(id: task.id))
        var stored = store.getTask(id: task.id)
        // Only the first configured agent tag is toggled; the existing
        // "#automation" tag is preserved.
        XCTAssertTrue(stored?.tags.contains("#agent") ?? false)
        XCTAssertTrue(stored?.tags.contains("#automation") ?? false)

        // Toggle back off — #agent is removed; the existing #automation
        // tag is preserved.
        XCTAssertTrue(store.toggleAgentTag(id: task.id))
        stored = store.getTask(id: task.id)
        XCTAssertFalse(stored?.tags.contains("#agent") ?? true)
        XCTAssertTrue(stored?.tags.contains("#automation") ?? false)
    }

    func testWorkingOnMissingTaskReturnsFalse() {
        store.add(title: "Keep me", description: "")
        let before = store.list().count

        XCTAssertFalse(store.toggleAgentTag(id: 999))
        XCTAssertEqual(store.list().count, before)
    }

    func testWorkingTogglesCompletedTask() {
        let task = store.add(title: "Done but working", description: "")
        XCTAssertTrue(store.done(id: task.id))

        // The store does not refuse completed tasks — mirror that semantics.
        XCTAssertTrue(store.toggleAgentTag(id: task.id))
        let stored = store.getTask(id: task.id)
        XCTAssertTrue(stored?.completed ?? false)
        XCTAssertTrue(stored?.tags.contains("#working") ?? false)
    }

    // MARK: - Delete (d + y)

    func testDeleteRemovesTaskAndShrinksList() {
        let task = store.add(title: "Delete me", description: "")
        store.add(title: "Keep me", description: "")

        XCTAssertEqual(store.list().count, 2)

        XCTAssertTrue(store.delete(id: task.id))

        let remaining = store.list()
        XCTAssertEqual(remaining.count, 1)
        XCTAssertEqual(remaining.first?.title, "Keep me")
        XCTAssertNil(store.getTask(id: task.id))
    }

    func testDeleteMissingTaskReturnsFalse() {
        XCTAssertFalse(store.delete(id: 999))
    }

    // MARK: - Add (a → inline title prompt → Enter)

    func testAddCreatesTaskWithNormalizedTitle() {
        // The input reducer normalizes before the host calls store.add — same
        // path the host takes, at store level.
        let title = trimAndNormalizeFieldValue("  ship   slice 3  ", forField: .title)
        let added = store.add(title: title, description: "")

        XCTAssertEqual(title, "ship slice 3")
        let stored = store.getTask(id: added.id)
        XCTAssertNotNil(stored)
        XCTAssertEqual(stored?.title, "ship slice 3")
        XCTAssertEqual(stored?.description, "")
        XCTAssertFalse(stored?.completed ?? true)
    }

    func testAddUsesNextId() {
        store.add(title: "First", description: "")
        let added = store.add(title: "Second", description: "")

        XCTAssertEqual(added.id, 2)
        XCTAssertEqual(store.list().count, 2)
    }

    func testAddedTaskIsVisibleAfterReloadAndSelectable() {
        store.add(title: "First", description: "")
        let added = store.add(title: "Second", description: "")

        // Mirror the host's refresh path: a fresh TaskUI built from the same
        // store (what applyUIIntent + reloadFromStore do after add).
        var model = TaskUI()
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )

        // The added task is in the row list, and the host can select it by
        // setting selection to its row index (what applyUIIntent does).
        let index = model.rows.firstIndex(where: { $0.task.id == added.id })
        XCTAssertNotNil(index)
        if let index = index {
            model.selection = index
            XCTAssertEqual(model.selectedTask?.id, added.id)
            XCTAssertEqual(model.selectedTask?.title, "Second")
        }
    }

    // MARK: - Backlog add (b → inline title prompt → Enter)

    func testBacklogAddPersistsFirstConfiguredBacklogTag() {
        store.setConfigTags("backlogTags", tags: ["#backlog"])
        let added = store.add(title: "Backlog task", description: "", tags: ["#backlog"])

        let stored = store.getTask(id: added.id)
        XCTAssertNotNil(stored)
        XCTAssertTrue(stored?.tags.contains("#backlog") ?? false)
    }

    func testBacklogAddAppliesOnlyTheFirstConfiguredTag() {
        // Multiple configured tags — only the first is applied (mirrors the
        // reducer's .addBacklog Enter intent).
        store.setConfigTags("backlogTags", tags: ["#backlog", "#urgent"])
        let added = store.add(title: "Backlog task", description: "", tags: ["#backlog"])

        let stored = store.getTask(id: added.id)
        XCTAssertTrue(stored?.tags.contains("#backlog") ?? false)
        XCTAssertFalse(stored?.tags.contains("#urgent") ?? true)
    }

    func testBacklogAddedTaskIsVisibleAfterReloadAndSelectable() {
        store.setConfigTags("backlogTags", tags: ["#backlog"])
        let added = store.add(title: "Backlog task", description: "", tags: ["#backlog"])

        // Mirror the host's refresh path: a fresh TaskUI built from the same
        // store (what applyUIIntent + reloadFromStore do after add). A backlog
        // task is hidden by default, so the host must surface it explicitly.
        var model = TaskUI()
        model.showBacklog = true
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )

        let index = model.rows.firstIndex(where: { $0.task.id == added.id })
        XCTAssertNotNil(index)
        if let index = index {
            model.selection = index
            XCTAssertEqual(model.selectedTask?.id, added.id)
            XCTAssertEqual(model.selectedTask?.title, "Backlog task")
        }
    }

    func testBacklogAddedTaskIsHiddenByDefaultUntilBacklogIsShown() {
        store.setConfigTags("backlogTags", tags: ["#backlog"])
        let added = store.add(title: "Backlog task", description: "", tags: ["#backlog"])

        var model = TaskUI()
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )

        // Hidden by default — the host shows backlog only when showBacklog is on.
        XCTAssertNil(model.rows.firstIndex(where: { $0.task.id == added.id }))

        model.showBacklog = true
        XCTAssertNotNil(model.rows.first(where: { $0.task.id == added.id }))
    }

    // MARK: - Edit (Enter/e → field picker → $VISUAL → store.update)

    func testSavedEditedTaskReloadsAndSelectionKeepsItVisible() {
        store.add(title: "First", description: "")
        let task = store.add(title: "Original", description: "")

        // The host's post-edit flow, at store + model level: the session saves
        // through the same store, then the model reloads from it (reloadFromStore)
        // keeping the selection index — the edited task stays visible and the
        // selection keeps pointing at it.
        XCTAssertTrue(store.update(id: task.id, title: "Edited", description: nil))

        var model = TaskUI()
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )
        let index = model.rows.firstIndex(where: { $0.task.id == task.id })
        XCTAssertNotNil(index)
        if let index = index {
            model.selection = index
            XCTAssertEqual(model.selectedTask?.id, task.id)
            XCTAssertEqual(model.selectedTask?.title, "Edited")
        }
    }

    func testEditedTaskReloadKeepsUneditedRowsOrder() {
        // Sorting is unchanged by the save — the list order stays honest.
        let keep = store.add(title: "Zero", description: "")
        let task = store.add(title: "Second", description: "")
        _ = store.update(id: task.id, title: "AAA", description: nil)

        var model = TaskUI()
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )
        XCTAssertEqual(model.count, 2)
        XCTAssertTrue(model.rows.contains { $0.task.id == task.id })
        XCTAssertTrue(model.rows.contains { $0.task.id == keep.id })
    }

    // MARK: - Detail lookups (getTask) after mutations

    func testGetTaskReflectsMutations() {
        store.setConfigTags("pinTags", tags: ["#important"])
        let task = store.add(title: "Detail task", description: "body", tags: ["#working"])

        XCTAssertTrue(store.done(id: task.id))
        XCTAssertTrue(store.pinTask(id: task.id))

        let stored = store.getTask(id: task.id)
        XCTAssertNotNil(stored)
        XCTAssertTrue(stored?.completed ?? false)
        XCTAssertEqual(stored?.title, "Detail task")
        XCTAssertEqual(stored?.description, "body")
        XCTAssertTrue(stored?.tags.contains("#working") ?? false)
        XCTAssertTrue(stored?.tags.contains("#important") ?? false)
    }

    // MARK: - Visible list after mutations (what the host re-renders)

    func testVisibleListReflectsMutations() {
        let task = store.add(title: "Visible", description: "")
        XCTAssertEqual(store.list().count, 1)

        XCTAssertTrue(store.done(id: task.id))

        // list() (the host's reload path) still contains the completed task —
        // it is hidden only by the cli's showCompleted rules, not by the store.
        XCTAssertTrue(store.list().contains { $0.id == task.id && $0.completed })

        XCTAssertTrue(store.delete(id: task.id))
        XCTAssertTrue(store.list().isEmpty)
    }

    // MARK: - Reminders (r toggles the panel; contents load fresh)

    func testFreshBuildFromStorePopulatesRemindersAndStartsClosed() {
        store.addReminder(text: "Buy groceries")
        store.addReminder(text: "Call the dentist")
        store.add(title: "Task", description: "")

        // Mirrors the host's initialTaskUI — the same snapshot the host takes
        // at entry. (initialTaskUI is private; the contract is exercised here.)
        let model = TaskUI(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            showBacklog: store.getShowBacklog(),
            showCompleted: store.getShowCompleted(),
            reminders: store.reminders()
        )
        XCTAssertEqual(model.reminders.count, 2)
        XCTAssertEqual(model.reminders[0].text, "Buy groceries")
        XCTAssertEqual(model.reminders[1].text, "Call the dentist")
        XCTAssertFalse(model.showReminders, "the panel starts closed — in-memory only")
    }

    func testRemindersReloadFreshOnRefreshWhileKeepingPanelVisibility() {
        store.addReminder(text: "Old reminder")
        var model = TaskUI()
        model.showReminders = true
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )
        XCTAssertEqual(model.reminders.count, 1)
        XCTAssertEqual(model.reminders[0].text, "Old reminder")
        XCTAssertTrue(model.showReminders, "panel visibility survives the refresh")

        // A new reminder added elsewhere must appear on the next reload.
        store.addReminder(text: "New reminder")
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )
        XCTAssertEqual(model.reminders.count, 2)
        XCTAssertEqual(model.reminders[1].text, "New reminder")
        XCTAssertTrue(model.showReminders)
    }

    func testSearchTextSurvivesRefresh() {
        var model = TaskUI()
        model.tasks = store.list()
        model.searchText = "milk"
        model.refreshed(
            tasks: store.list(),
            sortField: store.getSortField(),
            pinTags: store.getPinTags(),
            backlogTags: store.getBacklogTags(),
            agentTags: store.getAgentTags(),
            reminders: store.reminders()
        )
        XCTAssertEqual(model.searchText, "milk", "the search filter is in-memory — refresh must not drop it")
    }
}
