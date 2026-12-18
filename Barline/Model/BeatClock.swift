import Foundation

/// Pure: where the needle is within a beat, and which beat lamp is current.
nonisolated enum BeatClock {
    /// The needle sweeps left to right on even beats and back on odd ones, counted
    /// from the start of the run (`beat.count`), so it stays continuous across the bar
    /// line for any beats per bar. Once a beat's duration has passed, the needle holds
    /// at the end of its sweep and the lamp stays on until the next beat arrives.
    static func state(beat: BeatEvent?, now: TimeInterval) -> BeatIndicator {
        guard let beat, beat.duration > 0 else { return .rest }
        let elapsed = now - beat.hostTime
        guard elapsed >= 0 else { return .rest }
        let phase = min(1, elapsed / beat.duration)
        let swing = beat.count % 2 == 0 ? phase : 1 - phase
        let flash = elapsed < min(0.09, beat.duration * 0.5)
        return BeatIndicator(swing: swing, beatIndex: beat.beatIndex, flash: flash)
    }
}
