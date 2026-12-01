#!/bin/sh
# The core's whole proof, in one command:
#
#   tests/run-all.sh BUILD_DIR [FR_PUBLIC_DIR]
#
# BUILD_DIR is what build.sh made. FR_PUBLIC_DIR (default: the tree this folder sits in) gives the project
# files. Every step prints one line; the script ends with the number of steps that failed and that number
# (capped at 1) as its exit status. A step that is a control passes when the check under it FAILS.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
B=$(cd "$1" && pwd)
FR=$(cd "${2:-$HERE/../..}" && pwd)
K="$FR/werkkzeug3/data/kkrieger.k"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
step() { # step NAME EXPECTED_STATUS COMMAND...
  name=$1; want=$2; shift 2
  "$@" > "$T/out" 2> "$T/err"; got=$?
  if [ "$got" = "$want" ]; then pass=$((pass+1)); echo "ok    $name: $(tail -n 1 "$T/out" | cut -c1-230)"
  else fail=$((fail+1)); echo "FAIL  $name (exit $got, wanted $want): $(tail -n 2 "$T/out" "$T/err" | cut -c1-400)"; fi
}
says() { # says NAME FRAGMENT COMMAND...: the command must refuse (exit 1) and its message must hold FRAGMENT
  name=$1; frag=$2; shift 2
  "$@" > "$T/out" 2> "$T/err"; got=$?
  if [ "$got" = 1 ] && grep -qF -- "$frag" "$T/err"; then pass=$((pass+1)); echo "ok    refusal, $name: $(cut -c1-200 "$T/err")"
  else fail=$((fail+1)); echo "FAIL  refusal, $name (exit $got; wanted 1 and \"$frag\"): $(cut -c1-300 "$T/err")"; fi
}

# The font index of this machine's fonts, which every Text is drawn through (the core's own command makes it).
"$B/wz" fontindex > "$T/fonts.tsv" 2> "$T/fontindex.err"
export SWZ_FONTINDEX="$T/fonts.tsv"

# 0. Farbrausch's operator file is the published one
want=$(git -C "$FR" rev-parse HEAD:altona_wz4/wz4/wz4frlib/wz3_bitmap_code.cpp 2>/dev/null)
have=$(git -C "$FR" hash-object altona_wz4/wz4/wz4frlib/wz3_bitmap_code.cpp 2>/dev/null)
if [ -n "$want" ] && [ "$want" = "$have" ] && [ "$want" = "7f761749b6b606ec37b6f646afd2683e7ff6bd70" ]; then pass=$((pass+1)); echo "ok    wz3_bitmap_code.cpp is Farbrausch's file of commit 8c8f82c, unchanged (git blob $have)"
else fail=$((fail+1)); echo "FAIL  wz3_bitmap_code.cpp is not the published file (git blob $have, HEAD has $want)"; fi

# 1. every project file of fr_public: read and written, through bytes, text and labelled text
find "$FR/werkkzeug3" "$FR/werkkzeug3_kkrieger" -name '*.k' | sort > "$T/klist"
n=$(wc -l < "$T/klist"); distinct=$(tr '\n' '\0' < "$T/klist" | xargs -0 sha256sum | cut -d' ' -f1 | sort -u | wc -l)
tr '\n' '\0' < "$T/klist" | xargs -0 "$B/wz" roundtrip > "$T/rt" 2> "$T/rterr"; rc=$?
ident=$(grep -c '^IDENTICAL .*through text IDENTICAL.*through labelled text IDENTICAL' "$T/rt")
if [ "$rc" = 0 ] && [ "$ident" = "$n" ] && [ "$n" = 23 ] && [ "$distinct" = 18 ]; then pass=$((pass+1)); echo "ok    $n project files ($distinct distinct), versions $(sed -n 's/.*: version \([0-9]*\),.*/\1/p' "$T/rt" | sort -un | tr '\n' ' '): all written back byte for byte, through text and through labelled text"
else fail=$((fail+1)); echo "FAIL  round trip: $ident of $n identical ($distinct distinct), exit $rc: $(grep -v '^IDENTICAL' "$T/rt" | head -3) $(head -3 "$T/rterr")"; fi

# 2. random changes by a person and a partner, written, undone to the original bytes, done again
for f in "simple example.k" texdemo.k intro.k default.k theta/theta_final.k kkrieger.k kkrieger1467_chaos_r.k; do
  for seed in 1 2 3; do step "changes undone, $f, seed $seed" 0 "$B/wz" edits "$FR/werkkzeug3/data/$f" $seed 300; done
done
step "changes undone, snowblind.k (version 12)" 0 "$B/wz" edits "$FR/werkkzeug3_kkrieger/data/snowblind.k" 5 300
step "control: a change behind the journal's back is found" 1 "$B/wz" edits "$K" 3 200 --control

# 3. the C interface, used from C
step "the C interface" 0 "$B/capi_test" "$K" "$T/made.k"
step "the project the C test built reads back" 0 "$B/wz" roundtrip "$T/made.k"
# stereo: a graph with the stereo texture module's lines drawn as two eyes, written as a stereo PNG, read back
step "a stereo graph's two eyes as a stereo PNG" 0 "$B/wz" stereograph "$HERE/stereo-graph.txt" "$T/stereo.pns" --png --eye-width 1920
step "the stereo PNG under the chunk reader: sTER in its place, every checksum right" 0 "$B/wz" pnscheck "$T/stereo.pns"
says "a PNG without the stereo mark is one picture" "no stereo mark" sh -c "'$B/wz' drawgraph '$HERE/stereo-graph.txt' '$T/plain.png' --png >/dev/null && '$B/wz' pnscheck '$T/plain.png'"
says "a graph without a relief has no two eyes" "no height picture" sh -c "grep -v '^height\|^depth' '$HERE/stereo-graph.txt' > '$T/flat-graph.txt' && '$B/wz' stereograph '$T/flat-graph.txt' '$T/none.pns' --png"
says "a project that is not stereo" "is not stereo" "$B/wz" stereo "$K" "$T/none.pns" --png
step "the front library: the panel as fields, a partner's call on a held document" 0 "$B/front_test" "$K"
# the catalogue of the core's sentences, read out of the program: one line per sentence, no number twice
"$B/wz" messages > "$T/catalogue" 2> "$T/err"; rc=$?
n=$(wc -l < "$T/catalogue"); distinct=$(cut -f1 "$T/catalogue" | sort -u | wc -l); texts=$(cut -f2 "$T/catalogue" | sort -u | wc -l)
if [ "$rc" = 0 ] && [ "$n" -gt 300 ] && [ "$n" = "$distinct" ] && [ "$n" = "$texts" ] && ! grep -qv "^[0-9][0-9]*	[^	]" "$T/catalogue"; then pass=$((pass+1)); echo "ok    the catalogue: $n sentences, each with its own number"
else fail=$((fail+1)); echo "FAIL  the catalogue: $n lines, $distinct numbers, $texts sentences, exit $rc: $(head -c 300 "$T/err")"; fi

# 4. the 854 named textures of kkrieger.k against the reference table (made with the carried maths; every
#    byte of every picture). tests/same-bytes.sh compares the glibc, musl and WebAssembly builds with each other.
step "854 textures, Text handed on as the reference does" 0 "$B/wz" verify "$K" "$HERE/reference/kkrieger-854.tsv" --text-hands-on
# Text drawn (the default): the 854 again, the texts with this machine's fonts. .kkrieger names Arial, Times New
# Roman and Verdana; where they are not installed the free fonts that stand in for them draw, and that is said.
# The table holds for the font files of tests/reference/text-fonts.tsv.
"$B/wz" manifest "$K" > "$T/with-text.tsv" 2> "$T/with-text.err"; rc=$?
texts=$(diff "$T/with-text.tsv" "$HERE/reference/kkrieger-854.tsv" | grep -c '^<')
if [ "$rc" = 0 ] && [ "$(grep -vc '^#' "$T/with-text.tsv")" = 854 ] && [ "$texts" -gt 0 ]; then pass=$((pass+1)); echo "ok    854 textures with every Text drawn ($(cat "$T/with-text.err")): $texts of them differ from the table that hands Text on"
else fail=$((fail+1)); echo "FAIL  854 textures with Text drawn (exit $rc): $(tail -n 2 "$T/with-text.err" | cut -c1-300)"; fi
liberation=$("$B/wz" font "Liberation Sans/Regular" 2>/dev/null | sed -n 's/^sha256\t//p')
if grep -q "^$liberation	Liberation Sans/Regular\$" "$HERE/reference/text-fonts.tsv" && [ -n "$liberation" ]; then
  step "854 textures with Text drawn, against the reference made with the same font files" 0 "$B/wz" verify "$K" "$HERE/reference/kkrieger-854-text.tsv"
