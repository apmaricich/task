import XCTest
@testable import task

// MARK: - Fixtures

private func detailTask(
    id: Int = 1,
    title: String = "Write the docs",
    description: String = "",
    completed: Bool = false,
    tags: [String] = [],
    createdDate: Double = 1700000000
) -> Task {
    var task = Task(id: id, title: title, description: description, tags: tags)
    task.completed = completed
    task.createdDate = createdDate
    return task
}

private func model(
    tasks: [Task] = [detailTask()],
    selection: Int = 0,
    showHelp: Bool = false,
    mode: UIMode = .normal
) -> TaskUI {
    var state = TaskUI()
    state.tasks = tasks
    state.selection = selection
    state.showHelp = showHelp
    state.mode = mode
    state.agentTags = ["#working"]
    return state
}

private func frame(_ state: TaskUI, width: Int = 100, height: Int = 12) -> String {
    renderTaskFrame(
        model: state,
        headerCounts: ListHeaderCounts(uncompleted: state.count, completed: 0, hiddenBacklog: 0),
        pinCount: 0,
        width: width,
        height: height
    )
}

final class UIDetailLinesTests: XCTestCase {
    func testIncludesIdTitleAndStatusMarker() {
        let lines = uiDetailLines(task: detailTask(id: 3, title: "Write the docs"), agentTags: ["#working"], width: 60)
        let joined = lines.joined(separator: "\n")

        XCTAssertTrue(joined.contains("#3"))
        XCTAssertTrue(joined.contains("Write the docs"))
        XCTAssertTrue(joined.contains("[ ]"))
    }

    func testCompletedTaskMarksStatusX() {
        let lines = uiDetailLines(task: detailTask(completed: true), agentTags: [], width: 60)
        XCTAssertTrue(lines.joined(separator: "\n").contains("[x]"))
    }

    func testAgentTagTitleUsesOrangeAndIndicator() {
        let lines = uiDetailLines(task: detailTask(tags: ["#working"]), agentTags: ["#working"], width: 60)
        let first = lines[0]

        XCTAssertTrue(first.contains("\u{1b}[38;5;208m"), "expected orange title: \(first)")
        XCTAssertTrue(first.contains("> "), "expected the CLI's '>' agent indicator: \(first)")
        XCTAssertTrue(first.contains("Write the docs"))
    }

    func testNonAgentTitleHasNoOrangeIndicator() {
        let lines = uiDetailLines(task: detailTask(tags: ["#other"]), agentTags: ["#working"], width: 60)
        let first = lines[0]

        XCTAssertFalse(first.contains("\u{1b}[38;5;208m"))
        XCTAssertFalse(first.contains("> "))
        XCTAssertTrue(first.contains("Write the docs"))
    }

    func testEmptyDescriptionShowsPlaceholder() {
        let lines = uiDetailLines(task: detailTask(description: ""), agentTags: [], width: 60)
        XCTAssertTrue(lines.joined(separator: "\n").contains("(no description)"))
    }

    func testLongDescriptionWrapsAcrossLines() {
        let long = String(repeating: "word ", count: 40).trimmingCharacters(in: .whitespaces)
        let lines = uiDetailLines(task: detailTask(description: long), agentTags: [], width: 30)
        let descriptionLines = lines.filter { $0.hasPrefix("  ") && !$0.contains("C:") && !$0.contains("U:") && !$0.contains("D:") && !$0.contains("(no description)") }

        // The description wraps onto multiple lines (indent of two spaces).
        XCTAssertGreaterThan(descriptionLines.count, 1)
        XCTAssertTrue(descriptionLines.allSatisfy { $0.count > 2 })
    }

    func testDatesLinesContainCUDPrefixes() {
        let task = detailTask(createdDate: 1700000000)
        var updated = task
        updated.updatedDate = 1710000000
        updated.completedDate = 1720000000

        let lines = uiDetailLines(task: updated, agentTags: [], width: 60)
        let joined = lines.joined(separator: "\n")

        XCTAssertTrue(joined.contains("C: "))
        XCTAssertTrue(joined.contains("U: "))
        XCTAssertTrue(joined.contains("D: "))
        XCTAssertFalse(joined.contains("N/A"))
    }

    func testEmptyTagsOmittedLine() {
        let lines = uiDetailLines(task: detailTask(tags: []), agentTags: [], width: 60)
        XCTAssertFalse(lines.joined(separator: "\n").contains("Tags:"))
    }

    func testTagsLineIncludesTags() {
        let lines = uiDetailLines(task: detailTask(tags: ["#working", "#ui"]), agentTags: [], width: 60)
        let joined = lines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("Tags:"))
        XCTAssertTrue(joined.contains("#working"))
        XCTAssertTrue(joined.contains("#ui"))
    }
}

