import Foundation
import QuartzCore

/// Silent stand-in for `AudioEngine`, for SwiftUI previews and model tests.
/// Beats are computed arithmetically from the start time and parameters, so
/// they are deterministic given an injected clock.
@MainActor
final class PreviewEngine: MetronomeEngine {
    private(set) var isRunning = false
    var onStop: ((EngineStopReason) -> Void)?

    // Test hooks.
    var startError: Error?
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var updates: [EngineParameters] = []
    private(set) var parameters: EngineParameters?

    private let clock: () -> TimeInterval
    private var nextBeatTime: TimeInterval = 0
    private var nextBeatIndex = 0
    private var nextBeatCount = 0
    private var lastToken = 0
    private var lastBeat: BeatEvent?

    init(clock: @escaping () -> TimeInterval = { CACurrentMediaTime() }) {
        self.clock = clock
    }

    func start(with parameters: EngineParameters) throws {
        if let startError { throw startError }
        startCount += 1
        self.parameters = parameters
        lastToken = parameters.barResetToken
        nextBeatTime = clock()
        nextBeatIndex = 0
        nextBeatCount = 0
        lastBeat = nil
        isRunning = true
    }

    func stop() {
        if isRunning { stopCount += 1 }
        isRunning = false
        lastBeat = nil
    }

    func update(_ parameters: EngineParameters) {
        self.parameters = parameters
        updates.append(parameters)
    }

    func currentBeat(at now: TimeInterval) -> BeatEvent? {
        guard isRunning, let p = parameters else { return nil }
        var guardCount = 0
        while nextBeatTime <= now && guardCount < 10_000 {
            guardCount += 1
            let q = self.parameters ?? p
            if q.barResetToken != lastToken {
                lastToken = q.barResetToken
                nextBeatIndex = 0
            }
            let duration = 60.0 / Double(max(1, q.bpm))
            lastBeat = BeatEvent(beatIndex: nextBeatIndex, count: nextBeatCount, hostTime: nextBeatTime, duration: duration)
            nextBeatTime += duration
            nextBeatCount += 1
            nextBeatIndex = (nextBeatIndex + 1) % max(1, q.beatsPerBar)
        }
        return lastBeat
    }

    /// Test helper: simulate a system-initiated stop.
    func simulateStop(_ reason: EngineStopReason) {
        isRunning = false
        lastBeat = nil
        onStop?(reason)
    }
}
