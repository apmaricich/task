import XCTest
@testable import task

final class TaskStoreTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "test_tasks_\(UUID().uuidString).json"
        store = TaskStore(filePath: testFilePath)
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: testFilePath) {
            try? FileManager.default.removeItem(atPath: testFilePath)
        }
    }

    func testInitStore() {
        store.initStore()
        XCTAssertTrue(FileManager.default.fileExists(atPath: testFilePath))
    }

    func testAddTask() {
        let task = store.add(title: "Test Task", description: "Test description")
        XCTAssertEqual(task.id, 1)
        XCTAssertEqual(task.title, "Test Task")
        XCTAssertEqual(task.description, "Test description")
        XCTAssertFalse(task.completed)
        XCTAssertGreaterThan(task.createdDate, 0)
    }

    func testAddMultipleTasks() {
        let task1 = store.add(title: "Task 1", description: "Description 1")
        let task2 = store.add(title: "Task 2", description: "Description 2")

        XCTAssertEqual(task1.id, 1)
        XCTAssertEqual(task2.id, 2)
    }

    func testListTasks() {
        store.add(title: "Task 1", description: "Description 1")
        store.add(title: "Task 2", description: "Description 2")

        let tasks = store.list()
        XCTAssertEqual(tasks.count, 2)
        XCTAssertEqual(tasks[0].id, 1)
        XCTAssertEqual(tasks[1].id, 2)
    }

    func testUpdateTaskTitle() {
        let task = store.add(title: "Old Title", description: "Description")
        store.update(id: task.id, title: "New Title", description: nil)

        let updated = store.list().first { $0.id == task.id }
        XCTAssertEqual(updated?.title, "New Title")
        XCTAssertEqual(updated?.description, "Description")
        XCTAssertNotNil(updated?.updatedDate)
    }

    func testUpdateTaskDescription() {
        let task = store.add(title: "Title", description: "Old Description")
        store.update(id: task.id, title: nil, description: "New Description")

        let updated = store.list().first { $0.id == task.id }
        XCTAssertEqual(updated?.title, "Title")
        XCTAssertEqual(updated?.description, "New Description")
    }

    func testDeleteTask() {
        let task = store.add(title: "Delete me", description: "Description")
        let deleted = store.delete(id: task.id)

        XCTAssertTrue(deleted)
        let tasks = store.list()
        XCTAssertEqual(tasks.count, 0)
    }

    func testDeleteNonExistentTask() {
        let deleted = store.delete(id: 999)
        XCTAssertFalse(deleted)
    }

    func testUpdateNonExistentTask() {
        let updated = store.update(id: 999, title: "New Title", description: "Description")
        XCTAssertFalse(updated)
    }

    func testDoneTask() {
        let task = store.add(title: "To complete", description: "Description")
        let done = store.done(id: task.id)

        XCTAssertTrue(done)
        let completed = store.list().first { $0.id == task.id }
        XCTAssertTrue(completed?.completed ?? false)
        XCTAssertNotNil(completed?.completedDate)
    }

    func testDoneTogglesCompletionStatus() {
        let task = store.add(title: "To complete", description: "Description")
        store.done(id: task.id)

        // First done marks as complete
        let completed = store.list().first { $0.id == task.id }
        XCTAssertTrue(completed?.completed ?? false)
        XCTAssertNotNil(completed?.completedDate)

        // Second done toggles back to uncompleted
        store.done(id: task.id)
        let uncompleted = store.list().first { $0.id == task.id }
        XCTAssertFalse(uncompleted?.completed ?? false)
        XCTAssertNil(uncompleted?.completedDate)
    }

    func testDoneNonExistentTask() {
        let done = store.done(id: 999)
        XCTAssertFalse(done)
    }

    func testSortByCompleted() {
        store.add(title: "Uncompleted 1", description: "")
        store.add(title: "Completed 1", description: "")
        store.add(title: "Uncompleted 2", description: "")

        let task2 = store.list().first { $0.title == "Completed 1" }!
        store.done(id: task2.id)

        store.setConfig(key: "sort", value: "completed")

        let tasks = store.list()
        // Uncompleted should come first
        XCTAssertFalse(tasks[0].completed)
        XCTAssertFalse(tasks[1].completed)
        XCTAssertTrue(tasks[2].completed)
    }

    func testSortByTitle() {
        store.add(title: "C Task", description: "")
        store.add(title: "A Task", description: "")
        store.add(title: "B Task", description: "")

        store.setConfig(key: "sort", value: "title")

        let tasks = store.list()
        XCTAssertEqual(tasks[0].title, "A Task")
        XCTAssertEqual(tasks[1].title, "B Task")
        XCTAssertEqual(tasks[2].title, "C Task")
    }

    func testSortByDescription() {
        store.add(title: "Task 1", description: "C Desc")
        store.add(title: "Task 2", description: "A Desc")
        store.add(title: "Task 3", description: "B Desc")

        store.setConfig(key: "sort", value: "description")

        let tasks = store.list()
        XCTAssertEqual(tasks[0].description, "A Desc")
        XCTAssertEqual(tasks[1].description, "B Desc")
        XCTAssertEqual(tasks[2].description, "C Desc")
    }

    func testSortById() {
        store.add(title: "Task 3", description: "")
        store.add(title: "Task 1", description: "")
        store.add(title: "Task 2", description: "")

        store.setConfig(key: "sort", value: "id")

        let tasks = store.list()
        XCTAssertEqual(tasks[0].id, 1)
        XCTAssertEqual(tasks[1].id, 2)
        XCTAssertEqual(tasks[2].id, 3)
    }

    func testCompletedSortSecondaryOrder() {
        // Create tasks with different completion times
        store.add(title: "Completed Last", description: "")
        store.add(title: "Completed First", description: "")
        store.add(title: "Uncompleted Old", description: "")
        store.add(title: "Uncompleted New", description: "")

        let completed1 = store.list().first { $0.title == "Completed First" }!
        store.done(id: completed1.id)

        // Small delay to ensure different timestamps
        Thread.sleep(forTimeInterval: 0.1)

        let completed2 = store.list().first { $0.title == "Completed Last" }!
        store.done(id: completed2.id)

        store.setConfig(key: "sort", value: "completed")

        let tasks = store.list()
        // Uncompleted should be sorted by oldest createdDate first
        XCTAssertEqual(tasks[0].title, "Uncompleted Old")
        XCTAssertEqual(tasks[1].title, "Uncompleted New")
        // Completed should be sorted by most recent completedDate first
        XCTAssertEqual(tasks[2].title, "Completed Last")
        XCTAssertEqual(tasks[3].title, "Completed First")
    }

    func testGetSortField() {
        XCTAssertEqual(store.getSortField(), "completed")

        store.setConfig(key: "sort", value: "title")
        XCTAssertEqual(store.getSortField(), "title")
    }

    func testGetDisplayLimit() {
        XCTAssertEqual(store.getDisplayLimit(), 0)

        store.setConfig(key: "displayLimit", value: "5")
        XCTAssertEqual(store.getDisplayLimit(), 5)
    }

    func testSetConfigString() {
        store.setConfig(key: "sort", value: "title")
        XCTAssertEqual(store.getSortField(), "title")
    }

    func testSetConfigInteger() {
        store.setConfig(key: "displayLimit", value: "10")
        XCTAssertEqual(store.getDisplayLimit(), 10)
    }

    func testTaskCreatedDateFormatted() {
        let task = store.add(title: "Test", description: "")
        let formatted = task.createdDateFormatted()
        // Should match format yyyy-MM-dd HH:mm:ss
        XCTAssertGreaterThan(formatted.count, 0)
    }

    func testPersistence() {
        // Create store, add tasks, then recreate store
        store.add(title: "Persistent Task", description: "Description")

        let newStore = TaskStore(filePath: testFilePath)
        let tasks = newStore.list()

        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks[0].title, "Persistent Task")
    }

    func testUpdateSetsUpdatedDate() {
        let task = store.add(title: "Original", description: "")
        XCTAssertEqual(task.updatedDate, nil)

        store.update(id: task.id, title: "Updated", description: nil)
        let updated = store.list().first { $0.id == task.id }!
        XCTAssertNotNil(updated.updatedDate)
    }

    func testGetTask() {
        let task = store.add(title: "Get Test", description: "Test description")
        let retrieved = store.getTask(id: task.id)

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.title, "Get Test")
        XCTAssertEqual(retrieved?.description, "Test description")
        XCTAssertEqual(retrieved?.id, task.id)
    }

    func testGetTaskNonExistent() {
        let retrieved = store.getTask(id: 999)
        XCTAssertNil(retrieved)
    }

    func testPrompt() {
        // Test that prompt returns empty string when no input is provided
        let result = prompt("Test: ")
        // We can't easily test interactive input in unit tests, so just verify
        // the function can be called without crashing
        XCTAssert(result is String)
    }

    func testGetConfig() {
        store.setConfig(key: "sort", value: "title")
        store.setConfig(key: "displayLimit", value: "10")

        let config = store.getConfig()
        XCTAssertEqual(config["sort"] as? String, "title")
        XCTAssertEqual(config["displayLimit"] as? Int, 10)
    }

    func testGetConfigEmpty() {
        let config = store.getConfig()
        // Default config should have sort field
        XCTAssertEqual(config["sort"] as? String, "completed")
    }

    // MARK: - Task Counting Tests (for list header)

    func testCountUncompletedTasks() {
        store.add(title: "Uncompleted 1", description: "")
        store.add(title: "Completed 1", description: "")
        let completedTask = store.list().first { $0.title == "Completed 1" }!
        store.done(id: completedTask.id)
        store.add(title: "Uncompleted 2", description: "")

        let tasks = store.list()
        let uncompletedCount = tasks.filter { !$0.completed }.count
        XCTAssertEqual(uncompletedCount, 2)
    }

    func testCountCompletedTasks() {
        store.add(title: "Task 1", description: "")
        store.add(title: "Task 2", description: "")
        store.add(title: "Task 3", description: "")

        let tasks = store.list()
        for task in tasks.prefix(2) {
            store.done(id: task.id)
        }

        let completedCount = store.list().filter { $0.completed }.count
        XCTAssertEqual(completedCount, 2)
    }

    func testCountsWithNoTasks() {
        let tasks = store.list()
        let uncompletedCount = tasks.filter { !$0.completed }.count
        let completedCount = tasks.filter { $0.completed }.count
        XCTAssertEqual(uncompletedCount, 0)
        XCTAssertEqual(completedCount, 0)
    }

    func testCountsAfterMixedOperations() {
        // Add 4 tasks, complete 1, delete 1
        store.add(title: "A", description: "")
        store.add(title: "B", description: "")
        store.add(title: "C", description: "")
        store.add(title: "D", description: "")

        let taskB = store.list().first { $0.title == "B" }!
        store.done(id: taskB.id)

        let taskC = store.list().first { $0.title == "C" }!
        store.delete(id: taskC.id)

        let tasks = store.list()
        let uncompletedCount = tasks.filter { !$0.completed }.count
        let completedCount = tasks.filter { $0.completed }.count

        XCTAssertEqual(tasks.count, 3)
        XCTAssertEqual(uncompletedCount, 2)
        XCTAssertEqual(completedCount, 1)
    }

    func testBacklogTasksExcludedFromCounts() {
        store.add(title: "Regular uncompleted", description: "")
        store.add(title: "Regular completed", description: "")
        let completed = store.list().first { $0.title == "Regular completed" }!
        store.done(id: completed.id)

        store.add(title: "Backlog uncompleted", description: "", tags: ["#backlog"])
        store.add(title: "Backlog completed", description: "", tags: ["#backlog"])
        let backlogCompleted = store.list().first { $0.title == "Backlog completed" }!
        store.done(id: backlogCompleted.id)

        store.setConfigTags("backlogTags", tags: ["#backlog"])

        let tasks = store.list()
        let nonBacklogTasks = tasks.filter { task in
            let backlogTags = store.getBacklogTags()
            if backlogTags.isEmpty { return true }
            return !task.tags.contains(where: { backlogTags.contains($0) })
        }

        // Non-backlog tasks should be 2 (1 uncompleted, 1 completed)
        XCTAssertEqual(nonBacklogTasks.count, 2)
        XCTAssertEqual(nonBacklogTasks.filter { !$0.completed }.count, 1)
        XCTAssertEqual(nonBacklogTasks.filter { $0.completed }.count, 1)

        // Total tasks should be 4
        XCTAssertEqual(tasks.count, 4)

        // Backlog count
        let backlogCount = tasks.count - nonBacklogTasks.count
        XCTAssertEqual(backlogCount, 2)
    }

    func testBacklogCountWithNoBacklogTasks() {
        store.add(title: "Regular task", description: "")
        store.setConfigTags("backlogTags", tags: ["#backlog"])

        let tasks = store.list()
        let nonBacklogTasks = tasks.filter { task in
            let backlogTags = store.getBacklogTags()
            if backlogTags.isEmpty { return true }
            return !task.tags.contains(where: { backlogTags.contains($0) })
        }

        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(nonBacklogTasks.count, 1)
        XCTAssertEqual(tasks.count - nonBacklogTasks.count, 0)
    }

    func testGetShowCompletedDefault() {
        let showCompleted = store.getShowCompleted()
        XCTAssertTrue(showCompleted)
    }

    func testGetShowCompletedDisabled() {
        store.setConfig(key: "showCompleted", value: "false")
        let showCompleted = store.getShowCompleted()
        XCTAssertFalse(showCompleted)
    }

    // MARK: - Track Task Tests

    func testTrackTaskCreatesAndCompletes() {
        let task = store.track(title: "Tracked Task", description: "Description")
        XCTAssertTrue(task.completed)
        XCTAssertNotNil(task.completedDate)
        XCTAssertEqual(task.id, 1)
    }

    func testTrackTaskWithTags() {
        let task = store.track(title: "Tracked", description: "", tags: ["#tag"])
        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.completed ?? false)
        XCTAssertEqual(retrieved?.tags, ["#tag"])
    }

    // MARK: - Ready Task Tests

    func testReadyTaskRemovesBacklogTag() {
        let task = store.add(title: "Test", description: "", tags: ["#backlog"])
        store.setConfigTags("backlogTags", tags: ["#backlog", "#someday"])

        let result = store.readyTask(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.isEmpty ?? true)
    }

    func testReadyTaskKeepsNonBacklogTags() {
        let task = store.add(title: "Test", description: "", tags: ["#backlog", "#important"])
        store.setConfigTags("backlogTags", tags: ["#backlog"])

        let result = store.readyTask(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags, ["#important"])
    }

    func testReadyTaskNonExistent() {
        store.setConfigTags("backlogTags", tags: ["#backlog"])
        let result = store.readyTask(id: 999)
        XCTAssertFalse(result)
    }

    // MARK: - Pin Task Tests

    func testGetPinTagsEmpty() {
        let pinTags = store.getPinTags()
        XCTAssertTrue(pinTags.isEmpty)
    }

    func testGetPinTagsConfigured() {
        store.setConfigTags("pinTags", tags: ["#important", "#urgent"])
        let pinTags = store.getPinTags()
        XCTAssertEqual(pinTags.count, 2)
        XCTAssertTrue(pinTags.contains("#important"))
        XCTAssertTrue(pinTags.contains("#urgent"))
    }

    func testPinTaskAddsTag() {
        let task = store.add(title: "Test", description: "")
        store.setConfigTags("pinTags", tags: ["#important"])

        let result = store.pinTask(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags, ["#important"])
    }

    func testUnpinTaskRemovesTag() {
        let task = store.add(title: "Test", description: "", tags: ["#important"])
        store.setConfigTags("pinTags", tags: ["#important", "#urgent"])

        let result = store.pinTask(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.isEmpty ?? true)
    }

    func testPinTaskNonExistent() {
        store.setConfigTags("pinTags", tags: ["#important"])
        let result = store.pinTask(id: 999)
        XCTAssertFalse(result)
    }

    func testPinTaskNoPinTagsConfigured() {
        let task = store.add(title: "Test", description: "")
        let result = store.pinTask(id: task.id)
        XCTAssertFalse(result)
    }

    func testPinTaskRemovesAllPinTags() {
        let task = store.add(title: "Test", description: "", tags: ["#important", "#urgent", "#other"])
        store.setConfigTags("pinTags", tags: ["#important", "#urgent"])

        let result = store.pinTask(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        // Toggles first pin tag: #important present so removed, #urgent absent so added
        XCTAssertEqual(retrieved?.tags, ["#urgent", "#other"])
    }

    // MARK: - Agent Tag Tests

    func testGetAgentTagsEmpty() {
        let agentTags = store.getAgentTags()
        XCTAssertEqual(agentTags, ["#working"])
    }

    func testGetAgentTagsConfigured() {
        store.setConfigTags("agentTags", tags: ["#agent", "#automation"])
        let agentTags = store.getAgentTags()
        XCTAssertEqual(agentTags.count, 2)
        XCTAssertTrue(agentTags.contains("#agent"))
        XCTAssertTrue(agentTags.contains("#automation"))
    }

    func testGetAgentTagsLowercase() {
        store.setConfigTags("agentTags", tags: ["#agent", "#auto"])
        let agentTags = store.getAgentTags()
        XCTAssertEqual(agentTags, ["#agent", "#auto"])
    }

    func testDisplayTaskWithAgentTagShowsOrangeAndGreen() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Agent task", description: "", tags: ["#agent"])
        store.setConfigTags("agentTags", tags: ["#agent"])

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: ["#agent"],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: [task], options: options)
        }

        // Orange 208 color code for agent task content
        XCTAssertTrue(captured.contains("\u{1b}[38;5;208m"), "Agent task should use orange color code")
        // Green for the ">" indicator
        XCTAssertTrue(captured.contains("\u{1b}[32m>"), "Agent task should have green '>' indicator")
        XCTAssertTrue(captured.contains("Agent task"), "Agent task title should be displayed")
    }

    func testDisplayTaskWithoutAgentTagNoOrangeOrArrow() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Regular task", description: "", tags: ["#normal"])

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: ["#agent"],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: [task], options: options)
        }

        // Regular task should not have the orange agent color code
        XCTAssertFalse(captured.contains("\u{1b}[38;5;208m"), "Regular task should not use agent orange")
        XCTAssertFalse(captured.contains("\u{1b}[32m>"), "Regular task should not have '>' indicator")
        XCTAssertTrue(captured.contains("Regular task"), "Regular task title should be displayed")
    }

    func testDisplayListOmitsAgentTagsButKeepsHighlights() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Agent work", description: "", tags: ["#agent", "#other"])

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: ["#agent"],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: [task], options: options)
        }
        // Agent tag must not appear as cyan text
        XCTAssertFalse(captured.contains("#agent"), "Agent tag should not be printed in list output")
        // Other tags still shown
        XCTAssertTrue(captured.contains("#other"), "Non-agent tag should still be displayed")
        // Highlight and indicator unchanged
        XCTAssertTrue(captured.contains("\u{1b}[38;5;208m"), "Agent task should use orange color code")
        XCTAssertTrue(captured.contains("\u{1b}[32m>"), "Agent task should have green '>' indicator")
        XCTAssertTrue(captured.contains("Agent work"), "Agent task title should be displayed")
    }

    func testDisplayListTagDisplayLimitAppliesToNonAgentTags() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Many tags", description: "", tags: ["#t1", "#t2", "#t3", "#t4", "#agent"])

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 3,
            pinTags: [],
            agentTags: ["#agent"],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: [task], options: options)
        }

        // Agent tag omitted; first 3 non-agent tags shown with truncation marker
        XCTAssertFalse(captured.contains("#agent"), "Agent tag should not be printed")
        XCTAssertTrue(captured.contains("#t1"), "First non-agent tag should be displayed")
        XCTAssertTrue(captured.contains("#t2"), "Second non-agent tag should be displayed")
        XCTAssertTrue(captured.contains("#t3"), "Third non-agent tag should be displayed")
        XCTAssertFalse(captured.contains("#t4"), "Fourth non-agent tag should be truncated")
        XCTAssertTrue(captured.contains("..."), "Truncation marker should be shown")
    }

    func testDisplayListNonAgentTaskUnchangedWithAgentTagsConfig() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Regular task", description: "", tags: ["#one", "#two"])

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: ["#agent"],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: [task], options: options)
        }

        XCTAssertTrue(captured.contains("#one"), "First tag should be displayed")
        XCTAssertTrue(captured.contains("#two"), "Second tag should be displayed")
        XCTAssertFalse(captured.contains("\u{1b}[38;5;208m"), "Non-agent task should not use orange")
        XCTAssertFalse(captured.contains("\u{1b}[32m>"), "Non-agent task should not have '>' indicator")
        XCTAssertTrue(captured.contains("Regular task"), "Regular task title should be displayed")
    }

    func testToggleAgentTagAddsTag() {
        let task = store.add(title: "Test", description: "")

        let result = store.toggleAgentTag(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags, ["#working"])
    }

    func testToggleAgentTagRemovesTag() {
        let task = store.add(title: "Test", description: "", tags: ["#working"])

        let result = store.toggleAgentTag(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.isEmpty ?? true)
    }

    func testToggleAgentTagConfigured() {
        store.setConfigTags("agentTags", tags: ["#agent", "#automation"])
        let task = store.add(title: "Test", description: "", tags: ["#automation"])

        let result = store.toggleAgentTag(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        // First configured tag #agent toggled ON (appended), #automation preserved
        XCTAssertEqual(retrieved?.tags, ["#automation", "#agent"])
    }

    func testToggleAgentTagNonExistent() {
        let result = store.toggleAgentTag(id: 999)
        XCTAssertFalse(result)
    }

    func testToggleAgentTagConfiguredRemovesFirstOnly() {
        store.setConfigTags("agentTags", tags: ["#agent", "#automation"])
        let task = store.add(title: "Test", description: "", tags: ["#agent", "#other"])

        let result = store.toggleAgentTag(id: task.id)
        XCTAssertTrue(result)

        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags, ["#other"])
    }

    // MARK: - Backlog Tag Tests

    func testGetBacklogTagsEmpty() {
        let backlogTags = store.getBacklogTags()
        XCTAssertTrue(backlogTags.isEmpty)
    }

    func testGetBacklogTagsConfigured() {
        store.setConfigTags("backlogTags", tags: ["#backlog", "#someday"])
        let backlogTags = store.getBacklogTags()
        XCTAssertEqual(backlogTags.count, 2)
        XCTAssertTrue(backlogTags.contains("#backlog"))
        XCTAssertTrue(backlogTags.contains("#someday"))
    }

    func testGetShowBacklogDefault() {
        let showBacklog = store.getShowBacklog()
        XCTAssertFalse(showBacklog)
    }

    func testGetShowBacklogEnabled() {
        store.setConfig(key: "showBacklog", value: "true")
        let showBacklog = store.getShowBacklog()
        XCTAssertTrue(showBacklog)
    }

    // MARK: - Config Command Tests

    func testConfigAddNewKey() {
        handleConfig(store: store, args: ["id": "fun", "value": "is good"])
        let config = store.getConfig()
        XCTAssertEqual(config["fun"] as? String, "is good")
    }

    func testConfigOverwriteNonListValue() {
        handleConfig(store: store, args: ["id": "fun", "value": "is good"])
        handleConfig(store: store, args: ["id": "fun", "value": "is bad"])
        let config = store.getConfig()
        XCTAssertEqual(config["fun"] as? String, "is bad")
    }

    func testConfigToggleInListAdd() {
        // First create the list
        store.setConfig(key: "fish", value: ["#salmon"])

        // Now add to list via config
        handleConfig(store: store, args: ["id": "fish", "value": "#carp"])
        let config = store.getConfig()
        let fish = config["fish"] as? [String]
        XCTAssertEqual(fish?.count, 2)
        XCTAssertTrue(fish?.contains("#salmon") ?? false)
        XCTAssertTrue(fish?.contains("#carp") ?? false)
    }

    func testConfigToggleInListRemove() {
        // Create list with two items
        store.setConfig(key: "fish", value: ["#salmon", "#carp"])

        // Toggle to remove #carp
        handleConfig(store: store, args: ["id": "fish", "value": "#carp"])
        let config = store.getConfig()
        let fish = config["fish"] as? [String]
        XCTAssertEqual(fish?.count, 1)
        XCTAssertTrue(fish?.contains("#salmon") ?? false)
        XCTAssertFalse(fish?.contains("#carp") ?? false)
    }

    func testConfigListsConfigCreatesList() {
        // Initialize store to get the "lists" config
        store.initStore()

        // Add a command via config - should create a list
        handleConfig(store: store, args: ["id": "command", "value": "feature"])
        let config = store.getConfig()
        let commands = config["command"] as? [String]
        XCTAssertEqual(commands?.count, 1)
        XCTAssertEqual(commands?.first, "feature")
    }

    func testConfigListsConfigToggle() {
        // Initialize store
        store.initStore()

        // Add first command
        handleConfig(store: store, args: ["id": "command", "value": "feature"])

        // Add second command
        handleConfig(store: store, args: ["id": "command", "value": "bug"])
        let config = store.getConfig()
        let commands = config["command"] as? [String]
        XCTAssertEqual(commands?.count, 2)
        XCTAssertTrue(commands?.contains("feature") ?? false)
        XCTAssertTrue(commands?.contains("bug") ?? false)

        // Toggle to remove feature
        handleConfig(store: store, args: ["id": "command", "value": "feature"])
        let config2 = store.getConfig()
        let commands2 = config2["command"] as? [String]
        XCTAssertEqual(commands2?.count, 1)
        XCTAssertEqual(commands2?.first, "bug")
    }

    // MARK: - Dynamic Command Tests

    func testGetCommandsEmpty() {
        let commands = store.getCommands()
        XCTAssertTrue(commands.isEmpty)
    }

    func testGetCommandsFromList() {
        store.setConfig(key: "command", value: ["feature", "bug"])
        let commands = store.getCommands()
        XCTAssertEqual(commands.count, 2)
        XCTAssertTrue(commands.contains("feature"))
        XCTAssertTrue(commands.contains("bug"))
    }

    func testGetCommandsFromStringFallback() {
        store.setConfig(key: "command", value: "feature")
        let commands = store.getCommands()
        XCTAssertEqual(commands.count, 1)
        XCTAssertEqual(commands.first, "feature")
    }

    // MARK: - Tag Toggle Tests

    func testToggleAddsNewTag() {
        let task = store.add(title: "Task", description: "")
        store.update(id: task.id, title: nil, description: nil, tags: ["#newtag"])

        let updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.tags, ["#newtag"])
    }

    func testToggleRemovesExistingTag() {
        let task = store.add(title: "Task", description: "", tags: ["#existing"])
        store.update(id: task.id, title: nil, description: nil, tags: ["#existing"])

        let updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.tags, [])
    }

    func testToggleMultipleTagsIndependently() {
        let task = store.add(title: "Task", description: "", tags: ["#one", "#two"])
        store.update(id: task.id, title: nil, description: nil, tags: ["#one", "#three"])

        let updated = store.getTask(id: task.id)
        // #one is removed (toggled), #two is kept, #three is added
        XCTAssertEqual(updated?.tags.sorted(), ["#three", "#two"].sorted())
    }

    func testToggleMixedAddAndRemove() {
        let task = store.add(title: "Task", description: "", tags: ["#remove", "#keep"])
        store.update(id: task.id, title: nil, description: nil, tags: ["#remove", "#add"])

        let updated = store.getTask(id: task.id)
        // #remove is toggled off, #keep is preserved, #add is toggled on
        XCTAssertEqual(updated?.tags.sorted(), ["#add", "#keep"].sorted())
    }

    func testToggleOnTaskWithNoExistingTags() {
        let task = store.add(title: "Task", description: "")
        store.update(id: task.id, title: nil, description: nil, tags: ["#firsttag"])

        let updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.tags, ["#firsttag"])
    }

    func testToggleRemovesAllTags() {
        let task = store.add(title: "Task", description: "", tags: ["#tag1", "#tag2", "#tag3"])
        store.update(id: task.id, title: nil, description: nil, tags: ["#tag1", "#tag2", "#tag3"])

        let updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.tags, [])
    }

    func testToggleSameTagTwiceReturnsToOriginal() {
        let task = store.add(title: "Task", description: "", tags: ["#original"])

        // First toggle: add #newtag, remove #original
        store.update(id: task.id, title: nil, description: nil, tags: ["#original", "#newtag"])
        var updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.tags, ["#newtag"])

        // Second toggle: add #original back, remove #newtag
        store.update(id: task.id, title: nil, description: nil, tags: ["#original", "#newtag"])
        updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.tags, ["#original"])
    }

    func testToggleWithFieldUpdates() {
        let task = store.add(title: "Original Title", description: "Original Description", tags: ["#tag1"])

        store.update(id: task.id, title: "New Title", description: "New Description", tags: ["#tag1", "#tag2"])

        let updated = store.getTask(id: task.id)
        XCTAssertEqual(updated?.title, "New Title")
        XCTAssertEqual(updated?.description, "New Description")
        XCTAssertEqual(updated?.tags, ["#tag2"])
        XCTAssertNotNil(updated?.updatedDate)
    }

    func testToggleOnNonExistentTask() {
        let result = store.update(id: 999, title: nil, description: nil, tags: ["#tag"])
        XCTAssertFalse(result)
    }

    // MARK: - Tags Command Tests

    func testTagsCount() {
        store.add(title: "Task 1", description: "", tags: ["#backlog"])
        store.add(title: "Task 2", description: "", tags: ["#important"])
        store.add(title: "Task 3", description: "", tags: ["#backlog"])
        store.add(title: "Task 4", description: "", tags: ["#backlog", "#important"])

        let tasks = store.list()
        var tagCounts: [String: Int] = [:]
        for task in tasks {
            for tag in task.tags {
                if let count = tagCounts[tag] {
                    tagCounts[tag] = count + 1
                } else {
                    tagCounts[tag] = 1
                }
            }
        }

        XCTAssertEqual(tagCounts["#backlog"], 3)
        XCTAssertEqual(tagCounts["#important"], 2)
        XCTAssertEqual(tagCounts.count, 2)
    }

    func testTagsEmpty() {
        let tasks = store.list()
        var tagCounts: [String: Int] = [:]
        for task in tasks {
            for tag in task.tags {
                if let count = tagCounts[tag] {
                    tagCounts[tag] = count + 1
                } else {
                    tagCounts[tag] = 1
                }
            }
        }

        XCTAssertTrue(tagCounts.isEmpty)
    }

    // MARK: - View Command Tests

    func testViewFiltersByTag() {
        store.add(title: "Task 1", description: "", tags: ["#backlog"])
        store.add(title: "Task 2", description: "", tags: ["#important"])
        store.add(title: "Task 3", description: "", tags: ["#backlog"])

        let viewTasks = store.list().filter { task in
            task.tags.contains("#backlog")
        }

        XCTAssertEqual(viewTasks.count, 2)
        XCTAssertEqual(viewTasks[0].title, "Task 1")
        XCTAssertEqual(viewTasks[1].title, "Task 3")
    }

    func testViewReturnsEmptyForMissingTag() {
        store.add(title: "Task 1", description: "", tags: ["#backlog"])

        let viewTasks = store.list().filter { task in
            task.tags.contains("#feature")
        }

        XCTAssertTrue(viewTasks.isEmpty)
    }

    func testViewCapitalizesTagName() {
        let tagName = "backlog"
        let capitalized = tagName.capitalized
        XCTAssertEqual(capitalized, "Backlog")
    }

    func testViewHandlesTagWithHash() {
        // Tags with hash should work the same as without
        let tag = "#backlog"
        let viewTasks = store.list().filter { task in
            task.tags.contains(tag)
        }

        XCTAssertTrue(viewTasks.isEmpty)
    }

    // MARK: - Reminder Tests

    func testAddReminderAppearsInList() {
        let reminder = store.addReminder(text: "Buy groceries")
        XCTAssertEqual(reminder.id, 1)
        XCTAssertEqual(reminder.text, "Buy groceries")

        let reminders = store.reminders()
        XCTAssertEqual(reminders.count, 1)
        XCTAssertEqual(reminders[0].text, "Buy groceries")
    }

    func testReminderIdsAutoIncrement() {
        let first = store.addReminder(text: "First reminder")
        let second = store.addReminder(text: "Second reminder")

        XCTAssertEqual(first.id, 1)
        XCTAssertEqual(second.id, 2)
    }

    func testDeleteReminderById() {
        let reminder = store.addReminder(text: "Delete me")
        XCTAssertEqual(store.reminders().count, 1)

        let deleted = store.deleteReminder(id: reminder.id)
        XCTAssertTrue(deleted)

        let reminders = store.reminders()
        XCTAssertEqual(reminders.count, 0)
    }

    func testDeleteNonExistentReminderReturnsFalse() {
        let deleted = store.deleteReminder(id: 999)
        XCTAssertFalse(deleted)
    }

    func testRemindersEmptyOnNewStore() {
        let reminders = store.reminders()
        XCTAssertEqual(reminders.count, 0)
    }

    func testRemindersPersistAcrossStoreInstances() {
        // Add reminder to first store instance
        store.addReminder(text: "Persistent reminder")

        // Create second instance with same file path
        let newStore = TaskStore(filePath: testFilePath)
        let reminders = newStore.reminders()

        XCTAssertEqual(reminders.count, 1)
        XCTAssertEqual(reminders[0].text, "Persistent reminder")
    }

    // MARK: - Work Command Tests

    func testGetBranchNameWithTag() {
        let task = store.add(title: "Test", description: "", tags: ["#feature"])
        let branchName = getBranchName(task: task, id: task.id)
        XCTAssertEqual(branchName, "feature/1")
    }

    func testGetBranchNameWithNoTags() {
        let task = store.add(title: "Test", description: "")
        let branchName = getBranchName(task: task, id: task.id)
        XCTAssertEqual(branchName, "task/1")
    }

    func testParseWorkIdValid() {
        let id = parseWorkId(args: ["id": "42"])
        XCTAssertEqual(id, 42)
    }

    func testParseWorkIdMissing() {
        let id = parseWorkId(args: [:])
        XCTAssertNil(id)
    }

    func testParseWorkIdInvalid() {
        let id = parseWorkId(args: ["id": "abc"])
        XCTAssertNil(id)
    }

    func testIsGitRepository() {
        // Create a temporary directory, initialize a git repo there, and test
        let tempDir = NSTemporaryDirectory() + "git_test_repo_\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)

        // Initialize a git repo
        let process = Process()
        process.launchPath = "/usr/bin/git"
        process.arguments = ["-C", tempDir, "init"]
        process.launch()
        process.waitUntilExit()

        // Change to the temp dir and test
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        XCTAssertTrue(isGitRepository())

        // Clean up
        try? FileManager.default.changeCurrentDirectoryPath("/")
        try? FileManager.default.removeItem(atPath: tempDir)
    }

    func testAddTasksGitattributesEntryCreatesFile() {
        // Create a temporary directory for testing
        let tempDir = NSTemporaryDirectory() + "gitattributes_test_create_\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)

        // Change to the temp dir
        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)

        // Verify .gitattributes doesn't exist yet
        let gitattributesPath = tempDir + "/.gitattributes"
        XCTAssertFalse(FileManager.default.fileExists(atPath: gitattributesPath))

        // Call the function
        addTasksGitattributesEntry()

        // Verify .gitattributes was created with the correct entry
        XCTAssertTrue(FileManager.default.fileExists(atPath: gitattributesPath))
        let content = try? String(contentsOfFile: gitattributesPath, encoding: .utf8)
        XCTAssertEqual(content, "tasks.json -diff\n")

        // Restore original directory and clean up
        try? FileManager.default.changeCurrentDirectoryPath(originalDir)
        try? FileManager.default.removeItem(atPath: tempDir)
    }

    func testAddTasksGitattributesEntryAppendsToExisting() {
        // Create a temporary directory for testing
        let tempDir = NSTemporaryDirectory() + "gitattributes_test_append_\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)

        // Change to the temp dir
        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)

        // Create .gitattributes with an existing entry
        let gitattributesPath = tempDir + "/.gitattributes"
        try? "other.txt -diff\n".write(toFile: gitattributesPath, atomically: true, encoding: .utf8)

        // Call the function
        addTasksGitattributesEntry()

        // Verify the entry was appended
        let content = try? String(contentsOfFile: gitattributesPath, encoding: .utf8)
        XCTAssertTrue(content!.contains("other.txt -diff\n"))
        XCTAssertTrue(content!.contains("tasks.json -diff\n"))

        // Restore original directory and clean up
        try? FileManager.default.changeCurrentDirectoryPath(originalDir)
        try? FileManager.default.removeItem(atPath: tempDir)
    }

    func testAddTasksGitattributesEntryDoesNotDuplicate() {
        // Create a temporary directory for testing
        let tempDir = NSTemporaryDirectory() + "gitattributes_test_duplicate_\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)

        // Change to the temp dir
        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)

        // Create .gitattributes with the entry already present
        let gitattributesPath = tempDir + "/.gitattributes"
        try? "tasks.json -diff\n".write(toFile: gitattributesPath, atomically: true, encoding: .utf8)

        // Call the function
        addTasksGitattributesEntry()

        // Verify the entry was not duplicated
        let content = try? String(contentsOfFile: gitattributesPath, encoding: .utf8)
        XCTAssertEqual(content, "tasks.json -diff\n")

        // Restore original directory and clean up
        try? FileManager.default.changeCurrentDirectoryPath(originalDir)
        try? FileManager.default.removeItem(atPath: tempDir)
    }

    // MARK: - Branch Name Validation Tests

    func testIsValidBranchName_Alphanumeric() {
        XCTAssertTrue(isValidBranchName("feature1"))
        XCTAssertTrue(isValidBranchName("main"))
        XCTAssertTrue(isValidBranchName("develop"))
        XCTAssertTrue(isValidBranchName("v1.0.0"))
    }

    func testIsValidBranchName_DashUnderscoreSlash() {
        XCTAssertTrue(isValidBranchName("my-feature"))
        XCTAssertTrue(isValidBranchName("my_feature"))
        XCTAssertTrue(isValidBranchName("feature/123"))
        XCTAssertTrue(isValidBranchName("feature/sub/branch"))
    }

    func testIsValidBranchName_InvalidCharacters() {
        XCTAssertFalse(isValidBranchName("branch with spaces"))
        XCTAssertFalse(isValidBranchName("branch&more"))
        XCTAssertFalse(isValidBranchName("branch;cmd"))
        XCTAssertFalse(isValidBranchName("branch|pipe"))
        XCTAssertFalse(isValidBranchName("branch>out"))
        XCTAssertFalse(isValidBranchName("branch<in"))
        XCTAssertFalse(isValidBranchName("branch`cmd`"))
        XCTAssertFalse(isValidBranchName("branch\nnewline"))
    }

    func testIsValidBranchName_Empty() {
        XCTAssertFalse(isValidBranchName(""))
    }

    func testIsValidBranchName_ShellInjectionPatterns() {
        // Patterns that could be used for injection
        XCTAssertFalse(isValidBranchName("$(cmd)"))
        XCTAssertFalse(isValidBranchName("`cmd`"))
        XCTAssertFalse(isValidBranchName("{cmd}"))
        XCTAssertFalse(isValidBranchName("[cmd]"))
        XCTAssertFalse(isValidBranchName("\"cmd\""))
        XCTAssertFalse(isValidBranchName("'cmd'"))
        XCTAssertFalse(isValidBranchName("branch;rm -rf /"))
        XCTAssertFalse(isValidBranchName("branch && echo pwned"))
    }

    // MARK: - Git Command Failure Path Tests

    func testDoesBranchExist_InvalidBranchName() {
        let tempDir = NSTemporaryDirectory() + "test_invalid_branch_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        do {
            _ = try doesBranchExist("branch with spaces")
            XCTFail("Expected invalid branch name error")
        } catch GitError.invalidBranchName(let name) {
            XCTAssertEqual(name, "branch with spaces")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckoutBranch_InvalidBranchName() {
        let tempDir = NSTemporaryDirectory() + "test_invalid_branch_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        do {
            try checkoutBranch("branch with spaces")
            XCTFail("Expected invalid branch name error")
        } catch GitError.invalidBranchName(let name) {
            XCTAssertEqual(name, "branch with spaces")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCreateAndCheckoutBranch_InvalidBranchName() {
        let tempDir = NSTemporaryDirectory() + "test_invalid_branch_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        do {
            try createAndCheckoutBranch("branch with spaces")
            XCTFail("Expected invalid branch name error")
        } catch GitError.invalidBranchName(let name) {
            XCTAssertEqual(name, "branch with spaces")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMergeBranch_InvalidBranchName() {
        let tempDir = NSTemporaryDirectory() + "test_invalid_branch_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        do {
            try mergeBranch("branch with spaces")
            XCTFail("Expected invalid branch name error")
        } catch GitError.invalidBranchName(let name) {
            XCTAssertEqual(name, "branch with spaces")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckoutBranch_FailsToCheckoutNonExistent() {
        let tempDir = NSTemporaryDirectory() + "test_checkout_fail_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        do {
            try checkoutBranch("nonexistent-branch-xyz")
            XCTFail("Expected checkout to fail for non-existent branch")
        } catch GitError.checkoutFailed(let name, _) {
            XCTAssertEqual(name, "nonexistent-branch-xyz")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCreateAndCheckoutBranch_Succeeds() {
        let tempDir = NSTemporaryDirectory() + "test_create_branch_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        do {
            try createAndCheckoutBranch("new-branch-test")
            // Verify the branch was created by checking existence
            let exists = try doesBranchExist("new-branch-test")
            XCTAssertTrue(exists, "Branch should exist after creation")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMergeBranch_Succeeds() {
        let tempDir = NSTemporaryDirectory() + "test_merge_success_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        // Create a branch with a commit
        let branchProcess = Process()
        branchProcess.launchPath = "/usr/bin/git"
        branchProcess.arguments = ["checkout", "-b", "merge-test"]
        branchProcess.currentDirectoryPath = tempDir
        branchProcess.launch()
        branchProcess.waitUntilExit()

        // Add a file and commit
        let fileProcess = Process()
        fileProcess.launchPath = "/usr/bin/git"
        fileProcess.arguments = ["add", "."]
        fileProcess.currentDirectoryPath = tempDir
        fileProcess.launch()
        fileProcess.waitUntilExit()

        let commitProcess = Process()
        commitProcess.launchPath = "/usr/bin/git"
        commitProcess.arguments = ["commit", "-m", "test commit"]
        commitProcess.currentDirectoryPath = tempDir
        commitProcess.launch()
        commitProcess.waitUntilExit()

        // Go back to main
        let checkoutMain = Process()
        checkoutMain.launchPath = "/usr/bin/git"
        checkoutMain.arguments = ["checkout", "main"]
        checkoutMain.currentDirectoryPath = tempDir
        checkoutMain.launch()
        checkoutMain.waitUntilExit()

        do {
            try mergeBranch("merge-test")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMergeMarksTaskCompleted() {
        let tempDir = NSTemporaryDirectory() + "test_merge_\(UUID().uuidString)"
        setupGitRepo(at: tempDir)

        let originalDir = FileManager.default.currentDirectoryPath
        try? FileManager.default.changeCurrentDirectoryPath(tempDir)
        defer {
            try? FileManager.default.changeCurrentDirectoryPath(originalDir)
            try? FileManager.default.removeItem(atPath: tempDir)
        }

        let tasksPath = tempDir + "/tasks.json"
        createTestTasksFile(at: tasksPath)

        let branchProcess = Process()
        branchProcess.launchPath = "/usr/bin/git"
        branchProcess.arguments = ["checkout", "-b", "feature/1"]
        branchProcess.currentDirectoryPath = tempDir
        branchProcess.launch()
        branchProcess.waitUntilExit()

        // Add and commit feature work
        let fileProcess = Process()
        fileProcess.launchPath = "/usr/bin/git"
        fileProcess.arguments = ["add", "."]
        fileProcess.currentDirectoryPath = tempDir
        fileProcess.launch()
        fileProcess.waitUntilExit()

        let commitProcess = Process()
        commitProcess.launchPath = "/usr/bin/git"
        commitProcess.arguments = ["commit", "-m", "Feature work"]
        commitProcess.currentDirectoryPath = tempDir
        commitProcess.launch()
        commitProcess.waitUntilExit()

        // Go back to main
        let checkoutMain = Process()
        checkoutMain.launchPath = "/usr/bin/git"
        checkoutMain.arguments = ["checkout", "main"]
        checkoutMain.currentDirectoryPath = tempDir
        checkoutMain.launch()
        checkoutMain.waitUntilExit()

        // Merge feature branch into main
        let mergeProcess = Process()
        mergeProcess.launchPath = "/usr/bin/git"
        mergeProcess.arguments = ["merge", "feature/1"]
        mergeProcess.currentDirectoryPath = tempDir
        mergeProcess.launch()
        mergeProcess.waitUntilExit()

        // Task merge command would mark the task as done
        let store = TaskStore(filePath: tasksPath)
        let result = store.done(id: 1)
        XCTAssertTrue(result, "Should be able to mark task as done")

        let tasks = store.list()
        let task = tasks.first { $0.id == 1 }
        XCTAssertNotNil(task)
        XCTAssertTrue(task!.completed)
        XCTAssertNotNil(task!.completedDate)
    }

    func setupGitRepo(at path: String) {
        try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)

        let initProcess = Process()
        initProcess.launchPath = "/usr/bin/git"
        initProcess.arguments = ["-C", path, "init"]
        initProcess.launch()
        initProcess.waitUntilExit()

        let emailProcess = Process()
        emailProcess.launchPath = "/usr/bin/git"
        emailProcess.arguments = ["-C", path, "config", "user.email", "test@test.com"]
        emailProcess.launch()
        emailProcess.waitUntilExit()

        let nameProcess = Process()
        nameProcess.launchPath = "/usr/bin/git"
        nameProcess.arguments = ["-C", path, "config", "user.name", "Test"]
        nameProcess.launch()
        nameProcess.waitUntilExit()

        try? "init\n".write(toFile: path + "/README.md", atomically: true, encoding: .utf8)

        let addProcess = Process()
        addProcess.launchPath = "/usr/bin/git"
        addProcess.arguments = ["-C", path, "add", "README.md"]
        addProcess.launch()
        addProcess.waitUntilExit()

        let commitProcess = Process()
        commitProcess.launchPath = "/usr/bin/git"
        commitProcess.arguments = ["-C", path, "commit", "-m", "Initial commit"]
        commitProcess.launch()
        commitProcess.waitUntilExit()
    }

    func createTestTasksFile(at path: String) {
        let tasksJson = """
{
    "tasks": [
        {
            "id": 1,
            "title": "Test feature",
            "description": "A test feature",
            "tags": ["#feature"],
            "completed": false
        }
    ],
    "config": {
        "sort": "completed"
    }
}
"""
        try? tasksJson.write(toFile: path, atomically: true, encoding: .utf8)
    }
}

final class DisplayTests: XCTestCase {
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "test_display_\(UUID().uuidString).json"
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: testFilePath) {
            try? FileManager.default.removeItem(atPath: testFilePath)
        }
    }

    func testGetTerminalWidthReturnsPositiveValue() {
        let width = getTerminalWidth()
        XCTAssertGreaterThan(width, 0, "Terminal width should be greater than 0")
    }

    func testDisplayTaskDetailUsesSpecifiedWidth() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Test", description: "")

        let captured = captureOutput {
            displayTaskDetail(task: task, maxWidth: 40)
        }

        // Verify the border is narrower than terminal width
        let lines = captured.components(separatedBy: "\n")
        let borderLine = lines.first { $0.starts(with: "+") && $0.contains("-") }
        XCTAssertNotNil(borderLine)
        let borderLength = borderLine!.count
        let terminalWidth = getTerminalWidth()
        XCTAssertTrue(borderLength < terminalWidth, "Border should be narrower than terminal (got \(borderLength) vs \(terminalWidth))")
        XCTAssertEqual(borderLength, 40, "Border should be 40 chars (38 dashes + 2 + signs)")
    }

    func testDisplayTaskDetailDefaultUsesTerminalWidth() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Test", description: "")

        let captured = captureOutput {
            displayTaskDetail(task: task)
        }

        let terminalWidth = getTerminalWidth()
        let expectedBorder = "+\(String(repeating: "-", count: terminalWidth - 2))+"
        XCTAssertTrue(captured.contains(expectedBorder), "Box should use terminal width")
    }

    func testPrintWrappedTextAtSmallWidth() {
        let text = "This is a long sentence that should wrap when the width is small"
        let captured = captureOutput {
            printWrappedText(text, maxWidth: 20, indent: "")
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertTrue(lines.count > 1, "Text should wrap into multiple lines")
        for line in lines {
            XCTAssertLessThanOrEqual(line.count, 20, "Each line should be at most 20 chars")
        }
    }

    func testPrintWrappedTextAtLargeWidth() {
        let text = "This is a short sentence"
        let captured = captureOutput {
            printWrappedText(text, maxWidth: 80, indent: "")
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 1, "Short text should fit on one line")
        XCTAssertEqual(lines[0], text)
    }

    func testDisplayTaskLineWrapsLongTitle() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "This is a very long task title that should wrap when displayed in the terminal", description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: "", agentStr: "", options: options)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertTrue(lines.count > 1, "Long title should wrap to multiple lines")

        // First line should have the prefix
        XCTAssertTrue(lines[0].starts(with: "  [ ] #"), "First line should start with prefix")

        // Continuation lines should be indented with 6 spaces
        for idx in 1..<lines.count {
            XCTAssertTrue(lines[idx].hasPrefix("      "), "Continuation line \(idx) should be indented with 6 spaces")
        }
    }

    func testDisplayTaskLineWrapsLongDescription() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Short", description: "This is a very long description that should wrap when displayed in the terminal list view because it exceeds the available width")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: true,
            width: nil
        )

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: "", agentStr: "", options: options)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertTrue(lines.count > 1, "Long description should wrap to multiple lines")
    }

    func testDisplayTaskLineNoWrapForShortContent() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Short title", description: "Short desc")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: true,
            width: nil
        )

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: "", agentStr: "", options: options)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 1, "Short content should fit on one line")
    }

    func testDisplayTaskLineWrapWithPinStr() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "This is a very long task title that should wrap when displayed in the terminal with a pin string", description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        let red = "\u{1b}[31m"
        let reset = "\u{1b}[0m"
        let pinStr = "\(red)* \(reset)"

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: pinStr, agentStr: "", options: options)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertTrue(lines.count > 1, "Long title with pin should wrap")
        // First line should have the pin
        XCTAssertTrue(lines[0].contains("*"), "First line should contain pin marker")
    }

    // MARK: - Width Override Tests

    func testGetTerminalWidthWithOverride() {
        let width = getTerminalWidth(override: 50)
        XCTAssertEqual(width, 50, "getTerminalWidth should return the override value when provided")
    }

    func testGetTerminalWidthWithZeroOverride() {
        let width = getTerminalWidth(override: 0)
        XCTAssertNotEqual(width, 0, "getTerminalWidth should fall back when override is 0")
        XCTAssertEqual(width, 80, "getTerminalWidth should return 80 when override is 0")
    }

    func testGetTerminalWidthWithNilOverride() {
        let width = getTerminalWidth(override: nil)
        XCTAssertEqual(width, 80, "getTerminalWidth should return 80 when override is nil")
    }

    func testGetTerminalWidthWithNegativeOverride() {
        let width = getTerminalWidth(override: -10)
        XCTAssertEqual(width, 80, "getTerminalWidth should fall back for negative override")
    }

    func testDisplayTaskLineWithWidthOverride() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "This is a long title that should wrap at width 30", description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        // With width override of 30, this should wrap into many lines
        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: "", agentStr: "", options: options, width: 30)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertTrue(lines.count > 1, "Long title should wrap at width 30")
    }

    func testDisplayTasksSectionWithWidthOverride() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Short task", description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: 40
        )

        let captured = captureOutput {
            displayTasksSection([task], showPin: false, options: options)
        }

        // Should display successfully with the overridden width
        XCTAssertTrue(captured.contains("#\(task.id)"), "Task should be displayed")
    }

    func testParseWidthFromCommandArgs() {
        // Verify that Int("40") parses correctly (as used in CLI arg parsing)
        let widthStr = "40"
        let width = Int(widthStr)
        XCTAssertEqual(width, 40, "Width string should parse to Int")

        // Verify nil case
        let badWidthStr = "abc"
        let badWidth = Int(badWidthStr)
        XCTAssertNil(badWidth, "Non-numeric width should parse to nil")

        // Verify flatMap behavior
        let args = ["--width": "50"]
        let parsedWidth: Int? = args["--width"].flatMap { Int($0) }
        XCTAssertEqual(parsedWidth, 50, "flatMap parsing should work")
    }

    func testDisplayTaskLineWithWidthOverrideChopLongWord() {
        let store = TaskStore(filePath: testFilePath)
        // Single unbroken word of 60 chars — must be chopped, not printed raw
        let task = store.add(title: String(repeating: "x", count: 60), description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: "", agentStr: "", options: options, width: 40)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertGreaterThan(lines.count, 1, "Long single word should wrap into multiple lines")
        for line in lines {
            let visible = stripAnsi(line).count
            XCTAssertLessThanOrEqual(visible, 40, "Line should not exceed width 40 (got visible width \(visible)): \(line)")
        }
    }

    func testDisplayTaskLineWithAnsiPinAndTagsWrapsAtVisibleWidth() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "This is a long task title that exceeds the visible width of the terminal", description: "", tags: ["#pin", "#urgent"])

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        // Pin string with ANSI codes — visible "* " only
        let pinStr = "\u{1b}[31m*\u{1b}[0m "

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: pinStr, agentStr: "", options: options, width: 40)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertGreaterThan(lines.count, 1, "Over-long title + tagged line should wrap")
        for line in lines {
            let visible = stripAnsi(line).count
            XCTAssertLessThanOrEqual(visible, 40, "Line should not exceed width 40 (visible \(visible)): \(line)")
        }
        XCTAssertTrue(captured.contains("*"), "Pin marker should be printed")
    }

    func testDisplayTaskLineWithAnsiAgentStrWrapsAtVisibleWidth() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "This is a long task title that exceeds the visible width of the terminal", description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: ["#agent"],
            showDescription: false,
            width: nil
        )

        // Agent string with ANSI codes — visible "> " only
        let agentStr = "\u{1b}[32m>\u{1b}[0m "

        let captured = captureOutput {
            displayTaskLine(task: task, pinStr: "", agentStr: agentStr, options: options, width: 40)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertGreaterThan(lines.count, 1, "Over-long title with agent string should wrap")
        for line in lines {
            let visible = stripAnsi(line).count
            XCTAssertLessThanOrEqual(visible, 40, "Line should not exceed width 40 (visible \(visible)): \(line)")
        }
    }

    func testPrintWrappedTextIgnoresAnsiWidth() {
        // Raw length exceeds maxWidth, but visible width (ignoring ANSI) fits
        let text = "\u{1b}[31msuperlongword\u{1b}[0m"
        XCTAssertGreaterThan(text.count, 20, "Test requires raw text longer than maxWidth")

        let captured = captureOutput {
            printWrappedText(text, maxWidth: 20, indent: "")
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 1, "Text fitting visible width should stay on one line")
        XCTAssertGreaterThan(lines[0].count, 20, "Raw line should contain escape sequences")
    }

    func testPrintAsciiTableUsesVisibleWidthForColumnWidths() {
        // Cell with ANSI codes: column width must be visible width (4), not raw count
        let headers = ["H", "N"]
        let rows = [["\u{1b}[31mAAAA\u{1b}[0m", "B"]]

        let captured = captureOutput {
            printAsciiTable(rows: rows, headers: headers)
        }

        // Expected borders: first column width 4 (visible), second width 1
        let expectedBorder = "+" + String(repeating: "-", count: 6) + "+" + String(repeating: "-", count: 3) + "+"
        XCTAssertTrue(captured.contains(expectedBorder), "Border should be sized from visible width: got \(captured)")

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        for line in lines {
            let visible = stripAnsi(line).count
            XCTAssertEqual(visible, expectedBorder.count, "Every printed line should have the border's visible width: \(line)")
        }
    }

    func testDisplayTaskDetailBorderMatchesEffectiveWidth() {
        let store = TaskStore(filePath: testFilePath)
        let task = store.add(title: "Short title", description: "")

        let captured = captureOutput {
            displayTaskDetail(task: task, maxWidth: 40)
        }

        let lines = captured.components(separatedBy: "\n").filter { !$0.isEmpty }
        let borderLines = lines.filter { $0.hasPrefix("+") && $0.hasSuffix("+") && $0.contains("-") }
        XCTAssertEqual(borderLines.count, 2, "Expected top and bottom border lines")
        for border in borderLines {
            XCTAssertEqual(stripAnsi(border).count, 40, "Border should match effective width")
            XCTAssertEqual(border.count, 40, "Border has no escape sequences — raw count should match")
        }
    }

    // MARK: - visibleWidth Unit Tests

    func testVisibleWidthPlainText() {
        XCTAssertEqual(visibleWidth("hello"), 5)
        XCTAssertEqual(visibleWidth(""), 0)
        XCTAssertEqual(visibleWidth("a b c"), 5)
    }

    func testVisibleWidthIgnoresAnsiSequences() {
        XCTAssertEqual(visibleWidth("\u{1b}[31mred\u{1b}[0m"), 3)
        XCTAssertEqual(visibleWidth("\u{1b}[38;5;73myellow\u{1b}[0m"), 6)
        XCTAssertEqual(visibleWidth("\u{1b}[1m\u{1b}[4mfoo\u{1b}[0m"), 3)
    }

    func testVisibleWidthSequencesInsideWords() {
        XCTAssertEqual(visibleWidth("foo\u{1b}[31mbar\u{1b}[0mz"), 7)
        XCTAssertEqual(visibleWidth("a\u{1b}[38;5;73mb\u{1b}[0mc"), 3)
    }

    func testVisibleWidthEmptyAndSingleChar() {
        XCTAssertEqual(visibleWidth(""), 0)
        XCTAssertEqual(visibleWidth("x"), 1)
    }
}

