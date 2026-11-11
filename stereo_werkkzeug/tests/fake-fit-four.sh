#!/bin/sh
# A stand-in for swz-fit itself, for the proof that the window takes a fitter's answer of several procedures for one
# picture: it speaks swz-fit's lines and answers with four procedures, one for each quarter of the picture (the
# reference scripts; it fits nothing).   fake-fit-four.sh [--full FULL.ppm] PICTURE.ppm OUTDIR
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
while [ $# -gt 2 ]; do shift; done
OUT=$2
echo "note a stand-in: four procedures for one picture, one for each quarter"
k=0
for win in "0 0" "0.5 0" "0 0.5" "0.5 0.5"; do
  cp "$HERE/reference/fit/brick-step0.script" "$OUT/q$k.r00.script"
  cp "$HERE/reference/fit/brick.script" "$OUT/q$k.r01.script"
  echo "step $k 0 4 212 $OUT/q$k.r00.script Tiles, Noise in the faces, Ramp"
  echo "step $k 1 10 542 $OUT/q$k.r01.script + pits (Scatter, Shade)"
  echo "procedure $k $win 0.5 $OUT/q$k.r01.script"
  k=$((k+1))
done
echo "done 0.0"
