#!/usr/bin/env python3
"""Compile the editor's PO catalogue for the stand-alone note reader."""

import ast
import json
import re
import sys
from pathlib import Path

LANGUAGES = ("en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW")
VALUE_MESSAGES = (
    ("(not stated)", "@info a value a font does not state", "not stated"),
    ("not stated in the font", "@info a font's licence class", "not stated in the font"),
    ("personal use only", "@info a font's licence class", "personal use only"),
    ("public-domain", "@info a font's licence class", "public domain"),
    ("other (the font's own words)", "@info a font's licence class", "other (see the font's own words)"),
)
MACHINE_FONT = (
    "@info %1 is a font's name and version; the font is one of this machine's own",
    "%1 (on this machine)",
)
PLACE = re.compile(r"%[1-9][0-9]*")
FIELD = re.compile(r'^(msgctxt|msgid|msgstr) (".*")$')


def messages(path):
    entries = {}
    for block in path.read_text(encoding="utf-8").split("\n\n"):
        values = {}
        field = None
        for line in block.splitlines():
            match = FIELD.fullmatch(line)
            if match:
                field, quoted = match.groups()
                values[field] = ast.literal_eval(quoted)
            elif field and line.startswith('"'):
                values[field] += ast.literal_eval(line)
            else:
                field = None
        if not values.get("msgid") or not values.get("msgstr"):
            continue
        if any("fuzzy" in line[2:].strip().split(", ") for line in block.splitlines() if line.startswith("#,")):
            continue
        key = (values.get("msgctxt", ""), values["msgid"])
        if key in entries:
            sys.exit(f"{path}: duplicate translation of {key}")
        entries[key] = values["msgstr"]
    return entries


def table(english, context=""):
    texts = [english]
    for language in LANGUAGES[1:]:
        translated = by_language[language].get((context, english))
        if not translated:
            sys.exit(f"{language}: missing finished translation of {english!r}")
        if set(PLACE.findall(english)) != set(PLACE.findall(translated)):
            sys.exit(f"{language}: placeholders differ for {english!r}")
        texts.append(translated)
    return ".{ " + ", ".join(json.dumps(text, ensure_ascii=False) for text in texts) + " }"


po = Path(sys.argv[1])
by_language = {lang: messages(po / lang / "stereowerkkzeug.po") for lang in LANGUAGES[1:]}
entries = {}
number_for_english = {}
for line in (po / "core-catalogue.tsv").read_text(encoding="utf-8").splitlines():
    number, english = line.split("\t", 1)
    number = int(number)
    if number in entries:
        sys.exit(f"duplicate catalogue number {number}")
    if english in number_for_english:
        sys.exit(f"duplicate catalogue sentence {english!r}: {number_for_english[english]} and {number}")
    entries[number] = english
    number_for_english[english] = number

print("// Generated from editor/po by gen-note-translations.py.")
print("pub const languages = [_][]const u8{" +
      ", ".join(json.dumps(lang) for lang in LANGUAGES) + "};")
print("const Text = [languages.len][]const u8;")
print("pub const Row = struct { number: u32, text: Text };")
print("pub const rows = [_]Row{")
for number, english in sorted(entries.items()):
    print(f"    .{{ .number = {number}, .text = {table(english)} }},")
print("};")
print("pub const values = [_]struct { raw: []const u8, text: Text }{")
for raw, context, english in VALUE_MESSAGES:
    print(f"    .{{ .raw = {json.dumps(raw)}, .text = {table(english, context)} }},")
print("};")
print(f"pub const machine_font: Text = {table(MACHINE_FONT[1], MACHINE_FONT[0])};")
