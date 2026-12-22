import Testing
import Foundation
@testable import Barline

struct BeatClockTests {
    private func beat(_ i: Int, count: Int? = nil, at t: Double = 100, dur: Double = 0.5) -> BeatEvent {
        BeatEvent(beatIndex: i, count: count ?? i, hostTime: t, duration: dur)
    }

    @Test func noBeatIsRest() {
        #expect(BeatClock.state(beat: nil, now: 5) == .rest)
    }

    @Test func evenBeatSweepsForward() {
        #expect(BeatClock.state(beat: beat(0), now: 100).swing == 0)
        #expect(BeatClock.state(beat: beat(2), now: 100.25).swing == 0.5)
        #expect(BeatClock.state(beat: beat(2), now: 100.25).beatIndex == 2)
    }

    @Test func oddBeatSweepsBack() {
        #expect(BeatClock.state(beat: beat(1), now: 100).swing == 1)
        #expect(BeatClock.state(beat: beat(1), now: 100.25).swing == 0.5)
        #expect(BeatClock.state(beat: beat(1), now: 100.5).swing == 0)
    }

    @Test func latePhasesHoldAtTheEndOfTheSweep() {
        #expect(BeatClock.state(beat: beat(0), now: 100.5).swing == 1)
        let late = BeatClock.state(beat: beat(0), now: 103)                  // long after the beat
        #expect(late.swing == 1 && late.beatIndex == 0 && !late.flash)
        #expect(BeatClock.state(beat: beat(1), now: 103).swing == 0)         // odd beat holds at 0
        let early = BeatClock.state(beat: beat(0), now: 99.9)                // negative phase
        #expect(early == .rest)
        #expect(BeatClock.state(beat: beat(0, dur: 0), now: 100) == .rest)   // no duration
    }

    @Test func directionContinuesAcrossTheBarLine() {
        // 3 beats per bar: index 2 / count 2 sweeps forward and ends at 1;
        // index 0 / count 3 starts at 1 and sweeps back, so the needle never jumps.
        #expect(BeatClock.state(beat: beat(2, count: 2), now: 100.5).swing == 1)
        #expect(BeatClock.state(beat: beat(0, count: 3), now: 100).swing == 1)
        #expect(BeatClock.state(beat: beat(0, count: 3), now: 100.25).swing == 0.5)
        #expect(BeatClock.state(beat: beat(0, count: 3), now: 100.5).swing == 0)
        #expect(BeatClock.state(beat: beat(1, count: 4), now: 100).swing == 0)
    }

    @Test func flashLightsBrieflyOnEveryBeat() {
        #expect(BeatClock.state(beat: beat(0), now: 100.05).flash)
        #expect(BeatClock.state(beat: beat(3), now: 100.05).flash)
        #expect(BeatClock.state(beat: beat(3), now: 100.05).beatIndex == 3)
        #expect(!BeatClock.state(beat: beat(0), now: 100.1).flash)
        #expect(!BeatClock.state(beat: beat(3), now: 100.1).flash)
        // Short beat: flash window is duration / 2.
        #expect(!BeatClock.state(beat: beat(0, dur: 0.1), now: 100.06).flash)
        #expect(BeatClock.state(beat: beat(0, dur: 0.1), now: 100.04).flash)
    }
}

struct TapTempoTests {
    @Test func needsTwoTaps() {
        var t = TapTempo()
        #expect(t.tap(at: 0) == nil)
        #expect(t.tap(at: 0.5) == 120)
    }

    @Test func averagesIntervals() {
        var t = TapTempo()
        _ = t.tap(at: 0)
        _ = t.tap(at: 0.4)
        let bpm = t.tap(at: 1.2)       // mean interval 0.6
        #expect(abs((bpm ?? 0) - 100) < 1e-9)
    }