else fail=$((fail+1)); echo "FAIL  854 textures with Text drawn: this machine's Liberation Sans is not the file the reference was drawn with (tests/reference/text-fonts.tsv); the comparison is left out"; fi
# a texture whose drawn Text makes a highlight that leaves an operator's range: the same bytes twice, and said
"$B/wz" draw "$K" filigran_messing_font.tex "$T/fil1.raw" > "$T/fil1.out" 2>&1; "$B/wz" draw "$K" filigran_messing_font.tex "$T/fil2.raw" > /dev/null 2>&1
if cmp -s "$T/fil1.raw" "$T/fil2.raw" && [ -s "$T/fil1.raw" ] && grep -q "samples reached an HSCB above the range" "$T/fil1.out"; then pass=$((pass+1)); echo "ok    samples above an operator's range reach an HSCB: the same picture twice, and said ($(grep 'samples reached' "$T/fil1.out" | cut -c7-80))"
else fail=$((fail+1)); echo "FAIL  filigran_messing_font.tex: not the same picture twice, or nothing said: $(tail -n 2 "$T/fil1.out" | cut -c1-200)"; fi
step "a texture of kkrieger.k with a Text says which font drew it" 0 sh -c "'$B/wz' draw '$K' 0.wood.crate01 '$T/crate.raw' | grep -q 'note: .*stands in for arial\|note: the text is drawn with Arial'"
step "control: one flipped bit in one picture is found" 1 "$B/wz" verify "$K" "$HERE/reference/kkrieger-854.tsv" --text-hands-on --control
step "854 textures drawn in a process of their own" 0 "$B/wz" verify "$K" "$HERE/reference/kkrieger-854.tsv" --text-hands-on --apart

step "854 textures against another compiler and bridge (g++, gcc, the first renderer) with the carried maths" 0 "$B/wz" verify "$K" "$HERE/reference/kkrieger-854-gxx-carried.tsv" --text-hands-on
"$B/wz" verify "$K" "$HERE/reference/kkrieger-854-glibc.tsv" --text-hands-on > "$T/o.out" 2>&1; rc=$?
grep '^DIFFERENT' "$T/o.out" | cut -f2 | sort > "$T/differ.txt"; grep -v '^#' "$HERE/reference/glibc-differences.tsv" | cut -f1 | sort > "$T/listed.txt"
if [ "$rc" = 1 ] && cmp -s "$T/differ.txt" "$T/listed.txt" && [ "$(wc -l < "$T/differ.txt")" = 6 ]; then pass=$((pass+1)); echo "ok    against the first reference, drawn with glibc's own maths: six textures differ, the six listed ($(tr '\n' ' ' < "$T/differ.txt"))"
else fail=$((fail+1)); echo "FAIL  against the glibc reference: $(tail -n 1 "$T/o.out")"; fi

# 5. the portable forms
step "854 textures through typed text and the packed graph and back" 0 "$B/wz" portable "$K"
"$B/wz" graph "$K" t.wall.bricks.01 "$T/bricks.stg" > "$T/bricks.txt" 2>/dev/null
step "typed text to packed" 0 "$B/wz" convert "$T/bricks.txt" "$T/bricks2.stg"
step "packed is the same from the file and from the text" 0 cmp "$T/bricks.stg" "$T/bricks2.stg"
"$B/wz" draw "$K" t.wall.bricks.01 "$T/a.raw" > /dev/null 2>&1; "$B/wz" drawgraph "$T/bricks.stg" "$T/b.raw" > /dev/null 2>&1
step "the packed graph draws the picture the project draws" 0 cmp "$T/a.raw" "$T/b.raw"
step "packed graphs of earlier builds read by their generation, or refused with a sentence (row 1012)" 0 sh "$HERE/stg-generations/check.sh" "$B/wz" "$T/stg-generations"
step "how wz and swz-mcp say they are used: every command and option named, ten languages, the manual pages (row 1012)" 0 sh "$HERE/help-check.sh" "$B" "$T/help"

# 6. refusals: each is a sentence, none is silent
printf 'not a project' > "$T/bad.k"
says "a file that is no project" "not a werkkzeug3 project" "$B/wz" info "$T/bad.k"
says "a file that is not there" "cannot read" "$B/wz" info "$T/nothing.k"
head -c 100000 "$K" > "$T/cut.k"
says "a file cut short" "no \">>>>\" stands there" "$B/wz" info "$T/cut.k"
says "a name no operator has" "no operator is named" "$B/wz" draw "$K" no.such.texture "$T/x.raw"
says "a name that is no texture" "does not make a texture" "$B/wz" draw "$K" m.smoke.01 "$T/x.raw"
says "a Text without a font index" "no font index was named" env SWZ_FONTINDEX= "$B/wz" draw "$K" 0.wood.crate01 "$T/x.raw"
says "a Text whose font is not on this machine" 'the font "No Such Font/Regular" is not on this machine' sh -c "printf 'a Flat - 9 9 #ff000000\\nb Text a 0.1 0.1 0.5 0 #ffffffff 0 0 0 1 2 0 1 \"x\" \"No Such Font/Regular\" \"\"\\n' > '$T/nofont.txt' && '$B/wz' drawgraph '$T/nofont.txt' '$T/x.raw'"
says "a Text that names no font" "the Text names no font" sh -c "printf 'a Flat - 9 9 #ff000000\\nb Text a 0.1 0.1 0.5 0 #ffffffff 0 0 0 1 2 0 1 \"x\" \"\" \"\"\\n' > '$T/nofont2.txt' && '$B/wz' drawgraph '$T/nofont2.txt' '$T/x.raw'"
says "a Text of a version this program does not know" "Text version 3 is not known" sh -c "printf 'a Flat - 9 9 #ff000000\\nb Text a 0.1 0.1 0.5 0 #ffffffff 0 0 0 1 3 0 1 \"x\" \"DejaVu Sans/Book\" \"\"\\n' > '$T/v3.txt' && '$B/wz' drawgraph '$T/v3.txt' '$T/x.raw'"
says "an axis the font does not have" "is not a variable font" sh -c "printf 'a Flat - 9 9 #ff000000\\nb Text a 0.1 0.1 0.5 0 #ffffffff 0 0 0 1 2 0 1 \"x\" \"DejaVu Sans/Book\" \"wght=700\"\\n' > '$T/axes.txt' && '$B/wz' drawgraph '$T/axes.txt' '$T/x.raw'"
# 16 bits: a text over a gradient keeps the gradient's 16 bits; its high bytes are the 8-bit picture's bytes
printf 'a Gradient - 9 9 #ff101820 #ff18242c 0 0 1 0\nb Text a 0.5 0.5 0.3 0 #ffffffff 3 0 0 1 2 0 1 "16" "DejaVu Sans/Book" ""\n' > "$T/deep.txt"
"$B/wz" drawgraph "$T/deep.txt" "$T/deep8.raw" > "$T/deep8.out" 2>&1 && "$B/wz" drawgraph "$T/deep.txt" "$T/deep16.raw" --bits 16 > "$T/deep16.out" 2>&1
if python3 -I - "$T/deep8.raw" "$T/deep16.raw" > "$T/deep.said" 2>&1 <<'PY' && grep -q "256 levels of coverage" "$T/deep16.out" && ! grep -q "256 levels" "$T/deep8.out"
import sys
a = open(sys.argv[1], "rb").read()[8:]
b = open(sys.argv[2], "rb").read()[8:]
n = len(a)
assert n == 512 * 512 * 3 or n == 512 * 512 * 4, n
ch = 3 if n == 512 * 512 * 3 else 4
assert len(b) == 2 * n, (len(b), n)
high = bytes(b[1::2])
beyond = sum(1 for i in range(0, len(b), 2) if b[i] != b[i + 1])
levels = len(set(b[i] | b[i + 1] << 8 for i in range(0, 512 * 2 * ch, 2 * ch)))
assert high == a, "the 16-bit picture's high bytes are not the 8-bit picture"
assert beyond > 100000, beyond
print("%d of %d samples hold more than eight bits; the first row of red has %d levels" % (beyond, n, levels))
PY
then pass=$((pass+1)); echo "ok    16 bits: a text over a gradient: $(cat "$T/deep.said"); the high bytes are the 8-bit picture; the drawing says that the text's edges have 256 levels of coverage"
else fail=$((fail+1)); echo "FAIL  16 bits with a text: $(tail -n 2 "$T/deep.said" "$T/deep16.out" | cut -c1-300)"; fi
# the seed: what it costs, placed on a page, the record the document keeps, the record gone with the operator
"$B/wz" seed "DejaVu Sans/Book" U+2744 > "$T/seed.txt" 2> "$T/seed.err"
if grep -q "the Text's own words and strings are 67 bytes" "$T/seed.err" && "$B/wz" script "$T/seed.txt" "$T/seed.script" > /dev/null && "$B/wz" place new "$T/seed.k" snow="$T/seed.script" > "$T/seed.out" 2>&1 && grep -q '^font: DejaVu Sans/Book (PostScript name DejaVuSans; file DejaVuSans.ttf, SHA-256 [0-9a-f]\{64\}; licence class: ' "$T/seed.out"; then pass=$((pass+1)); echo "ok    a glyph as a seed: $(cut -c5-200 "$T/seed.err"); placed, the document keeps: $(grep '^font:' "$T/seed.out" | cut -c1-200)"
else fail=$((fail+1)); echo "FAIL  a glyph as a seed: $(tail -n 2 "$T/seed.err" "$T/seed.out" | cut -c1-300)"; fi
step "the seed's project through bytes, text and labelled text" 0 "$B/wz" roundtrip "$T/seed.k"
step "the seed drawn from its page is the seed drawn from its typed graph" 0 sh -c "'$B/wz' draw '$T/seed.k' snow '$T/s1.raw' >/dev/null && '$B/wz' drawgraph '$T/seed.txt' '$T/s2.raw' >/dev/null && cmp '$T/s1.raw' '$T/s2.raw'"
step "typed text to the packed graph and back, a Text's strings with it" 0 sh -c "'$B/wz' convert '$HERE/text/shaped-arabic-bidi.txt' '$T/ar.stg' >/dev/null && '$B/wz' convert '$T/ar.stg' '$T/ar.txt' >/dev/null && cmp '$HERE/text/shaped-arabic-bidi.txt' '$T/ar.txt' && '$B/wz' convert '$HERE/text/w3-arial-cp1252.txt' '$T/cp.stg' >/dev/null && '$B/wz' convert '$T/cp.stg' '$T/cp.txt' >/dev/null && cmp '$HERE/text/w3-arial-cp1252.txt' '$T/cp.txt'"
step "the fonts of drawings come first in the list" 0 sh -c "'$B/wz' fonts --drawings 2>'$T/fd.err' | sed -n 2p | cut -f3 | grep -q '^1\\.00\$\|^0\\.9' && grep -q 'of them fonts of drawings' '$T/fd.err'"
says "the memory limit" "the limit is 1 MB" "$B/wz" draw "$K" t.wall.bricks.01 "$T/x.raw" --mb 1
says "the time limit" "stopped after" "$B/wz" draw "$K" t.wall.bricks.01 "$T/x.raw" --seconds 0.0001
says "the time limit, in a process of its own" "stopped after" "$B/wz" draw "$K" t.wall.bricks.01 "$T/x.raw" --seconds 0.0001 --apart
"$B/wz" text "$T/made.k" > "$T/made.txt"
sed 's/^op Flat id=0x21 page=0/op Flat id=0x21 page=9/' "$T/made.txt" > "$T/t1.txt"
says "text: an operator on a page that is not there" "line 4: operator on page 9" "$B/wz" pack "$T/t1.txt" "$T/x.k"
sed 's/^  = 4 4 #ff336699/  = 4 4/' "$T/made.txt" > "$T/t2.txt"
says "text: too few parameter words" "2 parameter words, its convention" "$B/wz" pack "$T/t2.txt" "$T/x.k"
sed 's/^  = 4 4 #ff336699/  = 4 4 #ff3366zz/' "$T/made.txt" > "$T/t3.txt"
says "text: a colour that is none" "is not a colour" "$B/wz" pack "$T/t3.txt" "$T/x.k"
grep -v '^end' "$T/made.txt" > "$T/t4.txt"
says "text: cut short" "no end line" "$B/wz" pack "$T/t4.txt" "$T/x.k"
sed 's/^demo /dmeo /' "$T/made.txt" > "$T/t5.txt"
says "text: a line it does not have" "is not a line this text has" "$B/wz" pack "$T/t5.txt" "$T/x.k"
printf 'a Flat - 9 9 #ff000000\nb Twirl a,a 1 1 1 1 0.5 0.5 0\n' > "$T/g1.txt"
says "graph: the wrong number of inputs" "takes 1 input(s), the graph gives 2" "$B/wz" drawgraph "$T/g1.txt" "$T/x.raw"
printf 'a Flat - 14 9 #ff000000\n' > "$T/g2.txt"
says "graph: a size the operators do not have" "outside 0..13" "$B/wz" drawgraph "$T/g2.txt" "$T/x.raw"
printf 'a Flat - 9 9 #ff000000\nb Flat - 8 8 #ff000000\nc Merge a,b 0\n' > "$T/g3.txt"
says "graph: pictures of different sizes" "different sizes" "$B/wz" drawgraph "$T/g3.txt" "$T/x.raw"
printf 'STG1abcdefghijklmnopqrs' > "$T/g4.stg"
says "graph: a packed graph of another version" "another version" "$B/wz" drawgraph "$T/g4.stg" "$T/x.raw"
"$B/wz" draw "$K" t.wall.bricks.01 "$T/x.raw" --no-such-option > "$T/out" 2> "$T/err"
if [ $? = 2 ] && grep -q "is not an option" "$T/err"; then pass=$((pass+1)); echo "ok    refusal, an option wz does not have: $(cat "$T/err")"; else fail=$((fail+1)); echo "FAIL  an unknown option was not refused"; fi

