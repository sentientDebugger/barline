import SwiftUI

/// The black knurled tempo knob with a printed 30...250 scale. Drag around
/// the centre: one BPM per 4 degrees of finger rotation.
struct TempoKnob: View {
    let bpm: Int
    /// Width of the whole knob, scale included.
    var diameter: CGFloat = 140
    let onStep: (Int) -> Void

    @Environment(\.unitScale) private var u
    @State private var knobDrag = TempoKnobDrag()
    @State private var stepCount = 0

    static let range = TempoInput.range
    private static let designWidth: CGFloat = 140
    private static let designHeight: CGFloat = 146
    /// Touches this close to the centre (design points) change nothing.
    private static let deadZone: CGFloat = 18

    /// Pointer angle from straight up for a tempo.
    static func pointerDegrees(for bpm: Int) -> Double {
        let t = Double(min(range.upperBound, max(range.lowerBound, bpm)) - range.lowerBound)
            / Double(range.upperBound - range.lowerBound)
        return -135 + 270 * t
    }

    private var scale: CGFloat { diameter / Self.designWidth * u }

    var body: some View {
        let s = scale
        Canvas { ctx, _ in
            let c = CGPoint(x: 70 * s, y: 70 * s)
            func radial(_ degrees: Double, _ r0: CGFloat, _ r1: CGFloat) -> Path {
                let a = Angle.degrees(degrees).radians
                let dx = CGFloat(sin(a)), dy = -CGFloat(cos(a))
                var p = Path()
                p.move(to: CGPoint(x: c.x + dx * r0, y: c.y + dy * r0))
                p.addLine(to: CGPoint(x: c.x + dx * r1, y: c.y + dy * r1))
                return p
            }
            func disc(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: c.x - r * s, y: c.y - r * s, width: 2 * r * s, height: 2 * r * s))
            }

            // Printed scale: 23 ticks over -135...+135.
            for i in 0..<23 {
                ctx.stroke(radial(-135 + Double(i) * 270 / 22, 62.5 * s, 69.5 * s),
                           with: .color(Theme.knobScale), lineWidth: 1.2 * s)
            }
            ctx.fill(disc(53), with: .color(Theme.knobBody))
            // Knurled rim.
            ctx.stroke(disc(50),
                       with: .color(Theme.knobKnurl),
                       style: StrokeStyle(lineWidth: 5 * s, dash: [1.6 * s, 2.2 * s]))
            ctx.fill(disc(43), with: .color(Theme.knobInner))
            ctx.stroke(radial(Self.pointerDegrees(for: bpm), 14 * s, 40 * s),
                       with: .color(Theme.knobPointer),
                       style: StrokeStyle(lineWidth: 3.5 * s, lineCap: .round))

            let font = Font.system(size: 11 * s, weight: .semibold).width(.condensed)
            ctx.draw(Text("30").font(font).foregroundStyle(Theme.labelInk),
                     at: CGPoint(x: 20 * s, y: 138 * s), anchor: .center)
            ctx.draw(Text("250").font(font).foregroundStyle(Theme.labelInk),
                     at: CGPoint(x: 120 * s, y: 138 * s), anchor: .center)
        }
        .frame(width: Self.designWidth * s, height: Self.designHeight * s)
        .contentShape(Rectangle().path(in: CGRect(x: 0, y: 0, width: Self.designWidth * s, height: Self.designWidth * s)))
        .gesture(drag(center: CGPoint(x: 70 * s, y: 70 * s)))
        .sensoryFeedback(.selection, trigger: stepCount)
        .accessibilityElement()
        .accessibilityLabel("Tempo knob")
        .accessibilityValue("\(bpm) BPM")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if bpm < Self.range.upperBound { onStep(1) }
            case .decrement: if bpm > Self.range.lowerBound { onStep(-1) }
            @unknown default: break
            }
        }
    }

    private func drag(center c: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let steps = knobDrag.steps(at: value.location, start: value.startLocation, center: c,
                                           deadZone: Self.deadZone * scale, bpm: bpm, range: Self.range)
                for step in steps {
                    stepCount += 1
                    onStep(step)
                }
            }
            .onEnded { _ in knobDrag.end() }
    }
}

/// Turns finger positions around the knob's centre into BPM steps: one step per
/// 4 degrees of rotation. Pure, so it can be tested without a gesture.
struct TempoKnobDrag {
    static let degreesPerBPM: Double = 4

    private var origin: CGPoint?
    private var lastAngle: Double?
    private var accum: Double = 0
    private var virtualBPM: Int?

    /// The steps (+1 or -1) to apply for a touch at `point`. `start` is the gesture's
    /// start location: a different one means a new gesture, so the state starts over.
    /// Points inside `deadZone` of `center` change nothing, and leaving it re-seeds the
    /// angle from the point where the finger came out, keeping the running BPM and the
    /// remainder.
    mutating func steps(at point: CGPoint, start: CGPoint, center: CGPoint, deadZone: CGFloat,
                        bpm: Int, range: ClosedRange<Int>) -> [Int] {
        if origin != start {
            origin = start
            lastAngle = nil
            accum = 0
            virtualBPM = bpm
        }
        let dx = point.x - center.x, dy = point.y - center.y
        if (dx * dx + dy * dy).squareRoot() < deadZone {
            lastAngle = nil
            return []
        }
        let angle = atan2(Double(dy), Double(dx)) * 180 / .pi
        guard let last = lastAngle else {
            lastAngle = angle
            return []
        }
        var d = angle - last
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        lastAngle = angle
        accum += d
        var out: [Int] = []
        while abs(accum) >= Self.degreesPerBPM {
            let step = accum > 0 ? 1 : -1
            accum -= Double(step) * Self.degreesPerBPM
            let current = virtualBPM ?? bpm
            let next = min(range.upperBound, max(range.lowerBound, current + step))
            guard next != current else { continue }
            virtualBPM = next
            out.append(step)
        }
        return out
    }

