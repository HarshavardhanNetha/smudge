// Scores the decoder on real typo lists and on clean text, next to Apple's own correction.
// usage: smudge-eval <data dir> [--no-apple] [--show] [key=value tuning ...]
import AppKit
import SmudgeCore

let args = Array(CommandLine.arguments.dropFirst())
guard let dir = args.first else { print("usage: smudge-eval <data dir> [--no-apple] [--show] [key=value]"); exit(2) }
let show = args.contains("--show")
var tuning = Tuning()
let knobs = Tuning.named
for a in args.dropFirst() {
    let kv = a.split(separator: "=")
    if kv.count == 2, let k = knobs[String(kv[0])], let v = Double(kv[1]) { tuning[keyPath: k] = v }
}
let lexicon = try Lexicon.bundled()
let decoder = Decoder(lexicon: lexicon); decoder.tuning = tuning
if let i = args.firstIndex(of: "--profile"), i + 1 < args.count { decoder.personalise(try Data(contentsOf: URL(fileURLWithPath: args[i + 1]))) }
func read(_ f: String) -> String { String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: dir + "/" + f))) ?? Data(), as: UTF8.self) }

if let i = args.firstIndex(of: "--try") {      // show what each word of a phrase would become
    var previous: String?
    for w in args[(i + 1)...] { let r = decoder.correct(w, previous: previous); print("\(w) -> \(r ?? "(left)")"); previous = r ?? w }
    exit(0)
}
if let i = args.firstIndex(of: "--why"), i + 1 < args.count {      // --why word [previous word]
    let previous = i + 2 < args.count ? args[i + 2] : nil
    for c in decoder.explain(args[i + 1], previous: previous, count: 4) {
        print(String(format: "%5.1f = slips %4.1f + rarity %4.1f  ", c.slips + c.rarity, c.slips, c.rarity) + c.word)
    }
    print("result:", decoder.correct(args[i + 1], previous: previous) ?? "(left)")
    exit(0)
}
if let i = args.firstIndex(of: "--pairs"), i + 1 < args.count {    // lines of: previous <tab> typed; prints what each becomes
    let rows = String(decoding: try Data(contentsOf: URL(fileURLWithPath: args[i + 1])), as: UTF8.self).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    var out = [String](repeating: "", count: rows.count)
    out.withUnsafeMutableBufferPointer { o in
        nonisolated(unsafe) let o = o
        DispatchQueue.concurrentPerform(iterations: rows.count) { n in
            let (p, w) = (rows[n][0], rows[n][1])
            o[n] = "\(p)\t\(w)\t\(decoder.correct(w, previous: p.isEmpty ? nil : p) ?? "")\t\(decoder.isKnown(w) ? 1 : 0)"
        }
    }
    print(out.joined(separator: "\n")); exit(0)
}
struct Case { let typed: String, meant: String, previous: String? }
struct SplitMix: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 {
    s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }
var rng = SplitMix(s: 7)

func parallel(_ n: Int, _ f: @escaping (Int) -> Bool) -> Int {
    let lock = NSLock(); var total = 0
    let chunk = 200
    DispatchQueue.concurrentPerform(iterations: (n + chunk - 1) / chunk) { c in
        var k = 0
        for i in (c * chunk)..<min(n, (c + 1) * chunk) where f(i) { k += 1 }
        lock.lock(); total += k; lock.unlock()
    }
    return total
}
func tally(_ cases: [Case]) -> (right: Int, left: Int) {
    let lock = NSLock(); var left = 0
    let right = parallel(cases.count) {
        let r = decoder.correct(cases[$0].typed, previous: cases[$0].previous)
        if r == nil { lock.lock(); left += 1; lock.unlock() }
        return r?.lowercased() == cases[$0].meant
    }
    return (right, left)
}
if let i = args.firstIndex(of: "--fit"), i + 1 < args.count { fit(args[i + 1]); exit(0) }
let checker = NSSpellChecker.shared
func apple(_ w: String, _ previous: String?) -> String {
    let s = (previous.map { $0 + " " } ?? "") + w
    let r = NSRange(location: s.utf16.count - w.utf16.count, length: w.utf16.count)
    return checker.correction(forWordRange: r, in: s, language: "en", inSpellDocumentWithTag: 0) ?? w
}
func pct(_ a: Int, _ b: Int) -> String { String(format: "%5.1f%%", 100 * Double(a) / Double(max(1, b))) }

