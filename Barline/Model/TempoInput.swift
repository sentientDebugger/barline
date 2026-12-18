import Foundation

/// Pure helpers for typed tempo entry.
nonisolated enum TempoInput {
    /// The tempos the metronome accepts.
    static let range = 30...250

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

    /// The tempo a finished entry commits to: clamped to `range`, or
    /// `fallback` when the text holds no number.
    static func committedBPM(_ text: String, fallback: Int) -> Int {
        min(range.upperBound, max(range.lowerBound, Int(text) ?? fallback))
    }

    /// The tempo an entry ends on. An explicit finish (Done, Return) clamps what was typed;
    /// any other end keeps the typed value only if it is in range. Empty text keeps `current`.
    static func entryBPM(_ text: String, current: Int, explicit: Bool) -> Int {
        explicit ? committedBPM(text, fallback: current)
                 : committedBPM(inRangeEntry(text), fallback: current)
    }

    /// `text` if it is a tempo in range, otherwise "". Used where a partial entry
    /// (such as "1") must not be turned into a clamped tempo.
    static func inRangeEntry(_ text: String) -> String {
        guard let v = Int(text), range.contains(v) else { return "" }
        return text
    }
}
