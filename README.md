# transcribe

An hour of audio becomes a transcript with speaker labels in about half a minute, entirely on your Mac.

![Terminal showing transcribe printing a two-speaker transcript with timestamps, then one segment as JSON](docs/screenshot.svg)

`transcribe` is a small command line tool for Apple Silicon Macs. It takes one audio or video file, such as a podcast, an interview or a meeting recording, and prints who said what, and when.
No account, no API key, no upload: the recording never leaves the machine.

- **Local.** After the models are downloaded on first run, the tool makes no network calls at all.
- **Fast.** About 100 times faster than real time on an M1 Pro, speaker labels included.
- **21 languages.** The model picks the language itself. English, Czech and Slovak are tested.
- **Any format.** Whatever ffmpeg can read, video files included.
- **Made for pipes.** The transcript goes to stdout as text or JSON, and nothing else does.

## Why it exists

Recordings of meetings, calls, interviews and voice memos are far more useful as text, mostly because text can be handed to an AI tool to summarise, search or pull action items from.
Those are also the recordings least suited to being uploaded to someone else's server.

The tool is built on a few principles:

- **Local only, always.** There is no cloud mode to switch on by accident, and no telemetry. The only network use is the one-off model download.
- **One job.** One file in, one transcript out. Downloading, translating and summarising are jobs for other tools, and the shell connects them.
- **Fast enough not to plan around.** Transcribing a long recording should be something you do on a whim, not a job you leave running.
- **Small enough to read.** About 350 lines of Swift, one Swift package ([FluidAudio](https://github.com/FluidInference/FluidAudio)), and ffmpeg for decoding. No Python, no runtime to keep alive.
- **Nothing to configure.** The only option is `--json`. One model does every language, so there is no model or language to choose.
- **Measured, not assumed.** The model was chosen by benchmarking six candidates, and the numbers below, including the unflattering ones, come from that.

## Speed

Measured on an M1 Pro with 32 GB, speaker labels included:

| Recording | Length | Time |
|---|---|---|
| English podcast | 1 hour | 31 s |
| English podcast | 3 hours | 100 s |
| Czech interview | 18 min | 11 s |
| Slovak interview | 46 min | 30 s |

Memory use peaks at about 1.1 GB on the 3-hour file.

For comparison, Whisper large-v3-turbo with WhisperKit took 263 seconds on the same 1-hour podcast and got more words wrong on all three tested languages.

These times are for the two models themselves. The tool adds ffmpeg decoding and start-up, which brings an hour to about 35 seconds.
The full comparison and method are in [bench/RESULTS.md](bench/RESULTS.md).

## Languages

The model recognises 25 European languages. The tool restricts output to Latin script, which leaves 21:

Croatian, Czech, Danish, Dutch, English, Estonian, Finnish, French, German, Hungarian, Italian, Latvian, Lithuanian, Maltese, Polish, Portuguese, Romanian, Slovak, Slovenian, Spanish and Swedish.

Bulgarian, Russian, Ukrainian and Greek are not supported.

Only English, Czech and Slovak have been tested here. The others rest on the model's own claims.
The language cannot be forced: the model decides, and in testing it decided correctly.

## Install

Requirements: macOS 26 or later on Apple Silicon, Swift 6.2 or later (Xcode or the Command Line Tools), and ffmpeg.

```
brew install ffmpeg
git clone https://github.com/ondrejsevcik/mac-transcribe.git
cd mac-transcribe
make install        # builds and copies the binary to ~/.local/bin
```

Use `make install PREFIX=/usr/local` for another location. Make sure the `bin` folder of the chosen location is on your `PATH`.

The first build needs network access to fetch the FluidAudio library.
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
- `--json`: an object with `duration` in seconds and `segments`, each with `start` and `end` (seconds from the start of the recording), `speaker` and `text`.
- Exit code 0 on success, non-zero with a one-line reason on stderr otherwise. A file with no speech is a success: empty text output, or an empty `segments` list with `--json`.
- A file name that starts with a dash goes after `--`: `transcribe -- -odd-name.m4a`. Reading from stdin is not supported.
- Progress lines appear on stderr only when it is a terminal.

### Calling it from an AI agent

A 3-hour recording takes about two minutes. If the agent's shell has a short timeout, redirect to a file and read that:

```
transcribe long-meeting.m4a > long-meeting.txt
```

## What to expect

- Accuracy: about 6% of words wrong on clean English read speech and about 9% on Czech and Slovak. Conversations and poor recordings do worse, and names and jargon are often misspelt.
- Speaker labels are best-effort. `Speaker 1` is whoever speaks first. On poor recordings the speaker count can be wrong and labels can swap. Overlapping speech goes to the dominant speaker.
- Speakers are numbered, not named, and the tool does not recognise a voice from one recording to the next.

The requirements and what was deliberately left out are in [SPEC.md](SPEC.md).

## How it works

ffmpeg decodes the file to 16 kHz mono. [FluidAudio](https://github.com/FluidInference/FluidAudio) runs two Core ML models on the GPU and Neural Engine: Parakeet Ultra for the words and their timings, and an offline diarizer for who spoke when. Each word is given to the speaker active at its midpoint, and consecutive words by one speaker become a block.

## Development

`make build` builds the tool, `make test` runs the unit tests, and `make smoke` runs end-to-end checks with real audio. [AGENTS.md](AGENTS.md) describes the layout and the project's rules for coding agents and contributors.

The scope is narrow on purpose. Before proposing a feature, check the "Out of scope" list in [SPEC.md](SPEC.md).

## Licences

The code in this repository is released into the public domain under the [Unlicense](LICENSE).

That covers this code only. The tool builds on the components below, which keep their own terms. The models are downloaded at first run and are not part of this repository. A compiled binary contains FluidAudio, so anyone redistributing binaries must follow its Apache 2.0 terms.

- Speech recognition: [Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) by moondream, a retraining of NVIDIA's Parakeet TDT 0.6b v3, in the [Core ML build](https://huggingface.co/FluidInference/parakeet-ultra-coreml) by FluidInference. CC BY 4.0.
- Speaker labels: [FluidInference/speaker-diarization-coreml](https://huggingface.co/FluidInference/speaker-diarization-coreml), a Core ML build of [pyannote speaker-diarization-community-1](https://huggingface.co/pyannote/speaker-diarization-community-1) (CC BY 4.0). See the model page for its terms.
- FluidAudio: Apache 2.0.
