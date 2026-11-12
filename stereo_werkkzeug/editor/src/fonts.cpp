// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "fonts.h"

#include <KLocalizedString>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>

#include <stereo_werkkzeug.h>

namespace
{
QString text(const swz_text_t &t)
{
    return QString::fromUtf8(t.text, qsizetype(t.len));
}
}

Fonts::Fonts(QObject *parent)
    : QObject(parent)
{
}

Fonts *Fonts::self()
{
    static Fonts *instance = new Fonts(QCoreApplication::instance());
    return instance;
}

QString Fonts::indexPath()
{
    // the person may name an index of their own (the core's own environment word)
    const QString named = qEnvironmentVariable("SWZ_FONTINDEX_FILE");
    if (!named.isEmpty()) {
        return named;
    }
    return QDir(QStandardPaths::writableLocation(QStandardPaths::CacheLocation)).filePath(QStringLiteral("fonts.tsv"));
}

QString Fonts::program()
{
    const QString named = qEnvironmentVariable("SWZ_WZ");
    if (!named.isEmpty() && QFileInfo(named).isExecutable()) {
        return named;
    }
    const QString beside = QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("wz"));
    if (QFileInfo(beside).isExecutable()) {
        return beside;
    }
    return QStandardPaths::findExecutable(QStringLiteral("wz"));
}

void Fonts::use()
{
    const QByteArray path = QFile::encodeName(indexPath());
    swz_fonts_use_index(path.constData(), uint32_t(path.size()));
    // the programs the editor starts (the drawing process, the partners' server) read the same index
    qputenv("SWZ_FONTINDEX", path);
    Q_EMIT changed();
}

bool Fonts::make(QString *said)
{
    const QString wz = program();
    const QString notListed = i18nc("@info", "This machine's fonts could not be listed: the program that lists them (wz fontindex) is not installed beside the editor, or did not finish. Until then no text is drawn.");
    if (wz.isEmpty()) {
        *said = notListed;
        return false;
    }
    const QString path = indexPath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QProcess p;
    p.setProcessChannelMode(QProcess::SeparateChannels);
    p.start(wz, {QStringLiteral("fontindex")});
    if (!p.waitForFinished(300000) || p.exitStatus() != QProcess::NormalExit || p.exitCode() != 0) {
        p.kill();
        *said = notListed;
        return false;
    }
    const QByteArray index = p.readAllStandardOutput();
    QSaveFile out(path);
    if (index.count('\n') < 2 || !out.open(QIODevice::WriteOnly) || out.write(index) != index.size() || !out.commit()) {
        *said = index.count('\n') < 2 ? i18nc("@info", "No font was found in this machine's font folders, so no text can be drawn.")
                                      : i18nc("@info %1 is a file", "The list of this machine's fonts could not be written to “%1”. Until then no text is drawn.", path);
        return false;
    }
    return true;
}

bool Fonts::ensure(QString *said)
{
    if (!QFileInfo::exists(indexPath()) && !make(said)) {
        return false;
    }
    use();
    return count() > 0;
}

bool Fonts::lookAgain(QString *said)
{
    if (!make(said)) {
        return false;
    }
    use();
    return count() > 0;
}

int Fonts::count() const
{
    return int(swz_font_count());
}

QString Fonts::problem() const
{
    if (swz_font_count() != 0) {
        return QString();
    }
    uint32_t n = 0;
    const char *e = swz_fonts_error(&n);
    return QString::fromUtf8(e, qsizetype(n));
}

QList<FontView> Fonts::list() const
{
    QList<FontView> all;
    const uint32_t n = swz_font_count();
    all.reserve(int(n));
    for (uint32_t i = 0; i < n; ++i) {
        swz_font_t f;
        if (swz_font(i, &f) != 0 || f.same_as != 0xffffffffu) {
            continue;
        }
        FontView v;
        v.index = i;
        v.key = text(f.key);
        v.family = text(f.family);
        v.style = text(f.style);
        v.version = text(f.version);
        v.designer = text(f.designer);
        v.copyright = text(f.copyright);
        v.licenceUrl = text(f.licence_url);
        v.licenceClass = text(f.licence_class);
        v.colour = text(f.colour);
        v.chars = f.chars;
        v.drawings = f.drawings;
        v.ofDrawings = f.is_drawing != 0;
        all << v;
    }
    std::stable_sort(all.begin(), all.end(), [](const FontView &a, const FontView &b) {
        if (a.ofDrawings != b.ofDrawings) {
            return a.ofDrawings;
        }
        if (a.ofDrawings) {
            const double sa = a.chars ? double(a.drawings) / a.chars : 0, sb = b.chars ? double(b.drawings) / b.chars : 0;
            if (sa != sb) {
                return sa > sb;
            }
        }
        return a.key.compare(b.key, Qt::CaseInsensitive) < 0;
    });
    return all;
}

QString Fonts::licenceShown(const QString &licenceClass)
{
    if (licenceClass.isEmpty() || licenceClass == QLatin1String("not stated in the font")) {
        return i18nc("@info a font's licence class", "not stated in the font");
    }
    if (licenceClass == QLatin1String("personal use only")) {
        return i18nc("@info a font's licence class", "personal use only");
    }
    if (licenceClass == QLatin1String("public-domain")) {
        return i18nc("@info a font's licence class", "public domain");
    }
    if (licenceClass == QLatin1String("other (the font's own words)")) {
        return i18nc("@info a font's licence class", "other (see the font's own words)");
    }
    return licenceClass;
}

QList<KnownFont> Fonts::knownDrawingFonts(const QList<FontView> &have)
{
    // The fonts of drawings the edition's font collection found (ORDER 508, its themed fonts), each with the
    // licence class read from its own package and where it is published. Listed, never fetched.
    static const struct {
        const char *family, *licence, *source;
    } known[] = {
        {"tabler-icons", "MIT", "github.com/tabler/tabler-icons"},
        {"Phosphor", "MIT", "npm @phosphor-icons/web"},
        {"bootstrap-icons", "MIT", "npm bootstrap-icons"},
        {"lucide", "ISC", "npm lucide-static"},
        {"Material Symbols Outlined", "Apache-2.0", "npm material-symbols"},
        {"Material Symbols Rounded", "Apache-2.0", "npm material-symbols"},
        {"Material Symbols Sharp", "Apache-2.0", "npm material-symbols"},
        {"Font Awesome 7 Free", "OFL", "npm @fortawesome/fontawesome-free"},
        {"remixicon", "Remix Icon License 1.0", "npm remixicon"},
        {"Carr Xmas Dingbats", "freeware", "FontSpace"},
    };
    QList<KnownFont> out;
    for (const auto &k : known) {
        const QString family = QString::fromLatin1(k.family);
        const bool here = std::any_of(have.begin(), have.end(), [&](const FontView &f) {
            return f.family.startsWith(family, Qt::CaseInsensitive);
        });
        if (!here) {
            out << KnownFont{family, QString::fromLatin1(k.licence), QString::fromLatin1(k.source)};
        }
    }
    return out;
}
