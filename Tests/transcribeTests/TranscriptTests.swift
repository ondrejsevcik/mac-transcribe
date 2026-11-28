import FluidAudio
import Testing

@testable import transcribe

private func words(_ items: [(String, Double)]) -> [Word] {
    items.map { Word(text: $0.0, start: $0.1, end: $0.1 + 0.4) }
}

@Test func mergesWordsIntoSpeakerTurnsNumberedByFirstAppearance() {
    let spans = [
        SpeakerSpan(speaker: "S7", start: 0, end: 2),
        SpeakerSpan(speaker: "S3", start: 2, end: 4),
        SpeakerSpan(speaker: "S7", start: 4, end: 6),
    ]
    let result = Transcript.segments(
        words: words([("Hello", 0.2), ("there.", 1.0), ("Hi.", 2.5), ("Right,", 4.2), ("so.", 5.0)]), spans: spans)
    #expect(result.map(\.speaker) == ["Speaker 1", "Speaker 2", "Speaker 1"])
    #expect(result.map(\.text) == ["Hello there.", "Hi.", "Right, so."])
    #expect(result[1].start == 2.5)
}

@Test func wordOutsideEverySpanGoesToTheNearestOne() {
    let spans = [SpeakerSpan(speaker: "A", start: 0, end: 1), SpeakerSpan(speaker: "B", start: 10, end: 12)]
    let result = Transcript.segments(words: words([("one", 0.1), ("two", 8.5), ("three", 10.5)]), spans: spans)
    #expect(result.map(\.text) == ["one", "two three"])
}

@Test func longTurnIsSplitAtASentenceEndAfterAMinute() {
    let spans = [SpeakerSpan(speaker: "A", start: 0, end: 200)]
    let result = Transcript.segments(
        words: words([("Start.", 0), ("still", 59), ("going.", 61), ("Next", 62), ("part.", 63)]), spans: spans)
    #expect(result.map(\.text) == ["Start. still going.", "Next part."])
    #expect(result.allSatisfy { $0.speaker == "Speaker 1" })
}

@Test func withoutSpeakerSpansEverythingIsSpeakerOne() {
    let result = Transcript.segments(words: words([("solo", 0)]), spans: [])
    #expect(result.map(\.speaker) == ["Speaker 1"])
}

@Test func textFormatHasTimestampSpeakerAndBlankLineBetweenBlocks() {
    let segments = [
        Segment(start: 4, end: 9, speaker: "Speaker 1", text: "First."),
        Segment(start: 3671, end: 3675, speaker: "Speaker 2", text: "Second."),
    ]
    #expect(Transcript.text(segments) == "[00:00:04] Speaker 1:\nFirst.\n\n[01:01:11] Speaker 2:\nSecond.\n")
}

@Test func jsonRoundsTimesToHundredths() throws {
    let out = try Transcript.json(
        [Segment(start: 1.23456, end: 2.0, speaker: "Speaker 1", text: "Hi")], duration: 2.004)
    #expect(out.contains("\"start\" : 1.23"))
    #expect(out.contains("\"duration\" : 2"))
}

@Test func wordInAGapBetweenTwoSpeakersGoesToTheCloserOne() {
    let spans = [SpeakerSpan(speaker: "A", start: 0, end: 2), SpeakerSpan(speaker: "B", start: 6, end: 8)]
    let result = Transcript.segments(words: words([("a", 1), ("near-a", 2.4), ("near-b", 5.2), ("b", 7)]), spans: spans)
    #expect(result.map(\.text) == ["a near-a", "near-b b"])
}

@Test func wordsOutOfOrderAreSortedByTime() {
    let spans = [SpeakerSpan(speaker: "A", start: 0, end: 2), SpeakerSpan(speaker: "B", start: 2, end: 4)]
    let result = Transcript.segments(words: words([("first", 0.5), ("third", 3), ("second", 1)]), spans: spans)
    #expect(result.map(\.text) == ["first second", "third"])
}

@Test func jsonWithNoSegmentsIsStillAnObject() throws {
    let out = try Transcript.json([], duration: 3)
    #expect(out.contains("\"segments\" : ["))
}

private func token(_ text: String, _ start: Double) -> TokenTiming {
    TokenTiming(token: text, tokenId: 0, startTime: start, endTime: start + 0.1, confidence: 1)
}

@Test func tokensJoinIntoWordsAtLeadingSpaces() {
    let merged = Recognizer.mergeTokens([token(" Hel", 0), token("lo", 0.1), token(" ", 0.2), token("wor", 0.3), token("ld.", 0.4)])
    #expect(merged.map(\.text) == ["Hello", "world."])
    #expect(merged[0].start == 0 && merged[0].end == 0.2)
    #expect(merged[1].start == 0.3)
}

@Test func firstTokenWithoutLeadingSpaceStartsAWord() {
    #expect(Recognizer.mergeTokens([token("Hi", 0), token(" there", 0.2)]).map(\.text) == ["Hi", "there"])
}
