import XCTest
@testable import task

// MARK: - Parser

final class ParseUIInputKeyTests: XCTestCase {
    // Append — printable ASCII

    func testAsciiLetterAppends() {
        let (key, consumed) = parseUIInputKey([0x61])
        XCTAssertEqual(key, .append("a"))
        XCTAssertEqual(consumed, 1)
    }

    func testSpaceAppends() {
        let (key, consumed) = parseUIInputKey([0x20])
        XCTAssertEqual(key, .append(" "))
        XCTAssertEqual(consumed, 1)
    }

    func testPunctuationAppends() {
        let (key, consumed) = parseUIInputKey([0x21])
        XCTAssertEqual(key, .append("!"))
        XCTAssertEqual(consumed, 1)
    }

    // Enter

    func testCarriageReturnIsEnter() {
        let (key, consumed) = parseUIInputKey([0x0D])
        XCTAssertEqual(key, .enter)
        XCTAssertEqual(consumed, 1)
    }

    func testLineFeedIsEnter() {
        let (key, consumed) = parseUIInputKey([0x0A])
        XCTAssertEqual(key, .enter)
        XCTAssertEqual(consumed, 1)
    }

    // Backspace

    func testDeleteByteIsBackspace() {
        let (key, consumed) = parseUIInputKey([0x7F])
        XCTAssertEqual(key, .backspace)
        XCTAssertEqual(consumed, 1)
    }

    func testCtrlHByteIsBackspace() {
        let (key, consumed) = parseUIInputKey([0x08])
        XCTAssertEqual(key, .backspace)
        XCTAssertEqual(consumed, 1)
    }

    // Cancel

    func testEscapeAloneIsCancel() {
        let (key, consumed) = parseUIInputKey([0x1B])
        XCTAssertEqual(key, .cancel)
        XCTAssertEqual(consumed, 1)
    }

    // Other