    @Test func longGapAfterASteadyRhythmStartsOver() {
        var t = TapTempo()
        _ = t.tap(at: 0); _ = t.tap(at: 0.5); _ = t.tap(at: 1.0); _ = t.tap(at: 1.5)
        #expect(t.tap(at: 3.6) == nil)           // 2.1 s gap > 2 x 0.5 s mean: restart
        #expect(abs((t.tap(at: 4.1) ?? 0) - 120) < 1e-6)
    }

    @Test func oldTapsFallOutOfWindow() {
        var t = TapTempo()
        _ = t.tap(at: 0)
        #expect(t.tap(at: 3.0) == nil)     // first tap expired
        #expect(t.tap(at: 3.5) == 120)
    }
}

/// Hands out throwaway UserDefaults suites and removes their persistent domains when the
/// test instance goes away (Swift Testing creates one instance per test).
final class SuiteCleaner: @unchecked Sendable {
    private var names: [String] = []

    func makeDefaults() -> UserDefaults {
        let name = "barline.tests.\(UUID().uuidString)"
        names.append(name)
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    deinit {
        for name in names { UserDefaults.standard.removePersistentDomain(forName: name) }
    }
}

struct SettingsStoreTests {
    private let cleaner = SuiteCleaner()
    private func makeDefaults() -> UserDefaults { cleaner.makeDefaults() }

    @Test func presetsRoundTrip() {
        let store = SettingsStore(defaults: makeDefaults())
        var slots = [Preset?](repeating: nil, count: 8)
        slots[2] = Preset(bpm: 90, beats: 3, accent: false, levels: Levels(accent: 0.5, beat: 0.4, eighth: 0.3, triplet: 0.2, sixteenth: 0.1, master: 0.9))
        slots[7] = Preset(bpm: 200, beats: 9, accent: true, levels: Levels())
        store.savePresets(slots)
        #expect(store.loadPresets() == slots)
    }

    @Test func emptyStoreGivesEightEmptySlots() {
        let store = SettingsStore(defaults: makeDefaults())
        #expect(store.loadPresets().count == 8)
        #expect(store.loadPresets().allSatisfy { $0 == nil })
        #expect(store.loadLastSetup() == nil)
    }

    @Test func garbageIsTolerated() {
        let d = makeDefaults()
        d.set(Data("not json".utf8), forKey: SettingsStore.slotsKey)
        d.set(Data("{\"bpm\":1}".utf8), forKey: SettingsStore.lastSetupKey)
        let store = SettingsStore(defaults: d)
        #expect(store.loadPresets().count == 8)
        #expect(store.loadPresets().allSatisfy { $0 == nil })
        #expect(store.loadLastSetup() == nil)
        d.set("a string", forKey: SettingsStore.slotsKey)
        #expect(store.loadPresets().allSatisfy { $0 == nil })
    }

    @Test func shortAndPartiallyBadArraysArePadded() throws {
        let d = makeDefaults()
        let good = Preset(bpm: 100, beats: 4, accent: true, levels: Levels())
        let goodJSON = String(decoding: try JSONEncoder().encode(good), as: UTF8.self)
        d.set(Data("[null, 5, \(goodJSON)]".utf8), forKey: SettingsStore.slotsKey)
        let loaded = SettingsStore(defaults: d).loadPresets()
        #expect(loaded.count == 8)
        #expect(loaded[0] == nil && loaded[1] == nil)
        #expect(loaded[2] == good)
        #expect(loaded[3...].allSatisfy { $0 == nil })
    }

    @Test func tooLongArrayIsTruncated() throws {
        let d = makeDefaults()
        let good = Preset(bpm: 100, beats: 4, accent: true, levels: Levels())
        let all = [Preset?](repeating: good, count: 12)
        d.set(try JSONEncoder().encode(all), forKey: SettingsStore.slotsKey)
        #expect(SettingsStore(defaults: d).loadPresets().count == 8)
    }

    @Test func lastSetupRoundTrip() {
        let store = SettingsStore(defaults: makeDefaults())
        let s = LastSetup(bpm: 77, beats: 5, accent: false, levels: Levels(master: 0.3), backlit: false)
        store.saveLastSetup(s)
        #expect(store.loadLastSetup() == s)
    }
}

@MainActor
struct MetronomeModelTests {
    private let cleaner = SuiteCleaner()
    private func makeDefaults() -> UserDefaults { cleaner.makeDefaults() }

