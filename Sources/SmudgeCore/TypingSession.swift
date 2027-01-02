import Foundation

/// What to do to the text left of the cursor: delete this many characters, then type this.
public struct Edit: Equatable {
    public let delete: Int
    public let insert: String
}

/// Follows the text being typed since the last time the cursor moved, and decides what to fix as each word ends.
public final class TypingSession {
    /// Asked when a word began right after the cursor jumped somewhere: is it really a whole word there?
    public var confirmStart: (String) -> Bool = { _ in false }
    /// Lines starting with one of these are commands and are left alone.
    public var commandPrefixes: Set<Character> = []
    public private(set) var lastFix: (typed: String, fixed: String)?

    /// Why the last unknown word was fixed or left, for the log. Never says which word.
    public private(set) var note: String?

    private let decoder: Decoder
    private let personal: PersonalWords
    public var rules: Rules
    private var line: [Character] = []
    private var times: [Double] = []
    private var startIsClean = true
    private var undo: (typed: String, shown: String, word: String)?
    /// Called when a slip you have now put right by hand twice becomes a rule.
    public var onLearnedFix: (_ typed: String, _ meant: String) -> Void = { _, _ in }
    private var undone: String?                  // brought back by the last key; a space now means you want it that way
    private var insisted: Set<String> = []       // kept that way once; the second time is for good
    /// The word just finished, as it was typed, and how far back you have deleted since.
    private var last: (start: Int, word: String, deletedTo: Int)?
    private var handFixes: [String: Int] = [:]   // in memory only, until the second time

    public init(decoder: Decoder, personal: PersonalWords, rules: Rules = .standard) {
        self.decoder = decoder; self.personal = personal; self.rules = rules
    }

    public func key(_ c: Character, at time: Double) {
        undo = nil
        undone = nil
        line.append(c); times.append(time)
        if line.count > 600 {            // far more than the previous word is ever needed
            line.removeFirst(300); times.removeFirst(300); startIsClean = false; last = nil
        }
    }

    /// The cursor moved, or the field changed. `startIsClean` means nothing touches the cursor on the left.
    public func reset(startIsClean: Bool) {
        line.removeAll(); times.removeAll(); undo = nil; undone = nil; last = nil
        self.startIsClean = startIsClean
    }

    /// Call for backspace. A returned edit replaces the backspace. Right after a fix it puts back what was typed and deletes
    /// the space, as if nothing had been fixed: whoever saw their own slip and is deleting back to it must not end up one key off.
    public func backspace() -> Edit? {
        undone = nil
        defer { deleted() }
        if let u = undo {
            undo = nil
            line.removeLast(u.shown.count); times.removeLast(u.shown.count)
            append(u.typed)
            undone = u.word
            return Self.edit(from: u.shown, to: u.typed)
        }
        if line.isEmpty { startIsClean = false } else { line.removeLast(); times.removeLast() }
        return nil
    }

    private func deleted() { if let l = last { last!.deletedTo = min(l.deletedTo, line.count) } }

    public func deleteWord() {
        undo = nil; undone = nil
        defer { deleted() }
        if line.isEmpty { startIsClean = false }
        while line.last?.isWhitespace == true { line.removeLast(); times.removeLast() }
        while let c = line.last, !c.isWhitespace { line.removeLast(); times.removeLast() }
    }

    /// Call when a space or return is pressed, before it reaches the app. A returned edit goes in first.
    /// `keep` leaves the word exactly as typed.
    public func boundary(_ space: Character, keep: Bool = false) -> Edit? {
        undo = nil; note = nil
        let insists = undone != nil               // backspace, then space: "no, I meant that"
        if let word = undone, !insisted.insert(word.lowercased()).inserted { personal.learn(word) }
        undone = nil
        let start = (line.lastIndex(where: \.isWhitespace) ?? -1) + 1
        let chunk = line[start...]
        var fix: Edit?
        let keep = keep || insists
        let word = keep ? nil : plainWord(chunk)
        if let word { noticeHandFix(word, start: start) }
        if !keep, !chunk.isEmpty, let (word, fixed, shown) = correction(chunk, start: start, endsLine: space.isNewline) {
            let typed = String(chunk)
            let edit = Self.edit(from: typed, to: shown)
            fix = edit; note = "fixed: delete \(edit.delete), add \(edit.insert.count)"
            line.removeSubrange(start...); times.removeSubrange(start...)
            append(shown)
            lastFix = (word, fixed)
            undo = (typed, shown + String(space), word)
        }
        append(String(space))
        if !chunk.isEmpty { last = word.map { (start, $0, line.count) } }
        if space.isNewline { reset(startIsClean: true) }
        return fix
    }

    // MARK: - Learning from what you do

    private func plainWord(_ chunk: ArraySlice<Character>) -> String? {
        var core = chunk.drop(while: Self.opening.contains)
        while let c = core.last, Self.closing.contains(c) { core.removeLast() }
        return !core.isEmpty && core.allSatisfy { $0.isASCII && $0.isLetter || $0 == "'" } ? String(core) : nil
    }

    /// The word just finished was deleted, at least in part, and typed again.
    private func noticeHandFix(_ word: String, start: Int) {
        guard let was = last, was.start == start, was.deletedTo < start + was.word.count else { return }
        if decoder.isSlip(was.word, for: word) || personal.contains(was.word) && was.word.lowercased() != word.lowercased() {
            personal.forget(was.word)
            guard was.word == was.word.lowercased(), decoder.isSlip(was.word, for: word) else { return }
            let pair = was.word + "=" + word
            handFixes[pair, default: 0] += 1
            guard handFixes[pair]! >= 2 else { return }
            handFixes[pair] = nil
            rules.add(was.word, word)
            onLearnedFix(was.word, word)
        }
    }

