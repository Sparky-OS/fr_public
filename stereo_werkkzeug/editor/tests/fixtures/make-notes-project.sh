#!/bin/sh
# A project whose textures each make the drawing say something beside its picture, for the proof of the notes'
# languages: make-notes-project.sh CORE_DIR OUT.k FONT_INDEX
# The textures are graphs of ../../../tests/text (a font that stands in for a name of werkkzeug3, a character without
# a glyph, a variable font's axes, right-to-left runs, and a colour glyph in each form: bitmap strike, COLR layers,
# COLR version 1 paint graphs, SVG documents, sbix). Prints the textures' names, separated by commas.
set -eu
B=$1; OUT=$2; IX=$3
T=$(cd "$(dirname "$0")/../../../tests/text" && pwd)
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
names=""
from=new
# wz takes eight plain arguments: the textures are laid one call each, onto the project as it stands
while read -r name graph; do
  "$B/wz" script "$T/$graph.txt" "$D/$name.script" > "$D/$name.log" 2>&1 || { echo "make-notes-project: $graph: $(tail -n 1 "$D/$name.log")" >&2; exit 1; }
  "$B/wz" place "$from" "$D/next.k" "$name=$D/$name.script" --fonts "$IX" > "$D/place.log" 2>&1 || { echo "make-notes-project: $name: $(tail -n 2 "$D/place.log")" >&2; exit 1; }
  mv "$D/next.k" "$D/now.k"
  from=$D/now.k
  names="$names${names:+,}$name"
done <<'LIST'
standin w3-arial-plain
missing missing-glyph-said
axes variable-cff2-cantarell
rtl bidi-hebrew-number-latin
strike cbdt-emoji
colr0 colour-colr0-layers
colr1 colour-colr1-paint-graphs
svg colour-svg-glyphs
sbix colour-sbix
LIST
cp "$D/now.k" "$OUT"
echo "$names"
