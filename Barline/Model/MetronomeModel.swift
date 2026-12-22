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
    @ObservationIgnored private let beatsSettleDelay: Duration
    @ObservationIgnored private var barResetToken = 0
    /// The beat count the engine is given. It trails `beatsPerBar` while quick
    /// changes settle, so the engine never sees a new count without a bar restart.
    @ObservationIgnored private var engineBeats = 4
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    /// True when `beatsPerBar` changed again after the last bar restart.
    @ObservationIgnored private var beatsPending = false
    @ObservationIgnored private var tapTempo = TapTempo()
    @ObservationIgnored private var hintTask: Task<Void, Never>?

    static let audioUnavailableHint = "Audio unavailable"
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "barline", category: "audio")

    static let armedHint = "Pick a slot to store"
    static let beatsRange = 1...50

    init(engine: MetronomeEngine, store: SettingsStore, hintDuration: Duration = .milliseconds(1600),
         beatsSettleDelay: Duration = .milliseconds(600)) {
        self.engine = engine
        self.store = store
        self.hintDuration = hintDuration
        self.beatsSettleDelay = beatsSettleDelay
        presets = store.loadPresets()
        if let saved = store.loadLastSetup() {
            bpm = Self.clampBPM(saved.bpm)
            beatsPerBar = Self.clampBeats(saved.beats)
            accentOn = saved.accent
            levels = Self.clamped(saved.levels)
            backlit = saved.backlit
        }
        engineBeats = beatsPerBar
        engine.onStop = { [weak self] reason in
            guard let self else { return }
            self.isRunning = false
            self.cancelSettle()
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

    /// While running, the first change restarts the bar at once. Changes that
    /// follow quickly (a held stepper) reach the engine together, with one more
    /// restart, once they stop for `beatsSettleDelay`. That delay must outlast
    /// the stepper's slowest repeat interval (0.5 s).
    func changeBeats(by delta: Int) {
        let v = Self.clampBeats(beatsPerBar + delta)
        guard v != beatsPerBar else { return }
        beatsPerBar = v
        guard isRunning else {
            restartBar()
            changed()
            return
        }
        if settleTask == nil {
            restartBar()
            changed()
        } else {
            beatsPending = true
            save()          // the engine hears about it once the changes settle
        }
        scheduleSettle()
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
        restartBar()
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
            restartBar()
            changed()
            flashHint("Recalled M\(n)")
        } else {
            flashHint("M\(n) is empty \u{2014} press WRITE first")
        }
    }

    // MARK: Transport

    func start() {
        guard !isRunning else { return }
        cancelSettle()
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
        cancelSettle()
    }

    func toggleTransport() {
        isRunning ? stop() : start()
    }

    // MARK: Visuals

    func indicator(at now: TimeInterval) -> BeatIndicator {
        guard isRunning else { return .rest }
        return BeatClock.state(beat: engine.currentBeat(at: now), now: now)
    }

    // MARK: Internals

    private var parameters: EngineParameters {
        EngineParameters(bpm: bpm, beatsPerBar: engineBeats, accentOn: accentOn,
                         muted: muted, levels: levels, barResetToken: barResetToken)
    }

    private func save() {
        store.saveLastSetup(LastSetup(bpm: bpm, beats: beatsPerBar, accent: accentOn,
                                      levels: levels, backlit: backlit))
    }

    private func changed() {
        save()
        if isRunning { engine.update(parameters) }
    }

    /// Gives the engine the displayed beat count and restarts the bar, dropping
    /// anything still waiting to settle. The caller sends the parameters.
    private func restartBar() {
        cancelSettle()
        barResetToken &+= 1
    }

    /// Stops waiting; the engine gets the displayed count with the next parameters.
    private func cancelSettle() {
        settleTask?.cancel()
        settleTask = nil
        beatsPending = false
        engineBeats = beatsPerBar
    }

    private func scheduleSettle() {
        settleTask?.cancel()
        let delay = beatsSettleDelay
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            let pending = self.beatsPending
            self.settleTask = nil
            guard pending else { return }
            self.restartBar()
            if self.isRunning { self.engine.update(self.parameters) }
        }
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
            guard !Task.isCancelled, let self else { return }
            self.memoryHint = self.writeArmed ? Self.armedHint : ""
        }
    }

    private static func clampBPM(_ v: Int) -> Int { min(250, max(30, v)) }
    private static func clampBPM(_ v: Double) -> Int { Int(min(250, max(30, v.rounded()))) }
    private static func clampBeats(_ v: Int) -> Int { min(beatsRange.upperBound, max(beatsRange.lowerBound, v)) }
    private static func clamped(_ l: Levels) -> Levels {
        func c(_ x: Double) -> Double { x.isNaN ? 0 : min(1, max(0, x)) }
        return Levels(accent: c(l.accent), beat: c(l.beat), eighth: c(l.eighth),
                      triplet: c(l.triplet), sixteenth: c(l.sixteenth), master: c(l.master))
    }
}
