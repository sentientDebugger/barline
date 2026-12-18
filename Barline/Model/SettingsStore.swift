import Foundation

/// The current setup that survives relaunch (not mute, not running).
nonisolated struct LastSetup: Codable, Equatable, Sendable {
    var bpm: Int
    var beats: Int
    var accent: Bool
    var levels: Levels
    var backlit: Bool
}

/// UserDefaults persistence for the memory slots and the last setup.
final class SettingsStore {
    static let slotCount = 8
    static let slotsKey = "barline.memory.v1"
    static let lastSetupKey = "barline.lastSetup.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Always returns exactly 8 entries; anything unreadable becomes an empty slot.
    func loadPresets() -> [Preset?] {
        var result = [Preset?](repeating: nil, count: Self.slotCount)
        guard let data = defaults.data(forKey: Self.slotsKey),
              let items = try? JSONDecoder().decode([Lossy<Preset>].self, from: data) else {
            return result
        }
        for (i, item) in items.prefix(Self.slotCount).enumerated() {
            result[i] = item.value
        }
        return result
    }

    func savePresets(_ presets: [Preset?]) {
        var padded = Array(presets.prefix(Self.slotCount))
        while padded.count < Self.slotCount { padded.append(nil) }
        if let data = try? JSONEncoder().encode(padded) {
            defaults.set(data, forKey: Self.slotsKey)
        }
    }

    func loadLastSetup() -> LastSetup? {
        guard let data = defaults.data(forKey: Self.lastSetupKey) else { return nil }
        return try? JSONDecoder().decode(LastSetup.self, from: data)
    }

    func saveLastSetup(_ setup: LastSetup) {
        if let data = try? JSONEncoder().encode(setup) {
            defaults.set(data, forKey: Self.lastSetupKey)
        }
    }
}

/// Decodes to nil instead of failing when one element is garbage.
private nonisolated struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? decoder.singleValueContainer().decode(T.self)
    }
}
