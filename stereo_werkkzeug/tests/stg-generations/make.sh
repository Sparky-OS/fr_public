#!/bin/sh
# Makes the packed graphs of this folder with one build of the core, as that build packs, reads and draws them:
#   make.sh WZ OUTDIR      for each NAME.txt here: OUTDIR/NAME.stg (wz convert), OUTDIR/NAME.back.txt (the packed
#                          graph read back by the same program) and a line of OUTDIR/drawings.tsv with the SHA-256 of
#                          what the same program draws from the packed graph (a refusal is written as its sentence)
# The made/ folders hold the graphs made so by the builds of 18d2502 (row 514) and d7b01b3 (row 1022) and by 0ceb0ca,
# the last build before packed graphs said their generation (row 1012). check.sh reads them with another build.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
WZ=${1:?the wz program}; OUT=${2:?a folder}
mkdir -p "$OUT"
: >"$OUT/drawings.tsv"
for t in "$HERE"/*.txt; do
	n=$(basename "$t" .txt)
	if ! "$WZ" convert "$t" "$OUT/$n.stg" >"$OUT/$n.said" 2>&1; then
		# a graph this build cannot make (an operator's version it does not have yet)
		printf '%s\tnot made: %s\n' "$n" "$(tr '\n' ' ' <"$OUT/$n.said")" >>"$OUT/drawings.tsv"
		rm -f "$OUT/$n.said" "$OUT/$n.stg"
		continue
	fi
	"$WZ" convert "$OUT/$n.stg" "$OUT/$n.back.txt" >/dev/null
	if "$WZ" drawgraph "$OUT/$n.stg" "$OUT/$n.raw" >"$OUT/$n.said" 2>&1; then
		printf '%s\t%s\n' "$n" "$(sha256sum "$OUT/$n.raw" | cut -c1-64)" >>"$OUT/drawings.tsv"
	else
		printf '%s\trefused: %s\n' "$n" "$(tr '\n' ' ' <"$OUT/$n.said")" >>"$OUT/drawings.tsv"
	fi
	rm -f "$OUT/$n.raw" "$OUT/$n.said"
done
"$WZ" classes | sed -n '2,3p' >"$OUT/classes.txt"
