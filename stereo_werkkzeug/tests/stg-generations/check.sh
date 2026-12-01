#!/bin/sh
# Row 1012: a packed graph made by an earlier build is read by its generation, or refused with a sentence.
#   check.sh WZ [SCRATCH]     one line per check, PASS or FAIL; exits 1 when one fails
# For each graph made/MAKER/NAME.stg (made by the builds of 18d2502, d7b01b3 and 0ceb0ca, see make.sh):
#   - WZ reads it (wz convert to typed text),
#   - what WZ read is the graph the maker read back (both typed texts packed again by WZ give the same bytes),
#   - WZ draws from it the maker's own picture (the SHA-256 in made/MAKER/drawings.tsv).
# Then what WZ writes: a graph with the edition's operators says generation 5 in its header, a graph of the
# module's operators only is the bytes every build made, and a generation this build does not know is refused.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
WZ=${1:?the wz program}
T=${2:-$(mktemp -d)}
mkdir -p "$T"
fails=0
pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; fails=$((fails + 1)); }
for d in "$HERE"/made/*/; do
	m=$(basename "$d")
	for s in "$d"*.stg; do
		n=$(basename "$s" .stg)
		if ! "$WZ" convert "$s" "$T/$m-$n.txt" >"$T/said" 2>&1; then
			fail "$m/$n: not read: $(tr '\n' ' ' <"$T/said")"
			continue
		fi
		"$WZ" convert "$T/$m-$n.txt" "$T/$m-$n.a.stg" >/dev/null 2>&1
		"$WZ" convert "$d$n.back.txt" "$T/$m-$n.b.stg" >/dev/null 2>&1
		if cmp -s "$T/$m-$n.a.stg" "$T/$m-$n.b.stg"; then pass "$m/$n: read as the graph its maker reads"; else fail "$m/$n: read as another graph than its maker reads"; fi
		want=$(awk -F '\t' -v n="$n" '$1 == n {print $2}' "$d/drawings.tsv")
		case $want in
		refused:*) ;;
		*)
			if "$WZ" drawgraph "$s" "$T/$m-$n.raw" >/dev/null 2>&1 && [ "$(sha256sum <"$T/$m-$n.raw" | cut -c1-64)" = "$want" ]; then
				pass "$m/$n: draws its maker's picture"
			else
				fail "$m/$n: does not draw its maker's picture"
			fi
			rm -f "$T/$m-$n.raw" ;;
		esac
	done
done
"$WZ" convert "$HERE/grid-v1.txt" "$T/new.stg" >/dev/null 2>&1
flags=$(od -An -tu1 -j7 -N1 "$T/new.stg" | tr -d ' ')
gen=$(od -An -tu1 -j19 -N1 "$T/new.stg" | tr -d ' ')
if [ $((flags & 8)) = 8 ] && [ "$gen" = 5 ]; then pass "a graph with the edition's operators says generation 5"; else fail "a graph with the edition's operators says flags $flags, generation $gen"; fi
"$WZ" convert "$HERE/module-only.txt" "$T/module.stg" >/dev/null 2>&1
if cmp -s "$T/module.stg" "$HERE/made/18d2502/module-only.stg"; then pass "a graph of the module's operators only is the bytes every build made"; else fail "a graph of the module's operators only changed its bytes"; fi
# the same graph, saying a generation after the last this build knows
python3 -c 'import sys; b = bytearray(open(sys.argv[1], "rb").read()); b[19] = 6; open(sys.argv[2], "wb").write(b)' "$T/new.stg" "$T/newer.stg"
if "$WZ" convert "$T/newer.stg" "$T/newer.txt" >"$T/said" 2>&1; then
	fail "a graph of generation 6 was read"
elif grep -q "generation 6" "$T/said"; then
	pass "a graph of generation 6 is refused with a sentence: $(tr '\n' ' ' <"$T/said")"
else
	fail "a graph of generation 6 is refused without saying why: $(tr '\n' ' ' <"$T/said")"
fi
echo "$fails failed"
[ "$fails" = 0 ]
