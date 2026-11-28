# transcribe

A command line tool that turns one audio file into a transcript with speaker labels, entirely on an Apple Silicon Mac.
It is built for feeding recordings to AI tools: the transcript goes to stdout, everything else to stderr.

```
$ transcribe meeting.m4a
[00:00:04] Speaker 1:
So the plan for this week is to finish the import and then look at the reports.

[00:00:11] Speaker 2:
Sounds good. I can take the reports.
```

- Fully local. Nothing leaves the Mac; after the first run no network is used.
- Fast: about 35 seconds for an hour of audio on an M1 Pro, including speaker labels.
- English, Czech and Slovak are tested. The model picks the language itself and covers 25 European languages; the tool limits it to the 21 written in Latin script (not Bulgarian, Russian, Ukrainian or Greek).
- Any audio or video file ffmpeg can read.

## Install

Requirements: macOS 14 or later on Apple Silicon, Swift 6.2 or later (Xcode or the Command Line Tools), and ffmpeg.

Clone this repository, then from its folder:

```
brew install ffmpeg
make install        # builds and copies the binary to ~/.local/bin
```

The first build needs network access to fetch the FluidAudio library.

Use `make install PREFIX=/usr/local` for another location.

The first run downloads the models (about 650 MB) to `~/Library/Application Support/FluidAudio/Models`.

## Usage

```
transcribe [--json] FILE
```

One file per call. The shell decides where the transcript goes:

```
transcribe talk.mp3 > talk.txt
transcribe --json interview.m4a | jq '.segments[].text'
```

- Text output: one block per speaker turn, starting with `[HH:MM:SS] Speaker N:`. Long turns are split about every minute at a sentence end.
- `--json`: an object with `duration` in seconds and `segments`, each with `start`, `end`, `speaker` and `text`.
- Exit code 0 on success, non-zero with a one-line reason on stderr otherwise. A file with no speech is a success: empty text output, or an empty `segments` list with `--json`.
- A file name that starts with a dash goes after `--`: `transcribe -- -odd-name.m4a`.
- Progress lines appear on stderr only when it is a terminal.

### Calling it from an AI agent

A 3-hour recording takes about two minutes. If the agent's shell has a short timeout, redirect to a file and read that:

```
transcribe long-meeting.m4a > long-meeting.txt
```

## What to expect

- Accuracy: about 6% of words wrong on clean English read speech and about 9% on Czech and Slovak. Conversations and poor recordings do worse, and names and jargon are often misspelt.
- Speaker labels are best-effort. `Speaker 1` is whoever speaks first. On poor recordings the speaker count can be wrong and labels can swap. Overlapping speech goes to the dominant speaker.
- The language cannot be forced. Czech and Slovak came out correctly in testing, but the model decides.

Measurements and method are in [bench/RESULTS.md](bench/RESULTS.md); the requirements are in [SPEC.md](SPEC.md).

## Development

`make build` builds the tool, `make test` runs the unit tests, and `make smoke` runs end-to-end checks with real audio. [AGENTS.md](AGENTS.md) describes the layout and the project's rules for coding agents and contributors.

## How it works

ffmpeg decodes the file to 16 kHz mono. [FluidAudio](https://github.com/FluidInference/FluidAudio) runs two Core ML models: Parakeet Ultra for the words and their timings, and an offline diarizer for who spoke when. Each word is given to the speaker active at its midpoint, and consecutive words by one speaker become a block.

## Licences

The code in this repository is released into the public domain under the [Unlicense](LICENSE).

That covers this code only. The tool builds on the components below, which keep their own terms. The models are downloaded at first run and are not part of this repository. A compiled binary contains FluidAudio, so anyone redistributing binaries must follow its Apache 2.0 terms.

- Speech recognition: [Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) by moondream, a retraining of NVIDIA's Parakeet TDT 0.6b v3, in the [Core ML build](https://huggingface.co/FluidInference/parakeet-ultra-coreml) by FluidInference. CC BY 4.0.
- Speaker labels: [FluidInference/speaker-diarization-coreml](https://huggingface.co/FluidInference/speaker-diarization-coreml), a Core ML build of [pyannote speaker-diarization-community-1](https://huggingface.co/pyannote/speaker-diarization-community-1) (CC BY 4.0). See the model page for its terms.
- FluidAudio: Apache 2.0.
