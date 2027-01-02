import Foundation

public struct Tuning {
    public var language = 0.5          // weight of word frequency against finger evidence
    public var omission = 1.9           // letter never hit
    public var omissionOnPath = 1.8     // ...but the finger passed right over it
    public var omissionDouble = 1.1     // second of a double letter
    public var omissionApostrophe = 0.6
    public var extra = 4.7              // stray letter
    public var extraNeighbour = 3.5     // stray letter next to one that was meant
    public var extraRepeat = 1.7
    public var rude = 3.0               // a swear word nobody typed is the worst mistake to make
    public var rollover = 1.0           // discount when the stray key landed within 35 ms
    public var swap = 1.9
    public var firstLetter = 2.5        // like a swipe, the starting key is the most trusted
    public var missedSpace = 3.0
    public var unknownWord = 14.6       // what a word we don't know costs if left as typed
    public var unknownPerMissing = 1.1  // short unknown words are more often abbreviations
    public var unknownPerExtra = 0.8    // long unknown words are rarely meant, and have room for more slips
    public var nameBonus = 5.9          // capitalised unknown words are usually names
    public var midSentenceName = 3.0    // ...even more so inside a sentence
    public var shortWordLimit = 7.0     // most an unknown two-letter word may cost to fix
    public var realWordMargin = 6.5     // evidence needed to override a word that exists
    public var rareFrom = 13.0          // ...less for one this rare or rarer: "kep" exists, but hardly anyone means it
    public var rareEase = 1.5
    public var budgetBase = 1.6         // most slip a word may contain, plus this much per key
    public var budgetPerKey = 1.1
    public var teluguWord = 0.0         // a word on the Telugu list, in a Telugu line
    public var teluguSwitch = 2.0       // ...when nothing before it was Telugu
    public var teluguEveryday = 6.0     // as common as "mee" or "nenu": never touched
    public var teluguLooks = 2.0        // a word that only looks Telugu, in a Telugu line
    public var teluguLooksSwitch = 6.0
    public var lookBackReal = 0.25      // evidence the next word must bring to change a real word: "form the" to "from the"
    public var lookBackFix = 0.0        // ...to change what a slip was first read as
    public init() {}

    nonisolated(unsafe) public static let named: [String: WritableKeyPath<Tuning, Double>] = [
        "language": \.language, "omission": \.omission, "path": \.omissionOnPath, "double": \.omissionDouble,
        "extra": \.extra, "extraN": \.extraNeighbour, "repeat": \.extraRepeat, "swap": \.swap, "first": \.firstLetter,
        "space": \.missedSpace, "unknown": \.unknownWord, "short": \.unknownPerMissing, "long": \.unknownPerExtra,
        "name": \.nameBonus, "real": \.realWordMargin, "rareFrom": \.rareFrom, "rareEase": \.rareEase, "base": \.budgetBase, "per": \.budgetPerKey,
        "teWord": \.teluguWord, "backReal": \.lookBackReal, "backFix": \.lookBackFix, "teDaily": \.teluguEveryday, "teSwitch": \.teluguSwitch, "teLooks": \.teluguLooks, "teLooksSwitch": \.teluguLooksSwitch]
}

/// Reads a typed word as noisy finger positions and finds the word most likely meant.
public final class Decoder {
    public struct Candidate { public let text: String; public let score: Double }

    private(set) var lexicon: Lexicon
    public var tuning = Tuning()
    /// Set to leave Telugu in English letters alone.
    public var telugu: Telugu?

    public init(lexicon: Lexicon) { self.lexicon = lexicon }

    /// Loads a typing profile. Tab-separated lines: `w word count`, `p first second count`, `c cost value`.
    public func personalise(_ profile: Data) {
        var words: [String: Double] = [:], pairs: [(String, String, Double)] = []
        for line in String(decoding: profile, as: UTF8.self).split(separator: "\n") {
            let f = line.split(separator: "\t").map(String.init)
            guard f.count >= 3, let n = Double(f[f.count - 1]), n > 0 else { continue }
            let plain = f[1..<(f.count - 1)].allSatisfy { $0.utf8.allSatisfy { Keyboard.index($0) != nil } }
            switch (f[0], f.count) {
            case ("w", 3) where plain: words[f[1]] = n
            case ("p", 4) where plain: pairs.append((f[1], f[2], n))
            case ("c", 3): if let knob = Tuning.named[f[1]] { tuning[keyPath: knob] = n }
            default: continue
            }
        }
        lexicon.personalise(words: words, pairs: pairs)
    }

