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
        // The hints string is ~142 cols — at a 100-col pane it truncates
        // (honest — the help overlay is the full table), so this test uses a
        // width where the whole list shows.
        let bar = uiStatusBarLine(model: model(), width: 150)
        XCTAssertTrue(bar.contains("Space done"))
        XCTAssertTrue(bar.contains("p pin"))
        XCTAssertTrue(bar.contains("d delete"))
        XCTAssertTrue(bar.contains("q quit"))
    }

    func testNormalHintsMentionSearchRemindersAndVisibility() {
        let bar = uiStatusBarLine(model: model(), width: 140)
        XCTAssertTrue(bar.contains("/ search"))
        XCTAssertTrue(bar.contains("r reminders"))
        XCTAssertTrue(bar.contains("B/C visibility"))
    }

    func testNormalHintsMentionAdd() {
        let bar = uiStatusBarLine(model: model(), width: 100)
        XCTAssertTrue(bar.contains("a add"))
    }

    func testFullHintsSurviveAtWideWidths() {
        // >= the threshold the full honest set is used, and it fits at 150.
        let bar = uiStatusBarLine(model: model(), width: 150)
        XCTAssertTrue(bar.contains("Space done"))
        XCTAssertTrue(bar.contains("/ search"))
        XCTAssertTrue(bar.contains("r reminders"))
        XCTAssertTrue(bar.contains("B/C visibility"))
        XCTAssertTrue(bar.contains("q quit"))
    }

    func testCompactHintsAtNarrowWidths() {
        // Below the threshold the compact set is used: every key still
        // listed, just without the verbs — so the tail (help/quit) survives.
        let bar = uiStatusBarLine(model: model(), width: 60)
        XCTAssertTrue(bar.contains("j/k"))
        XCTAssertTrue(bar.contains("Enter"))
        XCTAssertTrue(bar.contains("Space"))
        XCTAssertTrue(bar.contains("?"))
        XCTAssertTrue(bar.contains("q"))
        XCTAssertFalse(bar.contains("delete"), "wordy hints must be gone at narrow widths: \(bar)")
        XCTAssertFalse(bar.contains("reminders"), "wordy hints must be gone at narrow widths: \(bar)")
        XCTAssertFalse(bar.contains("visibility"), "wordy hints must be gone at narrow widths: \(bar)")
    }

    func testHintsThresholdBoundary() {
        // >= 100: the full set. < 100 (here 99): the compact set.
        let wide = uiNormalModeHints(width: 100)
        XCTAssertTrue(wide.contains("Space done"))
        XCTAssertTrue(wide.contains("B/C visibility"))

        let narrow = uiNormalModeHints(width: 99)
        XCTAssertFalse(narrow.contains("Space done"))
        XCTAssertTrue(narrow.contains("Space"))
        XCTAssertTrue(narrow.contains("q"))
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

// MARK: - Field picker line (slice 4)

final class UIFieldPickerLineTests: XCTestCase {
    private func pickerModel(tasks: [Task] = [detailTask()], index: Int = 0) -> TaskUI {
        var state = TaskUI()
        state.tasks = tasks
        state.mode = .fieldPicker
        state.fieldPickerIndex = index
        return state
    }

    func testRendersBothFieldsWithSelectedMarker() {
        let line = uiFieldPickerLine(model: pickerModel(index: 0), width: 80)
        XCTAssertTrue(line.contains("title"), "expected title: \(line)")
        XCTAssertTrue(line.contains("description"), "expected description: \(line)")
        XCTAssertTrue(line.contains("> title"), "expected the marker on title: \(line)")
        XCTAssertFalse(line.contains("> description"), "marker must not move: \(line)")
    }

    func testSelectedMarkerFollowsPickerIndex() {
        let line = uiFieldPickerLine(model: pickerModel(index: 1), width: 80)
        XCTAssertTrue(line.contains("> description"))
        XCTAssertFalse(line.contains("> title"))
    }

    func testShowsHLeftEnterEditAndCancelHints() {
        let line = uiFieldPickerLine(model: pickerModel(index: 0), width: 100)
        XCTAssertTrue(line.contains("h/l choose"))
        XCTAssertTrue(line.contains("Enter edit"))
        XCTAssertTrue(line.contains("Esc cancel"))
        XCTAssertFalse(line.contains("Enter choose"))
    }

    func testTruncatesToWidth() {
        let line = uiFieldPickerLine(model: pickerModel(index: 0), width: 30)
        XCTAssertLessThanOrEqual(visibleWidth(line), 30)
    }

    func testClampsOutOfRangePickerIndex() {
        // Defensive: an out-of-range index is clamped rather than crashing.
        let line = uiFieldPickerLine(model: pickerModel(index: 9), width: 80)
        XCTAssertTrue(line.contains("description"))
    }

    func testEmptyListDoesNotCrash() {
        let line = uiFieldPickerLine(model: pickerModel(tasks: [], index: 0), width: 80)
        XCTAssertTrue(line.contains("title"))
    }
}

// MARK: - Field picker frame (slice 4)

final class UIFieldPickerFrameTests: XCTestCase {
    private func pickerFrame(tasks: [Task] = [detailTask()], index: Int = 0, width: Int = 100, height: Int = 12) -> String {
        var state = model(tasks: tasks)
        state.mode = .fieldPicker
        state.fieldPickerIndex = index
        return frame(state, width: width, height: height)
    }

    func testFrameUsesPickerLineAsStatusBar() {
        let rendered = pickerFrame()
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 12)
        XCTAssertTrue(lines.last!.contains("h/l choose"), "expected the picker line: \(lines.last!)")
        XCTAssertFalse(lines.last!.contains("Space done"), "normal hints must not show in the picker mode")
    }

    func testFrameKeepsHeaderAndDivider() {
        let rendered = pickerFrame(index: 1)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertTrue(lines[0].contains("task ui"))
        XCTAssertTrue(lines[1].contains("-"))
    }

    func testEmptyListStillRendersFrame() {
        let rendered = pickerFrame(tasks: [], width: 80, height: 10)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 10)
        XCTAssertTrue(rendered.contains("No tasks yet."))
        XCTAssertTrue(lines.last!.contains("h/l choose"))
    }

    func testPickerFrameExactHeight() {
        let rendered = pickerFrame(index: 1, width: 140, height: 20)
        XCTAssertEqual(rendered.components(separatedBy: "\r\n").count, 20)
    }
}

