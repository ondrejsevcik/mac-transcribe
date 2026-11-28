# Benchmark results

Run on 2026-11-28 on the baseline machine (M1 Pro, 32 GB, macOS 26). One run per measurement, models already downloaded and warm.

## Candidates

| Name | Transcription | Speaker labels | Runtime |
|---|---|---|---|
| FluidAudio Ultra | Parakeet Ultra (Core ML) | FluidAudio offline diarizer (pyannote community-1, Core ML) | FluidAudio 0.18.4, built from source |
| FluidAudio v3 | Parakeet TDT 0.6b v3 (Core ML) | same | same |
| WhisperKit | Whisper large-v3-turbo (Core ML) | built in (`--diarization`) | `whisperkit-cli` 1.1.1 from Homebrew |
| Nemotron | NVIDIA Nemotron 3.5 Transcribe 30B, IQ4_NL GGUF | built in (`--diarize`) | NeMo-Speech.cpp 0.3.0, prebuilt Metal build |
| Python Whisper | Whisper large-v3-turbo (MLX) | not tested | mlx-whisper 0.4.3 |
| Python Parakeet | Parakeet TDT 0.6b v3 (MLX) | not tested | parakeet-mlx 0.7.0 |

## Speed

Wall time including speaker labels, except the Python rows (transcription only).

| File | Audio | FluidAudio Ultra | WhisperKit | Nemotron |
|---|---|---|---|---|
| English podcast | 60 min | 31 s | 263 s | not run |
| English podcast | 180 min | 100 s | not run | not run (1-hour input limit) |
| Slovak interview | 46 min | 30 s | 321 s | not run |
| Czech interview | 18 min | 11 s | 127 s | 223 s |
| Read speech, per language | 20 min | 10 to 12 s | 74 to 118 s | 147 to 191 s |

Per hour of audio: FluidAudio about 0.5 min, WhisperKit 4 to 7 min, Nemotron about 9 min.
Python Whisper took 72 to 82 s and Python Parakeet 24 s per 20-minute file, without speaker labels.

Peak memory: FluidAudio about 1.1 GB on the 3-hour file, Nemotron about 22 GB.

## Accuracy

Word error rate, lower is better. Test audio is FLEURS test clips joined into one 20-minute file per language, scored against the FLEURS reference text after lowercasing and removing punctuation.

Set A includes sentences with digits, so a model that writes a number differently from the reference is penalised.
Set B leaves those sentences out and is the fairer comparison.

| Candidate | English A | Czech A | Slovak A | English B | Czech B | Slovak B |
|---|---|---|---|---|---|---|
| FluidAudio Ultra | 6.2% | 10.8% | 8.6% | 5.7% | 8.8% | 8.3% |
| Nemotron | 6.9% | 11.5% | 8.8% | | 6.7% | 7.5% |
| FluidAudio v3 | 8.3% | 15.4% | 19.0% | | | |
| WhisperKit | 11.3% | 13.5% | 17.4% | | 12.9% | |
| Python Whisper | 16.4% | 13.6% | | | | |
| Python Parakeet | 44.9% | 27.8% | | | | |

Empty cells were not run. Nemotron's Czech A figure is with the punctuated prompt; its default prompt scored 12.2%.
Python Parakeet's errors are mostly dropped words, which points to a chunk-joining problem on long files; not investigated.

## Other checks

- 3-hour file on FluidAudio Ultra: no repeated passages, word timestamps run to the end of the file.
- Language: FluidAudio cannot be forced to a language. In the Czech and Slovak files checked by eye, Czech came out as Czech and Slovak as Slovak.
- Speaker counts found (FluidAudio / WhisperKit): Czech interview 6 / 8, Slovak interview 4 / 5, English podcast 4 / 4. Not scored against ground truth.

## Two-speaker Czech podcast

YouTube video `C1JfiZz41rM`, 49 minutes, two speakers, no human transcript (auto-generated captions only).

| | FluidAudio Ultra | Nemotron |
|---|---|---|
| Wall time, with speaker labels | 32 s | 579 s |
| Speakers found | 2 | 2 |
| Speaker turns | 23 | 53, of which 15 are one or two words |
| Share of words per speaker | 49% / 51% | 80% / 20% |
| Word disagreement with YouTube captions | 10.5% | 11.6% |

The two transcripts disagree with each other on 9.4% of words. The caption figures measure agreement between recognisers, not accuracy.
Speaker changes match within a few seconds for the first 30 minutes. After that Nemotron keeps several stretches with the first speaker that FluidAudio gives to the second; in the one checked by reading (45:25, which opens with a reply disagreeing with the previous point), FluidAudio's change of speaker fits the content. Not verified by listening.
At about 12 minutes per hour of audio, Nemotron is over the 10-minute limit on this recording.

## Limits of this benchmark

- Accuracy was scored on read speech only. Conversational recordings were checked by eye, not scored, because they have no reference transcript.
- Speaker labelling was not scored.
- Each measurement is a single run.

## Reproducing

- `make_fleurs.py` builds the test files from the FLEURS test sets (`google/fleurs` on Hugging Face). `NO_DIGITS=1` builds set B.
- `run_all.sh` runs the candidates in sequence and records wall time. `wer.py` scores a transcript.
- Conversational audio: YouTube videos `ZAzWPE9CItg` (English), `IBdKOtTlJ-Y` (Czech), `K_pWy3DEu-c` (Slovak), audio track only.