    /// Forget the gesture (called when it ends).
    mutating func end() { self = TempoKnobDrag() }
}

/// A small level knob with a caption. Vertical drag (150 pt for the full
/// range) or VoiceOver adjust. `cream` is the master knob; `showsScale`
/// draws the printed dot arc used by the larger layout.
struct LevelKnob: View {
    let value: Double
    let label: String
    var cream = false
    var showsScale = false
    var showsValue = false
    var accessibilityName: String?
    let onChange: (Double) -> Void

    @Environment(\.unitScale) private var u
    @State private var dragStart: Double?
    @State private var dragOrigin: CGPoint?
    @State private var detent = 0

    static let dragLength: CGFloat = 150

    static func pointerDegrees(for value: Double) -> Double {
        -135 + 270 * min(1, max(0, value))
    }

    private var clamped: Double { min(1, max(0, value)) }
    private var box: CGFloat { showsScale ? 76 : 46 }

    var body: some View {
        VStack(spacing: (showsScale ? 4 : 6) * u) {
            knob
                .frame(width: box * u, height: box * u)
                .contentShape(Rectangle())
                .gesture(drag)
            CapLabel(label, size: showsScale ? 11 : 10, tracking: showsScale ? 1.6 : 1)
            if showsValue {
                Text("\(Int((clamped * 100).rounded()))")
                    .digits(size: 13)
                    .foregroundStyle(Theme.labelMuted)
            }
        }
        .sensoryFeedback(.selection, trigger: detent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityName ?? label)
        .accessibilityValue("\(Int((clamped * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(1, ((clamped + 0.1) * 10).rounded() / 10))
            case .decrement: onChange(max(0, ((clamped - 0.1) * 10).rounded() / 10))
            @unknown default: break
            }
        }
    }

    private var knob: some View {
        let body = cream ? Theme.keycap : Theme.knobBody
        let rim = cream ? Theme.keycapLip : Theme.knobRim
        let pointer = cream ? Theme.keyInk : Theme.knobPointer
        return Canvas { ctx, size in
            let k = size.width / box
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            func radial(_ degrees: Double, _ r0: CGFloat, _ r1: CGFloat) -> Path {
                let a = Angle.degrees(degrees).radians
                let dx = CGFloat(sin(a)), dy = -CGFloat(cos(a))
                var p = Path()
                p.move(to: CGPoint(x: c.x + dx * r0, y: c.y + dy * r0))
                p.addLine(to: CGPoint(x: c.x + dx * r1, y: c.y + dy * r1))
                return p
            }
            let bodyR: CGFloat = showsScale ? 27 : 23
            if showsScale {
                for i in 0..<17 {
                    ctx.stroke(radial(-135 + Double(i) * 270 / 16, 33.5 * k, 38.5 * k),
                               with: .color(Theme.knobScale), lineWidth: 1.2 * k)
                }
            }
            // The 2 pt rim is drawn inside the body's edge.
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - bodyR * k, y: c.y - bodyR * k,
                                            width: 2 * bodyR * k, height: 2 * bodyR * k)), with: .color(body))
            let rimR = (bodyR - 1) * k
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rimR, y: c.y - rimR, width: 2 * rimR, height: 2 * rimR)),
                       with: .color(rim), lineWidth: 2 * k)
            let (r0, r1): (CGFloat, CGFloat) = showsScale ? (9, 23) : (0, 16)
            ctx.stroke(radial(Self.pointerDegrees(for: clamped), r0 * k, r1 * k),
                       with: .color(pointer),
                       style: StrokeStyle(lineWidth: (showsScale ? 2.5 : 2) * k, lineCap: .round))
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                // A new start location means a new gesture, even if the last one never ended.
                if g.startLocation != dragOrigin || dragStart == nil {
                    dragOrigin = g.startLocation
                    dragStart = clamped
                }
                let start = dragStart ?? clamped
                let proposed = start - Double(g.translation.height / (Self.dragLength * u))
                let next = min(1, max(0, proposed))
                guard next != clamped else { return }
                let stop = Int((next * 10).rounded())
                if stop != detent { detent = stop }
                onChange(next)
            }
            .onEnded { _ in dragStart = nil; dragOrigin = nil }
    }
}

private struct KnobsPreview: View {
    @State var bpm = 120
    @State var level = 0.45
    var body: some View {
        VStack(spacing: 14) {
            TempoKnob(bpm: bpm) { bpm = min(250, max(30, bpm + $0)) }
            HStack(spacing: 10) {
                LevelKnob(value: 0, label: "Trip") { _ in }
                LevelKnob(value: level, label: "8th") { level = $0 }
                LevelKnob(value: 1, label: "Beat") { _ in }
                LevelKnob(value: 0.8, label: "Master", cream: true) { _ in }
            }
            HStack(spacing: 10) {
                LevelKnob(value: 0.45, label: "8th", showsScale: true, showsValue: true) { _ in }
                LevelKnob(value: 0.8, label: "Master", cream: true, showsScale: true, showsValue: true) { _ in }
            }
        }
        .padding(18)
        .frame(width: 390)
        .background(Theme.panel)
    }
}

#Preview("Knobs") { KnobsPreview() }
