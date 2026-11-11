#!/usr/bin/env python3
"""The core's catalogue as a C++ table for the editor.

  gen-coremessages.py core-catalogue.tsv > coremessages.inc

core-catalogue.tsv is what `wz messages` prints: number, tab, the sentence with %1, %2 ... for its values.
Each line becomes one row with the sentence marked for translation (kli18n), so the translators' template
(po/update-pot.sh) and the running editor read the same text.
"""
import sys

rows = []
for line in open(sys.argv[1], encoding="utf-8"):
    line = line.rstrip("\n")
    if not line:
        continue
    number, text = line.split("\t", 1)
    if "\t" in text:
        sys.exit("gen-coremessages: a sentence holds a tab: " + line)
    rows.append((int(number), text))
if len(set(n for n, _ in rows)) != len(rows):
    sys.exit("gen-coremessages: one number stands for two sentences")
print("// Made by tools/gen-coremessages.py from po/core-catalogue.tsv; do not edit.")
for number, text in rows:
    print('    {%uu, kli18n("%s")},' % (number, text.replace("\\", "\\\\").replace('"', '\\"')))