    private func make(defaults: UserDefaults? = nil, hint: Duration = .milliseconds(40),
                      settle: Duration = .milliseconds(40))
        -> (MetronomeModel, PreviewEngine, UserDefaults) {
        let d = defaults ?? makeDefaults()
        let engine = PreviewEngine()
        return (MetronomeModel(engine: engine, store: SettingsStore(defaults: d), hintDuration: hint,
                               beatsSettleDelay: settle), engine, d)
    }

    /// Polls `condition` every 10 ms until it holds or `timeout` passes.
    private func eventually(timeout: Duration = .seconds(3), _ condition: () -> Bool) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now >= deadline { return false }
            try await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    @Test func defaults() {
        let (m, _, _) = make()
        #expect(m.bpm == 120 && m.beatsPerBar == 4 && m.accentOn && !m.muted && m.backlit)
        #expect(m.levels == Levels())
        #expect(m.presets.count == 8 && !m.isRunning && !m.writeArmed && m.memoryHint == "")
    }

    @Test func bpmClampsAndNudges() {
        let (m, _, _) = make()
        m.setBPM(5); #expect(m.bpm == 30)
        m.setBPM(999); #expect(m.bpm == 250)
        m.setBPM(100); m.nudge(1); #expect(m.bpm == 101)
        m.nudge(-10); #expect(m.bpm == 91)
        m.nudge(-100); #expect(m.bpm == 30)
        m.nudge(1000); #expect(m.bpm == 250)
    }

