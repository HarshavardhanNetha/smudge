// Scores the decoder on real typo lists and on clean text, next to Apple's own correction.
// usage: smudge-eval <data dir> [--apple [part 1-5]] [--show] [key=value tuning ...]
import AppKit
import SmudgeCore

let args = Array(CommandLine.arguments.dropFirst())
guard let dir = args.first else { print("usage: smudge-eval <data dir> [--apple [part 1-5]] [--show] [key=value]"); exit(2) }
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
if let i = args.firstIndex(of: "--telugu"), i + 1 < args.count {       // --telugu <file>, or "bundled"
    decoder.telugu = args[i + 1] == "bundled" ? try Telugu.bundled() : Telugu(try Data(contentsOf: URL(fileURLWithPath: args[i + 1])))
}
func read(_ f: String) -> String { String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: dir + "/" + f))) ?? Data(), as: UTF8.self) }

if let i = args.firstIndex(of: "--try") {      // show what each word of a phrase would become
    var before: [String] = []
    for w in args[(i + 1)...] {
        let r = decoder.correct(w, previous: before.last, inTelugu: decoder.isTelugu(before))
        print("\(w) -> \(r ?? "(left)")"); before.append(r ?? w)
    }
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
if args.contains("--misses") {       // what you put right by hand, against the decoder as it is now
    let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Smudge/my-misses.tsv")
    var right = 0, all = 0
    for (typed, meants) in Misses(file: file).pairs.sorted(by: { $0.key < $1.key }) { for (meant, n) in meants {
        let now = decoder.correct(typed, previous: nil)?.lowercased() ?? typed; all += 1
        if now == meant { right += 1 } else { print("\(typed) -> \(now)   meant \(meant)" + (n > 1 ? "   \(n) times" : "")) }
    } }
    print("\(right) of \(all) right now"); exit(0)
}
if let i = args.firstIndex(of: "--replay"), i + 1 < args.count {    // --pairs, but typed in order, learning on the way (--no-learning to compare)
    let learned = PersonalWords(file: nil), session = TypingSession(decoder: decoder, personal: learned, rules: Rules(text: ""))
    var time = 0.0, out = ""
    for row in String(decoding: try Data(contentsOf: URL(fileURLWithPath: args[i + 1])), as: UTF8.self).split(separator: "\n") {
        let f = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        if f[0].isEmpty { _ = session.boundary("\n", learns: !args.contains("--no-learning")) }
        for c in f[1] { time += 0.12; session.key(c, at: time) }
        let fixed = session.boundary(" ", learns: !args.contains("--no-learning")) == nil ? "" : session.lastFix!.fixed
        out += "\(f[0])\t\(f[1])\t\(fixed)\n"
    }
    print(out, terminator: "")
    FileHandle.standardError.write(Data("learned: \(learned.learned.sorted().joined(separator: " "))\n".utf8)); exit(0)
}
if let i = args.firstIndex(of: "--pairs"), i + 1 < args.count {    // lines of: previous <tab> typed; prints what each becomes
    let rows = String(decoding: try Data(contentsOf: URL(fileURLWithPath: args[i + 1])), as: UTF8.self).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    var out = [String](repeating: "", count: rows.count)
    var starts = [Int](repeating: 0, count: rows.count)      // where each row's sentence began
    for n in rows.indices.dropFirst() { starts[n] = rows[n][0].isEmpty ? n : starts[n - 1] }
    out.withUnsafeMutableBufferPointer { o in
        nonisolated(unsafe) let o = o
        DispatchQueue.concurrentPerform(iterations: rows.count) { n in
            let (p, w) = (rows[n][0], rows[n][1])
            o[n] = "\(p)\t\(w)\t\(decoder.correct(w, previous: p.isEmpty ? nil : p, inTelugu: decoder.isTelugu(rows[max(starts[n], n - 6)..<n].map { $0[1] })) ?? "")\t\(decoder.isKnown(w) ? 1 : 0)"
        }
    }
    print(out.joined(separator: "\n")); exit(0)
}
struct Case { let typed: String, meant: String, previous: String? }
if let i = args.firstIndex(of: "--look-back") {       // does the next word help? --look-back <file of: before, typed, meant, next>
    let rows = String(decoding: try Data(contentsOf: URL(fileURLWithPath: args[i + 1])), as: UTF8.self).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    var n = [0, 0, 0], first = [0, 0, 0], second = [0, 0, 0], moved: [String] = [], slowest = 0.0, total = 0.0
    for r in rows { let (b, t, m, x) = (r[0].isEmpty ? nil : r[0], r[1], r[2], r[3]), kind = t.lowercased() == m ? 0 : decoder.isKnown(t) ? 1 : 2
        let a = decoder.correct(t, previous: b) ?? t, began = Date(), c = decoder.reconsider(t, shown: a, previous: b, next: x) ?? a
        let took = Date().timeIntervalSince(began) * 1000; slowest = max(slowest, took); total += took
        n[kind] += 1; if a.lowercased() == m { first[kind] += 1 }; if c.lowercased() == m { second[kind] += 1 }
        if a != c { moved.append("\(b ?? "-") \(t):\(a)>\(c) \(x)" + (c.lowercased() == m ? "" : a.lowercased() == m ? " BAD" : " (\(m))")) } }
    for (k, name) in ["good words", "slips that are words", "other slips"].enumerated() { print("\(name): \(n[k])  right before \(first[k])  after \(second[k])") }
    print(String(format: "ms a word %.2f, slowest %.1f", total / Double(rows.count), slowest))
    if show { print(moved.prefix(70).joined(separator: " | ")) }
    exit(0)
}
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
    let line = "\(name.padding(toLength: 30, withPad: " ", startingAt: 0)) n=\(cases.count)  Smudge right \(pct(ours, cases.count)) wrong \(pct(cases.count - ours - left, cases.count)) left \(pct(left, cases.count))"
    print(line)
    if show { for c in cases.prefix(400) { let r = decoder.correct(c.typed, previous: c.previous)
        if r?.lowercased() != c.meant { print("   \(c.previous ?? "-") \(c.typed) -> \(r ?? "(left)")  want \(c.meant)") } } }
}

