import XCTest
@testable import SmudgeCore

let sharedDecoder = Decoder(lexicon: try! Lexicon.bundled())

final class DecoderTests: XCTestCase {
    func fix(_ typed: String, after previous: String? = nil) -> String {
        sharedDecoder.correct(typed, previous: previous) ?? typed
    }

    func testNeighbouringKeyIsReadAsTheIntendedKey() {
        XCTAssertEqual(fix("hrllo"), "hello")
        XCTAssertEqual(fix("becausr"), "because")
    }
    func testMissedLetterIsFilledIn() {
        XCTAssertEqual(fix("wll"), "will")
        XCTAssertEqual(fix("keybord"), "keyboard")
    }
    func testSwappedLettersAreReordered() {
        XCTAssertEqual(fix("teh"), "the")
        XCTAssertEqual(fix("waht"), "what")
    }
    func testBrushedExtraKeyIsDropped() {
        XCTAssertEqual(fix("keyboiard"), "keyboard")
    }
    func testAVeryRareWordGivesWayToACommonOneBesideIt() {
        for (typed, want) in [("kep", "keep"), ("thees", "these"), ("kee", "keep"), ("thouands", "thousands")] { XCTAssertEqual(fix(typed, after: "i"), want) }
        for w in ["quay", "jeep", "goin"] { XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w) }
        XCTAssertNil(sharedDecoder.correct("Kep", previous: "ask"))
    }
    func testLongWordsHaveRoomForMoreSlips() {
        XCTAssertEqual(fix("discritbution"), "distribution")
        XCTAssertEqual(fix("orientatation"), "orientation")
    }
    func testAWordWithABeginningPutInFrontIsLeftAlone() {
        for w in ["misattribution", "reauthentication", "reauthenticate", "preprocessing", "unassigned", "multitenant", "autoscaling"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: nil), w)
        }
        for (slip, want) in [("comission", "commission"), ("interresting", "interesting"), ("recommand", "recommend")] { XCTAssertEqual(fix(slip), want) }
    }
    func testNothingTurnsIntoASwearWordByAccident() {
        for w in ["heroku", "shipt", "tts", "bsdtar", "sexton", "analyis", "cucmber"] {
            let became = fix(w)
            XCTAssertFalse(["heroin", "shit", "tits", "bastard", "sex", "anal", "cum"].contains(became), "\(w) -> \(became)")
        }
    }
    func testTechWordsAreLeftAlone() {
        for w in ["smtp", "php", "django", "numpy", "heroku", "awk", "grep", "chmod", "ansible", "vite", "mutex", "idx", "kwargs", "cors", "graphql",
                  "mockups", "favicons", "webhooks", "subdomain", "lgtm"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w)
        }
    }
    func testSlipsInTechWordsAreFixedOnlyWhenVeryClose() {
        XCTAssertEqual(fix("ngnix"), "nginx"); XCTAssertEqual(fix("djnago"), "django"); XCTAssertEqual(fix("smpt"), "smtp")
        for (typed, not) in [("sunsetting", "substring"), ("axdom", "addon")] { XCTAssertNotEqual(fix(typed), not) }
    }
    func testEverydaySlipsStillWinOverTechWords() {
        XCTAssertEqual(fix("aks"), "ask"); XCTAssertEqual(fix("teh"), "the"); XCTAssertEqual(fix("adn"), "and")
    }
    func testSwappedAroundASkippedLetter() {
        XCTAssertEqual(fix("eveyitng"), "everything")
        XCTAssertEqual(fix("noitng"), "nothing")
    }
    func testSeveralSlipsInOneWord() {
        XCTAssertEqual(fix("tomorriw"), "tomorrow")
        XCTAssertEqual(fix("definitly"), "definitely")
        XCTAssertEqual(fix("probablu"), "probably")
        XCTAssertEqual(fix("keynoasrd"), "keyboard")
    }
    func testMissedApostrophe() {
        XCTAssertEqual(fix("dont"), "don't")
        XCTAssertEqual(fix("didnt"), "didn't")
    }
    func testMissedSpaceSplitsTwoWords() {
        XCTAssertEqual(fix("inthe"), "in the")
        XCTAssertEqual(fix("thankyou"), "thank you")
    }
    func testRealWordsAreLeftAlone() {
        for w in ["hello", "form", "from", "quay", "were", "well", "its", "i", "accd", "github", "lol", "pls"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: nil), w)
        }
    }
    func testNamesAndUnknownWordsAreLeftAlone() {
        for w in ["Priyanka", "Jai", "Raghavendra", "Anirudh", "kubectl", "Stigmer"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: nil), w)
        }
        for w in ["Buren", "Petya", "Marya"] {   // capitalised inside a sentence
            XCTAssertNil(sharedDecoder.correct(w, previous: "with"), w)
        }
    }
    func testPossessivesAreLeftAloneWhenTheOwnerIsAWordOrAName() {
        for w in ["father's", "woman's", "Priyanka's", "Anirudh's"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w)
        }
    }
    func testSlipInsideAPossessiveIsFixed() {
        XCTAssertEqual(fix("fathrr's", after: "my"), "father's")
    }
    func testShortAbbreviationsAreLeftAlone() {
        for w in ["pp", "cf", "tt", "jd"] { XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w) }
    }
    func testBritishAndAmericanSpellingsAreBothWords() {
        for w in ["favoring", "favouring", "totaled", "maneuvers", "color", "colour",
                  "analyze", "analyse", "artifact", "artifacts", "enrollment", "sanitization", "organized"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: nil), w)
        }
    }
    func testTwoSwappedLettersAreStillFixed() {
        XCTAssertEqual(fix("ot", after: "want"), "to")
        XCTAssertEqual(fix("im"), "I'm")
    }
    func testFirstLetterIsTrustedOverACommonerWord() {
        // "called" is far commoner, but it would mean the very first key was missed.
        XCTAssertEqual(fix("alled").first, "a")
    }
    func testTwoLetterSlipIsFixedWhenThePreviousWordCallsForIt() {
        XCTAssertEqual(fix("im", after: "it"), "in")
        XCTAssertEqual(fix("om", after: "depends"), "on")
    }
    func testMissedApostropheAfterOrdinaryWords() {
        for before in ["because", "think", "but", "and"] { XCTAssertEqual(fix("im", after: before), "I'm", before) }
    }
    func testSemicolonHitInsteadOfApostrophe() {
        XCTAssertEqual(fix("shouldn;t"), "shouldn't")
        XCTAssertEqual(fix("i;m"), "I'm")
        XCTAssertNil(sharedDecoder.correct("a;b", previous: nil))
    }
    func testMoreMissedApostrophes() {
        for (typed, want) in ["heres": "here's", "theres": "there's", "hows": "how's", "wheres": "where's"] {
            XCTAssertEqual(fix(typed), want)
        }
    }
    func testLongWordsMayHaveMoreSlips() {
        XCTAssertEqual(fix("autocreccetion"), "autocorrection")
        XCTAssertEqual(fix("imporve"), "improve")
        XCTAssertEqual(fix("onbserinvg", after: "been"), "observing")
        XCTAssertEqual(fix("capiral"), "capital")
    }
    func testEverydaySoftwareWordsAreKnown() {
        for w in ["worktree", "notif", "natively", "namespace", "readonly", "roadmap", "eval", "cpu", "usb", "chatbot", "wtf"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w)
        }
    }
    func testLetterTripledInsideAWordIsATypo() {
        for (typed, want) in ["sesssion": "session", "runnning": "running", "acccess": "access", "Neeed": "Need"] {
            XCTAssertEqual(fix(typed), want)
        }
        for w in ["sooo", "yesss", "nooo", "hmmm", "sooooo"] { XCTAssertNil(sharedDecoder.correct(w, previous: nil), w) }
    }
    func testShiftHeldTooLong() {
        for (typed, want) in ["WHy": "Why", "ANd": "And", "RIght": "Right", "THe": "The", "WHAt": "What", "DOn't": "Don't", "THsi": "This", "HEllo": "Hello"] {
            XCTAssertEqual(fix(typed), want)
        }
    }
    func testAcronymsWithAnEndingAreLeftAlone() {
        for w in ["IDs", "PRs", "PR's", "GCloud", "NGrok", "JChat", "JNote", "AIish", "HROps", "VMs", "APIs", "URLs", "TVs", "GHz", "PhD", "MCPs", "LLMs", "WHY", "VSCode", "macOS"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w)
        }
    }
    func testMissingLastLetter() {
        for (typed, want) in ["peopl": "people", "onboardin": "onboarding", "righ": "right", "thei": "their"] {
            XCTAssertEqual(fix(typed), want)
        }
    }
    func testVeryCommonShortWordMissingALetter() {
        XCTAssertEqual(fix("nd", after: "access"), "and")
        for w in ["fr", "hr", "md", "bg", "px"] { XCTAssertNil(sharedDecoder.correct(w, previous: "the"), w) }
    }
    func testTwoLetterWordWithTheFirstKeyOff() {
        XCTAssertEqual(fix("ny", after: "recreate"), "my")
        XCTAssertEqual(fix("nd", after: "access"), "and")
    }
    func testCodeLikeTokensAreLeftAlone() {
        for w in ["fooBar", "foo_bar", "v2", "a/b", "user@x", "TEH", "--hlep", "sooooo"] {
            XCTAssertNil(sharedDecoder.correct(w, previous: nil), w)
        }
    }
    func testCapitalLetterIsKept() {
        XCTAssertEqual(fix("Teh"), "The")
        XCTAssertEqual(fix("Dont"), "Don't")
    }
    func testPreviousWordBreaksTies() {
        XCTAssertEqual(fix("yiu", after: "thank"), "you")
        XCTAssertEqual(fix("mornibg", after: "good"), "morning")
    }
    func testFastKeyRolloverMakesAnExtraKeyLikelier() {
        let slow = sharedDecoder.channelCost(typed: "thge", intended: "the", gaps: [1, 0.15, 0.15, 0.15])!
        let brushed = sharedDecoder.channelCost(typed: "thge", intended: "the", gaps: [1, 0.15, 0.015, 0.15])!
        XCTAssertLessThan(brushed, slow)
    }
    func testDecodingIsFastEnoughToSitInTheKeystrokePath() {
        let words = ["becausr", "keynoasrd", "probablu", "teh", "internationalizatoin", "wll", "xqzptk"]
        let start = Date()
        for _ in 0..<20 { for w in words { _ = sharedDecoder.correct(w, previous: "the") } }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 140, 0.015)
    }
}