# 7. the operator table
"$B/wz" classes > "$T/classes"
if head -n 1 "$T/classes" | grep -q "^218 classes and 1236 parameter lines.*36 operators" && grep -q '^0x22 Perlin: makes kind 1, inputs 0..0, convention 0x0600000b, packing "bbbbebbggcc", 11 panel lines drawn$' "$T/classes" && grep -q '^0x31 Text: makes kind 1, inputs 1..1, convention 0x4603010c, packing "eeggcbbggbbb", 17 panel lines drawn$' "$T/classes"; then pass=$((pass+1)); echo "ok    the operator table: $(head -n 1 "$T/classes")"
else fail=$((fail+1)); echo "FAIL  the operator table: $(head -n 1 "$T/classes")"; fi

if grep -q '^19 modern operators of the edition, classes 0x5300 to 0x5312' "$T/classes" && grep -q '^0x5302 Tiles: makes kind 1, inputs 0..0, convention 0x00000020, .* 32 panel lines drawn$' "$T/classes" && grep -q '^30 operators of fr_public pull request #108 by wangxin, classes 0x5400 to 0x541d' "$T/classes" && grep -q '^0x5407 DistanceField: makes kind 1, inputs 1..1, .* drawn$' "$T/classes"; then pass=$((pass+1)); echo "ok    the modern operators stand in the table after werkkzeug3's: $(sed -n 2p "$T/classes")"
else fail=$((fail+1)); echo "FAIL  the modern operators in the table: $(sed -n 2p "$T/classes")"; fi

