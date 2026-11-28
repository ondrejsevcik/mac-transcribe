import Foundation

/// A recognised word with its time span in seconds.
struct Word: Equatable {
    var text: String
    var start: Double
    var end: Double
}

/// A stretch of audio attributed to one speaker by the diarizer.
struct SpeakerSpan: Equatable {
    var speaker: String
    var start: Double
    var end: Double
}

/// One block of the transcript: a speaker turn, or part of a long one.
struct Segment: Equatable, Encodable {
    var start: Double
    var end: Double
    var speaker: String
    var text: String
}

enum Transcript {
    /// Blocks longer than this are split at the next sentence end, so long monologues keep usable timestamps.
    static let maxBlockSeconds = 60.0

    /// Builds transcript blocks from words and speaker spans.
    ///
    /// Each word goes to the span covering its midpoint, or the nearest span when none covers it.
    /// Speakers are renamed "Speaker 1", "Speaker 2", ... in order of first appearance.
    /// Without spans (too little speech to tell speakers apart) everything is "Speaker 1".
    static func segments(words: [Word], spans: [SpeakerSpan]) -> [Segment] {
        let spans = spans.sorted { $0.start < $1.start }
        var labels: [String: String] = [:]
        var result: [Segment] = []
        var cursor = 0

        for word in words.sorted(by: { $0.start < $1.start }) {
            let mid = (word.start + word.end) / 2
            // Words and spans are both in time order, so the best span never moves backwards.
            while cursor + 1 < spans.count, distance(mid, spans[cursor + 1]) <= distance(mid, spans[cursor]) {
                cursor += 1
            }
            let raw = spans.isEmpty ? "" : spans[cursor].speaker
            let speaker = labels[raw] ?? {
                let label = "Speaker \(labels.count + 1)"
                labels[raw] = label
                return label
            }()

            if let last = result.last, last.speaker == speaker, !shouldSplit(last, before: word) {
                result[result.count - 1].text += " " + word.text
                result[result.count - 1].end = word.end
            } else {
                result.append(Segment(start: word.start, end: word.end, speaker: speaker, text: word.text))
            }
        }
        return result
    }

    private static func distance(_ time: Double, _ span: SpeakerSpan) -> Double {
        if time < span.start { return span.start - time }
        if time > span.end { return time - span.end }
        return 0
    }

    private static func shouldSplit(_ block: Segment, before word: Word) -> Bool {
        guard word.start - block.start >= maxBlockSeconds, let last = block.text.last else { return false }
        return ".?!".contains(last)
    }

    static func text(_ segments: [Segment]) -> String {
        segments.map { "[\(timestamp($0.start))] \($0.speaker):\n\($0.text)\n" }.joined(separator: "\n")
    }

    static func json(_ segments: [Segment], duration: Double) throws -> String {
        struct Document: Encodable {
            var duration: Double
            var segments: [Segment]
        }
        let rounded = segments.map {
            Segment(start: round2($0.start), end: round2($0.end), speaker: $0.speaker, text: $0.text)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Document(duration: round2(duration), segments: rounded))
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    static func timestamp(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }

    private static func round2(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}