// MARK: - Transient error line (slice 4)

final class UITransientMessageTests: XCTestCase {
    func testNormalModeErrorReplacesStatusBarHints() {
        var state = model()
        state.transientMessage = "Error: boom"
        let bar = uiStatusBarLine(model: state, width: 100)
        XCTAssertTrue(bar.contains("Error: boom"))
        XCTAssertTrue(bar.contains("\u{1b}[38;5;167m"), "expected the red error color: \(bar)")
        XCTAssertFalse(bar.contains("Space done"), "hints must not show when an error is pending")
    }

    func testConfirmModeErrorReplacesTheDeletePrompt() {
        var state = model(mode: .confirm)
        state.transientMessage = "Error: boom"
        let bar = uiStatusBarLine(model: state, width: 100)
        XCTAssertTrue(bar.contains("Error: boom"))
        XCTAssertFalse(bar.contains("Delete task #1?"), "the confirm prompt must not show when an error is pending")
    }

    func testFrameRendersTheErrorInsteadOfHints() {
        var state = model()
        state.transientMessage = "Error: save failed"
        let rendered = frame(state, width: 100, height: 12)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertTrue(lines.last!.contains("Error: save failed"))
    }

    func testHelpOverlayOpenWithEmptyListDoesNotBreak() {
        // Help open + an empty list — the overlay must still render (the list
        // being empty must not crash the frame).
        var state = model(tasks: [], showHelp: true)
        let rendered = frame(state, width: 80, height: 12)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 12)
        XCTAssertTrue(rendered.contains("Key help"))
        XCTAssertTrue(lines[0].contains("task ui"))
    }
}

// MARK: - Slice 5: search header + input line

final class UIHeaderSuffixTests: XCTestCase {
    private func headerCounts() -> ListHeaderCounts {
        ListHeaderCounts(uncompleted: 3, completed: 1, hiddenBacklog: 0)
    }

    func testEmptyQueryHasNoFilterSuffix() {
        let line = uiHeaderLine(headerCounts: headerCounts(), pinCount: 0, width: 100)
        XCTAssertFalse(line.contains("filter:"))
        XCTAssertTrue(line.contains("Tasks:"))
    }

    func testActiveQueryAppendsDimSuffixAfterCounts() {
        let line = uiHeaderLine(headerCounts: headerCounts(), pinCount: 0, width: 100, searchText: "bug")
        XCTAssertTrue(line.contains("filter: bug"), "expected the filter suffix: \(line)")
        XCTAssertTrue(line.contains("Tasks:"), "counts still render: \(line)")
        // Dim color wrapping the suffix.
        XCTAssertTrue(line.contains("\u{1b}[2mfilter:"), "suffix must be dimmed: \(line)")
    }

    func testSuffixIsTruncatedNeverSplitAtEscape() {
        let line = uiHeaderLine(headerCounts: headerCounts(), pinCount: 0, width: 40, searchText: String(repeating: "x", count: 60))
        XCTAssertLessThanOrEqual(visibleWidth(line), 40)
    }
}

final class UISearchInputLineTests: XCTestCase {
    private func searchState(inputText: String = "") -> TaskUI {
        var state = model(tasks: [detailTask()], selection: 0)
        state.mode = .input
        state.inputPurpose = .search
        state.inputText = inputText
        return state
    }

    func testLineRendersSearchPromptNotTitle() {
        let line = uiInputLine(model: searchState(inputText: "ship"), width: 80)
        XCTAssertTrue(line.contains("Search: "), "expected the Search prompt: \(line)")
        XCTAssertFalse(line.contains("Title: "))
        XCTAssertTrue(line.contains("ship"))
    }

