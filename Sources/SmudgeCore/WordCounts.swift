import Foundation

/// How often you use each word, so the ones you use now win close calls. One word and one number a line: never what came
/// before or after it, and never when. A word is written down only once you have used it three times.
public final class WordCounts {
    public static let enough = 3.0
    private let file: URL?
    public private(set) var counts: [String: Double] = [:]
    private var total = 0.0, unsaved = 0
    /// Past this many words everything is halved, so an old project fades as a new one grows.
    private let most: Double

    public init(file: URL?, most: Double = 30000) {
        self.file = file; self.most = most
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        for line in text.split(whereSeparator: \.isNewline) {
            let f = line.split(separator: "\t")
            if f.count == 2, let n = Double(f[1]), n > 0 { counts[String(f[0])] = n; total += n }
        }
    }

    /// Returns how often it has been used now.
    @discardableResult func add(_ word: String) -> Double {
        counts[word, default: 0] += 1; total += 1; unsaved += 1
        if total > most {
            counts = counts.compactMapValues { $0 >= 2 ? ($0 / 2).rounded(.down) : nil }
            total = counts.values.reduce(0, +)
        }
        return counts[word] ?? 0
    }

    func remove(_ word: String) { if let n = counts.removeValue(forKey: word) { total -= n; unsaved += 1 } }

    /// Writes the file in the background. Call now and then, such as when the app in front changes.
    public func save(now: Bool = false) {
        guard let file, unsaved > 0 else { return }
        unsaved = 0
        let rows = counts.filter { $0.value >= Self.enough }
        let write = {
            let text = rows.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\($0.key)\t\(Int($0.value))\n" }.joined()
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? text.write(to: file, atomically: true, encoding: .utf8)
        }
        if now { Self.queue.sync(execute: write) } else { Self.queue.async(execute: write) }
    }
    private static let queue = DispatchQueue(label: "smudge.counts", qos: .utility)
}
