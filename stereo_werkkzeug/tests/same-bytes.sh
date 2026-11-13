#!/bin/sh
# The same procedure draws the same bytes everywhere: the 854 named textures of kkrieger.k (and a fitted
# procedure of the modern operators, and texts drawn with this machine's fonts), drawn by the glibc
# build, the musl build and the WebAssembly build, each compared with the others and with the reference table.
#
#   tests/same-bytes.sh GLIBC_DIR MUSL_DIR WASM_DIR... [-- FR_PUBLIC_DIR]
#
# Each DIR is what build.sh made for one target (SWZ_TARGET=x86_64-linux-gnu, x86_64-linux-musl, wasm32-wasi;
# more WebAssembly builds may follow, for example one made with SWZ_WASM_CPU=mvp). The WebAssembly builds
# run in wasmtime: WASMTIME names the program (default: wasmtime on the PATH). Every step prints one line; the
# exit status is 1 when a step failed. A step that is a control passes when the check under it FAILS.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
FR=$(cd "$HERE/../.." && pwd)
GNU=$(cd "$1" && pwd); MUSL=$(cd "$2" && pwd); shift 2
WASMS=""
while [ $# -gt 0 ]; do
  if [ "$1" = "--" ]; then FR=$(cd "$2" && pwd); break; fi
  WASMS="$WASMS $(cd "$1" && pwd)"; shift
done
K="$FR/werkkzeug3/data/kkrieger.k"
REF="$HERE/reference"
WT=${WASMTIME:-wasmtime}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok    $1"; }
bad() { fail=$((fail+1)); echo "FAIL  $1"; }

[ -n "$WASMS" ] || { echo "same-bytes.sh: no WebAssembly build was named; the comparison needs all three" >&2; exit 2; }
command -v "$WT" >/dev/null 2>&1 || { echo "same-bytes.sh: $WT is not there to run the WebAssembly build; name it with WASMTIME" >&2; exit 2; }

# 1. each build's own table of the 854 pictures (SHA-256 of every byte: width, height, red, green, blue, alpha)
"$GNU/wz" manifest "$K" --text-hands-on > "$T/gnu.tsv" 2> "$T/gnu.err" && [ "$(grep -vc '^#' "$T/gnu.tsv")" = 854 ] && ok "glibc build: $(cat "$T/gnu.err")" || bad "glibc build: $(tail -n 2 "$T/gnu.err")"
"$MUSL/wz" manifest "$K" --text-hands-on > "$T/musl.tsv" 2> "$T/musl.err" && [ "$(grep -vc '^#' "$T/musl.tsv")" = 854 ] && ok "musl build (a static program): $(cat "$T/musl.err")" || bad "musl build: $(tail -n 2 "$T/musl.err")"
n=0
for d in $WASMS; do
  n=$((n+1))
  "$WT" run --dir="$FR" "$d/wz.wasm" manifest "$K" --text-hands-on > "$T/wasm$n.tsv" 2> "$T/wasm$n.err" && [ "$(grep -vc '^#' "$T/wasm$n.tsv")" = 854 ] && ok "WebAssembly build $n ($(basename "$d"), in $("$WT" --version)): $(tail -n 1 "$T/wasm$n.err")" || bad "WebAssembly build $n ($d): $(tail -n 3 "$T/wasm$n.err" | cut -c1-300)"
done

# 2. each against the others, and against the reference table
same() { # same NAME A B
  if cmp -s "$2" "$3"; then ok "$1: 854 of 854 the same bytes"
  else bad "$1: $(diff "$2" "$3" | grep -c '^<') of 854 differ, first: $(diff "$2" "$3" | grep '^<' | head -n 1 | cut -f4)"; fi
}
same "glibc and musl" "$T/gnu.tsv" "$T/musl.tsv"
n=0
for d in $WASMS; do
  n=$((n+1))
  same "glibc and WebAssembly $n" "$T/gnu.tsv" "$T/wasm$n.tsv"
  same "musl and WebAssembly $n" "$T/musl.tsv" "$T/wasm$n.tsv"
done
same "glibc and the reference table (tests/reference/kkrieger-854.tsv)" "$T/gnu.tsv" "$REF/kkrieger-854.tsv"

# 3. control: the comparison can fail
set -- $WASMS
"$WT" run --dir="$FR" --dir="$REF" "$1/wz.wasm" verify "$K" "$REF/kkrieger-854.tsv" --text-hands-on --control > "$T/c.out" 2>&1
if [ $? = 1 ] && grep -q "853 drawn to the same picture (SHA-256), 1 different" "$T/c.out"; then ok "control: one flipped bit in one picture, drawn in WebAssembly, is found"; else bad "control: a flipped bit in WebAssembly was not found: $(tail -n 1 "$T/c.out" | cut -c1-200)"; fi

# 4. another compiler and another bridge: the edition's first renderer (ORDER 473x) built with g++ and glibc,
#    the carried maths compiled by gcc
"$GNU/wz" verify "$K" "$REF/kkrieger-854-gxx-carried.tsv" --text-hands-on > "$T/g.out" 2>&1 && ok "g++ and gcc with the carried maths, another bridge: $(tail -n 1 "$T/g.out" | cut -c1-90)" || bad "g++ reference with the carried maths: $(tail -n 1 "$T/g.out")"

# 5. what changed against the first reference, which drew with glibc's own maths: six textures, and only these
"$GNU/wz" verify "$K" "$REF/kkrieger-854-glibc.tsv" --text-hands-on > "$T/o.out" 2>&1; rc=$?
grep '^DIFFERENT' "$T/o.out" | cut -f2 | sort > "$T/differ.txt"
grep -v '^#' "$REF/glibc-differences.tsv" | cut -f1 | sort > "$T/listed.txt"
if [ "$rc" = 1 ] && cmp -s "$T/differ.txt" "$T/listed.txt" && [ "$(wc -l < "$T/differ.txt")" = 6 ]; then ok "against glibc's own maths: 848 the same, 6 differ, the six that tests/reference/glibc-differences.tsv lists ($(tr '\n' ' ' < "$T/differ.txt"))"
else bad "against glibc's own maths: $(tail -n 1 "$T/o.out"); listed and found differ: $(diff "$T/listed.txt" "$T/differ.txt" | tr '\n' ' ')"; fi

# 6. the modern operators draw the same bytes everywhere too: a procedure the fitter found, placed and drawn by
#    each build, against the checksum of the fitter's own drawing of the same script (tests/reference/fit)
want=$(cat "$REF/fit/brick.sha256")
drawn() { # drawn NAME RAW: the SHA-256 of the picture's bytes after its two size words
  got=$(tail -c +9 "$2" 2>/dev/null | sha256sum | cut -d' ' -f1)
  if [ "$got" = "$want" ]; then ok "$1: a fitted procedure of modern operators is drawn to the fitter's own bytes ($(echo "$want" | cut -c1-16)...)"; else bad "$1: a fitted procedure is drawn to $got, the fitter drew $want"; fi
}
"$GNU/wz" place new "$T/gnu.k" brick="$REF/fit/brick.script" > /dev/null 2>&1 && "$GNU/wz" draw "$T/gnu.k" brick "$T/gnu.raw" > /dev/null 2>&1
drawn "glibc build" "$T/gnu.raw"
"$MUSL/wz" place new "$T/musl.k" brick="$REF/fit/brick.script" > /dev/null 2>&1 && "$MUSL/wz" draw "$T/musl.k" brick "$T/musl.raw" > /dev/null 2>&1
drawn "musl build" "$T/musl.raw"
cmp -s "$T/gnu.k" "$T/musl.k" && ok "the placed project's bytes are the same from the glibc and the musl build" || bad "the placed project differs between the glibc and the musl build"
n=0
for d in $WASMS; do
  n=$((n+1))
  "$WT" run --dir="$REF" --dir="$T" "$d/wz.wasm" place new "$T/wasm$n.k" brick="$REF/fit/brick.script" > /dev/null 2>&1 && "$WT" run --dir="$T" "$d/wz.wasm" draw "$T/wasm$n.k" brick "$T/wasm$n.raw" > /dev/null 2>&1
  drawn "WebAssembly build $n ($(basename "$d"))" "$T/wasm$n.raw"
done
head -c 8 "$T/gnu.raw" > "$T/flipped.raw"; tail -c +9 "$T/gnu.raw" | tr '\000-\377' '\001-\377\000' >> "$T/flipped.raw" # every byte one higher
got=$(tail -c +9 "$T/flipped.raw" | sha256sum | cut -d' ' -f1)
[ -s "$T/flipped.raw" ] && [ "$got" != "$want" ] && ok "control: a changed picture does not have the reference's checksum" || bad "control: a changed picture passed"

# 7. the operators added since: the fitter's Quad, Grid and Stack on its own procedures (tests/reference/fit2e, the
#    checksums of the fitter's own drawings), the 30 operators of fr_public pull request #108 (tests/reference/extra)
#    and this tree's own (tests/reference/own): every build draws each to the bytes of tests/reference/m8-operators.tsv
table8() { # table8 OUT COMMAND...: NAME, tab, SHA-256 of the picture's bytes, for every graph, as COMMAND draws it
  o=$1; shift; : > "$o"
  for f in "$REF"/fit2e/*.script; do
    "$@" place new "$T/t8.k" "p=$f" > /dev/null 2>&1 && "$@" draw "$T/t8.k" p "$T/t8.raw" --seconds 3000 > /dev/null 2>&1
    printf 'fit2e/%s\t%s\n' "$(basename "$f" .script)" "$(tail -c +9 "$T/t8.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" >> "$o"; rm -f "$T/t8.k" "$T/t8.raw"
  done
  for f in "$REF"/extra/*.txt "$REF"/own/*.txt; do
    "$@" drawgraph "$f" "$T/t8.raw" --seconds 3000 > /dev/null 2>&1
    printf '%s/%s\t%s\n' "$(basename "$(dirname "$f")")" "$(basename "$f" .txt)" "$(tail -c +9 "$T/t8.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" >> "$o"; rm -f "$T/t8.raw"
  done
}
same8() { # same8 NAME TABLE
  rows=$(grep -c . "$REF/m8-operators.tsv")
  if cmp -s "$2" "$REF/m8-operators.tsv"; then ok "$1: $rows of $rows graphs of the added operators the same bytes as the reference"
  else bad "$1: $(diff "$2" "$REF/m8-operators.tsv" | grep -c '^<') of $rows graphs differ from the reference, first: $(diff "$2" "$REF/m8-operators.tsv" | grep '^<' | head -n 1 | cut -f1)"; fi
}
if [ -n "${SWZ_WRITE_REFERENCE:-}" ]; then table8 "$REF/m8-operators.tsv" "$GNU/wz"; echo "wrote $REF/m8-operators.tsv from the glibc build"; fi
table8 "$T/gnu8.tsv" "$GNU/wz"; same8 "glibc build" "$T/gnu8.tsv"
table8 "$T/musl8.tsv" "$MUSL/wz"; same8 "musl build" "$T/musl8.tsv"
n=0
for d in $WASMS; do
  n=$((n+1))
  table8 "$T/wasm8-$n.tsv" "$WT" run --dir="$REF" --dir="$T" "$d/wz.wasm"; same8 "WebAssembly build $n ($(basename "$d"))" "$T/wasm8-$n.tsv"
done
miss=0
for f in "$REF"/fit2e/*.sha256; do grep -q "^fit2e/$(basename "$f" .sha256)	$(cat "$f")\$" "$REF/m8-operators.tsv" || miss=$((miss+1)); done
[ "$miss" = 0 ] && ok "the reference's rows for the fitter's procedures are the checksums of the fitter's own drawings (tests/reference/fit2e/*.sha256)" || bad "$miss rows of the reference are not the fitter's own checksums"
sed 's/0/1/' "$T/gnu8.tsv" > "$T/changed8.tsv"
cmp -s "$T/changed8.tsv" "$REF/m8-operators.tsv" && bad "control: a changed table passed" || ok "control: a table with one changed checksum is not the reference"

# 8. Text: FreeType, HarfBuzz and the edition's renderer are compiled into every build. The font index each build
#    writes for this machine's fonts is the same file, and every graph of tests/text (werkkzeug3's own Text, and
#    version 2: outlines of every kind, a colour bitmap, variable axes, shaped scripts, right-to-left runs, seeds,
#    a procedure that calls a seed; since milestone 10 a colour glyph in each form, COLR layers, COLR version 1
#    paint graphs, SVG glyph documents and sbix, and three procedures the fitter wrote with glyph seeds it placed
#    by itself) is drawn to the same bytes by every build. The reference table
#    (tests/reference/text.tsv) holds for the fonts of tests/reference/text-fonts.tsv; on a machine with other
#    font files the builds are still compared with each other, and the comparison with the reference is said
#    to be left out.
TX="$HERE/text"
FD="--dir=/usr/share/fonts"; [ -d /usr/local/share/fonts ] && FD="$FD --dir=/usr/local/share/fonts"
"$GNU/wz" fontindex machine=/usr/share/fonts machine=/usr/local/share/fonts > "$T/ix-gnu.tsv" 2> "$T/ix-gnu.err"
"$MUSL/wz" fontindex machine=/usr/share/fonts machine=/usr/local/share/fonts > "$T/ix-musl.tsv" 2> "$T/ix-musl.err"
cmp -s "$T/ix-gnu.tsv" "$T/ix-musl.tsv" && [ "$(wc -l < "$T/ix-gnu.tsv")" -gt 1 ] && ok "the font index of this machine's fonts ($(tail -n 1 "$T/ix-gnu.err")) is the same file from the glibc and the musl build" || bad "the font index differs between the glibc and the musl build, or holds no font: $(tail -n 1 "$T/ix-gnu.err") | $(tail -n 1 "$T/ix-musl.err")"
n=0
for d in $WASMS; do
  n=$((n+1))
  # shellcheck disable=SC2086
  "$WT" run $FD "$d/wz.wasm" fontindex machine=/usr/share/fonts machine=/usr/local/share/fonts > "$T/ix-wasm$n.tsv" 2> "$T/ix-wasm$n.err"
  cmp -s "$T/ix-gnu.tsv" "$T/ix-wasm$n.tsv" && ok "the font index from WebAssembly build $n ($(basename "$d")) is the same file" || bad "the font index from WebAssembly build $n differs: $(tail -n 1 "$T/ix-wasm$n.err" | cut -c1-200)"
done
tablet() { # tablet OUT COMMAND...: NAME, tab, SHA-256 of the picture's bytes, for every graph of tests/text
  o=$1; shift; : > "$o"
  for f in "$TX"/*.txt; do
    "$@" drawgraph "$f" "$T/tt.raw" --fonts "$T/ix-gnu.tsv" > /dev/null 2>&1
    printf '%s\t%s\n' "$(basename "$f" .txt)" "$(tail -c +9 "$T/tt.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" >> "$o"; rm -f "$T/tt.raw"
  done
}
fontsnow() { # the font files the test's graphs draw with: SHA-256, tab, the font's name in the index
  for k in "Liberation Sans/Regular" "Liberation Serif/Regular" "DejaVu Sans/Book" "Noto Color Emoji/Regular" "Noto Sans Arabic/Regular" "Noto Sans Devanagari/Regular" "Noto Sans Thai/Regular" "Noto Sans Hebrew/Regular" "Noto Sans CJK JP/Regular" "Inter Variable/Regular" "Cantarell/Regular" "Nimbus Sans/Regular" "Font Awesome 7 Free Solid/Solid" "Font Awesome 7 Free Solid/Solid #2" "FontAwesome/Regular" "FontAwesome/Regular #3" "Noto Sans Symbols2/Regular" "D050000L/Regular" "Material Icons/Regular" "OpenMoji/Color" "OpenMoji/Color #2" "OpenMoji/Color #3" "OpenMoji/Color #4"; do
    printf '%s\t%s\n' "$("$GNU/wz" font "$k" --fonts "$T/ix-gnu.tsv" 2>/dev/null | sed -n 's/^sha256\t//p')" "$k"
  done
}
if [ -n "${SWZ_WRITE_REFERENCE:-}" ]; then tablet "$REF/text.tsv" "$GNU/wz"; fontsnow > "$REF/text-fonts.tsv"; echo "wrote $REF/text.tsv and $REF/text-fonts.tsv from the glibc build"; fi
rows=$(grep -c . "$REF/text.tsv")
tablet "$T/gnut.tsv" "$GNU/wz"
tablet "$T/muslt.tsv" "$MUSL/wz"
drawn_all() { ! grep -q "	e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855\$" "$1"; }   # no picture is missing (the checksum of nothing)
drawn_all "$T/gnut.tsv" && ok "glibc build: all $rows Text graphs are drawn" || bad "glibc build: $(grep -c "	e3b0c442" "$T/gnut.tsv") of $rows Text graphs were not drawn, first: $(grep "	e3b0c442" "$T/gnut.tsv" | head -n 1 | cut -f1)"
samet() { # samet NAME A B
  if cmp -s "$2" "$3"; then ok "$1: $rows of $rows Text graphs the same bytes"
  else bad "$1: $(diff "$2" "$3" | grep -c '^<') of $rows Text graphs differ, first: $(diff "$2" "$3" | grep '^<' | head -n 1 | cut -f1)"; fi
}
samet "glibc and musl" "$T/gnut.tsv" "$T/muslt.tsv"
n=0
for d in $WASMS; do
  n=$((n+1))
  # shellcheck disable=SC2086
  tablet "$T/wasmt$n.tsv" "$WT" run $FD --dir="$TX" --dir="$T" "$d/wz.wasm"
  samet "glibc and WebAssembly $n ($(basename "$d"))" "$T/gnut.tsv" "$T/wasmt$n.tsv"
done
fontsnow > "$T/fonts-now.tsv"
if cmp -s "$T/fonts-now.tsv" "$REF/text-fonts.tsv"; then
  ok "this machine's font files are the reference's ($(grep -c . "$REF/text-fonts.tsv") files by SHA-256, tests/reference/text-fonts.tsv)"
  samet "glibc and the reference table (tests/reference/text.tsv)" "$T/gnut.tsv" "$REF/text.tsv"
else
  bad "this machine's font files are not the ones the reference table was drawn with ($(diff "$T/fonts-now.tsv" "$REF/text-fonts.tsv" | grep -c '^>') of $(grep -c . "$REF/text-fonts.tsv") differ or are missing, first: $(diff "$T/fonts-now.tsv" "$REF/text-fonts.tsv" | grep '^>' | head -n 1 | cut -f2)): the builds were compared with each other above, the comparison with the reference is left out"
fi
sed 's/0/1/' "$T/gnut.tsv" > "$T/changedt.tsv"
cmp -s "$T/changedt.tsv" "$REF/text.tsv" && bad "control: a changed Text table passed" || ok "control: a Text table with one changed checksum is not the reference"
# The colour glyphs in a picture of 16 bits a channel: the picture keeps its depth (twice the bytes), and every
# build draws the same bytes. A colour glyph's own colours are 8 bits a channel by its format (CPAL, PNG, SVG
# colours), which the drawing says.
tablet16() { # tablet16 OUT COMMAND...: NAME, tab, SHA-256 and size of the 16-bit picture, for every colour graph
  o=$1; shift; : > "$o"
  for f in "$TX"/colour-*.txt; do
    "$@" drawgraph "$f" "$T/tt16.raw" --bits 16 --fonts "$T/ix-gnu.tsv" > "$T/tt16.out" 2>&1
    printf '%s\t%s\t%s\t%s\n' "$(basename "$f" .txt)" "$(tail -c +9 "$T/tt16.raw" 2>/dev/null | sha256sum | cut -d' ' -f1)" "$(wc -c < "$T/tt16.raw" 2>/dev/null)" "$(grep -c '8 bits a channel' "$T/tt16.out")" >> "$o"; rm -f "$T/tt16.raw"
  done
}
tablet16 "$T/gnu16.tsv" "$GNU/wz"
colour_rows=$(grep -c . "$T/gnu16.tsv")
if [ "$colour_rows" -ge 5 ] && ! grep -q "	e3b0c442" "$T/gnu16.tsv" && [ "$(cut -f3 "$T/gnu16.tsv" | sort -u)" = "$((8 + 512 * 512 * 6))" ] && [ "$(cut -f4 "$T/gnu16.tsv" | sort -u)" = 1 ]; then
  ok "16 bits: the $colour_rows colour glyph graphs are drawn as pictures of 16 bits a channel (512 by 512, six bytes a pixel), and each drawing says that a colour glyph has 8 bits a channel"
else bad "16 bits: a colour glyph graph was not drawn at 16 bits, or did not say its glyph's depth: $(head -n 2 "$T/gnu16.tsv" | tr '\n' ' ')"; fi
tablet16 "$T/musl16.tsv" "$MUSL/wz"
cmp -s "$T/gnu16.tsv" "$T/musl16.tsv" && ok "16 bits, glibc and musl: $colour_rows of $colour_rows colour glyph graphs the same bytes" || bad "16 bits, glibc and musl: colour glyph graphs differ, first: $(diff "$T/gnu16.tsv" "$T/musl16.tsv" | grep '^<' | head -n 1 | cut -f1)"
n=0
for d in $WASMS; do
  n=$((n+1))
  # shellcheck disable=SC2086
  tablet16 "$T/wasm16-$n.tsv" "$WT" run $FD --dir="$TX" --dir="$T" "$d/wz.wasm"
  cmp -s "$T/gnu16.tsv" "$T/wasm16-$n.tsv" && ok "16 bits, glibc and WebAssembly $n ($(basename "$d")): $colour_rows of $colour_rows colour glyph graphs the same bytes" || bad "16 bits, glibc and WebAssembly $n: colour glyph graphs differ, first: $(diff "$T/gnu16.tsv" "$T/wasm16-$n.tsv" | grep '^<' | head -n 1 | cut -f1)"
done
# What the drawings say beside their pictures, without a language: every note of every Text graph as a record
# (its number in the catalogue and its values). Every build says the same records; every number is a sentence of
# the catalogue (wz messages, read out of the glibc build), and none is a plain line (the template "{s}": a
# sentence of the font renderer that the core does not list would be one).
records() { # records OUT COMMAND...
  o=$1; shift; : > "$o"
  for f in "$TX"/*.txt; do
    printf '== %s\n' "$(basename "$f" .txt)" >> "$o"
    "$@" drawgraph "$f" "$T/ttr.raw" --fonts "$T/ix-gnu.tsv" 2>/dev/null | grep '^record: ' >> "$o"; rm -f "$T/ttr.raw"
  done
}
SWZ_NOTE_RECORDS=1 records "$T/gnur.txt" "$GNU/wz"
SWZ_NOTE_RECORDS=1 records "$T/muslr.txt" "$MUSL/wz"
nrec=$(grep -c '^record: ' "$T/gnur.txt")
cmp -s "$T/gnur.txt" "$T/muslr.txt" && [ "$nrec" -gt "$rows" ] && ok "notes without a language: the $nrec records of the $rows Text graphs are the same from the glibc and the musl build" || bad "notes without a language: the records differ between the glibc and the musl build, or there are none ($nrec)"
n=0
for d in $WASMS; do
  n=$((n+1))
  # shellcheck disable=SC2086
  records "$T/wasmr$n.txt" "$WT" run --env SWZ_NOTE_RECORDS=1 $FD --dir="$TX" --dir="$T" "$d/wz.wasm"
  cmp -s "$T/gnur.txt" "$T/wasmr$n.txt" && ok "notes without a language: the same $nrec records from WebAssembly build $n ($(basename "$d"))" || bad "notes without a language: the records from WebAssembly build $n differ, first: $(diff "$T/gnur.txt" "$T/wasmr$n.txt" | grep '^[<>]' | head -n 1 | cut -c1-160)"
done
"$GNU/wz" messages | cut -f1 | sort -u > "$T/catalogue-numbers.txt"
grep '^record: ' "$T/gnur.txt" | sed 's/^record: //' | cut -f1 | sort -u > "$T/record-numbers.txt"
plain=$(printf '{s}' | python3 -c "
import sys
h = 2166136261
for b in sys.stdin.buffer.read():
    h = ((h ^ b) * 16777619) & 0xffffffff
print(h)")
unknown=$(comm -23 "$T/record-numbers.txt" "$T/catalogue-numbers.txt" | tr '\n' ' ')
if [ -z "$unknown" ] && ! grep -q -x "$plain" "$T/record-numbers.txt" && [ "$(grep -c . "$T/record-numbers.txt")" -ge 8 ]; then
  ok "notes without a language: the records name $(grep -c . "$T/record-numbers.txt") different sentences, each one in the catalogue ($(grep -c . "$T/catalogue-numbers.txt") sentences in wz messages), none a plain line"
else bad "notes without a language: a note is not a sentence of the catalogue (numbers not in wz messages: ${unknown:-none}; plain lines: $(grep -c -x "$plain" "$T/record-numbers.txt"))"; fi
# .kkrieger's 854 textures with every Text drawn (the default), by every build with the same font index. Its texts
# make pictures that no table with Text handed on reaches: "filigran_messing_font" draws a text, makes normals of
# it and lights them, and the highlight leaves samples above an operator's range, which HSCB then looked up
# behind its table (see hscb_in_range in src/bridge.cpp): the picture differed from run to run until that read
# was made a defined one. So: each build's table, the glibc build's table a second time, each against the others,
# and against the reference where this machine's font files are the reference's.
if [ -n "${SWZ_WRITE_REFERENCE:-}" ]; then "$GNU/wz" manifest "$K" --fonts "$T/ix-gnu.tsv" > "$REF/kkrieger-854-text.tsv" 2> /dev/null; echo "wrote $REF/kkrieger-854-text.tsv from the glibc build"; fi
"$GNU/wz" manifest "$K" --fonts "$T/ix-gnu.tsv" > "$T/gnu-text.tsv" 2> "$T/gnu-text.err" && [ "$(grep -vc '^#' "$T/gnu-text.tsv")" = 854 ] && ok "glibc build, every Text drawn: $(tail -n 1 "$T/gnu-text.err")" || bad "glibc build, every Text drawn: $(tail -n 2 "$T/gnu-text.err" | cut -c1-300)"
"$GNU/wz" manifest "$K" --fonts "$T/ix-gnu.tsv" > "$T/gnu-text2.tsv" 2> /dev/null
samek() { # samek NAME A B
  if cmp -s "$2" "$3" && [ -s "$2" ]; then ok "$1: 854 of 854 the same bytes with every Text drawn"
  else bad "$1: $(diff "$2" "$3" | grep -c '^<') of 854 textures differ with every Text drawn, first: $(diff "$2" "$3" | grep '^<' | head -n 1 | cut -f4)"; fi
}
samek "the glibc build twice" "$T/gnu-text.tsv" "$T/gnu-text2.tsv"
"$MUSL/wz" manifest "$K" --fonts "$T/ix-gnu.tsv" > "$T/musl-text.tsv" 2> /dev/null
samek "glibc and musl" "$T/gnu-text.tsv" "$T/musl-text.tsv"
n=0
for d in $WASMS; do
  n=$((n+1))
  # shellcheck disable=SC2086
  "$WT" run $FD --dir="$FR" --dir="$T" "$d/wz.wasm" manifest "$K" --fonts "$T/ix-gnu.tsv" > "$T/wasm$n-text.tsv" 2> /dev/null
  samek "glibc and WebAssembly $n ($(basename "$d"))" "$T/gnu-text.tsv" "$T/wasm$n-text.tsv"
done
if cmp -s "$T/fonts-now.tsv" "$REF/text-fonts.tsv"; then samek "glibc and the reference table (tests/reference/kkrieger-854-text.tsv)" "$T/gnu-text.tsv" "$REF/kkrieger-854-text.tsv"; fi
"$GNU/wz" draw "$K" filigran_messing_font.tex "$T/fil.raw" --fonts "$T/ix-gnu.tsv" > "$T/fil.out" 2>&1
grep -q "samples reached an HSCB above the range" "$T/fil.out" && ok "the texture whose highlight leaves an operator's range says so: $(grep 'samples reached' "$T/fil.out" | cut -c1-160)" || bad "filigran_messing_font.tex does not say that samples left the range: $(tail -n 2 "$T/fil.out" | cut -c1-200)"
# a font taken away: the same graph is refused by the font's name, by every build, and nothing else is drawn in its place
grep -v "^Font Awesome 7 Free Solid/Solid	" "$T/ix-gnu.tsv" > "$T/ix-less.tsv"
"$GNU/wz" drawgraph "$TX/seed-glyf-snowflake.txt" "$T/gone.raw" --fonts "$T/ix-less.tsv" > "$T/gone.out" 2>&1; rc=$?
[ "$rc" = 1 ] && [ ! -s "$T/gone.raw" ] && grep -q 'the font "Font Awesome 7 Free Solid/Solid" is not on this machine' "$T/gone.out" && ok "a font taken out of the index: the Text is refused by the font's name and no picture is written ($(cut -c1-110 "$T/gone.out"))" || bad "a missing font was not refused by name (exit $rc): $(cut -c1-200 "$T/gone.out")"

echo "$pass steps passed, $fail failed"
[ "$fail" = 0 ]
