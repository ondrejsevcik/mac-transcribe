"""Word error rate of a hypothesis text against a reference text.

Usage: python wer.py REF.txt HYP.txt   (HYP may be .json with a "text" field)
Both sides are lowercased and stripped of punctuation and <tags> before comparing.
"""
import json, re, sys, unicodedata
import jiwer

def load(p):
    s = open(p, encoding="utf-8").read()
    return json.loads(s)["text"] if p.endswith(".json") else s

def norm(s):
    s = unicodedata.normalize("NFC", s).lower()
    s = re.sub(r"<[^>]+>", " ", s)
    s = re.sub(r"[^\w\s]", " ", s, flags=re.UNICODE).replace("_", " ")
    return " ".join(s.split())

ref, hyp = norm(load(sys.argv[1])), norm(load(sys.argv[2]))
m = jiwer.process_words(ref, hyp)
print(f"WER {m.wer*100:.1f}%  words {len(ref.split())}  sub {m.substitutions} del {m.deletions} ins {m.insertions}")