    @Test func beatsClampAndBumpToken() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: -10); #expect(m.beatsPerBar == 1)
        m.changeBeats(by: 100); #expect(m.beatsPerBar == 50)
        // The second change follows quickly, so it waits for the changes to settle.
        #expect(try await eventually { e.updates.last?.beatsPerBar == 50 })
        #expect(e.updates.count == 2)
        #expect(e.updates[0].barResetToken != e.updates[1].barResetToken)
        #expect(e.updates[0].barResetToken != 0)
    }

    // MARK: Coalescing beat changes
    //
    // Calls made without an `await` cannot be interrupted by the settle task, so
    // everything before the first suspension happens inside the settle window.

    @Test func quickBeatChangesSettleIntoOneRestart() async throws {
        let (m, e, d) = make()
        m.start()
        for _ in 0..<6 { m.changeBeats(by: 1) }
        #expect(m.beatsPerBar == 10)
        #expect(SettingsStore(defaults: d).loadLastSetup()?.beats == 10)
        // Only the first change has reached the engine.
        #expect(e.updates.map(\.beatsPerBar) == [5] && e.updates.map(\.barResetToken) == [1])
        #expect(try await eventually { e.updates.last?.beatsPerBar == 10 })
        #expect(e.updates.count == 2 && e.updates.last?.barResetToken == 2)
    }

    @Test func singleBeatChangeRestartsOnce() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: 1)
        #expect(e.updates.map(\.beatsPerBar) == [5] && e.updates.map(\.barResetToken) == [1])
        // Negative check: a late timer can only make this pass, never fail it falsely.
        try await Task.sleep(for: .milliseconds(200))
        #expect(e.updates.count == 1)
        // A later change reaches the engine too, with its own restart.
        m.changeBeats(by: 1)
        #expect(try await eventually { e.updates.last?.beatsPerBar == 6 && e.updates.last?.barResetToken == 2 })
        #expect(e.updates.count == 2)
    }

    @Test func changesThatEndOnThePlayingCountDoNotRestartAgain() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: 1); m.changeBeats(by: 1); m.changeBeats(by: -1)
        #expect(m.beatsPerBar == 5)
        // Negative check: a late timer can only make this pass, never fail it falsely.
        try await Task.sleep(for: .milliseconds(200))
        #expect(e.updates.map(\.beatsPerBar) == [5] && e.updates.map(\.barResetToken) == [1])
    }

    @Test func otherIntentsDoNotLeakAnUnsettledCount() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: -1); m.changeBeats(by: -1)
        m.setBPM(140); m.setLevel(0.5, for: .eighth); m.toggleAccent(); m.toggleMute(); m.toggleLight()
        #expect(m.beatsPerBar == 2)
        #expect(e.updates.allSatisfy { $0.beatsPerBar == 3 && $0.barResetToken == 1 })
        #expect(e.updates.last?.bpm == 140)
        #expect(try await eventually { e.updates.last?.beatsPerBar == 2 })
        #expect(e.updates.last?.barResetToken == 2 && e.updates.last?.bpm == 140)
    }

    @Test func resetDropsAPendingBeatChange() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: 1); m.changeBeats(by: 1)
        m.reset()
        #expect(e.updates.last?.beatsPerBar == 4 && e.updates.last?.barResetToken == 2)
        let count = e.updates.count
        try await Task.sleep(for: .milliseconds(200))
        #expect(e.updates.count == count)
    }

    @Test func recallDropsAPendingBeatChange() async throws {
        let (m, e, _) = make()
        m.toggleWrite(); m.hitSlot(0)          // stores 4 beats
        m.start()
        m.changeBeats(by: 1); m.changeBeats(by: 1)
        m.hitSlot(0)
        #expect(e.updates.last?.beatsPerBar == 4 && e.updates.last?.barResetToken == 2)
        let count = e.updates.count
        try await Task.sleep(for: .milliseconds(200))
        #expect(e.updates.count == count)
    }

    @Test func stopThenStartUsesTheDisplayedCount() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: 1); m.changeBeats(by: 1)
        m.stop()
        m.start()
        #expect(e.parameters?.beatsPerBar == 6)
        let count = e.updates.count
        try await Task.sleep(for: .milliseconds(200))
        #expect(e.updates.count == count)
    }

    @Test func systemStopDropsAPendingBeatChange() async throws {
        let (m, e, _) = make()
        m.start()
        m.changeBeats(by: 1); m.changeBeats(by: 1)
        e.simulateStop(.interruption)
        m.start()
        #expect(e.parameters?.beatsPerBar == 6)
        let count = e.updates.count
        try await Task.sleep(for: .milliseconds(200))
        #expect(e.updates.count == count)
    }

    @Test func stoppedBeatChangesApplyDirectly() {
        let (m, e, _) = make(settle: .seconds(60))
        m.changeBeats(by: 1); m.changeBeats(by: 1)
        m.start()
        #expect(e.parameters?.beatsPerBar == 6)
    }

    @Test func changeAtTheLimitDoesNotRestartTheBar() {
        let (m, e, _) = make()
        m.changeBeats(by: 100)
        m.start()
        let token = e.parameters?.barResetToken
        m.changeBeats(by: 1)
        #expect(m.beatsPerBar == 50 && e.updates.isEmpty)
        m.changeBeats(by: -100)
        #expect(e.updates.last?.barResetToken != token)
        let count = e.updates.count
        m.changeBeats(by: -1)
        #expect(m.beatsPerBar == 1 && e.updates.count == count)
    }

    // MARK: Status text

    @Test func statusTextCountsTheRunningBeat() {
        let (m, _, _) = make()
        m.setLevel(0.5, for: .eighth)
        #expect(m.statusText(includeAccent: false) == "4 BEATS \u{00B7} 8TH")
        #expect((0..<4).map { m.statusText(includeAccent: false, beat: $0) }
            == (1...4).map { "\($0):4 BEATS \u{00B7} 8TH" })
        // A beat beyond the bar (just after the count is lowered) is not counted.
        #expect(m.statusText(includeAccent: false, beat: 4) == "4 BEATS \u{00B7} 8TH")
        m.changeBeats(by: 21)
        #expect(m.statusText(includeAccent: true, beat: 10) == "11:25 BEATS \u{00B7} 8TH \u{00B7} ACCENT ON")
        m.changeBeats(by: -100)
        #expect(m.statusText(includeAccent: false, beat: 0) == "1:1 BEAT \u{00B7} 8TH")
        m.toggleWrite()
        #expect(m.statusText(includeAccent: true, beat: 0) == MetronomeModel.armedHint)
    }

    @Test func statusTextKeepsCountingThePlayingBarWhileADecreaseSettles() async throws {
        let (m, _, _) = make()
        m.changeBeats(by: 46)
        m.start()
        m.changeBeats(by: -1)          // sent at once
        m.changeBeats(by: -42)         // waits to settle
        #expect(m.beatsPerBar == 7)
        #expect(m.statusText(includeAccent: false, beat: 10) == "11:49 BEATS")
        #expect(try await eventually { m.statusText(includeAccent: false, beat: 10) == "7 BEATS" })
    }

    @Test func statusTextKeepsCountingThePlayingBarWhileAnIncreaseSettles() async throws {
        let (m, _, _) = make()
        m.start()
        m.changeBeats(by: 1)           // sent at once
        m.changeBeats(by: 32)          // waits to settle
        #expect(m.beatsPerBar == 37)
        #expect(m.statusText(includeAccent: false, beat: 2) == "3:5 BEATS")
        #expect(try await eventually { m.statusText(includeAccent: false, beat: 2) == "3:37 BEATS" })
    }

    @Test func resetRestoresDefaultsButNotBacklight() {
        let (m, _, _) = make()
        m.setBPM(200); m.changeBeats(by: 3); m.toggleAccent(); m.toggleMute(); m.toggleLight()
        m.setLevel(0.5, for: .eighth); m.setLevel(0.1, for: .master)
        m.reset()
        #expect(m.bpm == 120 && m.beatsPerBar == 4 && m.accentOn && !m.muted)
        #expect(m.levels == Levels())
        #expect(m.backlit == false)
    }

    @Test func subdivisionNames() {
        let (m, _, _) = make()
        #expect(m.subdivisionName == "OFF")
        m.setLevel(0.5, for: .eighth); #expect(m.subdivisionName == "8TH")
        m.setLevel(0, for: .eighth); m.setLevel(0.5, for: .triplet); #expect(m.subdivisionName == "TRIP")
        m.setLevel(0, for: .triplet); m.setLevel(0.5, for: .sixteenth); #expect(m.subdivisionName == "16TH")
        m.setLevel(0.5, for: .eighth); #expect(m.subdivisionName == "MIX")
    }

    @Test func levelsClampToUnitRange() {
        let (m, _, _) = make()
        m.setLevel(2, for: .accent); #expect(m.levels.accent == 1)
        m.setLevel(-1, for: .beat); #expect(m.levels.beat == 0)
    }

    @Test func tapTempoSetsBPM() {
        let (m, _, _) = make()
        m.tap(at: 10); #expect(m.bpm == 120)
        m.tap(at: 10.5); #expect(m.bpm == 120)
        m.tap(at: 11.0); #expect(m.bpm == 120)
        m.tap(at: 12.0); #expect(m.bpm == 90)     // mean 2.0/3 -> 90
        let (n, _, _) = make()
        n.tap(at: 0); n.tap(at: 0.1); #expect(n.bpm == 250)
    }

    @Test func updatesFlowToEngineOnlyWhenRunning() {
        let (m, e, _) = make()
        m.setBPM(140)
        #expect(e.updates.isEmpty)
        m.start()
        #expect(e.isRunning && m.isRunning && e.parameters?.bpm == 140)
        m.nudge(1)
        m.toggleMute()
        #expect(e.updates.count == 2)
        #expect(e.updates.last?.bpm == 141 && e.updates.last?.muted == true)
        m.stop()
        #expect(!e.isRunning && !m.isRunning)
    }

    @Test func startFailureStaysStopped() {
        struct Boom: Error {}
        let (m, e, _) = make()
        e.startError = Boom()
        m.start()
        #expect(!m.isRunning)
    }

    @Test func startFailureShowsTransientHint() async throws {
        struct Boom: Error {}
        let (m, e, _) = make()
        e.startError = Boom()
        m.start()
        #expect(!m.isRunning)
        #expect(m.memoryHint == MetronomeModel.audioUnavailableHint)
        #expect(try await eventually { m.memoryHint == "" })
    }

    @Test func engineFailureStopShowsHint() {
        let (m, e, _) = make()
        m.start()
        e.simulateStop(.failure)
        #expect(!m.isRunning && m.memoryHint == MetronomeModel.audioUnavailableHint)
    }

    @Test func engineStopCallbackStopsModel() {
        let (m, e, _) = make()
        m.start()
        e.simulateStop(.interruption)
        #expect(!m.isRunning)
    }

    @Test func transportToggles() {
        let (m, _, _) = make()
        m.toggleTransport(); #expect(m.isRunning)
        m.toggleTransport(); #expect(!m.isRunning)
    }

    @Test func indicatorRestWhenStoppedAndLiveWhenRunning() {
        var now = 100.0
        let engine = PreviewEngine(clock: { now })
        let m = MetronomeModel(engine: engine, store: SettingsStore(defaults: makeDefaults()))
        #expect(m.indicator(at: now) == .rest)
        m.start()
        now = 100.05
        let s = m.indicator(at: now)
        #expect(s.flash && s.beatIndex == 0 && s.swing != nil)
        m.stop()
        #expect(m.indicator(at: now) == .rest)
    }

    @Test func writeAndRecallFlow() async throws {
        let (m, e, _) = make()
        m.setBPM(90); m.changeBeats(by: -1); m.toggleAccent(); m.setLevel(0.4, for: .triplet)
        m.toggleWrite()
        #expect(m.writeArmed && m.memoryHint == MetronomeModel.armedHint)
        m.hitSlot(2)
        #expect(!m.writeArmed && m.memoryHint == "Stored to M3")
        #expect(m.presets[2] == Preset(bpm: 90, beats: 3, accent: false, levels: m.levels))

        m.reset()
        m.toggleMute()
        m.start()
        m.hitSlot(2)
        #expect(m.bpm == 90 && m.beatsPerBar == 3 && !m.accentOn && m.levels.triplet == 0.4)
        #expect(m.muted)      // recall leaves mute alone
        #expect(m.memoryHint == "Recalled M3")
        #expect(e.updates.last?.bpm == 90)

        #expect(try await eventually { m.memoryHint == "" })
    }

    @Test func emptySlotHint() async throws {
        let (m, _, _) = make()
        m.hitSlot(4)
        #expect(m.memoryHint == "M5 is empty \u{2014} press WRITE first")
        #expect(try await eventually { m.memoryHint == "" })
    }

    @Test func armedHintIsRestoredAfterATransientHint() async throws {
        struct Boom: Error {}
        let (m, e, _) = make()
        m.toggleWrite()
        e.startError = Boom()
        m.start()
        #expect(m.memoryHint == MetronomeModel.audioUnavailableHint)
        #expect(try await eventually { m.memoryHint == MetronomeModel.armedHint })
        #expect(m.writeArmed)
    }

    @Test func armedHintSurvivesTransientTimeout() async throws {
        let (m, _, _) = make()
        m.hitSlot(0)            // transient hint
        m.toggleWrite()         // armed hint replaces it
        // Negative check: a late timer can only make this pass, never fail it falsely.
        try await Task.sleep(for: .milliseconds(200))
        #expect(m.memoryHint == MetronomeModel.armedHint)
        m.cancelWrite()
        #expect(m.memoryHint == "" && !m.writeArmed)
        m.cancelWrite()          // no-op
    }

    @Test func recallBumpsBarResetAndClampsBadPreset() {
        let d = makeDefaults()
        let store = SettingsStore(defaults: d)
        var slots = [Preset?](repeating: nil, count: 8)
        slots[0] = Preset(bpm: 999, beats: 77, accent: true, levels: Levels())
        store.savePresets(slots)
        let engine = PreviewEngine()
        let m = MetronomeModel(engine: engine, store: store)
        m.start()
        m.hitSlot(0)
        #expect(m.bpm == 250 && m.beatsPerBar == 50)
        #expect(engine.updates.last?.barResetToken == 1)
        m.hitSlot(99)            // out of range ignored
    }

    @Test func lastSetupRestoredButNotMuteOrRunning() {
        let d = makeDefaults()
        let (m, _, _) = make(defaults: d)
        m.setBPM(77); m.changeBeats(by: 1); m.toggleAccent(); m.toggleLight(); m.toggleMute()
        m.setLevel(0.3, for: .sixteenth)
        m.start()
        let (r, _, _) = make(defaults: d)
        #expect(r.bpm == 77 && r.beatsPerBar == 5 && !r.accentOn && !r.backlit)
        #expect(r.levels.sixteenth == 0.3)
        #expect(!r.muted && !r.isRunning)
    }

    @Test func presetsPersistAcrossModels() {
        let d = makeDefaults()
        let (m, _, _) = make(defaults: d)
        m.toggleWrite(); m.hitSlot(5)
        let (r, _, _) = make(defaults: d)
        #expect(r.presets[5] != nil && r.presets[0] == nil)
    }
}

