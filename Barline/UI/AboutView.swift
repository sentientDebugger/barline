import SwiftUI

/// The About sheet, sized to its content.
struct AboutView: View {
    let onClose: () -> Void

    @State private var contentHeight: CGFloat = 330

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("BARLINE")
                    .capsLabel(size: 21, tracking: 4, weight: .bold)
                    .foregroundStyle(Theme.title)
                    .accessibilityAddTraits(.isHeader)
                Text(version)
                    .digits(size: 13, weight: .regular)
                    .foregroundStyle(Theme.labelMuted)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                VStack(alignment: .leading, spacing: 12) {
                    Text("A metronome with a mixable click: blend accents, beats and subdivisions at their own levels.")
                    Text("Barline collects no data. It has no accounts, analytics, ads or network access.")
                    Text("Open source under the MIT License.")
                }
                .font(.system(size: 14))
                .lineSpacing(3)
                .foregroundStyle(Theme.labelInk)
                .fixedSize(horizontal: false, vertical: true)

                Button(action: onClose) {
                    Text("CLOSE")
                        .capsLabel(size: 14, tracking: 2, weight: .bold)
                        .foregroundStyle(Theme.keyInk)
                }
                .buttonStyle(.keycap)
                .frame(height: 44)
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityLabel("Close")
                .padding(.top, 22)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .background(Theme.panel)
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.panel)
        .environment(\.unitScale, 1)
        .preferredColorScheme(.dark)
    }
}

#Preview("About") {
    Color.clear.sheet(isPresented: .constant(true)) { AboutView {} }
}