    public func used(_ word: String, times: Double = 1) { lexicon.used(word, times: times) }

    /// Words of yours that slips may be fixed into: on your list, used often enough, and long enough not to be hit by accident.
    /// Never Telugu, which has no one right spelling.
    public func adopt(from list: Set<String>, used counts: [String: Double]) {
        let fit = list.filter { $0.count > 3 && (counts[$0] ?? 0) >= WordCounts.enough && telugu?.cost($0) == nil }
        for w in lexicon.adopted where !fit.contains(w) { lexicon.drop(w) }
        for w in fit where lexicon.id(w) == nil { lexicon.adopt(w); lexicon.used(w, times: counts[w] ?? 0) }
    }

    public func isKnown(_ word: String) -> Bool { lexicon.id(word.lowercased()) != nil }

    /// Could `typed` be a slip for `meant`, rather than a change of mind? Real words and Telugu never count as slips.
    func isSlip(_ typed: String, for meant: String) -> Bool {
        let (a, b) = (typed.lowercased(), meant.lowercased())
        return !isKnown(a) && isClose(a, to: b)
    }

    /// Close enough in letters that one may be the other, mistyped. Telugu spellings are never mistakes.
    func isClose(_ typed: String, to meant: String) -> Bool {
        let (a, b) = (typed.lowercased(), meant.lowercased())
        guard a != b, a.count > 1, b.count > 1, telugu?.cost(a) == nil, let cost = channelCost(typed: a, intended: b) else { return false }
        return cost <= tuning.budgetBase + tuning.budgetPerKey * Double(a.count)
    }

    /// Whether the last few words have Telugu among them. Words that are also English say nothing either way.
    public func isTelugu(_ recent: [String]) -> Bool {
        guard let telugu else { return false }
        return recent.suffix(6).contains { $0.count > 2 && !isKnown($0) && (telugu.cost($0) ?? 99) < 11 }
    }

    /// The replacement for `typed`, or nil to leave it exactly as it is.
    /// `gaps[i]` is the time in seconds between key i-1 and key i. `inTelugu`: the words before it are Telugu.
    public func correct(_ typed: String, previous: String?, gaps: [Double]? = nil, inTelugu: Bool = false) -> String? {
        // ";" sits beside the apostrophe: "shouldn;t".
        if typed.contains(";") {
            let meant = typed.replacingOccurrences(of: ";", with: "'")
            return isKnown(meant) ? Self.present(meant) : nil
        }
        if let released = shiftReleased(typed, previous: previous, gaps: gaps, inTelugu: inTelugu) { return released }
        if let single = untripled(typed) { return single }
        guard let shape = Shape(typed) else { return nil }
        let word = typed.lowercased()
        if word.hasSuffix("'s"), lexicon.id(word) == nil {
            let owner = String(typed.dropLast(2))
            if isKnown(owner) { return nil }
            return correct(owner, previous: previous, gaps: gaps.map { Array($0.dropLast(2)) }, inTelugu: inTelugu)
                .flatMap { $0.contains(" ") || $0.contains("'") ? nil : $0 + "'s" }
        }
        if lexicon.id(word) == nil, isBuilt(word) { return nil }
        let before = previous.flatMap { lexicon.id($0.lowercased()) }

        var keep: Double
        if let id = lexicon.id(word) {
            guard word.utf8.count > 2, !(inTelugu && telugu?.cost(word) != nil) else { return nil }
            // A capital makes it a name, and a word from code is rare only in books.
            let rare = shape == .lower && !lexicon.isTech(id) ? max(0, lexicon.cost(id, after: before) - tuning.rareFrom) : 0
            keep = tuning.language * lexicon.cost(id, after: before) - max(0, tuning.realWordMargin - tuning.rareEase * rare)
        } else {
            keep = tuning.unknownWord - tuning.unknownPerMissing * Double(max(0, 5 - word.utf8.count))
                + tuning.unknownPerExtra * Double(max(0, word.utf8.count - 9))
                - (shape == .capitalised ? tuning.nameBonus + (previous == nil ? 0 : tuning.midSentenceName) : 0)
            if let telugu {
                if word.utf8.count > 2 || inTelugu { keep = min(keep, tuning.language * telugu.looks(word) + (inTelugu ? tuning.teluguLooks : tuning.teluguLooksSwitch)) }
                // "kee" in English is far more often "keep" than "ki".
                let short = word.utf8.count == 3 && Telugu.fold(word).utf8.count < 3 && !inTelugu && previous != nil
                if let cost = telugu.cost(word), !short {
                    if cost < tuning.teluguEveryday { return nil }
                    keep = min(keep, tuning.language * cost + (inTelugu ? tuning.teluguWord : tuning.teluguSwitch))
                }
            }
        }
        guard let best = best(for: word, before: before, gaps: gaps,
                              limit: word.utf8.count == 2 ? min(keep, tuning.shortWordLimit) : keep), best.text != word else { return nil }
        return shape == .capitalised ? best.text.prefix(1).uppercased() + best.text.dropFirst() : Self.present(best.text)
    }

