import SwiftUI
import Testing
@testable import Barline

/// Writes PNGs of each component for visual comparison with the mockups.
/// Opt-in: runs only when SNAPSHOT_DIR is set, e.g.
/// `TEST_RUNNER_SNAPSHOT_DIR=/some/dir xcodebuild test ...`.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] != nil))
struct ComponentSnapshotTests {
    private let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] ?? ""
    private let cleaner = SuiteCleaner()

    private func snap<V: View>(_ name: String, scale: CGFloat = 1, background: Color? = nil,
                               padding: CGFloat = 16, @ViewBuilder _ content: () -> V) throws {
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let view = content()
            .environment(\.unitScale, scale)
            .padding(padding)
            .background(background ?? Theme.panel)
            .environment(\.colorScheme, .dark)
            .environment(\.omitsTempoEntryField, true)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        let data = try #require(image.pngData())
        try data.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    private func preset(_ bpm: Int) -> Preset { Preset(bpm: bpm, beats: 4, accent: true, levels: Levels()) }

    @Test func gallery() throws {
        try snap("gallery", padding: 0) { ComponentGallery() }
    }

    @Test func meter() throws {
        try snap("meter") {
            VStack(spacing: 10) {
                MeterView(swing: nil, lit: true).frame(width: 354)
                MeterView(swing: 0, lit: true).frame(width: 354)
                MeterView(swing: 0.3, lit: true).frame(width: 354)
                MeterView(swing: 1, lit: true).frame(width: 354)
                MeterView(swing: 0.3, lit: false).frame(width: 354)
            }
        }
        try snap("meter-large", scale: 1) {
            MeterView(swing: 0.278, lit: true, faceHeight: 320).frame(width: 600)
        }
    }

    @Test func lamps() throws {
        try snap("lamps", background: Theme.bezel) {
            VStack(alignment: .leading, spacing: 12) {
                BeatLamps(count: 4, current: 0, flash: false, accentOn: true)
                BeatLamps(count: 4, current: 0, flash: true, accentOn: true)
                BeatLamps(count: 4, current: 0, flash: true, accentOn: false)
                BeatLamps(count: 4, current: 2, flash: false, accentOn: true)
                BeatLamps(count: 4, current: nil, flash: false, accentOn: true)
                BeatLamps(count: 9, current: 5, flash: true, accentOn: true)
                BeatLamps(count: 9, current: nil, flash: false, accentOn: false)
            }
        }
    }

    @Test func longBarLamps() throws {
        try snap("lamps-long", background: Theme.bezel) {
            VStack(alignment: .leading, spacing: 12) {
                BeatLamps(count: 10, current: nil, flash: false, accentOn: true)
                BeatLamps(count: 10, current: 9, flash: true, accentOn: true)
                ForEach([25, 50], id: \.self) { count in
                    ForEach([0, 9, 10, count - 1], id: \.self) { beat in
                        HStack {
                            BeatLamps(count: count, current: beat, flash: false, accentOn: true)
                            CapLabel("\(beat + 1) of \(count)", color: Theme.labelMuted)
                        }
                    }
                }
            }
        }
    }

    /// The meter strip as the phone and iPad layouts size it, at 1x.
    @Test func meterStrips() throws {
        let long = Levels(accent: 1, beat: 1, eighth: 0, triplet: 0, sixteenth: 0.5, master: 0.8)
        for wide in [false, true] {
            try snap(wide ? "meter-strip-ipad" : "meter-strip-iphone") {
                VStack(spacing: 10) {
                    // (beats, 0-based current beat); nil is the stopped text.
                    let cases: [(Int, Int?)] = [(4, nil), (4, 0), (4, 3), (9, 8), (10, 9), (11, 10),
                                                (25, 10), (50, nil), (50, 49)]
                    ForEach(cases.indices, id: \.self) { i in
                        let (beats, beat) = cases[i]
                        let model = MetronomeModel(engine: PreviewEngine(),
                                                   store: SettingsStore(defaults: cleaner.makeDefaults()))
                        let _ = {
                            model.changeBeats(by: beats - model.beatsPerBar)
                            model.setLevel(long.sixteenth, for: .sixteenth)
                        }()
                        MeterStrip(model: model,
                                   indicator: BeatIndicator(swing: nil, beatIndex: beat, flash: false), wide: wide)
                            .frame(width: wide ? 580 : 334)
                            .background(Theme.bezel)
                    }
                }
            }
        }
    }

    @Test func knobAndCounter() throws {
        try snap("tempo-knob") {
            HStack(spacing: 12) {
                TempoKnob(bpm: 30) { _ in }
                TempoKnob(bpm: 120) { _ in }
                TempoKnob(bpm: 250) { _ in }
            }
        }
        try snap("tempo-knob-large") { TempoKnob(bpm: 120, diameter: 200) { _ in } }
        try snap("drum-counter") {
            VStack(alignment: .leading, spacing: 12) {
                DrumCounter(bpm: 96, onLiveChange: { _ in }, onCommit: { _ in })
                DrumCounter(bpm: 120, onLiveChange: { _ in }, onCommit: { _ in })
            }
        }
    }

    @Test func keys() throws {
        try snap("keys") {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    KeyButton("\u{2212}10") {}
                    KeyButton("\u{2212}1") {}
                    KeyButton("+1") {}
                    KeyButton("+10") {}
                }
                KeyButton("TAP", face: .caps) {}
                HStack(spacing: 10) {
                    LampKey(title: "Accent", isOn: true) {}
                    LampKey(title: "Mute", isOn: false) {}
                }
                BeatsStepper(beats: 4, onDecrement: {}, onIncrement: {})
            }
            .frame(width: 354)
        }
        try snap("transport") {
            VStack(spacing: 10) {
                TransportKey(isRunning: false) {}
                TransportKey(isRunning: true) {}
            }
            .frame(width: 354)
        }
    }

    @Test func memory() throws {
        let presets: [Preset?] = [preset(120), preset(96), preset(72), preset(140), nil, nil, nil, nil]
        try snap("memory") {
            VStack(spacing: 14) {
                MemoryKeys(presets: presets, writeArmed: false, onWrite: {}, onSlot: { _ in })
                MemoryKeys(presets: presets, writeArmed: true, onWrite: {}, onSlot: { _ in })
            }
            .frame(width: 354)
        }
    }

    @Test func levelKnobs() throws {
        try snap("level-knobs") {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    LevelKnob(value: 0, label: "Trip") { _ in }
                    LevelKnob(value: 0.45, label: "8th") { _ in }
                    LevelKnob(value: 1, label: "Beat") { _ in }
                    LevelKnob(value: 0.8, label: "Master", cream: true) { _ in }
                }
                HStack(spacing: 14) {
                    LevelKnob(value: 0, label: "Trip", showsScale: true, showsValue: true) { _ in }
                    LevelKnob(value: 0.45, label: "8th", showsScale: true, showsValue: true) { _ in }
                    LevelKnob(value: 1, label: "Beat", showsScale: true, showsValue: true) { _ in }
                    LevelKnob(value: 0.8, label: "Master", cream: true, showsScale: true, showsValue: true) { _ in }
                }
            }
        }
    }
}