final class UILayoutRenderTests: XCTestCase {
    func testWideFrameHasListAndDetailColumns() {
        let state = model(tasks: [detailTask(id: 1), detailTask(id: 2, title: "Second")])
        let rendered = frame(state, width: 100, height: 12)
        let lines = rendered.components(separatedBy: "\r\n")

        // Header + divider + body + status bar: 12 lines exactly.
        XCTAssertEqual(lines.count, 12)

        // First body line: the list column (">  [ ] #1") comes before the detail
        // pane's own "#1" marker.
        let firstBodyLine = lines[2]
        var searchRange = firstBodyLine.startIndex..<firstBodyLine.endIndex
        var occurrences: [String.Index] = []
        while let range = firstBodyLine.range(of: "#1", range: searchRange) {
            occurrences.append(range.lowerBound)
            searchRange = range.upperBound..<firstBodyLine.endIndex
        }
        XCTAssertGreaterThanOrEqual(occurrences.count, 2, "list + detail pane both show the task id: \(firstBodyLine)")
    }

    func testNarrowFramePutsDetailBelowList() {
        let state = model(tasks: [detailTask(id: 1), detailTask(id: 2, title: "Second")], selection: 0)
        let rendered = frame(state, width: 80, height: 14)
        let lines = rendered.components(separatedBy: "\r\n")

        XCTAssertEqual(lines.count, 14)

        // In the narrow layout, the list row and the detail pane live on
        // different lines, with the list above the detail.
        let listLineIndex = lines.firstIndex { $0.contains("#1") }!
        let detailLineIndex = lines.lastIndex { $0.contains("#1") }!
        XCTAssertLessThan(listLineIndex, detailLineIndex)
        XCTAssertNotEqual(listLineIndex, detailLineIndex)
    }

    func testEmptyListRendersEmptyStateAndFitsHeight() {
        let state = model(tasks: [])
        let rendered = frame(state, width: 80, height: 10)
        let lines = rendered.components(separatedBy: "\r\n")

        XCTAssertEqual(lines.count, 10)
        XCTAssertTrue(rendered.contains("No tasks yet."))
    }

    func testFrameExactlyFillsHeightWide() {
        let state = model(tasks: (1...5).map { detailTask(id: $0) }, selection: 4)
        let rendered = frame(state, width: 140, height: 20)
        XCTAssertEqual(rendered.components(separatedBy: "\r\n").count, 20)
    }

    func testLongTaskClampsWidthWithoutBreakingLayout() {
        let long = String(repeating: "x", count: 200)
        let state = model(tasks: [detailTask(id: 1, title: long)], selection: 0)
        let rendered = frame(state, width: 100, height: 12)
        for line in rendered.components(separatedBy: "\r\n") {
            XCTAssertLessThanOrEqual(visibleWidth(line), 100)
        }
    }
}

final class UIStatusBarTests: XCTestCase {
    func testNormalHintsMentionSlice2Keys() {
        let bar = uiStatusBarLine(model: model(), width: 100)
        XCTAssertTrue(bar.contains("Space done"))
        XCTAssertTrue(bar.contains("p pin"))
        XCTAssertTrue(bar.contains("d delete"))
        XCTAssertTrue(bar.contains("q quit"))
    }

    func testNormalHintsMentionAdd() {
        let bar = uiStatusBarLine(model: model(), width: 100)
        XCTAssertTrue(bar.contains("a add"))
    }

    func testConfirmModeShowsDeletePrompt() {
        let state = model(selection: 0, mode: .confirm)
        let bar = uiStatusBarLine(model: state, width: 100)
        XCTAssertTrue(bar.contains("Delete task #1?"))
        XCTAssertTrue(bar.contains("y confirm"))
        XCTAssertTrue(bar.contains("Esc cancel"))
    }

    func testConfirmModePromptSurvivesTitleTruncation() {
        let longTitle = String(repeating: "t", count: 200)
        let state = model(tasks: [detailTask(id: 7, title: longTitle)], selection: 0, mode: .confirm)
        let bar = uiStatusBarLine(model: state, width: 40)
        XCTAssertTrue(bar.contains("Delete task #7?"))
    }
}

final class UIHelpOverlayTests: XCTestCase {
    func testOverlayDocumentsSlice2Keys() {
        let lines = uiHelpOverlayLines(width: 60)
        let joined = lines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("Space"))
        XCTAssertTrue(joined.contains("pin"))
        XCTAssertTrue(joined.contains("delete"))
        XCTAssertTrue(joined.contains("q"))
    }

    func testOverlayDocumentsAddKey() {
        let lines = uiHelpOverlayLines(width: 60)
        let joined = lines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("a"))
        XCTAssertTrue(joined.contains("add: inline title prompt"))
    }

    func testHelpOverlayReplacesMiddleRows() {
        let state = model(showHelp: true)
        let rendered = frame(state, width: 100, height: 24)
        let lines = rendered.components(separatedBy: "\r\n")

        // The overlay box is drawn in the middle rows, below the header.
        XCTAssertTrue(lines.contains { $0.contains("+--") })
        XCTAssertTrue(lines.contains { $0.contains("Space         toggle done") })
        // The header and the status bar survive the overlay.
        XCTAssertTrue(lines[0].contains("task ui"))
        XCTAssertTrue(lines[23].contains("Esc/? close"))
    }

    func testHelpOverlayCropsGracefullyOnTinyFrames() {
        let state = model(showHelp: true)
        let rendered = frame(state, width: 100, height: 12)
        let lines = rendered.components(separatedBy: "\r\n")

        // A short frame still renders exactly its height; the overlay body is
        // drawn even if the borders fall off (the slice-1 convention).
        XCTAssertEqual(lines.count, 12)
        XCTAssertTrue(lines.contains { $0.contains("Space") })
    }
}

