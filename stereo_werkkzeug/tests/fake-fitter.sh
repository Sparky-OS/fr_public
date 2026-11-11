#!/bin/sh
# A stand-in for the fitter in the proofs of its adapter (swz-fit) and of the editor's Fit tool: it speaks as the
# fitter does (its notes on standard error, "rung K: LABEL: N operators, B bytes", "done: ...") and writes the
# reference answers of tests/reference/fit as the rungs. It fits nothing: the real fitter's own proof is its own.
#   fake-fitter.sh mfit WHOLE.ppm PREFIX [full=FULL.ppm] [name=value ...]
# FAKE_FITTER_SECONDS: how long it takes (0); FAKE_FITTER_MODE: ok (default), refuse, crash, silent.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
[ "${1:-}" = mfit ] && [ $# -ge 3 ] || { echo "usage: p2p mfit WHOLE.ppm OUT-PREFIX" >&2; exit 2; }
WHOLE=$2; PREFIX=$3
head -c 2 "$WHOLE" | grep -q P6 || { echo "$WHOLE is not a binary PPM" >&2; exit 1; }
SIZE=$(sed -n 2p "$WHOLE")
echo "the picture: ${SIZE% *} by ${SIZE#* }; a stand-in reads nothing" >&2
for a in "$@"; do case "$a" in full=*) echo "full size: $(sed -n 2p "${a#full=}")" >&2 ;; esac; done
n=0
while [ "$n" -lt "${FAKE_FITTER_SECONDS:-0}" ]; do echo "  reading: second $n" >&2; sleep 1; n=$((n+1)); done
case "${FAKE_FITTER_MODE:-ok}" in
  refuse) echo "the picture must be square (${SIZE})" >&2; exit 1 ;;
  crash) kill -SEGV $$ ;;
  silent) exit 0 ;;
esac
cp "$HERE/reference/fit/brick-step0.script" "$PREFIX.r00.script"
cp "$HERE/reference/fit/brick.script" "$PREFIX.r01.script"
cp "$HERE/reference/fit/brick.script" "$PREFIX.whole.script"
cp "$HERE/reference/fit/brick.script" "$PREFIX.script"
echo "rung 0: Tiles, Noise in the faces, Ramp: 4 operators, 212 bytes" >&2
echo "rung 1: + pits (Scatter, Shade): 10 operators, 542 bytes" >&2
echo "done: the whole picture's procedure 10 operators, 542 bytes; 0.0 s" >&2
