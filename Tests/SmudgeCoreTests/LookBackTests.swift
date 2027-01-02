import XCTest
@testable import SmudgeCore

/// The next word can change how the one before it is read.
final class LookBackTests: XCTestCase {
    /// A fresh copy each time: it learns the words it sees, and these are close calls.
    func Field(personal: PersonalWords = PersonalWords(file: nil), rules: Rules = Rules(text: ""), decoder: Decoder? = nil) -> SmudgeCoreTests.Field {
        SmudgeCoreTests.Field(personal: personal, rules: rules, decoder: decoder ?? Decoder(lexicon: Self.lexicon))
    }
    static let lexicon = try! Lexicon.bundled()
    func testTheNextWordSettlesIt() {
        XCTAssertEqual(Field().type("send it form ").text, "send it form ")
        XCTAssertEqual(Field().type("send it form the ").text, "send it from the ")
        XCTAssertEqual(Field().type("come back form work ").text, "come back from work ")
    }
    func testGoodPairsStay() {
        for line in ["fill the form and ", "a form of ", "from the ", "sue them ", "more than that ", "it is a fact that "] { XCTAssertEqual(Field().type(line).text, line) }
    }
    func testGrammarSpellingAndCodeAreNotItsToChange() {
        for line in ["my skill and ", "in favor of ", "the bond issued before ", "open the ide where "] { XCTAssertEqual(Field().type(line).text, line) }
    }
    func testBothWordsCanBeFixedAtOnce() {
        XCTAssertEqual(Field().type("send it form teh ").text, "send it from the ")
        XCTAssertEqual(Field().type("send it form teh\n").text, "send it from the\n")
    }
    func testCommandZTakesBothBack() {
        XCTAssertEqual(Field().type("send it form the ⌘").text, "send it form the ")
        XCTAssertEqual(Field().type("send it form teh ⌘").text, "send it form teh ")
    }
    func testBackspaceAfterALookBackOnlyDeletes() {
        XCTAssertEqual(Field().type("send it form the ⌫⌫").text, "send it from th")
        XCTAssertEqual(Field().type("send it form the ⌫⌫⌫⌫⌫⌫⌫⌫⌫me ").text, "send it me ")
    }
    func testNotAcrossPunctuationQuotesKeptWordsOrCommands() {
        for line in ["fill the form, the ", "the \"form\" the ", "a form. the "] { XCTAssertEqual(Field().type(line).text, line) }
        XCTAssertEqual(Field().type("send it form␣the ").text, "send it form the ")
        let personal = PersonalWords(file: nil); personal.learn("form")
        XCTAssertEqual(Field(personal: personal).type("send it form the ").text, "send it form the ")
        let f = Field(); f.session.commandPrefixes = ["/"]
        XCTAssertEqual(f.type("/send it form the ").text, "/send it form the ")
    }
    func testALookBackIsNotCountedAsYourWord() {
        let counts = WordCounts(file: nil), d = Decoder(lexicon: try! Lexicon.bundled())
        let s = TypingSession(decoder: d, personal: PersonalWords(file: nil), counts: counts, rules: Rules(text: ""))
        for (i, c) in "send it form the one\n".enumerated() { if c == " " || c == "\n" { _ = s.boundary(c) } else { s.key(c, at: Double(i) * 0.1) } }
        XCTAssertNil(counts.counts["form"]); XCTAssertNil(counts.counts["from"]); XCTAssertEqual(counts.counts["one"], 1)
    }
    /// Whatever is typed, the line kept in memory must be the line on the screen, or every later fix lands in the wrong place.
    func testTheLineInMemoryNeverDriftsFromTheScreen() {
        var rng = SystemRandomNumberGenerator()
        let own = Decoder(lexicon: try! Lexicon.bundled())      // it learns from all this
        let pieces = ["form ", "the ", "teh ", "sue ", "this ", "it ", "becaus ", "a", "x", "⌫", "⌫⌫⌫", "⌘", ", ", "thouands ", "of ", "␣", "i ", "(", ") "]
        for _ in 0..<400 {
            let f = Field(rules: .standard, decoder: own), keys = (0..<14).map { _ in pieces.randomElement(using: &rng)! }.joined()
            f.type(keys)
            XCTAssertTrue(f.text.hasSuffix(f.session.lineForTests), "\(keys): screen [\(f.text)] memory [\(f.session.lineForTests)]")
        }
    }
}
