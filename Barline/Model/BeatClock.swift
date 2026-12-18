import Foundation

/// Pure: where the needle is within a beat, and which beat lamp is current.
nonisolated enum BeatClock {
    static func state(beat: BeatEvent?, now: TimeInterval) -> BeatIndicator {
        guard let beat, beat.duration > 0 else { return .rest }
        let elapsed = now - beat.hostTime
        let phase = elapsed / beat.duration

        var swing: Double?
        var index: Int?
        if phase >= 0 && phase <= 1.2 {
            let clamped = max(0, min(1, phase))
            swing = beat.beatIndex % 2 == 0 ? clamped : 1 - clamped
            index = beat.beatIndex
        }

        let flash = elapsed >= 0 && elapsed < min(0.09, beat.duration * 0.5)
        return BeatIndicator(swing: swing, beatIndex: index, flash: flash)
    }
}
