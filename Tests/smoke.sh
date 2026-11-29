#!/bin/sh
# End-to-end checks of exit codes and what lands on stdout. Needs the built binary, ffmpeg, and the
# models (downloaded on first run). Usage: Tests/smoke.sh [path-to-transcribe]
T=$(cd "$(dirname "${1:-.build/release/transcribe}")" && pwd)/$(basename "${1:-.build/release/transcribe}")
D=$(mktemp -d) && trap 'rm -rf "$D"' EXIT && cd "$D" || exit 1
failures=0

check() { # check NAME EXPECTED_EXIT STDOUT_PATTERN(or "empty") COMMAND...
    name=$1 want=$2 pattern=$3
    shift 3
    "$@" >out 2>err
    got=$?
    if [ "$got" != "$want" ]; then
        echo "FAIL $name: exit $got, wanted $want" && failures=$((failures + 1)) && return
    fi
    if [ "$pattern" = empty ]; then
        [ -s out ] && echo "FAIL $name: stdout not empty" && failures=$((failures + 1)) && return
    elif ! grep -q "$pattern" out; then
        echo "FAIL $name: stdout lacks '$pattern'" && failures=$((failures + 1)) && return
    fi
    echo "ok   $name"
}

say -o speech.aiff "This is a short test of the transcription tool. It should print these words." || exit 1
say -o short.aiff "Hello there."
ffmpeg -v error -f lavfi -i anullsrc=r=16000:cl=mono -t 5 silence.wav
ffmpeg -v error -f lavfi -i color=c=black:s=64x64:r=1 -t 2 -an noaudio.mp4
cp speech.aiff "2026-11-28T10:30.aiff"
cp speech.aiff ./-dash.aiff

check "speech as text" 0 '^\[00:00:00\] Speaker 1:$' "$T" speech.aiff
check "speech as json" 0 '"text" : ' "$T" --json speech.aiff
check "very short speech" 0 'Speaker 1' "$T" short.aiff
check "silence" 0 empty "$T" silence.wav
check "silence as json" 0 '"segments" : \[' "$T" --json silence.wav
check "video without audio" 1 empty "$T" noaudio.mp4
check "missing file" 1 empty "$T" nope.wav
check "folder instead of a file" 1 empty "$T" .
cp speech.aiff locked.aiff && chmod 000 locked.aiff
check "unreadable file" 1 empty "$T" locked.aiff
check "stdin dash" 2 empty "$T" -
check "not a media file" 1 empty "$T" err
check "name with a colon" 0 'Speaker 1' "$T" "2026-11-28T10:30.aiff"
check "name with a leading dash" 0 'Speaker 1' "$T" -- -dash.aiff
check "unknown option" 2 empty "$T" --nope speech.aiff
check "no arguments" 2 empty "$T"
check "help" 0 'Usage: transcribe' "$T" --help
check "version" 0 '^[0-9][0-9.]*$' "$T" --version

"$T" speech.aiff >&- 2>err
[ $? = 1 ] && echo "ok   closed stdout" || { echo "FAIL closed stdout: exit was not 1" && failures=$((failures + 1)); }

"$T" noaudio.mp4 >/dev/null 2>err
[ "$(wc -l <err)" -eq 1 ] && echo "ok   one-line error" || { echo "FAIL error is not one line:" && cat err && failures=$((failures + 1)); }

"$T" speech.aiff 2>err >/dev/null
[ -s err ] && { echo "FAIL stderr not empty on success:" && cat err && failures=$((failures + 1)); } || echo "ok   quiet stderr on success"

[ "$failures" = 0 ] && echo "all passed" || { echo "$failures failed" && exit 1; }
