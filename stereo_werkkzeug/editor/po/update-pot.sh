#!/bin/sh
# The translators' template: every string of the window and every sentence of the core.
#
#   po/update-pot.sh            writes po/stereowerkkzeug.pot and brings each po/LANG/stereowerkkzeug.po up to date
#
# The core's sentences reach the template through src/coremessages.inc, made from po/core-catalogue.tsv, which
# is what `wz messages` prints. Needs gettext.
set -eu
cd "$(dirname "$0")/.."
python3 tools/gen-coremessages.py po/core-catalogue.tsv > src/coremessages.inc
xgettext --from-code=UTF-8 --c++ --kde --add-comments=i18n \
  -ci18n -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 -kki18n:1 -kki18nc:1c,2 -kkli18n:1 -kkli18nc:1c,2 \
  --package-name=stereowerkkzeug --msgid-bugs-address=https://github.com/Sparky-OS/sparky-stereo-os/issues \
  --copyright-holder="Daniel Campos Ramos" --no-location --sort-output \
  -o po/stereowerkkzeug.pot src/*.cpp src/*.h src/coremessages.inc
# the menu file's own texts (the names of menus and toolbars this program adds)
for lang in po/*/; do
  f="$lang/stereowerkkzeug.po"
  [ -f "$f" ] && msgmerge --quiet --update --backup=none --no-fuzzy-matching "$f" po/stereowerkkzeug.pot
done
echo "po/stereowerkkzeug.pot: $(grep -c '^msgid ' po/stereowerkkzeug.pot) entries"
