import SwiftUI

/// The iPad landscape layout, built at the mockup's 1180 point width.
struct WideLayout: View {
    let model: MetronomeModel
    @Binding var isEditingTempo: Bool
    let onAbout: () -> Void

    @Environment(\.unitScale) private var u

    static let referenceWidth: CGFloat = 1180
    /// Measured content height at unitScale 1; the layout re-measures at runtime.
    static let referenceHeight: CGFloat = 744

    var body: some View {
        VStack(spacing: 20 * u) {
            PanelHeader(model: model, titleSize: 24, titleTracking: 5, buttonSpacing: 4, onAbout: onAbout)
            topRow
            bottomRow
        }
        .padding(.horizontal, 40 * u)
        .padding(.top, 28 * u)
        .padding(.bottom, 24 * u)
        .frame(width: Self.referenceWidth * u)
    }

    private var topRow: some View {
        HStack(spacing: 32 * u) {
            LiveMeter(model: model, wide: true)
                .frame(width: 600 * u)
            VStack(spacing: 24 * u) {
                HStack(spacing: 20 * u) {
                    TempoKnob(bpm: model.bpm, diameter: 200) { model.nudge($0) }
                    VStack(alignment: .leading, spacing: 10 * u) {
                        DrumCounter(bpm: model.bpm, isEditing: $isEditingTempo,
                                    onLiveChange: { model.setBPM($0) }, onCommit: { model.setBPM($0) })
                            .environment(\.unitScale, u * 1.4)
                        VStack(spacing: 10 * u) {
                            NudgeKeys(model: model, height: 44, spacing: 8)
                            KeyButton("TAP", face: .caps, accessibilityName: "Tap tempo") { model.tap() }
                        }
                        .environment(\.unitScale, u * 1.18)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                BeatsAccentMute(model: model, scale: 1.18, spacing: 12 / 1.18, labelSize: 12 / 1.18)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: 382 * u)
    }

    private var bottomRow: some View {
        HStack(alignment: .center, spacing: 32 * u) {
            VStack(spacing: 14 * u) {
                HStack {
                    CapLabel("Mix", size: 12, tracking: 1.8)
                    Spacer()
                    CapLabel("Subdivision \(model.subdivisionName)", size: 12, tracking: 1.8, color: Theme.labelMuted)
                }
                LevelRow(model: model, wide: true)
            }
            .padding(.horizontal, 16 * u)
            .padding(.vertical, 18 * u)
            .frame(maxWidth: .infinity)
            .background(Theme.panelInset, in: RoundedRectangle(cornerRadius: 18 * u, style: .continuous))

            VStack(spacing: 12 * u) {
                HStack { CapLabel("Memory", size: 12, tracking: 1.8); Spacer() }
                WiredMemory(model: model, rowHeight: 60 / 1.15, spacing: 10 / 1.15)
                    .environment(\.unitScale, u * 1.15)
                TransportKey(isRunning: model.isRunning, height: 64 / 1.185) { model.toggleTransport() }
                    .environment(\.unitScale, u * 1.185)
                    .padding(.top, 6 * u)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

#if DEBUG
#Preview("Wide", traits: .fixedLayout(width: 1180, height: 820)) {
    DeviceView(model: .preview(running: true))
}
#endif
