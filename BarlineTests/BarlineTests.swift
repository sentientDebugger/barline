import Testing
@testable import Barline

struct BarlineTests {
    @Test func levelsDefaults() {
        let l = Levels()
        #expect(l.accent == 1)
        #expect(l.beat == 1)
        #expect(l.eighth == 0)
        #expect(l.triplet == 0)
        #expect(l.sixteenth == 0)
        #expect(l.master == 0.8)
    }

    @Test func committedTempoClamps() {
        #expect(TempoInput.committedBPM("", fallback: 96) == 96)
        #expect(TempoInput.committedBPM("7", fallback: 96) == 30)
        #expect(TempoInput.committedBPM("120", fallback: 96) == 120)
        #expect(TempoInput.committedBPM("999", fallback: 96) == 250)
    }
}
