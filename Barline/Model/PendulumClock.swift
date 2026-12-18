import Foundation

/// Pure: where the swing indicator is within a beat, and which beat lamps are lit.
nonisolated enum PendulumClock {
    static let bladeCount = 21

    static func state(beat: BeatEvent?, now: TimeInterval) -> PendulumState {
        guard let beat, beat.duration > 0 else { return .off }
        let elapsed = now - beat.hostTime

        var blade: Int?
        let phase = elapsed / beat.duration
        if phase >= 0 && phase <= 1.2 {
            let clamped = max(0, min(0.999, phase))
            let p = beat.beatIndex % 2 == 0 ? clamped : 1 - clamped
            blade = min(bladeCount - 1, Int(p * Double(bladeCount)))
        }

        let lit = elapsed >= 0 && elapsed < min(0.09, beat.duration * 0.5)
        return PendulumState(bladeIndex: blade,
                             downbeatLED: lit && beat.beatIndex == 0,
                             beatLED: lit && beat.beatIndex != 0)
    }
}
