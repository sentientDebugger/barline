import QuartzCore
import SwiftUI

/// Lays out children in one row with widths in proportion to their weights.
struct WeightedRow: Layout {
    var weights: [CGFloat]
    var spacing: CGFloat

    private func widths(total: CGFloat) -> [CGFloat] {
        let free = max(0, total - spacing * CGFloat(weights.count - 1))
        let sum = weights.reduce(0, +)
        return weights.map { free * $0 / sum }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? 300
        let w = widths(total: total)
        var height: CGFloat = 0
        for (i, s) in subviews.enumerated() where i < w.count {
            height = max(height, s.sizeThatFits(ProposedViewSize(width: w[i], height: nil)).height)
        }
        return CGSize(width: total, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(total: bounds.width)
        var x = bounds.minX
        for (i, s) in subviews.enumerated() where i < w.count {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: w[i], height: bounds.height))
            x += w[i] + spacing
        }
    }
}

extension Levels {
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

extension MetronomeModel {
    /// The meter's status line: the memory hint while there is one, otherwise
    /// "4 BEATS · 8TH" (with "· ACCENT ON" when `includeAccent`). A 0-based
    /// `beat` within the bar counts it off: "1:4 BEATS". The total is the bar
    /// being played (`engineBeats`), which the beat belongs to.
    func statusText(includeAccent: Bool, beat: Int? = nil) -> String {
        if !memoryHint.isEmpty { return memoryHint }
        var text = "\(engineBeats) \(engineBeats == 1 ? "BEAT" : "BEATS")"
        if let beat, beat >= 0, beat < engineBeats { text = "\(beat + 1):" + text }
        if subdivisionName != "OFF" { text += " \u{00B7} \(subdivisionName)" }
        if includeAccent { text += " \u{00B7} ACCENT \(accentOn ? "ON" : "OFF")" }
        return text
    }
}

/// Header: wordmark and the panel light, reset and About buttons.
struct PanelHeader: View {
    let model: MetronomeModel
    var titleSize: CGFloat = 21
    var titleTracking: CGFloat = 4
    var buttonSpacing: CGFloat = 2
    let onAbout: () -> Void

    @Environment(\.unitScale) private var u

    var body: some View {
        HStack {
            Text("BARLINE")
                .capsLabel(size: titleSize, tracking: titleTracking, weight: .bold)
                .foregroundStyle(Theme.title)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: buttonSpacing * u) {
                iconButton(model.backlit ? "lightbulb.fill" : "lightbulb", label: "Panel light",
                           value: model.backlit ? "On" : "Off") { model.toggleLight() }
                iconButton("arrow.counterclockwise", label: "Reset") { model.reset() }
                iconButton("info.circle", label: "About", action: onAbout)
            }
        }
        .frame(height: 44 * u)
    }

    private func iconButton(_ symbol: String, label: String, value: String? = nil,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20 * u, weight: .regular))
                .foregroundStyle(Theme.labelMuted)
                .frame(width: 44 * u, height: 44 * u)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value ?? "")
    }
}

/// The meter with live needle and lamps, driven by the engine's beat times.
struct LiveMeter: View {
    let model: MetronomeModel
    var wide = false

    @Environment(\.unitScale) private var u
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !model.isRunning)) { _ in
            let indicator = model.indicator(at: CACurrentMediaTime())
            let k: CGFloat = wide ? 1.2 : 1
            MeterView(swing: reduceMotion ? nil : indicator.swing, lit: model.backlit,
                      faceHeight: wide ? 320 / k : 150) {
                MeterStrip(model: model, indicator: indicator, wide: wide)
                    .environment(\.unitScale, u)
            }
            .environment(\.unitScale, u * k)
        }
    }
}

/// The beat lamps and status line under the meter face, for one indicator value.
struct MeterStrip: View {
    let model: MetronomeModel
    let indicator: BeatIndicator
    var wide = false

    @Environment(\.unitScale) private var u

