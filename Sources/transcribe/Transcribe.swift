import FluidAudio
import Foundation

let version = "0.1.0"

let usage = """
    Usage: transcribe [--json] FILE

    Transcribes one audio or video file on this Mac and prints the transcript with
    speaker labels. Works for English, Czech, Slovak and other European languages.

    The transcript goes to stdout, progress and errors to stderr:
      transcribe meeting.m4a > meeting.txt

    Options:
      --json       print JSON (duration, segments with start, end, speaker, text)
      -h, --help   show this help
      --version    show the version

    The first run downloads the models (about 650 MB). After that no network is used.
    Requires ffmpeg on the PATH (brew install ffmpeg).
    """

struct Failure: Error {
    var message: String
    var code: Int32 = 1
}

@main
struct Main {
    static func main() async {
        do {
            try await run(Array(CommandLine.arguments.dropFirst()))
        } catch let failure as Failure {
            fail(failure.message, code: failure.code)
        } catch {
            fail(error.localizedDescription, code: 1)
        }
    }

    static func run(_ arguments: [String]) async throws {
        var json = false
        var files: [String] = []
        for argument in arguments {
            switch argument {
            case "-h", "--help":
                print(usage)
                return
            case "--version":
                print(version)
                return
            case "--json": json = true
            case _ where argument.hasPrefix("-") && argument != "-":
                throw Failure(message: "unknown option \(argument)\n\n\(usage)", code: 2)
            default: files.append(argument)
            }
        }
        guard files.count == 1 else {
            throw Failure(message: "expected exactly one file\n\n\(usage)", code: 2)
        }
        let path = files[0]
        guard FileManager.default.isReadableFile(atPath: path) else {
            throw Failure(message: "cannot read file: \(path)")
        }

        // Keep the library's own log lines off stderr; failures surface as thrown errors.
        AppLogger.mirrorsToConsole = false

        progress("decoding audio")
        let samples = try Audio.decode(path)
        let duration = Double(samples.count) / Double(Audio.sampleRate)

        progress("transcribing \(Transcript.timestamp(duration)) of audio")
        let words = try await Recognizer.words(in: samples)
        guard !words.isEmpty else {
            note("no speech found")
            return
        }

        progress("labelling speakers")
        let spans = try await Recognizer.speakers(in: samples)

        let segments = Transcript.segments(words: words, spans: spans)
        let output = json ? try Transcript.json(segments, duration: duration) : Transcript.text(segments)
        FileHandle.standardOutput.write(Data(output.utf8))
    }

    /// Progress lines are for people watching a terminal; they are dropped when stderr is redirected.
    static func progress(_ message: String) {
        if isatty(FileHandle.standardError.fileDescriptor) != 0 { note(message) }
    }

    static func note(_ message: String) {
        FileHandle.standardError.write(Data("transcribe: \(message)\n".utf8))
    }

    static func fail(_ message: String, code: Int32) -> Never {
        note(message)
        exit(code)
    }
}

enum Audio {
    static let sampleRate = 16_000

    /// Decodes any file ffmpeg understands to 16 kHz mono samples.
    static func decode(_ path: String) throws -> [Float] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "ffmpeg", "-nostdin", "-v", "error", "-i", path,
            "-vn", "-ac", "1", "-ar", String(sampleRate), "-f", "f32le", "-",
        ]
        // ffmpeg's own error lines go straight to our stderr.
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus == 127 {
            throw Failure(message: "ffmpeg not found; install it with: brew install ffmpeg")
        }
        guard process.terminationStatus == 0 else {
            throw Failure(message: "ffmpeg could not decode the file")
        }
        guard !data.isEmpty else {
            throw Failure(message: "the file has no audio track")
        }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

enum Recognizer {
    static let model = AsrModelVersion.ultra

    static func words(in samples: [Float]) async throws -> [Word] {
        if !AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: model), version: model) {
            Main.note("downloading the speech model to \(AsrModels.defaultCacheDirectory(for: model).path)")
        }
        let models = try await AsrModels.downloadAndLoad(version: model)
        let config = ASRConfig(
            tdtConfig: TdtConfig(blankId: model.blankId), encoderHiddenSize: model.encoderHiddenSize)
        let manager = AsrManager(config: config)
        try await manager.loadModels(models)

        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        // The hint only restricts output to Latin script; the model itself picks the language.
        let result = try await manager.transcribe(samples, decoderState: &state, language: .english)
        return mergeTokens(result.tokenTimings ?? [])
    }

    static func speakers(in samples: [Float]) async throws -> [SpeakerSpan] {
        var config = OfflineDiarizerConfig.default
        // One speaker at a time: overlapping speech goes to the dominant speaker.
        config.exclusiveSegments = true
        let manager = OfflineDiarizerManager(config: config)
        manager.initialize(models: try await OfflineDiarizerModels.load())
        let result = try await withStderrSilenced { try await manager.process(audio: samples) }
        return result.segments.map {
            SpeakerSpan(speaker: $0.speakerId, start: Double($0.startTimeSeconds), end: Double($0.endTimeSeconds))
        }
    }

    /// The diarizer writes profiling lines straight to stderr with no switch to turn them off,
    /// so stderr points at /dev/null while it runs.
    static func withStderrSilenced<T>(_ body: () async throws -> T) async rethrows -> T {
        let saved = dup(STDERR_FILENO)
        let null = open("/dev/null", O_WRONLY)
        dup2(null, STDERR_FILENO)
        close(null)
        defer {
            dup2(saved, STDERR_FILENO)
            close(saved)
        }
        return try await body()
    }

    /// Joins sub-word tokens into words; a token starting with a space begins a new word.
    static func mergeTokens(_ tokens: [TokenTiming]) -> [Word] {
        var words: [Word] = []
        var startsWord = true
        for token in tokens {
            if token.token.first?.isWhitespace == true { startsWord = true }
            let text = token.token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if startsWord {
                words.append(Word(text: text, start: token.startTime, end: token.endTime))
                startsWord = false
            } else {
                words[words.count - 1].text += text
                words[words.count - 1].end = token.endTime
            }
        }
        return words
    }
}