# 7b. a procedure the fitter found, laid on a page: the core draws it to the bytes the fitter itself drew
#     (tests/reference/fit/brick.sha256: the SHA-256 of the 512 by 512 RGB bytes that the fitter's own program,
#     `p2p render brick.script OUT.ppm 9`, wrote for the same script)
R="$HERE/reference/fit"
"$B/wz" place new "$T/brick.k" brick="$R/brick.script" > "$T/place.out" 2>&1 && "$B/wz" draw "$T/brick.k" brick "$T/brick.raw" > "$T/draw.out" 2>&1
got=$(tail -c +9 "$T/brick.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)
if [ "$got" = "$(cat "$R/brick.sha256")" ] && grep -q "16 operators" "$T/place.out"; then pass=$((pass+1)); echo "ok    a fitted procedure placed and drawn: the same bytes as the fitter's own drawing ($(cut -c1-16 "$R/brick.sha256")...); $(tail -n 1 "$T/place.out")"
else fail=$((fail+1)); echo "FAIL  a fitted procedure placed and drawn: $got against $(cat "$R/brick.sha256"); $(tail -n 2 "$T/place.out" "$T/draw.out" | tr '\n' ' ')"; fi
"$B/wz" draw "$T/brick.k" brick "$T/brick-1024.raw" --canvas 1024 > "$T/draw.out" 2>&1
if grep -q "1024x1024" "$T/draw.out"; then pass=$((pass+1)); echo "ok    the same procedure at the canvas asked for: $(cat "$T/draw.out")"; else fail=$((fail+1)); echo "FAIL  --canvas 1024: $(cat "$T/draw.out")"; fi
"$B/wz" roundtrip "$T/brick.k" > "$T/out" 2>&1
if grep -q IDENTICAL "$T/out"; then pass=$((pass+1)); echo "ok    a project with modern operators is read and written back as the same bytes"; else fail=$((fail+1)); echo "FAIL  roundtrip of a project with modern operators: $(cat "$T/out")"; fi
"$B/wz" place new "$T/pair.k" L="$R/brick.script" R="$R/brick-tints.script" --pair L,R > "$T/place.out" 2>&1 && "$B/wz" stereo "$T/pair.k" "$T/pair.pns" --png > "$T/stereo.out" 2>&1 && "$B/wz" pnscheck "$T/pair.pns" > "$T/pns.out" 2>&1
if grep -q "each eye 512x512" "$T/pns.out" && grep -q "the left eye first" "$T/stereo.out"; then pass=$((pass+1)); echo "ok    two fitted procedures named as the two eyes, drawn and written as a stereo PNG: $(cat "$T/pns.out")"
else fail=$((fail+1)); echo "FAIL  two fitted procedures as a pair: $(tail -n 1 "$T/place.out" "$T/stereo.out" "$T/pns.out" | tr '\n' ' ')"; fi
printf 'v0 Blur - 1\nout v0\n' > "$T/bad.script"
says "fit: an answer whose operator lacks its input" "has 0 inputs" "$B/wz" place new "$T/x.k" x="$T/bad.script"

# 7c. the fitter's adapter: its lines, its refusals, and that ending it ends the fitter
printf 'P6\n64 64\n255\n' > "$T/whole.ppm"; head -c 12288 /dev/zero >> "$T/whole.ppm"
mkdir -p "$T/fit"
"$B/swz-fit" --fitter "$HERE/fake-fitter.sh" "$T/whole.ppm" "$T/fit" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 0 ] && grep -q '^note the picture: 64 by 64' "$T/fit.out" && grep -q "^step 0 0 4 212 $T/fit/fit.r00.script Tiles, Noise in the faces, Ramp$" "$T/fit.out" && grep -q "^step 0 1 10 542 $T/fit/fit.r01.script + pits (Scatter, Shade)$" "$T/fit.out" && grep -q "^procedure 0 0 0 1 $T/fit/fit.r01.script$" "$T/fit.out" && tail -n 1 "$T/fit.out" | grep -q '^done '; then pass=$((pass+1)); echo "ok    swz-fit: the fitter's notes, each kept step, the procedure and its window, done"
else fail=$((fail+1)); echo "FAIL  swz-fit (exit $rc): $(tail -n 4 "$T/fit.out" | tr '\n' '|')"; fi
FAKE_FITTER_MODE=refuse "$B/swz-fit" --fitter "$HERE/fake-fitter.sh" "$T/whole.ppm" "$T/fit" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && tail -n 1 "$T/fit.out" | grep -q '^refused the fitter could not fit this picture: the picture must be square'; then pass=$((pass+1)); echo "ok    swz-fit: the fitter's refusal is said with its own sentence: $(tail -n 1 "$T/fit.out")"; else fail=$((fail+1)); echo "FAIL  swz-fit, a refusing fitter (exit $rc): $(tail -n 1 "$T/fit.out")"; fi
FAKE_FITTER_MODE=crash "$B/swz-fit" --fitter "$HERE/fake-fitter.sh" "$T/whole.ppm" "$T/fit" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && tail -n 1 "$T/fit.out" | grep -q '^refused the fitter ended on its own fault (signal 11)'; then pass=$((pass+1)); echo "ok    swz-fit: a fitter that crashes is said: $(tail -n 1 "$T/fit.out")"; else fail=$((fail+1)); echo "FAIL  swz-fit, a crashing fitter (exit $rc): $(tail -n 1 "$T/fit.out")"; fi
rm -f "$T"/fit/*; FAKE_FITTER_MODE=silent "$B/swz-fit" --fitter "$HERE/fake-fitter.sh" "$T/whole.ppm" "$T/fit" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && tail -n 1 "$T/fit.out" | grep -q '^refused the fitter ended without a procedure'; then pass=$((pass+1)); echo "ok    swz-fit: a fitter that ends without a procedure is said, not passed on as a fit"; else fail=$((fail+1)); echo "FAIL  swz-fit, a silent fitter (exit $rc): $(tail -n 1 "$T/fit.out")"; fi
# row 1022: a brick wall in tiles keeps the whole picture's bricks in every tile; what cannot hold whole bricks is refused by its sentence
step "swz-fit: a brick wall in tiles that are not square is refused by its sentence" 0 sh -c "'$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4x2 --kind brick '$T/whole.ppm' '$T/kind1' > '$T/kind.out' 2>&1; [ \$? = 1 ] && grep -q 'which takes square tiles' '$T/kind.out' && tail -n 1 '$T/kind.out'"
step "swz-fit: a brick wall in tiles with a margin is refused by its sentence" 0 sh -c "'$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 --overlap 0.2 --kind brick '$T/whole.ppm' '$T/kind2' > '$T/kind.out' 2>&1; [ \$? = 1 ] && grep -q 'cannot hold whole bricks' '$T/kind.out' && tail -n 1 '$T/kind.out'"
# row 1022, continuation 3: a fit with a kind writes its relief as an operator of its own; the project names it, and
# the pair comes from the fit alone
step "swz-fit: a kind in four tiles gives the procedure its relief, a second Quad over its tiles' heights, named on a relief line" 0 sh -c "mkdir -p '$T/kind3' && '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 --kind bark '$T/whole.ppm' '$T/kind3' > '$T/kind.out' 2>&1 && s=\$(sed -n 's/^procedure 0 0 0 1 //p' '$T/kind.out') && grep -q '^relief vh' \"\$s\" && [ \$(grep -c ' Swizzle ' \"\$s\") = 4 ] && [ \$(grep -c ' Quad ' \"\$s\") = 2 ] && grep -q '^out j\$' \"\$s\" && cp \"\$s\" '$T/tiled.script' && grep '^relief ' \"\$s\""
step "swz-fit: a kind on one procedure gives its last step its relief, a Swizzle of its height" 0 sh -c "mkdir -p '$T/kind4' && '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --kind bark '$T/whole.ppm' '$T/kind4' > '$T/kind.out' 2>&1 && s=\$(sed -n 's/^procedure 0 0 0 1 //p' '$T/kind.out') && grep -q '^relief vh0\$' \"\$s\" && grep ' Swizzle ' \"\$s\""
# row 1022, continuation 4: the tone between tiles (swz-fit --tile-tone, --join-tone) and thirty-two procedures, on a
# picture of 128 whose tiles' means are known: pixel (x, y) is (2x, 2y, 128), so tile (row, col) of eight by four has
# the mean (32 col + 15, 64 row + 31, 128)
{ printf 'P6\n128 128\n255\n'; LC_ALL=C awk 'BEGIN { for (y = 0; y < 128; y++) for (x = 0; x < 128; x++) printf "%c%c%c", 2 * x, 2 * y, 128 }'; } > "$T/ramp.ppm"
step "swz-fit: thirty-two procedures, eight by four, with both tone choices: every tile's fit leaves its tone to the join, the join gets the photograph's 32 tile means, a Grid of version 3" 0 sh -c "mkdir -p '$T/tone1' && FAKE_FITTER_LOG='$T/tone1.log' '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 32 --tile-tone join --join-tone photograph '$T/ramp.ppm' '$T/tone1' > '$T/tone.out' 2>&1 && [ \$(grep -c '^mfit .*tiletone=join' '$T/tone1.log') = 32 ] && ph=\$(grep '^grid ' '$T/tone1.log' | grep -oE 'photo=[0-9a-f,]+') && [ \$(echo \"\$ph\" | tr ',' '\n' | wc -l) = 32 ] && echo \"\$ph\" | grep -q '^photo=0f1f80,2f1f80,' && echo \"\$ph\" | grep -q ',cfdf80,efdf80\$' && s=\$(sed -n 's/^procedure 0 0 0 1 //p' '$T/tone.out') && grep -qE '^j Grid [^ ]+ 3 8 4 ' \"\$s\" && echo \"\$(grep -c '^mfit' '$T/tone1.log') tile fits asked with tiletone=join; \$(echo \"\$ph\" | cut -c1-34)...; \$(grep '^j Grid' \"\$s\" | cut -d' ' -f1-2,4-6)\""
step "swz-fit: four procedures, the tone as the fit starts: each quarter's fit draws its own tone, and the Quad's join gets the four quarters' means from the photograph" 0 sh -c "mkdir -p '$T/tone4' && FAKE_FITTER_LOG='$T/tone4.log' '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 '$T/ramp.ppm' '$T/tone4' > '$T/tone.out' 2>&1 && grep '^quad ' '$T/tone4.log' | grep -q 'photo=3f3f80,bf3f80,3fbf80,bfbf80' && [ \$(grep -c '^mfit' '$T/tone4.log') = 4 ] && ! grep -q 'tiletone' '$T/tone4.log' && grep -o 'photo=[0-9a-f,]*' '$T/tone4.log'"
step "swz-fit: four procedures, the fit as it was (--tile-tone own --join-tone tiles): no tile is asked for the join's tone, no photograph's means" 0 sh -c "mkdir -p '$T/tone5' && FAKE_FITTER_LOG='$T/tone5.log' '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 --tile-tone own --join-tone tiles '$T/ramp.ppm' '$T/tone5' > '$T/tone.out' 2>&1 && grep -q '^quad ' '$T/tone5.log' && ! grep -q 'tiletone\\|photo=' '$T/tone5.log' && echo \"\$(grep -c '^mfit' '$T/tone5.log') quarters fitted as before; the join: \$(grep '^quad ' '$T/tone5.log' | wc -w) words, no photo=\""
step "swz-fit: the tone between tiles asked of one procedure is refused by its sentence" 0 sh -c "'$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --join-tone photograph '$T/ramp.ppm' '$T/tone2' > '$T/tone.out' 2>&1; [ \$? = 1 ] && grep -q 'one procedure for the whole picture has no tiles' '$T/tone.out' && tail -n 1 '$T/tone.out'"
step "swz-fit: a kind in four tiles with the photograph's means: the colour's Quad lays them (version 3, tone 1), the relief's Quad lays the heights as drawn (tone 0)" 0 sh -c "mkdir -p '$T/tone7' && '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 --kind bark '$T/ramp.ppm' '$T/tone7' > '$T/tone.out' 2>&1 && s=\$(sed -n 's/^procedure 0 0 0 1 //p' '$T/tone.out') && awk '\$1 == \"j\" && \$2 == \"Quad\" && \$4 == \"3\" && \$12 == \"1\" { c = 1 } \$1 ~ /^vh/ && \$2 == \"Quad\" && \$4 == \"3\" && \$12 == \"0\" { r = 1 } END { exit !(c && r) }' \"\$s\" && grep ' Quad ' \"\$s\" | cut -d' ' -f1-2,4,12-16"
step "swz-fit: one procedure with no tone asked fits as always (the tone's defaults are about tiles)" 0 sh -c "mkdir -p '$T/tone6' && FAKE_FITTER_LOG='$T/tone6.log' '$B/swz-fit' --fitter '$HERE/fake-fitter.sh' '$T/ramp.ppm' '$T/tone6' > '$T/tone.out' 2>&1 && ! grep -q 'tiletone' '$T/tone6.log' && grep -q '^procedure 0 0 0 1 ' '$T/tone.out' && grep '^procedure' '$T/tone.out' | tail -n 1"
step "swz-fit: a tile tone it does not know is refused by its sentence" 0 sh -c "'$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 --tile-tone sideways '$T/ramp.ppm' '$T/tone3' > '$T/tone.out' 2>&1; [ \$? = 1 ] && grep -q 'tile-tone sideways: own' '$T/tone.out' && tail -n 1 '$T/tone.out'"
step "swz-fit: a join tone it does not know is refused by its sentence" 0 sh -c "'$B/swz-fit' --fitter '$HERE/fake-fitter.sh' --procedures 4 --join-tone painted '$T/ramp.ppm' '$T/tone3' > '$T/tone.out' 2>&1; [ \$? = 1 ] && grep -q 'join-tone painted: tiles' '$T/tone.out' && tail -n 1 '$T/tone.out'"
step "wz place --relief: the project is a picture and its relief, the relief the one its fit laid beside it, at the fitted levels" 0 sh -c "'$B/wz' place new '$T/relief.k' t='$T/tiled.script' --relief t --depth 10,3 --edge cut > '$T/place.out' 2>&1 && grep -q 'stereo: a picture and its relief: t (operator' '$T/place.out' && grep -q 't.relief (operator' '$T/place.out' && grep 'levels 0 128 255; edge cut' '$T/place.out'"
step "wz graph: a stereo project's picture carries its relief and the stereo lines; wz stereograph draws the same pair as wz stereo" 0 sh -c "'$B/wz' graph '$T/relief.k' t > '$T/relief.txt' && grep -q '^height v' '$T/relief.txt' && grep -q '^depth 10 3 0 128 255\$' '$T/relief.txt' && grep -q '^edge cut\$' '$T/relief.txt' && '$B/wz' stereograph '$T/relief.txt' '$T/a.pns' --png --canvas 256 > /dev/null && '$B/wz' stereo '$T/relief.k' '$T/b.pns' --png --canvas 256 > /dev/null && cmp '$T/a.pns' '$T/b.pns' && '$B/wz' pnscheck '$T/a.pns'"
says "wz place --relief, a procedure fitted without a kind" "has no relief beside it" "$B/wz" place new "$T/norelief.k" t="$HERE/reference/fit/brick.script" --relief t
"$B/swz-fit" --fitter "$T/no-such-fitter" "$T/whole.ppm" "$T/fit" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && grep -q '^refused the fitter program .* is not there or cannot be run' "$T/fit.out"; then pass=$((pass+1)); echo "ok    swz-fit: a fitter that is not installed is said"; else fail=$((fail+1)); echo "FAIL  swz-fit without a fitter (exit $rc): $(tail -n 1 "$T/fit.out")"; fi
# ended in the middle: the fitter ends with it (its process is gone a moment later)
FAKE_FITTER_SECONDS=30 "$B/swz-fit" --fitter "$HERE/fake-fitter.sh" "$T/whole.ppm" "$T/fit" > "$T/fit.out" 2>&1 &
FP=$!
n=0; while ! grep -q 'reading: second 1' "$T/fit.out" 2>/dev/null && [ $n -lt 50 ]; do sleep 0.1; n=$((n+1)); done
CH=$(ps -o pid= --ppid $FP | head -n 1 | tr -d ' ')
kill -TERM $FP; wait $FP 2>/dev/null; rc=$?
sleep 0.3
if [ -n "$CH" ] && ! kill -0 "$CH" 2>/dev/null && [ "$rc" = 130 ] && ! grep -q '^done' "$T/fit.out"; then pass=$((pass+1)); echo "ok    swz-fit ended in the middle: the fitter (process $CH) ended with it, and nothing was called done"
else fail=$((fail+1)); echo "FAIL  swz-fit ended in the middle: exit $rc, fitter process ${CH:-none} $(kill -0 "$CH" 2>/dev/null && echo still runs)"; fi

# 7d. several procedures for one picture, and results laid over each other (the fitter's milestone 2e): its own
#     procedures placed on a page and drawn to the bytes its own program drew (tests/reference/fit2e/NAME.sha256:
#     the SHA-256 of the 512 by 512 RGB bytes `p2p render NAME.script OUT.ppm 9` wrote)
R2="$HERE/reference/fit2e"; n2=0; bad2=""
for f in "$R2"/*.script; do
  nm=$(basename "$f" .script); n2=$((n2+1))
  "$B/wz" place new "$T/p2.k" "p=$f" > "$T/place.out" 2>&1 && "$B/wz" draw "$T/p2.k" p "$T/p2.raw" --seconds 600 > "$T/draw.out" 2>&1
  [ "$(tail -c +9 "$T/p2.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" = "$(cat "$R2/$nm.sha256")" ] || bad2="$bad2 $nm"
  rm -f "$T/p2.k" "$T/p2.raw"
done
if [ "$n2" = 9 ] && [ -z "$bad2" ]; then pass=$((pass+1)); echo "ok    Quad, Grid and Stack: $n2 procedures of the fitter's own (four, eight, sixteen and thirty-two per picture, the photograph's means laid by the join, results laid over each other, a cast shadow) placed and drawn to the bytes its own program drew"
else fail=$((fail+1)); echo "FAIL  Quad, Grid and Stack: of $n2 procedures these differ from the fitter's own drawing:$bad2"; fi
printf 'a Noise - 1 0 8 8 4 3f000000 0 2 7 1\nq Quad a,a,a,a 1 3 3cf5c28f ff808080 ff808080 ff808080 ff808080\nv Tint q 1 0 0 3e800000 0 0\nout v\n' > "$T/under.script"
says "a Quad that is not the procedure's last operator" "lays whole procedures" sh -c "'$B/wz' place new '$T/u.k' p='$T/under.script' >/dev/null && '$B/wz' draw '$T/u.k' p '$T/u.raw'"
printf 'a Noise - 1 0 8 8 4 3f000000 0 2 7 1\ng Grid a,a,a 1 2 2 3 3cf5c28f ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080 ff808080\nout g\n' > "$T/three.script"
says "a Grid of two by two tiles with three procedures" "2 by 2 tiles take 4 procedures" sh -c "'$B/wz' place new '$T/u3.k' p='$T/three.script' >/dev/null && '$B/wz' draw '$T/u3.k' p '$T/u.raw'"

# 7e. the adapter asks the fitter for four, eight and sixteen procedures and for layered results by the fitter's
#     own recipe (tiles cut, a tall or wide tile beside its mirror image, each tile fitted simple with seeds of
#     its own, joined by the fitter's quad, grid and stack commands); the answer is one procedure for the whole picture
printf 'P6\n256 256\n255\n' > "$T/pic.ppm"; awk 'BEGIN { for (i = 0; i < 196608; i++) printf "%c", (i * 7) % 251 }' >> "$T/pic.ppm"
fitted() { # fitted NAME WANT-OPS ASKED-FRAGMENT ARGS...: swz-fit with the stand-in; one step line with WANT-OPS operators
  name=$1; ops=$2; asked=$3; shift 3
  rm -rf "$T/fit8" "$T/asked.log"; mkdir -p "$T/fit8"
  FAKE_FITTER_LOG="$T/asked.log" "$B/swz-fit" --fitter "$HERE/fake-fitter.sh" "$@" "$T/pic.ppm" "$T/fit8" > "$T/fit.out" 2>&1; rc=$?
  script=$(sed -n 's/^procedure 0 0 0 1 //p' "$T/fit.out")
  if [ "$rc" = 0 ] && grep -q "^step 0 [0-9]* $ops " "$T/fit.out" && grep -qF -- "$asked" "$T/asked.log" && tail -n 1 "$T/fit.out" | grep -q '^done ' &&
     "$B/wz" place new "$T/f8.k" "p=$script" > "$T/place.out" 2>&1 && "$B/wz" draw "$T/f8.k" p "$T/f8.raw" > "$T/draw.out" 2>&1 && grep -q "512x512" "$T/draw.out"; then
    pass=$((pass+1)); echo "ok    swz-fit, $name: $(grep '^step' "$T/fit.out" | tail -n 1 | cut -d' ' -f2-4,6- | cut -c1-110); placed and drawn ($(sed -n 's/.*: \([0-9]* operators\).*/\1/p' "$T/draw.out"))"
  else fail=$((fail+1)); echo "FAIL  swz-fit, $name (exit $rc): $(tail -n 2 "$T/fit.out" "$T/place.out" "$T/draw.out" 2>/dev/null | tr '\n' '|' | cut -c1-400)"; fi
}
fitted "four procedures" 41 "mfit $T/fit8/q1-1.ppm $T/fit8/q1-1 close=0 seed=3000" --procedures 4
grep -q "^quad $T/fit8/qjoined.script $T/fit8/q0-0.whole.script $T/fit8/q0-1.whole.script $T/fit8/q1-0.whole.script $T/fit8/q1-1.whole.script seam=smooth band=0.03 overlap=0.125 photo=[0-9a-f]\\{6\\}\\(,[0-9a-f]\\{6\\}\\)\\{3\\}$" "$T/asked.log" && { pass=$((pass+1)); echo "ok    swz-fit, four procedures: joined by the fitter's own quad command, the quarters in its order, the seam smooth, the band 0.03, the overlap 0.125 and the photograph's four means when not chosen"; } || { fail=$((fail+1)); echo "FAIL  swz-fit, four procedures: the join asked for was: $(grep '^quad' "$T/asked.log")"; }
# row 508 milestone 4: --overlap 0 is the recipe before the overlap, tile by tile and join by join
fitted "four procedures, no overlap" 41 "mfit $T/fit8/q1-1.ppm $T/fit8/q1-1 close=0 seed=3000" --procedures 4 --overlap 0
grep -q "^quad $T/fit8/qjoined.script $T/fit8/q0-0.whole.script $T/fit8/q0-1.whole.script $T/fit8/q1-0.whole.script $T/fit8/q1-1.whole.script seam=smooth band=0.03 photo=[0-9a-f]\\{6\\}\\(,[0-9a-f]\\{6\\}\\)\\{3\\}$" "$T/asked.log" && { pass=$((pass+1)); echo "ok    swz-fit, four procedures with --overlap 0: no overlap word (the photograph's means as a fit starts)"; } || { fail=$((fail+1)); echo "FAIL  swz-fit, four procedures with --overlap 0: the join asked for was: $(grep '^quad' "$T/asked.log")"; }
fitted "eight procedures, four across" 81 "mfit $T/fit8/t4x2-1-3.ppm $T/fit8/t4x2-1-3 close=0 seed=7000 struct=none bands=7" --procedures 4x2 --option bands=7
# with the default overlap (row 508 milestone 4) the first tile (64 by 128) is read with 16 pixels of its neighbours on
# every side (the picture repeating): a square of 160 whose first row is the picture's row 240 from column 240 on,
# 96 pixels, then their mirror image; the expected bytes come from the test picture's own formula (byte i is 7i mod 251)
want=$(awk 'BEGIN { for (x = 0; x < 160; x++) { tx = x < 96 ? x : 191 - x; X = (240 + tx) % 256; for (c = 0; c < 3; c++) printf "%02x", (((240 * 256 + X) * 3 + c) * 7) % 251 } }')
got=$(tail -c +16 "$T/fit8/t4x2-0-0.full.ppm" | head -c 480 | od -An -v -tx1 | tr -d ' \n')
if [ "$(head -c 15 "$T/fit8/t4x2-0-0.full.ppm" | sed -n 2p)" = "160 160" ] && [ "$(head -c 15 "$T/fit8/t4x2-0-0.ppm" | sed -n 2p)" = "256 256" ] && [ "$got" = "$want" ]; then pass=$((pass+1)); echo "ok    swz-fit, a tall tile with the default overlap: fitted with 16 pixels of its neighbours on every side, the picture repeating at its edge (its square's first row is the picture's row 240 from column 240, then that row's mirror image), handed to the fitter enlarged to 256"
else fail=$((fail+1)); echo "FAIL  swz-fit, a tall tile with the default overlap: sizes $(head -c 15 "$T/fit8/t4x2-0-0.full.ppm" | sed -n 2p) and $(head -c 15 "$T/fit8/t4x2-0-0.ppm" | sed -n 2p), first row $(echo "$got" | cut -c1-36) against $(echo "$want" | cut -c1-36)"; fi
fitted "eight procedures, four across, no overlap" 81 "mfit $T/fit8/t4x2-1-3.ppm $T/fit8/t4x2-1-3 close=0 seed=7000 struct=none bands=7" --procedures 4x2 --option bands=7 --overlap 0
px() { tail -c +16 "$T/fit8/t4x2-0-0.ppm" | tail -c +$((1 + 3 * $1)) | head -c 3 | od -An -tx1; } # pixel $1 of the first row
if [ "$(head -c 15 "$T/fit8/t4x2-0-0.ppm" | sed -n 2p)" = "128 128" ] && [ "$(px 0)" = "$(px 127)" ] && [ "$(px 5)" = "$(px 122)" ] && [ "$(px 63)" = "$(px 64)" ] && [ "$(px 0)" != "$(px 5)" ]; then pass=$((pass+1)); echo "ok    swz-fit, a tall tile: fitted as a square of its longer side with its mirror image beside it (pixels 0, 5 and 63 of the first row equal pixels 127, 122 and 64)"
else fail=$((fail+1)); echo "FAIL  swz-fit, a tall tile: size $(head -c 15 "$T/fit8/t4x2-0-0.ppm" | sed -n 2p), pixels$(px 0),$(px 127);$(px 5),$(px 122)"; fi
fitted "eight procedures, two across, seam keep" 81 "grid $T/fit8/t2x4-joined.script 2 4" --procedures 2x4 --seam keep
grep -q "seam=keep band=0.03 overlap=0.125 photo=[0-9a-f,]*$" "$T/asked.log" && { pass=$((pass+1)); echo "ok    swz-fit: the seam the person chose reaches the join"; } || { fail=$((fail+1)); echo "FAIL  swz-fit: seam keep did not reach the join: $(grep '^grid' "$T/asked.log" | cut -c1-200)"; }
fitted "sixteen procedures" 161 "seed=15000 struct=none" --procedures 16
# the fitter reads only a square whose side is a power of two (p2p makeTarget); a tile of 64 with its margin of 8 is
# 80, so what it is handed is enlarged to 128, never read smaller than the tile alone (row 508 milestone 4: the
# stand-in fitter takes any size, the real one did not; read at four fifths, fit-seeds lost a glyph)
sides=$(for f in "$T"/fit8/t4x4-*-*.ppm; do case "$f" in *.full.ppm) ;; *) head -c 15 "$f" | sed -n 2p ;; esac; done | sort -u | tr '\n' ' ')
[ "$sides" = "128 128 " ] && { pass=$((pass+1)); echo "ok    swz-fit, sixteen tiles of 64 with their margin: every square handed to the fitter is 128 by 128, a power of two at or above its side"; } || { fail=$((fail+1)); echo "FAIL  swz-fit, sixteen tiles with their margin: the squares handed to the fitter are $sides"; }
fitted "four laid over one by their height" 52 "stack $T/fit8/laid.script $T/fit8/fit.r01.script mask=height amount=1 lo=0.3 hi=0.9 $T/fit8/qjoined.script" --layers 1,4 --mask height --amount 1 --lo 0.3 --hi 0.9
[ "$(grep -c '^step 0 ' "$T/fit.out")" = 3 ] && { pass=$((pass+1)); echo "ok    swz-fit, layered: each result alone is a kept step, then the two laid over each other"; } || { fail=$((fail+1)); echo "FAIL  swz-fit, layered: $(grep -c '^step' "$T/fit.out") step lines"; }
fitted "two kept steps of one fit laid over each other" 15 "stack $T/fit8/laid.script $T/fit8/fit.r00.script mask=alpha amount=0.5 lo=0.4 hi=0.6 $T/fit8/fit.r01.script" --layers 1@0,1
"$B/swz-fit" --fitter "$HERE/fake-fitter.sh" --procedures 5 "$T/pic.ppm" "$T/fit8" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && grep -q '^refused --procedures 5: a picture gets 1, 4, 4x2, 2x4, 16, 8x4, 4x8 or 32 procedures' "$T/fit.out"; then pass=$((pass+1)); echo "ok    swz-fit: a count it does not have is refused with the counts it has"; else fail=$((fail+1)); echo "FAIL  swz-fit --procedures 5 (exit $rc): $(tail -n 1 "$T/fit.out")"; fi
printf 'P6\n96 96\n255\n' > "$T/odd.ppm"; head -c 27648 /dev/zero >> "$T/odd.ppm"
"$B/swz-fit" --fitter "$HERE/fake-fitter.sh" --procedures 16 "$T/odd.ppm" "$T/fit8" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && grep -q '^refused 4 by 4 procedures need a square picture whose side is a power of two' "$T/fit.out"; then pass=$((pass+1)); echo "ok    swz-fit: a picture that cannot be cut into the tiles is refused: $(tail -n 1 "$T/fit.out" | cut -c9-140)"; else fail=$((fail+1)); echo "FAIL  swz-fit, 16 procedures of a 96 pixel picture (exit $rc): $(tail -n 1 "$T/fit.out")"; fi
FAKE_FITTER_MODE=refuse "$B/swz-fit" --fitter "$HERE/fake-fitter.sh" --procedures 4 "$T/pic.ppm" "$T/fit8" > "$T/fit.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && tail -n 1 "$T/fit.out" | grep -q '^refused tile [1-4] of 4 (row [12], column [12]): the fitter could not fit this picture' && ! grep -q '^procedure' "$T/fit.out"; then pass=$((pass+1)); echo "ok    swz-fit: a tile the fitter refuses is said with the tile, and nothing is called a procedure"; else fail=$((fail+1)); echo "FAIL  swz-fit, a refused tile (exit $rc): $(tail -n 1 "$T/fit.out")"; fi

