#!/bin/sh
# A tile's procedure fitted with its neighbours' margin (Quad and Grid version 2, row 508 milestone 4): the proof.
#   overlap.sh FITTER OUT [BUILD_DIR]
# FITTER is the fitter program (swz-p2p); OUT a folder for what is made; BUILD_DIR, when given, holds wz and swz-fit.
#
# What is checked, each against a value that does not come from the drawing under test:
#   1. joining four procedures with overlap=0 writes the bytes the join without the option writes (version 1);
#      with overlap=0.125 the Quad is version 2 and carries the overlap word (0x3e000000);
#   2. the picture repeats: a Quad drawn through the window moved by a quarter of the picture is its whole drawing
#      rolled by a quarter (at 512 pixels, 128 pixels both ways), within one level of 255 on any pixel; for version
#      1 and for version 2. A drawing whose tiles meet across the picture's own edge from the wrong places (the
#      fitter before the wrap, 38c6fa9) fails here by tens of levels along x = 0 and y = 0;
#   3. the sixteen windows of 128 pixels of a version 2 Quad, put together, are its whole drawing, byte for byte;
#   4. with BUILD_DIR: the core draws the version 2 Quad as the fitter does (wz place, wz draw against p2p render,
#      the same bytes), and swz-fit refuses an overlap outside 0 to 0.5 by its sentence.
set -u
P=$1; OUT=$2; B=${3:-}
HERE=$(cd "$(dirname "$0")" && pwd)
F=$HERE/overlap
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
ok=0; bad=0
pass() { ok=$((ok+1)); echo "ok    $1"; }
fail() { bad=$((bad+1)); echo "FAIL  $1"; }
check() { if [ "$1" = 0 ]; then pass "$2"; else fail "$2"; fi; }
Q="$F/plaster-q0-0.script $F/plaster-q0-1.script $F/plaster-q1-0.script $F/plaster-q1-1.script"

# 1. the join
"$P" quad "$OUT/v1.script" $Q > "$OUT/join-v1.log" 2>&1
"$P" quad "$OUT/v1-zero.script" $Q overlap=0 > "$OUT/join-zero.log" 2>&1
"$P" quad "$OUT/v2.script" $Q overlap=0.125 > "$OUT/join-v2.log" 2>&1
cmp -s "$OUT/v1.script" "$OUT/v1-zero.script"; check $? "overlap=0 writes the join of version 1, byte for byte"
quad=$(grep ' Quad ' "$OUT/v2.script")
case "$quad" in *" Quad "*" 2 3 "*" 3e000000") pass "overlap=0.125 writes a Quad of version 2 with its overlap word: $quad" ;;
    *) fail "the Quad of overlap=0.125 is not version 2 with 3e000000: $quad" ;; esac

# 2. the picture repeats; 3. the windows put together
for v in v1 v2; do
    "$P" render "$OUT/$v.script" "$OUT/$v-whole.ppm" 9 > /dev/null 2>&1
    "$P" render "$OUT/$v.script" "$OUT/$v-moved.ppm" 9 window=0.25,0.25,1 > /dev/null 2>&1
done
for y in 0 1 2 3; do
    for x in 0 1 2 3; do
        "$P" render "$OUT/v2.script" "$OUT/v2-w$x$y.ppm" 7 "window=0.$((25 * x)),0.$((25 * y)),0.25" > /dev/null 2>&1
    done
done
python3 -I - "$OUT" <<'PY' > "$OUT/compare.txt" 2>&1
import sys
out = sys.argv[1]


def ppm(p):
    b = open(p, 'rb').read()
    parts = b.split(maxsplit=4)
    assert parts[0] == b'P6'
    w, h = int(parts[1]), int(parts[2])
    return w, h, parts[4][-w * h * 3:]


for v in ('v1', 'v2'):
    w, h, a = ppm('%s/%s-whole.ppm' % (out, v))
    _, _, m = ppm('%s/%s-moved.ppm' % (out, v))
    s = w // 4
    worst = 0
    for y in range(h):
        for x in range(w):
            sx, sy = (x + s) % w, (y + s) % h
            for c in range(3):
                d = abs(m[(y * w + x) * 3 + c] - a[(sy * w + sx) * 3 + c])
                worst = max(worst, d)
    print('repeat %s %d' % (v, worst))
w, h, a = ppm('%s/v2-whole.ppm' % out)
t = w // 4
same = True
for ty in range(4):
    for tx in range(4):
        tw, th, b = ppm('%s/v2-w%d%d.ppm' % (out, tx, ty))
        for y in range(th):
            if b[y * tw * 3:(y + 1) * tw * 3] != a[((ty * t + y) * w + tx * t) * 3:((ty * t + y) * w + tx * t + tw) * 3]:
                same = False
print('windows %s' % ('same' if same else 'differ'))
PY
for v in v1 v2; do
    worst=$(sed -n "s/^repeat $v //p" "$OUT/compare.txt")
    [ -n "$worst" ] && [ "$worst" -le 1 ]; check $? "the $v Quad drawn through a window moved by a quarter is its whole drawing rolled by a quarter (largest difference ${worst:-none} of 255)"
done
grep -qx 'windows same' "$OUT/compare.txt"; check $? "the sixteen windows of the version 2 Quad put together are its whole drawing, byte for byte"

# 4. the core and the adapter
if [ -n "$B" ]; then
    rm -f "$OUT/v2.k"
    "$B/wz" place new "$OUT/v2.k" "plaster=$OUT/v2.script" > "$OUT/place.log" 2>&1
    "$B/wz" draw "$OUT/v2.k" plaster "$OUT/v2-core.raw" > "$OUT/draw.log" 2>&1
    "$P" render "$OUT/v2.script" "$OUT/v2-512.ppm" 9 > /dev/null 2>&1
    python3 -I - "$OUT/v2-core.raw" "$OUT/v2-512.ppm" <<'PY'; check $? "the core draws the version 2 Quad as the fitter does, the same bytes"
import struct, sys
r = open(sys.argv[1], 'rb').read()
w, h = struct.unpack('<II', r[:8])
p = open(sys.argv[2], 'rb').read()
parts = p.split(maxsplit=4)
pix = parts[4][-w * h * 3:]
sys.exit(0 if (int(parts[1]), int(parts[2])) == (w, h) and r[8:8 + w * h * 3] == pix else 1)
PY
    "$B/swz-fit" --fitter "$P" --procedures 4 --overlap 0.7 "$OUT/v2-512.ppm" "$OUT/refused" > "$OUT/refused.log" 2>&1
    grep -q "^refused --overlap 0.7: the margin of its neighbours' pixels each tile is fitted with" "$OUT/refused.log"; check $? "swz-fit refuses --overlap 0.7 by its sentence"
fi
echo "$ok checks passed, $bad failed"
[ "$bad" = 0 ]
