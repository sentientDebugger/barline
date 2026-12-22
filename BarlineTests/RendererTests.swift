import Testing
import Foundation
@testable import Barline

/// Offline harness around ClickRenderer with synthetic one-sample impulses.
nonisolated final class RenderHarness {
    let sampleRate: Double
    let box: ParameterBox
    let renderer: ClickRenderer
    private(set) var framesRendered = 0
    var hostBase = 1000.0
    var latency = 0.0

    init(sampleRate: Double = 48_000, params: EngineParameters,
         normal: [Float] = [1.0], accent: [Float] = [0.5]) {
        self.sampleRate = sampleRate
        box = ParameterBox(params)
        renderer = ClickRenderer(sampleRate: sampleRate, normal: normal, accent: accent, parameters: box)
    }

    /// Renders `frames` frames in chunks of the cycling `sizes`, calling `body`
    /// with each chunk and its global start frame.
    func run(frames: Int, sizes: [Int] = [512], body: (UnsafeBufferPointer<Float>, Int) -> Void = { _, _ in }) {
        var buffer = [Float](repeating: 0, count: sizes.max() ?? 512)
        var done = 0
        var i = 0
        while done < frames {
            let n = min(sizes[i % sizes.count], frames - done)
            i += 1
            buffer.withUnsafeMutableBufferPointer { p in
                renderer.render(into: p.baseAddress!, frames: n,
                                hostTime: hostBase + Double(framesRendered) / sampleRate,
                                outputLatency: latency)
                body(UnsafeBufferPointer(start: p.baseAddress!, count: n), framesRendered)
            }
            framesRendered += n
            done += n
        }
    }

    /// (global frame, value) of every nonzero sample.
    func onsets(frames: Int, sizes: [Int] = [512]) -> [(frame: Int, value: Float)] {
        var out: [(Int, Float)] = []
        run(frames: frames, sizes: sizes) { chunk, start in
            for k in 0..<chunk.count where chunk[k] != 0 { out.append((start + k, chunk[k])) }
        }
        return out.map { (frame: $0.0, value: $0.1) }
    }
}

func params(bpm: Int = 120, beats: Int = 4, accentOn: Bool = true, muted: Bool = false,
            levels: Levels = Levels(accent: 1, beat: 1, eighth: 0, triplet: 0, sixteenth: 0, master: 1),
            token: Int = 0) -> EngineParameters {
    EngineParameters(bpm: bpm, beatsPerBar: beats, accentOn: accentOn, muted: muted,
                     levels: levels, barResetToken: token)
}

struct RendererTimingTests {
    @Test(arguments: [30, 120, 133, 250], [48_000.0, 44_100.0])
    func onsetsAreExactOverTenMinutes(bpm: Int, rate: Double) {
        let lv = Levels(accent: 1, beat: 1, eighth: 1, triplet: 1, sixteenth: 1, master: 1)
        let h = RenderHarness(sampleRate: rate, params: params(bpm: bpm, levels: lv))
        let total = Int(rate * 600)
        let spt = 60.0 / Double(bpm) / 12.0 * rate
        let soundingTicks: Set<Int> = [0, 3, 4, 6, 8, 9]
        var count = 0
        var maxError = 0.0
        var tickIndex = 0   // next candidate global tick
        var mismatches = 0
        h.run(frames: total, sizes: [37, 512, 4096, 1000]) { chunk, start in
            for k in 0..<chunk.count where chunk[k] != 0 {
                while !soundingTicks.contains(tickIndex % 12) { tickIndex += 1 }
                let expected = Double(tickIndex) * spt
                let err = Double(start + k) - expected
                if err < -1e-6 || err >= 1 + 1e-6 { mismatches += 1 }
                maxError = max(maxError, abs(err))
                tickIndex += 1
                count += 1
            }
        }
        #expect(mismatches == 0)
        #expect(maxError < 1.0 + 1e-6)
        let expectedCount = (0..<Int(Double(total) / spt) + 1).filter {
            soundingTicks.contains($0 % 12) && Double($0) * spt <= Double(total - 1)
        }.count
        #expect(count == expectedCount)
    }

    @Test func chunkSizeDoesNotMatter() {
        let lv = Levels(accent: 1, beat: 1, eighth: 1, triplet: 1, sixteenth: 1, master: 0.7)
        let total = 48_000 * 20
        let a = RenderHarness(params: params(bpm: 133, levels: lv)).onsets(frames: total, sizes: [4096])
        let b = RenderHarness(params: params(bpm: 133, levels: lv)).onsets(frames: total, sizes: [37, 1, 512, 999])
        #expect(a.count == b.count)
        #expect(zip(a, b).allSatisfy { $0.frame == $1.frame && $0.value == $1.value })
    }