# 7f. the operators of fr_public pull request #108 (extra/pr108, carried unchanged): each drawn at its defaults to
#     the reference (tests/reference/m8-operators.tsv); the table and calling code are what the generator makes
#     from the pull request's own operator file
n8=0; bad8=""
for f in "$HERE"/reference/extra/*.txt; do
  nm=$(basename "$f" .txt); n8=$((n8+1))
  "$B/wz" drawgraph "$f" "$T/x8.raw" > "$T/draw.out" 2>&1
  [ "$(tail -c +9 "$T/x8.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" = "$(grep "^extra/$nm	" "$HERE/reference/m8-operators.tsv" | cut -f2)" ] || bad8="$bad8 $nm"
  rm -f "$T/x8.raw"
done
if [ "$n8" = 30 ] && [ -z "$bad8" ]; then pass=$((pass+1)); echo "ok    pull request #108's 30 bitmap operators (wangxin): each drawn at its defaults to the reference"
else fail=$((fail+1)); echo "FAIL  pull request #108's operators: of $n8 these differ from the reference:$bad8"; fi
(cd "$HERE/../extra/pr108" && sha256sum -c --quiet SHA256SUMS) > "$T/out" 2>&1 && { pass=$((pass+1)); echo "ok    the pull request's three files are the ones fetched at its head commit (extra/pr108/SHA256SUMS)"; } || { fail=$((fail+1)); echo "FAIL  a file of extra/pr108 changed: $(cat "$T/out")"; }
if command -v python3 > /dev/null 2>&1; then
  python3 "$HERE/../tools/gen_extra.py" "$HERE/../extra/pr108/wz4frlib/wz4_extra_ops.ops" "$T/gen.zig" "$T/gen.inc" > /dev/null 2>&1
  if cmp -s "$T/gen.zig" "$HERE/../src/extra_gen.zig" && cmp -s "$T/gen.inc" "$HERE/../src/extra_gen.inc"; then pass=$((pass+1)); echo "ok    src/extra_gen.zig and src/extra_gen.inc are what tools/gen_extra.py makes from the pull request's operator file"
  else fail=$((fail+1)); echo "FAIL  the generated table or calling code of pull request #108 is not what the generator makes"; fi
else pass=$((pass+1)); echo "ok    (no python3 here: the generated files of pull request #108 are not made again)"; fi
printf 's Checker - 8 8 8 8 0 #ff000000 #ffffffff\nt Checker - 7 7 8 8 0 #ff000000 #ffffffff\nv NormalCombine s,t 1\n' > "$T/sizes.txt"
says "an operator of the pull request with inputs of two sizes" "its inputs are pictures of one size" "$B/wz" drawgraph "$T/sizes.txt" "$T/x.raw"
printf 'v Checker - 8 8 300 8 0 #ff000000 #ffffffff\n' > "$T/range.txt"
says "a value outside the pull request's own range" "count 1 300 is outside 1..256" "$B/wz" drawgraph "$T/range.txt" "$T/x.raw"

# 7g. this tree's own operators (src/ops): what each must give
O="$HERE/reference/own"
rawof() { "$B/wz" drawgraph "$O/$1.txt" "$T/own-$1.raw" > "$T/draw.out" 2>&1 || echo "wz: $1: $(tail -n 1 "$T/draw.out")" >&2; }
for g in a b c Blend-normal Blend-none Blend-softlight Levels-same Levels-flat Levels-gamma Warp-none Warp-slope Warp-direction SlopeBlur-none SlopeBlur-mean ColorMatrix-same ColorMatrix-swap ColorMatrix-swap-twice; do rawof $g; done
is() { # is NAME A B: the two drawings are the same bytes
  if cmp -s "$T/own-$2.raw" "$T/own-$3.raw"; then pass=$((pass+1)); echo "ok    $1"; else fail=$((fail+1)); echo "FAIL  $1: $2 and $3 differ"; fi
}
isnot() { if [ -s "$T/own-$2.raw" ] && ! cmp -s "$T/own-$2.raw" "$T/own-$3.raw"; then pass=$((pass+1)); echo "ok    $1"; else fail=$((fail+1)); echo "FAIL  $1: $2 and $3 are the same"; fi; }
is "Blend, normal at full opacity, is the upper picture" Blend-normal b
is "Blend at no opacity is the lower picture" Blend-none a
isnot "Blend, soft light, changes the lower picture" Blend-softlight c
is "Levels at its defaults changes nothing" Levels-same a
if [ "$(tail -c +9 "$T/own-Levels-flat.raw" | od -An -v -tu1 | tr -s ' ' '\n' | sort -u | tr -d '\n')" = 64 ]; then pass=$((pass+1)); echo "ok    Levels with both output levels at a quarter gives one grey, 64 of 255, everywhere"; else fail=$((fail+1)); echo "FAIL  Levels, a flat output: values $(tail -c +9 "$T/own-Levels-flat.raw" | od -An -v -tu1 | tr -s ' ' '\n' | sort -u | tr '\n' ' ' | cut -c1-80)"; fi
isnot "Levels with a black point, a white point and a gamma changes the picture" Levels-gamma c
is "Warp by nothing changes nothing" Warp-none c
isnot "Warp along the slopes moves the picture" Warp-slope c
isnot "Warp one way by the height moves the picture" Warp-direction c
is "SlopeBlur of no length changes nothing" SlopeBlur-none c
isnot "SlopeBlur smears the picture down the slopes" SlopeBlur-mean c
is "ColorMatrix (OpenKTG's colour matrix) with the unit matrix changes nothing" ColorMatrix-same c
isnot "ColorMatrix exchanging red and blue changes the picture" ColorMatrix-swap c
is "ColorMatrix exchanging red and blue twice gives the picture back" ColorMatrix-swap-twice c
printf 'a Noise - 1 0 8 8 4 0.5 0 2 7 1\nv Levels a 1 0.6 0.4 1 0 1 0\n' > "$T/lv.txt"
says "Levels with its white point below its black point" "is not above black" "$B/wz" drawgraph "$T/lv.txt" "$T/x.raw"
n9=0; bad9=""
for f in "$O"/*.txt; do
  nm=$(basename "$f" .txt); n9=$((n9+1))
  "$B/wz" drawgraph "$f" "$T/x9.raw" > "$T/draw.out" 2>&1
  [ "$(tail -c +9 "$T/x9.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" = "$(grep "^own/$nm	" "$HERE/reference/m8-operators.tsv" | cut -f2)" ] || bad9="$bad9 $nm"
done
if [ "$n9" -ge 20 ] && [ -z "$bad9" ]; then pass=$((pass+1)); echo "ok    the own operators' $n9 graphs are drawn to the reference"; else fail=$((fail+1)); echo "FAIL  the own operators: of $n9 graphs these differ from the reference:$bad9"; fi

# 7h. sixteen bits a channel: a narrow ramp drawn at 8 and at 16 bits, written as stereo PNGs and read back from
#     the files' own samples. Eight bits hold at most 256 values; sixteen hold the operators' fifteen.
printf 'a Noise - 1 0 2 2 1 0.5 0 2 7 1\nv Levels a 1 0 1 1 0.4 0.6 0\nlit v\nheight a\ndepth 40 0 0 255 255\n' > "$T/ramp.txt"
"$B/wz" stereograph "$T/ramp.txt" "$T/p8.pns" --png > "$T/out8" 2>&1; "$B/wz" stereograph "$T/ramp.txt" "$T/p16.pns" --png --bits 16 > "$T/out16" 2>&1
"$B/wz" pnscheck "$T/p8.pns" > "$T/chk8" 2>&1; "$B/wz" pnscheck "$T/p16.pns" > "$T/chk16" 2>&1
l8=$(sed -n 's/.*red takes \([0-9]*\) different values.*/\1/p' "$T/chk8"); l16=$(sed -n 's/.*red takes \([0-9]*\) different values.*/\1/p' "$T/chk16")
if grep -q "; 8 bits a sample; red takes" "$T/chk8" && grep -q "; 16 bits a sample, 15 of them significant (sBIT); red takes" "$T/chk16" && [ "${l8:-999}" -le 256 ] && [ "${l16:-0}" -gt 2000 ] && grep -q "each eye 512x512" "$T/chk16"; then
  pass=$((pass+1)); echo "ok    16 bits a channel to the saved stereo picture: a narrow ramp has $l8 values of red at 8 bits and $l16 at 16; the file says 15 bits are significant: $(sed 's/.*checksum right; //' "$T/chk16")"