@MainActor
struct BeatLampTests {
    @Test(arguments: [1, 4, 9, 10, 11, 25, 50])
    func everyBeatLightsItsLamp(count: Int) {
        for beat in 0..<count {
            #expect(BeatLamps.lit(beat: beat, count: count, accentOn: true)
                == BeatLamps.Lit(lamp: beat % 10, red: beat == 0))
            #expect(BeatLamps.lit(beat: beat, count: count, accentOn: false)
                == BeatLamps.Lit(lamp: beat % 10, red: false))
        }
        for beat in [nil, -1, count, count + 10] {
            #expect(BeatLamps.lit(beat: beat, count: count, accentOn: true) == nil)
        }
    }

    @Test func longBarsWrapWithoutASecondRedBeat() {
        #expect(BeatLamps.lit(beat: 10, count: 25, accentOn: true) == BeatLamps.Lit(lamp: 0, red: false))
        #expect(BeatLamps.lit(beat: 24, count: 25, accentOn: true) == BeatLamps.Lit(lamp: 4, red: false))
    }
}

struct TempoInputTests {
    @Test func normalizesDigits() {
        #expect(TempoInput.normalizedDigits("\u{0661}\u{0662}\u{0660}") == "120")   // Arabic-Indic
        #expect(TempoInput.normalizedDigits("12a3") == "123")
        #expect(TempoInput.normalizedDigits("\u{00BD}5") == "5")
        #expect(TempoInput.normalizedDigits("2500") == "250")
        #expect(TempoInput.normalizedDigits("") == "")
    }
}