    @Test func tempoChangeLandsOnNextTick() {
        // 120 bpm at 48 kHz: beat = 24000 frames, tick = 2000 frames.
        let h = RenderHarness(params: params(bpm: 120))
        var o = h.onsets(frames: 24_000 + 1)          // beats at 0 and 24000
        #expect(o.map(\.frame) == [0, 24_000])
        // Change tempo mid-beat: the already scheduled next tick (at 26000
        // is the tick after 24000) still holds; the interval after the next
        // tick uses the new tempo.
        h.box.write(params(bpm: 240))                  // tick = 1000 frames, beat = 12000
        o = h.onsets(frames: 40_000)
        // Tick at 24000 already fired with the old interval (2000) so the next
        // tick is at 26000; it reads 240 bpm, so tick 26000 is tick 1 of the beat,
        // the next beat (tick 0) lands 11 ticks later at 26000 + 11 * 1000.
        #expect(o.first?.frame == 37_000)
        #expect(o.map(\.frame) == [37_000, 49_000, 61_000])
        #expect(h.framesRendered == 24_001 + 40_000)
    }

    @Test func barResetRestartsTheBar() {
        let h = RenderHarness(params: params(bpm: 120, beats: 4, token: 0))
        // Render beats 0,1,2 (frames 0, 24000, 48000), then reset just after 3 starts.
        var o = h.onsets(frames: 3 * 24_000 + 100)
        #expect(o.map(\.value) == [0.5, 1, 1, 1].prefix(o.count).map { $0 })
        h.box.write(params(bpm: 120, beats: 4, token: 1))
        o = h.onsets(frames: 24_000)
        // Next tick (tick 1 of beat 3 at 74000... ) restarts at tick 0 => accent.
        #expect(o.first?.value == 0.5)
    }

    @Test func beatsPerBarWraps() {
        let h = RenderHarness(params: params(bpm: 120, beats: 3))
        let o = h.onsets(frames: 24_000 * 7)
        #expect(o.map(\.value) == [0.5, 1, 1, 0.5, 1, 1, 0.5])
    }

    @Test func fiftyBeatBarAccentsOnlyItsDownbeat() {
        let h = RenderHarness(params: params(bpm: 250, beats: 50))
        let beatFrames = 48_000 * 60 / 250
        var events: [BeatEvent] = []
        var onsets: [Float] = []
        // Drain the event queue every beat so it cannot fill up.
        for _ in 0..<51 {
            h.run(frames: beatFrames) { chunk, _ in onsets += chunk.filter { $0 != 0 } }
            while let e = h.renderer.events.pop() { events.append(e) }
        }
        #expect(events.map(\.beatIndex) == Array(0..<50) + [0])
        #expect(onsets == [0.5] + Array(repeating: 1, count: 49) + [0.5])
    }

    @Test func beatEventsHaveIndicesAndHostTimes() {
        let rate = 44_100.0
        let h = RenderHarness(sampleRate: rate, params: params(bpm: 100, beats: 3))
        h.hostBase = 5000
        h.latency = 0.02
        h.run(frames: Int(rate * 5), sizes: [333, 4096])
        var events: [BeatEvent] = []
        while let e = h.renderer.events.pop() { events.append(e) }
        #expect(events.count == 9)       // 0.6 s beats over 5 s: 0 ... 4.8
        let beatFrames = 60.0 / 100.0 * rate
        for (i, e) in events.enumerated() {
            #expect(e.beatIndex == i % 3)
            #expect(e.duration == 0.6)
            let onsetFrame = (Double(i) * beatFrames).rounded(.up)
            #expect(abs(e.hostTime - (5000 + onsetFrame / rate + 0.02)) < 1e-9)
        }
    }

    @Test func beatCountIncreasesByOnePerBeatAcrossBarsAndResets() {
        let h = RenderHarness(params: params(bpm: 120, beats: 3, token: 0))
        h.run(frames: 24_000 * 4 + 100)                        // beats 0...4: crosses a bar line
        h.box.write(params(bpm: 120, beats: 3, token: 1))      // bar reset
        h.run(frames: 24_000 * 3)
        var events: [BeatEvent] = []
        while let e = h.renderer.events.pop() { events.append(e) }
        #expect(events.count >= 7)
        for (i, e) in events.enumerated() { #expect(e.count == i) }
        #expect(events[0].beatIndex == 0 && events[3].beatIndex == 0)
    }

    @Test func voicePoolStealsOldest() {
        // A long sample at a fast tempo with all subdivisions overlaps > 16 voices.
        let lv = Levels(accent: 1, beat: 1, eighth: 1, triplet: 1, sixteenth: 1, master: 1)
        let long = [Float](repeating: 0.01, count: 48_000)
        let h = RenderHarness(params: params(bpm: 250, levels: lv), normal: long, accent: long)
        var peak: Float = 0
        h.run(frames: 48_000) { chunk, _ in for v in chunk { peak = max(peak, abs(v)) } }
        #expect(peak <= 0.16 + 1e-5)     // 16 voices * 0.01 at most
        #expect(peak > 0.1)
    }

    @Test func outputIsClamped() {
        let h = RenderHarness(params: params(), normal: [3.0], accent: [3.0])
        let o = h.onsets(frames: 1000)
        #expect(o.first?.value == 1)
    }
}

struct RendererVoicingTests {
    private func firstBar(_ p: EngineParameters, frames: Int = 24_000 * 2) -> [Int: Float] {
        let h = RenderHarness(params: p)
        var map: [Int: Float] = [:]
        for o in h.onsets(frames: frames) { map[o.frame] = o.value }
        return map
    }