func score(_ name: String, _ cases: [Case]) {
    let (ours, left) = tally(cases)
    var line = "\(name.padding(toLength: 30, withPad: " ", startingAt: 0)) n=\(cases.count)  Smudge right \(pct(ours, cases.count)) wrong \(pct(cases.count - ours - left, cases.count)) left \(pct(left, cases.count))"
    if !args.contains("--no-apple") {
        let sample = Array(cases.prefix(500)); var right = 0, kept = 0
        for c in sample { let a = apple(c.typed, c.previous); if a.lowercased() == c.meant { right += 1 } else if a == c.typed { kept += 1 } }
        line += "  | Apple right \(pct(right, sample.count)) wrong \(pct(sample.count - right - kept, sample.count)) left \(pct(kept, sample.count))"
    }
    print(line)
    if show { for c in cases.prefix(400) { let r = decoder.correct(c.typed, previous: c.previous)
        if r?.lowercased() != c.meant { print("   \(c.previous ?? "-") \(c.typed) -> \(r ?? "(left)")  want \(c.meant)") } } }
}

/// Fits the costs to someone's own typing. Lines: previous <tab> typed <tab> meant <tab> times.
/// A right fix is worth 1, a wrong one -0.5, and breaking a good word -1. Only the slip costs move: fitting how sure
/// Smudge must be as well made it timid on typing it had not seen.
func fit(_ file: String) {
    let rows = String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: file))) ?? Data(), as: UTF8.self)
        .split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    func value() -> Double {
        var parts = [Double](repeating: 0, count: rows.count)
        parts.withUnsafeMutableBufferPointer { p in
            nonisolated(unsafe) let p = p
            DispatchQueue.concurrentPerform(iterations: rows.count) { i in
                let r = rows[i], got = decoder.correct(r[1], previous: r[0].isEmpty ? nil : r[0])?.lowercased(), n = Double(r[3])!
                p[i] = r[1].lowercased() == r[2] ? (got == nil ? 0 : -n) : got == r[2] ? n : got == nil ? 0 : -0.5 * n
            }
        }
        return parts.reduce(0, +)
    }
    let slips = knobs.filter { ["swap", "omission", "path", "double", "extra", "extraN", "repeat", "first", "space"].contains($0.key) }
    let start = Date(); var best = value(); print("rows", rows.count, "start", best)
    for step in [0.25, 0.12, 0.06] { for (_, k) in slips.sorted(by: { $0.key < $1.key }) { for sign in [1.0, -1.0] {
        while Date().timeIntervalSince(start) < 50 {
            let old = decoder.tuning[keyPath: k]
            decoder.tuning[keyPath: k] = old * (1 + sign * step)
            let v = value()
            if v > best + 1 { best = v } else { decoder.tuning[keyPath: k] = old; break }
        }
    } } }
    print("end", best, "in", Int(Date().timeIntervalSince(start)), "s")
    for (name, k) in knobs.sorted(by: { $0.key < $1.key }) where decoder.tuning[keyPath: k] != Tuning()[keyPath: k] {
        print("c\t\(name)\t\(String(format: "%.2f", decoder.tuning[keyPath: k]))")
    }
}

/// Coordinate search. Value is per 100 words typed: about 8 have slips, and changing a good word hurts twice.
func tune() {
    let sets: [(Double, [Case])] = [(0.45, Array(messy.prefix(1100))), (0.25, Array(double.prefix(700))), (0.3, Array(wiki.suffix(800)))]
    let good = Array(clean.prefix(5000))
    func value() -> Double {
        var v = 0.0
        for (weight, cases) in sets {
            let (right, left) = tally(cases)
            v += 8 * weight * (Double(right) - 0.3 * Double(cases.count - right - left)) / Double(cases.count)
        }
        return v - 200 * Double(parallel(good.count) { decoder.correct(good[$0].typed, previous: good[$0].previous) != nil }) / Double(good.count)
    }
    let start = Date(); var best = value(); print("start", best)
    for step in [0.2, 0.1] { for (name, k) in knobs.sorted(by: { $0.key < $1.key }) { for sign in [1.0, -1.0] {
        while Date().timeIntervalSince(start) < 55 {
            let old = decoder.tuning[keyPath: k]
            decoder.tuning[keyPath: k] = old * (1 + sign * step)
            let v = value()
            if v > best + 0.004 { best = v; print(String(format: "%.3f  %@ = %.2f", v, name, decoder.tuning[keyPath: k])) }
            else { decoder.tuning[keyPath: k] = old; break }
        }
    } } }
    print(Int(Date().timeIntervalSince(start)), "s;", knobs.map { "\($0.key)=\(String(format: "%.2f", decoder.tuning[keyPath: $0.value]))" }.sorted().joined(separator: " "))
}

