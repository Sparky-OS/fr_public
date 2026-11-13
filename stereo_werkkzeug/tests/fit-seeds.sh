#!/bin/sh
# The fitter places glyph seeds by itself: the proof.
#   fit-seeds.sh BUILD_DIR FITTER OUT [PICTURE-WITHOUT-GLYPHS.ppm ...]
# BUILD_DIR holds wz and swz-fit; FITTER is the fitter program (swz-p2p). OUT is a folder for what is made.
# SWZ_GLYPH_INDEX names a glyph index made earlier for this machine's fonts (with its .of file); without it the
# index is made here, which takes a few minutes.
#
# What is checked, each against a value that does not come from the fitter:
#   1. pictures drawn from known glyphs: the fitter finds the glyph again (its character and its font, as the
#      picture's own graph names them), where it lies and how large (against the ink's box measured in the
#      picture: 2 pixels of 512), how far it is turned (against the Transform that turned it: 2.5 degrees), and
#      the procedure it writes, drawn by the core, lies close to the picture (a colour value differs by less
#      than 14 of 255 on average);
#   2. the counts: four glyphs, one a quarter, give four procedures with a seed each; sixteen glyphs give
#      sixteen, and eight both ways;
#   3. a picture without glyph-like ink gets no seed, and its procedure is the same file, byte for byte, as
#      without the option and as with --glyphs none;
#   4. the red control: with a font index that names no font the fit is refused by name and nothing is written.
# Needs Font Awesome 7 Free Solid among the machine's fonts (Debian: fonts-font-awesome); says so when it is not.
set -u
B=$1; P=$2; OUT=$3; shift 3
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
ok=0; bad=0
pass() { ok=$((ok+1)); echo "ok    $1"; }
fail() { bad=$((bad+1)); echo "FAIL  $1"; }
check() { if [ "$1" = 0 ]; then pass "$2"; else fail "$2"; fi; }

"$B/wz" fontindex > "$OUT/fonts.tsv" 2> "$OUT/fontindex.err"
FA='Font Awesome 7 Free Solid/Solid'
if ! cut -f1 "$OUT/fonts.tsv" | grep -q -x "$FA"; then
  echo "fit-seeds: the font \"$FA\" is not among this machine's fonts (Debian: fonts-font-awesome); the proof draws its pictures with it"
  exit 2
fi
GI=${SWZ_GLYPH_INDEX:-$OUT/glyphs.bin}
FIT() { # FIT NAME PICTURE [options]: swz-fit into OUT/NAME, its lines in OUT/NAME.out
  n=$1; pic=$2; shift 2
  rm -rf "$OUT/$n"; mkdir -p "$OUT/$n"
  "$B/swz-fit" --fitter "$P" "$@" "$pic" "$OUT/$n" > "$OUT/$n.out" 2>&1
}
SEEDS="--glyphs fitter --font-index $OUT/fonts.tsv --glyph-index $GI"

# ---- the pictures, drawn by the core from typed graphs
python3 - "$OUT" "$FA" <<'PY'
import sys
out, fa = sys.argv[1], sys.argv[2]
snow, leaf, star, heart = '\uf2dc', '\uf06c', '\uf0f3', '\uf004'   # a snowflake, a leaf, a bell, a heart: glyphs without a twin in their font
def text(i, src, x, y, em, col, ch):
    return 'v%d Text v%d %g %g %g 0 %s 0 0 0 1 2 0 1 "%s" "%s" ""\n' % (i, src, x, y, em, col, ch, fa)
g = {}
g['one'] = 'v0 Flat - 9 9 #ffc8c0a8\n' + text(1, 0, 0.22, 0.18, 0.5, '#ff203058', snow)
g['upright'] = 'v0 Flat - 9 9 #ff000000\n' + text(1, 0, 0.25, 0.22, 0.5, '#ffffffff', leaf) + 'v2 Color v1 0 #ffe0c060\n'
g['turned'] = 'v0 Flat - 9 9 #ff000000\n' + text(1, 0, 0.25, 0.22, 0.5, '#ffffffff', leaf) + 'v2 Transform v1 0.07 1 1 0.5 0.5 0 0 0\nv3 Color v2 0 #ffe0c060\n'
q = 'v0 Flat - 9 9 #ffe8e0d0\n'
for i, (ch, x, y) in enumerate(((snow, 0.09, 0.06), (leaf, 0.58, 0.07), (star, 0.08, 0.57), (heart, 0.59, 0.58))):
    q += text(i + 1, i, x, y, 0.34, '#ff402030', ch)
