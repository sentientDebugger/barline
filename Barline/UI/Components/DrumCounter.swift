import SwiftUI

extension EnvironmentValues {
    /// Leaves out the platform text field, which `ImageRenderer` cannot draw
    /// (it paints a placeholder glyph). Snapshot tests set this.
    @Entry var omitsTempoEntryField = false
}

/// The mechanical drum counter showing the tempo, with a BPM label. Tap it
/// to type a tempo: the windows then show the typed digits, applied live
/// while they are in range and clamped when typing ends.
struct DrumCounter: View {
    let bpm: Int
    /// True while the number pad is up. Two-way: set it to start or end entry.
    @Binding var isEditing: Bool
    let onLiveChange: (Int) -> Void
    let onCommit: (Int) -> Void

    @Environment(\.unitScale) private var u
    @Environment(\.omitsTempoEntryField) private var omitsField
    @FocusState private var focused: Bool
    @State private var text = ""
    /// True once the software keyboard has appeared for the current focus.
    @State private var keyboardShown = false

    init(bpm: Int, isEditing: Binding<Bool> = .constant(false),
         onLiveChange: @escaping (Int) -> Void, onCommit: @escaping (Int) -> Void) {
        self.bpm = bpm
        _isEditing = isEditing
        self.onLiveChange = onLiveChange
        self.onCommit = onCommit
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 4 * u) {
            // The real field sits on top of the windows with transparent text, so a
            // tap reaches it natively and brings up the number pad.
            drums
                .accessibilityHidden(true)
                .overlay { if !omitsField { entryField } }
            CapLabel("BPM")
                .padding(.leading, 6 * u)
                .padding(.bottom, 4 * u)
                .accessibilityHidden(true)
        }
        .onChange(of: focused) { _, now in
            keyboardShown = false
            if now { text = "" } else { commit() }
            if isEditing != now { isEditing = now }
        }
        .onChange(of: isEditing) { _, want in
            if focused != want { focused = want }
        }
        // On iPad the docked keyboard's hide-keyboard key dismisses the keyboard without
        // resigning the field, so a hide while focused ends editing and commits.
        // `keyboardShown` stops this from firing for a hide that arrives before the
        // keyboard has appeared.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            if focused { keyboardShown = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            if focused && keyboardShown { focused = false }
        }
    }

    /// iPad does not use `.numberPad`: its popover swallows the first tap outside it,
    /// including a tap on Done, and posts no keyboard notifications. The docked
    /// keyboard opens on its number layer; other characters are dropped by
    /// `TempoInput.normalizedDigits`.
    private static var keyboardType: UIKeyboardType {
        UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad
    }

    private var shown: String {
        if focused { return text.isEmpty ? String(bpm) : text }
        return String(bpm)
    }

    private var drums: some View {
        let chars = Array(shown)
        let placeholder = focused && text.isEmpty
        return HStack(spacing: 4 * u) {
            ForEach(0..<3, id: \.self) { slot in
                let idx = slot - (3 - chars.count)
                DrumWindow(character: idx >= 0 ? chars[idx] : nil, dim: placeholder, active: focused)
            }
        }
    }

    /// Field that owns the keyboard; its text and caret are invisible because the windows show the digits.
    private var entryField: some View {
        TextField("", text: $text)
            .focused($focused)
            .keyboardType(Self.keyboardType)
            .foregroundStyle(.clear)
            .tint(.clear)
            .multilineTextAlignment(.trailing)
            .submitLabel(.done)
            .onSubmit { focused = false }
            .contentShape(Rectangle())
            .accessibilityLabel("Tempo entry")
            .accessibilityValue("\(bpm) BPM")
            .accessibilityHint("Double tap to type a tempo")
            .onChange(of: text) { _, new in
                let digits = TempoInput.normalizedDigits(new)
                if digits != new { text = digits; return }
                if let v = Int(digits), (30...250).contains(v) { onLiveChange(v) }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
    }

    private func commit() {
        let v = TempoInput.committedBPM(text, fallback: bpm)
        text = ""
        onCommit(v)
    }
}

private struct DrumWindow: View {
    let character: Character?
    var dim = false
    var active = false

    @Environment(\.unitScale) private var u

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6 * u, style: .continuous)
        ZStack {
            LinearGradient(stops: [.init(color: Theme.drumTop, location: 0),
                                   .init(color: Theme.drumTop, location: 0.5),
                                   .init(color: Theme.drumBottom, location: 0.5),
                                   .init(color: Theme.drumBottom, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            if let character {
                Text(String(character))
                    .digits(size: 38)
                    .foregroundStyle(Theme.drumDigit.opacity(dim ? 0.45 : 1))
            }
        }
        .frame(width: 40 * u, height: 52 * u)
        .clipShape(shape)
        .overlay { if active { shape.strokeBorder(Theme.labelMuted.opacity(0.6), lineWidth: 1.5 * u) } }
    }
}

private struct DrumPreview: View {
    @State var bpm = 120
    @State var editing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DrumCounter(bpm: bpm, isEditing: $editing, onLiveChange: { bpm = $0 }, onCommit: { bpm = $0 })
            DrumCounter(bpm: 96, onLiveChange: { _ in }, onCommit: { _ in })
            Text(editing ? "typing" : "idle").foregroundStyle(Theme.labelMuted)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel)
    }
}

#Preview("Drum counter") { DrumPreview() }
