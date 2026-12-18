import SwiftUI

// MARK: - Unit scale

extension EnvironmentValues {
    /// Multiplier applied to every size and font in the panel components.
    /// Components are written in design points (the phone mockup, 1 = 1 pt);
    /// a layout that wants a larger panel sets a larger scale instead of
    /// scaling the whole view tree.
    @Entry var unitScale: CGFloat = 1
}

// MARK: - Palette

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// The colors of the Meter panel: green-grey enamel, cream engraving,
/// black knobs, a red needle.
enum Theme {
    // Enamel panel
    static let panel = Color(hex: 0x3B4A42)
    static let panelInset = Color(hex: 0x34423B)
    static let title = Color(hex: 0xECE6D4)
    static let labelInk = Color(hex: 0xE6E0CF)
    static let labelMuted = Color(hex: 0xC9C2AE)

    // Meter
    static let bezel = Color(hex: 0x1E2622)
    static let meterFaceLit = Color(hex: 0xF1E9D2)
    static let meterFaceUnlit = Color(hex: 0xC9C1A8)
    static let meterInk = Color(hex: 0x2A2723)
    static let meterMinorTick = Color(hex: 0x3A352C)
    static let meterLabel = Color(hex: 0x5A5346)
    static let needle = Color(hex: 0xC8372D)

    // Beat lamps
    static let lampDownbeatUnlit = Color(hex: 0x6B2A22)
    static let lampDownbeatRim = Color(hex: 0x8E3A2F)
    static let lampDownbeatLit = Color(hex: 0xFF5A4A)
    static let lampDownbeatGlow = Color(hex: 0xE5483A)
    static let lampBeatUnlit = Color(hex: 0x4A4A3F)
    static let lampBeatLit = Color(hex: 0xFFF3D1)
    static let lampBeatGlow = Color(hex: 0xFFECBE)

    // Keys
    static let keycap = Color(hex: 0xE9E2CC)
    static let keycapLip = Color(hex: 0xB8AF96)
    static let keyInk = Color(hex: 0x2A2723)
    static let keyInkMuted = Color(hex: 0x5E5748)
    static let darkKey = Color(hex: 0x1A1C1B)
    static let darkKeyLip = Color(hex: 0x0E100F)
    static let darkKeyArmed = Color(hex: 0x2E1F1C)
    static let writeText = Color(hex: 0xF07A6C)
    static let startKey = Color(hex: 0xC8372D)
    static let startKeyLip = Color(hex: 0x8E241C)
    static let startInk = Color(hex: 0xF4EEDC)
    static let indicatorOn = Color(hex: 0xE5483A)
    static let indicatorOff = Color(hex: 0x8A7F6A)

    // Knobs
    static let knobBody = Color(hex: 0x1A1C1B)
    static let knobRim = Color(hex: 0x2E322F)
    static let knobKnurl = Color(hex: 0x343935)
    static let knobInner = Color(hex: 0x232624)
    static let knobPointer = Color(hex: 0xF1E9D2)
    static let knobScale = Color(hex: 0xC9C2AE)

    // Drum counter
    static let drumTop = Color(hex: 0x1F2321)
    static let drumBottom = Color(hex: 0x151817)
    static let drumDigit = Color(hex: 0xF1E9D2)
}

// MARK: - Type

private struct CapsLabelModifier: ViewModifier {
    let size: CGFloat
    let tracking: CGFloat
    let weight: Font.Weight
    @Environment(\.unitScale) private var u

    func body(content: Content) -> some View {
        content
            .font(.system(size: size * u, weight: weight).width(.condensed))
            .tracking(tracking * u)
            .textCase(.uppercase)
    }
}

private struct DigitsModifier: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.unitScale) private var u

    func body(content: Content) -> some View {
        content
            .font(.system(size: size * u, weight: weight).monospacedDigit())
    }
}

extension View {
    /// Engraved caps label: condensed system font, uppercase, tracked.
    func capsLabel(size: CGFloat = 11, tracking: CGFloat = 1.6, weight: Font.Weight = .semibold) -> some View {
        modifier(CapsLabelModifier(size: size, tracking: tracking, weight: weight))
    }

    /// Numerals: system semibold with fixed-width digits.
    func digits(size: CGFloat, weight: Font.Weight = .semibold) -> some View {
        modifier(DigitsModifier(size: size, weight: weight))
    }
}

/// An engraved section label ("BEATS", "MIX", ...).
struct CapLabel: View {
    let text: String
    var size: CGFloat = 11
    var tracking: CGFloat = 1.6
    var color: Color = Theme.labelInk

    init(_ text: String, size: CGFloat = 11, tracking: CGFloat = 1.6, color: Color = Theme.labelInk) {
        self.text = text
        self.size = size
        self.tracking = tracking
        self.color = color
    }

    var body: some View {
        Text(text)
            .capsLabel(size: size, tracking: tracking)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

#Preview("Caps labels") {
    VStack(alignment: .leading, spacing: 8) {
        CapLabel("Beats")
        CapLabel("4 beats · 8th", color: Theme.labelMuted)
        CapLabel("Master", size: 10, tracking: 1)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Theme.panel)
}
