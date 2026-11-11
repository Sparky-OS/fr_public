#!/bin/sh
# The ten languages: every catalogue is whole, well formed, and keeps each sentence's places.
#
#   tests/po-check.sh [EDITOR_DIR]
#
# For each of pl, pt_BR, fr, de, es, ja, ko, zh_CN, zh_TW (English is the source text): msgfmt --check passes,
# no entry is untranslated or fuzzy, the entries are the template's, and every translation has the %1, %2 ...
# of its original. Needs gettext and Python 3. One line per language; exit status 1 when one failed.
set -u
HERE=$(cd "${1:-$(dirname "$0")/..}" && pwd)
fail=0
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
for lang in pl pt_BR fr de es ja ko zh_CN zh_TW; do
  po="$HERE/po/$lang/stereowerkkzeug.po"
  if [ ! -f "$po" ]; then echo "FAIL  $lang: no catalogue ($po)"; fail=1; continue; fi
  if ! msgfmt --check --statistics -o "$T/$lang.mo" "$po" 2> "$T/$lang.stat"; then echo "FAIL  $lang: msgfmt --check: $(head -n 3 "$T/$lang.stat" | tr '\n' ' ')"; fail=1; continue; fi
  stat=$(tr '\n' ' ' < "$T/$lang.stat")
  case "$stat" in *untranslated*|*fuzzy*) echo "FAIL  $lang: $stat"; fail=1; continue ;; esac
  # the same entries as the template, and the same places in every translation
  msgcmp --use-untranslated "$po" "$HERE/po/stereowerkkzeug.pot" > "$T/$lang.cmp" 2>&1 || { echo "FAIL  $lang: not the template's entries: $(head -n 2 "$T/$lang.cmp" | tr '\n' ' ')"; fail=1; continue; }
  python3 - "$po" > "$T/$lang.places" <<'PY' || { echo "FAIL  $lang: $(head -n 3 "$T/$lang.places" | tr '\n' ' ')"; fail=1; continue; }
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
bad = 0
def unq(block, key):
    m = re.search(r"^" + re.escape(key) + r' ((?:"(?:[^"\\]|\\.)*"\s*)+)', block, re.M)
    return None if not m else "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1)))
for block in text.split("\n\n")[1:]:
    mid = unq(block, "msgid")
    if mid is None:
        continue
    want = sorted(set(re.findall(r"%\d", mid)))
    for key in ("msgstr", "msgstr[0]", "msgstr[1]", "msgstr[2]"):
        tr = unq(block, key)
        if tr is not None and sorted(set(re.findall(r"%\d", tr))) != want:
            print("places differ: %s -> %s" % (mid[:80], tr[:80]))
            bad += 1
        if tr is not None and tr == mid and re.search(r"[a-z]{4,} [a-z]{4,} [a-z]{4,}", mid):
            print("left in English: %s" % mid[:80])
            bad += 1
sys.exit(1 if bad else 0)
PY
  echo "ok    $lang: $stat"
done
exit $fail
