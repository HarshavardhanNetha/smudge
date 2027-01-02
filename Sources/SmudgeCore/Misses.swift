import Foundation

/// What Smudge got wrong, as you showed it: the slip, the word you meant, and how often. Kept so that it learns from them and so
/// that a change can be tested on real misses (`smudge-eval . --misses`). Single words only, in a file you can open and delete.
/// A word that should have been left alone is listed as meaning itself.
public final class Misses {
    private let file: URL?
    public private(set) var pairs: [String: [String: Int]] = [:]

    public init(file: URL?) {
        self.file = file
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        for line in text.split(whereSeparator: \.isNewline) {
            let f = line.split(separator: "\t").map(String.init)
            if f.count == 3, let n = Int(f[2]), n > 0 { pairs[f[0], default: [:]][f[1]] = n }
        }
    }

    /// Returns how often this has happened now.
    @discardableResult func add(_ typed: String, meant: String) -> Int {
        let n = (pairs[typed]?[meant] ?? 0) + 1
        pairs[typed, default: [:]][meant] = n
        if let file {
            let rows = pairs
            Self.queue.async {
                let text = rows.flatMap { t, m in m.map { "\(t)\t\($0.key)\t\($0.value)\n" } }.sorted().joined()
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? text.write(to: file, atomically: true, encoding: .utf8)
            }
        }
        return n
    }
    private static let queue = DispatchQueue(label: "smudge.misses", qos: .utility)
    /// Waits until everything is written.
    public static func finishWriting() { queue.sync {} }
}