    func testLineShowsSearchHints() {
        let line = uiInputLine(model: searchState(inputText: "x"), width: 80)
        XCTAssertTrue(line.contains("Enter done"))
        XCTAssertTrue(line.contains("Esc clear"))
        XCTAssertFalse(line.contains("Enter save"), "search mode uses its own hints")
    }

    func testEmptySearchQueryShowsHintsNotRequiredHint() {
        let line = uiInputLine(model: searchState(inputText: ""), width: 80)
        XCTAssertTrue(line.contains("Search: "))
        XCTAssertFalse(line.contains("(title required)"), "the add-purpose hint never shows in search mode")
        XCTAssertTrue(line.contains("Enter done"))
    }

    func testLineTruncatesToWidth() {
        let line = uiInputLine(model: searchState(inputText: String(repeating: "x", count: 200)), width: 40)
        XCTAssertLessThanOrEqual(visibleWidth(line), 40)
    }
}

// MARK: - Backlog add render (task #136)

final class UIBacklogAddRenderTests: XCTestCase {
    private func backlogState(inputText: String = "") -> TaskUI {
        var state = model(tasks: [detailTask()], selection: 0)
        state.mode = .input
        state.inputPurpose = .addBacklog
        state.inputText = inputText
        return state
    }

    func testFullHintsContainBacklogKey() {
        // >= the width threshold: the full wording, including the backlog key.
        let hints = uiNormalModeHints(width: 100)
        XCTAssertTrue(hints.contains("b backlog"), "expected the full-width 'b backlog' hint: \(hints)")
    }

    func testCompactHintsContainBacklogKeyAlongsideOthers() {
        // Below the threshold: every key still listed, verbs dropped.
        let hints = uiNormalModeHints(width: 40)
        XCTAssertTrue(hints.contains("b"), "expected the compact b key: \(hints)")
        XCTAssertTrue(hints.contains("j/k"))
        XCTAssertTrue(hints.contains("Enter"))
        XCTAssertTrue(hints.contains("Space"))
        XCTAssertTrue(hints.contains("d"))
        XCTAssertTrue(hints.contains("/"))
        XCTAssertTrue(hints.contains("r"))
        XCTAssertTrue(hints.contains("?"))
        XCTAssertTrue(hints.contains("q"))
        // The verbs must still be dropped — the compact set is bare keys.
        XCTAssertFalse(hints.contains("backlog"), "compact form drops the verbs: \(hints)")
    }

    func testHelpOverlayDocumentsBacklogAddKey() {
        let lines = uiHelpOverlayLines(width: 60)
        let joined = lines.joined(separator: "\n")
        let backlogLine = lines.first { line in
            let unboxed = line.replacingOccurrences(of: "|", with: "").trimmingCharacters(in: .whitespaces)
            return unboxed.hasPrefix("b") && unboxed.contains("backlog")
        }
        XCTAssertNotNil(backlogLine, "expected a bare 'b' key line: \(lines)")
        XCTAssertTrue(joined.contains("add to backlog"), "expected the backlog verb: \(joined)")
    }

    func testBacklogInputLineShowsMarkerAndTypedText() {
        let line = uiInputLine(model: backlogState(inputText: "ship"), width: 80)
        XCTAssertTrue(line.contains("Title: "), "expected the add prompt: \(line)")
        XCTAssertTrue(line.contains("(backlog)"), "expected the backlog marker: \(line)")
        XCTAssertTrue(line.contains("\u{258f}"), "expected the cursor block: \(line)")
        XCTAssertTrue(line.contains("ship"), "expected the typed text: \(line)")
        XCTAssertFalse(line.contains("Search:"), "the add prompt must not read Search: \(line)")
    }

    func testBacklogInputLineMarkerIsDimmed() {
        let line = uiInputLine(model: backlogState(inputText: "x"), width: 80)
        XCTAssertTrue(line.contains("\u{1b}[2m(backlog)"), "expected the dim marker: \(line)")
    }

    func testBacklogInputLineEmptyTitleShowsRequiredHint() {
        let line = uiInputLine(model: backlogState(inputText: ""), width: 80)
        XCTAssertTrue(line.contains("(title required)"), "expected the red required hint: \(line)")
        XCTAssertTrue(line.contains("(backlog)"), "the marker must still show: \(line)")
        XCTAssertFalse(line.contains("Search:"), "the add prompt must not read Search: \(line)")
    }

    func testBacklogInputLineWhitespaceTitleShowsRequiredHint() {
        let line = uiInputLine(model: backlogState(inputText: "   \n  "), width: 80)
        XCTAssertTrue(line.contains("(title required)"), "expected the red required hint: \(line)")
    }

    func testPlainAddHasNoBacklogMarker() {
        var state = model(tasks: [detailTask()], selection: 0)
        state.mode = .input
        state.inputText = "x"
        let line = uiInputLine(model: state, width: 80)
        XCTAssertFalse(line.contains("(backlog)"), "plain add must not show the backlog marker: \(line)")
        XCTAssertTrue(line.contains("Title: "))
        XCTAssertTrue(line.contains("x"))
    }
}

