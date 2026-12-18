import Foundation

/// Pure helpers for typed tempo entry.
nonisolated enum TempoInput {
    /// Keeps up to three decimal digits from `s`, mapping any Unicode decimal
    /// digit (for example Arabic-Indic) to ASCII and dropping everything else.
    static func normalizedDigits(_ s: String) -> String {
        var out = ""
        for ch in s {
            guard let n = ch.wholeNumberValue, (0...9).contains(n) else { continue }
            out.append(Character(String(n)))
            if out.count == 3 { break }
        }
        return out
    }

    /// The tempo a finished entry commits to: clamped to 30...250, or
    /// `fallback` when the text holds no number.
    static func committedBPM(_ text: String, fallback: Int) -> Int {
        min(250, max(30, Int(text) ?? fallback))
    }
}