    /// "reauthentication" and "misattribution" are no one's slip: a real word with a beginning put in front.
    /// Not "co", "de", "dis" or "inter": those mostly hide slips, such as "comission" and "interresting".
    private func isBuilt(_ word: String) -> Bool {
        Self.beginnings.contains { start, least in
            let rest = word.dropFirst(start.count)
            return word.hasPrefix(start) && rest.count >= least && isCommon(String(rest))
        } || Self.endings.contains { end in
            let stem = String(word.dropLast(end.count))
            return word.hasSuffix(end) && stem.count > 3 && !Self.dropsItsEnd(stem) && isCommon(stem)
        }
    }
    private func isCommon(_ word: String) -> Bool { lexicon.id(word).map { lexicon.cost[Int($0)] < 14 } == true }
    /// "happy" and "debate" change before an ending, "toggle" and "manage" don't.
    private static func dropsItsEnd(_ stem: String) -> Bool {
        let end = Array(stem.suffix(3))
        guard end.last == "e" else { return end.last == "y" }
        return !(end[1] == "g" || end[1] == "c" || end[1] == "l" && !"aeiou".contains(end[0]))
    }
    /// "toggleable", "wantedly". Not plain "ly": "accidently" is a slip, and so are "noticable" and "happyness".
    private static let endings = ["able", "ables", "edly", "ness", "less"]
    private static let beginnings = [("re", 8), ("un", 8), ("pre", 8), ("mis", 8), ("sub", 8), ("non", 6), ("multi", 6), ("auto", 6), ("over", 6), ("under", 6),
                                     ("micro", 6), ("anti", 6)]

    private static let writtenThisWay: Set<String> = ["gcloud", "ngrok", "ghz", "mhz", "khz"]

    /// "WHy" is shift held a moment too long. "PRs" and "IDs" are acronyms and stay.
    private func shiftReleased(_ typed: String, previous: String?, gaps: [Double]?, inTelugu: Bool) -> String? {
        let capitals = typed.prefix { $0.isASCII && $0.isUppercase }.count
        let rest = typed.dropFirst(capitals), word = typed.lowercased()
        guard capitals >= 2, !rest.isEmpty, rest != "s", rest != "'s",
              rest.allSatisfy({ $0.isASCII && $0.isLowercase || $0 == "'" }),
              capitals == 2 || rest.count == 1, !Self.writtenThisWay.contains(word) else { return nil }
        let plain = word.prefix(1).uppercased() + word.dropFirst()
        if isKnown(word) { return plain }
        // Also misspelled ("THsi"), but not a name built on a word ("JChat").
        guard capitals == 2, word.count > 3, let fixed = correct(word, previous: previous, gaps: gaps, inTelugu: inTelugu),
              fixed.lowercased().prefix(2) == word.prefix(2) else { return nil }
        return fixed.prefix(1).uppercased() + fixed.dropFirst()
    }

    /// "sesssion" is a key that repeated. At the end of a word ("yesss") it is emphasis, and is left alone.
    private func untripled(_ typed: String) -> String? {
        let c = Array(typed)
        guard c.count > 4, c.dropFirst().allSatisfy({ $0.isLowercase }) else { return nil }
        for i in 1..<(c.count - 2) where c[i].lowercased() == c[i + 1].lowercased() && c[i - 1].lowercased() == c[i].lowercased() {
            guard c[i + 2] != c[i + 1], i == 1 || c[i - 2] != c[i] else { return nil }
            for drop in [1, 2] {
                let word = String(c[..<i] + c[(i + drop)...])
                if isKnown(word) { return word }
            }
        }
        return nil
    }