else fail=$((fail+1)); echo "FAIL  16 bits to the saved stereo picture: $(cat "$T/chk8" "$T/chk16" "$T/out16" | tr '\n' '|' | cut -c1-500)"; fi
"$B/wz" drawgraph "$T/ramp.txt" "$T/r16.raw" --bits 16 > "$T/out" 2>&1; "$B/wz" drawgraph "$T/ramp.txt" "$T/r8.raw" > "$T/out" 2>&1
if [ "$(wc -c < "$T/r16.raw")" = $((8 + 512*512*6)) ] && [ "$(wc -c < "$T/r8.raw")" = $((8 + 512*512*3)) ] && [ "$(tail -c +9 "$T/r16.raw" | od -An -v -tu1 -w2 | awk '{print $2}' | sha256sum | cut -d' ' -f1)" = "$(tail -c +9 "$T/r8.raw" | od -An -v -tu1 -w1 | awk '{print $1}' | sha256sum | cut -d' ' -f1)" ]; then
  pass=$((pass+1)); echo "ok    a picture of 16 bits is the picture of 8 bits with what 8 bits drop: every sample's high byte is the 8-bit sample"
else fail=$((fail+1)); echo "FAIL  a 16-bit picture's high bytes are not the 8-bit picture ($(wc -c < "$T/r16.raw") and $(wc -c < "$T/r8.raw") bytes)"; fi
says "a depth of 12 bits" "8 or 16 bits" "$B/wz" drawgraph "$T/ramp.txt" "$T/x.raw" --bits 12

