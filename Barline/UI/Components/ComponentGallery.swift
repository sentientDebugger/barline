import SwiftUI

/// Every component on the panel, arranged like the phone layout. Used for
/// previews and snapshots; the real layouts live elsewhere.
struct ComponentGallery: View {
    @State private var bpm = 120
    @State private var beats = 4
    @State private var accentOn = true
    @State private var muted = false
    @State private var running = true
    @State private var writeArmed = false
    @State private var levels: [Double] = [1, 1, 0.45, 0, 0, 0.8]
    @State private var editing = false

    private let presets: [Preset?] = {
        func p(_ bpm: Int) -> Preset { Preset(bpm: bpm, beats: 4, accent: true, levels: Levels()) }
        return [p(120), p(96), p(72), p(140), nil, nil, nil, nil]
    }()
    private let captions = ["Accent", "Beat", "8th", "Trip", "16th", "Master"]

    var body: some View {
        VStack(spacing: 14) {
            MeterView(swing: 0.278, lit: true) {
                HStack {
                    BeatLamps(count: beats, current: 1, flash: false, accentOn: accentOn)
                    Spacer()
                    CapLabel("\(beats) beats \u{00B7} 8th", color: Theme.labelMuted)
                }
                .padding(.horizontal, 6)
                .frame(height: 22)
            }

            HStack(spacing: 16) {
                TempoKnob(bpm: bpm) { bpm = min(250, max(30, bpm + $0)) }
                VStack(alignment: .leading, spacing: 8) {
                    DrumCounter(bpm: bpm, isEditing: $editing,
                                onLiveChange: { bpm = $0 }, onCommit: { bpm = $0 })
                    HStack(spacing: 6) {
                        ForEach([-10, -1, 1, 10], id: \.self) { d in
                            KeyButton(d < 0 ? "\u{2212}\(-d)" : "+\(d)") { bpm = min(250, max(30, bpm + d)) }
                        }
                    }
                    KeyButton("TAP", face: .caps) {}
                }
            }

            GeometryReader { proxy in
                let unit = (proxy.size.width - 20) / 3.6
                HStack(alignment: .top, spacing: 10) {
                    labeled("Beats") {
                        BeatsStepper(beats: beats,
                                     onDecrement: { beats = max(MetronomeModel.beatsRange.lowerBound, beats - 1) },
                                     onIncrement: { beats = min(MetronomeModel.beatsRange.upperBound, beats + 1) })
                    }
                    .frame(width: unit * 1.6)
                    labeled("Accent") { LampKey(title: "Accent", isOn: accentOn) { accentOn.toggle() } }
                        .frame(width: unit)
                    labeled("Mute") { LampKey(title: "Mute", isOn: muted) { muted.toggle() } }
                        .frame(width: unit)
                }
            }
            .frame(height: 62)

            HStack(alignment: .top, spacing: 6) {
                ForEach(0..<6, id: \.self) { i in
                    LevelKnob(value: levels[i], label: captions[i], cream: i == 5) { levels[i] = $0 }
                        .frame(maxWidth: .infinity)
                }
            }

            MemoryKeys(presets: presets, writeArmed: writeArmed,
                       onWrite: { writeArmed.toggle() }, onSlot: { _ in writeArmed = false })

            TransportKey(isRunning: running) { running.toggle() }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(width: 390)
        .background(Theme.panel)
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            CapLabel(title)
            content()
        }
    }
}

#Preview("Gallery") {
    ScrollView { ComponentGallery() }
        .background(Theme.panel)
}
