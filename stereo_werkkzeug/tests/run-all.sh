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
step "854 textures, Text refused by name (the default)" 0 "$B/wz" verify "$K" "$HERE/reference/kkrieger-854.tsv"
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

# 6. refusals: each is a sentence, none is silent
printf 'not a project' > "$T/bad.k"
says "a file that is no project" "not a werkkzeug3 project" "$B/wz" info "$T/bad.k"
says "a file that is not there" "cannot read" "$B/wz" info "$T/nothing.k"
head -c 100000 "$K" > "$T/cut.k"
says "a file cut short" "no \">>>>\" stands there" "$B/wz" info "$T/cut.k"
says "a name no operator has" "no operator is named" "$B/wz" draw "$K" no.such.texture "$T/x.raw"
says "a name that is no texture" "does not make a texture" "$B/wz" draw "$K" m.smoke.01 "$T/x.raw"
says "Text" "Text is not built yet" "$B/wz" draw "$K" 0.wood.crate01 "$T/x.raw"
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
if head -n 1 "$T/classes" | grep -q "^218 classes and 1236 parameter lines.*36 operators" && grep -q '^0x22 Perlin: makes kind 1, inputs 0..0, convention 0x0600000b, packing "bbbbebbggcc", 11 panel lines drawn$' "$T/classes" && grep -q '^0x31 Text: .* REFUSED by name when drawn$' "$T/classes"; then pass=$((pass+1)); echo "ok    the operator table: $(head -n 1 "$T/classes")"
else fail=$((fail+1)); echo "FAIL  the operator table: $(head -n 1 "$T/classes")"; fi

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
