import XCTest
@testable import SmudgeCore

/// Learning as you type, each test with its own decoder because learning changes it.
final class LearningTests: XCTestCase {
    let personal = PersonalWords(file: nil), counts = WordCounts(file: nil)
    lazy var session: TypingSession = {
        let d = Decoder(lexicon: try! Lexicon.bundled()); d.telugu = try! Telugu.bundled()
        return TypingSession(decoder: d, personal: personal, counts: counts, rules: Rules(text: ""))
    }()
    func type(_ keys: String, learns: Bool = true) -> String {
        var text = "", time = 0.0
        for c in keys {
            time += 0.12
            if c == "⌫" { session.backspace(); if !text.isEmpty { text.removeLast() } }
            else if c == " " || c == "\n" { if let e = session.boundary(c, learns: learns) { text.removeLast(e.delete); text += e.insert }; text.append(c) }
            else { session.key(c, at: time); text.append(c) }
        }
        return text
    }

    func testAWordYouUseBecomesOneThatSlipsAreFixedInto() {
        XCTAssertNotEqual(type("ask zorbalx "), "ask zorblax ")
        _ = type("\nzorblax is zorblax and zorblax is up\n")
        XCTAssertTrue(personal.contains("zorblax"))
        XCTAssertEqual(type("ask zorbalx "), "ask zorblax ")
    }
    func testTakingItOffTheListUndoesThat() {
        _ = type("zorblax is zorblax and zorblax is up\n")
        personal.forget("zorblax"); session.adoptWords()
        XCTAssertNotEqual(type("ask zorbalx "), "ask zorblax ")
    }
    func testWordsYouUseMoreWinCloseCalls() {
        XCTAssertEqual(type("alled "), "allied ")
        _ = type("\n" + String(repeating: "it is allowed here\n", count: 60))
        XCTAssertEqual(type("alled "), "allowed ")
    }
    func testASlipPutRightByHandIsNotCounted() {
        for _ in 0..<4 { _ = type("qzxv ⌫⌫⌫⌫⌫hello and\n") }
        XCTAssertNil(counts.counts["qzxv"]); XCTAssertFalse(personal.contains("qzxv"))
        XCTAssertEqual(counts.counts["hello"], 4)
    }
    func testItsOwnFixesAreNotCounted() {
        _ = type("teh keyboard is\n")
        XCTAssertNil(counts.counts["teh"]); XCTAssertNil(counts.counts["the"]); XCTAssertEqual(counts.counts["keyboard"], 1)
    }
    func testNothingIsLearnedInAShell() {
        for _ in 0..<5 { _ = type("sudo\nhunterzq\n", learns: false) }
        XCTAssertFalse(personal.contains("hunterzq")); XCTAssertTrue(counts.counts.isEmpty)
    }
    func testTeluguIsNeverFixedInto() {
        _ = type(String(repeating: "nenu vastunna ra\n", count: 6))
        XCTAssertEqual(type("nenu vastnna "), "nenu vastnna ")
    }
    func testOnlyWordsUsedOftenAreWrittenAndOldOnesFade() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let c = WordCounts(file: file, most: 20)
        for _ in 0..<8 { c.add("project") }; c.add("once"); c.save(now: true)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "project\t8\n")
        for _ in 0..<14 { c.add("newer") }
        XCTAssertLessThan(c.counts["project"]!, 8)
        XCTAssertEqual(WordCounts(file: file).counts, ["project": 8])
    }
    func testWhatYouPutRightByHandIsKeptAndTestedLater() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        func typed(_ keys: String) -> [String] {
            var rules: [String] = []
            let d = Decoder(lexicon: try! Lexicon.bundled())
            session = TypingSession(decoder: d, personal: personal, counts: counts, misses: Misses(file: file), rules: Rules(text: ""))
            session.onLearnedFix = { rules.append("\($0)=\($1)") }
            _ = type(keys); Misses.finishWriting(); return rules
        }
        XCTAssertEqual(typed("the alled ⌫⌫⌫⌫owed it\n"), [])
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "alled\tallowed\t1\n")
        XCTAssertEqual(typed("the alled ⌫⌫⌫⌫owed it\n"), ["alled=allowed"], "counts across restarts")
    }
    func testGoingBackAFewWordsIsNoticedToo() {
        let misses = Misses(file: nil)
        session = TypingSession(decoder: Decoder(lexicon: try! Lexicon.bundled()), personal: personal, counts: counts, misses: misses, rules: Rules(text: ""))
        _ = type("send it form him ⌫⌫⌫⌫⌫⌫⌫⌫rom him \n")
        XCTAssertEqual(misses.pairs, ["form": ["from": 1]])
    }
    func testAWordTakenBackIsListedAsMeaningItself() {
        let misses = Misses(file: nil)
        session = TypingSession(decoder: Decoder(lexicon: try! Lexicon.bundled()), personal: personal, counts: counts, misses: misses, rules: Rules(text: ""))
        _ = type("teh "); _ = session.takeBack()
        XCTAssertEqual(misses.pairs, ["teh": ["teh": 1]])
        _ = type("\nhello ⌫⌫⌫⌫⌫⌫goodbye \n")
        XCTAssertEqual(misses.pairs.count, 1, "a change of mind is not a miss")
    }
}
