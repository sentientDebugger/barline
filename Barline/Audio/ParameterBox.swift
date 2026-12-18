import Foundation
import Synchronization

/// Thread-safe mailbox for `EngineParameters`: one writer (main thread), one
/// reader (render thread). A seqlock over atomic words, so the reader never
/// blocks, allocates or sees a half-written update.
nonisolated final class ParameterBox: @unchecked Sendable {
    private let sequence = Atomic<UInt64>(0)
    private let bpm = Atomic<Int>(120)
    private let beats = Atomic<Int>(4)
    private let flags = Atomic<Int>(0)          // bit 0 accent, bit 1 muted
    private let token = Atomic<Int>(0)
    private let accent = Atomic<UInt64>(0)
    private let beat = Atomic<UInt64>(0)
    private let eighth = Atomic<UInt64>(0)
    private let triplet = Atomic<UInt64>(0)
    private let sixteenth = Atomic<UInt64>(0)
    private let master = Atomic<UInt64>(0)

    init(_ parameters: EngineParameters) {
        write(parameters)
    }

    /// Writer side (single writer).
    func write(_ p: EngineParameters) {
        let s = sequence.load(ordering: .sequentiallyConsistent)
        sequence.store(s &+ 1, ordering: .sequentiallyConsistent)   // odd: write in progress
        bpm.store(p.bpm, ordering: .sequentiallyConsistent)
        beats.store(p.beatsPerBar, ordering: .sequentiallyConsistent)
        flags.store((p.accentOn ? 1 : 0) | (p.muted ? 2 : 0), ordering: .sequentiallyConsistent)
        token.store(p.barResetToken, ordering: .sequentiallyConsistent)
        accent.store(p.levels.accent.bitPattern, ordering: .sequentiallyConsistent)
        beat.store(p.levels.beat.bitPattern, ordering: .sequentiallyConsistent)
        eighth.store(p.levels.eighth.bitPattern, ordering: .sequentiallyConsistent)
        triplet.store(p.levels.triplet.bitPattern, ordering: .sequentiallyConsistent)
        sixteenth.store(p.levels.sixteenth.bitPattern, ordering: .sequentiallyConsistent)
        master.store(p.levels.master.bitPattern, ordering: .sequentiallyConsistent)
        sequence.store(s &+ 2, ordering: .sequentiallyConsistent)   // even: stable
    }

    /// Reader side. Retries a few times if a write is in flight; after that
    /// it accepts a possibly mixed (but individually valid) snapshot.
    func read() -> EngineParameters {
        var result = load()
        for _ in 0..<8 {
            let s1 = sequence.load(ordering: .sequentiallyConsistent)
            if s1 & 1 == 0 {
                result = load()
                if sequence.load(ordering: .sequentiallyConsistent) == s1 { break }
            }
        }
        return result
    }

    private func load() -> EngineParameters {
        let f = flags.load(ordering: .sequentiallyConsistent)
        return EngineParameters(
            bpm: bpm.load(ordering: .sequentiallyConsistent),
            beatsPerBar: beats.load(ordering: .sequentiallyConsistent),
            accentOn: f & 1 != 0,
            muted: f & 2 != 0,
            levels: Levels(
                accent: Double(bitPattern: accent.load(ordering: .sequentiallyConsistent)),
                beat: Double(bitPattern: beat.load(ordering: .sequentiallyConsistent)),
                eighth: Double(bitPattern: eighth.load(ordering: .sequentiallyConsistent)),
                triplet: Double(bitPattern: triplet.load(ordering: .sequentiallyConsistent)),
                sixteenth: Double(bitPattern: sixteenth.load(ordering: .sequentiallyConsistent)),
                master: Double(bitPattern: master.load(ordering: .sequentiallyConsistent))),
            barResetToken: token.load(ordering: .sequentiallyConsistent))
    }
}

/// A Double that can be written on one thread and read on another.
nonisolated final class AtomicDouble: @unchecked Sendable {
    private let bits: Atomic<UInt64>
    init(_ value: Double = 0) { bits = Atomic(value.bitPattern) }
    var value: Double {
        get { Double(bitPattern: bits.load(ordering: .relaxed)) }
        set { bits.store(newValue.bitPattern, ordering: .relaxed) }
    }
}