g['quarters'] = q
s = 'v0 Flat - 9 9 #ffe8e0d0\n'
k = 0
for r in range(4):
    for c in range(4):
        s += text(k + 1, k, 0.25 * c + 0.035, 0.25 * r + 0.03, 0.17, '#ff203040', (snow, leaf, star, heart)[(r + c) % 4])
        k += 1
g['sixteen'] = s
g['plain'] = 'v0 Noise - 1 0 2 2 8 0.4 0 2 1 1\n'
for name, t in g.items():
    open('%s/%s.txt' % (out, name), 'w', encoding='utf-8').write(t)
PY
for n in one upright turned quarters sixteen plain; do
  "$B/wz" drawgraph "$OUT/$n.txt" "$OUT/$n.raw" --fonts "$OUT/fonts.tsv" --seconds 120 > "$OUT/$n.draw.log" 2>&1 || { fail "the core draws the picture $n ($(tail -n 1 "$OUT/$n.draw.log" | cut -c1-160))"; continue; }
  python3 -c "
import struct,sys
d=open(sys.argv[1]+'.raw','rb').read(); w,h=struct.unpack('<II',d[:8]); open(sys.argv[1]+'.ppm','wb').write(b'P6\n%d %d\n255\n'%(w,h)+d[8:8+w*h*3])" "$OUT/$n"
done

# ---- 1. known glyphs are found again
FIT one "$OUT/one.ppm" $SEEDS; check $? "one glyph: the fit ends well"
FIT turned "$OUT/turned.ppm" $SEEDS; check $? "a turned glyph: the fit ends well"
grep -q '^glyphs index ' "$OUT/one.out" && echo "      (the glyph index was made by this run: $(grep -a 'glyph index: ' "$OUT/one.out" | tail -n 1 | cut -c1-120))"
for n in one turned; do
  grep -q '^glyphs placed 1 1$' "$OUT/$n.out"; check $? "$n: the fitter says it placed a seed in the picture's one procedure ($(grep -a '^glyphs placed' "$OUT/$n.out"))"
  proc=$(grep -a '^procedure ' "$OUT/$n.out" | cut -d' ' -f6-)
  "$B/wz" place new "$OUT/$n.k" "p=$proc" --fonts "$OUT/fonts.tsv" > "$OUT/$n.place.log" 2>&1 && "$B/wz" draw "$OUT/$n.k" p "$OUT/$n.fit.raw" --fonts "$OUT/fonts.tsv" --seconds 300 >> "$OUT/$n.place.log" 2>&1
  check $? "$n: the procedure is laid on a page and drawn by the core"
done
python3 - "$OUT" <<'PY' > "$OUT/found.log" 2>&1
import sys, struct, math
out = sys.argv[1]
def ppm(p):
    d = open(p, 'rb').read(); i = 0
    for _ in range(3): i = d.index(b'\n', i) + 1
    return d[i:]
def raw(p):
    d = open(p, 'rb').read(); return d[8:8 + 512 * 512 * 3]
