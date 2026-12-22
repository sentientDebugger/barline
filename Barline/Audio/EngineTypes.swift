import Foundation

nonisolated struct Levels: Codable, Equatable, Sendable {
    var accent: Double = 1.0      // 0...1, each
    var beat: Double = 1.0
    var eighth: Double = 0.0
    var triplet: Double = 0.0
    var sixteenth: Double = 0.0
    var master: Double = 0.8
}

nonisolated enum Fader: Int, CaseIterable, Sendable {
    case accent, beat, eighth, triplet, sixteenth, master
}

nonisolated struct EngineParameters: Equatable, Sendable {
    var bpm: Int                  // 30...250
    var beatsPerBar: Int          // 1...50
    var accentOn: Bool
    var muted: Bool
    var levels: Levels
    var barResetToken: Int        // any change restarts the bar at the next tick
}

nonisolated struct BeatEvent: Equatable, Sendable {
    var beatIndex: Int            // 0 = downbeat
    var count: Int                // beats since the engine started; its parity sets the needle direction
    var hostTime: TimeInterval    // CACurrentMediaTime() timebase, latency-compensated
    var duration: TimeInterval    // seconds per beat at the time it fired
}

enum EngineStopReason: Sendable { case interruption, routeChange, failure }

@MainActor protocol MetronomeEngine: AnyObject {
    var isRunning: Bool { get }
    var onStop: ((EngineStopReason) -> Void)? { get set }
    func start(with parameters: EngineParameters) throws
    func stop()
    func update(_ parameters: EngineParameters)
    /// Newest beat whose hostTime <= now; nil when stopped. Call with a
    /// non-decreasing `now` (the UI's frame time).
    func currentBeat(at now: TimeInterval) -> BeatEvent?
}
