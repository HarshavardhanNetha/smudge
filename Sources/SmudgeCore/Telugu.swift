import Foundation

/// Telugu typed in English letters ("nenu ippudu vastunna"). It has no one right spelling and its words take many endings,
/// so this never fixes a word into Telugu. It only says how likely a word is to be Telugu, so that it can be left alone.
public struct Telugu {
    private var cost: [String: Double] = [:]         // folded spelling: -ln P(word)
    private var letters: [Float]                     // -ln P(c | a, b) for letters in Telugu words
    private static let end = 0, symbols = 27

    public static func bundled() throws -> Telugu { Telugu(try Lexicon.resource("telugu")) }

    public init(_ data: Data) {
        let S = Self.symbols
        var three = [Double](repeating: 0, count: S * S * S), two = [Double](repeating: 0, count: S * S), one = [Double](repeating: 0, count: S)
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let f = line.split(separator: "\t")
            guard f.count == 2, let c = Double(f[1]) else { continue }
            cost[String(f[0])] = c
            var a = Self.end, b = Self.end
            for x in Self.indices(f[0]) + [Self.end] {
                three[(a * S + b) * S + x] += 1; two[b * S + x] += 1; one[x] += 1
                (a, b) = (b, x)
            }
        }
        func share(_ t: [Double], _ row: Int, _ x: Int) -> Double {
            let all = t[(row * S)..<(row * S + S)].reduce(0, +)
            return all > 0 ? t[row * S + x] / all : 0
        }
        let singles = (0..<S).map { share(one, 0, $0) }
        let doubles = (0..<(S * S)).map { share(two, $0 / S, $0 % S) }
        letters = [Float](repeating: 0, count: S * S * S)
        for row in 0..<(S * S) {
            let all = three[(row * S)..<(row * S + S)].reduce(0, +)
            for x in 0..<S {
                let p = (all > 0 ? 0.75 * three[row * S + x] / all : 0) + 0.2 * doubles[(row % S) * S + x] + 0.04 * singles[x] + 0.0004
                letters[row * S + x] = Float(-log(p))
            }
        }
    }

    private static func indices(_ s: some StringProtocol) -> [Int] { s.utf8.map { (97...122).contains($0) ? Int($0) - 96 : end } }

    /// One form for the many ways of spelling a word: "naaku" and "naku", "ledhu" and "ledu", "chestunna" and "chesthunna".
    /// scripts/build-telugu.py folds the same way.
    static func fold(_ word: String) -> String {
        var c = word.lowercased().utf8.map { $0 == 119 ? 118 : $0 == 122 ? 106 : $0 }    // w is v, z is j
        func isVowel(_ b: UInt8) -> Bool { b == 97 || b == 101 || b == 105 || b == 111 || b == 117 }
        var out: [UInt8] = []
        var i = 0
        while i < c.count {                                                               // long vowels
            var j = i + 1
            while j < c.count, c[j] == c[i] { j += 1 }
            if isVowel(c[i]), j - i > 1 { out.append(c[i] == 101 ? 105 : c[i] == 111 ? 117 : c[i]) } else { out += c[i..<j] }
            i = j
        }
        c = out; out = []
        for (i, b) in c.enumerated() {                                                    // breathy consonants, and "sh"
            if b == 104, i > 0, "tdbgkpcjs".utf8.contains(c[i - 1]) { continue }
            if let last = out.last, last == b, !isVowel(b) { continue }
            out.append(b)
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// -ln P(word) in Telugu, or nil for a word that isn't on the list.
    func cost(_ word: String) -> Double? { cost[Self.fold(word)] }

    /// The same for any word, judged by its letters alone. Covers endings the list has never seen.
    func looks(_ word: String) -> Double {
        var a = Self.end, b = Self.end, sum: Float = 0
        for x in Self.indices(Self.fold(word)) + [Self.end] {
            sum += letters[(a * Self.symbols + b) * Self.symbols + x]; (a, b) = (b, x)
        }
        return Double(sum)
    }
}