final class StatsTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "test_stats_\(UUID().uuidString).json"
        store = TaskStore(filePath: testFilePath)
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: testFilePath) {
            try? FileManager.default.removeItem(atPath: testFilePath)
        }
    }

    func testStatsEmptyTasks() {
        let captured = captureOutput {
            handleStats(store: store)
        }

        XCTAssertTrue(captured.contains("Total tasks:     0"))
        XCTAssertTrue(captured.contains("Completed:       0"))
        XCTAssertTrue(captured.contains("Pending:         0"))
    }

    func testStatsWithMixedTasks() {
        // Add some tasks
        store.add(title: "Task 1", description: "")
        let task2 = store.add(title: "Task 2", description: "")
        store.add(title: "Task 3", description: "")

        // Complete one
        store.done(id: task2.id)

        let captured = captureOutput {
            handleStats(store: store)
        }

        XCTAssertTrue(captured.contains("Total tasks:     3"))
        XCTAssertTrue(captured.contains("Completed:       1 (33%)"))
        XCTAssertTrue(captured.contains("Pending:         2 (66%)"))
    }

    func testStatsTagDistribution() {
        store.add(title: "Task 1", description: "", tags: ["#bug"])
        store.add(title: "Task 2", description: "", tags: ["#feature"])
        store.add(title: "Task 3", description: "", tags: ["#bug"])
        store.add(title: "Task 4", description: "", tags: ["#feature"])

        let captured = captureOutput {
            handleStats(store: store)
        }

        XCTAssertTrue(captured.contains("#bug: 2"))
        XCTAssertTrue(captured.contains("#feature: 2"))
    }

    func testStatsAverageCompletionTime() {
        // Create task with known dates
        let task = store.add(title: "Test", description: "")
        store.done(id: task.id)

        let captured = captureOutput {
            handleStats(store: store)
        }

        // Should show average completion time
        XCTAssertTrue(captured.contains("Avg completion time:"))
    }

    func testStatsVelocity() {
        store.add(title: "Task", description: "")
        let captured = captureOutput {
            handleStats(store: store)
        }

        XCTAssertTrue(captured.contains("Velocity"))
        XCTAssertTrue(captured.contains("Completed today:"))
        XCTAssertTrue(captured.contains("Completed this week:"))
    }
}

