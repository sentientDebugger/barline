import Foundation

/// The mixing core. Pure Swift, no AVFoundation, renderable offline.
///
/// Real-time rules: `render` never allocates, locks, logs or touches
/// Objective-C. Everything it needs is preallocated in `init`; parameters
/// arrive through `ParameterBox` (atomics); beat events leave through the
/// lock-free `BeatEventQueue`.
nonisolated final class ClickRenderer: @unchecked Sendable {
    static let voiceCapacity = 16

    private struct VoiceSlot {
        var data: UnsafePointer<Float>?
        var count: Int = 0
        var position: Int = 0
        var level: Float = 0
        var serial: UInt64 = 0
    }

    let sampleRate: Double
    let events: BeatEventQueue

    private let parameters: ParameterBox
    private let normal: UnsafeMutablePointer<Float>
    private let normalCount: Int
    private let accent: UnsafeMutablePointer<Float>
    private let accentCount: Int
    private let voices: UnsafeMutablePointer<VoiceSlot>
    private var serial: UInt64 = 0

    /// Frames (fractional) from the current render position to the next tick.
    private var countdown: Double = 0
    private var tickCounter = 0
    /// Beats fired since this renderer was created; a bar reset does not clear it.
    private var beatCount = 0
    private var lastToken: Int
    private var lastGain: Float = 0
    private var hasGain = false

    init(sampleRate: Double, normal: [Float], accent: [Float],
         parameters: ParameterBox, events: BeatEventQueue = BeatEventQueue()) {
        self.sampleRate = sampleRate
        self.parameters = parameters
        self.events = events
        normalCount = normal.count
        self.normal = .allocate(capacity: max(1, normal.count))
        self.normal.initialize(repeating: 0, count: max(1, normal.count))
        for i in 0..<normal.count { self.normal[i] = normal[i] }
        accentCount = accent.count
        self.accent = .allocate(capacity: max(1, accent.count))
        self.accent.initialize(repeating: 0, count: max(1, accent.count))
        for i in 0..<accent.count { self.accent[i] = accent[i] }
        voices = .allocate(capacity: Self.voiceCapacity)
        voices.initialize(repeating: VoiceSlot(), count: Self.voiceCapacity)
        lastToken = parameters.read().barResetToken
    }

    deinit {
        normal.deallocate()
        accent.deallocate()
        voices.deallocate()
    }

    /// Renders `frames` mono frames into `out`.
    /// - Parameters:
    ///   - hostTime: host time (seconds, CACurrentMediaTime timebase) of out[0].
    ///   - outputLatency: seconds added to each BeatEvent's host time.
    func render(into out: UnsafeMutablePointer<Float>, frames: Int,
                hostTime: Double, outputLatency: Double = 0) {
        for i in 0..<frames { out[i] = 0 }
        let targetGain: Float = {
            let p = parameters.read()
            return p.muted ? 0 : Float(p.levels.master)
        }()

        var pos = 0
        while true {
            let onset = Int(countdown.rounded(.up))
            if pos + onset >= frames {
                mix(into: out, from: pos, to: frames)
                countdown -= Double(frames - pos)
                break
            }
            mix(into: out, from: pos, to: pos + onset)
            pos += onset
            countdown -= Double(onset)
            fireTick(at: pos, hostTime: hostTime, outputLatency: outputLatency)
        }

        // Master gain (ramped across the buffer if it changed) and clamp.
        if !hasGain { lastGain = targetGain; hasGain = true }
        let start = lastGain
        if start == targetGain {
            for i in 0..<frames { out[i] = clamp(out[i] * targetGain) }
        } else {
            let step = (targetGain - start) / Float(max(1, frames))
            var g = start
            for i in 0..<frames {
                g += step
                out[i] = clamp(out[i] * g)
            }
        }
        lastGain = targetGain
    }

    @inline(__always)
    private func clamp(_ x: Float) -> Float { min(1, max(-1, x)) }

    private func fireTick(at frame: Int, hostTime: Double, outputLatency: Double) {
        let p = parameters.read()
        if p.barResetToken != lastToken {
            lastToken = p.barResetToken
            tickCounter = 0
        }
        let bpm = max(1, p.bpm)
        let ticksPerBar = ClickPattern.ticksPerBeat * max(1, p.beatsPerBar)
        if tickCounter >= ticksPerBar { tickCounter = 0 }
        let tick = tickCounter % ClickPattern.ticksPerBeat
        let beatIndex = tickCounter / ClickPattern.ticksPerBeat

        if let v = ClickPattern.voice(tick: tick, beatIndex: beatIndex, params: p) {
            startVoice(v)
        }
        let beatSeconds = 60.0 / Double(bpm)
        if tick == 0 {
            events.push(BeatEvent(beatIndex: beatIndex, count: beatCount,
                                  hostTime: hostTime + Double(frame) / sampleRate + outputLatency,
                                  duration: beatSeconds))
            beatCount &+= 1
        }
        countdown += beatSeconds / Double(ClickPattern.ticksPerBeat) * sampleRate
        tickCounter = (tickCounter + 1) % ticksPerBar
    }

    private func startVoice(_ v: ClickPattern.Voice) {
        let isAccent = v.sample == .accent
        let count = isAccent ? accentCount : normalCount
        if count == 0 { return }
        // Free slot, else steal the oldest voice.
        var slot = 0
        var oldest = UInt64.max
        for i in 0..<Self.voiceCapacity {
            if voices[i].data == nil { slot = i; break }
            if voices[i].serial < oldest { oldest = voices[i].serial; slot = i }
        }
        serial &+= 1
        voices[slot] = VoiceSlot(
            data: UnsafePointer(isAccent ? accent : normal),
            count: count, position: 0, level: Float(v.level), serial: serial)
    }

    private func mix(into out: UnsafeMutablePointer<Float>, from start: Int, to end: Int) {
        let n = end - start
        if n <= 0 { return }
        for i in 0..<Self.voiceCapacity {
            guard let data = voices[i].data else { continue }
            let position = voices[i].position
            let m = min(n, voices[i].count - position)
            let level = voices[i].level
            for k in 0..<m {
                out[start + k] += data[position + k] * level
            }
            if position + m >= voices[i].count {
                voices[i].data = nil
            } else {
                voices[i].position = position + m
            }
        }
    }
}