// MARK: - Slice 5: reminders panel

final class UIRemindersPanelTests: XCTestCase {
    private func reminder(id: Int, text: String) -> Reminder {
        Reminder(id: id, text: text)
    }

    private func panelModel(reminders: [Reminder], showReminders: Bool = true) -> TaskUI {
        var state = TaskUI()
        state.reminders = reminders
        state.showReminders = showReminders
        return state
    }

    func testPanelHiddenWhenOff() {
        let lines = uiRemindersPanelLines(model: panelModel(reminders: [reminder(id: 1, text: "a")], showReminders: false), width: 60)
        XCTAssertTrue(lines.isEmpty, "hidden panel draws no lines")
    }

    func testPanelShowsDimHeaderAndReminders() {
        let lines = uiRemindersPanelLines(model: panelModel(reminders: [reminder(id: 1, text: "buy groceries")]), width: 60)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].contains("Reminders"))
        XCTAssertTrue(lines[1].contains("#1"))
        XCTAssertTrue(lines[1].contains("buy groceries"))
    }

    func testPanelCapsAtFourReminders() {
        let reminders = (1...6).map { reminder(id: $0, text: "r\($0)") }
        let lines = uiRemindersPanelLines(model: panelModel(reminders: reminders), width: 60)
        // 1 header + 4 reminders (the cap) — never more.
        XCTAssertEqual(lines.count, 5)
        XCTAssertFalse(lines.joined(separator: " ").contains("#6"))
    }

    func testPanelEmptyStateShowsDimLine() {
        let lines = uiRemindersPanelLines(model: panelModel(reminders: []), width: 60)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[1].contains("(no reminders yet)"))
    }

    func testPanelLinesTruncateToWidthWithoutSplittingAnsi() {
        let long = String(repeating: "x", count: 200)
        let lines = uiRemindersPanelLines(model: panelModel(reminders: [reminder(id: 1, text: long)]), width: 30)
        for line in lines {
            XCTAssertLessThanOrEqual(visibleWidth(line), 30)
        }
        // Never a dangling ESC at the boundary.
        for line in lines {
            XCTAssertFalse(line.hasSuffix("\u{1b}"), "dangling ESC: \(line)")
        }
    }

    func testPanelLinesAreFullWidth() {
        let lines = uiRemindersPanelLines(model: panelModel(reminders: [reminder(id: 1, text: "short")]), width: 50)
        for line in lines {
            XCTAssertEqual(visibleWidth(line), 50, "every panel line fills the width: \(line)")
        }
    }

    func testPanelHeightMatchesLineCount() {
        let withTwo = panelModel(reminders: [reminder(id: 1, text: "a"), reminder(id: 2, text: "b")])
        XCTAssertEqual(uiRemindersPanelHeight(model: withTwo), 3)
        XCTAssertEqual(uiRemindersPanelHeight(model: panelModel(reminders: [])), 2)
        XCTAssertEqual(uiRemindersPanelHeight(model: panelModel(reminders: [reminder(id: 1, text: "a")], showReminders: false)), 0)
    }
}

// MARK: - Slice 5: frames with the panel + overlay

final class UIPanelFrameTests: XCTestCase {
    private func panelModel(width: Int = 100, height: Int = 16, narrow: Bool = false, showHelp: Bool = false, reminders: [Reminder]? = nil) -> TaskUI {
        var state = model(tasks: [detailTask(id: 1), detailTask(id: 2, title: "Second")], selection: 0)
        state.reminders = reminders ?? [Reminder(id: 1, text: "buy milk"), Reminder(id: 2, text: "call Mom")]
        state.showReminders = true
        state.showHelp = showHelp
        return state
    }

    private func frameWithReminders(_ state: TaskUI, width: Int = 100, height: Int = 16) -> String {
        renderTaskFrame(
            model: state,
            headerCounts: ListHeaderCounts(uncompleted: state.count, completed: 0, hiddenBacklog: 0),
            pinCount: 0,
            width: width,
            height: height
        )
    }