// MARK: - Tag Command Tests

final class TagCommandTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "test_tag_" + UUID().uuidString + ".json"
        store = TaskStore(filePath: testFilePath)
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: testFilePath) {
            try? FileManager.default.removeItem(atPath: testFilePath)
        }
    }

    private func rawTaskDict(_ id: Int) -> [String: Any]? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: testFilePath)),
              let decoded = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tasks = decoded["tasks"] as? [[String: Any]] else {
            return nil
        }
        return tasks.first { $0["id"] as? Int == id }
    }

    // MARK: addTag

    func testAddTagAddsTagToTask() {
        let task = store.add(title: "Tag me", description: "")

        let result = store.addTag(id: task.id, tag: "#urgent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.contains("#urgent") ?? false)
    }

    func testAddTagAutoAddsHashPrefix() {
        let task = store.add(title: "Tag me", description: "")

        let result = store.addTag(id: task.id, tag: "urgent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.contains("#urgent") ?? false)
        XCTAssertFalse(retrieved?.tags.contains("urgent") ?? true)
    }

    func testAddTagIsIdempotent() {
        let task = store.add(title: "Tag me", description: "", tags: ["#urgent"])

        let result = store.addTag(id: task.id, tag: "#urgent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags.filter { $0 == "#urgent" }.count, 1)
    }

    func testAddTagNonExistentTask() {
        let result = store.addTag(id: 999, tag: "#urgent")
        XCTAssertFalse(result)
    }

    // MARK: removeTag

    func testRemoveTagRemovesTag() {
        let task = store.add(title: "Untag me", description: "", tags: ["#urgent", "#other"])

        let result = store.removeTag(id: task.id, tag: "#urgent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertFalse(retrieved?.tags.contains("#urgent") ?? true)
        XCTAssertTrue(retrieved?.tags.contains("#other") ?? false)
    }

    func testRemoveTagAutoAddsHashPrefix() {
        let task = store.add(title: "Untag me", description: "", tags: ["#urgent"])

        let result = store.removeTag(id: task.id, tag: "urgent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertFalse(retrieved?.tags.contains("#urgent") ?? true)
    }

    func testRemoveTagAbsentIsNoOpReturnsTrue() {
        let task = store.add(title: "Untag me", description: "", tags: ["#urgent"])

        let result = store.removeTag(id: task.id, tag: "#nonexistent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags, ["#urgent"])
    }

    func testRemoveTagNonExistentTask() {
        let result = store.removeTag(id: 999, tag: "#urgent")
        XCTAssertFalse(result)
    }

    func testRemoveLastTagRemovesTagsKey() {
        let task = store.add(title: "Untag me", description: "", tags: ["#urgent"])

        let result = store.removeTag(id: task.id, tag: "#urgent")

        XCTAssertTrue(result)
        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.isEmpty ?? false)

        let raw = rawTaskDict(task.id)
        XCTAssertNotNil(raw)
        XCTAssertNil(raw?["tags"])
    }

    // MARK: removeTagFromAll

    func testRemoveTagFromAllRemovesTagFromMultipleTasks() {
        let task1 = store.add(title: "Task 1", description: "", tags: ["#urgent", "#other"])
        let task2 = store.add(title: "Task 2", description: "", tags: ["#urgent", "#stay"])
        let task3 = store.add(title: "Task 3", description: "", tags: ["#other"])

        let result = store.removeTagFromAll(tag: "#urgent")

        XCTAssertEqual(result, [task1.id, task2.id])

        let retrieved1 = store.getTask(id: task1.id)
        XCTAssertEqual(retrieved1?.tags, ["#other"])

        let retrieved2 = store.getTask(id: task2.id)
        XCTAssertEqual(retrieved2?.tags, ["#stay"])

        let retrieved3 = store.getTask(id: task3.id)
        XCTAssertEqual(retrieved3?.tags, ["#other"])
    }

    func testRemoveTagFromAllSkipsTasksWithoutTag() {
        let task1 = store.add(title: "Task 1", description: "", tags: ["#urgent"])
        let task2 = store.add(title: "Task 2", description: "", tags: ["#other"])

        let result = store.removeTagFromAll(tag: "#urgent")

        XCTAssertEqual(result, [task1.id])

        let retrieved2 = store.getTask(id: task2.id)
        XCTAssertEqual(retrieved2?.tags, ["#other"])
    }

    func testRemoveTagFromAllAutoAddsHashPrefix() {
        let task = store.add(title: "Tag me", description: "", tags: ["#urgent"])

        let result = store.removeTagFromAll(tag: "urgent")

        XCTAssertEqual(result, [task.id])
        let retrieved = store.getTask(id: task.id)
        XCTAssertFalse(retrieved?.tags.contains("#urgent") ?? true)
    }

    func testRemoveTagFromAllRemovesTagsKeyWhenLastTagRemoved() {
        let task = store.add(title: "Tag me", description: "", tags: ["#urgent"])

        let result = store.removeTagFromAll(tag: "#urgent")

        XCTAssertEqual(result, [task.id])
        let retrieved = store.getTask(id: task.id)
        XCTAssertTrue(retrieved?.tags.isEmpty ?? false)

        let raw = rawTaskDict(task.id)
        XCTAssertNotNil(raw)
        XCTAssertNil(raw?["tags"])
    }

    func testRemoveTagFromAllSetsUpdatedDate() {
        let task = store.add(title: "Tag me", description: "", tags: ["#urgent"])

        let result = store.removeTagFromAll(tag: "#urgent")

        XCTAssertEqual(result, [task.id])
        let retrieved = store.getTask(id: task.id)
        XCTAssertNotNil(retrieved?.updatedDate)

        let raw = rawTaskDict(task.id)
        XCTAssertNotNil(raw?["updatedDate"])
    }

    func testRemoveTagFromAllReturnsIdsInStoreOrder() {
        let task1 = store.add(title: "Task 1", description: "", tags: ["#urgent"])
        let task2 = store.add(title: "Task 2", description: "", tags: ["#other"])
        let task3 = store.add(title: "Task 3", description: "", tags: ["#urgent"])
        let task4 = store.add(title: "Task 4", description: "", tags: ["#urgent", "#other"])

        let result = store.removeTagFromAll(tag: "#urgent")

        XCTAssertEqual(result, [task1.id, task3.id, task4.id])
    }

    func testRemoveTagFromAllNoMatchLeavesTasksUnchanged() {
        let task = store.add(title: "Tag me", description: "", tags: ["#other"])

        let result = store.removeTagFromAll(tag: "#urgent")

        XCTAssertEqual(result, [])
        let retrieved = store.getTask(id: task.id)
        XCTAssertEqual(retrieved?.tags, ["#other"])
        XCTAssertNil(retrieved?.updatedDate)

        let raw = rawTaskDict(task.id)
        XCTAssertNotNil(raw)
        XCTAssertNil(raw?["updatedDate"])
    }

    // MARK: - List --all Flag Tests

    func testParseArgumentsAllFlagLong() {
        let args = parseArguments(["task", "list", "--all"])
        XCTAssertEqual(args["all"], "true")
    }

    func testParseArgumentsAllFlagShort() {
        let args = parseArguments(["task", "ls", "-a"])
        XCTAssertEqual(args["all"], "true")
    }

    func testParseArgumentsAllFlagAloneDefaultsCommandToNil() {
        // `task --all` (bare): command is not set by the parser; main falls back to "list"
        let args = parseArguments(["task", "--all"])
        XCTAssertEqual(args["all"], "true")
        XCTAssertNil(args["command"])
    }

    func testParseArgumentsAllFlagWithSubcommand() {
        let args = parseArguments(["task", "view", "#tag", "--all"])
        XCTAssertEqual(args["all"], "true")
        XCTAssertEqual(args["command"], "view")
        XCTAssertEqual(args["id"], "#tag")
    }

    func testFilterListTasksHidesBacklogByDefault() {
        let task = store.add(title: "Regular", description: "")
        store.add(title: "Backlog", description: "", tags: ["#backlog"])
        let tasks = store.list()

        let result = filterListTasks(tasks: tasks, backlogTags: ["#backlog"], showBacklog: false, showCompleted: true)
        XCTAssertEqual(result.map { $0.id }, [task.id])
    }

    func testFilterListTasksShowsBacklogWhenEnabled() {
        store.add(title: "Regular", description: "")
        store.add(title: "Backlog", description: "", tags: ["#backlog"])
        let tasks = store.list()

        let result = filterListTasks(tasks: tasks, backlogTags: ["#backlog"], showBacklog: true, showCompleted: true)
        XCTAssertEqual(result.count, 2)
    }

    func testFilterListTasksHidesCompletedWhenDisabled() {
        let task = store.add(title: "Done", description: "")
        store.done(id: task.id)
        let tasks = store.list()

        let result = filterListTasks(tasks: tasks, backlogTags: [], showBacklog: false, showCompleted: false)
        XCTAssertTrue(result.isEmpty)
    }

    func testFilterListTasksKeepsCompletedWhenEnabled() {
        let task = store.add(title: "Done", description: "")
        store.done(id: task.id)
        let tasks = store.list()

        let result = filterListTasks(tasks: tasks, backlogTags: [], showBacklog: false, showCompleted: true)
        XCTAssertEqual(result.count, 1)
    }

    func testFilterListTasksAllShownWhenAllFlagsSet() {
        // Mirrors the list path with --all: showBacklog and showCompleted are forced on
        let completed = store.add(title: "Done", description: "", tags: ["#backlog"])
        store.done(id: completed.id)
        store.add(title: "Open", description: "")
        let tasks = store.list()

        let result = filterListTasks(tasks: tasks, backlogTags: ["#backlog"], showBacklog: true, showCompleted: true)
        XCTAssertEqual(result.count, 2)
    }

    func testComputeListHeaderHiddenBacklogSuffix() {
        store.add(title: "Regular open", description: "")
        store.add(title: "Regular done", description: "")
        let done = store.list().first { $0.title == "Regular done" }!
        store.done(id: done.id)
        store.add(title: "Backlog open", description: "", tags: ["#backlog"])

        let tasks = store.list()
        let header = computeListHeader(tasks: tasks, backlogTags: ["#backlog"], showBacklog: false)

        XCTAssertEqual(header.uncompleted, 1)
        XCTAssertEqual(header.completed, 1)
        XCTAssertEqual(header.hiddenBacklog, 1)
    }

    func testComputeListHeaderNoBacklogSuffixWhenShowingBacklog() {
        // With --all (showBacklog: true), the backlog suffix is omitted and counts include backlog tasks
        store.add(title: "Regular open", description: "")
        store.add(title: "Backlog done", description: "", tags: ["#backlog"])
        let done = store.list().first { $0.title == "Backlog done" }!
        store.done(id: done.id)

        let tasks = store.list()
        let header = computeListHeader(tasks: tasks, backlogTags: ["#backlog"], showBacklog: true)

        XCTAssertEqual(header.uncompleted, 1)
        XCTAssertEqual(header.completed, 1)
        XCTAssertEqual(header.hiddenBacklog, 0)
    }

    func testListAllOptionsRenderFullSet() {
        // With --all, displayLimit/tagDisplayLimit are forced to 0 — the options used by the
        // list path render the full set without "..." truncation.
        store.add(title: "Open 1", description: "")
        store.add(title: "Open 2", description: "")
        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 0,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: store.list(), options: options)
        }

        XCTAssertTrue(captured.contains("Open 1"))
        XCTAssertTrue(captured.contains("Open 2"))
        XCTAssertFalse(captured.contains("..."), "Full set should not be truncated with displayLimit 0")
    }

    func testListOptionsStillTruncateWithLimit() {
        store.add(title: "Open 1", description: "")
        store.add(title: "Open 2", description: "")
        store.add(title: "Open 3", description: "")

        let options = TaskDisplayOptions(
            sortField: "completed",
            displayLimit: 1,
            tagDisplayLimit: 0,
            pinTags: [],
            agentTags: [],
            showDescription: false,
            width: nil
        )

        let captured = captureOutput {
            displayTaskList(tasks: store.list(), options: options)
        }

        XCTAssertTrue(captured.contains("..."), "Truncated display should show ellipsis")
    }

    // MARK: - Reminder Parse Tests

    func testParseArgumentsReminderBareNumericId() {
        let args = parseArguments(["task", "reminder", "5"])
        XCTAssertEqual(args["id"], "5")
        XCTAssertNil(args["text"])
    }

    func testParseArgumentsReminderAddText() {
        let args = parseArguments(["task", "reminder", "add", "hello"])
        XCTAssertEqual(args["text"], "add hello")
        XCTAssertNil(args["id"])
    }

    func testParseArgumentsReminderDeleteId() {
        let args = parseArguments(["task", "reminder", "delete", "5"])
        XCTAssertEqual(args["text"], "delete")
        XCTAssertEqual(args["id"], "5")
    }

    func testParseArgumentsReminderNumericTextUnchanged() {
        let args = parseArguments(["task", "reminder", "5", "something"])
        XCTAssertEqual(args["text"], "5 something")
        XCTAssertNil(args["id"])
    }

    func testParseArgumentsReminderAddNumericText() {
        let args = parseArguments(["task", "reminder", "add", "5"])
        XCTAssertEqual(args["text"], "add 5")
        XCTAssertNil(args["id"])
    }

    // MARK: - Untag Parse Tests

    func testParseArgumentsUntagTagOnly() {
        let args = parseArguments(["task", "untag", "working"])
        XCTAssertEqual(args["command"], "untag")
        XCTAssertEqual(args["tag"], "working")
        XCTAssertNil(args["id"])
        XCTAssertNil(args["extra"])
    }

    func testParseArgumentsUntagPrefixedTagOnly() {
        let args = parseArguments(["task", "untag", "#working"])
        XCTAssertEqual(args["command"], "untag")
        XCTAssertEqual(args["tag"], "#working")
        XCTAssertNil(args["id"])
    }

    func testParseArgumentsUntagIdModeRegression() {
        let args = parseArguments(["task", "untag", "5", "#urgent"])
        XCTAssertEqual(args["command"], "untag")
        XCTAssertEqual(args["id"], "5")
        XCTAssertEqual(args["tag"], "#urgent")
    }

    func testParseArgumentsUntagTagOnlyWithStrayExtra() {
        let args = parseArguments(["task", "untag", "working", "5"])
        XCTAssertEqual(args["command"], "untag")
        XCTAssertEqual(args["tag"], "working")
        XCTAssertEqual(args["extra"], "5")
        XCTAssertNil(args["id"])
    }

    func testParseArgumentsUntagTagCommandRegression() {
        let args = parseArguments(["task", "tag", "5", "working"])
        XCTAssertEqual(args["command"], "tag")
        XCTAssertEqual(args["id"], "5")
        XCTAssertEqual(args["tag"], "working")
    }

    func testParseArgumentsUntagExtraNotOverwritten() {
        let args = parseArguments(["task", "untag", "working", "#urgent", "ignored"])
        XCTAssertEqual(args["command"], "untag")
        XCTAssertEqual(args["tag"], "working")
        XCTAssertEqual(args["extra"], "#urgent")
        XCTAssertNil(args["id"])
    }
}

// Helper to capture stdout
func captureOutput(_ closure: () -> Void) -> String {
    let pipe = Pipe()
    let original = dup(STDOUT_FILENO)
    dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
    try? pipe.fileHandleForWriting.close()

    closure()

    fflush(nil)
    dup2(original, STDOUT_FILENO)
    try? close(original)

    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    try? pipe.fileHandleForReading.close()
    return String(data: data, encoding: .utf8) ?? ""
}

// Helper to strip ANSI CSI escape sequences (ESC [ ... final byte) from a line
func stripAnsi(_ text: String) -> String {
    let scalars = Array(text.unicodeScalars)
    var result = String()
    var index = 0
    while index < scalars.count {
        if scalars[index].value == 0x1b && index + 1 < scalars.count && scalars[index + 1].value == 0x5b {
            var scannedIdx = index + 2
            while scannedIdx < scalars.count && !(0x40...0x7e).contains(scalars[scannedIdx].value) { scannedIdx += 1 }
            if scannedIdx < scalars.count { scannedIdx += 1 }
            index = scannedIdx
            continue
        }
        result.append(Character(scalars[index]))
        index += 1
    }
    return result
}

// MARK: - Editor Helpers Tests

final class EditorHelpersTests: XCTestCase {
    private func withEnv(_ keys: [String: String?], body: () -> Void) {
        var saved: [String: String?] = [:]
        for key in keys.keys {
            saved[key] = ProcessInfo.processInfo.environment[key]
        }
        for (key, value) in keys {
            if let value = value {
                setenv(key, value, 1)
            } else {
                unsetenv(key)
            }
        }
        defer {
            for key in keys.keys {
                if let original = saved[key] ?? nil {
                    setenv(key, original, 1)
                } else {
                    unsetenv(key)
                }
            }
        }
        body()
    }

    func testResolveEditorCommandPrefersVisual() {
        withEnv(["VISUAL": "/usr/bin/visual-editor", "EDITOR": "/usr/bin/editor-editor"]) {
            XCTAssertEqual(resolveEditorCommand(), "/usr/bin/visual-editor")
        }
    }

    func testResolveEditorCommandFallsBackToEditor() {
        withEnv(["VISUAL": nil, "EDITOR": "/usr/bin/editor-editor"]) {
            XCTAssertEqual(resolveEditorCommand(), "/usr/bin/editor-editor")
        }
    }

    func testResolveEditorCommandDefaultsToVim() {
        withEnv(["VISUAL": nil, "EDITOR": nil]) {
            XCTAssertEqual(resolveEditorCommand(), "vim")
        }
    }

    func testResolveEditorCommandTreatsEmptyValuesAsUnset() {
        withEnv(["VISUAL": "   ", "EDITOR": "/usr/bin/editor-editor"]) {
            XCTAssertEqual(resolveEditorCommand(), "/usr/bin/editor-editor")
        }
        withEnv(["VISUAL": "", "EDITOR": ""]) {
            XCTAssertEqual(resolveEditorCommand(), "vim")
        }
    }

    func testNormalizeTitleJoinsMultilineWithSingleSpace() {
        XCTAssertEqual(
            trimAndNormalizeFieldValue("Line one\nLine two\n\nLine three", forField: .title),
            "Line one Line two Line three"
        )
    }

    func testNormalizeTitleJoinsWhitespaceRunsWithSingleSpace() {
        XCTAssertEqual(
            trimAndNormalizeFieldValue("  Hello\t\n  world  ", forField: .title),
            "Hello world"
        )
    }

    func testNormalizeTitleHandlesCRLF() {
        XCTAssertEqual(
            trimAndNormalizeFieldValue("a\r\nb\rc", forField: .title),
            "a b c"
        )
    }

    func testNormalizeDescriptionPreservesInternalNewlines() {
        XCTAssertEqual(
            trimAndNormalizeFieldValue("line one\nline two\n\nline three\n", forField: .description),
            "line one\nline two\n\nline three"
        )
    }

    func testNormalizeDescriptionTrimsLeadingAndTrailingWhitespace() {
        XCTAssertEqual(
            trimAndNormalizeFieldValue("  line one\nline two  \n\n", forField: .description),
            "line one\nline two"
        )
    }

    func testNormalizeDescriptionTrimsTrailingNewlinesOnly() {
        XCTAssertEqual(
            trimAndNormalizeFieldValue("line one\n\n\n\n", forField: .description),
            "line one"
        )
    }

    func testIsEmptyTitleAfterNormalization() {
        XCTAssertTrue(isEmptyTitle(""))
        XCTAssertTrue(isEmptyTitle("   \n  "))
        XCTAssertTrue(isEmptyTitle("\t\n\n"))
        XCTAssertFalse(isEmptyTitle("a"))
        XCTAssertFalse(isEmptyTitle("  a  "))
    }

    func testTempFilePathContainsFieldAndTaskId() {
        let titlePath = tempFilePath(forTaskId: 42, field: .title)
        let descPath = tempFilePath(forTaskId: 42, field: .description)
        XCTAssertTrue(titlePath.contains("tasks-42-title"))
        XCTAssertTrue(titlePath.hasSuffix(".edit"))
        XCTAssertTrue(descPath.contains("tasks-42-description"))
        XCTAssertTrue(descPath.hasSuffix(".edit"))
        XCTAssertNotEqual(titlePath, descPath)
    }
}

final class EditorLaunchTests: XCTestCase {
    private var tempPaths: [String] = []

    override func tearDown() {
        super.tearDown()
        for path in tempPaths {
            try? FileManager.default.removeItem(atPath: path)
        }
        tempPaths.removeAll()
    }

    private func makeTempPath(_ prefix: String) -> String {
        let path = NSTemporaryDirectory() + "editor_launch_\(prefix)_\(UUID().uuidString)"
        tempPaths.append(path)
        return path
    }

    private func writeStubEditor(_ body: String) -> String? {
        let path = makeTempPath("stub_editor")
        do {
            try body.write(toFile: path, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: Int(0o755)], ofItemAtPath: path)
        } catch {
            XCTFail("could not write stub editor: \(error)")
            return nil
        }
        return path
    }

    func testRunEditorSuccessCase() {
        let filePath = makeTempPath("target")
        // NB: /bin/true is unavailable on this machine (/bin has no true binary); /usr/bin/true exits 0.
        let outcome = runEditor(editorCommand: "/usr/bin/true", filePath: filePath)

        guard case .success = outcome else {
            XCTFail("expected .success, got \(outcome)")
            return
        }
    }

    func testRunEditorUnresolvableBinaryReturnsNotFound() {
        let filePath = makeTempPath("target")
        let outcome = runEditor(editorCommand: "definitely-nonexistent-binary-xyz-123", filePath: filePath)

        guard case .notFound = outcome else {
            XCTFail("expected .notFound, got \(outcome)")
            return
        }
    }

    func testRunEditorNonZeroExitReportsFailedWithStatus() {
        guard let scriptPath = writeStubEditor("#!/bin/sh\nexit 3\n") else { return }
        let filePath = makeTempPath("target")
        let outcome = runEditor(editorCommand: scriptPath, filePath: filePath)

        guard case .failed(let message) = outcome else {
            XCTFail("expected .failed, got \(outcome)")
            return
        }
        XCTAssertEqual(message, "editor exited with status 3")
    }

    func testRunEditorPassesFilePathAsArgumentToEditor() {
        let markerPath = makeTempPath("marker")
        guard let scriptPath = writeStubEditor("#!/bin/sh\nprintf '%s' \"$1\" > '\(markerPath)'\n") else { return }
        let outcome = runEditor(editorCommand: scriptPath, filePath: markerPath)

        guard case .success = outcome else {
            XCTFail("expected .success, got \(outcome)")
            return
        }
        let contents = try? String(contentsOfFile: markerPath, encoding: .utf8)
        XCTAssertEqual(contents, markerPath)
    }

    func testRunEditorSplitsEditorCommandArgumentsOnSpaces() {
        let markerPath = makeTempPath("marker")
        let filePath = makeTempPath("target")
        let outcome = runEditor(editorCommand: "/usr/bin/touch \(markerPath)", filePath: filePath)

        guard case .success = outcome else {
            XCTFail("expected .success, got \(outcome)")
            return
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: markerPath))
    }
}

