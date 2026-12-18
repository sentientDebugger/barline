import Foundation

/// The two click sounds, synthesized once at the output sample rate: a few
/// exponentially decaying sine partials plus a short bright noise transient.
/// No recorded samples are involved, so the sound is defined entirely here.
nonisolated enum ClickSamples {
    struct Pair: Sendable {
        var normal: [Float]
        var accent: [Float]
    }

    enum LoadError: Error {
        case conversionFailed
    }

    struct Partial: Sendable {
        var frequency: Double     // Hz
        var gain: Double          // relative to the other partials
        var decay: Double         // seconds per 1/e
    }

    struct Voice: Sendable {
        var duration: Double      // seconds
        var partials: [Partial]
        var noiseGain: Double
        var noiseDecay: Double    // seconds per 1/e
        var peak: Double          // output peak, 0...1
    }

    /// Short and dry: the beat and subdivision click.
    static let normalVoice = Voice(
        duration: 0.014,
        partials: [Partial(frequency: 1_950, gain: 1.0, decay: 0.0022),
                   Partial(frequency: 1_180, gain: 0.45, decay: 0.0035)],
        noiseGain: 0.35, noiseDecay: 0.0006, peak: 0.75)

    /// Higher, brighter and longer: the downbeat accent.
    static let accentVoice = Voice(
        duration: 0.040,
        partials: [Partial(frequency: 2_650, gain: 1.0, decay: 0.0060),
                   Partial(frequency: 1_320, gain: 0.5, decay: 0.0090),
                   Partial(frequency: 5_300, gain: 0.15, decay: 0.0020)],
        noiseGain: 0.4, noiseDecay: 0.0008, peak: 0.9)

    /// `throws` is kept so a future file-based sound set can fail to load.
    static func load(sampleRate: Double) throws -> Pair {
        Pair(normal: render(normalVoice, sampleRate: sampleRate),
             accent: render(accentVoice, sampleRate: sampleRate))
    }

    /// Deterministic: the same voice and rate always give the same samples.
    static func render(_ voice: Voice, sampleRate: Double) -> [Float] {
        let count = max(1, Int((voice.duration * sampleRate).rounded()))
        let attack = max(1, 0.0002 * sampleRate)    // 0.2 ms ramp in, no step at the start
        let release = max(1, 0.0020 * sampleRate)   // 2 ms ramp out, ends at zero
        var raw = [Double](repeating: 0, count: count)
        var seed: UInt32 = 0x2545_F491
        var previousNoise = 0.0
        var peak = 0.0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            var s = 0.0
            for p in voice.partials {
                s += p.gain * sin(2 * .pi * p.frequency * t) * exp(-t / p.decay)
            }
            // White noise from a fixed LCG, first-differenced to tilt it bright.
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let white = Double(seed >> 8) / Double(1 << 24) * 2 - 1
            s += voice.noiseGain * (white - previousNoise) * exp(-t / voice.noiseDecay)
            previousNoise = white

            let envelope = min(1, Double(i) / attack) * min(1, Double(count - 1 - i) / release)
            s *= envelope
            raw[i] = s
            peak = max(peak, abs(s))
        }

        let scale = peak > 0 ? voice.peak / peak : 0
        return raw.map { Float($0 * scale) }
    }
}