    func testArrowSequenceIsOtherWithThreeBytes() {
        let (key, consumed) = parseUIInputKey([0x1B, 0x5B, 0x41])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 3)
    }

    func testPartialSequenceIsOtherWithTwoBytes() {
        let (key, consumed) = parseUIInputKey([0x1B, 0x5B])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 2)
    }

    func testControlByteIsOther() {
        let (key, consumed) = parseUIInputKey([0x03])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testEmptyInputIsOtherWithZeroBytes() {
        let (key, consumed) = parseUIInputKey([])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 0)
    }

    // UTF-8 — the sequence is decoded as a whole, never split

    func testTwoByteSequenceAppendsOneChar() {
        // é = U+00E9 = 0xC3 0xA9
        let (key, consumed) = parseUIInputKey([0xC3, 0xA9])
        XCTAssertEqual(key, .append("é"))
        XCTAssertEqual(consumed, 2)
    }

    func testThreeByteSequenceAppendsOneChar() {
        // 中 = U+4E2D = 0xE4 0xB8 0xAD
        let (key, consumed) = parseUIInputKey([0xE4, 0xB8, 0xAD])
        XCTAssertEqual(key, .append("中"))
        XCTAssertEqual(consumed, 3)
    }

    func testFourByteSequenceAppendsOneChar() {
        // emoji = U+1F600 = 0xF0 0x9F 0x98 0x80
        let (key, consumed) = parseUIInputKey([0xF0, 0x9F, 0x98, 0x80])
        XCTAssertEqual(key, .append("😀"))
        XCTAssertEqual(consumed, 4)
    }

    func testTruncatedSequenceIsOtherWithOneByte() {
        // Only the lead byte of a 3-byte sequence.
        let (key, consumed) = parseUIInputKey([0xE4])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testInvalidLeadByteIsOther() {
        // 0xC0 is never a valid UTF-8 lead.
        let (key, consumed) = parseUIInputKey([0xC0, 0x80])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testNonContinuationByteIsOther() {
        // 0xC3 expects a 0x80...0xBF continuation — 0x41 is not one.
        let (key, consumed) = parseUIInputKey([0xC3, 0x41])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testStandaloneContinuationByteIsOther() {
        let (key, consumed) = parseUIInputKey([0x80])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }
}

// MARK: - Reducer

final class ReduceUIInputKeyTests: XCTestCase {
    private func inputModel(inputText: String = "", mode: UIMode = .input) -> TaskUI {
        var state = TaskUI()
        state.mode = mode
        state.inputText = inputText
        return state
    }

    func testAppendAddsCharacter() {
        let (next, intent) = reduceUIInputKey(.append("a"), inputModel(inputText: "hi"))
        XCTAssertEqual(next.inputText, "hia")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }

    func testAppendMultiByteCharacter() {
        let (next, intent) = reduceUIInputKey(.append("é"), inputModel(inputText: "x"))
        XCTAssertEqual(next.inputText, "xé")
        XCTAssertEqual(intent, .none)
    }

    func testBackspaceRemovesLastCharacter() {
        let (next, intent) = reduceUIInputKey(.backspace, inputModel(inputText: "hi"))
        XCTAssertEqual(next.inputText, "h")
        XCTAssertEqual(intent, .none)
    }

    func testBackspaceRemovesOneMultiByteCharacter() {
        let (next, _) = reduceUIInputKey(.backspace, inputModel(inputText: "éx"))
        XCTAssertEqual(next.inputText, "é")
    }

    func testBackspaceOnEmptyPromptIsNoOp() {
        let (next, intent) = reduceUIInputKey(.backspace, inputModel(inputText: ""))
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }

    func testEnterNormalizesTitleAndEmitsAddTask() {
        let (next, intent) = reduceUIInputKey(.enter, inputModel(inputText: "  ship   slice 3  "))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(intent, .addTask(title: "ship slice 3"))
    }

    func testEnterCollapsesNewlinesAndWhitespaceInTitle() {
        let (_, intent) = reduceUIInputKey(.enter, inputModel(inputText: "a\n\n  b   c"))
        XCTAssertEqual(intent, .addTask(title: "a b c"))
    }

    func testEnterWithEmptyTitleStaysInInputMode() {
        let (next, intent) = reduceUIInputKey(.enter, inputModel(inputText: "   "))
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(next.inputText, "   ")
        XCTAssertEqual(intent, .none)
    }

    func testEnterOnEmptyTitleThenTypeAndEnterEmitsAddTask() {
        // The empty-title Enter must NOT give up the prompt: the user can
        // keep typing afterwards and submit with a real title.
        let state = inputModel(inputText: "")

        let (first, firstIntent) = reduceUIInputKey(.enter, state)
        XCTAssertEqual(first.mode, .input)
        XCTAssertEqual(first.inputText, "")
        XCTAssertEqual(firstIntent, .none)

        let (second, secondIntent) = reduceUIInputKey(.append("Hi"), first)
        XCTAssertEqual(second.inputText, "Hi")
        XCTAssertEqual(second.mode, .input)
        XCTAssertEqual(secondIntent, .none)

        let (third, thirdIntent) = reduceUIInputKey(.enter, second)
        XCTAssertEqual(third.mode, .normal)
        XCTAssertEqual(third.inputText, "")
        XCTAssertEqual(thirdIntent, .addTask(title: "Hi"))
    }

    func testCancelReturnsToNormalAndClearsInput() {
        let (next, intent) = reduceUIInputKey(.cancel, inputModel(inputText: "draft"))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(intent, .none)
    }

    func testOtherKeyLeavesModelUnchanged() {
        let (next, intent) = reduceUIInputKey(.other, inputModel(inputText: "draft"))
        XCTAssertEqual(next.inputText, "draft")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }
}

// MARK: - Search purpose (slice 5)

final class SearchPurposeUIInputTests: XCTestCase {
    private func searchModel(inputText: String = "", searchText: String = "") -> TaskUI {
        var state = TaskUI()
        state.mode = .input
        state.inputPurpose = .search
        state.inputText = inputText
        state.searchText = searchText
        return state
    }

    // Live filter: every keystroke keeps searchText in sync with inputText.
    func testAppendSyncsSearchTextLive() {
        let (next, intent) = reduceUIInputKey(.append("a"), searchModel(inputText: "b", searchText: "b"))
        XCTAssertEqual(next.inputText, "ba")
        XCTAssertEqual(next.searchText, "ba", "the filter is live — it tracks the prompt")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }

    func testBackspaceSyncsSearchTextLive() {
        let (next, intent) = reduceUIInputKey(.backspace, searchModel(inputText: "abc", searchText: "abc"))
        XCTAssertEqual(next.inputText, "ab")
        XCTAssertEqual(next.searchText, "ab")
        XCTAssertEqual(intent, .none)
    }

    func testBackspaceOnEmptyKeepsSearchTextEmpty() {
        let (next, intent) = reduceUIInputKey(.backspace, searchModel())
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(next.searchText, "")
        XCTAssertEqual(intent, .none)
    }

    // Enter only closes the prompt — the filter is already live.
    func testEnterKeepsRawSearchTextAndLeavesInputMode() {
        let (next, intent) = reduceUIInputKey(.enter, searchModel(inputText: "ship", searchText: "ship"))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(next.searchText, "ship", "the raw typed text stays as the active filter")
        XCTAssertEqual(intent, .none)
    }

    func testEnterKeepsRawWhitespaceFilter() {
        // Raw text is kept as-is (matchesSearch trims it to "no filter").
        let (next, _) = reduceUIInputKey(.enter, searchModel(inputText: "  ", searchText: "  "))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.searchText, "  ")
    }

    func testEnterWithEmptyPromptKeepsEmptyFilter() {
        let (next, intent) = reduceUIInputKey(.enter, searchModel(inputText: "", searchText: ""))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.searchText, "")
        XCTAssertEqual(intent, .none)
    }

    // Cancel drops the filter entirely.
    func testCancelDropsTheFilter() {
        let (next, intent) = reduceUIInputKey(.cancel, searchModel(inputText: "abc", searchText: "abc"))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(next.searchText, "", "cancel must drop the filter — the full list comes back")
        XCTAssertEqual(intent, .none)
    }

    func testOtherLeavesEverythingUnchanged() {
        let (next, intent) = reduceUIInputKey(.other, searchModel(inputText: "abc", searchText: "abc"))
        XCTAssertEqual(next.inputText, "abc")
        XCTAssertEqual(next.searchText, "abc")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }

    // A search model with a stale add-purpose draft must not emit .addTask.
    func testSearchPurposeEnterDoesNotEmitAddTask() {
        let (_, intent) = reduceUIInputKey(.enter, searchModel(inputText: "ship", searchText: "ship"))
        XCTAssertEqual(intent, .none)
    }

    // The default inputPurpose is .add (the add path is the default).
    func testDefaultInputPurposeIsAdd() {
        let state = TaskUI()
        XCTAssertEqual(state.inputPurpose, .add)
    }
}