    private enum Shape {
        case lower, capitalised
        /// nil for anything that isn't an ordinary word: code, acronyms, "sooooo".
        init?(_ typed: String) {
            let bytes = Array(typed.utf8)
            guard (2...24).contains(bytes.count) else { return nil }
            var run = 1
            for (i, b) in bytes.enumerated() {
                let upper = (65...90).contains(b)
                if upper && i > 0 { return nil }
                guard upper || Keyboard.index(b) != nil else { return nil }
                run = i > 0 && bytes[i - 1] == b ? run + 1 : 1
                if run > 2 { return nil }
            }
            guard bytes[0] != 39, bytes.last != 39 else { return nil }
            self = (65...90).contains(bytes[0]) ? .capitalised : .lower
        }
    }

    private static func present(_ word: String) -> String {
        word.split(separator: " ").map { w in
            w == "i" || w.hasPrefix("i'") ? "I" + w.dropFirst() : String(w)
        }.joined(separator: " ")
    }

    /// Looks again at the word before, now that the next one is known. `typed` is what was hit and `shown` what it was read as.
    /// Only when those two don't go together and another reading does; nil to leave it.
    public func reconsider(_ typed: String, shown: String, previous: String?, next: String, inTelugu: Bool = false) -> String? {
        let word = typed.lowercased(), now = shown.lowercased()
        guard word.utf8.count > 2, let shape = Shape(typed), let after = lexicon.id(next.lowercased()), !now.contains(" "), !inTelugu,
              !isBuilt(word) else { return nil }
        let before = previous.flatMap { lexicon.id($0.lowercased()) }, current = lexicon.id(now)
        // A word that is only Telugu stays. One that is English too ("form") is read as English here.
        if let current { if lexicon.isTech(current) { return nil } } else if telugu?.cost(word) != nil { return nil }
        let asTyped = now == word, together = tuning.language * lexicon.cost(after, after: current)
        var bound: Double
        if let current {
            guard let slip = asTyped ? 0 : channelCost(typed: word, intended: now) else { return nil }
            bound = slip + tuning.language * lexicon.cost(current, after: before) + together - (asTyped ? tuning.lookBackReal : tuning.lookBackFix)
        } else {
            guard shape == .lower else { return nil }
            bound = tuning.unknownWord + together - tuning.lookBackFix
        }
        let least = tuning.language * lexicon.leastCost(of: after)      // the best any word before it could do
        var found: Int32?
        search(word.utf8.compactMap(Keyboard.index), gaps: nil, hasContext: before != nil, limit: { bound - least }) { id, slip in
            guard id != current, self.lexicon.hasPair(id, after), !(asTyped && Self.sameWord(now, self.lexicon.words[Int(id)])) else { return }
            let score = slip + self.tuning.language * (self.lexicon.cost(id, after: before) + self.lexicon.cost(after, after: id))
            if score < bound { bound = score; found = id }
        }
        guard let found else { return nil }
        let text = lexicon.words[Int(found)]
        return shape == .capitalised ? text.prefix(1).uppercased() + text.dropFirst() : Self.present(text)
    }

    /// "skill" and "skills", or "favor" and "favour": a choice of grammar or spelling, which is not Smudge's to make.
    private static func sameWord(_ a: String, _ b: String) -> Bool {
        let (short, long) = a.count < b.count ? (a, b) : (b, a)
        if long.hasPrefix(short), ["s", "es", "d", "ed", "r", "er", "ing", "ly", "n"].contains(String(long.dropFirst(short.count))) { return true }
        if a.count == b.count, a.dropLast() == b.dropLast(), Set([a.last!, b.last!]) == ["s", "d"] { return true }      // "issued", "issues"
        return long.replacingOccurrences(of: "our", with: "or") == short || long.replacingOccurrences(of: "lled", with: "led") == short
            || a.replacingOccurrences(of: "is", with: "iz") == b || b.replacingOccurrences(of: "is", with: "iz") == a
    }

    /// The leading readings of a word and what each cost, for explaining a decision.
    public func explain(_ typed: String, previous: String?, count: Int = 3) -> [(word: String, slips: Double, rarity: Double)] {
        let keys = typed.lowercased().utf8.compactMap(Keyboard.index)
        let before = previous.flatMap { lexicon.id($0.lowercased()) }
        var all: [(word: String, slips: Double, rarity: Double)] = []
        search(keys, gaps: nil, hasContext: before != nil, limit: { 40 }) { id, slip in
            all.append((self.lexicon.words[Int(id)], slip, self.tuning.language * self.lexicon.cost(id, after: before)))
        }
        return Array(all.sorted { $0.slips + $0.rarity < $1.slips + $1.rarity }.prefix(count))
    }

