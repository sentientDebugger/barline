import SwiftUI

/// WRITE (two rows tall) beside eight memory slots in four columns by two
/// rows. When `writeArmed` the WRITE key glows and every slot shows a red dot.
struct MemoryKeys: View {
    let presets: [Preset?]
    let writeArmed: Bool
    var rowHeight: CGFloat = 44
    var spacing: CGFloat = 8
    let onWrite: () -> Void
    let onSlot: (Int) -> Void

    @Environment(\.unitScale) private var u

    var body: some View {
        GeometryReader { proxy in
            let gap = spacing * u
            let column = (proxy.size.width - 4 * gap) / 5
            HStack(spacing: gap) {
                writeKey.frame(width: column)
                VStack(spacing: gap) {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: gap) {
                            ForEach(row * 4..<row * 4 + 4, id: \.self) { slot($0) }
                        }
                    }
                }
            }
        }
        .frame(height: (2 * rowHeight + spacing) * u)
    }

    private var writeKey: some View {
        Button(action: onWrite) {
            Text("WRITE")
                .capsLabel(size: 14, tracking: 2, weight: .bold)
                .foregroundStyle(writeArmed ? Color(hex: 0xFF9A8C) : Theme.writeText)
        }
        .buttonStyle(.darkKey(armed: writeArmed))
        .accessibilityLabel("Write to memory")
        .accessibilityValue(writeArmed ? "Armed" : "Off")
        .accessibilityAddTraits(.isToggle)
    }

    private func slot(_ index: Int) -> some View {
        let preset = index < presets.count ? presets[index] : nil
        return Button { onSlot(index) } label: {
            VStack(spacing: 0) {
                Text("\(index + 1)")
                    .digits(size: 11)
                    .foregroundStyle(Theme.keyInkMuted)
                if let preset {
                    Text("\(preset.bpm)").digits(size: 15).foregroundStyle(Theme.keyInk)
                } else {
                    Text("\u{2014}").font(.system(size: 15 * u)).foregroundStyle(Theme.keyInkMuted)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                if writeArmed {
                    Circle().fill(Theme.indicatorOn)
                        .frame(width: 6 * u, height: 6 * u)
                        .padding(.top, 5 * u).padding(.trailing, 6 * u)
                }
            }
        }
        .buttonStyle(.keycap)
        .accessibilityLabel(label(index, preset))
    }

    private func label(_ index: Int, _ preset: Preset?) -> String {
        if writeArmed { return "Store in memory \(index + 1)" }
        if let preset { return "Memory \(index + 1), \(preset.bpm) BPM" }
        return "Memory \(index + 1), empty"
    }
}

#Preview("Memory") {
    let p = { (bpm: Int) in Preset(bpm: bpm, beats: 4, accent: true, levels: Levels()) }
    let presets: [Preset?] = [p(120), p(96), p(72), p(140), nil, nil, nil, nil]
    return VStack(spacing: 16) {
        MemoryKeys(presets: presets, writeArmed: false, onWrite: {}, onSlot: { _ in })
        MemoryKeys(presets: presets, writeArmed: true, onWrite: {}, onSlot: { _ in })
    }
    .padding(18)
    .frame(width: 390)
    .background(Theme.panel)
}