def inkbox(px):
    g = px[0:3]; xs = []; ys = []
    for y in range(512):
        row = px[y * 1536:(y + 1) * 1536]
        for x in range(512):
            if abs(row[3 * x] - g[0]) + abs(row[3 * x + 1] - g[1]) + abs(row[3 * x + 2] - g[2]) > 96:
                xs.append(x); ys.append(y)
    return (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
def seed(p):
    r = {}
    for line in open(p, encoding='utf-8'):
        w = line.split()
        if w and w[0] in ('cp', 'box', 'turn', 'like'): r[w[0]] = w[1:]
        if line.startswith('key '): r['key'] = line[4:].strip()
    return r
def diff(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)
bad = 0
def say(okay, text):
    global bad
    print(('ok    ' if okay else 'FAIL  ') + text)
    if not okay: bad += 1
FA = 'Font Awesome 7 Free Solid/Solid'
# one: the glyph, its place and its size
s = seed(out + '/one/fitg.seed'); b = inkbox(ppm(out + '/one.ppm'))
say(s.get('cp') == ['F2DC'] and s.get('key') == FA, 'one glyph: found again as U+%s of %s (drawn: U+F2DC of %s); it lies over the ink by %s' % (s.get('cp', ['?'])[0], s.get('key'), FA, s.get('like', ['?'])[0]))
cx, cy, hw, hh = [float(v) * 512 for v in s['box']]
ex, ey, ew, eh = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2, (b[2] - b[0]) / 2, (b[3] - b[1]) / 2
say(abs(cx - ex) <= 2 and abs(cy - ey) <= 2, 'one glyph: its place is found within 2 pixels (found %.1f, %.1f; the ink\'s box in the picture is centred at %.1f, %.1f)' % (cx, cy, ex, ey))
say(abs(hw - ew) <= 2 and abs(hh - eh) <= 2, 'one glyph: its size is found within 2 pixels (found %.1f by %.1f; the ink\'s box is %.1f by %.1f)' % (2 * hw, 2 * hh, 2 * ew, 2 * eh))
say(float(s['turn'][0]) == 0, 'one glyph: found as it lies, not turned (turn %s)' % s['turn'][0])
d = diff(ppm(out + '/one.ppm'), raw(out + '/one.fit.raw'))
say(d < 14, 'one glyph: the procedure the fitter wrote, drawn by the core, differs from the picture by %.2f of a colour value on average (under 14)' % d)
# turned: the glyph, the turn, the place, the size of the glyph as its font draws it
s = seed(out + '/turned/fitg.seed'); b = inkbox(ppm(out + '/turned.ppm')); u = inkbox(ppm(out + '/upright.ppm'))
say(s.get('cp') == ['F06C'] and s.get('key') == FA, 'a turned glyph: found again as U+%s of %s (drawn: U+F06C)' % (s.get('cp', ['?'])[0], s.get('key')))
want = (-0.07 * 360) % 360
got = float(s['turn'][0]) % 360
dd = min(abs(got - want), 360 - abs(got - want))
say(dd <= 2.5, 'a turned glyph: its turn is found within 2.5 degrees (found %.1f; the picture was turned by a Transform of 0.07 of a turn, which is %.1f)' % (got, want))
cx, cy, hw, hh = [float(v) * 512 for v in s['box']]
ex, ey = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
say(abs(cx - ex) <= 2 and abs(cy - ey) <= 2, 'a turned glyph: its place is found within 2 pixels (found %.1f, %.1f; the ink is centred at %.1f, %.1f)' % (cx, cy, ex, ey))
uw, uh = (u[2] - u[0]) / 2, (u[3] - u[1]) / 2
say(abs(hw - uw) <= 4 and abs(hh - uh) <= 4, 'a turned glyph: the size of the glyph as its font draws it is found within 4 pixels (found %.1f by %.1f; drawn upright it is %.1f by %.1f)' % (2 * hw, 2 * hh, 2 * uw, 2 * uh))
d = diff(ppm(out + '/turned.ppm'), raw(out + '/turned.fit.raw'))
say(d < 14, 'a turned glyph: the procedure, drawn by the core, differs from the picture by %.2f of a colour value on average (under 14)' % d)
sys.exit(1 if bad else 0)
PY
cat "$OUT/found.log"
n_ok=$(grep -c '^ok' "$OUT/found.log"); n_bad=$(grep -c -v '^ok' "$OUT/found.log")
ok=$((ok+n_ok)); bad=$((bad+n_bad))

# ---- 2. inside the counts
seeds_in() { # how many seeds a tile's record holds
  if [ -f "$1" ]; then grep -c '^seed 1$' "$1" || true; else echo 0; fi
}
FIT quarters4 "$OUT/quarters.ppm" $SEEDS --procedures 4
grep -q '^glyphs placed 4 4$' "$OUT/quarters4.out"; check $? "four glyphs, four procedures: a seed in each of the four ($(grep -a '^glyphs placed' "$OUT/quarters4.out"))"
want="F2DC F06C F0F3 F004"; got=""
for t in 0-0 0-1 1-0 1-1; do got="$got $(grep -a '^cp ' "$OUT/quarters4/q${t}g.seed" 2>/dev/null | cut -d' ' -f2 | tr '\n' ' ')"; done
got=$(echo $got)
[ "$got" = "$want" ]; check $? "four glyphs, four procedures: each quarter's own glyph is found (found: $got; drawn: $want)"
[ "$(grep -a -c '^step ' "$OUT/quarters4.out")" = 1 ] && grep -a -q '^step 0 0 .* 4 procedures, 2 across and 2 down$' "$OUT/quarters4.out"; check $? "four glyphs, four procedures: the answer is one step of four procedures, as without seeds"
for c in 16 4x2 2x4 4; do
  case $c in 16) nt=16; per=1; tag=t4x4-;; 4x2) nt=8; per=2; tag=t4x2-;; 2x4) nt=8; per=2; tag=t2x4-;; 4) nt=4; per=4; tag=q;; esac
  FIT sixteen-$c "$OUT/sixteen.ppm" $SEEDS --procedures $c
  grep -q "^glyphs placed $nt $nt\$" "$OUT/sixteen-$c.out"; check $? "sixteen glyphs, $c procedures: a seed in each of the $nt ($(grep -a '^glyphs placed' "$OUT/sixteen-$c.out"))"
  total=0; wrong=0
  for f in "$OUT/sixteen-$c"/${tag}*g.seed; do k=$(seeds_in "$f"); total=$((total+k)); [ "$k" = "$per" ] || wrong=$((wrong+1)); done
  [ "$total" = 16 ] && [ "$wrong" = 0 ]; check $? "sixteen glyphs, $c procedures: every tile holds $per of the sixteen glyphs as seeds ($total seeds in all, $wrong tiles with another number)"
