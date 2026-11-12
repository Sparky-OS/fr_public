// Stereo Werkkzeug, the KDE editor: this machine's fonts as the Text operator knows them.
// The core draws a text through one font index, a table of every face of every font file in the machine's font
// folders. The editor makes it with the core's own command (wz fontindex), keeps it in the person's cache
// folder, and makes it again when asked ("Look for Fonts Again"), so that a font installed since is found.
// Nothing is fetched: the fonts are the ones on this machine.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The Text renderer is the edition's (ORDER 508), on FreeType
// and HarfBuzz.
#pragma once

#include <QList>
#include <QObject>
#include <QString>

struct FontView {
    quint32 index = 0; // its place in the font index
    QString key;       // the name a Text holds: family/style
    QString family, style, version, designer, copyright, licenceUrl;
    QString licenceClass; // as the font itself states it (OpenType name IDs 13 and 14)
    QString colour;       // the colour tables it has, or "-"
    quint32 chars = 0, drawings = 0;
    bool ofDrawings = false; // a font of drawings: ornaments, dingbats, icons, patterns
};

/// A font of drawings the edition's font collection knows and this machine does not have: named so that the
/// person can install it; never fetched.
struct KnownFont {
    QString family, licenceClass, source;
};

class Fonts : public QObject
{
    Q_OBJECT
public:
    static Fonts *self();

    /// Where the index is kept.
    static QString indexPath();
    /// The core's command, which writes the index.
    static QString program();
    /// Reads the index, making it first when there is none. False with the reason in `said`.
    bool ensure(QString *said);
    /// Makes the index again from the machine's font folders and reads it. False with the reason in `said`.
    bool lookAgain(QString *said);
    /// Why there are no fonts; empty when the index was read.
    QString problem() const;
    /// Every font once (a folder reached twice through a link gives one), the fonts of drawings first, the
    /// purest first; then the others by name.
    QList<FontView> list() const;
    /// The fonts of drawings of the edition's collection that are not among `have`.
    static QList<KnownFont> knownDrawingFonts(const QList<FontView> &have);
    /// A licence class as the window shows it: the core's classes are licences' own short names (OFL, MIT, ...),
    /// and four of them are words, which are said in the person's language.
    static QString licenceShown(const QString &licenceClass);
    int count() const;

Q_SIGNALS:
    /// The index was read again: what is drawn with a font may have changed.
    void changed();

private:
    explicit Fonts(QObject *parent = nullptr);
    bool make(QString *said);
    void use();
};