struct DeviceFitTests {
    @Test func narrowCompactWindowNeverOverflowsHorizontally() {
        let r = DeviceView.fit(size: CGSize(width: 320, height: 700), wide: false, unitHeight: CompactLayout.referenceHeight)
        #expect(r.scale <= 320 / CompactLayout.referenceWidth + 1e-9)
    }

    @Test func iPhone17eFitsAtScaleOneWithoutScrolling() {
        let r = DeviceView.fit(size: CGSize(width: 390, height: 763), wide: false, unitHeight: CompactLayout.referenceHeight)
        #expect(abs(r.scale - 1) < 0.02)
        #expect(!r.scroll)
    }

    @Test func shortWindowScrollsAtTheFloor() {
        let r = DeviceView.fit(size: CGSize(width: 390, height: 500), wide: false, unitHeight: 754)
        #expect(r.scale == DeviceView.compactFloor && r.scroll)
        let w = DeviceView.fit(size: CGSize(width: 1100, height: 300), wide: true, unitHeight: 744)
        #expect(w.scale == DeviceView.wideFloor && w.scroll)
    }

    @Test func largeIPadIsCappedAtTwo() {
        let r = DeviceView.fit(size: CGSize(width: 2600, height: 2000), wide: true, unitHeight: 744)
        #expect(r.scale == 2 && !r.scroll)
    }