    func testWideFrameWithPanelKeepsExactHeight() {
        let state = panelModel(width: 120, height: 20)
        let rendered = frameWithReminders(state, width: 120, height: 20)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 20)
        // The panel sits between the body and the status bar.
        XCTAssertTrue(lines.contains { $0.contains("Reminders") && visibleWidth($0) == 120 })
        XCTAssertEqual(lines.last?.contains("Enter edit"), true, "status bar is the last row")
    }

    func testNarrowFrameWithPanelKeepsExactHeight() {
        let state = panelModel(width: 80, height: 16)
        let rendered = frameWithReminders(state, width: 80, height: 16)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 16)
        XCTAssertTrue(lines.contains { $0.contains("Reminders") })
    }

    func testPanelShrinksTheListBudget() {
        // Same pane: with the panel on, fewer list rows fit than off.
        var withoutPanel = panelModel(width: 120, height: 20)
        withoutPanel.showReminders = false
        let withoutRows = uiListViewportRows(model: withoutPanel, width: 120, height: 20)

        let withPanel = panelModel(width: 120, height: 20)
        let withRows = uiListViewportRows(model: withPanel, width: 120, height: 20)
        // Header + 2 reminders = 3 rows; the list budget drops by that much.
        XCTAssertEqual(withoutRows - withRows, 3)
    }

    func testHelpOverlayReplacesBodyOnlyPanelSurvives() {
        let state = panelModel(width: 120, height: 24, showHelp: true)
        let rendered = frameWithReminders(state, width: 120, height: 24)
        let lines = rendered.components(separatedBy: "\r\n")

        // The panel must survive the overlay — it sits BELOW the body region.
        let panelIndex = lines.firstIndex { $0.contains("Reminders") }
        XCTAssertNotNil(panelIndex, "panel must survive the overlay: \(lines)")
        let panelRow = panelIndex!
        // The panel is the second-to-last block, status is last (panel =
        // header + 2 reminders = 3 rows).
        XCTAssertEqual(panelRow, lines.count - 1 - 3)
        // The status bar is still the last row.
        XCTAssertTrue(lines.last!.contains("Esc/? close"))
        // The header survives the overlay.
        XCTAssertTrue(lines[0].contains("task ui"))
        // Overlay content appears only in the body region (row 2 .. panelRow-1).
        let stray = lines.enumerated().filter { $0.element.contains("Key help") }
        XCTAssertFalse(stray.isEmpty)
        for (rowIndex, _) in stray {
            XCTAssertLessThan(rowIndex, panelRow, "overlay row drawn over the panel:\(rowIndex)")
        }
    }

    func testInputModeFrameWithPanelRendersHeaderSuffixPanelAndSearchLine() {
        // The frame composes: search header suffix + reminders panel + the
        // search input line as the status bar — all at once, exact height.
        var state = panelModel(width: 100, height: 16)
        state.mode = .input
        state.inputPurpose = .search
        state.inputText = "bug"
        state.searchText = "bug"
        let rendered = frameWithReminders(state, width: 100, height: 16)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 16)
        XCTAssertTrue(lines[0].contains("filter: bug"), "header shows the filter suffix: \(lines[0])")
        XCTAssertTrue(lines.contains { $0.contains("Reminders") }, "panel survives input mode")
        XCTAssertTrue(lines.last!.contains("Search: "), "input line is the status bar: \(lines.last!)")
        XCTAssertTrue(lines.last!.contains("Enter done"))
    }

    func testNarrowOverlayKeepsPanelAndStatus() {
        let state = panelModel(width: 80, height: 14, narrow: true, showHelp: true)
        let rendered = frameWithReminders(state, width: 80, height: 14)
        let lines = rendered.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 14)
        XCTAssertTrue(lines.contains { $0.contains("Reminders") })
        XCTAssertTrue(lines.last!.contains("Esc/? close"))
    }

    func testFrameExactHeightWhenRemindersFitsNothing() {
        // Tiny pane: the panel fills the frame — it must not corrupt the count.
        let state = panelModel(width: 80, height: 7)
        let rendered = frameWithReminders(state, width: 80, height: 7)
        XCTAssertEqual(rendered.components(separatedBy: "\r\n").count, 7)
    }
}

// MARK: - Slice 5: status bar hints with B/C

final class UIStatusHintsVisibilityTests: XCTestCase {
    func testStatusBarHintsContainSearchAndRemindersKeys() {
        let bar = uiStatusBarLine(model: model(), width: 140)
        XCTAssertTrue(bar.contains("/ search"))
        XCTAssertTrue(bar.contains("r reminders"))
        XCTAssertTrue(bar.contains("B/C visibility"))
    }

    func testStatusBarTruncatesToWidth() {
        let bar = uiStatusBarLine(model: model(), width: 40)
        XCTAssertLessThanOrEqual(visibleWidth(bar), 40)
    }
}

// MARK: - Slice 5: help overlay

final class UIHelpOverlaySearchTests: XCTestCase {
    func testOverlayShowsFullKeyTable() {
        let lines = uiHelpOverlayLines(width: 80)
        let joined = lines.joined(separator: "\n")
        // The full key table: search / reminders / visibility, and the
        // edit/delete keys from earlier slices.
        XCTAssertTrue(joined.contains("search"))
        XCTAssertTrue(joined.contains("reminders"))
        XCTAssertTrue(joined.contains("B / C"))
        XCTAssertTrue(joined.contains("Enter / e"))
        XCTAssertTrue(joined.contains("delete"))
        // The footer is gone — the key table alone is honest.
        XCTAssertFalse(joined.contains("Later: search"))
        XCTAssertFalse(joined.contains("Remaining"))
    }

    func testOverlayShowsEscClearFilterOnlyWhenActive() {
        let inactive = uiHelpOverlayLines(width: 80, searchActive: false).joined(separator: "\n")
        XCTAssertFalse(inactive.contains("clear the active search filter"))

        let active = uiHelpOverlayLines(width: 80, searchActive: true).joined(separator: "\n")
        XCTAssertTrue(active.contains("clear the active search filter"))
    }

