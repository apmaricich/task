import XCTest
@testable import task

/// runEditSession against temp files — the edit flow's spawn/read-back/
/// normalize/validate/save core, with the runEditor seam injected so no real
/// editor is ever launched. Mirrors the temp-store pattern of UIActionsTests.
final class UIEditTests: XCTestCase {
    var store: TaskStore!
    var testFilePath: String!

    override func setUp() {
        super.setUp()
        testFilePath = NSTemporaryDirectory() + "ui_edit_\(UUID().uuidString).json"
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

    private func tempPath(for task: Task, field: EditField) -> String {
        tempFilePath(forTaskId: task.id, field: field)
    }

    /// Runs runEditSession with an injected seam, cleaning the temp file up
    /// afterwards. Returns the EditResult.
    private func runSession(
        task: Task,
        field: EditField,
        seam: (String, String) -> EditorRunOutcome
    ) -> EditResult {
        let filePath = tempPath(for: task, field: field)
        defer { try? FileManager.default.removeItem(atPath: filePath) }
        return runEditSession(store: store, task: task, field: field, runEditor: seam)
    }

    // MARK: - Success

    func testTitleEditIsSaved() {
        let task = store.add(title: "Original", description: "")
        let result = runSession(task: task, field: .title) { _, filePath in
            try? "Renamed title".write(toFile: filePath, atomically: true, encoding: .utf8)
            return .success
        }

        XCTAssertEqual(result, .saved)
        let stored = store.getTask(id: task.id)
        XCTAssertEqual(stored?.title, "Renamed title")
        XCTAssertEqual(stored?.description, "")
    }

    func testDescriptionEditIsSaved() {
        let task = store.add(title: "Keep me", description: "Original")
        let result = runSession(task: task, field: .description) { _, filePath in
            try? "New\nmulti-line\ndescription".write(toFile: filePath, atomically: true, encoding: .utf8)
            return .success
        }

        XCTAssertEqual(result, .saved)
        let stored = store.getTask(id: task.id)
        XCTAssertEqual(stored?.description, "New\nmulti-line\ndescription")
        XCTAssertEqual(stored?.title, "Keep me")
    }

    // MARK: - No changes

    func testUnchangedValueIsNoChanges() {
        let task = store.add(title: "Original", description: "")
        // Fake seam returns success but leaves the file as written by the
        // session (the original value) — no changes to save.
        let result = runSession(task: task, field: .title) { _, _ in .success }

        XCTAssertEqual(result, .noChanges)
        XCTAssertEqual(store.getTask(id: task.id)?.title, "Original")
    }

    // MARK: - Empty title

    func testEmptyTitleIsRejected() {
        let task = store.add(title: "Original", description: "")
        let result = runSession(task: task, field: .title) { _, filePath in
            try? "   \n  ".write(toFile: filePath, atomically: true, encoding: .utf8)
            return .success
        }

        XCTAssertEqual(result, .error("title cannot be empty"))
        XCTAssertEqual(store.getTask(id: task.id)?.title, "Original")
    }

    // MARK: - Editor launch failure

    func testMissingEditorLandsAtCouldNotLaunch() {
        let task = store.add(title: "Original", description: "")
        let result = runSession(task: task, field: .title) { _, _ in .notFound }

        guard case .error(let message) = result else {
            XCTFail("expected .error, got \\(result)")
            return
        }
        XCTAssertTrue(message.contains("could not launch editor"), "expected the launch error: \\(message)")
        XCTAssertEqual(store.getTask(id: task.id)?.title, "Original")
    }

    // MARK: - Failed spawn

    func testFailedSpawnPropagatesMessage() {
        let task = store.add(title: "Original", description: "")
        let result = runSession(task: task, field: .title) { _, _ in
            .failed("editor exited with status 1")
        }

        XCTAssertEqual(result, .error("editor exited with status 1"))
        XCTAssertEqual(store.getTask(id: task.id)?.title, "Original")
    }

    // MARK: - Missing edited file

    func testMissingEditedFileIsAnError() {
        let task = store.add(title: "Original", description: "")
        // Fake seam reports success but the file the session wrote is gone
        // afterwards (an editor that removes its target) — the read-back
        // must fail honestly.
        let result = runSession(task: task, field: .title) { _, filePath in
            try? FileManager.default.removeItem(atPath: filePath)
            return .success
        }

        guard case .error(let message) = result else {
            XCTFail("expected .error, got \\(result)")
            return
        }
        XCTAssertTrue(message.contains("was not found after editor exit"), "expected the missing-file error: \\(message)")
        XCTAssertEqual(store.getTask(id: task.id)?.title, "Original")
    }

    // MARK: - EditResult semantics: .saved / .noChanges / .error

    func testSavedReloadedStoreEqualsFreshRead() {
        // The host re-reads the task from the store before suspending; the
        // session saves through the same store, so a fresh getTask must see
        // the new title.
        let task = store.add(title: "Original", description: "")
        let result = runSession(task: task, field: .title) { _, filePath in
            try? "Second save".write(toFile: filePath, atomically: true, encoding: .utf8)
            return .success
        }

        XCTAssertEqual(result, .saved)
        XCTAssertEqual(store.getTask(id: task.id)?.title, "Second save")
        // updatedDate was bumped by the save.
        XCTAssertNotNil(store.getTask(id: task.id)?.updatedDate)
    }
}