    // MARK: -

    private static let quotes: Set<Character> = ["\"", "'", "“", "‘", "”", "’"]
    private static let opening: Set<Character> = ["(", "[", "\"", "'", "“", "‘"]
    private static let closing: Set<Character> = [".", ",", "!", "?", ";", ":", ")", "]", "\"", "'", "”", "’", "…"]

    private func correction(_ chunk: ArraySlice<Character>, start: Int, endsLine: Bool) -> (word: String, fixed: String, shown: String)? {
        if startIsClean, let first = line.first(where: { !$0.isWhitespace }), commandPrefixes.contains(first) { return nil }
        if let mark = questionMark(chunk, start: start, endsLine: endsLine) { return mark }
        let head = chunk.prefix(while: Self.opening.contains)
        var core = chunk.dropFirst(head.count)
        while let c = core.last, Self.closing.contains(c) { core.removeLast() }
        guard !core.isEmpty else { return nil }
        if head.contains(where: Self.quotes.contains), chunk[core.endIndex...].contains(where: Self.quotes.contains) { return nil }
        let word = String(core)
        // "aren't'": the apostrophe key hit once more at the end. "admins'" and closing quotes are real.
        let tail = chunk[core.endIndex...], quoted = line[..<start].contains(where: Self.quotes.contains) || !head.isEmpty
        if tail.first == "'", word.dropFirst().contains("'"), decoder.isKnown(word), !quoted {
            return (word + "'", word, word + String(tail.dropFirst()))
        }
        guard !personal.contains(word), !(word.hasSuffix("'s") && personal.contains(String(word.dropLast(2)))) else { return nil }

        let gaps = core.indices.map { $0 > core.startIndex ? times[$0] - times[$0 - 1] : 1 }
        let decoded = rules.apply(word) == nil ? decoder.correct(word, previous: previousWord(before: start), gaps: gaps, inTelugu: decoder.isTelugu(recentWords(before: start))) : nil
        let unknown = word.allSatisfy { $0.isASCII && $0.isLetter } && !decoder.isKnown(word)
        guard let fixed = rules.apply(decoded ?? word) ?? decoded else {
            if unknown { note = "left: nothing close enough (\(word.count) letters)" }
            if word.count > 2, word.allSatisfy({ $0.isASCII && $0.isLetter }), !decoder.isKnown(word) { personal.saw(word) }
            return nil
        }
        guard start > 0 || startIsClean || confirmStart(String(chunk)) else {
            note = "left: can't see how the word starts (\(word.count) letters)"
            return nil
        }
        return (word, fixed, String(head) + fixed + String(chunk[core.endIndex...]))
    }

    private static let folders: Set<String> = ["src", "lib", "libs", "docs", "doc", "apps", "app", "dist", "build", "bin", "etc", "tmp",
        "var", "usr", "test", "tests", "scripts", "assets", "public", "packages", "components", "pages", "utils", "config", "api"]
    private static let folderCommands: Set<String> = ["cd", "ls", "mkdir", "rm", "cp", "mv", "open", "cat", "in", "into", "under", "folder", "directory"]

    /// "/" is "?" without shift and ">" is the key beside it: "what say/" means "what say?".
    /// A "/" counts only at the end of the line, where a folder name is rare.
    private func questionMark(_ chunk: ArraySlice<Character>, start: Int, endsLine: Bool) -> (word: String, fixed: String, shown: String)? {
        guard let last = chunk.last, last == ">" || (last == "/" && endsLine), start > 0, !line[..<start].contains("<") else { return nil }
        let body = chunk.dropLast(), typed = String(chunk), word = body.drop(while: Self.opening.contains)
        guard !word.isEmpty, word.allSatisfy({ $0.isASCII && $0.isLetter || $0 == "'" || $0 == ";" }), !personal.contains(typed) else { return nil }
        if last == "/" {
            let before = line[..<start].split(whereSeparator: \.isWhitespace).last.map { String($0).lowercased() } ?? ""
            if before.isEmpty || Self.folders.contains(String(word).lowercased()) || Self.folderCommands.contains(before) { return nil }
        }
        let inner = correction(body, start: start, endsLine: false)?.shown ?? String(body)
        return (typed, inner + "?", inner + "?")
    }

    /// The word before, unless a sentence ended in between.
    private func previousWord(before start: Int) -> String? {
        guard let end = line[..<start].lastIndex(where: { !$0.isWhitespace }) else { return nil }
        let from = (line[...end].lastIndex(where: \.isWhitespace) ?? -1) + 1
        let word = line[from...end]
        if let last = word.last, ".!?:".contains(last) { return nil }
        return String(word.drop(while: Self.opening.contains)).trimmingCharacters(in: CharacterSet(charactersIn: ",;)]\"'”’"))
    }

    /// The last few words on the line, whatever punctuation lies between them.
    private func recentWords(before start: Int) -> [String] {
        line[..<start].suffix(120).split(whereSeparator: { !($0.isLetter || $0 == "'") }).suffix(6).map { String($0) }
    }

    private func append(_ s: String) {
        for c in s { line.append(c); times.append((times.last ?? 0) + 1) }
    }

    /// Only retype from the first letter that differs.
    private static func edit(from old: String, to new: String) -> Edit {
        let same = zip(old, new).prefix { $0 == $1 }.count
        return Edit(delete: old.count - same, insert: String(new.dropFirst(same)))
    }
}
