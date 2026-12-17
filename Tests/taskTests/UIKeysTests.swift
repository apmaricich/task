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

    func testEscapeBracketDIsLeft() {
        let (key, consumed) = parseUIKey([0x1B, 0x5B, 0x44])
        XCTAssertEqual(key, .left)
        XCTAssertEqual(consumed, 3)
    }

    func testEscapeBracketCIsRight() {
        let (key, consumed) = parseUIKey([0x1B, 0x5B, 0x43])
        XCTAssertEqual(key, .right)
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

    func testHIsLeft() {
        let (key, consumed) = parseUIKey([0x68])
        XCTAssertEqual(key, .left)
        XCTAssertEqual(consumed, 1)
    }

    func testLIsRight() {
        let (key, consumed) = parseUIKey([0x6C])
        XCTAssertEqual(key, .right)
        XCTAssertEqual(consumed, 1)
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
        let (key, consumed) = parseUIKey([0x21])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 1)
    }

    func testEmptyInputIsOtherWithZeroBytes() {
        let (key, consumed) = parseUIKey([])
        XCTAssertEqual(key, .other)
        XCTAssertEqual(consumed, 0)
    }

    // Slice 2 keys

    func testSpaceIsSpace() {
        let (key, consumed) = parseUIKey([0x20])
        XCTAssertEqual(key, .space)
        XCTAssertEqual(consumed, 1)
    }

    func testPIsPin() {
        let (key, consumed) = parseUIKey([0x70])
        XCTAssertEqual(key, .pin)
        XCTAssertEqual(consumed, 1)
    }

    func testWIsWork() {
        let (key, consumed) = parseUIKey([0x77])
        XCTAssertEqual(key, .work)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalWIsOther() {
        // 'W' is not bound — only the lowercase 'w' toggles the working tag.
        let (key, _) = parseUIKey([0x57])
        XCTAssertEqual(key, .other)
    }

    func testDIsDelete() {
        let (key, consumed) = parseUIKey([0x64])
        XCTAssertEqual(key, .delete)
        XCTAssertEqual(consumed, 1)
    }

    func testYIsConfirm() {
        let (key, consumed) = parseUIKey([0x79])
        XCTAssertEqual(key, .confirm)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalYIsConfirm() {
        let (key, consumed) = parseUIKey([0x59])
        XCTAssertEqual(key, .confirm)
        XCTAssertEqual(consumed, 1)
    }

    func testNIsCancel() {
        let (key, consumed) = parseUIKey([0x6E])
        XCTAssertEqual(key, .cancel)
        XCTAssertEqual(consumed, 1)
    }

    func testCIsCancel() {
        let (key, consumed) = parseUIKey([0x63])
        XCTAssertEqual(key, .cancel)
        XCTAssertEqual(consumed, 1)
    }

    // Slice 3 — the add key.

    func testAIsAdd() {
        let (key, consumed) = parseUIKey([0x61])
        XCTAssertEqual(key, .add)
        XCTAssertEqual(consumed, 1)
    }

    // Slice 4 — the edit / enter keys.

    func testEIsEdit() {
        let (key, consumed) = parseUIKey([0x65])
        XCTAssertEqual(key, .edit)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalEIsNotEdit() {
        // 'E' is not bound — only the lowercase 'e' opens the picker.
        let (key, _) = parseUIKey([0x45])
        XCTAssertEqual(key, .other)
    }

    func testCarriageReturnIsEnter() {
        let (key, consumed) = parseUIKey([0x0D])
        XCTAssertEqual(key, .enter)
        XCTAssertEqual(consumed, 1)
    }

    func testLineFeedIsEnter() {
        let (key, consumed) = parseUIKey([0x0A])
        XCTAssertEqual(key, .enter)
        XCTAssertEqual(consumed, 1)
    }
}

final class ReduceUIKeyTests: XCTestCase {
    // Five tasks in id order; selection indexes into the (unsorted, unpinned) rows.
    private func model(selection: Int = 0, showHelp: Bool = false) -> TaskUI {
        var state = TaskUI()
        state.tasks = (1...5).map { makeTask(id: $0, createdDate: Double($0)) }
        state.selection = selection
        state.showHelp = showHelp
        return state
    }

    // Reduces and returns the model alone (completion-style helper).
    private func reduced(_ key: UIKey, count: Int, model: TaskUI) -> TaskUI {
        reduceUIKey(key, model, count: count).0
    }

    // Slice 1 behavior — selection movement.

    func testDownMovesOneDown() {
        XCTAssertEqual(reduced(.down, count: 5, model: model(selection: 2)).selection, 3)
    }

    func testDownIsClampedAtBottom() {
        XCTAssertEqual(reduced(.down, count: 5, model: model(selection: 4)).selection, 4)
    }

    func testUpMovesOneUp() {
        XCTAssertEqual(reduced(.up, count: 5, model: model(selection: 2)).selection, 1)
    }

    func testUpIsClampedAtTop() {
        XCTAssertEqual(reduced(.up, count: 5, model: model(selection: 0)).selection, 0)
    }

    func testGJumpsToFirst() {
        XCTAssertEqual(reduced(.top, count: 5, model: model(selection: 3)).selection, 0)
    }

    func testCapitalGJumpsToLast() {
        XCTAssertEqual(reduced(.bottom, count: 5, model: model(selection: 3)).selection, 4)
    }

    func testHelpTogglesOverlay() {
        var state = model()
        state = reduceUIKey(.help, state, count: 5).0
        XCTAssertTrue(state.showHelp)
        state = reduceUIKey(.help, state, count: 5).0
        XCTAssertFalse(state.showHelp)
    }

    func testQuitMarksQuit() {
        let (state, intent) = reduceUIKey(.quit, model(), count: 5)
        XCTAssertTrue(state.quit)
        XCTAssertEqual(intent, .quit)
    }

    func testEscapeClosesHelp() {
        let (state, _) = reduceUIKey(.escape, model(showHelp: true), count: 5)
        XCTAssertFalse(state.showHelp)
    }

    func testEscapeKeepsClosedHelp() {
        let (state, _) = reduceUIKey(.escape, model(), count: 5)
        XCTAssertFalse(state.showHelp)
    }

    func testOtherKeysAreIgnored() {
        let before = model(selection: 2, showHelp: false)
        let (state, intent) = reduceUIKey(.other, before, count: 5)
        XCTAssertEqual(state.selection, 2)
        XCTAssertFalse(state.showHelp)
        XCTAssertFalse(state.quit)
        XCTAssertEqual(intent, .none)
    }

    func testCountZeroStaysZero() {
        XCTAssertEqual(reduced(.down, count: 0, model: model(selection: 4)).selection, 0)
        XCTAssertEqual(reduced(.up, count: 0, model: model(selection: 4)).selection, 0)
        XCTAssertEqual(reduced(.top, count: 0, model: model(selection: 4)).selection, 0)
        XCTAssertEqual(reduced(.bottom, count: 0, model: model(selection: 4)).selection, 0)
    }

    func testQuitStillWorksWhenCountIsZero() {
        let (state, intent) = reduceUIKey(.quit, model(selection: 4), count: 0)
        XCTAssertTrue(state.quit)
        XCTAssertEqual(intent, .quit)
    }

    func testHelpStillTogglesWhenCountIsZero() {
        var state = reduceUIKey(.help, model(), count: 0).0
        XCTAssertTrue(state.showHelp)
        state = reduceUIKey(.help, state, count: 0).0
        XCTAssertFalse(state.showHelp)
    }

    func testSelectionIsClampedAfterListShrinks() {
        // Selection 4, then the list shrinks to 2 rows — selection clamped.
        XCTAssertEqual(reduced(.down, count: 2, model: model(selection: 4)).selection, 1)
    }

    // Slice 2 — normal mode actions.

    func testSpaceEmitsToggleDoneWithSelectedId() {
        let (state, intent) = reduceUIKey(.space, model(selection: 1), count: 5)
        XCTAssertEqual(intent, .toggleDone(taskId: 2))
        XCTAssertEqual(state.selection, 1)
        XCTAssertEqual(state.mode, .normal)
    }

    func testPinWithNoConfiguredPinTagsEmitsNone() {
        // The fixture builds a TaskUI with tasks but no pinTags — the pin key
        // must not emit an intent (and must not touch the store) in that case.
        let before = model(selection: 3)
        XCTAssertTrue(before.pinTags.isEmpty, "fixture must have no pinTags")
        let (state, intent) = reduceUIKey(.pin, before, count: 5)
        XCTAssertEqual(intent, .none)
        XCTAssertEqual(state.selection, 3)
        XCTAssertEqual(state.mode, .normal)
    }

    func testPinWithConfiguredPinTagsEmitsTogglePin() {
        var state = model(selection: 3)
        state.pinTags = ["#important", "#urgent"]
        let (after, intent) = reduceUIKey(.pin, state, count: 5)
        XCTAssertEqual(intent, .togglePin(taskId: 4))
        XCTAssertEqual(after.selection, 3)
        XCTAssertEqual(after.mode, .normal)
    }

    func testWorkWithNoConfiguredAgentTagsEmitsNone() {
        // The fixture builds a TaskUI with tasks but no agentTags — the work
        // key must not emit an intent (and must not touch the store) in that case.
        let before = model(selection: 3)
        XCTAssertTrue(before.agentTags.isEmpty, "fixture must have no agentTags")
        let (state, intent) = reduceUIKey(.work, before, count: 5)
        XCTAssertEqual(intent, .none)
        XCTAssertEqual(state.selection, 3)
        XCTAssertEqual(state.mode, .normal)
    }

    func testWorkWithConfiguredAgentTagsEmitsToggleWorking() {
        var state = model(selection: 3)
        state.agentTags = ["#working"]
        let (after, intent) = reduceUIKey(.work, state, count: 5)
        XCTAssertEqual(intent, .toggleWorking(taskId: 4))
        XCTAssertEqual(after.selection, 3)
        XCTAssertEqual(after.mode, .normal)
    }

    func testWorkWithNoSelectedTaskEmitsNone() {
        // Empty list — nothing to toggle; the reducer must stay total.
        let (state, intent) = reduceUIKey(.work, model(selection: 0), count: 0)
        XCTAssertEqual(intent, .none)
        XCTAssertEqual(state.mode, .normal)
        XCTAssertEqual(state.selection, 0)
    }

    func testDeleteEntersConfirmModeWithNoIntent() {
        let (state, intent) = reduceUIKey(.delete, model(selection: 2, showHelp: true), count: 5)
        XCTAssertEqual(state.mode, .confirm)
        XCTAssertEqual(intent, .none)
        // Entering confirm must not disturb the help overlay or the selection.
        XCTAssertTrue(state.showHelp)
        XCTAssertEqual(state.selection, 2)
    }

    func testEmptyListSpaceEmitsNoIntent() {
        let (_, intent) = reduceUIKey(.space, model(selection: 0), count: 0)
        XCTAssertEqual(intent, .none)
    }

    func testEmptyListPinEmitsNoIntent() {
        let (_, intent) = reduceUIKey(.pin, model(selection: 0), count: 0)
        XCTAssertEqual(intent, .none)
    }

    func testEmptyListDeleteDoesNothing() {
        let (state, intent) = reduceUIKey(.delete, model(selection: 0), count: 0)
        XCTAssertEqual(state.mode, .normal)
        XCTAssertEqual(intent, .none)
    }

    // Slice 2 — confirm mode.

    private func confirmingModel(selection: Int = 1) -> TaskUI {
        var state = model(selection: selection)
        state.mode = .confirm
        return state
    }

    func testConfirmYDeletesSelectedTaskAndReturnsToNormal() {
        let (state, intent) = reduceUIKey(.confirm, confirmingModel(selection: 2), count: 5)
        XCTAssertEqual(intent, .deleteTask(taskId: 3))
        XCTAssertEqual(state.mode, .normal)
    }

    func testConfirmEscCancelsToNormal() {
        let (state, intent) = reduceUIKey(.escape, confirmingModel(), count: 5)
        XCTAssertEqual(state.mode, .normal)
        XCTAssertEqual(intent, .none)
    }

    func testConfirmCancelCancelsToNormal() {
        let (state, intent) = reduceUIKey(.cancel, confirmingModel(), count: 5)
        XCTAssertEqual(state.mode, .normal)
        XCTAssertEqual(intent, .none)
    }

    func testConfirmQuits() {
        let (state, intent) = reduceUIKey(.quit, confirmingModel(), count: 5)
        XCTAssertTrue(state.quit)
        XCTAssertEqual(intent, .quit)
    }

    func testConfirmingKeepsSelectionPut() {
        let (state, _) = reduceUIKey(.down, confirmingModel(selection: 2), count: 5)
        XCTAssertEqual(state.selection, 2)
        XCTAssertEqual(state.mode, .confirm)
    }

    func testConfirmingIgnoresHelp() {
        // ? while confirming is ignored — help stays untouched.
        var state = confirmingModel()
        state.showHelp = true
        let (after, intent) = reduceUIKey(.help, state, count: 5)
        XCTAssertEqual(after.mode, .confirm)
        XCTAssertTrue(after.showHelp)
        XCTAssertEqual(intent, .none)
    }

    func testConfirmingIgnoresSpaceAndPin() {
        let (state, _) = reduceUIKey(.space, confirmingModel(), count: 5)
        XCTAssertEqual(state.mode, .confirm)
        let (pinState, pinIntent) = reduceUIKey(.pin, confirmingModel(), count: 5)
        XCTAssertEqual(pinState.mode, .confirm)
        XCTAssertEqual(pinIntent, .none)
    }

    func testConfirmEmptyListFallsBackToCancel() {
        // List shrank while confirming: nothing to delete — back to normal.
        var state = confirmingModel()
        state.tasks = []
        let (after, intent) = reduceUIKey(.confirm, state, count: 0)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(intent, .none)
    }

    func testConfirmCancelInEmptyListReturnsToNormal() {
        // Confirm mode + empty list: cancel still returns to normal.
        var state = confirmingModel()
        state.tasks = []
        let (after, intent) = reduceUIKey(.cancel, state, count: 0)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(intent, .none)
    }

    func testConfirmDeletesNothingForStaleSelection() {
        // Confirmation targets the row the cursor points at — a stale selection
        // from an earlier count is clamped by the caller, but the reducer never
        // derives an id past the end of the rows.
        var state = confirmingModel()
        state.tasks = [makeTask(id: 1, createdDate: 1)]
        state.selection = 4
        let (_, intent) = reduceUIKey(.confirm, state, count: 5)
        XCTAssertEqual(intent, .none)
    }

    // Slice 3 — the add key enters input mode.

    func testAddEntersInputModeAndClosesHelp() {
        var state = model(selection: 2, showHelp: true)
        state.inputText = "stale draft"
        let (after, intent) = reduceUIKey(.add, state, count: 5)
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.inputText, "")
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(intent, .none)
    }

    func testAddWorksWithEmptyList() {
        // Adding is the point — it does not require a selected task.
        let (after, intent) = reduceUIKey(.add, model(selection: 0), count: 0)
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.inputText, "")
        XCTAssertEqual(intent, .none)
    }

    func testNormalModeAddDoesNotMoveSelection() {
        let (after, _) = reduceUIKey(.add, model(selection: 3), count: 5)
        XCTAssertEqual(after.selection, 3)
    }

    func testInputModeIsIgnoredByNormalReducer() {
        // The host never calls the normal reducer in input mode (it routes to
        // reduceUIInputKey), but the reducer stays total: nothing is consumed.
        var state = model(selection: 1)
        state.mode = .input
        state.inputText = "draft"
        let (after, intent) = reduceUIKey(.quit, state, count: 5)
        XCTAssertEqual(after.inputText, "draft")
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.quit, false)
        XCTAssertEqual(intent, .none)
    }

    // Slice 4 — the edit key opens the field picker.

    func testEnterOpensFieldPickerHelpClosedAndSelectionFrozen() {
        var state = model(selection: 2, showHelp: true)
        state.transientMessage = "Error: stale"
        let (after, intent) = reduceUIKey(.enter, state, count: 5)
        XCTAssertEqual(after.mode, .fieldPicker)
        XCTAssertEqual(after.fieldPickerIndex, 0)
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.selection, 2)
        XCTAssertEqual(intent, .none)
        XCTAssertNil(after.transientMessage, "transient error line is cleared on any key")
    }

    func testEditOpensFieldPickerHelpClosedAndSelectionFrozen() {
        let (after, intent) = reduceUIKey(.edit, model(selection: 3, showHelp: true), count: 5)
        XCTAssertEqual(after.mode, .fieldPicker)
        XCTAssertEqual(after.fieldPickerIndex, 0)
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.selection, 3)
        XCTAssertEqual(intent, .none)
    }

    func testEnterAndEditAreEquivalent() {
        let (fromEnter, intentEnter) = reduceUIKey(.enter, model(selection: 1), count: 5)
        let (fromEdit, intentEdit) = reduceUIKey(.edit, model(selection: 1), count: 5)
        XCTAssertEqual(fromEnter.mode, fromEdit.mode)
        XCTAssertEqual(fromEnter.fieldPickerIndex, fromEdit.fieldPickerIndex)
        XCTAssertEqual(fromEnter.showHelp, fromEdit.showHelp)
        XCTAssertEqual(intentEnter, intentEdit)
        XCTAssertEqual(fromEnter.selection, fromEdit.selection)
    }

    func testEmptyListEnterDoesNotEnterPicker() {
        let (after, intent) = reduceUIKey(.enter, model(selection: 0), count: 0)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.selection, 0)
        XCTAssertEqual(intent, .none)
    }

    func testEmptyListEditDoesNotEnterPicker() {
        let (after, intent) = reduceUIKey(.edit, model(selection: 0), count: 0)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(intent, .none)
    }

    func testTransientMessageIsClearedOnAnyKey() {
        var state = model(selection: 1)
        state.transientMessage = "Error: something went wrong"
        for key: UIKey in [.other, .down, .help, .quit] {
            let (after, _) = reduceUIKey(key, state, count: 5)
            XCTAssertNil(after.transientMessage, "transient message must clear on every key press")
        }
    }

    // Slice 4 — the field picker.

    private func pickerModel(selection: Int = 0, index: Int = 0) -> TaskUI {
        var state = model(selection: selection)
        state.mode = .fieldPicker
        state.fieldPickerIndex = index
        return state
    }

    func testFieldPickerRightMovesToDescriptionAndClamps() {
        let (moved, _) = reduceUIKey(.right, pickerModel(index: 0), count: 5)
        XCTAssertEqual(moved.fieldPickerIndex, 1)
        let (clamped, _) = reduceUIKey(.right, pickerModel(index: 1), count: 5)
        XCTAssertEqual(clamped.fieldPickerIndex, 1)
    }

    func testFieldPickerLeftMovesToTitleAndClamps() {
        let (moved, _) = reduceUIKey(.left, pickerModel(index: 1), count: 5)
        XCTAssertEqual(moved.fieldPickerIndex, 0)
        let (clamped, _) = reduceUIKey(.left, pickerModel(index: 0), count: 5)
        XCTAssertEqual(clamped.fieldPickerIndex, 0)
    }

    func testFieldPickerIgnoresUpDown() {
        // j/k and arrow up/down are ignored in the picker — the index stays
        // put, the mode does not change and the selection stays frozen.
        for key: UIKey in [.up, .down] {
            let before = pickerModel(selection: 2, index: 1)
            let (after, intent) = reduceUIKey(key, before, count: 5)
            XCTAssertEqual(after.mode, .fieldPicker, "\(key) must not close the picker")
            XCTAssertEqual(after.fieldPickerIndex, 1, "\(key) must not move the picker")
            XCTAssertEqual(after.selection, 2, "\(key) must not move the selection")
            XCTAssertEqual(intent, .none)
        }
    }

    func testFieldPickerKeepsSelectionFrozenWhileMoving() {
        let before = pickerModel(selection: 3, index: 0)
        let (right, _) = reduceUIKey(.right, before, count: 5)
        XCTAssertEqual(right.selection, 3)
        XCTAssertEqual(right.fieldPickerIndex, 1)
    }

    func testFieldPickerEnterEmitsEditTaskForChosenField() {
        let (titleAfter, titleIntent) = reduceUIKey(.enter, pickerModel(selection: 2, index: 0), count: 5)
        XCTAssertEqual(titleIntent, .editTask(taskId: 3, field: .title))
        XCTAssertEqual(titleAfter.mode, .normal)
        XCTAssertEqual(titleAfter.fieldPickerIndex, 0)

        let (descAfter, descIntent) = reduceUIKey(.enter, pickerModel(selection: 2, index: 1), count: 5)
        XCTAssertEqual(descIntent, .editTask(taskId: 3, field: .description))
        XCTAssertEqual(descAfter.mode, .normal)
        XCTAssertEqual(descAfter.fieldPickerIndex, 0)
    }

    func testFieldPickerEnterWithNoSelectedTaskCancelsOut() {
        var state = pickerModel(selection: 0, index: 0)
        state.tasks = []
        let (after, intent) = reduceUIKey(.enter, state, count: 0)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.fieldPickerIndex, 0)
        XCTAssertEqual(intent, .none)
    }

    func testFieldPickerEscapeCancelsOut() {
        let (after, intent) = reduceUIKey(.escape, pickerModel(selection: 1, index: 1), count: 5)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.fieldPickerIndex, 0)
        XCTAssertEqual(intent, .none)
    }

    func testFieldPickerCancelCancelsOut() {
        let (after, intent) = reduceUIKey(.cancel, pickerModel(selection: 1, index: 1), count: 5)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.fieldPickerIndex, 0)
        XCTAssertEqual(intent, .none)
    }

    func testFieldPickerQuitQuits() {
        let (after, intent) = reduceUIKey(.quit, pickerModel(selection: 1, index: 1), count: 5)
        XCTAssertTrue(after.quit)
        XCTAssertEqual(intent, .quit)
    }

    func testFieldPickerIgnoresEverythingElse() {
        let before = pickerModel(selection: 2, index: 1)
        let (after, intent) = reduceUIKey(.space, before, count: 5)
        XCTAssertEqual(after.mode, .fieldPicker)
        XCTAssertEqual(after.fieldPickerIndex, 1)
        XCTAssertEqual(after.selection, 2)
        XCTAssertFalse(after.quit)
        XCTAssertEqual(intent, .none)
    }

    func testFieldPickerOtherIsIgnored() {
        let before = pickerModel(selection: 1, index: 1)
        let (after, intent) = reduceUIKey(.other, before, count: 5)
        XCTAssertEqual(after.mode, .fieldPicker)
        XCTAssertEqual(after.fieldPickerIndex, 1)
        XCTAssertEqual(after.selection, 1)
        XCTAssertEqual(intent, .none)
    }

    func testFieldPickerEnterConfirmsAndEditIsIgnored() {
        // .enter confirms the picker; .edit is not a confirm key inside it.
        let (confirmAfter, confirmIntent) = reduceUIKey(.enter, pickerModel(selection: 0, index: 0), count: 5)
        XCTAssertEqual(confirmIntent, .editTask(taskId: 1, field: .title))
        XCTAssertEqual(confirmAfter.mode, .normal)

        let (editAfter, editIntent) = reduceUIKey(.edit, pickerModel(selection: 0, index: 0), count: 5)
        XCTAssertEqual(editIntent, .none)
        XCTAssertEqual(editAfter.mode, .fieldPicker)
        XCTAssertEqual(editAfter.fieldPickerIndex, 0)
    }
}