    @Test func accentAndBeat() {
        let m = firstBar(params())
        #expect(m[0] == 0.5)
        #expect(m[24_000] == 1)
    }

    @Test func accentOffUsesBeatSample() {
        let m = firstBar(params(accentOn: false))
        #expect(m[0] == 1)
    }

    @Test func accentLevelZeroFallsBackToNormalAtBeatLevel() {
        let lv = Levels(accent: 0, beat: 0.6, eighth: 0, triplet: 0, sixteenth: 0, master: 1)
        let m = firstBar(params(levels: lv))
        #expect(abs((m[0] ?? 0) - 0.6) < 1e-6)
    }

    @Test func beatLevelZeroIsSilentOnNonAccentBeats() {
        let lv = Levels(accent: 1, beat: 0, eighth: 0, triplet: 0, sixteenth: 0, master: 1)
        let m = firstBar(params(levels: lv))
        #expect(m[0] == 0.5)
        #expect(m[24_000] == nil)
    }

    @Test func subdivisionsPlayAtEightyFivePercent() {
        let lv = Levels(accent: 1, beat: 1, eighth: 0.5, triplet: 0.4, sixteenth: 0.2, master: 1)
        let m = firstBar(params(levels: lv), frames: 24_000)
        let t = 2000   // frames per tick
        #expect(abs((m[3 * t] ?? 0) - 0.2 * 0.85) < 1e-6)
        #expect(abs((m[4 * t] ?? 0) - 0.4 * 0.85) < 1e-6)
        #expect(abs((m[6 * t] ?? 0) - 0.5 * 0.85) < 1e-6)   // max(eighth, sixteenth)
        #expect(abs((m[8 * t] ?? 0) - 0.4 * 0.85) < 1e-6)
        #expect(abs((m[9 * t] ?? 0) - 0.2 * 0.85) < 1e-6)
        #expect(m[1 * t] == nil && m[2 * t] == nil && m[5 * t] == nil && m[7 * t] == nil)
    }

    @Test func muteIsSilent() {
        let lv = Levels(accent: 1, beat: 1, eighth: 1, triplet: 1, sixteenth: 1, master: 1)
        let m = firstBar(params(muted: true, levels: lv))
        #expect(m.isEmpty)
    }

    @Test func masterScales() {
        let lv = Levels(accent: 1, beat: 1, eighth: 0, triplet: 0, sixteenth: 0, master: 0.25)
        let m = firstBar(params(levels: lv))
        #expect(m[0] == 0.125)
        #expect(m[24_000] == 0.25)
    }

    @Test func clickPatternTable() {
        let all = Levels(accent: 0.9, beat: 0.8, eighth: 0.7, triplet: 0.6, sixteenth: 0.5, master: 1)
        #expect(ClickPattern.voice(tick: 0, beatIndex: 0, accentOn: true, levels: all)
                == .init(sample: .accent, level: 0.9))
        #expect(ClickPattern.voice(tick: 0, beatIndex: 1, accentOn: true, levels: all)
                == .init(sample: .normal, level: 0.8))
        #expect(ClickPattern.voice(tick: 0, beatIndex: 0, accentOn: false, levels: all)
                == .init(sample: .normal, level: 0.8))
        #expect(ClickPattern.voice(tick: 1, beatIndex: 0, accentOn: true, levels: all) == nil)
        let v6 = ClickPattern.voice(tick: 6, beatIndex: 2, accentOn: true, levels: all)
        #expect(v6?.sample == .normal)
        #expect(abs((v6?.level ?? 0) - 0.7 * 0.85) < 1e-12)
    }
}

struct ClickSamplesTests {
    @Test(arguments: [48_000.0, 44_100.0, 96_000.0])
    func synthesizedClicks(rate: Double) throws {
        let pair = try ClickSamples.load(sampleRate: rate)
        // 14 ms and 40 ms voices.
        #expect(abs(Double(pair.normal.count) / rate - 0.014) < 1 / rate + 1e-9)
        #expect(abs(Double(pair.accent.count) / rate - 0.040) < 1 / rate + 1e-9)
        #expect(abs((pair.normal.map { abs($0) }.max() ?? 0) - 0.75) < 1e-4)
        #expect(abs((pair.accent.map { abs($0) }.max() ?? 0) - 0.9) < 1e-4)
        #expect(pair.normal.allSatisfy { $0.isFinite } && pair.accent.allSatisfy { $0.isFinite })
        #expect(pair.normal.first == 0 && pair.normal.last == 0)
        #expect(pair.accent.first == 0 && pair.accent.last == 0)
    }

    @Test func synthesisIsDeterministic() {
        let a = ClickSamples.render(ClickSamples.accentVoice, sampleRate: 48_000)
        let b = ClickSamples.render(ClickSamples.accentVoice, sampleRate: 48_000)
        #expect(a == b)
    }
}
