"""Build one long test file per language from FLEURS test clips, with its reference transcript.

Usage: python make_fleurs.py LANG_DIR OUT_PREFIX [MINUTES]
Clips are joined with 1 s of silence. One clip per distinct sentence, in file order.
Set NO_DIGITS=1 to skip sentences containing digits, so number formatting does not affect scoring.
"""
import os, re, subprocess, sys, tempfile
from pathlib import Path

src, prefix = Path(sys.argv[1]), sys.argv[2]
limit = float(sys.argv[3]) * 60 if len(sys.argv) > 3 else 20 * 60
seen, clips, refs, total = set(), [], [], 0.0
for line in (src / "test.tsv").read_text(encoding="utf-8").splitlines():
    sid, wav, raw, _norm, _chars, samples, _gender = line.split("\t")
    path = src / "test" / wav
    if sid in seen or not path.exists() or (os.environ.get("NO_DIGITS") and re.search(r"\d", raw)):
        continue
    seen.add(sid)
    clips.append(path); refs.append(raw); total += int(samples) / 16000 + 1
    if total >= limit:
        break
with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False) as f:
    for c in clips:
        f.write(f"file '{c.resolve()}'\nfile '{Path('silence.wav').resolve()}'\n")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", "anullsrc=r=16000:cl=mono",
                "-t", "1", "silence.wav"], check=True)
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", f.name,
                "-ar", "16000", "-ac", "1", f"{prefix}.wav"], check=True)
Path(f"{prefix}.ref.txt").write_text("\n".join(refs) + "\n", encoding="utf-8")
print(prefix, len(clips), "clips", round(total / 60, 1), "min")
