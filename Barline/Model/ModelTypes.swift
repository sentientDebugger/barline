import Foundation

nonisolated struct Preset: Codable, Equatable, Sendable {
    var bpm: Int
    var beats: Int
    var accent: Bool
    var levels: Levels
}

nonisolated struct PendulumState: Equatable, Sendable {
    var bladeIndex: Int?          // 0...20, nil = no blade lit
    var downbeatLED: Bool         // LED A
    var beatLED: Bool             // LED B
    static let off = PendulumState(bladeIndex: nil, downbeatLED: false, beatLED: false)
}