// Real mistakes collected from people.
func dollarFormat(_ f: String) -> [Case] {
    var target = "", out: [Case] = []
    for l in read(f).split(whereSeparator: \.isNewline) {
        if l.hasPrefix("$") { target = l.dropFirst().lowercased() }
        else { out.append(Case(typed: l.split(separator: " ")[0].lowercased(), meant: target, previous: nil)) }
    }
    return out
}
let plain: (String) -> Bool = { $0.utf8.count > 2 && $0.utf8.allSatisfy { (97...122).contains($0) || $0 == 39 } }
func usable(_ c: Case) -> Bool { plain(c.typed) && plain(c.meant) && c.typed != c.meant && decoder.isKnown(c.meant) && !decoder.isKnown(c.typed) }
let wiki = dollarFormat("wiki.txt").filter(usable).shuffled(using: &rng)
if !args.contains("--tune") {
score("Wikipedia typos", Array(wiki.dropLast(800)))
score("Birkbeck (bad spellers)", Array(dollarFormat("birk.txt").filter(usable).shuffled(using: &rng).prefix(6000)))
}
if args.contains("--tune") { rng = SplitMix(s: 991) }

// Running text: clean (must not be touched) and with fast-typing slips added.
let text = read("big.txt").split(whereSeparator: \.isWhitespace).map(String.init)
var clean: [Case] = [], messy: [Case] = []
let near: [Character: [Character]] = ["q":"wa","w":"qes","e":"wrd","r":"etf","t":"ryg","y":"tuh","u":"yij","i":"uok","o":"ipl","p":"ol","a":"qsz","s":"adwx","d":"sfec","f":"dgrv","g":"fhtb","h":"gjyn","j":"hkum","k":"jlim","l":"kop","z":"axs","x":"zcs","c":"xvd","v":"cbf","b":"vng","n":"bmh","m":"nkj"].mapValues(Array.init)
func slip(_ w: String) -> String {
    var c = Array(w); let i = Int.random(in: 0..<c.count, using: &rng)
    switch Int.random(in: 0..<10, using: &rng) {
    case 0..<4: if let n = near[c[i]]?.randomElement(using: &rng) { c[i] = n }
    case 4..<6: c.remove(at: i)
    case 6..<8: if i + 1 < c.count { c.swapAt(i, i + 1) }
    default: if let n = near[c[i]]?.randomElement(using: &rng) { c.insert(n, at: i + 1) }
    }
    return String(c)
}
for _ in 0..<60000 {
    let i = Int.random(in: 1..<text.count, using: &rng)
    let w = text[i].trimmingCharacters(in: .punctuationCharacters), p = text[i - 1]
    let prev = p.last.map { ".!?".contains($0) } == true ? nil : p.trimmingCharacters(in: .punctuationCharacters)
    guard w.count > 1 else { continue }
    clean.append(Case(typed: w, meant: w.lowercased(), previous: prev))
    if messy.count < 8000, plain(w), w.count > 3, decoder.isKnown(w) {
        let s = slip(w); if s != w, !decoder.isKnown(s) { messy.append(Case(typed: s, meant: w, previous: prev)) } }
}
let double = messy.filter { $0.meant.count > 5 }.map { Case(typed: slip($0.typed), meant: $0.meant, previous: $0.previous) }.filter(usable)
if args.contains("--tune") { tune(); exit(0) }
score("One slip, in sentences", messy)
score("Two slips, 6+ letters", double)
let hurt = parallel(clean.count) { decoder.correct(clean[$0].typed, previous: clean[$0].previous) != nil }
print("Clean text wrongly changed: Smudge \(hurt)/\(clean.count) \(pct(hurt, clean.count))", terminator: "")
if !args.contains("--no-apple") { let s = clean.prefix(3000); let h = s.filter { apple($0.typed, $0.previous) != $0.typed }.count
    print("  | Apple \(h)/\(s.count) \(pct(h, s.count))") } else { print() }
if show { for c in clean { if let r = decoder.correct(c.typed, previous: c.previous) { print("   \(c.previous ?? "-") \(c.typed) -> \(r)") } } }
