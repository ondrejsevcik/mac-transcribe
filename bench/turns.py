"""Merge word timings and speaker segments into speaker turns, and print them.

Usage: python turns.py fa ASR.json DIAR.json | python turns.py nemo OUT.json
Each word goes to the speaker whose segment covers its midpoint (nearest segment otherwise).
"""
import json, sys

def fa_words(asr, diar):
    segs = sorted(json.load(open(diar))["segments"], key=lambda s: s["startTimeSeconds"])
    out = []
    for w in json.load(open(asr))["wordTimings"]:
        mid = (w["startTime"] + w["endTime"]) / 2
        best = min(segs, key=lambda s: 0 if s["startTimeSeconds"] <= mid <= s["endTimeSeconds"]
                   else min(abs(mid - s["startTimeSeconds"]), abs(mid - s["endTimeSeconds"])))
        out.append((w["startTime"], best["speakerId"], w["word"]))
    return out

def nemo_words(path):
    return [(w["start"], f"S{w.get('speaker')}", w["word"]) for w in json.load(open(path))["words"]]

def turns(words):
    order, result = {}, []
    for start, spk, word in words:
        label = order.setdefault(spk, len(order) + 1)
        if result and result[-1][1] == label:
            result[-1][2].append(word)
        else:
            result.append((start, label, [word]))
    return result

if __name__ == "__main__":
    words = fa_words(sys.argv[2], sys.argv[3]) if sys.argv[1] == "fa" else nemo_words(sys.argv[2])
    for start, label, ws in turns(words):
        h, rem = divmod(int(start), 3600)
        print(f"[{h:02d}:{rem // 60:02d}:{rem % 60:02d}] Speaker {label}: {' '.join(ws)}\n")