    // MARK: - Search

    private func best(for word: String, before: Int32?, gaps: [Double]?, limit: Double) -> Candidate? {
        let keys = word.utf8.compactMap(Keyboard.index)
        var found: Candidate?
        var bound = limit
        func offer(_ text: @autoclosure () -> String, _ score: Double) {
            if score < bound { bound = score; found = Candidate(text: text(), score: score) }
        }
        search(keys, gaps: gaps, hasContext: before != nil, limit: { bound }) { id, slip in
            if keys.count == 2, !self.plausibleForTwoLetters(word, id, before: before) { return }
            offer(self.lexicon.words[Int(id)], slip + (self.lexicon.isRude(id) ? self.tuning.rude : 0) + self.tuning.language * self.lexicon.cost(id, after: before))
        }
        if lexicon.id(word) == nil { split(word, before: before, offer: { offer($0, $1) }) }
        return found
    }

    /// Two unknown letters are usually an abbreviation. Only reorder them ("ot"), add an apostrophe ("im"),
    /// or move one finger to the next key when the previous word calls for it ("it im" -> "it in").
    private func plausibleForTwoLetters(_ typed: String, _ id: Int32, before: Int32?) -> Bool {
        let meant = lexicon.words[Int(id)].utf8.filter { $0 != 39 }
        let hit = Array(typed.utf8)
        if meant.sorted() == hit.sorted() { return true }
        if meant.count == 3, lexicon.cost[Int(id)] < 4.5 {       // "nd" for "and": only the commonest words
            return meant.indices.contains { i in meant.enumerated().filter { $0.offset != i }.map(\.element) == hit }
        }
        guard meant.count == 2, lexicon.cost[Int(id)] < 6.2 || before.map({ lexicon.hasPair($0, id) }) == true else { return false }
        let moved = zip(meant, hit).filter { $0 != $1 }
        guard moved.count == 1, let a = Keyboard.index(moved[0].0), let b = Keyboard.index(moved[0].1) else { return false }
        return Keyboard.neighbour[a * Keyboard.symbols + b]
    }

    /// "inthe" is "in the" with the space bar missed.
    private func split(_ word: String, before: Int32?, offer: (String, Double) -> Void) {
        guard word.utf8.count >= 4 else { return }
        for cut in 1..<(word.count - 1) {
            let at = word.index(word.startIndex, offsetBy: cut)
            let (a, b) = (String(word[..<at]), String(word[at...]))
            guard let x = lexicon.id(a), let y = lexicon.id(b), lexicon.hasPair(x, y) else { continue }
            offer(a + " " + b, tuning.missedSpace
                  + tuning.language * (lexicon.cost(x, after: before) + lexicon.cost(y, after: x)))
        }
    }

    /// Walks every word in the lexicon that could still beat `limit`, scoring it against the keys hit.
    private func search(_ keys: [Int], gaps: [Double]?, hasContext: Bool, limit: () -> Double, visit: (Int32, Double) -> Void) {
        let costs = Slips(keys, gaps: gaps, tuning: tuning)
        let n = keys.count, width = n + 1, depthLimit = n + 6
        // Two letters have little room, but one missing from the front ("nd") must still fit.
        let most = max(tuning.budgetBase + tuning.budgetPerKey * Double(n), tuning.omission + tuning.firstLetter + 0.1)
        // The previous word can make a word this much likelier than its plain frequency suggests.
        let lift = hasContext ? 6.0 : 0.0
        let language = tuning.language
        withUnsafeTemporaryAllocation(of: Double.self, capacity: width * (depthLimit + 2)) { rows in
        withUnsafeTemporaryAllocation(of: Int.self, capacity: depthLimit + 1) { path in
        lexicon.nodes.withUnsafeBufferPointer { nodes in
            costs.fillFirstRow(rows)
            func descend(_ node: Int, _ depth: Int) {
                var child = nodes[node].firstChild
                while child >= 0 {
                    let c = nodes[Int(child)]
                    let allowed = min(most, limit() - language * max(0, Double(c.cheapest) - lift))
                    if allowed > 0 {
                        path[depth] = Int(c.symbol)
                        let least = costs.advance(rows, path, depth: depth)
                        if c.word >= 0, rows[(depth + 1) * width + n] < most { visit(c.word, rows[(depth + 1) * width + n]) }
                        if depth + 1 < depthLimit, least < allowed { descend(Int(child), depth + 1) }
                    }
                    child = c.nextSibling
                }
            }
            descend(0, 0)
        } } }
    }