    @Test func legendShowsOnlyOnWideWithAKeyboard() {
        #expect(DeviceView.showsLegend(size: CGSize(width: 1376, height: 1004), hasKeyboard: true))
        #expect(DeviceView.showsLegend(size: CGSize(width: 1133, height: 724), hasKeyboard: true))
        #expect(!DeviceView.showsLegend(size: CGSize(width: 1032, height: 1346), hasKeyboard: true))
        #expect(!DeviceView.showsLegend(size: CGSize(width: 390, height: 763), hasKeyboard: true))
        #expect(!DeviceView.showsLegend(size: CGSize(width: 1376, height: 1004), hasKeyboard: false))
    }

    @Test func layoutChoice() {
        #expect(DeviceView.isWide(CGSize(width: 1133, height: 724)))
        #expect(!DeviceView.isWide(CGSize(width: 1032, height: 1346)))
        #expect(!DeviceView.isWide(CGSize(width: 744, height: 500)))
        #expect(!DeviceView.isWide(CGSize(width: 390, height: 763)))
    }
}

struct TempoKnobDragTests {
    private let center = CGPoint(x: 70, y: 70)

    private func point(angle: Double, radius: CGFloat) -> CGPoint {
        let a = angle * .pi / 180
        return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
    }

    @Test func slideThroughTheCentreGivesNoSteps() {
        var drag = TempoKnobDrag()
        let start = CGPoint(x: 67, y: 70)
        var total = 0
        for x in stride(from: 67.0, through: 73.0, by: 1.0) {
            total += drag.steps(at: CGPoint(x: x, y: 70), start: start, center: center,
                                deadZone: 18, bpm: 120, range: 30...250).count
        }
        #expect(total == 0)
    }

