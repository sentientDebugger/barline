import SwiftUI

/// The phone layout (iPhone, iPad portrait, Split View). Built at a reference
/// width of 390 design points, including its 18 pt side padding.
struct CompactLayout: View {
    let model: MetronomeModel
    @Binding var isEditingTempo: Bool
    let onAbout: () -> Void

    @Environment(\.unitScale) private var u

    static let referenceWidth: CGFloat = 390
    /// Measured content height at unitScale 1; the layout re-measures at runtime.
    static let referenceHeight: CGFloat = 754

    var body: some View {
        VStack(spacing: 11 * u) {
            PanelHeader(model: model, onAbout: onAbout)
            LiveMeter(model: model)
            tempoRow
            BeatsAccentMute(model: model)
            LevelRow(model: model)
            WiredMemory(model: model)
            TransportKey(isRunning: model.isRunning) { model.toggleTransport() }
        }
        .padding(.horizontal, 18 * u)
        .padding(.vertical, 6 * u)
        .frame(width: Self.referenceWidth * u)
    }

    private var tempoRow: some View {
        HStack(spacing: 16 * u) {
            TempoKnob(bpm: model.bpm, diameter: 140) { model.nudge($0) }
            VStack(alignment: .leading, spacing: 8 * u) {
                DrumCounter(bpm: model.bpm, isEditing: $isEditingTempo,
                            onLiveChange: { model.setBPM($0) }, onCommit: { model.setBPM($0) })
                NudgeKeys(model: model)
                KeyButton("TAP", face: .caps, accessibilityName: "Tap tempo") { model.tap() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#if DEBUG
#Preview("Compact", traits: .fixedLayout(width: 390, height: 780)) {
    DeviceView(model: .preview(running: true))
}
#endif
