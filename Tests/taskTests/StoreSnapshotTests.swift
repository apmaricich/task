import XCTest
@testable import task

/// Fields a task carries that the snapshot must reproduce — Task has no
/// Equatable conformance, so equality is asserted field-by-field.
private struct TaskShape: Equatable {
    let id: Int
    let title: String
    let description: String
    let completed: Bool
    let createdDate: Double
    let completedDate: Double?
    let updatedDate: Double?
    let tags: [String]

    init(_ task: Task) {
        id = task.id
        title = task.title
        description = task.description
        completed = task.completed
        createdDate = task.createdDate
        completedDate = task.completedDate
        updatedDate = task.updatedDate
        tags = task.tags
    }
}

/// Reminder has no Equatable conformance either — compare field-by-field.
private struct ReminderShape: Equatable {
    let id: Int
    let text: String

    init(_ reminder: Reminder) {
        id = reminder.id
        text = reminder.text
    }
}

/// Focused tests for the single-load snapshot: `TaskStore.snapshot()` must
/// return values identical to the existing public getters' results — list
/// contents (same sort), sortField, pinTags, backlogTags, agentTags (incl.
/// the empty→["#working"] default) and reminders — computed from one load.
final class StoreSnapshotTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "test_snapshot_\(UUID().uuidString).json"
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

    /// Seeds a fully-configured store: several tasks in mixed completion
    /// states, a non-default sort, mixed "#"-normalized pin/backlog tags,
    /// configured agent tags and two reminders.
    private func seedConfiguredStore() {
        store.add(title: "Zulu Task", description: "desc 1")
        store.add(title: "Alpha Task", description: "desc 2")
        let task3 = store.add(title: "Middle Task", description: "desc 3")
        store.done(id: task3.id)
        store.setConfig(key: "sort", value: "title")
        // Mixed normalization: "important" has no prefix, "#urgent" already has one.
        store.setConfigTags("pinTags", tags: ["important", "#urgent"])
        // Mixed normalization again: "#backlog" already has one, "later" does not.
        store.setConfigTags("backlogTags", tags: ["#backlog", "later"])
        store.setConfigTags("agentTags", tags: ["#agent"])
        store.addReminder(text: "call the dentist")
        store.addReminder(text: "renew passport")
    }

    func testSnapshotMatchesPublicGetters() {
        seedConfiguredStore()

        let snapshot = store.snapshot()

        // List contents — identical task-for-task (same parse/sort pipeline).
        XCTAssertEqual(snapshot.tasks.map { TaskShape($0) }, store.list().map { TaskShape($0) })
        // Same sort as list() — ascending by title under the configured sort.
        XCTAssertEqual(snapshot.tasks.map { $0.title }, ["Alpha Task", "Middle Task", "Zulu Task"])

        // Sort field — same value as getSortField().
        XCTAssertEqual(snapshot.sortField, store.getSortField())
        XCTAssertEqual(snapshot.sortField, "title")

        // Pin tags — same value as getPinTags(), normalization applied.
        XCTAssertEqual(snapshot.pinTags, store.getPinTags())
        XCTAssertEqual(snapshot.pinTags, ["#important", "#urgent"])

        // Backlog tags — same value as getBacklogTags(), normalization applied.
        XCTAssertEqual(snapshot.backlogTags, store.getBacklogTags())
        XCTAssertEqual(snapshot.backlogTags, ["#backlog", "#later"])

        // Agent tags — same value as getAgentTags().
        XCTAssertEqual(snapshot.agentTags, store.getAgentTags())
        XCTAssertEqual(snapshot.agentTags, ["#agent"])

        // Reminders — same value as reminders().
        XCTAssertEqual(snapshot.reminders.map { ReminderShape($0) }, store.reminders().map { ReminderShape($0) })
        XCTAssertEqual(snapshot.reminders.map { $0.text }, ["call the dentist", "renew passport"])
    }

    func testSnapshotEmptyStoreMatchesDefaults() {
        let snapshot = store.snapshot()

        // List — empty, like list().
        XCTAssertEqual(snapshot.tasks.map { TaskShape($0) }, store.list().map { TaskShape($0) })
        XCTAssertTrue(snapshot.tasks.isEmpty)

        // Default sort field.
        XCTAssertEqual(snapshot.sortField, store.getSortField())
        XCTAssertEqual(snapshot.sortField, "completed")

        // Empty pin/backlog tags, like their getters.
        XCTAssertEqual(snapshot.pinTags, store.getPinTags())
        XCTAssertTrue(snapshot.pinTags.isEmpty)
        XCTAssertEqual(snapshot.backlogTags, store.getBacklogTags())
        XCTAssertTrue(snapshot.backlogTags.isEmpty)

        // The empty→["#working"] default — the getter's behavior.
        XCTAssertEqual(snapshot.agentTags, store.getAgentTags())
        XCTAssertEqual(snapshot.agentTags, ["#working"])

        // No reminders.
        XCTAssertEqual(snapshot.reminders.map { ReminderShape($0) }, store.reminders().map { ReminderShape($0) })
        XCTAssertTrue(snapshot.reminders.isEmpty)
    }

    func testSnapshotAgentTagsNormalizedWithoutPrefix() {
        store.setConfigTags("agentTags", tags: ["agent", "#auto"])

        let snapshot = store.snapshot()

        XCTAssertEqual(snapshot.agentTags, store.getAgentTags())
        XCTAssertEqual(snapshot.agentTags, ["#agent", "#auto"])
    }
}
