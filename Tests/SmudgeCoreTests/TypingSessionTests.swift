import XCTest
@testable import SmudgeCore

/// Plays keys through a session into a string, the way a text field would receive them.
final class Field {
    let session: TypingSession
    var text = ""
    var clock = 0.0
    init(personal: PersonalWords = PersonalWords(file: nil), rules: Rules = Rules(text: ""), before: String = "", decoder: Decoder = sharedDecoder) {
        session = TypingSession(decoder: decoder, personal: personal, rules: rules)
        text = before
    }
    func apply(_ e: Edit) { text.removeLast(e.delete); text += e.insert }
    @discardableResult func type(_ keys: String) -> Field {
        for c in keys {
            clock += 0.12
            if c == "⌫" {
                session.backspace(); if !text.isEmpty { text.removeLast() }
            } else if c == "⌘" {                      // command-Z
                if let back = session.takeBack() { apply(back) }
            } else if c == "␣" {                      // shift-space
                if let e = session.boundary(" ", keep: true) { apply(e) }
                text.append(" ")
            } else if c == " " || c == "\n" {
                if let e = session.boundary(c) { apply(e) }
                text.append(c)
            } else { session.key(c, at: clock); text.append(c) }
        }
        return self
    }
}

final class TypingSessionTests: XCTestCase {
    func testFixesEachWordAsItsSpaceIsTyped() {
        XCTAssertEqual(Field().type("i wll type on teh keybord ").text, "i will type on the keyboard ")
    }
    func testNothingChangesBeforeTheWordIsFinished() {
        XCTAssertEqual(Field().type("teh").text, "teh")
    }
    func testPunctuationStaysAround() {
        XCTAssertEqual(Field().type("(teh keybord), waht? ").text, "(the keyboard), what? ")
    }
    func testReturnFixesTheLastWordFirst() {
        XCTAssertEqual(Field().type("good mornibg\n").text, "good morning\n")
    }
    func testBackspaceOnlyEverDeletesOneCharacter() {
        XCTAssertEqual(Field().type("see teh ⌫").text, "see the")
        for slip in ["becaus", "peopl", "minima", "segregatd", "onboardin", "seggregated", "miniaml", "colsing"] {
            let shown = Field().type(slip + " ").text
            XCTAssertNotEqual(shown, slip + " ")
            for n in 1...shown.count { XCTAssertEqual(Field().type(slip + " " + String(repeating: "⌫", count: n)).text, String(shown.dropLast(n)), slip) }
        }
    }
    func testAddingALetterThatWasAlreadyAddedIsPutRight() {      // you noticed the missing "e" too
        for (slip, end, want) in [("becaus", "e", "because"), ("peopl", "e", "people"), ("minima", "l", "minimal"), ("segregate", "d", "segregated")] {
            XCTAssertEqual(Field().type(slip + " ⌫" + end + " ").text, want + " ")
        }
    }
    func testDeletingBackToASlipAndRetyping() {
        for (slip, back, rest, want) in [("miniaml", 4, "mal", "minimal"), ("minmal", 4, "imal", "minimal"), ("teh", 3, "he", "the"), ("becausr", 2, "e", "because"),
                                         ("colsing", 7, "losing", "closing")] {
            let personal = PersonalWords(file: nil)
            XCTAssertEqual(Field(personal: personal).type(slip + " " + String(repeating: "⌫", count: back) + rest + " ").text, want + " ")
            XCTAssertTrue(personal.learned.isEmpty)
        }
    }
    func testCommandZTakesAFixBackThisOnce() {
        let personal = PersonalWords(file: nil)
        XCTAssertEqual(Field(personal: personal).type("teh ⌘and teh ").text, "teh and the ")
        XCTAssertFalse(personal.contains("teh"))
    }
    func testTheSecondTimeKeepsItForGood() {
        let personal = PersonalWords(file: nil)
        XCTAssertEqual(Field(personal: personal).type("teh ⌘teh ⌘teh ").text, "teh teh teh ")
        XCTAssertTrue(personal.contains("teh"))
    }
    func testCommandZIsTheAppsUnlessAFixJustWentIn() {
        for keys in ["hello ⌘", "teh a⌘", "teh ⌫⌘", "teh ⌘⌘"] { let f = Field().type(keys); XCTAssertNil(f.session.takeBack(), keys) }
    }
    func testBackspaceOnlyToAddACommaTeachesNothing() {
        let personal = PersonalWords(file: nil)
        XCTAssertEqual(Field(personal: personal).type("teh ⌫, and teh ").text, "the, and the ")
        XCTAssertFalse(personal.contains("teh"))
    }
    func testFixingTheSameSlipByHandTwiceTeachesIt() {
        let f = Field(); var learned: [String] = []
        f.session.onLearnedFix = { learned.append("\($0)=\($1)") }
        // It became "allied": delete back and finish the word by hand.
        f.type("alled ⌫⌫⌫⌫owed ")
        XCTAssertEqual(f.text, "allowed "); XCTAssertEqual(learned, [])
        f.type("and alled ⌫⌫⌫⌫owed ")
        XCTAssertEqual(learned, ["alled=allowed"])
        XCTAssertEqual(f.type("alled ").text, "allowed and allowed allowed ")
    }
    func testFixingAKeptWordByHandForgetsIt() {
        let personal = PersonalWords(file: nil); personal.learn("im")
        let f = Field(personal: personal).type("im ")
        XCTAssertEqual(f.text, "im ")
        f.type("⌫⌫'m ")
        XCTAssertFalse(personal.contains("im"))
        XCTAssertEqual(f.type("im ").text, "i'm I'm ")
    }
    func testTypingTheSameSlipAgainIsFixedAgain() {              // a habit, not a wish
        let personal = PersonalWords(file: nil), f = Field(personal: personal).type("teh ")
        f.session.deleteWord(); f.text = ""
        XCTAssertEqual(f.type("teh ").text, "the ")
        XCTAssertFalse(personal.contains("teh"))
    }
    func testChangingYourMindTeachesNothing() {
        let personal = PersonalWords(file: nil), f = Field(personal: personal); var learned = 0
        f.session.onLearnedFix = { _, _ in learned += 1 }
        for _ in 0..<3 { f.type("form ⌫⌫⌫⌫rom hrllo ⌫⌫⌫⌫⌫⌫⌫goodbye ") }     // a real word, then another word altogether
        XCTAssertEqual(learned, 0)
    }
    func testReturnCanKeepAnAddressAsTyped() {
        let f = Field().type("githb")
        XCTAssertNotNil(Field().type("githb").session.boundary("\n"))
        XCTAssertNil(f.session.boundary("\n", keep: true))
    }
    func testShiftSpaceKeepsTheWordAsTyped() {
        XCTAssertEqual(Field().type("say teh␣then teh ").text, "say teh then the ")
    }
    func testAWordInQuotesIsKeptAsTyped() {
        XCTAssertEqual(Field(rules: .standard).type("write \"teh\" and 'i' (teh) ").text, "write \"teh\" and 'i' (the) ")
    }
    func testStandardRulesCapitaliseIAndDays() {
        XCTAssertEqual(Field(rules: .standard).type("i think i am free on monday, i'm sure ").text,
                       "I think I am free on Monday, I'm sure ")
    }
    func testIAfterAPackageManagerIsInstall() {
        for tool in ["npm", "pnpm", "bun"] { XCTAssertEqual(Field(rules: .standard).type("\(tool) i\n").text, "\(tool) i\n") }
        XCTAssertEqual(Field(rules: .standard).type("run npm i express ").text, "run npm i express ")
        XCTAssertEqual(Field(rules: .standard).type("i use npm, i like it ").text, "I use npm, I like it ")
        XCTAssertEqual(Field(rules: .standard).type("npm i'm ").text, "npm I'm ")
    }
    func testRulesApplyToAFixedWordToo() {
        XCTAssertEqual(Field(rules: .standard).type("see you on wednesdya ").text, "see you on Wednesday ")
    }
    func testYourOwnRules() {
        let rules = Rules(text: "# comment\nomw = on my way\n\nbad line\nupi = UPI")
        XCTAssertEqual(Field(rules: rules).type("omw with upi UPI ").text, "on my way with UPI UPI ")
    }
    func testBackspaceLaterJustDeletes() {
        XCTAssertEqual(Field().type("teh c⌫⌫").text, "the")
    }
    func testBackspacingIntoAWordAndRetypingIsFollowed() {
        XCTAssertEqual(Field().type("keybx⌫ord ").text, "keyboard ")
    }
    func testUndoDoesNotReachPastReturn() {
        XCTAssertEqual(Field().type("teh\n⌫").text, "the")
    }
    func testWordAlreadyStartedBeforeWeWereWatchingIsLeftAlone() {
        let f = Field(before: "some")
        f.session.reset(startIsClean: false)
        XCTAssertEqual(f.type("thng teh ").text, "somethng the ")
    }
    func testUnseenStartIsFixedWhenTheAppConfirmsIt() {
        let f = Field()
        f.session.reset(startIsClean: false)
        f.session.confirmStart = { $0 == "teh" }
        XCTAssertEqual(f.type("teh ").text, "the ")
    }
    func testCommandLinesAreLeftAloneWhenAsked() {
        let f = Field()
        f.session.commandPrefixes = ["/", "!"]
        XCTAssertEqual(f.type("!grpe teh ").text, "!grpe teh ")
        XCTAssertEqual(Field().type("/hlep teh ").text, "/hlep the ")
    }
    func testPathsUrlsAndFlagsAreLeftAlone() {
        let line = "src/teh.ts foo.teh teh_x --hlep http://teh.cm "
        XCTAssertEqual(Field().type(line).text, line)
    }
    func testAnUnknownWordUsedThreeTimesIsLearned() {
        let personal = PersonalWords(file: nil)
        Field(personal: personal).type("zorblax and zorblax and zorblax ")
        XCTAssertFalse(personal.contains("zorblax"), "still on the third one")
        Field(personal: personal).type("zorblax is ")
        XCTAssertTrue(personal.contains("zorblax"))
    }
    func testLearnedWordsSurviveARestart() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        PersonalWords(file: file).learn("Axdom")
        XCTAssertTrue(PersonalWords(file: file).contains("axdom"))
    }
    func testOptionBackspaceForgetsTheWholeWord() {
        let f = Field().type("good xx")
        f.session.deleteWord(); f.text = "good "
        XCTAssertEqual(f.type("mornibg ").text, "good morning ")
    }

    func testShiftHeldTooLongInASentence() {
        XCTAssertEqual(Field(rules: .standard).type("WHy is that? ANd the PRs/\n").text, "Why is that? And the PRs?\n")
    }

    func testOnlyALastLetterToAdd() {
        XCTAssertEqual(Field().type("how peopl are ").text, "how people are ")
        let f = Field().type("how peopl")
        XCTAssertEqual(f.session.boundary(" "), Edit(delete: 0, insert: "e"))
        XCTAssertEqual(f.session.note, "fixed: delete 0, add 1")
    }
    func testStrayQuoteAfterAContraction() {
        XCTAssertEqual(Field().type("they aren't' being ").text, "they aren't being ")
        for line in ["the admins' page ", "say 'it isn't' now ", "\"we don't\" ", "its' "] { XCTAssertEqual(Field().type(line).text, line) }
    }
    func testNoteSaysWhyAnUnknownWordWasLeftWithoutNamingIt() {
        let f = Field()
        f.type("the xqzptk ")
        XCTAssertEqual(f.session.note, "left: nothing close enough (6 letters)")
        f.session.reset(startIsClean: false)
        f.type("peopl ")
        XCTAssertEqual(f.session.note, "left: can't see how the word starts (5 letters)")
        f.type("fine ")
        XCTAssertNil(f.session.note)
    }

    // MARK: "/" and ">" typed for "?"

    func testSlashOrGreaterThanEndingAMessageBecomesAQuestionMark() {
        XCTAssertEqual(Field().type("what say/\n").text, "what say?\n")
        XCTAssertEqual(Field().type("what do you mean>\n").text, "what do you mean?\n")
    }
    func testTheWordBeforeItIsFixedToo() {
        XCTAssertEqual(Field().type("can i close the sesssion/\n").text, "can i close the session?\n")
        XCTAssertEqual(Field().type("is it on teh> ").text, "is it on the? ")
    }
    func testGreaterThanInsideALineToo() {
        XCTAssertEqual(Field().type("is that right> because ").text, "is that right? because ")
    }
    func testSlashInsideALineIsLeftAlone() {
        XCTAssertEqual(Field().type("switch to dev/ and test ").text, "switch to dev/ and test ")
    }
    func testFoldersTagsAndArrowsAreLeftAlone() {
        for line in ["look in src/\n", "check apps/web/\n", "open localhost/\n", "src/\n", "clone <repo name>\n", "a -> b =>\n", "go to ~/docs/\n",
                     "cd project/\n"] {
            XCTAssertEqual(Field().type(line).text, line)
        }
    }
    func testQuestionMarkFixCanBeUndoneAndKept() {
        XCTAssertEqual(Field().type("is it right> ⌘").text, "is it right> ")
        let personal = PersonalWords(file: nil)
        Field(personal: personal).type("is it right> ⌘or right> ⌘")
        XCTAssertFalse(personal.contains("right"))
        XCTAssertEqual(Field(personal: personal).type("is it right> ").text, "is it right> ")
    }
}
