"""Run one Python ASR engine on one file and save text, segments and timing as JSON.

Usage: python asr_py.py parakeet|whisper-turbo|whisper-large LANG AUDIO OUT.json
"""
import json, sys, time
from pathlib import Path

engine, lang, audio, out = sys.argv[1:5]
t0 = time.monotonic()
if engine == "parakeet":
    from parakeet_mlx import from_pretrained
    model = from_pretrained("mlx-community/parakeet-tdt-0.6b-v3")
    t1 = time.monotonic()
    r = model.transcribe(audio, chunk_duration=120.0, overlap_duration=15.0)
    segments = [{"start": s.start, "end": s.end, "text": s.text.strip()} for s in r.sentences]
    words = [{"start": t.start, "end": t.end, "text": t.text} for s in r.sentences for t in s.tokens]
else:
    import mlx_whisper
    repo = {"whisper-turbo": "mlx-community/whisper-large-v3-turbo",
            "whisper-large": "mlx-community/whisper-large-v3-mlx"}[engine]
    t1 = time.monotonic()
    r = mlx_whisper.transcribe(audio, path_or_hf_repo=repo, language=lang, word_timestamps=True,
                               condition_on_previous_text=False, hallucination_silence_threshold=2.0,
                               verbose=None)
    segments = [{"start": s["start"], "end": s["end"], "text": s["text"].strip()} for s in r["segments"]]
    words = [{"start": w["start"], "end": w["end"], "text": w["word"]} for s in r["segments"] for w in s.get("words", [])]
t2 = time.monotonic()
Path(out).write_text(json.dumps({
    "engine": engine, "language": lang, "load_seconds": round(t1 - t0, 1), "run_seconds": round(t2 - t1, 1),
    "text": " ".join(s["text"] for s in segments), "segments": segments, "words": words,
}, ensure_ascii=False), encoding="utf-8")
print(engine, lang, audio, "load", round(t1 - t0, 1), "run", round(t2 - t1, 1))