// MARK: - Store Error Handling Tests

final class TaskStoreErrorHandlingTests: XCTestCase {
    private var dirsToClean: [String] = []

    override func tearDown() {
        super.tearDown()
        for path in dirsToClean {
            try? FileManager.default.removeItem(atPath: path)
        }
        dirsToClean.removeAll()
    }

    private func makeTempDir(_ prefix: String) -> String {
        let dir = NSTemporaryDirectory() + "store_errors_\(prefix)_\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        dirsToClean.append(dir)
        return dir
    }

    func testLoadStoreThrowsOnCorruptFileAndBacksUpOriginal() {
        let dir = makeTempDir("corrupt")
        let filePath = dir + "/tasks.json"
        let garbage = "this is not json at all {{{"
        try? garbage.write(to: URL(fileURLWithPath: filePath), atomically: true, encoding: .utf8)

        let store = TaskStore(filePath: filePath)
        do {
            _ = try store.loadStore()
            XCTFail("expected loadStore to throw on a corrupt file")
        } catch let error as TaskStoreError {
            guard case .corruptStore(let backupPath) = error else {
                return XCTFail("expected .corruptStore, got \(error)")
            }
            // Backup exists in the SAME directory, with the ISO-ish suffix
            XCTAssertTrue(FileManager.default.fileExists(atPath: backupPath))
            XCTAssertTrue(backupPath.hasPrefix(dir), "backup should live in the same directory: \(backupPath)")
            let basename = (backupPath as NSString).lastPathComponent
            XCTAssertTrue(basename.hasPrefix("tasks.json.corrupt-"), "unexpected backup name: \(basename)")
            let timestamp = basename.components(separatedBy: ".corrupt-").last ?? ""
            XCTAssertEqual(timestamp.count, 15, "expected yyyyMMdd-HHmmss (15 chars): \(timestamp)")
            XCTAssertTrue(timestamp.allSatisfy { $0.isNumber || $0 == "-" })
            // The error message includes the backup path
            XCTAssertTrue("\(error)".contains(backupPath))
            // Original file still holds the EXACT original garbage bytes
            let original = try? Data(contentsOf: URL(fileURLWithPath: filePath))
            XCTAssertEqual(original, garbage.data(using: .utf8))
            // Backup holds the exact original bytes too
            let backup = try? Data(contentsOf: URL(fileURLWithPath: backupPath))
            XCTAssertEqual(backup, original)
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testLoadStoreReusesBackupFromSameSecondSecondCall() {
        let dir = makeTempDir("reuse")
        let filePath = dir + "/tasks.json"
        let garbage = "this is not json at all {{{"
        try? garbage.write(to: URL(fileURLWithPath: filePath), atomically: true, encoding: .utf8)

        let store = TaskStore(filePath: filePath)
        var backupPaths: [String] = []
        for _ in 0..<2 {
            do {
                _ = try store.loadStore()
                XCTFail("expected loadStore to throw on a corrupt file")
            } catch let error as TaskStoreError {
                guard case .corruptStore(let backupPath) = error else {
                    return XCTFail("expected .corruptStore, got \(error)")
                }
                backupPaths.append(backupPath)
            } catch {
                return XCTFail("unexpected error: \(error)")
            }
        }

        XCTAssertEqual(backupPaths.count, 2, "both calls should throw")
        XCTAssertEqual(backupPaths[0], backupPaths[1], "same-second call should reuse the existing backup")

        // Only one backup file exists in the directory
        let backupFiles = (try? FileManager.default.contentsOfDirectory(atPath: dir))?.filter { $0.contains(".corrupt-") } ?? []
        XCTAssertEqual(backupFiles, [(backupPaths[0] as NSString).lastPathComponent])

        // Original file still holds the exact original garbage bytes; backup is byte-identical
        let original = try? Data(contentsOf: URL(fileURLWithPath: filePath))
        XCTAssertEqual(original, garbage.data(using: .utf8))
        let backup = try? Data(contentsOf: URL(fileURLWithPath: backupPaths[0]))
        XCTAssertEqual(backup, original)
    }

    func testLoadStoreThrowsOnNonObjectJSON() {
        let dir = makeTempDir("nonobject")
        let filePath = dir + "/tasks.json"
        // Valid JSON, but not an object (an array)
        try? "[1, 2, 3]".write(to: URL(fileURLWithPath: filePath), atomically: true, encoding: .utf8)

        let store = TaskStore(filePath: filePath)
        do {
            _ = try store.loadStore()
            XCTFail("expected loadStore to throw on non-object JSON")
        } catch let error as TaskStoreError {
            guard case .corruptStore(let backupPath) = error else {
                return XCTFail("expected .corruptStore, got \(error)")
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: backupPath))
            XCTAssertEqual(try? String(contentsOfFile: backupPath, encoding: .utf8), "[1, 2, 3]")
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testLoadStoreThrowsOnEmptyFile() {
        let dir = makeTempDir("empty")
        let filePath = dir + "/tasks.json"
        try? Data().write(to: URL(fileURLWithPath: filePath))

        let store = TaskStore(filePath: filePath)
        do {
            _ = try store.loadStore()
            XCTFail("expected loadStore to throw on an empty file")
        } catch let error as TaskStoreError {
            guard case .corruptStore(let backupPath) = error else {
                return XCTFail("expected .corruptStore, got \(error)")
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: backupPath))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testLoadStoreMissingFileReturnsDefaultStore() throws {
        let store = TaskStore(filePath: makeTempDir("missing") + "/tasks.json")
        let loaded = try store.loadStore()
        XCTAssertNotNil(loaded["tasks"] as? [[String: Any]])
        XCTAssertTrue((loaded["tasks"] as? [[String: Any]])?.isEmpty ?? false)
        XCTAssertEqual((loaded["config"] as? [String: Any])?["sort"] as? String, "completed")
        XCTAssertNotNil(loaded["reminders"] as? [[String: Any]])
        XCTAssertTrue((loaded["reminders"] as? [[String: Any]])?.isEmpty ?? false)
    }

    func testSaveStoreThrowsWhenParentDirectoryMissing() {
        // Parent directory does not exist: the write must fail and throw.
        let missingDir = NSTemporaryDirectory() + "store_errors_no_parent_\(UUID().uuidString)"
        let filePath = missingDir + "/tasks.json"
        let store = TaskStore(filePath: filePath)

        do {
            try store.saveStore(["tasks": []])
            XCTFail("expected saveStore to throw when the parent directory is missing")
        } catch let error as TaskStoreError {
            guard case .saveFailed = error else {
                return XCTFail("expected .saveFailed, got \(error)")
            }
            XCTAssertTrue("\(error)".contains("failed to save tasks store"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        // The CLI error path is exercised by the add(...)-family mutation via
        // saveOrExit(), which can't be tested in-process (exit() terminates the
        // process). The primitive is what it calls, so it is the failure case
        // verified here; the public mutation surfaces it via storeOrExit/saveOrExit.
    }

    func testSaveStoreThrowsOnEncodingFailure() {
        // A JSON-unencodable value (a non-Any-supported type) must throw
        // saveFailed rather than print-and-continue.
        let dir = makeTempDir("encoding")
        let filePath = dir + "/tasks.json"
        let store = TaskStore(filePath: filePath)

        class Unencodable: CustomStringConvertible {
            var description: String { return "x" }
        }
        let badStore: [String: Any] = ["tasks": [Unencodable()]]

        do {
            try store.saveStore(badStore)
            XCTFail("expected saveStore to throw on an unencodable store")
        } catch let error as TaskStoreError {
            guard case .saveFailed = error else {
                return XCTFail("expected .saveFailed, got \(error)")
            }
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }
}

// MARK: - Concurrency Tests

/// Mutating TaskStore methods take an exclusive lock on the sidecar
/// `<filePath>.lock` file, so N store instances (one per CLI invocation, like
/// separate processes) lose no updates when they mutate the same store file.
final class TaskStoreConcurrencyTests: XCTestCase {
    private var testDir = ""
    private var testFilePath = ""

    override func setUp() {
        super.setUp()
        testDir = NSTemporaryDirectory() + "task_concurrency_" + UUID().uuidString
        try? FileManager.default.createDirectory(atPath: testDir, withIntermediateDirectories: true)
        testFilePath = testDir + "/tasks.json"
    }

    override func tearDown() {
        super.tearDown()
        if !testDir.isEmpty, testDir.hasPrefix(NSTemporaryDirectory()) {
            try? FileManager.default.removeItem(atPath: testDir)
        }
        testDir = ""
        testFilePath = ""
    }

    func testConcurrentAddsLoseNoUpdates() {
        let workerCount = 4
        let addsPerWorker = 5
        let filePath = testFilePath
        let group = DispatchGroup()

        for workerIndex in 0..<workerCount {
            group.enter()
            DispatchQueue.global().async {
                // Each worker gets its own TaskStore instance, matching how a
                // separate CLI invocation would view the store.
                let store = TaskStore(filePath: filePath)
                for index in 0..<addsPerWorker {
                    store.add(title: "task-\(workerIndex)-\(index)", description: "worker \(workerIndex)")
                }
                group.leave()
            }
        }

        group.wait()

        let store = TaskStore(filePath: filePath)
        let tasks = store.list()
        XCTAssertEqual(tasks.count, workerCount * addsPerWorker)
        XCTAssertEqual(Set(tasks.map { $0.id }).count, workerCount * addsPerWorker, "duplicate task ids suggest lost updates")
        XCTAssertEqual(Set(tasks.map { $0.title }).count, workerCount * addsPerWorker, "missing tasks suggest lost updates")
    }
}
