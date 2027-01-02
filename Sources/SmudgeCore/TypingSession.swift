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
    private let counts: WordCounts
    private let misses: Misses
    public var rules: Rules
    private var line: [Character] = []
    private var times: [Double] = []
    private var startIsClean = true
    private var undo: (typed: String, shown: String, word: String)?
    /// Called when a slip you have now put right by hand twice becomes a rule.
    public var onLearnedFix: (_ typed: String, _ meant: String) -> Void = { _, _ in }
    private var insisted: Set<String> = []       // taken back once; the second time is for good
    /// The last few words on the line, as they were typed, and how far back you have deleted since each.
    private var recent: [(start: Int, word: String, deletedTo: Int)] = []
    /// The word before the cursor as it now stands. It counts only once you have moved on to the next one, so a slip you are
    /// about to put right, or a fix you are about to take back, teaches nothing.
    private var settling: (start: Int, word: String, unknown: Bool)?
    /// The word just finished, if the next one may still change how it is read: what was typed, what is shown, and the word before.
    private var open: (start: Int, typed: String, shown: String, before: String?)?

    public init(decoder: Decoder, personal: PersonalWords, counts: WordCounts = WordCounts(file: nil), misses: Misses = Misses(file: nil), rules: Rules = .standard) {
        self.decoder = decoder; self.personal = personal; self.counts = counts; self.misses = misses; self.rules = rules
        for (w, n) in counts.counts { decoder.used(w, times: n) }
        adoptWords()
    }

    /// Call after your list may have changed.
    public func adoptWords() { decoder.adopt(from: personal.learned, used: counts.counts) }

    public func key(_ c: Character, at time: Double) {
        undo = nil
        line.append(c); times.append(time)
        if line.count > 600 {            // far more than the previous word is ever needed
            line.removeFirst(300); times.removeFirst(300); startIsClean = false; recent = []; settling = nil; open = nil
        }
    }

    /// The cursor moved, or the field changed. `startIsClean` means nothing touches the cursor on the left.
    public func reset(startIsClean: Bool) {
        line.removeAll(); times.removeAll(); undo = nil; recent = []; settling = nil; open = nil
        self.startIsClean = startIsClean
    }

    /// Call for backspace. It only ever deletes what is on the screen, one character at a time, fix or no fix.
    public func backspace() {
        undo = nil
        if line.isEmpty { startIsClean = false } else { line.removeLast(); times.removeLast() }
        deleted()
    }

    /// Whether the last key put a fix in, so that command-Z can take it back.
    public var canTakeBack: Bool { undo != nil }

    /// Call for command-Z right after a fix. Puts back what was typed and leaves it. The second time, the word is kept for good.
    public func takeBack() -> Edit? {
        guard let u = undo else { return nil }
        undo = nil; settling = nil; open = nil
        line.removeLast(u.shown.count); times.removeLast(u.shown.count)
        append(u.typed)
        if let i = recent.indices.last { recent[i].deletedTo = line.count }
        misses.add(u.word.lowercased(), meant: u.word.lowercased())
        if !insisted.insert(u.word.lowercased()).inserted { personal.learn(u.word) }
        return Self.edit(from: u.shown, to: u.typed)
    }

    private func deleted() {
        if let o = open, line.count <= o.start + o.shown.count { open = nil }
        for i in recent.indices { recent[i].deletedTo = min(recent[i].deletedTo, line.count) }
    }

    public func deleteWord() {
        undo = nil
        defer { deleted() }
        if line.isEmpty { startIsClean = false }
        while line.last?.isWhitespace == true { line.removeLast(); times.removeLast() }
        while let c = line.last, !c.isWhitespace { line.removeLast(); times.removeLast() }
    }

    /// Call when a space or return is pressed, before it reaches the app. A returned edit goes in first.
    /// `keep` leaves the word exactly as typed. `learns` is false where Smudge has no business remembering words, such as a shell.
    public func boundary(_ space: Character, keep: Bool = false, learns: Bool = true) -> Edit? {
        undo = nil; note = nil
        var start = (line.lastIndex(where: \.isWhitespace) ?? -1) + 1
        let chunk = line[start...]
        var fix: Edit?
        let word = keep ? nil : plainWord(chunk)
        if !keep, !chunk.isEmpty, let (word, fixed, shown) = correction(chunk, start: start, endsLine: space.isNewline) {
            let typed = String(chunk)
            let edit = Self.edit(from: typed, to: shown)
            fix = edit; note = "fixed: delete \(edit.delete), add \(edit.insert.count)"
            line.removeSubrange(start...); times.removeSubrange(start...)
            append(shown)
            lastFix = (word, fixed)
            undo = (typed + String(space), shown + String(space), word)
        }
        let back = keep || chunk.isEmpty ? nil : lookBack(from: start, typed: String(chunk), fix: fix)
        if let back { fix = back.edit; start = back.start }
        append(String(space))
        if !chunk.isEmpty {
            if learns, let word { noticeHandFix(word, now: fix == nil ? word : lastFix!.fixed, start: start) }
            recent.removeAll { $0.start >= start }
            if let word { recent.append((start, word, line.count)) }
            if recent.count > 12 { recent.removeFirst() }
            if back != nil { settling = nil }         // the look back was Smudge's guess too
            if let s = settling, s.start < start { settle(s) }
            open = keep || !learns ? nil : openWord(chunk, start: start)
            // A fix is Smudge's guess, not your word: counting it would make the same guess likelier next time.
            settling = learns && fix == nil ? word.map { (start, $0, $0.count > 2 && !$0.contains("'") && !decoder.isKnown($0)) } : nil
        }
        if space.isNewline, let s = settling { settle(s) }
        if space.isNewline { reset(startIsClean: true) }
        return fix
    }

    var lineForTests: String { String(line) }

    // MARK: - Looking back once the next word is known

    /// The finished word, when it stands alone with no punctuation after it and nothing says it must stay.
    private func openWord(_ chunk: ArraySlice<Character>, start: Int) -> (start: Int, typed: String, shown: String, before: String?)? {
        let typed = String(chunk), shown = String(line[start...].dropLast())
        guard typed.allSatisfy({ $0.isASCII && $0.isLetter || $0 == "'" }), !shown.contains(" "), !personal.contains(typed), rules.apply(typed) == nil,
              start > 0 || startIsClean, !isCommandLine else { return nil }
        return (start, typed, shown, previousWord(before: start))
    }

    private var isCommandLine: Bool {
        startIsClean && line.first(where: { !$0.isWhitespace }).map(commandPrefixes.contains) == true
    }

    /// "send it form" and then "the": now it was "from". Changes the word before and joins that to this word's own fix, if it has one.
    private func lookBack(from start: Int, typed: String, fix: Edit?) -> (edit: Edit, start: Int)? {
        guard let o = open, start == o.start + o.shown.count + 1, String(line[o.start..<(start - 1)]) == o.shown else { return nil }
        let now = String(line[start...]), next = now.prefix { $0.isASCII && $0.isLetter || $0 == "'" }
        guard !next.isEmpty, let better = decoder.reconsider(o.typed, shown: o.shown, previous: o.before, next: String(next),
                                                inTelugu: decoder.isTelugu(recentWords(before: o.start))), better != o.shown else { return nil }
        let was = o.shown + " " + typed, new = better + " " + now
        line.removeSubrange(o.start...); times.removeSubrange(o.start...)
        append(new)
        let edit = Self.edit(from: was, to: new)
        note = "looked back: delete \(edit.delete), add \(edit.insert.count)"
        lastFix = (o.shown, better)
        undo = (was + " ", new + " ", o.typed)
        recent.removeAll { $0.start >= o.start }
        recent.append((o.start, o.typed, line.count))
        return (edit, o.start + better.count + 1)
    }

    // MARK: - Learning from what you do

    private func settle(_ s: (start: Int, word: String, unknown: Bool)) {
        let word = s.word.lowercased()
        settling = nil
        if s.unknown { personal.saw(word) }
        let n = counts.add(word)
        if decoder.isKnown(word) { decoder.used(word) } else if n >= WordCounts.enough { adoptWords() }
    }

    private func plainWord(_ chunk: ArraySlice<Character>) -> String? {
        var core = chunk.drop(while: Self.opening.contains)
        while let c = core.last, Self.closing.contains(c) { core.removeLast() }
        return !core.isEmpty && core.allSatisfy { $0.isASCII && $0.isLetter || $0 == "'" } ? String(core) : nil
    }

    /// A word on this line was deleted, at least in part, and typed again. `now` is how it ended up.
    private func noticeHandFix(_ word: String, now: String, start: Int) {
        guard let was = recent.last(where: { $0.start == start }), was.deletedTo < start + was.word.count else { return }
        let (slip, meant) = (was.word.lowercased(), now.lowercased())
        guard slip != word.lowercased(), slip != meant, !meant.contains(" ") else { return }
        let close = decoder.isClose(slip, to: meant)
        if close || personal.contains(slip) { personal.forget(slip); counts.remove(slip); adoptWords() }
        guard close else { return }
        let times = misses.add(slip, meant: meant)
        // A real word may have been meant another time, so only a slip that is no word becomes a rule.
        guard times == 2, was.word == slip, decoder.isSlip(slip, for: meant) else { return }
        rules.add(slip, now)
        onLearnedFix(slip, now)
    }

    // MARK: -

    private static let quotes: Set<Character> = ["\"", "'", "“", "‘", "”", "’"]
    private static let opening: Set<Character> = ["(", "[", "\"", "'", "“", "‘"]
    private static let closing: Set<Character> = [".", ",", "!", "?", ";", ":", ")", "]", "\"", "'", "”", "’", "…"]

    private func correction(_ chunk: ArraySlice<Character>, start: Int, endsLine: Bool) -> (word: String, fixed: String, shown: String)? {
        if isCommandLine { return nil }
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

        if word == "i", let before = line[..<start].split(whereSeparator: \.isWhitespace).last, Self.installers.contains(String(before)) { return nil }

        let gaps = core.indices.map { $0 > core.startIndex ? times[$0] - times[$0 - 1] : 1 }
        let decoded = rules.apply(word) == nil ? decoder.correct(word, previous: previousWord(before: start), gaps: gaps, inTelugu: decoder.isTelugu(recentWords(before: start))) : nil
        let unknown = word.allSatisfy { $0.isASCII && $0.isLetter } && !decoder.isKnown(word)
        guard let fixed = rules.apply(decoded ?? word) ?? decoded else {
            if unknown { note = "left: nothing close enough (\(word.count) letters)" }
            return nil
        }
        guard start > 0 || startIsClean || confirmStart(String(chunk)) else {
            note = "left: can't see how the word starts (\(word.count) letters)"
            return nil
        }
        return (word, fixed, String(head) + fixed + String(chunk[core.endIndex...]))
    }

    /// After these, "i" is short for install: "npm i".
    private static let installers: Set<String> = ["npm", "pnpm", "bun"]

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
