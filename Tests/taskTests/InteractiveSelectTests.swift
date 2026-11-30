import XCTest
@testable import task

// PickerKey and PickerAction are not declared Equatable in the module, so
// local comparisons are provided here instead of XCTAssertEqual on the enums.
private func XCTAssertPickerKey(_ actual: PickerKey, _ expected: PickerKey, file: StaticString = #filePath, line: UInt = #line) {
    let matches: Bool
    switch (actual, expected) {
    case (.up, .up), (.down, .down), (.enter, .enter), (.cancel, .cancel), (.other, .other):
        matches = true
    default:
        matches = false
    }
    XCTAssertTrue(matches, "expected \(expected) but got \(actual)", file: file, line: line)
}

private func XCTAssertPickerAction(_ actual: PickerAction, _ expected: PickerAction, file: StaticString = #filePath, line: UInt = #line) {
    let matches: Bool
    switch (actual, expected) {
    case (.move(let actualIndex), .move(let expectedIndex)):
        matches = actualIndex == expectedIndex
    case (.confirm, .confirm), (.cancel, .cancel), (.ignore, .ignore):
        matches = true
    default:
        matches = false
    }
    XCTAssertTrue(matches, "expected \(expected) but got \(actual)", file: file, line: line)
}

private func XCTAssertPickerKeyEquals(_ actual: PickerKey, _ expected: PickerKey, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertPickerKey(actual, expected, file: file, line: line)
}

final class PickerTasksTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "test_picker_tasks_\(UUID().uuidString).json"
        store = TaskStore(filePath: testFilePath)
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: testFilePath) {
            try? FileManager.default.removeItem(atPath: testFilePath)
        }
    }

    func testReturnsOnlyUncompletedTasks() {
        let done = store.add(title: "Done", description: "")
        store.add(title: "Open 1", description: "")
        store.add(title: "Open 2", description: "")
        store.done(id: done.id)

        let tasks = pickerTasks(store: store)

        XCTAssertEqual(tasks.count, 2)
        XCTAssertFalse(tasks.contains { $0.id == done.id })
        XCTAssertTrue(tasks.allSatisfy { !$0.completed })
    }

    func testExcludesBacklogTasksByDefault() {
        store.setConfigTags("backlogTags", tags: ["backlog"])
        store.add(title: "Regular", description: "")
        store.add(title: "Backlog", description: "", tags: ["#backlog"])

        let tasks = pickerTasks(store: store)

        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks[0].title, "Regular")
    }

    func testShowBacklogIncludesBacklogTasks() {
        store.setConfigTags("backlogTags", tags: ["backlog"])
        store.setConfig(key: "showBacklog", value: "true")
        store.add(title: "Regular", description: "")
        store.add(title: "Backlog", description: "", tags: ["#backlog"])

        let tasks = pickerTasks(store: store)

        XCTAssertEqual(tasks.count, 2)
        XCTAssertTrue(tasks.contains { $0.title == "Backlog" })
    }

    func testShowBacklogStillExcludesCompletedTasks() {
        store.setConfigTags("backlogTags", tags: ["backlog"])
        store.setConfig(key: "showBacklog", value: "true")
        let doneBacklog = store.add(title: "Done backlog", description: "", tags: ["#backlog"])
        store.add(title: "Open backlog", description: "", tags: ["#backlog"])
        store.done(id: doneBacklog.id)

        let tasks = pickerTasks(store: store)

        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks[0].title, "Open backlog")
    }

    func testBacklogFilterNormalizesPrefix() {
        // Config stores tags without the "#" prefix; getConfigTags adds it.
        store.setConfigTags("backlogTags", tags: ["backlog"])
        XCTAssertEqual(store.getBacklogTags(), ["#backlog"])

        store.add(title: "Backlog", description: "", tags: ["#backlog"])

        XCTAssertEqual(pickerTasks(store: store).count, 0)
    }

    func testEmptyStoreReturnsEmptyArray() {
        XCTAssertTrue(pickerTasks(store: store).isEmpty)
    }
}

final class ReducePickerKeyTests: XCTestCase {
    func testUpAtFirstIndexStaysClamped() {
        XCTAssertPickerAction(reducePickerKey(.up, currentIndex: 0, count: 5), .move(0))
    }

    func testDownAtLastIndexStaysClamped() {
        XCTAssertPickerAction(reducePickerKey(.down, currentIndex: 4, count: 5), .move(4))
    }

    func testUpInMiddleMovesOneUp() {
        XCTAssertPickerAction(reducePickerKey(.up, currentIndex: 2, count: 5), .move(1))
    }

    func testDownInMiddleMovesOneDown() {
        XCTAssertPickerAction(reducePickerKey(.down, currentIndex: 2, count: 5), .move(3))
    }

    func testEnterConfirms() {
        XCTAssertPickerAction(reducePickerKey(.enter, currentIndex: 2, count: 5), .confirm)
    }