done

# ---- 3. no glyph-like ink: no seed, and the same procedure as without the option
for pic in "$OUT/plain.ppm" "$@"; do
  nm=$(basename "$pic" .ppm)
  FIT "$nm-seeds" "$pic" $SEEDS --procedures 4
  FIT "$nm-none" "$pic" --glyphs none --procedures 4
  FIT "$nm-asbefore" "$pic" --procedures 4
  grep -q '^glyphs placed 0 4$' "$OUT/$nm-seeds.out"; check $? "$nm (no glyph-like ink): no seed is placed ($(grep -a '^glyphs placed\|^refused' "$OUT/$nm-seeds.out" | cut -c1-120))"
  cmp -s "$OUT/$nm-seeds/qjoined.script" "$OUT/$nm-asbefore/qjoined.script"; check $? "$nm: its procedure with the option on is the same file as without the option"
  cmp -s "$OUT/$nm-none/qjoined.script" "$OUT/$nm-asbefore/qjoined.script"; check $? "$nm: --glyphs none gives the same file as no option (the default is the fit as it was)"
  [ "$(grep -a -c '^glyphs ' "$OUT/$nm-asbefore.out")" = 0 ] && [ "$(grep -a -c 'glyph seed' "$OUT/$nm-asbefore.out")" = 0 ]; check $? "$nm: without the option the fit says nothing about glyphs"
done

# ---- 4. the red control: the index emptied
head -n 1 "$OUT/fonts.tsv" | grep '^key	' > "$OUT/empty.tsv" || : > "$OUT/empty.tsv"
rm -rf "$OUT/red"; mkdir -p "$OUT/red"
"$B/swz-fit" --fitter "$P" --glyphs fitter --font-index "$OUT/empty.tsv" --glyph-index "$OUT/red-glyphs.bin" "$OUT/one.ppm" "$OUT/red" > "$OUT/red.out" 2>&1
rc=$?
[ "$rc" = 1 ] && grep -a -q '^refused glyph seeds were asked for, and the font index .* names no font' "$OUT/red.out"; check $? "the index emptied: the fit is refused and says which and why (exit $rc: $(grep -a '^refused' "$OUT/red.out" | cut -c1-150))"
[ -z "$(ls "$OUT/red" 2>/dev/null)" ] && [ ! -e "$OUT/red-glyphs.bin" ]; check $? "the index emptied: nothing was fitted and nothing written (no procedure without the seeds that were asked for)"
rm -rf "$OUT/red2"; mkdir -p "$OUT/red2"
"$B/swz-fit" --fitter "$P" --glyphs fitter "$OUT/one.ppm" "$OUT/red2" > "$OUT/red2.out" 2>&1
rc=$?
[ "$rc" = 1 ] && grep -a -q '^refused glyph seeds were asked for (--glyphs fitter) and no font index was named' "$OUT/red2.out"; check $? "no font index named: refused by name (exit $rc)"
"$B/swz-fit" --fitter "$P" --glyphs somebody "$OUT/one.ppm" "$OUT/red2" > "$OUT/red3.out" 2>&1
rc=$?
[ "$rc" = 1 ] && grep -a -q '^refused --glyphs somebody' "$OUT/red3.out"; check $? "an unknown choice is refused (exit $rc)"

echo "fit-seeds: $ok checks passed, $bad failed"
[ "$bad" = 0 ]