    @Test func quarterTurnAtTheRimIsTwentyTwoSteps() {
        var drag = TempoKnobDrag()
        let start = point(angle: 0, radius: 50)
        var steps: [Int] = []
        for deg in stride(from: 0.0, through: 90.0, by: 10.0) {
            steps += drag.steps(at: point(angle: deg, radius: 50), start: start, center: center,
                                deadZone: 18, bpm: 120, range: 30...250)
        }
        #expect(steps.count == 22)               // 90 degrees / 4 per BPM
        #expect(steps.allSatisfy { $0 == 1 })
    }

    @Test func newStartLocationReseedsInsteadOfJumping() {
        var drag = TempoKnobDrag()
        let first = point(angle: 0, radius: 50)
        _ = drag.steps(at: first, start: first, center: center, deadZone: 18, bpm: 120, range: 30...250)
        _ = drag.steps(at: point(angle: 20, radius: 50), start: first, center: center,
                       deadZone: 18, bpm: 120, range: 30...250)
        // A new touch on the opposite side, without the old gesture ending.
        let second = point(angle: 180, radius: 50)
        let jump = drag.steps(at: second, start: second, center: center, deadZone: 18, bpm: 120, range: 30...250)
        #expect(jump.isEmpty)
    }

    @Test func leavingTheDeadZoneReseedsTheAngle() {
        var drag = TempoKnobDrag()
        let start = point(angle: 0, radius: 50)
        _ = drag.steps(at: start, start: start, center: center, deadZone: 18, bpm: 120, range: 30...250)
        _ = drag.steps(at: center, start: start, center: center, deadZone: 18, bpm: 120, range: 30...250)
        // Comes out on the far side: no jump.
        let out = drag.steps(at: point(angle: 180, radius: 50), start: start, center: center,
                             deadZone: 18, bpm: 120, range: 30...250)
        #expect(out.isEmpty)
    }
}
