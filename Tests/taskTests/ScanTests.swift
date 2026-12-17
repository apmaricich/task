import XCTest
@testable import task

/// Tests for the `scan` command (findMatchingDirectories).
///
/// Each test builds a small temp root directory with a fixture layout, scans it,
/// and asserts on the resulting matches and warnings. The temp root is created in
/// setUp and removed in tearDown.
final class ScanTests: XCTestCase {
    var rootPath: String!

    override func setUp() {
        super.setUp()
        rootPath = NSTemporaryDirectory() + "scan_test_" + UUID().uuidString
        try? FileManager.default.createDirectory(atPath: rootPath, withIntermediateDirectories: true)
    }

    override func tearDown() {
        super.tearDown()
        if FileManager.default.fileExists(atPath: rootPath) {
            try? FileManager.default.removeItem(atPath: rootPath)
        }
    }

    // MARK: - Helpers

    /// Create a subdirectory at the given relative path and write the given raw JSON to its tasks.json.
    private func writeTasksJson(at rel: String, raw: String) throws {
        let dir = rootPath + "/" + rel
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try raw.write(to: URL(fileURLWithPath: dir + "/tasks.json"), atomically: true, encoding: .utf8)
    }

    /// Serialize a tasks.json object from a tasks array and optional backlog tags.
    private func makeTasksJson(tasks: [[String: Any]], backlogTags: [String]? = nil) throws -> String {
        var obj: [String: Any] = ["tasks": tasks]
        if let backlogTags = backlogTags {
            obj["config"] = ["backlogTags": backlogTags]
        }
        let data = try JSONSerialization.data(withJSONObject: obj)
        return String(data: data, encoding: .utf8)!
    }

    /// Write a standard open task fixture.
    private func writeOpenTasksJson(at rel: String, tags: [String] = [], backlogTags: [String]? = nil) throws {
        let task: [String: Any] = ["title": "Test Task", "completed": false, "tags": tags]
        try writeTasksJson(at: rel, raw: makeTasksJson(tasks: [task], backlogTags: backlogTags))
    }

    // MARK: - 1. Direct subdirectory with an open task matches

    func testDirectSubdirectoryWithOpenTaskMatches() throws {
        try writeOpenTasksJson(at: "proj")

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, ["proj"])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 2. Subdirectory whose only tasks are completed does not match

