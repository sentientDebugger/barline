import Foundation

nonisolated struct Preset: Codable, Equatable, Sendable {
    var bpm: Int
    var beats: Int
    var accent: Bool
    var levels: Levels
}

nonisolated struct BeatIndicator: Equatable, Sendable {
    var swing: Double?    // 0...1 needle position across the scale (0 = left end); holds at the end of a sweep until the next beat; nil = at rest
    var beatIndex: Int?   // beat within the bar now showing (0 = downbeat); nil when idle
    var flash: Bool       // true for min(90 ms, half a beat) after the beat starts
    static let rest = BeatIndicator(swing: nil, beatIndex: nil, flash: false)
}