// MARK: - Backlog add purpose (task #136)

final class BacklogAddPurposeUIInputTests: XCTestCase {
    private func backlogModel(inputText: String = "", backlogTags: [String] = ["#backlog"]) -> TaskUI {
        var state = TaskUI()
        state.mode = .input
        state.inputPurpose = .addBacklog
        state.inputText = inputText
        state.backlogTags = backlogTags
        return state
    }

    func testAppendTracksInputText() {
        let (next, intent) = reduceUIInputKey(.append("a"), backlogModel(inputText: "hi"))
        XCTAssertEqual(next.inputText, "hia")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }

    func testBackspaceTracksInputText() {
        let (next, _) = reduceUIInputKey(.backspace, backlogModel(inputText: "hi"))
        XCTAssertEqual(next.inputText, "h")
    }

    func testEnterNormalizesTitleAndEmitsAddTaskWithFirstBacklogTag() {
        // Multiple tags configured — only the FIRST is applied.
        let (next, intent) = reduceUIInputKey(.enter, backlogModel(inputText: "  ship it  ", backlogTags: ["#backlog", "#urgent"]))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(intent, .addTask(title: "ship it", tags: ["#backlog"]))
    }

    func testEnterOnWhitespaceOnlyTitleStaysInInputMode() {
        let (next, intent) = reduceUIInputKey(.enter, backlogModel(inputText: "   "))
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(next.inputText, "   ")
        XCTAssertEqual(intent, .none)
    }

    func testCancelReturnsToNormalAndClearsInput() {
        let (next, intent) = reduceUIInputKey(.cancel, backlogModel(inputText: "draft"))
        XCTAssertEqual(next.mode, .normal)
        XCTAssertEqual(next.inputText, "")
        XCTAssertEqual(intent, .none)
    }

    func testOtherKeyLeavesModelUnchanged() {
        let (next, intent) = reduceUIInputKey(.other, backlogModel(inputText: "draft"))
        XCTAssertEqual(next.inputText, "draft")
        XCTAssertEqual(next.mode, .input)
        XCTAssertEqual(intent, .none)
    }
}