    func testOverlayHeaderIsPlainKeyHelp() {
        let lines = uiHelpOverlayLines(width: 80)
        let joined = lines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("Key help"))
        XCTAssertFalse(joined.contains("(slice"), "the slice stamp is gone: \(joined)")
        XCTAssertFalse(joined.contains("slice 5"), "the slice stamp is gone: \(joined)")
    }

    func testOverlayHasNoSliceStatusFooter() {
        let lines = uiHelpOverlayLines(width: 80)
        let joined = lines.joined(separator: "\n")
        XCTAssertFalse(joined.contains("Remaining"))
        XCTAssertFalse(joined.contains("Edit flow is live"))
        XCTAssertFalse(joined.contains("are live"))
    }

    func testOverlayTableCoversAllKeys() {
        let lines = uiHelpOverlayLines(width: 80)
        let joined = lines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("move selection"))
        XCTAssertTrue(joined.contains("first / last row"))
        XCTAssertTrue(joined.contains("edit the selected task"))
        XCTAssertTrue(joined.contains("toggle done"))
        XCTAssertTrue(joined.contains("pin / unpin"))
        XCTAssertTrue(joined.contains("add: inline title prompt"))
        XCTAssertTrue(joined.contains("delete (inline confirm)"))
        XCTAssertTrue(joined.contains("search: title/description/tags"))
        XCTAssertTrue(joined.contains("toggle reminders panel"))
        XCTAssertTrue(joined.contains("backlog / completed visibility"))
        XCTAssertTrue(joined.contains("toggle this help"))
        XCTAssertTrue(joined.contains("close this help"))
        XCTAssertTrue(joined.contains("quit"))
    }
}

// MARK: - Working row rendering (slice: working row)

final class UIWorkingRowTests: XCTestCase {
    func testWorkingRowShowsGreenIndicatorAndOrangeTitle() {
        let row = UIRow(task: detailTask(title: "Docs", tags: ["#working"]), pinned: false, working: true)

        // (a) unselected working row
        let unselected = uiRowLine(row: row, selected: false, width: 80, agentTags: ["#working"])
        XCTAssertTrue(unselected.contains(uiAgentGreen + "> "), "expected the green '>' indicator: \(unselected)")
        XCTAssertTrue(unselected.contains(uiAgentOrange), "expected the orange title bytes: \(unselected)")
        XCTAssertTrue(unselected.contains("Docs"), "expected the title: \(unselected)")
        // The unselected row carries no selection prefix.
        XCTAssertFalse(unselected.contains(taskUIGreen + ">"), "unselected row must not carry the selection marker: \(unselected)")

        // (b) selected working row — both the selection prefix and the working treatment appear
        let selected = uiRowLine(row: row, selected: true, width: 80, agentTags: ["#working"])
        XCTAssertTrue(selected.contains(uiAgentGreen + "> "), "expected the working '>' indicator: \(selected)")
        XCTAssertTrue(selected.contains(uiAgentOrange), "expected the orange title bytes: \(selected)")
        XCTAssertTrue(selected.contains("Docs"), "expected the title: \(selected)")
        XCTAssertTrue(selected.contains(taskUIGreen + ">"), "expected the selection prefix alongside the working treatment: \(selected)")
    }

    func testWorkingTagHiddenFromTagList() {
        let row = UIRow(task: detailTask(title: "Docs", tags: ["#working", "#ui"]), pinned: false, working: true)
        let line = uiRowLine(row: row, selected: false, width: 80, agentTags: ["#working"])

        XCTAssertFalse(line.contains("#working"), "the agent tag must not appear in the tag list: \(line)")
        XCTAssertTrue(line.contains("#ui"), "visible tags still show: \(line)")
    }

    func testNonWorkingRowShowsAllTagsUnchanged() {
        // Non-working row, agentTags match nothing (or match nothing at all) —
        // today's behavior is kept: every stored tag shows.
        let row = UIRow(task: detailTask(title: "Docs", tags: ["#working", "#ui"]), pinned: false, working: false)
        let line = uiRowLine(row: row, selected: false, width: 80, agentTags: [])

        XCTAssertTrue(line.contains("#working"), "non-working row shows every stored tag: \(line)")
        XCTAssertTrue(line.contains("#ui"), "visible tags still show: \(line)")
    }

    func testPinnedWorkingRowKeepsPinMarkerAndWorkingTreatment() {
        let row = UIRow(task: detailTask(title: "Docs", tags: ["#working", "#ui"]), pinned: true, working: true)
        let line = uiRowLine(row: row, selected: false, width: 80, agentTags: ["#working"])

        XCTAssertTrue(line.contains(taskUIRed + "*"), "expected the red pin marker: \(line)")
        XCTAssertTrue(line.contains(uiAgentOrange), "expected the orange title bytes: \(line)")
        XCTAssertFalse(line.contains("#working"), "the agent tag must not appear in the tag list: \(line)")
        XCTAssertTrue(line.contains("#ui"), "visible tags still show: \(line)")
    }

    func testFullHintsMentionWork() {
        let hints = uiNormalModeHints(width: 100)
        XCTAssertTrue(hints.contains("w work"), "expected the full-width 'w work' hint: \(hints)")
    }

