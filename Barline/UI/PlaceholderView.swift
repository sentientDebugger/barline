import QuartzCore
import SwiftUI

/// Temporary, deliberately plain controls so the engine and model can be used
/// and tested on a device while the panel design is built. The real UI
/// replaces this view.
struct PlaceholderView: View {
    let model: MetronomeModel

    var body: some View {
        NavigationStack {
            Form {
                tempoSection
                Section {
                    ForEach(Fader.allCases, id: \.self) { fader in
                        LabeledContent(fader.title) {
                            Slider(value: Binding(get: { model.levels[fader] },
                                                  set: { model.setLevel($0, for: fader) }))
                                .accessibilityLabel("\(fader.title) level")
                        }
                    }
                } header: {
                    Text("Levels · \(model.subdivisionName)")
                }
                memorySection
                Section {
                    Button(model.isRunning ? "Stop" : "Start") { model.toggleTransport() }
                        .font(.headline)
                    Button("Reset", role: .destructive) { model.reset() }
                }
            }
            .navigationTitle("Barline")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of: model.isRunning, initial: true) { _, running in
            UIApplication.shared.isIdleTimerDisabled = running
        }
    }

    private var tempoSection: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                Text("\(model.bpm)")
                    .font(.system(size: 56, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("BPM").foregroundStyle(.secondary)
                Spacer()
                BeatLamps(model: model)
            }
            .accessibilityElement(children: .combine)
            HStack {
                ForEach([-10, -1, 1, 10], id: \.self) { delta in
                    Button(delta > 0 ? "+\(delta)" : "\u{2212}\(-delta)") { model.nudge(delta) }
                        .accessibilityLabel(delta > 0 ? "Tempo up \(delta)" : "Tempo down \(-delta)")
                }
                Spacer()
                Button("Tap") { model.tap() }
            }
            .buttonStyle(.bordered)
            Stepper("Beats per bar: \(model.beatsPerBar)",
                    onIncrement: { model.changeBeats(by: 1) },
                    onDecrement: { model.changeBeats(by: -1) })
            Toggle("Accent", isOn: Binding(get: { model.accentOn }, set: { _ in model.toggleAccent() }))
            Toggle("Mute", isOn: Binding(get: { model.muted }, set: { _ in model.toggleMute() }))
        }
    }

    private var memorySection: some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(0..<SettingsStore.slotCount, id: \.self) { slot in
                    Button { model.hitSlot(slot) } label: {
                        VStack(spacing: 2) {
                            Text("\(slot + 1)").font(.caption).foregroundStyle(.secondary)
                            Text(model.presets[slot].map { "\($0.bpm)" } ?? "\u{2014}")
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(model.presets[slot].map { "Memory \(slot + 1), \($0.bpm) BPM" }
                                        ?? "Memory \(slot + 1), empty")
                }
            }
            Toggle("Write to a slot", isOn: Binding(get: { model.writeArmed }, set: { _ in model.toggleWrite() }))
        } header: {
            Text("Memory")
        } footer: {
            if !model.memoryHint.isEmpty { Text(model.memoryHint) }
        }
    }
}

/// Downbeat and beat lamps, driven by the engine's beat times.
private struct BeatLamps: View {
    let model: MetronomeModel

    var body: some View {
        TimelineView(.animation(paused: !model.isRunning)) { _ in
            let state = model.pendulum(at: CACurrentMediaTime())
            HStack(spacing: 8) {
                Circle().fill(state.downbeatLED ? Color.red : Color.red.opacity(0.2))
                Circle().fill(state.beatLED ? Color.primary : Color.primary.opacity(0.15))
            }
            .frame(width: 44, height: 18)
        }
        .accessibilityHidden(true)
    }
}

private extension Fader {
    var title: String {
        switch self {
        case .accent: "Accent"
        case .beat: "Beat"
        case .eighth: "8th"
        case .triplet: "Triplet"
        case .sixteenth: "16th"
        case .master: "Master"
        }
    }
}

private extension Levels {
    subscript(fader: Fader) -> Double {
        switch fader {
        case .accent: accent
        case .beat: beat
        case .eighth: eighth
        case .triplet: triplet
        case .sixteenth: sixteenth
        case .master: master
        }
    }
}

#Preview {
    PlaceholderView(model: MetronomeModel(engine: PreviewEngine(), store: SettingsStore(
        defaults: UserDefaults(suiteName: "barline.preview") ?? .standard)))
}
