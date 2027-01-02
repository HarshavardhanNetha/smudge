import Foundation

/// Words with their -ln probability, a trie over them, and -ln P(next | previous) for common pairs.
public struct Lexicon {
    private(set) var words: [String] = []
    private(set) var cost: [Float] = []
    private var ids: [String: Int32] = [:]
    private var pairs: [UInt64: Float] = [:]
    private var bestInto: [Int32: Float] = [:]       // the lowest pair cost each word has after any other
    private var general: [Float] = []                // cost before anyone's own use is mixed in
    private var uses: [Int32: Double] = [:], allUses = 0.0
    private var techFrom = Int.max                  // words from code are added last
    private var yours: Set<String> = []              // words that are only here because you use them

    /// Trie, stored flat: node 0 is the root.
    struct Node {
        var firstChild: Int32 = -1, nextSibling: Int32 = -1, word: Int32 = -1
        var cheapest: Float = .infinity       // most common word at or below this node
        var symbol: UInt8 = 0
    }
    private(set) var nodes: [Node] = [Node()]

    public static func bundled() throws -> Lexicon {
        var lexicon = Lexicon(words: try resource("lexicon"), pairs: try resource("bigrams"))
        // Words from code are here to be left alone. They are priced as rare, so a slip becomes one only when it is very close:
        // "typerror" is "typeerror", but "mockups" is not "mockito".
        let tech = String(decoding: try resource("tech", "txt"), as: UTF8.self).split(separator: "\n").map(String.init)
        for word in tech { lexicon.add(word, cost: 18) }
        lexicon.techFrom = lexicon.words.count - tech.count
        for word in tech where word.count > 3 && !word.hasSuffix("s") { lexicon.add(word + "s", cost: 19) }
        return lexicon
    }