    var body: some View {
        HStack {
            BeatLamps(count: model.engineBeats, current: indicator.beatIndex,
                      flash: indicator.flash, accentOn: model.accentOn)
                .environment(\.unitScale, u * (wide ? 1.38 : 1))
            Spacer(minLength: 8 * u)
            CapLabel(model.statusText(includeAccent: wide, beat: indicator.beatIndex), size: wide ? 12 : 11,
                     color: Theme.labelMuted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // VoiceOver reads the steady line, not a label that changes every beat.
                .accessibilityLabel(model.statusText(includeAccent: wide))
        }
        .padding(.horizontal, (wide ? 8 : 6) * u)
        .frame(height: (wide ? 28 : 22) * u)
    }
}

/// Six level knobs wired to the model.
struct LevelRow: View {
    let model: MetronomeModel
    var wide = false

    private static let captions: [Fader: String] = [
        .accent: "Accent", .beat: "Beat", .eighth: "8th", .triplet: "Trip", .sixteenth: "16th", .master: "Master"]
    private static let wideCaptions: [Fader: String] = [
        .accent: "Accent", .beat: "Beat", .eighth: "8th", .triplet: "Triplet", .sixteenth: "16th", .master: "Master"]
    private static let names: [Fader: String] = [
        .accent: "Accent", .beat: "Beat", .eighth: "Eighth", .triplet: "Triplet",
        .sixteenth: "Sixteenth", .master: "Master"]

    var body: some View {
        HStack(alignment: .top, spacing: wide ? 8 : 6) {
            ForEach(Fader.allCases, id: \.self) { fader in
                LevelKnob(value: model.levels[fader],
                          label: (wide ? Self.wideCaptions : Self.captions)[fader] ?? "",
                          cream: fader == .master, showsScale: wide, showsValue: wide,
                          accessibilityName: Self.names[fader]) { model.setLevel($0, for: fader) }
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Memory keys wired to the model.
struct WiredMemory: View {
    let model: MetronomeModel
    var rowHeight: CGFloat = 44
    var spacing: CGFloat = 8

    var body: some View {
        MemoryKeys(presets: model.presets, writeArmed: model.writeArmed, rowHeight: rowHeight, spacing: spacing,
                   onWrite: { model.toggleWrite() }, onSlot: { model.hitSlot($0) })
    }
}

/// -10 / -1 / +1 / +10 keys.
struct NudgeKeys: View {
    let model: MetronomeModel
    var height: CGFloat = 44
    var spacing: CGFloat = 6

    @Environment(\.unitScale) private var u

    var body: some View {
        HStack(spacing: spacing * u) {
            ForEach([-10, -1, 1, 10], id: \.self) { d in
                KeyButton(d < 0 ? "\u{2212}\(-d)" : "+\(d)", height: height,
                          accessibilityName: d < 0 ? "Tempo down \(-d)" : "Tempo up \(d)") { model.nudge(d) }
            }
        }
    }
}

/// A caps label above a control.
struct LabeledControl<Content: View>: View {
    let title: String
    var size: CGFloat = 11
    var spacing: CGFloat = 5
    @ViewBuilder var content: Content

    @Environment(\.unitScale) private var u

    var body: some View {
        VStack(alignment: .leading, spacing: spacing * u) {
            CapLabel(title, size: size, tracking: size * 0.145)
            content
        }
    }
}

/// Beats stepper, ACCENT and MUTE in a 1.6 : 1 : 1 row.
struct BeatsAccentMute: View {
    let model: MetronomeModel
    var scale: CGFloat = 1
    var spacing: CGFloat = 10
    var labelSize: CGFloat = 11

    @Environment(\.unitScale) private var u

    var body: some View {
        WeightedRow(weights: [1.6, 1, 1], spacing: spacing * u) {
            LabeledControl(title: "Beats", size: labelSize) {
                BeatsStepper(beats: model.beatsPerBar,
                             onDecrement: { model.changeBeats(by: -1) },
                             onIncrement: { model.changeBeats(by: 1) })
            }
            LabeledControl(title: "Accent", size: labelSize) {
                LampKey(title: "Accent", isOn: model.accentOn) { model.toggleAccent() }
            }
            LabeledControl(title: "Mute", size: labelSize) {
                LampKey(title: "Mute", isOn: model.muted) { model.toggleMute() }
            }
        }
        .environment(\.unitScale, u * scale)
    }
}
