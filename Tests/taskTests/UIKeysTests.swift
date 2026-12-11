import XCTest
@testable import task

// UIKey is Equatable, so XCTAssertEqual works directly.
final class ParseUIKeyTests: XCTestCase {
    func testJIsDown() {
        let (key, consumed) = parseUIKey([0x6A])
        XCTAssertEqual(key, .down)
        XCTAssertEqual(consumed, 1)
    }

    func testKIsUp() {
        let (key, consumed) = parseUIKey([0x6B])
        XCTAssertEqual(key, .up)
        XCTAssertEqual(consumed, 1)
    }

    func testEscapeBracketAIsUp() {
        let (key, consumed) = parseUIKey([0x1B, 0x5B, 0x41])
        XCTAssertEqual(key, .up)
        XCTAssertEqual(consumed, 3)
    }

    func testEscapeBracketBIsDown() {
        let (key, consumed) = parseUIKey([0x1B, 0x5B, 0x42])
        XCTAssertEqual(key, .down)
        XCTAssertEqual(consumed, 3)
    }

    func testEscapeBracketUnknownFinalByteIsOther() {
        let (key, consumed) = parseUIKey([0x1B, 0x5B, 0x58])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 3)
    }

    func testEscapeAloneIsEscape() {
        let (key, consumed) = parseUIKey([0x1B])
        XCTAssertEqual(key, .escape)
        XCTAssertEqual(consumed, 1)
    }

    func testEscapePartialSequenceIsOther() {
        let (key, consumed) = parseUIKey([0x1B, 0x5B])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 2)
    }

    func testGIsTop() {
        let (key, consumed) = parseUIKey([0x67])
        XCTAssertEqual(key, .top)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalGIsBottom() {
        let (key, consumed) = parseUIKey([0x47])
        XCTAssertEqual(key, .bottom)
        XCTAssertEqual(consumed, 1)
    }

    func testQuestionMarkIsHelp() {
        let (key, consumed) = parseUIKey([0x3F])
        XCTAssertEqual(key, .help)
        XCTAssertEqual(consumed, 1)
    }

    func testQIsQuit() {
        let (key, consumed) = parseUIKey([0x71])
        XCTAssertEqual(key, .quit)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalQIsQuit() {
        let (key, consumed) = parseUIKey([0x51])
        XCTAssertEqual(key, .quit)
        XCTAssertEqual(consumed, 1)
    }

    func testOtherByteIsOther() {
        let (key, consumed) = parseUIKey([0x61])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testEmptyInputIsOtherWithZeroBytes() {
        let (key, consumed) = parseUIKey([])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 0)
    }
}

final class ReduceUIKeyTests: XCTestCase {
    private func model(selection: Int = 0, showHelp: Bool = false) -> TaskUI {
        var state = TaskUI()
        state.selection = selection
        state.showHelp = showHelp
        return state
    }

    private func selectionAfter(_ key: UIKey, count: Int, model: TaskUI) -> Int {
        reduceUIKey(key, model, count: count).selection
    }

    func testDownMovesOneDown() {
        XCTAssertEqual(selectionAfter(.down, count: 5, model: model(selection: 2)), 3)
    }

    func testDownIsClampedAtBottom() {
        XCTAssertEqual(selectionAfter(.down, count: 5, model: model(selection: 4)), 4)
    }

    func testUpMovesOneUp() {
        XCTAssertEqual(selectionAfter(.up, count: 5, model: model(selection: 2)), 1)
    }

    func testUpIsClampedAtTop() {
        XCTAssertEqual(selectionAfter(.up, count: 5, model: model(selection: 0)), 0)
    }

    func testGJumpsToFirst() {
        XCTAssertEqual(selectionAfter(.top, count: 5, model: model(selection: 3)), 0)
    }

    func testGJumpsToLast() {
        XCTAssertEqual(selectionAfter(.bottom, count: 5, model: model(selection: 3)), 4)
    }

    func testHelpTogglesOverlay() {
        var state = model()
        state = reduceUIKey(.help, state, count: 5)
        XCTAssertTrue(state.showHelp)
        state = reduceUIKey(.help, state, count: 5)
        XCTAssertFalse(state.showHelp)
    }

    func testQuitMarksQuit() {
        let state = reduceUIKey(.quit, model(), count: 5)
        XCTAssertTrue(state.quit)
    }

    func testEscapeClosesHelp() {
        let state = reduceUIKey(.escape, model(showHelp: true), count: 5)
        XCTAssertFalse(state.showHelp)
    }

    func testEscapeKeepsClosedHelp() {
        let state = reduceUIKey(.escape, model(), count: 5)
        XCTAssertFalse(state.showHelp)
    }

    func testOtherKeysAreIgnored() {
        let before = model(selection: 2, showHelp: false)
        let state = reduceUIKey(.other, before, count: 5)
        XCTAssertEqual(state.selection, 2)
        XCTAssertFalse(state.showHelp)
        XCTAssertFalse(state.quit)
    }

    func testCountZeroStaysZero() {
        XCTAssertEqual(selectionAfter(.down, count: 0, model: model(selection: 4)), 0)
        XCTAssertEqual(selectionAfter(.up, count: 0, model: model(selection: 4)), 0)
        XCTAssertEqual(selectionAfter(.top, count: 0, model: model(selection: 4)), 0)
        XCTAssertEqual(selectionAfter(.bottom, count: 0, model: model(selection: 4)), 0)
    }

    func testQuitStillWorksWhenCountIsZero() {
        let state = reduceUIKey(.quit, model(selection: 4), count: 0)
        XCTAssertTrue(state.quit)
    }

    func testHelpStillTogglesWhenCountIsZero() {
        var state = reduceUIKey(.help, model(), count: 0)
        XCTAssertTrue(state.showHelp)
        state = reduceUIKey(.help, state, count: 0)
        XCTAssertFalse(state.showHelp)
    }

    func testSelectionIsClampedAfterListShrinks() {
        // Selection 4, then the list shrinks to 2 rows — selection clamped.
        XCTAssertEqual(selectionAfter(.down, count: 2, model: model(selection: 4)), 1)
    }
}
