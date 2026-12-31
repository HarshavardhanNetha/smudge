import XCTest
@testable import SmudgeCore

final class ScreenTextTests: XCTestCase {
    func testOnlyTheInsideOfAWebPageCountsAsAPage() {      // as Brave reports them
        XCTAssertTrue(ScreenText.isInPage(["AXTextArea", "AXGroup", "AXWebArea", "AXScrollArea", "AXWindow"]))
        XCTAssertFalse(ScreenText.isInPage(["AXTextField", "AXGroup", "AXToolbar", "AXGroup", "AXWindow"]))
        XCTAssertFalse(ScreenText.isInPage([]))
    }
    let rule = String(repeating: "─", count: 70)

    func testClaudePromptGivesTheTextBeforeTheCursor() {
        XCTAssertEqual(ScreenText.claudePrompt("some output\n\(rule)\n❯ alled it im"), "alled it im")
        XCTAssertEqual(ScreenText.claudePrompt("\(rule)\n❯\u{a0}"), "")
    }
    func testPromptOverSeveralLines() {
        XCTAssertEqual(ScreenText.claudePrompt("\(rule)\n❯ first line\n  second li"), "first line\nsecond li")
    }
    func testPlainShellIsNotClaude() {
        XCTAssertNil(ScreenText.claudePrompt("Last login: today\n❯ git stat"))
        XCTAssertNil(ScreenText.claudePrompt("~ % git stat"))
    }
    func testClaudeShellModeIsNotAPrompt() {
        XCTAssertNil(ScreenText.claudePrompt("\(rule)\n! gti stat"))
    }
    func testOldPromptFurtherUpDoesNotCount() {
        XCTAssertNil(ScreenText.claudePrompt("\(rule)\n❯ old\n\(rule)\n~ % ls"))
    }
    func testLongPromptScrolledPastItsFirstLine() {
        XCTAssertEqual(ScreenText.claudePrompt("chat\n\(rule)\n  line nine\n\n  can we imporve"), "line nine\n\ncan we imporve")
        XCTAssertNil(ScreenText.claudePrompt("\(rule)\n\n"))
    }
    func testWordStandsAloneAtStartOrAfterSpace() {
        XCTAssertTrue(ScreenText.standsAlone("teh", in: "teh"))
        XCTAssertTrue(ScreenText.standsAlone("teh", in: "see teh"))
        XCTAssertFalse(ScreenText.standsAlone("thng", in: "somethng"))
    }
    func testScreenMayLagBehindTheKeys() {
        XCTAssertTrue(ScreenText.standsAlone("alled", in: "all"))
        XCTAssertTrue(ScreenText.standsAlone("alled", in: ""))
        XCTAssertFalse(ScreenText.standsAlone("thng", in: "some"))
    }
    func testIndentDrawnAsFillerCharactersIsStillThePrompt() {
        XCTAssertEqual(ScreenText.claudePrompt("\(rule)\n❯\0at the end\n\0\0i"), "at the end\ni")
        XCTAssertTrue(ScreenText.standsAlone("i", in: ScreenText.claudePrompt("\(rule)\n❯ at the end\n\0\0") ?? "x"))
    }
    func testScreenIsReadAgainAtOnceAfterTheCursorMoves() {
        var gate = ReadGate()
        XCTAssertTrue(gate.shouldRead(at: 10, every: 0.25))
        XCTAssertFalse(gate.shouldRead(at: 10.1, every: 0.25))
        gate.cursorMoved(at: 10.12)
        XCTAssertFalse(gate.isCurrent(readAt: 10))
        XCTAssertTrue(gate.shouldRead(at: 10.15, every: 0.25))
        XCTAssertTrue(gate.isCurrent(readAt: 10.15))
    }
    func testNewLineInsideThePromptIsStillThePrompt() {
        var memory = PromptMemory()
        XCTAssertFalse(memory.allows(seen: nil))
        memory.newLine(staysInBox: true, seen: "I am")        // shift-return
        XCTAssertTrue(memory.allows(seen: nil), "second line, screen not readable")
        memory.newLine(staysInBox: true, seen: nil)
        XCTAssertTrue(memory.allows(seen: nil), "third line")
        memory.newLine(staysInBox: false, seen: nil)           // sent
        XCTAssertFalse(memory.allows(seen: nil))
    }
    func testShiftReturnInAShellIsNotAPrompt() {
        var memory = PromptMemory()
        memory.newLine(staysInBox: true, seen: nil)
        XCTAssertFalse(memory.allows(seen: nil))
    }
    func testCommandsAreNotFixedOnAnyLine() {
        var memory = PromptMemory()
        XCTAssertFalse(memory.allows(seen: "/model op"))
        memory.newLine(staysInBox: true, seen: "!git log")
        XCTAssertFalse(memory.allows(seen: nil))
        XCTAssertTrue(memory.allows(seen: "hello"))
    }
    func testMovingTheCursorForgets() {
        var memory = PromptMemory()
        memory.newLine(staysInBox: true, seen: "I am")
        memory.cursorMoved()
        XCTAssertFalse(memory.allows(seen: nil))
    }
    func testCursorReportedPastAnEmptyLine() {
        // An empty line has no cells to hold the cursor's column, so its position spills onto the rule below.
        XCTAssertEqual(ScreenText.claudePrompt("\(rule)\n❯ I am\n\n─"), "I am\n")
        XCTAssertNil(ScreenText.claudePrompt("\(rule)\n❯ old\n\(rule)\n"))
    }
    func testShapeHidesWhatWasTyped() {
        XCTAssertEqual(ScreenText.shape("secret\n❯ my pass 42\n  i"), "❯.xx.xxxx.99⏎..x")
    }
}