    func testSubdirectoryWithOnlyCompletedTasksDoesNotMatch() throws {
        let task: [String: Any] = ["title": "Done", "completed": true, "tags": []]
        try writeTasksJson(at: "done", raw: makeTasksJson(tasks: [task]))

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 3. Open task with a backlog tag does not match

    func testOpenTaskWithBacklogTagDoesNotMatch() throws {
        try writeOpenTasksJson(at: "proj", tags: ["#backlog"], backlogTags: ["#backlog"])

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 4. Backlog tag normalization (both sides)

    func testBacklogNormalizationTaskTagNoHashConfigNoHash() throws {
        // Task tagged "backlog" (no #), config backlogTags ["backlog"] (no #)
        try writeOpenTasksJson(at: "proj", tags: ["backlog"], backlogTags: ["backlog"])

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings, [])
    }

    func testBacklogNormalizationTaskTagHashConfigNoHash() throws {
        // Task tagged "#backlog", config backlogTags ["backlog"]
        try writeOpenTasksJson(at: "proj", tags: ["#backlog"], backlogTags: ["backlog"])

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 5. Depth 2 nesting: matched at depth 3, not at depth 1

    func testNestedSubdirectoryDepthTwoMatchesWithDepthThreeNotDepthOne() throws {
        try writeOpenTasksJson(at: "a/sub")

        let deep = findMatchingDirectories(root: rootPath, depth: 3)
        XCTAssertEqual(deep.matches, ["sub"])

        let shallow = findMatchingDirectories(root: rootPath, depth: 1)
        XCTAssertEqual(shallow.matches, [])
    }

    // MARK: - 6. Depth 3 nesting: matched at depth 3, not at depth 2

    func testNestedSubdirectoryDepthThreeMatchesWithDepthThreeNotDepthTwo() throws {
        try writeOpenTasksJson(at: "a/b/c")

        let deep = findMatchingDirectories(root: rootPath, depth: 3)
        XCTAssertEqual(deep.matches, ["c"])

        let shallow = findMatchingDirectories(root: rootPath, depth: 2)
        XCTAssertEqual(shallow.matches, [])
    }

    // MARK: - 7. Dot-prefixed directories are never enumerated

    func testDotPrefixedDirectoriesAreSkipped() throws {
        try writeOpenTasksJson(at: ".git")
        try writeOpenTasksJson(at: ".hidden")
        try writeOpenTasksJson(at: ".git/sub")
        try writeOpenTasksJson(at: "real")

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, ["real"])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 8. Symlinked directories are never followed

    func testSymlinkedSubdirectoryIsSkipped() throws {
        try writeOpenTasksJson(at: "real")
        let linkPath = rootPath + "/link"
        try FileManager.default.createSymbolicLink(
            atPath: linkPath,
            withDestinationPath: rootPath + "/real"
        )

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, ["real"])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 9. The root itself is never listed

    func testRootItselfIsNeverMatched() throws {
        // A tasks.json directly in the root must not produce a match or warning.
        let rootTasksPath = rootPath + "/tasks.json"
        try makeTasksJson(tasks: [["title": "Root", "completed": false, "tags": []]])
            .write(to: URL(fileURLWithPath: rootTasksPath), atomically: true, encoding: .utf8)

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 10. Missing tasks.json: not matched, no warnings

    func testMissingTasksJsonIsNotACandidate() throws {
        try writeOpenTasksJson(at: "sibling")
        // "empty" deliberately has no tasks.json
        try FileManager.default.createDirectory(
            atPath: rootPath + "/empty",
            withIntermediateDirectories: true
        )

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, ["sibling"])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 11. Corrupt tasks.json: warning, no match, scan continues

    func testCorruptTasksJsonProducesWarningAndSkipsDirectory() throws {
        try writeTasksJson(at: "bad", raw: "this is not JSON at all {{{")
        try writeOpenTasksJson(at: "good")

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, ["good"])
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertTrue(result.warnings[0].contains("bad/tasks.json"),
                      "warning should contain the relative path, got: \(result.warnings)")
    }

    // MARK: - 12. tasks.json containing a JSON array: not an object

    func testRootLevelJSONArrayProducesWarning() throws {
        try writeTasksJson(at: "bad", raw: "[1, 2, 3]")

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertTrue(result.warnings[0].contains("bad/tasks.json"))
    }

    // MARK: - 13. "tasks" as a non-array

    func testNonArrayTasksFieldProducesWarning() throws {
        try writeTasksJson(at: "bad", raw: #"{"tasks": "nope"}"#)

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertTrue(result.warnings[0].contains("bad/tasks.json"))
    }

    // MARK: - 14. config.backlogTags as a non-array

    func testNonArrayBacklogTagsProducesWarning() throws {
        try writeTasksJson(at: "bad", raw: "{\"tasks\": [], \"config\": {\"backlogTags\": \"#backlog\"}}")

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertTrue(result.warnings[0].contains("bad/tasks.json"))
    }

    // MARK: - 15. Matches are sorted and deduplicated by base name

    func testMatchesAreSortedAndDeduplicatedByBaseName() throws {
        // Same base name ("sub") at two different depths.
        try writeOpenTasksJson(at: "sub")
        try writeOpenTasksJson(at: "a/sub")

        let result = findMatchingDirectories(root: rootPath, depth: 3)

        XCTAssertEqual(result.matches, ["sub"])
        XCTAssertEqual(result.warnings, [])
    }

    // MARK: - 16. Depth 0 scans nothing

    func testDepthZeroYieldsNoMatches() throws {
        try writeOpenTasksJson(at: "proj")

        let result = findMatchingDirectories(root: rootPath, depth: 0)

        XCTAssertEqual(result.matches, [])
        XCTAssertEqual(result.warnings, [])
    }
}