    func testCancelCancels() {
        XCTAssertPickerAction(reducePickerKey(.cancel, currentIndex: 2, count: 5), .cancel)
    }

    func testOtherIgnores() {
        XCTAssertPickerAction(reducePickerKey(.other, currentIndex: 2, count: 5), .ignore)
    }

    func testZeroCountCancelCancels() {
        XCTAssertPickerAction(reducePickerKey(.cancel, currentIndex: 0, count: 0), .cancel)
    }

    func testZeroCountOtherKeysIgnore() {
        XCTAssertPickerAction(reducePickerKey(.up, currentIndex: 0, count: 0), .ignore)
        XCTAssertPickerAction(reducePickerKey(.down, currentIndex: 0, count: 0), .ignore)
        XCTAssertPickerAction(reducePickerKey(.enter, currentIndex: 0, count: 0), .ignore)
        XCTAssertPickerAction(reducePickerKey(.other, currentIndex: 0, count: 0), .ignore)
    }
}

final class ParsePickerKeyTests: XCTestCase {
    func testEscapeBracketAIsUp() {
        let (key, consumed) = parsePickerKey([0x1B, 0x5B, 0x41])
        XCTAssertPickerKeyEquals(key, .up)
        XCTAssertEqual(consumed, 3)
    }

    func testEscapeBracketBIsDown() {
        let (key, consumed) = parsePickerKey([0x1B, 0x5B, 0x42])
        XCTAssertPickerKeyEquals(key, .down)
        XCTAssertEqual(consumed, 3)
    }

    func testEscapeAloneIsCancel() {
        let (key, consumed) = parsePickerKey([0x1B])
        XCTAssertPickerKeyEquals(key, .cancel)
        XCTAssertEqual(consumed, 1)
    }

    func testEscapeBracketUnknownIsOther() {
        let (key, consumed) = parsePickerKey([0x1B, 0x5B, 0x58])
        XCTAssertPickerKeyEquals(key, .other)
        XCTAssertEqual(consumed, 3)
    }

    func testKIsUp() {
        let (key, consumed) = parsePickerKey([0x6B])
        XCTAssertPickerKeyEquals(key, .up)
        XCTAssertEqual(consumed, 1)
    }

    func testJIsDown() {
        let (key, consumed) = parsePickerKey([0x6A])
        XCTAssertPickerKeyEquals(key, .down)
        XCTAssertEqual(consumed, 1)
    }

    func testCarriageReturnIsEnter() {
        let (key, consumed) = parsePickerKey([0x0D])
        XCTAssertPickerKeyEquals(key, .enter)
        XCTAssertEqual(consumed, 1)
    }

    func testLineFeedIsEnter() {
        let (key, consumed) = parsePickerKey([0x0A])
        XCTAssertPickerKeyEquals(key, .enter)
        XCTAssertEqual(consumed, 1)
    }

    func testQCancels() {
        XCTAssertPickerKeyEquals(parsePickerKey([0x71]).0, .cancel)
        XCTAssertPickerKeyEquals(parsePickerKey([0x51]).0, .cancel)
    }

    func testOtherByteIsOther() {
        let (key, consumed) = parsePickerKey([0x61])
        XCTAssertPickerKeyEquals(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testEmptyInputReturnsOtherWithZeroBytes() {
        let (key, consumed) = parsePickerKey([])
        XCTAssertPickerKeyEquals(key, .other)
        XCTAssertEqual(consumed, 0)
    }
}

final class PickerRowTextTests: XCTestCase {
    func testRowFitsReturnsUnchanged() {
        let task = Task(id: 7, title: "Short title", description: "", tags: ["#a", "#b"])
        XCTAssertEqual(pickerRowText(task: task, maxWidth: 40), "#7  Short title  #a #b")
    }

    func testRowTooWideDropsTags() {
        let task = Task(id: 7, title: "Short title", description: "", tags: ["#averylongtag"])
        // "#7  Short title" is 15 chars; with tags it would exceed 20.
        XCTAssertEqual(pickerRowText(task: task, maxWidth: 20), "#7  Short title")
    }

    func testTitleTooWideIsTruncatedWithEllipsis() {
        let task = Task(id: 7, title: "A very long title that will not fit", description: "")
        let result = pickerRowText(task: task, maxWidth: 20)
        XCTAssertTrue(result.hasSuffix("\u{2026}"))
        XCTAssertLessThanOrEqual(result.count, 20)
    }

    func testZeroWidthReturnsEmptyString() {
        let task = Task(id: 7, title: "Anything", description: "", tags: ["#a"])
        XCTAssertEqual(pickerRowText(task: task, maxWidth: 0), "")
    }

    func testNegativeWidthReturnsEmptyString() {
        let task = Task(id: 7, title: "Anything", description: "")
        XCTAssertEqual(pickerRowText(task: task, maxWidth: -1), "")
    }
}