    static func resource(_ file: String, _ kind: String = "tsv") throws -> Data {
        let name = "Smudge_SmudgeCore.bundle"
        // Inside Smudge.app the data sits in Contents/Resources; during development SwiftPM places it.
        let packaged = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent(name)) }
        let bundle = packaged ?? Bundle.module
        guard let url = bundle.url(forResource: file, withExtension: kind) else { throw CocoaError(.fileNoSuchFile) }
        return try Data(contentsOf: url)
    }

    init(words wordData: Data, pairs pairData: Data) {
        Self.rows(wordData) { f in
            if f.count == 2, let c = Float(f[1]) { add(String(f[0]), cost: c) }
        }
        pairs.reserveCapacity(250_000)
        Self.rows(pairData) { f in
            if f.count == 3, let c = Float(f[2]), let a = ids[String(f[0])], let b = ids[String(f[1])] {
                pairs[Self.key(a, b)] = c
                bestInto[b] = min(bestInto[b] ?? .infinity, c)
            }
        }
    }

    private static func rows(_ data: Data, _ body: ([Substring]) -> Void) {
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            body(line.split(separator: "\t"))
        }
    }

    private static func key(_ a: Int32, _ b: Int32) -> UInt64 { UInt64(UInt32(a)) << 32 | UInt64(UInt32(b)) }

    private mutating func add(_ word: String, cost c: Float) {
        guard ids[word] == nil else { return }
        let id = Int32(words.count)
        words.append(word); cost.append(c); general.append(c); ids[word] = id
        let path = word.utf8.compactMap(Keyboard.index)
        guard path.count == word.utf8.count else { return }
        var node = 0
        for s in path {
            var child = nodes[node].firstChild
            while child >= 0, nodes[Int(child)].symbol != UInt8(s) { child = nodes[Int(child)].nextSibling }
            if child < 0 {
                child = Int32(nodes.count)
                nodes.append(Node(nextSibling: nodes[node].firstChild, symbol: UInt8(s)))
                nodes[node].firstChild = child
            }
            node = Int(child)
            nodes[node].cheapest = min(nodes[node].cheapest, c)
        }
        nodes[node].word = id
    }

    /// Mixes in how often its owner uses each word and word pair. New words become words like any other.
    mutating func personalise(words mine: [String: Double], pairs minePairs: [(String, String, Double)]) {
        let total = mine.values.reduce(0, +)
        guard total > 0 else { return }
        // A long history is scaled down, so that what you type from now on can still shift it.
        let scale = min(1, 50000 / total)
        allUses += total * scale
        for (word, count) in mine {
            if ids[word] == nil { add(word, cost: .infinity) }
            guard let id = ids[word] else { continue }
            uses[id, default: 0] += count * scale
            reprice(id)
        }
        for (a, b, count) in minePairs {
            guard let x = ids[a], let y = ids[b], let uses = mine[a] else { continue }
            let p = count / (uses + 10), key = Self.key(x, y)
            let known = pairs[key].map { exp(-Double($0)) } ?? 0
            pairs[key] = Float(-log(max(0.6 * known + 0.4 * min(p, 1), 1e-9)))
            bestInto[y] = min(bestInto[y] ?? .infinity, pairs[key]!)
        }
    }

    private mutating func reprice(_ id: Int32) {
        let share = 0.4 * min(1, allUses / 5000)          // a small sample says little
        let p = (1 - share) * exp(-Double(general[Int(id)])) + share * uses[id, default: 0] / max(allUses, 1)
        let c = Float(-log(max(p, general[Int(id)].isFinite ? 0 : 4e-6)))
        cost[Int(id)] = c
        var node = 0
        for s in words[Int(id)].utf8.compactMap(Keyboard.index) {
            guard let child = child(of: node, UInt8(s)) else { break }
            node = child; nodes[node].cheapest = min(nodes[node].cheapest, c)
        }
    }

    private func child(of node: Int, _ symbol: UInt8) -> Int? {
        var child = nodes[node].firstChild
        while child >= 0, nodes[Int(child)].symbol != symbol { child = nodes[Int(child)].nextSibling }
        return child >= 0 ? Int(child) : nil
    }

    /// You used this word `times` more.
    mutating func used(_ word: String, times: Double = 1) {
        allUses += times
        guard let id = ids[word] else { return }
        uses[id, default: 0] += times
        reprice(id)
    }

    /// Makes a word of yours one that slips can be fixed into, like any other.
    mutating func adopt(_ word: String) {
        guard ids[word] == nil, word.utf8.allSatisfy({ Keyboard.index($0) != nil }) else { return }
        yours.insert(word)
        add(word, cost: .infinity)
        if let id = ids[word] { reprice(id) }
    }

    /// Takes back `adopt`.
    mutating func drop(_ word: String) {
        guard yours.remove(word) != nil, let id = ids.removeValue(forKey: word) else { return }
        uses[id] = nil
        var node = 0
        for s in word.utf8.compactMap(Keyboard.index) { guard let c = child(of: node, UInt8(s)) else { return }; node = c }
        nodes[node].word = -1
    }

    var adopted: Set<String> { yours }

    /// No word before `word` makes it cheaper than this.
    func leastCost(of word: Int32) -> Double {
        let alone = Double(cost[Int(word)])
        return bestInto[word].map { -log(0.7 * exp(-Double($0)) + 0.3 * exp(-alone)) } ?? alone
    }

    func isRude(_ id: Int32) -> Bool { Self.rude.contains { words[Int(id)].hasPrefix($0) } }
    private static let rude = ["fuck", "shit", "bitch", "cunt", "nigg", "fag", "whore", "slut", "porn", "rape", "rapi", "dick", "cock", "puss", "penis", "vagina",
                               "sex", "asshole", "bastard", "tits", "heroin", "cocaine", "cum", "anal", "nude", "boob", "dildo", "orgasm"]

    /// Words from code: the tech list, and the ones added by hand in build-lexicon.py, which all share one price.
    func isTech(_ id: Int32) -> Bool { Int(id) >= techFrom || abs(general[Int(id)] - 12.47) < 0.015 }

    func id(_ word: String) -> Int32? { ids[word] }

    /// -ln P(word | previous), mixing the pair statistic with the plain word frequency.
    func cost(_ word: Int32, after previous: Int32?) -> Double {
        let alone = Double(cost[Int(word)])
        guard let previous else { return alone }
        var pair = pairs[Self.key(previous, word)].map(Double.init)
        // The pair data has no contractions: "I'm" follows whatever "I" follows.
        if pair == nil, words[Int(word)].hasPrefix("i'"), let i = ids["i"] {
            pair = Double(pairs[Self.key(previous, i)] ?? cost[Int(i)] + 2) + alone - Double(cost[Int(i)])
            return pair!
        }
        guard let pair else { return alone }
        return -log(0.7 * exp(-pair) + 0.3 * exp(-alone))
    }

    func hasPair(_ a: Int32, _ b: Int32) -> Bool { pairs[Self.key(a, b)] != nil }
}