// Local helper mirroring the model tests (kept private to this file).
private func makeTask(id: Int, createdDate: Double = 0) -> Task {
    let task = Task(id: id, title: "title-\(id)", description: "")
    return task
}

// MARK: - Slice 5 parser keys

final class Slice5ParseUIKeyTests: XCTestCase {
    func testSlashIsSearch() {
        let (key, consumed) = parseUIKey([0x2F])
        XCTAssertEqual(key, .search)
        XCTAssertEqual(consumed, 1)
    }

    func testLowercaseRIsReminders() {
        let (key, consumed) = parseUIKey([0x72])
        XCTAssertEqual(key, .reminders)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalBIsToggleBacklog() {
        let (key, consumed) = parseUIKey([0x42])
        XCTAssertEqual(key, .toggleBacklog)
        XCTAssertEqual(consumed, 1)
    }

    func testCapitalCIsToggleCompleted() {
        let (key, consumed) = parseUIKey([0x43])
        XCTAssertEqual(key, .toggleCompleted)
        XCTAssertEqual(consumed, 1)
    }

    func testLowercaseBIsBacklogAdd() {
        // 'b' opens the backlog-add prompt (task #136) — an inline title
        // prompt whose Enter tag joins the first configured backlog tag.
        let (key, consumed) = parseUIKey([0x62])
        XCTAssertEqual(key, .backlogAdd)
        XCTAssertEqual(consumed, 1)
    }

    func testLowercaseRDoesNotCollideWithReminders() {
        // r is the reminders toggle; nothing else may use it.
        let (key, _) = parseUIKey([0x72])
        XCTAssertEqual(key, .reminders)
    }
}

final class Slice5ReducerTests: XCTestCase {
    private func model(selection: Int = 0, showHelp: Bool = false) -> TaskUI {
        var state = TaskUI()
        state.tasks = (1...5).map { makeTask(id: $0, createdDate: Double($0)) }
        state.selection = selection
        state.showHelp = showHelp
        return state
    }

