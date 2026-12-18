import Foundation

/// Pure: what sounds on a given tick.
nonisolated enum ClickPattern {
    /// Ticks per beat (LCM of 2, 3 and 4).
    static let ticksPerBeat = 12

    enum Sample: Equatable, Sendable { case normal, accent }

    struct Voice: Equatable, Sendable {
        var sample: Sample
        var level: Double
    }

    static func voice(tick: Int, beatIndex: Int, params: EngineParameters) -> Voice? {
        voice(tick: tick, beatIndex: beatIndex, accentOn: params.accentOn, levels: params.levels)
    }

    static func voice(tick: Int, beatIndex: Int, accentOn: Bool, levels lv: Levels) -> Voice? {
        if tick == 0 {
            if beatIndex == 0 && accentOn && lv.accent > 0 {
                return Voice(sample: .accent, level: lv.accent)
            }
            return lv.beat > 0 ? Voice(sample: .normal, level: lv.beat) : nil
        }
        var best = 0.0
        if lv.eighth > 0 && tick == 6 { best = max(best, lv.eighth) }
        if lv.triplet > 0 && (tick == 4 || tick == 8) { best = max(best, lv.triplet) }
        if lv.sixteenth > 0 && (tick == 3 || tick == 6 || tick == 9) { best = max(best, lv.sixteenth) }
        return best > 0 ? Voice(sample: .normal, level: best * 0.85) : nil
    }
}
