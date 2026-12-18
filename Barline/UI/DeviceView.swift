import GameController
import SwiftUI

extension EnvironmentValues {
    /// Shows the keyboard legend as if a hardware keyboard were connected.
    /// Snapshot tests set it, because no simulator reports a hardware keyboard.
    @Entry var forcesKeyboardLegend = false
}

/// Root view. Picks the wide or compact layout, fits it to the window with
/// `unitScale`, and owns the About sheet, the hardware-keyboard handling and
/// the idle timer.
struct DeviceView: View {
    let model: MetronomeModel

    @State private var showAbout = false
    @State private var hasKeyboard = false
    @State private var isEditingTempo = false
    /// Content heights at scale 1, measured from the laid-out content.
    @State private var wideUnitHeight = WideLayout.referenceHeight
    @State private var compactUnitHeight = CompactLayout.referenceHeight
    @FocusState private var rootFocused: Bool
    @Environment(\.forcesKeyboardLegend) private var forcesLegend

    static let wideMinWidth: CGFloat = 1000
    static let maxScale: CGFloat = 2
    static let compactFloor: CGFloat = 0.85
    static let wideFloor: CGFloat = 0.6
    static let legendHeight: CGFloat = 26

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        GeometryReader { geo in
            let wide = Self.isWide(geo.size)
            let showLegend = Self.showsLegend(size: geo.size, hasKeyboard: hasKeyboard || forcesLegend)
            VStack(spacing: 0) {
                fitted(in: CGSize(width: geo.size.width,
                                  height: geo.size.height - (showLegend ? Self.legendHeight : 0)),
                       wide: wide)
                if showLegend { KeyboardLegend().frame(height: Self.legendHeight) }
            }
        }
        // The number pad may cover the lower keys; the panel must not refit around it.
        .ignoresSafeArea(.keyboard)
        .background { Theme.panel.ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .focusable()
        .focusEffectDisabled()
        .focused($rootFocused)
        .onKeyPress(phases: [.down, .repeat]) { handleKey($0) }
        .sheet(isPresented: $showAbout) { AboutView { showAbout = false } }
        .onChange(of: showAbout) { _, shown in if !shown { rootFocused = true } }
        // `rootFocused` is true while focus is anywhere inside the root, including the
        // tempo field, so it must never be cleared here; only reclaim focus when typing ends.
        .onChange(of: isEditingTempo) { _, editing in if !editing { rootFocused = true } }
        .onChange(of: model.isRunning, initial: true) { _, running in
            UIApplication.shared.isIdleTimerDisabled = running
        }
        .onAppear {
            rootFocused = true
            refreshKeyboard()
        }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidConnect)) { _ in refreshKeyboard() }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidDisconnect)) { _ in refreshKeyboard() }
    }

    // MARK: Fit to window

    static func isWide(_ size: CGSize) -> Bool {
        size.width >= wideMinWidth && size.width >= size.height
    }

    /// The legend appears only on the wide layout, and only with a hardware keyboard.
    static func showsLegend(size: CGSize, hasKeyboard: Bool) -> Bool {
        isWide(size) && hasKeyboard
    }

    /// Scale for the unit-based layout and whether it must scroll vertically.
    /// The width always fits. The floor only limits how far the height may
    /// shrink the layout; below it the layout keeps the floor and scrolls.
    static func fit(size: CGSize, wide: Bool, unitHeight: CGFloat) -> (scale: CGFloat, scroll: Bool) {
        let refWidth = wide ? WideLayout.referenceWidth : CompactLayout.referenceWidth
        let floor = wide ? wideFloor : compactFloor
        let widthScale = size.width / refWidth
        let heightScale = size.height / unitHeight
        let scale = min(widthScale, maxScale, max(heightScale, floor))
        return (scale, heightScale < scale - 1e-9)
    }

    @ViewBuilder
    private func fitted(in size: CGSize, wide: Bool) -> some View {
        let unitHeight = wide ? wideUnitHeight : compactUnitHeight
        let (scale, scroll) = Self.fit(size: size, wide: wide, unitHeight: unitHeight)

        let content = layout(wide: wide)
            .environment(\.unitScale, scale)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                let perUnit = h / scale
                guard perUnit > 100 else { return }
                if wide {
                    if abs(perUnit - wideUnitHeight) > 1 { wideUnitHeight = perUnit }
                } else if abs(perUnit - compactUnitHeight) > 1 {
                    compactUnitHeight = perUnit
                }
            }

        Group {
            if scroll {
                ScrollView { content.frame(maxWidth: .infinity) }
            } else {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: size.width, height: size.height)
        // Switching layouts can destroy a focused tempo field without a focus
        // change, so give focus back to the root for the keyboard shortcuts.
        .onChange(of: LayoutKind(wide: wide, scroll: scroll)) { _, _ in
            isEditingTempo = false
            rootFocused = true
        }
    }

    private struct LayoutKind: Equatable {
        let wide: Bool
        let scroll: Bool
    }

    @ViewBuilder
    private func layout(wide: Bool) -> some View {
        if wide {
            WideLayout(model: model, isEditingTempo: $isEditingTempo) { showAbout = true }
        } else {
            CompactLayout(model: model, isEditingTempo: $isEditingTempo) { showAbout = true }
        }
    }

    // MARK: Hardware keyboard

    private func refreshKeyboard() {
        hasKeyboard = isPad && GCKeyboard.coalesced != nil
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        // Ignored while the tempo entry owns the keyboard.
        guard rootFocused, !isEditingTempo else { return .ignored }
        guard !press.modifiers.contains(.command), !press.modifiers.contains(.control) else { return .ignored }
        let fresh = press.phase == .down
        // While About is open, Escape closes it and every other key is left alone.
        if showAbout {
            guard press.key == .escape else { return .ignored }
            if fresh { showAbout = false }
            return .handled
        }
        switch press.key {
        case .escape:
            guard fresh else { return .handled }
            model.cancelWrite()
            return .handled
        case .upArrow: model.nudge(1); return .handled
        case .downArrow: model.nudge(-1); return .handled
        case .rightArrow: model.nudge(10); return .handled
        case .leftArrow: model.nudge(-10); return .handled
        case .space:
            if fresh { model.toggleTransport() }
            return .handled
        default: break
        }
        guard fresh else { return .ignored }
        switch press.characters.lowercased() {
        case "t": model.tap()
        case "a": model.toggleAccent()
        case "m": model.toggleMute()
        case "w": model.toggleWrite()
        case let c where c.count == 1 && ("1"..."8").contains(c):
            model.hitSlot(Int(c)! - 1)
        default: return .ignored
        }
        return .handled
    }
}

/// One-line key reference, shown on the wide layout while a hardware keyboard is connected.
struct KeyboardLegend: View {
    var body: some View {
        CapLabel("Space start/stop \u{00B7} \u{2191}\u{2193} \u{00B1}1 \u{00B7} \u{2190}\u{2192} \u{00B1}10 \u{00B7} T tap \u{00B7} A accent \u{00B7} M mute \u{00B7} W write \u{00B7} 1\u{2013}8 memory \u{00B7} Esc cancel",
                 size: 11, tracking: 1.4, color: Theme.labelMuted)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

#if DEBUG
extension MetronomeModel {
    /// A silent model with throwaway storage, for previews and layout snapshots.
    static func preview(running: Bool = false) -> MetronomeModel {
        let name = "barline.preview"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        let model = MetronomeModel(engine: PreviewEngine(), store: SettingsStore(defaults: defaults))
        if running { model.start() }
        return model
    }
}

#Preview("iPhone 17e", traits: .fixedLayout(width: 390, height: 763)) {
    DeviceView(model: .preview(running: true))
}

#Preview("iPad landscape", traits: .fixedLayout(width: 1180, height: 820)) {
    DeviceView(model: .preview())
}
#endif