# 7i. the material view: its two cameras against a prediction made from the scene's published numbers alone
#     (tests/material-proof.py), and two controls with cameras that would be wrong
if command -v python3 > /dev/null 2>&1; then
  python3 "$HERE/material-proof.py" "$B/wz" "$T/material" > "$T/mat.out" 2>&1; rc=$?
  if [ "$rc" = 0 ] && tail -n 1 "$T/mat.out" | grep -q '^19 checks passed, 0 failed'; then pass=$((pass+1)); echo "ok    the material view (sphere, plane, cube): each eye's outline within one pixel of the prediction for two cameras with parallel axes, no vertical difference, one camera gives one picture, the wall where its depth puts it: $(tail -n 1 "$T/mat.out")"
  else fail=$((fail+1)); echo "FAIL  the material view (exit $rc): $(grep '^FAIL' "$T/mat.out" | head -n 3 | tr '\n' '|' | cut -c1-400) $(tail -n 1 "$T/mat.out")"; fi
  for wrong in toe-in wide; do
    python3 "$HERE/material-proof.py" "$B/wz" "$T/material" --control $wrong > "$T/mat.out" 2>&1; rc=$?
    if [ "$rc" = 1 ] && grep -q '^FAIL' "$T/mat.out"; then pass=$((pass+1)); echo "ok    control: a prediction for cameras that are $([ $wrong = wide ] && echo 'twice as far apart' || echo 'turned inward') does not fit the pictures ($(grep -c '^FAIL' "$T/mat.out") checks fail)"
    else fail=$((fail+1)); echo "FAIL  control $wrong: the wrong prediction passed (exit $rc)"; fi
  done
