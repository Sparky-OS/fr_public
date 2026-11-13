// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "core.h"

#include <KLazyLocalizedString>
#include <KLocalizedString>
#include <QHash>
#include <QLoggingCategory>

#include <stereo_werkkzeug.h>

namespace
{
struct Entry {
    quint32 number;
    KLazyLocalizedString text;
};
// Made by tools/gen-coremessages.py from po/core-catalogue.tsv, which is what `wz messages` prints: every
// sentence the core can say, read out of the built core itself.
const Entry entries[] = {
#include "coremessages.inc"
};

const QHash<quint32, const Entry *> &table()
{
    static const QHash<quint32, const Entry *> t = [] {
        QHash<quint32, const Entry *> h;
        for (const Entry &e : entries) {
            h.insert(e.number, &e);
        }
        return h;
    }();
    return t;
}
}

/// A value the core puts into a sentence is a name, a number or a file, and stays as it is. A few values are the
/// core's own words (what a font does not state, a licence class that is words): they are said in the person's
/// language, with the entries the window uses for the same words.
static QString valueShown(const QString &v)
{
    if (v == QLatin1String("(not stated)")) {
        return i18nc("@info a value a font does not state", "not stated");
    }
    if (v == QLatin1String("not stated in the font")) {
        return i18nc("@info a font's licence class", "not stated in the font");
    }
    if (v == QLatin1String("personal use only")) {
        return i18nc("@info a font's licence class", "personal use only");
    }
    if (v == QLatin1String("public-domain")) {
        return i18nc("@info a font's licence class", "public domain");
    }
    if (v == QLatin1String("other (the font's own words)")) {
        return i18nc("@info a font's licence class", "other (see the font's own words)");
    }
    if (v.endsWith(QLatin1String(" (machine)"))) {
        // a font's label ends with where the font index found it; "machine" is its word for this machine's own font folders
        return i18nc("@info %1 is a font's name and version; the font is one of this machine's own", "%1 (on this machine)", v.chopped(10));
    }
    return v;
}

int Core::catalogueSize()
{
    return int(std::size(entries));
}

QString Core::sentence(quint32 number, const QStringList &values, const QString &english)
{
    const Entry *e = table().value(number, nullptr);
    if (!e) {
        qWarning("stereowerkkzeug: the core said sentence %u, which this editor's catalogue does not hold; shown as the core said it", number);
        return english;
    }
    KLocalizedString s = e->text;
    for (const QString &v : values) {
        s = s.subs(valueShown(v));
    }
    return s.toString();
}

QString Core::said()
{
    const QString english = QString::fromUtf8(swz_message());
    const quint32 number = swz_message_number();
    if (number == 0) {
        return english;
    }
    QStringList values;
    const quint32 n = swz_message_values();
    for (quint32 i = 0; i < n; ++i) {
        values << QString::fromUtf8(swz_message_value(i));
    }
    const quint32 inner = swz_message_inner_number();
    if (inner != 0 && !values.isEmpty()) {
        // the last value is a sentence of its own (an operator's refusal inside "operator 3 of 7 (Blur): ...")
        QStringList innerValues;
        const quint32 m = swz_message_inner_values();
        for (quint32 i = 0; i < m; ++i) {
            innerValues << QString::fromUtf8(swz_message_inner_value(i));
        }
        values.last() = sentence(inner, innerValues, values.last());
    }
    return sentence(number, values, english);
}

QString Core::why(quint32 why)
{
    return sentence(swz_why_number(why), {}, QString::fromUtf8(swz_why_text(why)));
}
