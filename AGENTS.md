# AGENTS.md

Guidance for coding agents working in this repository.

## What this is

`transcribe` is a Swift command line tool for Apple Silicon Macs. It turns one audio or video file into a transcript with speaker labels, fully on the device. `README.md` is the user documentation, `SPEC.md` holds the requirements and the reasons behind them, and `bench/RESULTS.md` holds the measurements that led to the model choice.

## Commands

```
make build      # swift build -c release
make test       # unit tests
make smoke      # end-to-end checks with real audio (needs ffmpeg, the models and GPU access)
make install    # copies the binary to ~/.local/bin (PREFIX to change)
```

Try a change on a real file with `.build/release/transcribe some-audio.m4a`.

## Layout

- `Sources/transcribe/Transcribe.swift`: argument handling, ffmpeg decoding, and the calls into FluidAudio (speech recognition and speaker diarization).
- `Sources/transcribe/Transcript.swift`: pure logic that merges words and speaker spans into blocks and formats text and JSON. This is the part with unit tests.
- `Tests/transcribeTests/`: Swift Testing tests for `Transcript.swift` and token merging.
- `Tests/smoke.sh`: shell checks of exit codes and of what reaches stdout, run against the built binary.
- `bench/`: scripts used to compare candidate models, and the results. Not needed to build or run the tool.

## Rules

- `SPEC.md` is the source of truth for behaviour. If a change alters behaviour, update `SPEC.md` and `README.md` in the same commit.
- Keep the scope narrow: one file in, one transcript out. Downloading, translation, batch mode, named speakers and servers are out of scope by decision; see the "Out of scope" list in `SPEC.md` before adding a feature.
- One model pipeline. Do not add a second model or engine without the owner asking for it.
- stdout carries only the transcript. Progress and errors go to stderr, and progress only when stderr is a terminal.
- This repository is meant to be public. Never commit private or machine-specific information (personal paths, names, accounts, recordings), model files, audio, or benchmark outputs. `.gitignore` already excludes the usual places.
- The FluidAudio dependency is pinned to an exact version in `Package.swift`, with only the `Diarizer` trait enabled. Bump it deliberately, and rerun a real transcription afterwards.
- Commit messages follow Conventional Commits.

## Things that will trip you up

- Inference is meant to run on the GPU and Neural Engine. In a sandbox without Metal access it falls back to the CPU, which is many times slower, and Core ML prints diagnostics. The tool keeps those off stdout by pointing descriptor 1 at stderr for the whole run (`Output` in `Transcribe.swift`), so write the transcript only through `Output.write`.
- Run `make test` instead of plain `swift test`: with only the Command Line Tools installed, SwiftPM may not find the Swift Testing macro plugin, and the Makefile passes its path.
- A sandboxed `swift build` or `swift test` fails on cache directories it cannot write.
- `swift build` needs network access the first time, to fetch FluidAudio and one prebuilt artifact that SwiftPM downloads even though the trait that links it is off.
- The models (about 650 MB) are downloaded on first run to `~/Library/Application Support/FluidAudio/Models`. The library only contacts the network when model files are missing.
- The recognition model picks the language itself and cannot be forced. The `.english` hint passed to it only restricts output to Latin script, which keeps Czech and Slovak from drifting into Cyrillic.
- FluidAudio's offline diarizer writes profiling lines straight to stderr. `withStderrSilenced` in `Transcribe.swift` exists only to hide them; remove it if the library gains a switch.
- The benchmark scripts in `bench/` expect models, audio and third-party tools that are not in the repository. `bench/RESULTS.md` says how to obtain them.