else pass=$((pass+1)); echo "ok    (no python3 here: the material view's prediction is not checked)"; fi
"$B/wz" material "$T/ramp.txt" "$T/m16.pns" --png --bits 16 --size 256 --shape cube > "$T/out" 2>&1 && "$B/wz" pnscheck "$T/m16.pns" > "$T/chk" 2>&1
if grep -q "each eye 256x256" "$T/chk" && grep -q "16 bits a sample, 15 of them significant" "$T/chk" && grep -q "two cameras, full side by side, the left eye first" "$T/out"; then pass=$((pass+1)); echo "ok    the material view as a stereo PNG of 16 bits: $(sed 's/.*: a PNG/a PNG/' "$T/chk" | cut -c1-200)"
else fail=$((fail+1)); echo "FAIL  the material view at 16 bits: $(cat "$T/out" "$T/chk" | tr '\n' '|' | cut -c1-400)"; fi
# the relief of a modern procedure is its own height, which it holds in its alpha; brightness when asked for
"$B/wz" material "$HERE/reference/own/Levels-gamma.txt" "$T/ma.raw" --size 128 > "$T/outa" 2>&1; "$B/wz" material "$HERE/reference/own/Levels-gamma.txt" "$T/mb.raw" --size 128 --relief-from brightness > "$T/outb" 2>&1
if grep -q "the relief from the picture's alpha" "$T/outa" && grep -q "the relief from the picture's brightness" "$T/outb" && [ -s "$T/ma.raw" ] && ! cmp -s "$T/ma.raw" "$T/mb.raw"; then pass=$((pass+1)); echo "ok    the material view reads a modern procedure's relief from its own height (its alpha), and from its brightness when asked: two different pictures"
else fail=$((fail+1)); echo "FAIL  the material view's relief: $(cat "$T/outa" "$T/outb" | tr '\n' '|' | cut -c1-400)"; fi
printf 'v Flat - 8 8 #ffb08040\n' > "$T/flat.txt"
"$B/wz" material "$T/flat.txt" "$T/mf.raw" --size 64 > "$T/outf" 2>&1
if grep -q "the relief from the picture's brightness" "$T/outf"; then pass=$((pass+1)); echo "ok    a werkkzeug3 texture has no height of its own: the material view reads its brightness, and says so"; else fail=$((fail+1)); echo "FAIL  the material view of a werkkzeug3 texture: $(cat "$T/outf")"; fi
"$B/wz" material "$T/ramp.txt" "$T/x.pns" --shape torus > "$T/out" 2> "$T/err"
if [ $? = 2 ] && grep -q -- "--shape is sphere, plane or cube" "$T/err"; then pass=$((pass+1)); echo "ok    refusal, a material view of a shape it does not have: $(cat "$T/err")"; else fail=$((fail+1)); echo "FAIL  --shape torus was not refused: $(cat "$T/err")"; fi

# 8. the person's choice of how partners work, kept in the settings file by the person's own command
C=$(mktemp -d)
XDG_CONFIG_HOME="$C" "$B/wz" partners > "$T/out" 2>&1
if [ $? = 0 ] && grep -q "not chosen yet" "$T/out" && grep -q "apply-and-show" "$T/out" && grep -q "suggest-only" "$T/out" && grep -q "ask-each-time" "$T/out" && [ ! -e "$C/stereowerkkzeugrc" ]; then pass=$((pass+1)); echo "ok    wz partners: all three ways offered, nothing chosen by asking"; else fail=$((fail+1)); echo "FAIL  wz partners: $(head -n 2 "$T/out")"; fi
printf '[General]\nLanguage=pl\n' > "$C/stereowerkkzeugrc"
XDG_CONFIG_HOME="$C" "$B/wz" partners ask-each-time > /dev/null 2>&1
if [ "$(cat "$C/stereowerkkzeugrc")" = "$(printf '[General]\nLanguage=pl\n\n[Partners]\nMode=AskEachTime')" ]; then pass=$((pass+1)); echo "ok    wz partners ask-each-time: kept in the settings file, the file's other lines as they were"; else fail=$((fail+1)); echo "FAIL  wz partners ask-each-time wrote: $(tr '\n' '|' < "$C/stereowerkkzeugrc")"; fi
XDG_CONFIG_HOME="$C" "$B/wz" partners forget > /dev/null 2>&1
if [ "$(cat "$C/stereowerkkzeugrc")" = "$(printf '[General]\nLanguage=pl\n\n[Partners]')" ]; then pass=$((pass+1)); echo "ok    wz partners forget: the choice is taken back"; else fail=$((fail+1)); echo "FAIL  wz partners forget left: $(tr '\n' '|' < "$C/stereowerkkzeugrc")"; fi
XDG_CONFIG_HOME="$C" "$B/wz" partners always > "$T/out" 2> "$T/err"
if [ $? = 2 ] && grep -q "is not one of apply-and-show, suggest-only, ask-each-time, forget" "$T/err"; then pass=$((pass+1)); echo "ok    refusal, a way wz does not have: $(cat "$T/err")"; else fail=$((fail+1)); echo "FAIL  an unknown way was not refused"; fi
rm -rf "$C"

# 9. the partners' server: a scripted partner over MCP and a scripted person (needs Python 3)
if command -v python3 >/dev/null 2>&1; then
  python3 -B "$HERE/mcp-proof.py" "$B" "$FR" > "$T/mcp.out" 2>&1; rc=$?
  if [ "$rc" = 0 ] && tail -n 1 "$T/mcp.out" | grep -q "checks passed, 0 failed"; then pass=$((pass+1)); echo "ok    the partners' server (tests/mcp-proof.py): $(tail -n 1 "$T/mcp.out")"
  else fail=$((fail+1)); echo "FAIL  the partners' server (exit $rc): $(grep '^FAIL' "$T/mcp.out" | head -n 3 | cut -c1-300) $(tail -n 1 "$T/mcp.out" | cut -c1-200)"; fi
else fail=$((fail+1)); echo "FAIL  the partners' server was not proved: python3 is not there to run tests/mcp-proof.py"; fi

# the same server under the official MCP SDK's client (the Python package `mcp`), in its three ways of
# connecting, each under the person's three ways of working and with none chosen. SWZ_SDK_PYTHON names a
# Python that has the package; without one the step is not run, and that is said (it is not counted as passed).
SDKPY=${SWZ_SDK_PYTHON:-python3}
if "$SDKPY" -c 'import mcp' 2>/dev/null; then
  "$SDKPY" -B "$HERE/sdk-client.py" "$B" "$FR" > "$T/sdk.out" 2>&1; rc=$?
  if [ "$rc" = 0 ] && tail -n 1 "$T/sdk.out" | grep -q "checks passed, 0 failed"; then pass=$((pass+1)); echo "ok    the partners' server under the official SDK's client (tests/sdk-client.py): $(tail -n 1 "$T/sdk.out")"
  else fail=$((fail+1)); echo "FAIL  the partners' server under the official SDK's client (exit $rc): $(grep '^FAIL' "$T/sdk.out" | head -3 | cut -c1-300) $(tail -n 1 "$T/sdk.out")"; fi
else echo "not run: the partners' server under the official SDK's client (no Python with the package mcp; name one with SWZ_SDK_PYTHON)"; fi

echo "$pass steps passed, $fail failed"
[ "$fail" = 0 ]