    // '/' opens the search prompt (input mode, purpose .search, inputText =
    // current filter, help closed, selection frozen).
    func testSearchOpensSearchPromptKeepingFilterAndSelection() {
        var state = model(selection: 2, showHelp: true)
        state.searchText = "abc"
        state.inputText = "stale draft"
        let (after, intent) = reduceUIKey(.search, state, count: 5)
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.inputPurpose, .search)
        XCTAssertEqual(after.inputText, "abc", "the prompt opens on the current filter text")
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.selection, 2, "selection frozen")
        XCTAssertEqual(intent, .none)
    }

    func testSearchWithEmptyFilterOpensEmptyPrompt() {
        let (after, _) = reduceUIKey(.search, model(selection: 1), count: 5)
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.inputPurpose, .search)
        XCTAssertEqual(after.inputText, "")
    }

    // 'r' toggles the reminders panel — in-memory, no intent.
    func testRemindersTogglesPanel() {
        let (first, intent1) = reduceUIKey(.reminders, model(), count: 5)
        XCTAssertTrue(first.showReminders)
        XCTAssertEqual(intent1, .none)
        let (second, _) = reduceUIKey(.reminders, first, count: 5)
        XCTAssertFalse(second.showReminders)
    }

    // 'B' and 'C' toggle in-memory visibility — no intent.
    func testToggleBacklogFlipsAndStaysInMemory() {
        var state = model()
        state.showBacklog = false
        let (after, intent) = reduceUIKey(.toggleBacklog, state, count: 5)
        XCTAssertTrue(after.showBacklog)
        XCTAssertEqual(intent, .none)
        let (back, _) = reduceUIKey(.toggleBacklog, after, count: 5)
        XCTAssertFalse(back.showBacklog)
    }

    func testToggleCompletedFlipsAndStaysInMemory() {
        var state = model()
        state.showCompleted = true
        let (after, intent) = reduceUIKey(.toggleCompleted, state, count: 5)
        XCTAssertFalse(after.showCompleted)
        XCTAssertEqual(intent, .none)
        let (back, _) = reduceUIKey(.toggleCompleted, after, count: 5)
        XCTAssertTrue(back.showCompleted)
    }

    // Esc with the help overlay open closes help (and keeps the filter).
    func testEscapeWithHelpClosesHelpKeepingFilter() {
        var state = model(showHelp: true)
        state.searchText = "abc"
        let (after, intent) = reduceUIKey(.escape, state, count: 5)
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.searchText, "abc", "Esc closes help first — the filter survives")
        XCTAssertEqual(intent, .none)
    }

    // Esc with an active filter (help closed) clears the filter.
    func testEscapeWithActiveFilterClearsIt() {
        var state = model(showHelp: false)
        state.searchText = "abc"
        let (after, intent) = reduceUIKey(.escape, state, count: 5)
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.searchText, "")
        XCTAssertEqual(intent, .none)
    }

    // Esc with neither help nor filter → nothing happens.
    func testEscapeWithNothingToCloseDoesNothing() {
        var state = model(selection: 2, showHelp: false)
        state.searchText = ""
        let before = state
        let (after, intent) = reduceUIKey(.escape, state, count: 5)
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.searchText, "")
        XCTAssertEqual(after.selection, before.selection)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.quit, false)
        XCTAssertEqual(intent, .none)
    }

    // The new keys are ignored in confirm / field-picker modes (same rules as
    // the existing ignored keys — no mutation, no mode change).
    func testSearchAndVisibilityKeysAreIgnoredInConfirmMode() {
        var state = model(selection: 1)
        state.mode = .confirm
        for key: UIKey in [.search, .reminders, .toggleBacklog, .toggleCompleted, .backlogAdd] {
            let (after, intent) = reduceUIKey(key, state, count: 5)
            XCTAssertEqual(after.mode, .confirm, "\(key) must not close confirm")
            XCTAssertEqual(after.selection, 1)
            XCTAssertEqual(intent, .none)
        }
    }

    func testSearchAndVisibilityKeysAreIgnoredInFieldPickerMode() {
        var state = model(selection: 1)
        state.mode = .fieldPicker
        state.fieldPickerIndex = 1
        for key: UIKey in [.search, .reminders, .toggleBacklog, .toggleCompleted, .backlogAdd] {
            let (after, intent) = reduceUIKey(key, state, count: 5)
            XCTAssertEqual(after.mode, .fieldPicker, "\(key) must not close the picker")
            XCTAssertEqual(after.fieldPickerIndex, 1)
            XCTAssertEqual(after.selection, 1)
            XCTAssertEqual(intent, .none)
        }
    }
}

