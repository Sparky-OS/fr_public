#!/bin/sh
# A stand-in for the fitter in the proofs of its adapter (swz-fit) and of the editor's Fit tool: it speaks as the
# fitter does (its notes on standard error, "rung K: LABEL: N operators, B bytes", "done: ...") and writes the
# reference answers of tests/reference/fit as the rungs. It fits nothing: the real fitter's own proof is its own.
#   fake-fitter.sh mfit WHOLE.ppm PREFIX [full=FULL.ppm] [name=value ...]
# FAKE_FITTER_LOG: a file every command line is added to (what the adapter asked for).
# FAKE_FITTER_SECONDS: how long it takes (0); FAKE_FITTER_MODE: ok (default), refuse, crash, silent.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
[ -n "${FAKE_FITTER_LOG:-}" ] && echo "$*" >> "$FAKE_FITTER_LOG"
# The fitter's joining commands, as stand-ins too: the parts' operators under one Quad, Grid or Stack (the words
# of the join are the fitter's own shape; the means are not measured: every one is middle grey).
#   fake-fitter.sh quad OUT TL TR BL BR [seam=..] [band=..]
#   fake-fitter.sh grid OUT COLS ROWS TILE... [seam=..] [band=..]
#   fake-fitter.sh stack OUT BOTTOM [mask=.. amount=.. lo=.. hi=..] LAYER...
case "${1:-}" in quad|grid|stack)
  KIND=$1; OUT=$2; shift 2
  COLS=2; ROWS=2
  if [ "$KIND" = grid ]; then COLS=$1; ROWS=$2; shift 2; fi
  SEAM=3; MASKS=""; k=0; ROOTS=""; PHOTO=""
  : > "$OUT.tmp"
  for a in "$@"; do
    case "$a" in
      seam=cut) SEAM=0 ;; seam=mix) SEAM=1 ;; seam=keep) SEAM=2 ;; seam=smooth) SEAM=3 ;;
      photo=*) PHOTO=$(echo "${a#photo=}" | tr ',' ' ') ;;
      mask=alpha) MASKS="$MASKS 0" ;; mask=height) MASKS="$MASKS 1" ;; mask=dark) MASKS="$MASKS 2" ;; mask=light) MASKS="$MASKS 3" ;;
      *=*) ;;
      *)
        [ -r "$a" ] || { echo "$KIND: $a is not there" >&2; exit 1; }
        awk -v p="p$k" '$1 == "out" { next } NF >= 3 { $1 = p "_" $1; if ($3 != "-") { n = split($3, a, ","); s = ""; for (i = 1; i <= n; i++) s = s (i > 1 ? "," : "") p "_" a[i]; $3 = s } print }' "$a" >> "$OUT.tmp"
        ROOTS="$ROOTS${ROOTS:+,}p${k}_$(awk '$1 == "out" { print $2 }' "$a")"
        k=$((k+1)) ;;
    esac
  done
  GREY="ff808080"
  case "$KIND" in
    quad) [ "$k" = 4 ] || { echo "quad: four procedures, $k given" >&2; exit 1; }
          if [ -n "$PHOTO" ]; then
            # version 3 (row 1022, continuation 4): the tone 1 and the photograph's four means given
            W="3 $SEAM 3cf5c28f $GREY $GREY $GREY $GREY 0 1"; for m in $PHOTO; do W="$W ff$m"; done
            echo "j Quad $ROOTS $W" >> "$OUT.tmp"
          else
            echo "j Quad $ROOTS 1 $SEAM 3cf5c28f $GREY $GREY $GREY $GREY" >> "$OUT.tmp"
          fi ;;
    grid) [ "$k" = $((COLS*ROWS)) ] || { echo "grid: $COLS by $ROWS tiles take $((COLS*ROWS)) procedures, $k given" >&2; exit 1; }
          if [ "$COLS" -gt 4 ] || [ "$ROWS" -gt 4 ] || [ -n "$PHOTO" ]; then
            # version 3 (row 1022, continuation 4): 16 means, the overlap and the tone, 16 more means, 32 photograph means
            W="3 $COLS $ROWS $SEAM 3cf5c28f"; i=0
            while [ $i -lt 16 ]; do W="$W $GREY"; i=$((i+1)); done
            W="$W 00000000 $([ -n "$PHOTO" ] && echo 1 || echo 0)"; i=0
            while [ $i -lt 16 ]; do W="$W $GREY"; i=$((i+1)); done
            for m in $PHOTO; do W="$W ff$m"; i=$((i+1)); done
            while [ $i -lt 48 ]; do W="$W $GREY"; i=$((i+1)); done
            echo "j Grid $ROOTS $W" >> "$OUT.tmp"
          else
            echo "j Grid $ROOTS 1 $COLS $ROWS $SEAM 3cf5c28f $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY $GREY" >> "$OUT.tmp"
          fi ;;
    stack) [ "$k" -ge 2 ] && [ "$k" -le 4 ] || { echo "stack: two to four procedures, $k given" >&2; exit 1; }
          set -- $MASKS
          echo "j Stack $ROOTS 1 ${1:-0} 3f000000 3ecccccd 3f19999a ${2:-0} 3f000000 3ecccccd 3f19999a ${3:-0} 3f000000 3ecccccd 3f19999a" >> "$OUT.tmp" ;;
  esac
  echo "out j" >> "$OUT.tmp"
  mv "$OUT.tmp" "$OUT"
  N=$(grep -vc '^out' "$OUT")
  echo "$KIND: $N operators, $((N*54)) bytes (a stand-in's join)" >&2
  exit 0 ;;
esac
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
# a kind asked: the levels the real fitter writes beside a procedure with its kind's relief (here the reference
# answer's own height stands for it)
for a in "$@"; do case "$a" in kind=*)
  echo "0 128 255" > "$PREFIX.relief"
  echo "the relief's three levels: the deepest point at 0, the surface at 128, the highest point at 255 (a stand-in: the reference answer's own height)" >&2 ;; esac; done
echo "rung 0: Tiles, Noise in the faces, Ramp: 4 operators, 212 bytes" >&2
echo "rung 1: + pits (Scatter, Shade): 10 operators, 542 bytes" >&2
echo "done: the whole picture's procedure 10 operators, 542 bytes; 0.0 s" >&2
