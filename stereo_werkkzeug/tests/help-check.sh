#!/bin/sh
# How wz and swz-mcp say they are used (src/help.zig), checked against the programs' own sources and catalogues:
#
#   tests/help-check.sh BUILD_DIR [OUT_DIR]
#
#  - every command word wz dispatches (src/wz.zig) has its help: `wz help WORD` and `wz WORD --help` print its
#    usage line and exit 0, and `wz help` lists it;
#  - every option wz reads, and every option swz-mcp reads (src/mcp.zig), is named in the help;
#  - wz with no command, a word that is not a command, a wrong call and an unknown option exit 2 and name the usage;
#  - in each of the nine other languages the help is the catalogue's translation (editor/po), not the English;
#  - the manual pages are made from the same table and name every command.
# Prints one line per check and "N checks passed, M failed"; exit status 1 when one failed. Controls: a word that
# is in the dispatch but not in the table is reported (a copy of the dispatch with one word added).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/.." && pwd)
B=$(cd "$1" && pwd)
T=${2:-$(mktemp -d)}
mkdir -p "$T"
pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok    $1"; }
no() { fail=$((fail+1)); echo "FAIL  $1"; }
export LANG=C.UTF-8 LC_ALL= LC_MESSAGES= LANGUAGE=

# the words the dispatch knows and the options the parsers read, from the sources
words() { grep -o 'is(cmd, "[a-z]*")' "$1" | sed 's/is(cmd, "\(.*\)")/\1/' | sort -u; }
words "$SRC/src/wz.zig" > "$T/words"
grep -o 'eql(u8, a, "--[a-z-]*")' "$SRC/src/wz.zig" | sed 's/.*"\(--[a-z-]*\)")/\1/' | sort -u > "$T/wz-options"
grep -o 'args\[i\], "--[a-z-]*")' "$SRC/src/wz.zig" | sed 's/.*"\(--[a-z-]*\)")/\1/' | sort -u >> "$T/wz-options"
grep -o 'eq(u8, arg, "--[a-z-]*")' "$SRC/src/mcp.zig" | sed 's/.*"\(--[a-z-]*\)")/\1/' | sort -u > "$T/mcp-options"
[ -s "$T/words" ] && [ -s "$T/wz-options" ] && [ -s "$T/mcp-options" ] && ok "the sources name $(wc -l < "$T/words") command words, $(wc -l < "$T/wz-options") wz options and $(wc -l < "$T/mcp-options") swz-mcp options" || no "the dispatch and the parsers could not be read from the sources"

"$B/wz" help > "$T/overview" 2>&1; st=$?
[ "$st" = 0 ] && ok "wz help: exit 0" || no "wz help: exit $st"
"$B/wz" --help > "$T/overview2" 2>&1 && cmp -s "$T/overview" "$T/overview2" && ok "wz --help says the same as wz help" || no "wz --help differs from wz help"

missing=0
while read -r w; do
  "$B/wz" help "$w" > "$T/help-$w" 2>&1; a=$?
  "$B/wz" "$w" --help > "$T/dash-$w" 2>&1; b=$?
  if [ "$a" = 0 ] && [ "$b" = 0 ] && grep -q "wz $w" "$T/help-$w" && cmp -s "$T/help-$w" "$T/dash-$w" && grep -q "^  wz $w" "$T/overview"; then :; else
    missing=$((missing+1)); no "wz $w: no help of its own (wz help $w exit $a, wz $w --help exit $b)"; fi
done < "$T/words"
[ "$missing" = 0 ] && ok "every word the dispatch knows has its help, the same by wz help WORD and wz WORD --help, and is listed"

# a word in the dispatch that the table lacks is found (the same check on a copy of the dispatch with one word more)
cp "$SRC/src/wz.zig" "$T/wz-control.zig"
printf '    if (is(cmd, "sparkle")) return 0;\n' >> "$T/wz-control.zig"
words "$T/wz-control.zig" > "$T/words-control"
found=0
while read -r w; do "$B/wz" help "$w" > /dev/null 2>&1 || found=$((found+1)); done < "$T/words-control"
[ "$found" = 1 ] && ok "control: a dispatched word without an entry (sparkle) is found" || no "control: $found words without an entry found, wanted 1"

missing=0
while read -r o; do grep -q -- "$o" "$T/overview" || { missing=$((missing+1)); no "wz reads $o, which its help does not name"; }; done < "$T/wz-options"
[ "$missing" = 0 ] && ok "every option wz reads is named in its help"
"$B/swz-mcp" --help > "$T/mcp-help" 2>&1; st=$?
[ "$st" = 0 ] && ok "swz-mcp --help: exit 0" || no "swz-mcp --help: exit $st"
missing=0
while read -r o; do grep -q -- "$o" "$T/mcp-help" || { missing=$((missing+1)); no "swz-mcp reads $o, which its help does not name"; }; done < "$T/mcp-options"
[ "$missing" = 0 ] && ok "every option swz-mcp reads is named in its help"