    func testCompactHintsMentionWork() {
        let hints = uiNormalModeHints(width: 40)
        XCTAssertTrue(hints.contains("w"), "expected the compact w key: \(hints)")
        XCTAssertFalse(hints.contains("work"), "compact form drops the verb: \(hints)")
    }

    func testHelpOverlayMentionsWork() {
        let lines = uiHelpOverlayLines(width: 80)
        let joined = lines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("working"), "expected the working-tag entry: \(joined)")

        let workLine = lines.first { line in
            let unboxed = line.replacingOccurrences(of: "|", with: "").trimmingCharacters(in: .whitespaces)
            return unboxed.hasPrefix("w") && unboxed.contains("toggle the working tag")
        }
        XCTAssertNotNil(workLine, "expected a bare 'w' key line: \(lines)")
    }
}

// MARK: - Backlog section header

private func backlogSectionModel(
    normalCount: Int = 3,
    backlogCount: Int = 2,
    selection: Int = 0,
    scrollOffset: Int = 0,
    searchText: String = "",
    showBacklog: Bool = true
) -> TaskUI {
    let normalTasks = (0..<normalCount).map { index in
        detailTask(id: index + 1, title: "Normal \(index + 1)")
    }
    let backlogTasks = (0..<backlogCount).map { index in
        detailTask(id: normalCount + index + 1, title: "Backlog \(index + 1)", tags: ["#backlog"])
    }
    var state = model(tasks: normalTasks + backlogTasks, selection: selection)
    state.backlogTags = ["#backlog"]
    state.showBacklog = showBacklog
    state.searchText = searchText
    state.scrollOffset = scrollOffset
    return state
}

final class UIBacklogHeaderViewportTests: XCTestCase {
    func testWideViewportReservesOneRowForTheHeader() {
        // Wide layout (width 120 >= 100), no panel: base = max(0, 10 - 3) = 7.
        // With the backlog section visible, one row is reserved for the header.
        let withBacklog = backlogSectionModel(normalCount: 3, backlogCount: 2)
        XCTAssertEqual(uiListViewportRows(model: withBacklog, width: 120, height: 10), 6)

        // Same pane without any backlog row: the base math is unchanged.
        let withoutBacklog = model(tasks: [detailTask(id: 1), detailTask(id: 2)])
        XCTAssertEqual(uiListViewportRows(model: withoutBacklog, width: 120, height: 10), 7)
    }

    func testNarrowViewportReservesOneRowForTheHeader() {
        // Narrow layout (width 80 < 100), no panel: the selected task's detail
        // block is 7 lines, budget = 16 - 3 - 1 = 12, so detailCount = 7 and
        // the base is max(1, 16 - 3 - 7) = 6 → 5 with the reservation.
        let withBacklog = backlogSectionModel(normalCount: 3, backlogCount: 2)
        XCTAssertEqual(uiListViewportRows(model: withBacklog, width: 80, height: 16), 5)

        // The same pane without backlog rows: 6, unchanged.
        let withoutBacklog = model(tasks: [detailTask(id: 1)])
        XCTAssertEqual(uiListViewportRows(model: withoutBacklog, width: 80, height: 16), 6)
    }

    func testTinyHeightFloorsAtOneWithoutGoingNegative() {
        // Wide, tiny pane: base = max(0, 3 - 3) = 0 → reserved = 1 (floor,
        // never negative).
        let state = backlogSectionModel(normalCount: 1, backlogCount: 1)
        XCTAssertEqual(uiListViewportRows(model: state, width: 120, height: 3), 1)

        // Narrow, tiny pane: the base is already floored at 1 and the
        // reservation keeps it there.
        XCTAssertEqual(uiListViewportRows(model: state, width: 80, height: 4), 1)
    }

    func testHiddenBacklogHasNoReservation() {
        // showBacklog = false → the backlog rows are hidden, so there is no
        // section and the viewport keeps the base value.
        let state = backlogSectionModel(normalCount: 2, backlogCount: 2, showBacklog: false)
        XCTAssertNil(state.backlogSectionStart)
        XCTAssertEqual(uiListViewportRows(model: state, width: 120, height: 10), 7)
    }
}

final class UIBacklogHeaderLineTests: XCTestCase {
    private func bodyLines(_ rendered: String) -> [String] {
        rendered.components(separatedBy: "\r\n")
    }

    func testHeaderRendersDimAboveFirstBacklogRow() {
        let state = backlogSectionModel(normalCount: 3, backlogCount: 2)
        XCTAssertEqual(state.backlogRows, 2)
        let lines = bodyLines(frame(state, width: 120, height: 16))

        XCTAssertEqual(lines.count, 16)
        let headerIndex = lines.firstIndex { $0.contains("Backlog (2)") }
        XCTAssertNotNil(headerIndex, "expected the dim header line:\n\(lines)")
        let headerLine = lines[headerIndex!]
        XCTAssertTrue(headerLine.contains(taskUIDim), "header must be dimmed: \(headerLine)")
        XCTAssertTrue(headerLine.contains(taskUIReset), "header must reset after dimming: \(headerLine)")

        // The header sits above the first backlog row (not at the tail).
        let firstBacklogRowIndex = lines.firstIndex { $0.contains("Backlog 1") }!
        XCTAssertLessThan(headerIndex!, firstBacklogRowIndex)
        // The header is a section divider: it never replaces a task row — the
        // row itself still renders below it.
        XCTAssertTrue(lines[headerIndex!].contains("Backlog"))
    }

