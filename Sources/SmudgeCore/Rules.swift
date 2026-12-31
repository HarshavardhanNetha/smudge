import Foundation

/// Fixed replacements that always apply, one per line: `typed = replacement`.
public struct Rules {
    private var table: [String: String] = [:]

    public init(text: String) {
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty { table[parts[0].lowercased()] = parts[1] }
        }
    }

    mutating func add(_ typed: String, _ meant: String) { table[typed.lowercased()] = meant }

    /// Only lower-case typing is changed, so capitals you chose yourself stay.
    func apply(_ word: String) -> String? {
        guard word == word.lowercased(), let new = table[word], new != word else { return nil }
        return new
    }

    public static let standard = Rules(text: standardText)

    public static let standardText = """
    # Smudge rules: what you type = what you get. One per line. Saved changes apply when you switch apps.
    # Examples:  omw = on my way    upi = UPI
    i = I
    i'm = I'm
    i'll = I'll
    i've = I've
    i'd = I'd
    monday = Monday
    tuesday = Tuesday
    wednesday = Wednesday
    thursday = Thursday
    friday = Friday
    saturday = Saturday
    sunday = Sunday
    january = January
    february = February
    april = April
    june = June
    july = July
    september = September
    october = October
    november = November
    december = December
    english = English
    hindi = Hindi
    telugu = Telugu
    india = India
    indian = Indian

    """
}
