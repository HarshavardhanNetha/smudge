import Foundation

/// Reads what an app shows to the left of the cursor.
public enum ScreenText {
    /// The text typed so far in Claude Code's prompt box, or nil if the cursor isn't in one.
    /// The box is a line starting "❯" directly under a "────" rule; further lines are indented by two spaces.
    public static func claudePrompt(_ before: String) -> String? {
        // Terminals report cells nothing was written to as NUL; they look like spaces.
        var lines = before.replacingOccurrences(of: "\0", with: " ").components(separatedBy: "\n")
        // On an empty line the cursor's column has no cell, and its position spills onto the rule below.
        if lines.count > 1, let last = lines.last, last == "─", lines[lines.count - 2].isEmpty { lines.removeLast() }
        var typed: [String] = []
        for i in lines.indices.reversed().prefix(60) {
            let line = lines[i]
            if line.hasPrefix("──") {
                // A long prompt scrolls inside its box, hiding the line with the "❯".
                return typed.contains { !$0.isEmpty } ? typed.reversed().joined(separator: "\n") : nil
            }
            if line.hasPrefix("❯") {
                guard i > 0, lines[i - 1].hasPrefix("──") else { return nil }
                typed.append(String(line.dropFirst(line.dropFirst().first?.isWhitespace == true ? 2 : 1)))
                return typed.reversed().joined(separator: "\n")
            }
            guard line.isEmpty || line.hasPrefix("  ") else { return nil }
            typed.append(String(line.dropFirst(2)))
        }
        return nil
    }

    /// In a browser, is the cursor in a web page? The address bar and the find box are not.
    /// `roles` are the accessibility roles from the focused element up to its window.
    public static func isInPage(_ roles: [String]) -> Bool { roles.contains("AXWebArea") }

    /// The outline of the last two lines, for the log: letters become x and digits 9.
    public static func shape(_ before: String) -> String {
        before.components(separatedBy: "\n").suffix(2).map { line in
            String(line.prefix(16).map { $0 == "\0" ? "0" : $0.isWhitespace ? "." : $0.isLetter ? "x" : $0.isNumber ? "9" : $0 })
        }.joined(separator: "⏎")
    }

    /// Is `word` a whole word there? The screen may be a few keys behind, showing only its beginning.
    public static func standsAlone(_ word: String, in before: String) -> Bool {
        let tail = before.reversed().prefix { !$0.isWhitespace }.reversed()
        return word.hasPrefix(String(tail))
    }
}

/// Remembers being inside Claude's prompt box across shift-return, when the new line can't be read off the screen yet.
public struct PromptMemory {
    private var inside = false
    public init() {}

    public mutating func newLine(staysInBox: Bool, seen: String?) { inside = staysInBox && allows(seen: seen) }
    public mutating func cursorMoved() { inside = false }

    /// Lines starting "/" or "!" are commands, not prose.
    public func allows(seen: String?) -> Bool {
        guard let seen else { return inside }
        return !seen.hasPrefix("/") && !seen.hasPrefix("!")
    }
}

/// Decides when what we last read from the screen is too old to use.
public struct ReadGate {
    private var asked = -Double.infinity
    private var moved = -Double.infinity
    public init() {}
    public mutating func shouldRead(at now: Double, every gap: Double) -> Bool {
        guard now - asked > gap else { return false }
        asked = now
        return true
    }
    /// The next key reads at once: a word as short as "i" is over before a timer would be.
    public mutating func cursorMoved(at now: Double) { moved = now; asked = -.infinity }
    public func isCurrent(readAt: Double) -> Bool { readAt > moved }
}
