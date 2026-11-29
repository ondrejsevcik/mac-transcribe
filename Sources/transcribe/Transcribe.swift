import FluidAudio
import Foundation
import os

let version = "1.0.1"

let usage = """
    Usage: transcribe [--json] FILE

    Transcribes one audio or video file on this Mac and prints who said what, with
    timestamps and speaker labels. Nothing is uploaded.

    Options:
      --json       print JSON instead of text
      -h, --help   show this help
      --version    show the version

    Output on stdout:
      text         one block per speaker turn: a "[HH:MM:SS] Speaker N:" line, then
                   the words, then an empty line
      --json       {"duration", "segments": [{"start", "end", "speaker", "text"}]}
                   with times in seconds

    Progress and errors go to stderr. The exit status is 0 on success (also when
    the file has no speech), 1 on failure and 2 on wrong usage.

    Examples:
      transcribe meeting.m4a > meeting.txt
      transcribe --json interview.mp4 | jq -r '.segments[].text'

    An hour of audio takes about half a minute on an M1 Pro. The language is
    detected, not chosen: English, Czech, Slovak and other European languages
    written in Latin script.

    The first run downloads the models (about 650 MB); after that no network is
    used. Requires ffmpeg on the PATH (brew install ffmpeg).

    https://github.com/ondrejsevcik/mac-transcribe
    """

struct Failure: Error {
    var message: String
    var code: Int32 = 1
}

@main
struct Main {
    static func main() async {
        Output.claimStdout()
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
        var optionsEnded = false
        for argument in arguments {
            switch argument {
            case _ where optionsEnded: files.append(argument)
            case "--": optionsEnded = true
            case "-h", "--help":
                try Output.write(usage + "\n")
                return
            case "--version":
                try Output.write(version + "\n")
                return
            case "--json": json = true
            case "-":
                throw Failure(message: "reading from stdin is not supported; give a file path", code: 2)
            case _ where argument.hasPrefix("-"):
                throw Failure(message: "unknown option \(argument); see transcribe --help", code: 2)
            default: files.append(argument)
            }
        }
        guard files.count == 1 else {
            throw Failure(message: "expected exactly one file; see transcribe --help", code: 2)
        }
        let path = files[0]
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            throw Failure(message: "no such file: \(path)")
        }
        guard !isDirectory.boolValue else {
            throw Failure(message: "is a folder, not a file: \(path)")
        }
        guard FileManager.default.isReadableFile(atPath: path) else {
            throw Failure(message: "permission denied: \(path)")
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
            if json { try Output.write(try Transcript.json([], duration: duration)) }
            return
        }

        progress("labelling speakers")
        let spans = try await Recognizer.speakers(in: samples)

        let segments = Transcript.segments(words: words, spans: spans)
        let output = json ? try Transcript.json(segments, duration: duration) : Transcript.text(segments)
        try Output.write(output)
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

/// The transcript is the only thing allowed on stdout, but Core ML sometimes prints diagnostics there.
/// So the real stdout is kept on a private descriptor and descriptor 1 is pointed at stderr.
enum Output {
    nonisolated(unsafe) private static var transcript: Int32 = -1

    static func claimStdout() {
        transcript = dup(STDOUT_FILENO)
        // A closed stdout is reported now, not after minutes of transcription.
        if transcript < 0 { Main.fail("stdout is closed", code: 1) }
        dup2(STDERR_FILENO, STDOUT_FILENO)
    }

    static func write(_ text: String) throws {
        let bytes = Array(text.utf8)
        var offset = 0
        while offset < bytes.count {
            let written = bytes[offset...].withUnsafeBytes { Darwin.write(transcript, $0.baseAddress, $0.count) }
            if written < 0 {
                if errno == EINTR { continue }
                throw Failure(message: "cannot write to stdout: \(String(cString: strerror(errno)))")
            }
            offset += written
        }
    }
}

enum Audio {
    static let sampleRate = 16_000

    /// Decodes any file ffmpeg understands to 16 kHz mono samples.
    static func decode(_ path: String) throws -> [Float] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        // "file:" stops ffmpeg reading a name like "2026-11-28T10:30.m4a" as a protocol.
        process.arguments = [
            "ffmpeg", "-nostdin", "-v", "error", "-i", "file:" + path,
            "-vn", "-ac", "1", "-ar", String(sampleRate), "-f", "f32le", "-",
        ]
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()

        // ffmpeg's messages are read on another thread, so a damaged file that produces many of
        // them cannot fill the pipe and stall ffmpeg while its audio is being read here.
        let messages = OSAllocatedUnfairLock(initialState: Data())
        let reading = DispatchGroup()
        DispatchQueue.global().async(group: reading) {
            let data = errors.fileHandleForReading.readDataToEndOfFile()
            messages.withLock { $0 = data }
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        reading.wait()

        if process.terminationStatus == 127 {
            throw Failure(message: "ffmpeg not found; install it with: brew install ffmpeg")
        }
        guard process.terminationStatus == 0 else {
            let text = String(decoding: messages.withLock { $0 }, as: UTF8.self)
            if text.contains("does not contain any stream") {
                throw Failure(message: "the file has no audio track")
            }
            let reason = text.split(separator: "\n").last.map { ": \($0)" } ?? ""
            throw Failure(message: "ffmpeg could not decode the file\(reason)")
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
        if !FileManager.default.fileExists(atPath: diarizerDirectory.path) {
            Main.note("downloading the speaker model to \(diarizerDirectory.path)")
        }
        let models = try await AsrModels.downloadAndLoad(version: model)
        let config = ASRConfig(
            tdtConfig: TdtConfig(blankId: model.blankId), encoderHiddenSize: model.encoderHiddenSize)
        let manager = AsrManager(config: config)
        try await manager.loadModels(models)

        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        // The hint only restricts output to Latin script; the model itself picks the language.
        do {
            let result = try await manager.transcribe(samples, decoderState: &state, language: .english)
            return mergeTokens(result.tokenTimings ?? [])
        } catch ASRError.invalidAudioData {
            return []  // shorter than the model's minimum input: nothing to recognise
        }
    }

    static func speakers(in samples: [Float]) async throws -> [SpeakerSpan] {
        var config = OfflineDiarizerConfig.default
        // One speaker at a time: overlapping speech goes to the dominant speaker.
        config.exclusiveSegments = true
        let manager = OfflineDiarizerManager(config: config)
        manager.initialize(models: try await OfflineDiarizerModels.load())
        do {
            let result = try await withStderrSilenced { try await manager.process(audio: samples) }
            return result.segments.map {
                SpeakerSpan(speaker: $0.speakerId, start: Double($0.startTimeSeconds), end: Double($0.endTimeSeconds))
            }
        } catch OfflineDiarizationError.noSpeechDetected {
            return []  // too little speech to tell speakers apart: everything becomes Speaker 1
        }
    }

    static var diarizerDirectory: URL { MLModelConfigurationUtils.defaultModelsDirectory(for: .diarizer) }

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