// MARK: - Backlog add (b — task #136)

/// The 'b' key opens the same inline title prompt as 'a' — but the created
/// task is tagged with the first configured backlogTag. The reducer guards
/// on a non-empty backlogTags: with none configured the key is ignored
/// entirely (no prompt, no intent), exactly like pin/work with no tags.
final class BacklogAddTests: XCTestCase {
    private func model(selection: Int = 0, showHelp: Bool = false, backlogTags: [String]) -> TaskUI {
        var state = TaskUI()
        state.tasks = (1...5).map { makeTask(id: $0, createdDate: Double($0)) }
        state.selection = selection
        state.showHelp = showHelp
        state.backlogTags = backlogTags
        return state
    }

    func testBacklogAddOpensBacklogInputPrompt() {
        var state = model(selection: 2, showHelp: true, backlogTags: ["#backlog"])
        state.inputText = "stale draft"
        let (after, intent) = reduceUIKey(.backlogAdd, state, count: 5)
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.inputPurpose, .addBacklog)
        XCTAssertEqual(after.inputText, "")
        XCTAssertFalse(after.showHelp)
        XCTAssertEqual(after.selection, 2, "selection untouched")
        XCTAssertEqual(intent, .none)
    }

    func testBacklogAddWorksWithEmptyList() {
        // No selected task required — same as 'a'.
        let (after, intent) = reduceUIKey(.backlogAdd, model(selection: 0, backlogTags: ["#backlog"]), count: 0)
        XCTAssertEqual(after.mode, .input)
        XCTAssertEqual(after.inputPurpose, .addBacklog)
        XCTAssertEqual(after.inputText, "")
        XCTAssertEqual(after.selection, 0, "empty list keeps the selection at 0")
        XCTAssertEqual(intent, .none)
    }

    func testBacklogAddIgnoredWhenNoBacklogTagsAreConfigured() {
        // Empty backlogTags — the key is ignored entirely: no prompt, no mode
        // change, no intent, everything else untouched.
        var state = model(selection: 2, showHelp: true, backlogTags: [])
        state.inputText = "stale draft"
        let before = state
        let (after, intent) = reduceUIKey(.backlogAdd, state, count: 5)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.inputPurpose, before.inputPurpose)
        XCTAssertEqual(after.inputText, "stale draft")
        XCTAssertTrue(after.showHelp)
        XCTAssertEqual(after.selection, 2)
        XCTAssertEqual(intent, .none)
    }

    func testBacklogAddIgnoredWithEmptyListAndNoTags() {
        // Empty list AND no tags — still ignored, nothing changes.
        var state = model(selection: 0, backlogTags: [])
        state.tasks = []
        let (after, intent) = reduceUIKey(.backlogAdd, state, count: 0)
        XCTAssertEqual(after.mode, .normal)
        XCTAssertEqual(after.inputText, "")
        XCTAssertEqual(after.selection, 0)
        XCTAssertEqual(intent, .none)
    }

    func testBacklogAddStaysIgnoredInConfirmMode() {
        // The reducer stays total: 'b' while confirming is ignored.
        var state = model(selection: 1, backlogTags: ["#backlog"])
        state.mode = .confirm
        let (after, intent) = reduceUIKey(.backlogAdd, state, count: 5)
        XCTAssertEqual(after.mode, .confirm)
        XCTAssertEqual(after.inputPurpose, .add)
        XCTAssertEqual(after.selection, 1)
        XCTAssertEqual(intent, .none)
    }
}
