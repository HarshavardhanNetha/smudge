import XCTest
@testable import SmudgeCore

final class ProfileTests: XCTestCase {
    func decoder(_ profile: String) -> Decoder {
        let d = Decoder(lexicon: try! Lexicon.bundled())
        d.personalise(Data(profile.utf8))
        return d
    }
    func testYourWordsAreKnownAndTyposAreFixedIntoThem() {
        let d = decoder("w\tzorblax\t40\nw\tthe\t900\n")
        XCTAssertNil(d.correct("zorblax", previous: "the"))
        XCTAssertEqual(d.correct("zroblax", previous: "the"), "zorblax")
    }
    func testWordsYouUseALotWinCloseCalls() {
        XCTAssertEqual(sharedDecoder.correct("alled", previous: nil), "allied")
        XCTAssertEqual(decoder("w\tallowed\t60\nw\tthe\t900\n").correct("alled", previous: nil), "allowed")
    }
    func testAWordYouUseIsFoundThroughManySlips() {
        XCTAssertEqual(decoder("w\taltogether\t20\nw\tthe\t9000\n").correct("alotogerhte", previous: nil), "altogether")
    }
    func testYourWordPairsCount() {
        let words = "w\tzorblax\t40\nw\tbat\t50\nw\tbet\t50\nw\tthe\t900\n"
        XCTAssertEqual(decoder(words).correct("bst", previous: "zorblax"), "bat")
        XCTAssertEqual(decoder(words + "p\tzorblax\tbet\t30\n").correct("bst", previous: "zorblax"), "bet")
    }
    func testCostsCanBeSetAndRubbishIsIgnored() {
        let d = decoder("c\tswap\t1.25\nc\tnonsense\t3\nc\textra\tabc\n???\nw\tbad word!\t4\n")
        XCTAssertEqual(d.tuning.swap, 1.25)
        XCTAssertEqual(d.tuning.extra, Tuning().extra)
        XCTAssertEqual(d.correct("teh", previous: nil), "the")
    }
}
