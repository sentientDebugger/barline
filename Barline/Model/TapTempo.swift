import Foundation

/// Tap tempo: taps within a 2.5 s window, bpm from the mean interval.
nonisolated struct TapTempo: Sendable {
    static let window: TimeInterval = 2.5
    private(set) var taps: [TimeInterval] = []

    /// Records a tap and returns the (unrounded) bpm once two taps are in the window.
    mutating func tap(at time: TimeInterval) -> Double? {
        // A gap much longer than the current rhythm starts a new count.
        if taps.count >= 2 {
            let mean = (taps[taps.count - 1] - taps[0]) / Double(taps.count - 1)
            if time - taps[taps.count - 1] > 2 * mean { taps.removeAll() }
        }
        taps.removeAll { time - $0 >= Self.window }
        taps.append(time)
        guard taps.count >= 2 else { return nil }
        let mean = (taps[taps.count - 1] - taps[0]) / Double(taps.count - 1)
        guard mean > 0 else { return nil }
        return 60.0 / mean
    }

    mutating func reset() { taps.removeAll() }
}
