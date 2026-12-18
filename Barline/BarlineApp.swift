import SwiftUI

@main
struct BarlineApp: App {
    @State private var model = MetronomeModel(engine: AudioEngine(), store: SettingsStore())

    var body: some Scene {
        WindowGroup {
            PlaceholderView(model: model)
                #if DEBUG
                .task {
                    // Debug-only: `-autostart` launches with the metronome running.
                    if CommandLine.arguments.contains("-autostart") { model.start() }
                }
                #endif
        }
    }
}
