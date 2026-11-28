#!/bin/zsh
# Sequential benchmark runs. Usage: ./run_all.sh STAGE...   (stages: wk fa py)
cd "$(dirname "$0")"
zmodload zsh/datetime
export HF_HOME=$PWD/hf
F=vendor/FluidAudio-0.18.4/.build/release/fluidaudiocli
PY=.venv/bin/python
SETS=("fleurs_en en" "fleurs_cs cs" "fleurs_sk sk" "yt_cs cs" "yt_sk sk" "yt_en_1h en")
t() {  # t LABEL CMD...  -> appends wall seconds to out/times.tsv
  local label=$1; shift
  local s=$EPOCHREALTIME
  "$@" > out/log_$label.out 2> out/log_$label.err
  local rc=$?
  local e=$EPOCHREALTIME
  printf "%s\t%.1f\t%d\n" $label $((e - s)) $rc | tee -a out/times.tsv
}
for stage in "$@"; do
case $stage in
wk)
  mkdir -p out/wk
  for s in $SETS; do set -- ${=s}
    t wk_$1 whisperkit-cli transcribe --audio-path audio/$1.wav --model large-v3-v20240930_turbo --language $2 \
      --diarization --word-timestamps --download-model-path models/wk --download-tokenizer-path models/wk \
      --report --report-path out/wk
  done ;;
fa)
  t fa_warm_ultra $F transcribe audio/warm.wav --model-version ultra --model-dir models/fa
  t fa_warm_v3 $F transcribe audio/warm.wav --model-version v3 --model-dir models/fa
  t fa_warm_diar $F process audio/warm.wav --mode offline --output out/fa_diar_warm.json
  for s in $SETS; do set -- ${=s}
    t fa_ultra_$1 $F transcribe audio/$1.wav --model-version ultra --model-dir models/fa --language $2 --word-timestamps --output-json out/fa_ultra_$1.json
    t fa_v3_$1 $F transcribe audio/$1.wav --model-version v3 --model-dir models/fa --language $2 --word-timestamps --output-json out/fa_v3_$1.json
    t fa_diar_$1 $F process audio/$1.wav --mode offline --output out/fa_diar_$1.json
  done ;;
py)
  t py_warm_parakeet $PY asr_py.py parakeet en audio/warm.wav out/py_warm_p.json
  t py_warm_turbo $PY asr_py.py whisper-turbo en audio/warm.wav out/py_warm_t.json
  for s in $SETS; do set -- ${=s}
    t py_parakeet_$1 $PY asr_py.py parakeet $2 audio/$1.wav out/py_parakeet_$1.json
    t py_turbo_$1 $PY asr_py.py whisper-turbo $2 audio/$1.wav out/py_turbo_$1.json
  done
  t py_warm_large $PY asr_py.py whisper-large en audio/warm.wav out/py_warm_l.json
  for s in "fleurs_cs cs" "fleurs_sk sk"; do set -- ${=s}
    t py_large_$1 $PY asr_py.py whisper-large $2 audio/$1.wav out/py_large_$1.json
  done ;;
esac
done
