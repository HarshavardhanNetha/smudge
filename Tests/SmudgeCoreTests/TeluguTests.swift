import XCTest
@testable import SmudgeCore

private let telugu: Decoder = {
    let d = Decoder(lexicon: try! Lexicon.bundled()); d.telugu = try! Telugu.bundled(); return d
}()

final class TeluguTests: XCTestCase {
    /// Types a line the way the app sees it and returns what ends up on screen.
    func type(_ text: String) -> String {
        let s = TypingSession(decoder: telugu, personal: PersonalWords(file: nil))
        var shown = "", time = 0.0
        for c in text + " " {
            time += 0.12
            if c == " " { if let e = s.boundary(" ") { shown.removeLast(e.delete); shown += e.insert } } else { s.key(c, at: time) }
            shown.append(c)
        }
        return String(shown.dropLast())
    }

    func testTeluguIsLeftAlone() {
        for line in ["nenu ippudu vastunna", "adi avvaledu inka", "ekkada unnav ra", "naku teliyadu bro", "sare chuddam", "undi kada",
                     "Nenu ninna cheppanu kada", "em chestunnav", "Mee peru enti", "chala bagundi", "enduku ala chesav", "meeru eppudu vastaru?"] {
            XCTAssertEqual(type(line), line)
        }
    }
    func testAnySpellingOfAWordIsLeftAlone() {
        for w in ["ledu", "ledhu", "leedu", "naku", "naaku", "vastunna", "vasthunna", "chala", "chaala", "ippudu", "ipudu"] {
            XCTAssertNil(telugu.correct(w, previous: nil), w)
        }
    }
    func testEnglishTyposInATeluguLineAreStillFixed() {
        XCTAssertEqual(type("nenu meetign ki vastunna"), "nenu meeting ki vastunna")
        XCTAssertEqual(type("repu offcie ki velthunna"), "repu office ki velthunna")
        XCTAssertEqual(type("naku tomorriw kudaradu"), "naku tomorrow kudaradu")
    }
    func testEnglishIsFixedAsBefore() {
        XCTAssertEqual(type("i wll type on teh keybord"), "I will type on the keyboard")
        XCTAssertEqual(type("becausr it depends om it"), "because it depends on it")
        XCTAssertEqual(type("you nd me"), "you and me")
        XCTAssertFalse(telugu.isTelugu(["the", "meeting", "is", "tomorrow"]))
        XCTAssertTrue(telugu.isTelugu(["meeting", "ki", "vastunna"]))
    }
    func testSpellingsFoldTogether() {
        XCTAssertEqual(Telugu.fold("chesthunnaanu"), Telugu.fold("chestunnanu"))
        XCTAssertEqual(Telugu.fold("Ledhu"), "ledu")
        XCTAssertEqual(Telugu.fold("choodu"), "cudu")
        XCTAssertEqual(Telugu.fold("wadu"), "vadu")
    }
}
