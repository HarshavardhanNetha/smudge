/// Where the keys sit on a physical QWERTY board, in key widths, and what each kind of slip costs.
/// Costs are negative log likelihoods: 0 is a clean hit, higher is a less likely slip.
enum Keyboard {
    static let symbols = 27                       // a-z, then apostrophe
    static let apostrophe = 26

    static func index(_ byte: UInt8) -> Int? {
        switch byte {
        case 97...122: return Int(byte) - 97
        case 39: return apostrophe
        default: return nil
        }
    }

    static let position: [(x: Double, y: Double)] = {
        var p = [(x: Double, y: Double)](repeating: (0, 0), count: symbols)
        for (row, (keys, offset)) in [("qwertyuiop", 0.0), ("asdfghjkl", 0.25), ("zxcvbnm", 0.75)].enumerated() {
            for (i, c) in keys.utf8.enumerated() { p[Int(c) - 97] = (Double(i) + offset, Double(row)) }
        }
        p[apostrophe] = (10.25, 1)
        return p
    }()

    static func distance(_ a: Int, _ b: Int) -> Double {
        let dx = position[a].x - position[b].x, dy = position[a].y - position[b].y
        return (dx * dx + dy * dy).squareRoot()
    }

    static let neighbour: [Bool] = table { distance($0, $1) < 1.3 && $0 != $1 }

    /// typed key, intended key
    static let substitution: [Double] = {
        let vowels = Set("aeiou".utf8.map { Int($0) - 97 })
        return table { t, i in
            if t == i { return 0 }
            let d = distance(t, i)
            let slip = min(6.5, 1.6 + 1.1 * d * d)
            return vowels.contains(t) && vowels.contains(i) ? min(slip, 3.6) : slip
        }
    }()

    /// Swipe rule: `mid` lies close to the straight path from `a` to `b`, so gliding past it is an easy miss.
    static let onPath: [Bool] = {
        var out = [Bool](repeating: false, count: symbols * symbols * symbols)
        for a in 0..<symbols { for m in 0..<symbols { for b in 0..<symbols where a != b {
            let detour = distance(a, m) + distance(m, b) - distance(a, b)
            out[(a * symbols + m) * symbols + b] = detour < 0.45
        } } }
        return out
    }()

    private static func table<T>(_ f: (Int, Int) -> T) -> [T] {
        (0..<symbols).flatMap { a in (0..<symbols).map { b in f(a, b) } }
    }
}