    /// Cost of having typed `typed` while meaning `intended`.
    func channelCost(typed: String, intended: String, gaps: [Double]? = nil) -> Double? {
        let keys = typed.utf8.compactMap(Keyboard.index), path = intended.utf8.compactMap(Keyboard.index)
        guard keys.count == typed.utf8.count, path.count == intended.utf8.count, !path.isEmpty else { return nil }
        let costs = Slips(keys, gaps: gaps, tuning: tuning)
        var rows = [Double](repeating: .infinity, count: (keys.count + 1) * (path.count + 1)), letters = path
        rows.withUnsafeMutableBufferPointer { r in letters.withUnsafeMutableBufferPointer { l in
            costs.fillFirstRow(r)
            for d in path.indices { _ = costs.advance(r, l, depth: d) }
        } }
        return rows.last
    }
}

/// One alignment step between the keys that were hit and the letters that were meant.
private struct Slips {
    let keys: [Int], tuning: Tuning
    let extra: [Double]
    let substitution = Keyboard.substitution, onPath = Keyboard.onPath

    init(_ keys: [Int], gaps: [Double]?, tuning t: Tuning) {
        self.keys = keys; tuning = t
        extra = keys.indices.map { i in
            var c = t.extra
            let near = [i - 1, i + 1].filter(keys.indices.contains)
            if near.contains(where: { Keyboard.neighbour[keys[i] * Keyboard.symbols + keys[$0]] }) { c = t.extraNeighbour }
            if i > 0, keys[i - 1] == keys[i] { c = t.extraRepeat }
            if let gaps, gaps.count == keys.count {
                let quickest = min(i > 0 ? gaps[i] : 1, i + 1 < keys.count ? gaps[i + 1] : 1)
                if quickest < 0.035 { c -= t.rollover }
            }
            return i == 0 ? c + t.firstLetter : c
        }
    }

    func fillFirstRow(_ rows: UnsafeMutableBufferPointer<Double>) {
        rows[0] = 0
        for i in keys.indices { rows[i + 1] = rows[i] + extra[i] }
    }

    /// Fills row depth+1 for the letter path[depth]; returns the cheapest way any longer word could continue.
    func advance(_ rows: UnsafeMutableBufferPointer<Double>, _ path: UnsafeMutableBufferPointer<Int>, depth: Int) -> Double {
        let n = keys.count, width = n + 1, S = Keyboard.symbols
        let row = (depth + 1) * width, up = depth * width, up2 = up - width
        let letter = path[depth], last = depth > 0 ? path[depth - 1] : -1
        var least = Double.infinity
        for i in 0...n {
            var miss = tuning.omission
            if letter == Keyboard.apostrophe { miss = tuning.omissionApostrophe }
            else if letter == last { miss = tuning.omissionDouble }
            else if last >= 0, i < n, onPath[(last * S + letter) * S + keys[i]] { miss = tuning.omissionOnPath }
            if depth == 0 { miss += tuning.firstLetter }
            var c = rows[up + i] + miss
            if i > 0 {
                let k = keys[i - 1]
                var sub = substitution[k * S + letter]
                // In a two-letter word the first key is no better aimed than the second: "ny" is "my".
                if depth == 0, sub > 0 { sub += n == 2 ? min(1, tuning.firstLetter) : tuning.firstLetter }
                c = min(c, rows[up + i - 1] + sub, rows[row + i - 1] + extra[i - 1])
                if i > 1, depth > 0, k == last, keys[i - 2] == letter, k != letter {
                    c = min(c, rows[up2 + i - 2] + tuning.swap + (depth == 1 ? tuning.firstLetter / 2 : 0))
                }
                // Swapped around a letter that was skipped: "thi" typed as "it", as in "eveyitng".
                if i > 1, depth > 1, k == path[depth - 2], keys[i - 2] == letter, k != letter {
                    c = min(c, rows[up2 - width + i - 2] + tuning.swap + tuning.omission + (depth == 2 ? tuning.firstLetter / 2 : 0))
                }
            }
            rows[row + i] = c
            least = min(least, c, rows[up + i] + tuning.swap)
            if depth > 0 { least = min(least, rows[up2 + i] + tuning.swap + tuning.omission) }
        }
        return least
    }
}
