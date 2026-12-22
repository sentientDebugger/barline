import SwiftUI
import Testing
@testable import Barline

/// Writes PNGs of the whole device view at real safe-area sizes.
/// Opt-in: runs only when SNAPSHOT_DIR is set.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] != nil))
struct LayoutSnapshotTests {
    private let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] ?? ""

    private func snap(_ name: String, _ width: CGFloat, _ height: CGFloat, running: Bool = true, legend: Bool = false,
                      configure: (MetronomeModel) -> Void = { _ in }) throws {
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let model = MetronomeModel.preview(running: running)
        // Fill the memory slots and set a sample mix, like the mockups.
        for (slot, bpm) in [120, 96, 72, 140].enumerated() {
            model.setBPM(bpm); model.toggleWrite(); model.hitSlot(slot)
        }
        model.setBPM(120)
        model.toggleWrite(); model.cancelWrite()   // clears the "Stored" hint
        model.setLevel(0.45, for: .eighth)
        configure(model)
        let view = DeviceView(model: model)
            .frame(width: width, height: height)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
            .environment(\.omitsTempoEntryField, true)
            .environment(\.forcesKeyboardLegend, legend)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        let data = try #require(image.pngData())
        try data.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    @Test func sizes() throws {
        try snap("iphone17e-390x763", 390, 763)
        try snap("iphone-promax-440x860", 440, 860)
        try snap("splitview-narrow-320x700", 320, 700)
        try snap("splitview-half-507x1000", 507, 1000)
        try snap("ipad-mini-portrait-744x1113", 744, 1113)
        try snap("ipad-mini-landscape-1133x724", 1133, 724)
        try snap("ipad-13-portrait-1032x1346", 1032, 1346)
        try snap("ipad-13-landscape-1376x1004", 1376, 1004)
        try snap("ipad-11-landscape-1194x814", 1194, 814)
    }

    @Test func states() throws {
        try snap("iphone17e-stopped", 390, 763, running: false)
        try snap("iphone17e-hint", 390, 763, running: false) { $0.toggleWrite() }
    }

    @Test func fiftyBeats() throws {
        for (name, width, height) in [("390x763", 390.0, 763.0), ("320x700", 320, 700), ("1376x1004", 1376, 1004)] {
            try snap("fifty-beats-\(name)", width, height) {
                $0.changeBeats(by: 46)
                $0.setLevel(0, for: .eighth)
                $0.setLevel(0.5, for: .sixteenth)
            }
        }
    }

    @Test func keyboardLegend() throws {
        try snap("ipad-13-landscape-1376x1004-legend", 1376, 1004, legend: true)
        try snap("ipad-mini-landscape-1133x724-legend", 1133, 724, legend: true)
        try snap("ipad-13-portrait-1032x1346-legend", 1032, 1346, legend: true)   // compact: no legend
        try snap("ipad-13-landscape-1376x1004-legend-armed", 1376, 1004, legend: true) { $0.toggleWrite() }
    }
}
