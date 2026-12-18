import Foundation
import Observation
import os
import QuartzCore

@Observable
@MainActor
final class MetronomeModel {
    // Read-only state
    private(set) var bpm = 120
    private(set) var beatsPerBar = 4
    private(set) var accentOn = true
    private(set) var muted = false
    private(set) var backlit = true
    private(set) var isRunning = false
    private(set) var levels = Levels()
    private(set) var presets: [Preset?] = Array(repeating: nil, count: SettingsStore.slotCount)
    private(set) var writeArmed = false
    private(set) var memoryHint = ""

    @ObservationIgnored private let engine: MetronomeEngine
    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let hintDuration: Duration
    @ObservationIgnored private var barResetToken = 0
    @ObservationIgnored private var tapTempo = TapTempo()
    @ObservationIgnored private var hintTask: Task<Void, Never>?

    static let audioUnavailableHint = "Audio unavailable"
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "barline", category: "audio")

    static let armedHint = "Pick a slot to store the current setup"

    init(engine: MetronomeEngine, store: SettingsStore, hintDuration: Duration = .milliseconds(1600)) {
        self.engine = engine
        self.store = store
        self.hintDuration = hintDuration
        presets = store.loadPresets()
        if let saved = store.loadLastSetup() {
            bpm = Self.clampBPM(saved.bpm)
            beatsPerBar = Self.clampBeats(saved.beats)
            accentOn = saved.accent
            levels = Self.clamped(saved.levels)
            backlit = saved.backlit
        }
        engine.onStop = { [weak self] reason in
            guard let self else { return }
            self.isRunning = false
            if reason == .failure {
                Self.log.error("Audio engine stopped with a failure")
                self.flashHint(Self.audioUnavailableHint)
            }
        }
    }

    var subdivisionName: String {
        var on: [String] = []
        if levels.eighth > 0 { on.append("8TH") }
        if levels.triplet > 0 { on.append("TRIP") }
        if levels.sixteenth > 0 { on.append("16TH") }
        if on.isEmpty { return "OFF" }
        return on.count > 1 ? "MIX" : on[0]
    }

    // MARK: Tempo

    func setBPM(_ value: Int) {
        let v = Self.clampBPM(value)
        guard v != bpm else { return }
        bpm = v
        changed()
    }

    func nudge(_ delta: Int) {
        setBPM(bpm + delta)
    }

    func tap(at time: TimeInterval = CACurrentMediaTime()) {
        guard let raw = tapTempo.tap(at: time) else { return }
        setBPM(Self.clampBPM(raw))
    }

    func changeBeats(by delta: Int) {
        beatsPerBar = Self.clampBeats(beatsPerBar + delta)
        barResetToken &+= 1
        changed()
    }

    // MARK: Levels and toggles

    func setLevel(_ value: Double, for fader: Fader) {
        let v = min(1, max(0, value))
        switch fader {
        case .accent: levels.accent = v
        case .beat: levels.beat = v
        case .eighth: levels.eighth = v
        case .triplet: levels.triplet = v
        case .sixteenth: levels.sixteenth = v
        case .master: levels.master = v
        }
        changed()
    }

    func toggleAccent() {
        accentOn.toggle()
        changed()
    }

    func toggleMute() {
        muted.toggle()
        changed()
    }

    func toggleLight() {
        backlit.toggle()
        changed()
    }

    /// Resets tempo, beats, accent, mute and levels; leaves the light setting alone.
    func reset() {
        bpm = 120
        beatsPerBar = 4
        barResetToken &+= 1
        accentOn = true
        muted = false
        levels = Levels()
        changed()
    }

    // MARK: Memory

    func toggleWrite() {
        setWrite(!writeArmed)
    }

    func cancelWrite() {
        if writeArmed { setWrite(false) }
    }

    func hitSlot(_ index: Int) {
        guard presets.indices.contains(index) else { return }
        let n = index + 1
        if writeArmed {
            presets[index] = Preset(bpm: bpm, beats: beatsPerBar, accent: accentOn, levels: levels)
            store.savePresets(presets)
            setWrite(false)
            flashHint("Stored to M\(n)")
        } else if let p = presets[index] {
            bpm = Self.clampBPM(p.bpm)
            beatsPerBar = Self.clampBeats(p.beats)
            accentOn = p.accent
            levels = Self.clamped(p.levels)
            barResetToken &+= 1
            changed()
            flashHint("Recalled M\(n)")
        } else {
            flashHint("M\(n) is empty \u{2014} press WRITE first")
        }
    }

    // MARK: Transport

    func start() {
        guard !isRunning else { return }
        do {
            try engine.start(with: parameters)
            isRunning = true
        } catch {
            isRunning = false
            Self.log.error("Audio engine failed to start: \(error.localizedDescription, privacy: .public)")
            flashHint(Self.audioUnavailableHint)
        }
    }

    func stop() {
        engine.stop()
        isRunning = false
    }

    func toggleTransport() {
        isRunning ? stop() : start()
    }

    // MARK: Visuals

    func pendulum(at now: TimeInterval) -> PendulumState {
        guard isRunning else { return .off }
        return PendulumClock.state(beat: engine.currentBeat(at: now), now: now)
    }

    // MARK: Internals

    private var parameters: EngineParameters {
        EngineParameters(bpm: bpm, beatsPerBar: beatsPerBar, accentOn: accentOn,
                         muted: muted, levels: levels, barResetToken: barResetToken)
    }

    private func changed() {
        store.saveLastSetup(LastSetup(bpm: bpm, beats: beatsPerBar, accent: accentOn,
                                      levels: levels, backlit: backlit))
        if isRunning { engine.update(parameters) }
    }

    private func setWrite(_ on: Bool) {
        writeArmed = on
        hintTask?.cancel()
        memoryHint = on ? Self.armedHint : ""
    }

    private func flashHint(_ text: String) {
        hintTask?.cancel()
        memoryHint = text
        let duration = hintDuration
        hintTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self, !self.writeArmed else { return }
            self.memoryHint = ""
        }
    }

    private static func clampBPM(_ v: Int) -> Int { min(250, max(30, v)) }
    private static func clampBPM(_ v: Double) -> Int { Int(min(250, max(30, v.rounded()))) }
    private static func clampBeats(_ v: Int) -> Int { min(9, max(1, v)) }
    private static func clamped(_ l: Levels) -> Levels {
        func c(_ x: Double) -> Double { x.isNaN ? 0 : min(1, max(0, x)) }
        return Levels(accent: c(l.accent), beat: c(l.beat), eighth: c(l.eighth),
                      triplet: c(l.triplet), sixteenth: c(l.sixteenth), master: c(l.master))
    }
}
