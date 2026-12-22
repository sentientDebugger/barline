import SwiftUI

/// A keycap with a darker lip along its bottom edge. Pressing lowers the
/// cap: the lip shrinks and the label drops with it.
struct KeycapStyle: ButtonStyle {
    var cap: Color = Theme.keycap
    var lip: Color = Theme.keycapLip
    var lipHeight: CGFloat = 3
    var radius: CGFloat = 8
    var lit: Color?

    @Environment(\.unitScale) private var u

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let lipH = (pressed ? 1 : lipHeight) * u
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(y: pressed ? (lipHeight - 1) * u / 2 : 0)
            .background {
                ZStack(alignment: .top) {
                    lip
                    cap.padding(.bottom, lipH)
                }
                .clipShape(RoundedRectangle(cornerRadius: radius * u, style: .continuous))
            }
            .shadow(color: lit?.opacity(0.55) ?? .clear, radius: 7 * u)
            .contentShape(Rectangle())
            .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, new in new }
    }
}

extension ButtonStyle where Self == KeycapStyle {
    /// Cream keycap.
    static var keycap: KeycapStyle { KeycapStyle() }
    /// Dark key (WRITE).
    static func darkKey(armed: Bool = false) -> KeycapStyle {
        KeycapStyle(cap: armed ? Theme.darkKeyArmed : Theme.darkKey, lip: Theme.darkKeyLip,
                    lit: armed ? Theme.indicatorOn : nil)
    }
    /// Red transport key.
    static func startKey(radius: CGFloat = 10) -> KeycapStyle {
        KeycapStyle(cap: Theme.startKey, lip: Theme.startKeyLip, lipHeight: 4, radius: radius)
    }
}

/// A cream key with a text title: "-10", "+1", "TAP".
struct KeyButton: View {
    enum Face { case numeric, caps }

    let title: String
    var face: Face = .numeric
    var height: CGFloat = 44
    var accessibilityName: String?
    let action: () -> Void

    @Environment(\.unitScale) private var u

    init(_ title: String, face: Face = .numeric, height: CGFloat = 44,
         accessibilityName: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.face = face
        self.height = height
        self.accessibilityName = accessibilityName
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                switch face {
                case .numeric: Text(title).digits(size: 15)
                case .caps: Text(title).capsLabel(size: 15, tracking: 3, weight: .bold)
                }
            }
            .foregroundStyle(Theme.keyInk)
            .lineLimit(1)
        }
        .buttonStyle(.keycap)
        .frame(height: height * u)
        .accessibilityLabel(accessibilityName ?? title)
    }
}

/// A cream key with a small lamp and ON/OFF text (ACCENT, MUTE).
struct LampKey: View {
    let title: String
    let isOn: Bool
    var height: CGFloat = 44
    let action: () -> Void

    @Environment(\.unitScale) private var u

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8 * u) {
                Circle()
                    .fill(isOn ? Theme.indicatorOn : Theme.indicatorOff)
                    .frame(width: 9 * u, height: 9 * u)
                    .shadow(color: isOn ? Theme.indicatorOn.opacity(0.7) : .clear, radius: 3 * u)
                Text(isOn ? "ON" : "OFF")
                    .capsLabel(size: 14, tracking: 1.5, weight: .bold)
                    .foregroundStyle(Theme.keyInk)
            }
        }
        .buttonStyle(.keycap)
        .frame(height: height * u)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// The red START / STOP key.
struct TransportKey: View {
    let isRunning: Bool
    var height: CGFloat = 54
    let action: () -> Void

    @Environment(\.unitScale) private var u

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10 * u) {
                glyph
                    .frame(width: 14 * u, height: 14 * u)
                Text(isRunning ? "STOP" : "START")
                    .capsLabel(size: 18, tracking: 4, weight: .bold)
            }
            .foregroundStyle(Theme.startInk)
        }
        .buttonStyle(.startKey())
        .frame(height: height * u)
        .accessibilityLabel(isRunning ? "Stop" : "Start")
    }

    @ViewBuilder private var glyph: some View {
        if isRunning {
            RoundedRectangle(cornerRadius: 2 * u).fill(Theme.startInk).padding(1 * u)
        } else {
            PlayTriangle().fill(Theme.startInk).padding(.leading, 1 * u)
        }
    }
}

private struct PlayTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Dark well with - digit +.
struct BeatsStepper: View {
    let beats: Int
    var range: ClosedRange<Int> = MetronomeModel.beatsRange
    var height: CGFloat = 44
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    @Environment(\.unitScale) private var u
    @State private var ticks = 0

    var body: some View {
        HStack(spacing: 0) {
            stepButton("\u{2212}", name: "Fewer beats", enabled: beats > range.lowerBound, action: onDecrement)
            Text("\(beats)")
                .digits(size: 22)
                .foregroundStyle(Theme.title)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Beats per bar")
                .accessibilityValue("\(beats)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: if beats < range.upperBound { onIncrement() }
                    case .decrement: if beats > range.lowerBound { onDecrement() }
                    @unknown default: break
                    }
                }
            stepButton("+", name: "More beats", enabled: beats < range.upperBound, action: onIncrement)
        }
        .frame(height: height * u)
        .background(Theme.knobBody, in: RoundedRectangle(cornerRadius: 8 * u, style: .continuous))
        .sensoryFeedback(.impact(weight: .light), trigger: ticks)
    }

    private func stepButton(_ glyph: String, name: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button {
            ticks += 1
            action()
        } label: {
            Text(glyph)
                .font(.system(size: 20 * u, weight: .regular))
                .foregroundStyle(Theme.labelInk.opacity(enabled ? 1 : 0.35))
                .frame(width: max(44, height) * u, height: height * u)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(name)
        .disabled(!enabled)
    }
}

#Preview("Keys") {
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
        TransportKey(isRunning: false) {}
        TransportKey(isRunning: true) {}
    }
    .padding(18)
    .frame(width: 390)
    .background(Theme.panel)
}
