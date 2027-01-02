import XCTest
@testable import SmudgeCore

/// Everything that was ever reported wrong, typed the way it was typed. A line here never comes out, so an old mistake can't come
/// back unnoticed. To add one: what was typed, then what should be on the screen. "⌫" is backspace and "⌘" is command-Z.
final class ReportedTests: XCTestCase {
    private func check(_ cases: [(typed: String, want: String)], file: StaticString = #filePath, line: UInt = #line) {
        for c in cases {
            let d = Decoder(lexicon: Self.lexicon); d.telugu = Self.telugu
            XCTAssertEqual(Field(rules: .standard, decoder: d).type(c.typed).text, c.want, "typed [\(c.typed)]", file: file, line: line)
        }
    }
    private static let lexicon = try! Lexicon.bundled(), telugu = try! Telugu.bundled()

    func testSlipsThatWereMissed() {
        check([("how peopl are ", "how people are "), ("onboardin ", "onboarding "), ("ny name ", "my name "), ("this nd that ", "this and that "),
               ("update eveyitng ", "update everything "), ("i kep it ", "I keep it "), ("i kee it ", "I keep it "), ("use thees ", "use these "),
               ("the thouands of ", "the thousands of "), ("my owne ", "my own "), ("noitng ", "nothing "), ("the segregatd ", "the segregated "), ("a noticable ", "a noticeable "), ("happyness ", "happiness "), ("scaleable ", "scalable "),
               ("they aren't' ", "they aren't "), ("WHy is that ", "Why is that ")])
    }
    func testGoodWordsThatWereSpoiled() {
        for line in ["the worktree is ", "smtp and php ", "django with numpy ", "on heroku ", "the mockups ", "the ide where ", "in favor of ", "my skill and ",
                     "misattribution ", "reauthentication ", "toggleable ", "nullable ", "dismissable ", "a subitem ", "upstash ", "ask Priyanka about kubectl ", "npm i ", "pnpm i express "] { check([(line, line)]) }
    }
    func testTeluguThatWasSpoiled() {
        for line in ["nenu ippudu vastunna ", "adi avvaledu inka ", "chala bagundi ", "sare chuddam ", "undi kada ", "Mee peru enti "] { check([(line, line)]) }
        check([("nenu meetign ki vastunna ", "nenu meeting ki vastunna ")])
    }
    func testBackspaceThatAteLettersOrTaughtSlips() {
        check([("becaus ⌫", "because"), ("minima ⌫", "minimal"), ("segregatd ⌫", "segregated"), ("miniaml ⌫⌫⌫⌫mal ", "minimal "),
               ("colsing ⌫⌫⌫⌫⌫⌫⌫losing ", "closing "), ("miniaml ⌫l and miniaml ", "minimal and minimal "), ("see teh ⌘and ", "see teh and ")])
    }
    func testGitCommandsInAPrompt() {
        for line in ["run git push origin main ", "git checkout -b fix/login ", "git rebase -i HEAD~3 ", "git stash pop ", "git cherry-pick a1b2c3 ", "git commit -m ",
                     "git reset --hard ", "git fetch --prune ", "git log --oneline ", "git diff main..dev ", "git bisect start ", "git reflog ", "git submodule update ",
                     "git pull then git push ", "gh pr create ", "git add . && git status "] { check([(line, line)]) }
    }
    func testQuestionMarksAndPaths() {
        check([("what say/\n", "what say?\n"), ("is that right> ", "is that right? "), ("look in src/\n", "look in src/\n"), ("cd project/\n", "cd project/\n")])
    }
}