// MARK: - Input line (slice 3)

final class UIInputLineTests: XCTestCase {
    private func inputState(inputText: String, mode: UIMode = .input) -> TaskUI {
        var state = model(tasks: [detailTask()], selection: 0)
        state.mode = mode
        state.inputText = inputText
        return state
    }

    func testLineRendersPromptTextAndCursor() {
        let line = uiInputLine(model: inputState(inputText: "ship slice 3"), width: 80)

        XCTAssertTrue(line.contains("Title: "), "expected the prompt: \(line)")
        XCTAssertTrue(line.contains("ship slice 3"), "expected typed text: \(line)")
        XCTAssertTrue(line.contains("\u{258f}"), "expected the cursor block: \(line)")
    }

    func testLineShowsEnterSaveAndCancelHints() {
        let line = uiInputLine(model: inputState(inputText: "x"), width: 80)

        XCTAssertTrue(line.contains("Enter save"))
        XCTAssertTrue(line.contains("Esc cancel"))
    }

    func testEmptyTitleShowsTitleRequiredHint() {
        let line = uiInputLine(model: inputState(inputText: ""), width: 80)

        XCTAssertTrue(line.contains("(title required)"))
    }

    func testWhitespaceOnlyTitleShowsTitleRequiredHint() {
        let line = uiInputLine(model: inputState(inputText: "   \n  "), width: 80)

        XCTAssertTrue(line.contains("(title required)"))
    }

    func testTypedTitleSuppressesTheRequiredHint() {
        let line = uiInputLine(model: inputState(inputText: "real title"), width: 80)

        XCTAssertFalse(line.contains("(title required)"))
    }

    func testLineTruncatesToWidth() {
        let line = uiInputLine(model: inputState(inputText: String(repeating: "x", count: 200)), width: 40)

        XCTAssertLessThanOrEqual(visibleWidth(line), 40)
    }

    func testLineNeverSplitsAnAnsiEscapeWhenTruncating() {
        // The cursor and hints embed escape sequences; a narrow width must cut
        // the line without splitting one.
        let line = uiInputLine(model: inputState(inputText: "xxxx"), width: 24)

        XCTAssertLessThanOrEqual(visibleWidth(line), 24)
        // A dangling CSI escape would appear as an ESC with no final byte.
        XCTAssertFalse(line.hasSuffix("\u{1b}"), "truncation left a dangling ESC: \(line)")
    }
}

// MARK: - Input mode frame (slice 3)

final class UIInputModeFrameTests: XCTestCase {
    func testInputModeFrameUsesInputLineAsStatusBar() {
        var state = model()
        state.mode = .input
        state.inputText = "ship"

        let rendered = frame(state, width: 100, height: 12)
        let lines = rendered.components(separatedBy: "\r\n")

        XCTAssertEqual(lines.count, 12)
        let statusLine = lines.last!
        XCTAssertTrue(statusLine.contains("Title: "), "expected the input line as the last row: \(statusLine)")
        XCTAssertFalse(statusLine.contains("Space done"), "normal hints must not show in input mode")
    }

    func testInputModeFrameKeepsHeaderAndDivider() {
        var state = model()
        state.mode = .input
        state.inputText = "ship"

        let rendered = frame(state, width: 100, height: 12)
        let lines = rendered.components(separatedBy: "\r\n")

        XCTAssertTrue(lines[0].contains("task ui"))
        XCTAssertTrue(lines[1].contains("-"))
    }

    func testInputModeEmptyListStillRendersFrame() {
        var state = model(tasks: [])
        state.mode = .input
        state.inputText = "x"

        let rendered = frame(state, width: 80, height: 10)
        let lines = rendered.components(separatedBy: "\r\n")

        XCTAssertEqual(lines.count, 10)
        XCTAssertTrue(rendered.contains("No tasks yet."), "empty state still renders in input mode")
        XCTAssertTrue(lines.last!.contains("Title: "), "the input line is always visible")
    }

    func testInputModeFrameStaysExactHeight() {
        var state = model(tasks: (1...5).map { detailTask(id: $0) }, selection: 4)
        state.mode = .input
        state.inputText = "x"

        let rendered = frame(state, width: 140, height: 20)

        XCTAssertEqual(rendered.components(separatedBy: "\r\n").count, 20)
    }

    func testInputModeConfirmStylePromptIsNotShown() {
        // The confirm prompt and the input line never coexist.
        var state = model(selection: 0, mode: .input)
        state.inputText = "x"

        let rendered = frame(state, width: 100, height: 12)

        XCTAssertFalse(rendered.contains("Delete task #1?"))
    }
}