/// Smudge and Apple on exactly the same words. Unlike the sets above, nothing is left out for being unknown to Smudge,
/// and a slip that happens to make another real word counts too. Apple answers one word at a time, so each part can run alone.
func versusApple(part: Int?) {
    var rng = SplitMix(s: 2027)
    let tuned = Set(wiki.suffix(800).map { $0.typed + ">" + $0.meant })         // these were used to set the costs
    func real(_ f: String) -> [Case] { dollarFormat(f).filter { plain($0.typed) && plain($0.meant) && $0.typed != $0.meant } }
    let text = read("big.txt").split(whereSeparator: \.isWhitespace).map(String.init)
    var clean: [Case] = [], one: [Case] = [], two: [Case] = []
    while clean.count < 10000 || one.count < 4000 || two.count < 4000 {
        let i = Int.random(in: 1..<text.count, using: &rng)
        let w = text[i].trimmingCharacters(in: .punctuationCharacters), p = text[i - 1]
        let prev = p.last.map { ".!?".contains($0) } == true ? nil : p.trimmingCharacters(in: .punctuationCharacters)
        guard w.count > 1 else { continue }
        if clean.count < 10000 { clean.append(Case(typed: w, meant: w, previous: prev)) }
        guard plain(w), w.count > 3 else { continue }
        let s = slip(w, &rng), t = slip(s, &rng)
        if one.count < 4000, s != w { one.append(Case(typed: s, meant: w, previous: prev)) }
        if two.count < 4000, w.count > 5, t != w { two.append(Case(typed: t, meant: w, previous: prev)) }
    }
    let sets: [(String, [Case])] = [
        ("Wikipedia misspellings", real("wiki.txt").filter { !tuned.contains($0.typed + ">" + $0.meant) }),
        ("Birkbeck, bad spellers", Array(real("birk.txt").shuffled(using: &rng).prefix(4000))),
        ("One slip, made up", one), ("Two slips, made up", two), ("Good words changed", clean)]
    for (n, (name, cases)) in sets.enumerated() where part == nil || part == n + 1 {
        let good = n == 4
        func count(_ f: (Case) -> String) -> (hit: Int, both: [Bool]) {
            let r = cases.map { c in good ? f(c) != c.typed : f(c).lowercased() == c.meant }
            return (r.filter { $0 }.count, r)
        }
        let us = count { decoder.correct($0.typed, previous: $0.previous) ?? $0.typed }, them = args.contains("--ours") ? (hit: 0, both: us.both) : count { apple($0.typed, $0.previous) }
        let onlyUs = zip(us.both, them.both).filter { $0 && !$1 }.count, onlyThem = zip(us.both, them.both).filter { !$0 && $1 }.count
        print("\(name.padding(toLength: 24, withPad: " ", startingAt: 0)) n=\(cases.count)  Smudge \(pct(us.hit, cases.count))  Apple \(pct(them.hit, cases.count))  only Smudge \(onlyUs)  only Apple \(onlyThem)")
    }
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

let near: [Character: [Character]] = ["q":"wa","w":"qes","e":"wrd","r":"etf","t":"ryg","y":"tuh","u":"yij","i":"uok","o":"ipl","p":"ol","a":"qsz","s":"adwx","d":"sfec","f":"dgrv","g":"fhtb","h":"gjyn","j":"hkum","k":"jlim","l":"kop","z":"axs","x":"zcs","c":"xvd","v":"cbf","b":"vng","n":"bmh","m":"nkj"].mapValues(Array.init)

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
if let i = args.firstIndex(of: "--apple") { versusApple(part: i + 1 < args.count ? Int(args[i + 1]) : nil); exit(0) }
if !args.contains("--tune") {
score("Wikipedia typos", Array(wiki.dropLast(800)))
score("Birkbeck (bad spellers)", Array(dollarFormat("birk.txt").filter(usable).shuffled(using: &rng).prefix(6000)))
}
if args.contains("--tune") { rng = SplitMix(s: 991) }

// Running text: clean (must not be touched) and with fast-typing slips added.
let text = read("big.txt").split(whereSeparator: \.isWhitespace).map(String.init)
var clean: [Case] = [], messy: [Case] = []
func slip(_ w: String) -> String { slip(w, &rng) }
func slip(_ w: String, _ rng: inout SplitMix) -> String {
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
print("Clean text wrongly changed: \(hurt)/\(clean.count) \(pct(hurt, clean.count))")
if show { for c in clean { if let r = decoder.correct(c.typed, previous: c.previous) { print("   \(c.previous ?? "-") \(c.typed) -> \(r)") } } }
