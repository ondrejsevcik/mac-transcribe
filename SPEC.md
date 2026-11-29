# transcribe: spec

Status: implemented. The model was chosen by benchmark; see bench/RESULTS.md.

## Purpose

A command line tool for Apple Silicon Macs that turns one local audio file into a transcript, entirely on the device.
The transcript is almost never read by a person; it is fed to an AI tool for further work.
The tool does one thing: speech in, text out. Downloading, translating and summarising are jobs for other tools.

## Requirements

### Input

- One file per call. Several files means several calls.
- Any local audio file ffmpeg can decode.
- Local video files are accepted only because ffmpeg reads their audio track with no extra code. If video ever needs its own logic, it is dropped.
- No URLs and no downloading.
- No reading from stdin; `-` as the file is a usage error.
- Recordings of up to 3 hours must work.
- Content: meetings and calls, voice memos, podcasts, talks, interviews. One to several speakers.

### Languages

- English (the main use), Czech and Slovak.
- One language per recording. Mixed-language recordings are out of scope.
- The transcript is always in the spoken language. No translation.
- There is no language flag. The chosen model covers all three languages in one and picks the language itself; it cannot be forced, so a flag would do nothing. The original requirement was that the caller states the language; it was dropped when the model was chosen.
- Czech and Slovak accuracy is expected to be clearly below English (roughly 1 word in 10 wrong on clean read speech, more on meetings). The acceptable level is set by the benchmark.

### Speaker labels

- Part of the first version, always on.
- Generic labels: `Speaker 1`, `Speaker 2`, numbered in order of first appearance. A single-speaker file is all `Speaker 1`.
- Labels are best-effort: on poor recordings the speaker count can be wrong and labels can swap.
- Overlapping speech is assigned to the dominant speaker.
- No names, no recognising voices across recordings.

### Speed and accuracy

- A 1-hour file is transcribed and speaker-labelled in under 5 minutes ideally, 10 minutes at most. The baseline machine for these targets is an M1 Pro with 32 GB.
- A 3-hour file therefore takes under 15 minutes ideally, 30 minutes at most.
- Within that budget, accuracy wins over speed.

### Output

- The transcript goes to stdout. Progress and errors go to stderr. Pipes and redirects decide where it is saved.
- Progress on stderr is sparse and line-based, and silent when stderr is not a terminal.
- Default format: plain text, one block per speaker turn, each starting with a timestamp and the speaker label:

  ```
  [00:00:04] Speaker 1:
  So the plan for this week is to finish the import and then look at the reports.

  [00:00:11] Speaker 2:
  Sounds good. I can take the reports.
  ```

- Consecutive segments by the same speaker are merged into one block. A block is split after about 60 seconds at a sentence end, so a long monologue still has usable timestamps.
- `--json` gives one object: `duration` (seconds) and `segments`, each with `start` and `end` (float seconds), `speaker` (same string as the text format) and `text`. No word-level entries.

### Errors and edge cases

- Exit code 0 on success. Non-zero on failure, with a one-line reason on stderr and nothing on stdout.
- Failures: file missing, unreadable or a folder, no audio track, ffmpeg missing, model missing while offline.
- A closed stdout is a failure reported at the start, before any transcription.
- A file with no speech (silence or music only) is a success: exit 0 and a note on stderr. Text output is empty; `--json` prints the object with an empty `segments` list, so the output always parses.
- When there is too little speech to tell speakers apart (a clip of a second or two), the words are kept and all labelled `Speaker 1`.
- Nothing but the transcript reaches stdout, including diagnostics that Core ML prints itself; those are sent to stderr.

### Long runs under AI agents

Agent shell commands often time out after 2 to 10 minutes, and a killed run leaves nothing.
For long files the documented pattern is to run in the background and redirect: `transcribe talk.m4a > talk.txt`.

### Privacy and setup

- Fully local. No audio or text leaves the Mac.
- First use downloads the models to a stated cache directory, with a notice on stderr. After that the tool makes no network calls at all.
- Models that need a Hugging Face account or licence click are avoided unless they are clearly better.
- Licence attribution for the models is kept in the README where the licence requires it.

### Interface

```
transcribe [--json] FILE
```

Installed as a single `transcribe` command on the PATH.

## Repository

- The repo is meant to be published. It holds no private or machine-specific information: no personal paths, names, accounts or recordings.
- Models are downloaded at first use into a cache outside the repo and are never committed.
- Benchmark audio and model outputs are not committed either; the repo keeps only the scripts and the list of public source URLs needed to reproduce them.

## Out of scope

- Translation.
- URL or podcast downloading.
- Batch mode, folders, watch folders.
- Forcing a language, and mixed-language recordings.
- Named speakers and voice recognition across recordings.
- Vocabulary or spelling hints.
- MCP server, HTTP API, GUI.
- Live or microphone transcription.

## Decision

One model pipeline, chosen by benchmark on 2026-11-28: FluidAudio with Parakeet Ultra for transcription and its offline diarizer for speaker labels.
It was the fastest candidate by a wide margin (about half a minute per hour of audio) and the most accurate except for NVIDIA Nemotron 3.5 Transcribe, which was slightly better on Czech and Slovak but took 9 to 12 minutes per hour, about 22 GB of memory, and is limited to one-hour inputs.
A second, slower high-accuracy mode was considered and left out to keep the tool to a single model.

Measurements, candidates and method are in bench/RESULTS.md.