    func testHeaderAppearsAtTopWhenAllRowsAreBacklog() {
        // boundary == 0: the whole window is backlog rows, so the header sits
        // at the very top of the list window.
        let state = backlogSectionModel(normalCount: 0, backlogCount: 3)
        XCTAssertEqual(state.backlogSectionStart, 0)

        let lines = bodyLines(frame(state, width: 120, height: 12))
        let headerIndex = lines.firstIndex { $0.contains("Backlog (3)") }
        XCTAssertNotNil(headerIndex, "expected the header:\n\(lines)")
        XCTAssertEqual(headerIndex, 2, "the header must be the first body line:\n\(lines)")
    }

    func testNoHeaderWhenWindowCoversOnlyNormalRows() {
        // Small window over the normal rows only: no header anywhere.
        let state = backlogSectionModel(normalCount: 3, backlogCount: 2, scrollOffset: 0)
        XCTAssertEqual(uiListViewportRows(model: state, width: 120, height: 6), 2)

        let rendered = frame(state, width: 120, height: 6)
        for line in bodyLines(rendered) {
            XCTAssertFalse(line.contains("Backlog ("), "no header when no backlog row is visible: \(line)")
        }
    }

    func testHeaderAppearsWhenWindowStartsInsideBacklogSection() {
        // scrollOffset past the boundary: the window is inside the backlog
        // section, so the header appears at the top of the window.
        let state = backlogSectionModel(normalCount: 3, backlogCount: 2, scrollOffset: 4)
        XCTAssertEqual(uiListViewportRows(model: state, width: 120, height: 6), 2)

        let lines = bodyLines(frame(state, width: 120, height: 6))
        let headerIndex = lines.firstIndex { $0.contains("Backlog (2)") }
        XCTAssertNotNil(headerIndex, "expected the header at the top of the window:\n\(lines)")
        XCTAssertEqual(headerIndex, 2, "the header must be the first body line:\n\(lines)")
    }

    func testNoHeaderWithNoBacklogRowsAtAll() {
        let state = model(tasks: [detailTask(id: 1), detailTask(id: 2, title: "Second")])
        let rendered = frame(state, width: 120, height: 12)
        for line in bodyLines(rendered) {
            XCTAssertFalse(line.contains("Backlog ("), "no header without backlog rows: \(line)")
        }
    }
}

final class UIBacklogHeaderFrameTests: XCTestCase {
    func testWideFrameWithBacklogAndActiveSearchStaysExactHeight() {
        // Every task matches the filter; the backlog section is visible.
        let tasks = [
            detailTask(id: 1, title: "test alpha"),
            detailTask(id: 2, title: "test beta"),
            detailTask(id: 3, title: "test gamma", tags: ["#backlog"]),
            detailTask(id: 4, title: "test delta", tags: ["#backlog"])
        ]
        var state = model(tasks: tasks, selection: 0)
        state.backlogTags = ["#backlog"]
        state.showBacklog = true
        state.searchText = "test"

        let lines = frame(state, width: 120, height: 18).components(separatedBy: "\r\n")

        XCTAssertEqual(lines.count, 18, "the body budget must not be exceeded:\n\(lines)")
        XCTAssertTrue(lines[0].contains("filter: test"), "header shows the filter suffix: \(lines[0])")
        XCTAssertFalse(lines.last!.contains("Backlog ("), "the status bar is the last row, not the header: \(lines.last!)")
        XCTAssertTrue(lines.contains { $0.contains("Backlog (2)") }, "backlog section renders under the filter:\n\(lines)")
    }

    func testNarrowFrameWithBacklogAndActiveSearchStaysExactHeight() {
        // Same model at a narrow width: exact height, header present, the
        // list above the inline detail block.
        let tasks = [
            detailTask(id: 1, title: "test alpha"),
            detailTask(id: 2, title: "test beta"),
            detailTask(id: 3, title: "test gamma", tags: ["#backlog"]),
            detailTask(id: 4, title: "test delta", tags: ["#backlog"])
        ]
        var state = model(tasks: tasks, selection: 0)
        state.backlogTags = ["#backlog"]
        state.showBacklog = true
        state.searchText = "test"

        let lines = frame(state, width: 80, height: 16).components(separatedBy: "\r\n")

        XCTAssertEqual(lines.count, 16, "the body budget must not be exceeded:\n\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("Backlog (2)") }, "narrow layout renders the header:\n\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("test alpha") }, "the normal rows show:\n\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("C: ") }, "the inline detail block still renders below the list:\n\(lines)")
    }
}