# wrong calls
"$B/wz" > "$T/none" 2>&1; st=$?
[ "$st" = 2 ] && grep -q "wz info FILE.k" "$T/none" && ok "wz with no command: exit 2 and every command's usage" || no "wz with no command: exit $st"
"$B/wz" sparkle > "$T/word" 2>&1; st=$?
[ "$st" = 2 ] && grep -q "sparkle is not a command of wz" "$T/word" && grep -q "wz draw FILE.k NAME OUT" "$T/word" && ok "a word that is not a command: exit 2, said, and the commands' usage" || no "a word that is not a command: exit $st: $(head -2 "$T/word")"
"$B/wz" info > "$T/wrong" 2>&1; st=$?
[ "$st" = 2 ] && grep -q "Usage: wz info FILE.k" "$T/wrong" && grep -q "wz help info" "$T/wrong" && ok "a wrong call (wz info without a file): exit 2 and that command's own usage" || no "a wrong call: exit $st: $(cat "$T/wrong")"
"$B/wz" draw a b c --sparkle > "$T/option" 2>&1; st=$?
[ "$st" = 2 ] && grep -q "\-\-sparkle is not an option of wz" "$T/option" && grep -q "Usage: wz draw" "$T/option" && ok "an option wz does not have: exit 2, said, and the command's usage" || no "an unknown option: exit $st: $(cat "$T/option")"
"$B/swz-mcp" --sparkle 1 > "$T/mcp-wrong" 2>&1; st=$?
[ "$st" = 2 ] && grep -q "swz-mcp --attach SOCKET" "$T/mcp-wrong" && ok "swz-mcp with an option it does not have: exit 2 and its usage" || no "swz-mcp wrong call: exit $st: $(cat "$T/mcp-wrong")"

# the languages: the help of `info` is the catalogue's translation of its sentence
en=$("$B/wz" help info | sed -n 3p)
for lang in pl pt_BR fr de es ja ko zh_CN zh_TW; do
  want=$(python3 -I - "$SRC/editor/po/$lang/stereowerkkzeug.po" <<'EOF'
import ast, re, sys
english = "Says what the werkkzeug3 project FILE.k holds, and how it differs from what werkkzeug3 writes today."
for block in open(sys.argv[1], encoding="utf-8").read().split("\n\n"):
    fields, field = {}, None
    for line in block.splitlines():
        m = re.match(r'^(msgctxt|msgid|msgstr) (".*")$', line)
        if m:
            field = m.group(1)
            fields[field] = ast.literal_eval(m.group(2))
        elif field and line.startswith('"'):
            fields[field] += ast.literal_eval(line)
        else:
            field = None
    if fields.get("msgid") == english and "msgctxt" not in fields:
        print(fields.get("msgstr", ""))
EOF
)
  got=$(LANG=$lang.UTF-8 "$B/wz" help info | sed -n '3,$p' | sed '/^$/,$d' | tr -d '\n' | tr -s ' ')
  wantn=$(printf '%s' "$want" | tr -s ' ')
  # the filled lines are joined again: a break at a space leaves a space, one between ideographs leaves none
  if [ -n "$want" ] && [ "$(printf '%s' "$got" | tr -d ' ')" = "$(printf '%s' "$wantn" | tr -d ' ')" ] && [ "$got" != "$en" ]; then ok "$lang: wz help info says the catalogue's translation"; else no "$lang: wz help info says \"$got\", the catalogue \"$want\""; fi
done
got=$(LANGUAGE=de:fr LANG=pt_BR.UTF-8 "$B/wz" help info | sed -n 1p)
[ "$got" = "Aufruf: wz info FILE.k" ] && ok "LANGUAGE comes first (de before pt_BR): $got" || no "LANGUAGE=de:fr LANG=pt_BR: $got"
got=$(LANGUAGE=de LANG=C "$B/wz" help info | sed -n 1p)
[ "$got" = "Usage: wz info FILE.k" ] && ok "the C locale says English whatever LANGUAGE says: $got" || no "LANGUAGE=de LANG=C: $got"
got=$(LANG=es_MX.UTF-8 "$B/wz" help info | sed -n 1p)
[ "$got" = "Uso: wz info FILE.k" ] && ok "Spanish of any country: es_MX says $got" || no "es_MX: $got"
got=$(LANG=it_IT.UTF-8 "$B/wz" help info | sed -n 1p)
[ "$got" = "Usage: wz info FILE.k" ] && ok "a language the edition does not ship (it_IT) says English: $got" || no "it_IT: $got"
got=$(LANG=ja_JP.UTF-8 "$B/wz" info 2>&1 | sed -n 1p)
case "$got" in *"引数を受け付けません"*) ok "ja: a wrong call is said in Japanese: $got" ;; *) no "ja: a wrong call says $got" ;; esac
got=$(LANG=de_DE.UTF-8 "$B/swz-mcp" --help | sed -n 1p)
[ "$got" = "Aufruf:" ] && ok "de: swz-mcp --help in German" || no "de: swz-mcp --help says $got"
# a filled line is never wider than 79 columns (a wide character counts two)
wide=$(LANG=ja_JP.UTF-8 "$B/wz" help | python3 -I -c "
import sys, unicodedata
print(max(sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in l.rstrip('\n')) for l in sys.stdin if not l.startswith('  wz ')))")
[ "$wide" -le 79 ] && ok "ja: the widest filled line is $wide columns" || no "ja: a filled line is $wide columns wide"

# the manual pages
for p in wz swz-mcp stereowerkkzeug; do
  "$B/wz" help --manual "$p" > "$T/$p.1"; st=$?
  head -1 "$T/$p.1" | grep -q '^\.TH ' && [ "$st" = 0 ] && ok "$p(1) made from the table ($(wc -l < "$T/$p.1") lines)" || no "$p(1): exit $st"
done
missing=0
while read -r w; do grep -q "^\.B wz $w\|fBwz\\\\fR \\\\fB$w\\\\fR" "$T/wz.1" || { missing=$((missing+1)); no "wz(1) lacks the command $w"; }; done < "$T/words"
[ "$missing" = 0 ] && ok "wz(1) names every command"
if command -v groff > /dev/null; then
  for p in wz swz-mcp stereowerkkzeug; do
    w=$(groff -man -Tutf8 -ww -z "$T/$p.1" 2>&1 | head -3)
    [ -z "$w" ] && ok "$p(1): groff -ww says nothing" || no "$p(1): groff warns: $w"
  done
fi
echo "$pass checks passed, $fail failed"
[ "$fail" = 0 ]
