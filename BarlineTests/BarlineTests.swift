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

    @Test func inRangeEntryDropsPartialAndOutOfRangeText() {
        #expect(TempoInput.inRangeEntry("") == "")
        #expect(TempoInput.inRangeEntry("1") == "")
        #expect(TempoInput.inRangeEntry("29") == "")
        #expect(TempoInput.inRangeEntry("30") == "30")
        #expect(TempoInput.inRangeEntry("96") == "96")
        #expect(TempoInput.inRangeEntry("250") == "250")
        #expect(TempoInput.inRangeEntry("251") == "")
    }

    @Test func entryBPMClampsOnlyOnExplicitFinish() {
        #expect(TempoInput.entryBPM("1", current: 155, explicit: true) == 30)
        #expect(TempoInput.entryBPM("1", current: 155, explicit: false) == 155)
        #expect(TempoInput.entryBPM("96", current: 155, explicit: false) == 96)
        #expect(TempoInput.entryBPM("999", current: 155, explicit: true) == 250)
        #expect(TempoInput.entryBPM("", current: 155, explicit: true) == 155)
        #expect(TempoInput.entryBPM("", current: 155, explicit: false) == 155)
    }

    @Test func committedTempoClamps() {
        #expect(TempoInput.committedBPM("", fallback: 96) == 96)
        #expect(TempoInput.committedBPM("7", fallback: 96) == 30)
        #expect(TempoInput.committedBPM("120", fallback: 96) == 120)
        #expect(TempoInput.committedBPM("999", fallback: 96) == 250)
    }
}
