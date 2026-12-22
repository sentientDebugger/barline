import SwiftUI

/// The needle meter: a dark bezel around a cream face with a tick arc, a
/// "BEAT" legend and a red needle. `swing` is the needle position across the
/// scale (0 = left end, 1 = right end); nil rests it straight up. `footer`
/// sits inside the bezel under the face (the beat lamps and status text).
struct MeterView<Footer: View>: View {
    let swing: Double?
    let lit: Bool
    var faceHeight: CGFloat = 150
    @ViewBuilder var footer: Footer

    @Environment(\.unitScale) private var u

    var body: some View {
        VStack(spacing: 8 * u) {
            MeterFace(swing: swing, lit: lit)
                .frame(height: faceHeight * u)
                .clipShape(RoundedRectangle(cornerRadius: 9 * u, style: .continuous))
            footer
        }
        .padding(10 * u)
        .background(Theme.bezel, in: RoundedRectangle(cornerRadius: 16 * u, style: .continuous))
    }
}

extension MeterView where Footer == EmptyView {
    init(swing: Double?, lit: Bool, faceHeight: CGFloat = 150) {
        self.init(swing: swing, lit: lit, faceHeight: faceHeight) { EmptyView() }
    }
}

/// The face alone; it scales with its height (150 design points = 1x).
struct MeterFace: View {
    let swing: Double?
    let lit: Bool

    @Environment(\.unitScale) private var u

    /// Needle angle from straight up, in degrees.
    static func needleDegrees(for swing: Double?) -> Double {
        guard let swing else { return 0 }
        return -45 + 90 * min(1, max(0, swing))
    }

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .color(lit ? Theme.meterFaceLit : Theme.meterFaceUnlit))

            // Fitted so the 150 pt phone face and the 320 pt iPad face both match
            // their mockups; never wider than the face allows.
            let k = min((0.7176 * size.height + 10.35) / 118, size.width / 190)
            let pivot = CGPoint(x: size.width / 2, y: size.height - (0.0588 * size.height + 5.18))
            let radius = 118 * k

            func radial(_ degrees: Double, from r0: CGFloat, to r1: CGFloat) -> Path {
                let a = Angle.degrees(degrees).radians
                let dx = CGFloat(sin(a)), dy = -CGFloat(cos(a))
                var p = Path()
                p.move(to: CGPoint(x: pivot.x + dx * r0, y: pivot.y + dy * r0))
                p.addLine(to: CGPoint(x: pivot.x + dx * r1, y: pivot.y + dy * r1))
                return p
            }

            // Tick arc: minor every 5 degrees, major every 15, -45...+45.
            for step in 0...18 {
                let deg = Double(step) * 5 - 45
                if step % 3 == 0 {
                    ctx.stroke(radial(deg, from: radius - 9 * k, to: radius + 9 * k),
                               with: .color(Theme.meterInk), lineWidth: 2.4 * k)
                } else {
                    ctx.stroke(radial(deg, from: radius - 5 * k, to: radius + 5 * k),
                               with: .color(Theme.meterMinorTick), lineWidth: 1.2 * k)
                }
            }

            let legend = Text("BEAT")
                .font(.system(size: 11 * k, weight: .semibold).width(.condensed))
                .tracking(2 * k)
                .foregroundStyle(Theme.meterLabel)
            ctx.draw(legend, at: CGPoint(x: pivot.x, y: pivot.y - 36 * k), anchor: .center)

            ctx.stroke(radial(Self.needleDegrees(for: swing), from: 0, to: 128 * k),
                       with: .color(Theme.needle),
                       style: StrokeStyle(lineWidth: 2.5 * k, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: pivot.x - 8 * k, y: pivot.y - 8 * k, width: 16 * k, height: 16 * k)),
                     with: .color(Theme.meterInk))
            ctx.fill(Path(ellipseIn: CGRect(x: pivot.x - 3 * k, y: pivot.y - 3 * k, width: 6 * k, height: 6 * k)),
                     with: .color(Theme.needle))
        }
        .accessibilityHidden(true)
    }
}

/// One lamp per beat of the bar, at most `maxLamps` in one row; longer bars
/// wrap back to the first lamp. The current beat's lamp stays lit for the whole
/// beat and glows brighter while `flash`. The first lamp is red only when the
/// accent is on, and lights red only on the downbeat.
struct BeatLamps: View {
    static let maxLamps = 10

    struct Lit: Equatable {
        let lamp: Int
        let red: Bool
    }

    /// The lamp lit for 0-based `beat` in a bar of `count` beats; nil for no
    /// beat or one beyond the bar.
    static func lit(beat: Int?, count: Int, accentOn: Bool) -> Lit? {
        guard let beat, beat >= 0, beat < count else { return nil }
        return Lit(lamp: beat % maxLamps, red: beat == 0 && accentOn)
    }

    let count: Int
    let current: Int?
    let flash: Bool
    let accentOn: Bool

    @Environment(\.unitScale) private var u

    private var spacing: CGFloat { max(6, 18 - 2 * CGFloat(max(0, count - 4))) }

    var body: some View {
        let lit = Self.lit(beat: current, count: count, accentOn: accentOn)
        HStack(spacing: spacing * u) {
            ForEach(0..<max(1, min(Self.maxLamps, count)), id: \.self) { i in
                lamp(i, lit: lit)
            }
        }
        .accessibilityHidden(true)
    }

    private func lamp(_ i: Int, lit: Lit?) -> some View {
        let isLit = lit?.lamp == i
        // Unlit, the first lamp keeps its downbeat red; lit, only the downbeat is red.
        let red = isLit ? lit?.red == true : i == 0 && accentOn
        let size = 13 * u
        return Circle()
            .fill(fill(red: red, lit: isLit))
            .overlay {
                if red && !isLit {
                    Circle().strokeBorder(Theme.lampDownbeatRim, lineWidth: 1.5 * u)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: isLit ? (red ? Theme.lampDownbeatGlow : Theme.lampBeatGlow).opacity(flash ? 0.95 : 0.55) : .clear,
                    radius: (flash ? 7 : 4) * u)
    }

    private func fill(red: Bool, lit: Bool) -> Color {
        switch (red, lit) {
        case (true, true): Theme.lampDownbeatLit
        case (true, false): Theme.lampDownbeatUnlit
        case (false, true): Theme.lampBeatLit
        case (false, false): Theme.lampBeatUnlit
        }
    }
}

#Preview("Meter") {
    VStack(spacing: 12) {
        MeterView(swing: 0.278, lit: true) {
            HStack {
                BeatLamps(count: 4, current: 1, flash: false, accentOn: true)
                Spacer()
                CapLabel("4 beats · 8th", color: Theme.labelMuted)
            }
            .padding(.horizontal, 6)
            .frame(height: 22)
        }
        MeterView(swing: nil, lit: false)
    }
    .padding(18)
    .frame(width: 390)
    .background(Theme.panel)
}

#Preview("Lamps") {
    VStack(alignment: .leading, spacing: 14) {
        BeatLamps(count: 4, current: 0, flash: true, accentOn: true)
        BeatLamps(count: 4, current: 2, flash: false, accentOn: true)
        BeatLamps(count: 9, current: 0, flash: false, accentOn: false)
        BeatLamps(count: 9, current: 5, flash: true, accentOn: true)
        BeatLamps(count: 25, current: 10, flash: false, accentOn: true)
        BeatLamps(count: 50, current: 49, flash: true, accentOn: true)
    }
    .padding(24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.bezel)
}
