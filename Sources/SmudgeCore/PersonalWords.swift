import Foundation

/// Words that are yours: never corrected. Kept as a plain text file, one per line.
public final class PersonalWords {
    private let file: URL?
    private var learned: Set<String> = []
    private var undone: Set<String> = []
    private var seen: [String: Int] = [:]        // in memory only, until a word earns its place

    public init(file: URL?) {
        self.file = file
        reload()
    }

    /// Picks up edits made to the file by hand.
    public func reload() {
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        learned = Set(text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
    }

    public func contains(_ word: String) -> Bool { learned.contains(word.lowercased()) }

    public func learn(_ word: String) {
        guard learned.insert(word.lowercased()).inserted, let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? (learned.sorted().joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    /// Undoing a fix once is about this one time. Undoing it again means the word is right.
    func undid(_ word: String) {
        if !undone.insert(word.lowercased()).inserted { learn(word) }
    }

    /// An unknown word that keeps being typed is a real word to its owner.
    func saw(_ word: String) {
        let w = word.lowercased()
        seen[w, default: 0] += 1
        if seen[w]! >= 3 { learn(w); seen[w] = nil }
        if seen.count > 2000 { seen.removeAll() }
    }
}
