// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "photograph.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QtEndian>

#include <stereo-layer/picture.h>

using Stereo::Picture;

namespace
{
// the store's numbers: the reader's layouts, then its anaglyph pairs
constexpr int anaglyphBase = 100;

QString key(const QString &path)
{
    return QFileInfo(path).absoluteFilePath();
}

Picture::Options options(const PhotoCorrection &c)
{
    Picture::Options o;
    if (c.packing >= anaglyphBase) {
        o.anaglyph = Picture::AnaglyphColorPair(c.packing - anaglyphBase);
    } else if (c.packing > 0) {
        o.inputLayout = Picture::Layout(c.packing);
    }
    o.swapEyes = c.swap;
    return o;
}

QString layoutName(Picture::Layout layout)
{
    for (const Photograph::Packing &p : Photograph::packings()) {
        if (p.value == int(layout)) {
            return p.name;
        }
    }
    return i18nc("@info a stereo picture's packing this program has no name for", "a packing of the reader's own");
}

// PNG's checksum of a chunk (CRC-32, ISO 3309), over its type and its data
quint32 crcOf(const QByteArray &kindAndData)
{
    quint32 c = 0xffffffffu;
    for (const char ch : kindAndData) {
        c ^= quint8(ch);
        for (int k = 0; k < 8; ++k) {
            c = (c & 1) ? 0xedb88320u ^ (c >> 1) : c >> 1;
        }
    }
    return c ^ 0xffffffffu;
}
}

QList<Photograph::Packing> Photograph::packings()
{
    return {
        {int(Picture::Layout::SideBySide), i18nc("@item:inlistbox how a file packs a stereo picture's two eyes", "Side by side")},
        {int(Picture::Layout::TopAndBottom), i18nc("@item:inlistbox", "Top and bottom")},
        {int(Picture::Layout::MultiView), i18nc("@item:inlistbox", "Two pictures in one file")},
        {int(Picture::Layout::Rows), i18nc("@item:inlistbox", "Rows, alternating")},
        {int(Picture::Layout::Columns), i18nc("@item:inlistbox", "Columns, alternating")},
        {int(Picture::Layout::Checkerboard), i18nc("@item:inlistbox", "Checkerboard")},
        {int(Picture::Layout::SideBySideQuincunx), i18nc("@item:inlistbox", "Side by side, quincunx")},
        {anaglyphBase + int(Picture::AnaglyphColorPair::RedCyan), i18nc("@item:inlistbox", "Anaglyph, red and cyan")},
        {anaglyphBase + int(Picture::AnaglyphColorPair::GreenMagenta), i18nc("@item:inlistbox", "Anaglyph, green and magenta")},
        {anaglyphBase + int(Picture::AnaglyphColorPair::AmberBlue), i18nc("@item:inlistbox", "Anaglyph, amber and blue")},
    };
}

PhotoRead Photograph::read(const QString &path, const PhotoCorrection &correction)
{
    PhotoRead r;
    if (!QFileInfo(path).isReadable()) {
        r.refusal = i18nc("@info %1 is a file", "The stereo photograph “%1” cannot be read: the file is not there, or may not be read. The project keeps its name; choose the photograph again.", path);
        return r;
    }
    const Picture p = Picture::load(path, options(correction), Stereo::OutputMode::Stereo);
    if (!p.isStereo() || p.left.isNull() || p.right.isNull()) {
        r.refusal = p.original.isNull() ? i18nc("@info %1 is a file", "“%1” is not a picture this desktop's readers can open.", path)
                                        : i18nc("@info %1 is a file", "“%1” was read as one picture, not as a pair: the file does not say how its two eyes are packed. Choose its packing under “Input packing”.", path);
        return r;
    }
    if (p.left.size() != p.right.size()) {
        r.refusal = i18nc("@info %1 is a file", "The two eyes of “%1” have two sizes; a pair needs eyes of one size, and nothing is resized.", path);
        return r;
    }
    r.ok = true;
    r.left = p.left.convertToFormat(QImage::Format_RGB32);
    r.right = p.right.convertToFormat(QImage::Format_RGB32);
    const QString order = p.eyeOrder == Picture::EyeOrder::LeftFirst ? i18nc("@info the order of a stereo file's eyes", "the left eye first") : i18nc("@info the order of a stereo file's eyes", "the right eye first");
    const QString what = p.anaglyph != Picture::AnaglyphColorPair::None ? i18nc("@info", "an anaglyph") : layoutName(p.layout);
    switch (p.source) {
    case Picture::Source::User:
        r.found = i18nc("@info %1 a packing, %2 an order", "Read as you chose: %1, %2.", what, order);
        break;
    case Picture::Source::FileMark:
    case Picture::Source::Format:
        r.found = i18nc("@info %1 a packing, %2 an order", "Read as the file says: %1, %2.", what, order);
        break;
    default:
        r.found = i18nc("@info %1 a packing, %2 an order", "The file does not say; by its shape it was read as: %1, %2.", what, order);
    }
    if (correction.swap) {
        r.found += QLatin1Char(' ') + i18nc("@info", "The eyes are swapped, as you chose.");
    }
    return r;
}

PhotoCorrection Photograph::stored(const QString &path)
{
    const KConfigGroup g = KSharedConfig::openStateConfig()->group(QStringLiteral("Photographs")).group(key(path));
    PhotoCorrection c;
    c.packing = g.readEntry("Packing", 0);
    c.swap = g.readEntry("SwapEyes", false);
    return c;
}

void Photograph::store(const QString &path, const PhotoCorrection &c)
{
    KConfigGroup all = KSharedConfig::openStateConfig()->group(QStringLiteral("Photographs"));
    if (!c.isSet()) {
        all.deleteGroup(key(path)); // nothing to remember: the entry is forgotten
    } else {
        KConfigGroup g = all.group(key(path));
        g.writeEntry("Packing", c.packing);
        g.writeEntry("SwapEyes", c.swap);
    }
    all.sync();
}

// The one mark this version writes: PNG's own, the registered chunk sTER (Extensions to the PNG 1.2
// Specification 1.4.0, 3.6): one byte, 1 when the left eye's picture is on the left, 0 when the right eye's is.
// The chunk goes in right after the header; not one byte of the picture is touched.
bool Photograph::saveToFile(const QString &path, const PhotoCorrection &c, QString *said)
{
    QFile in(path);
    if (!in.open(QIODevice::ReadOnly)) {
        *said = i18nc("@info %1 is a file", "“%1” cannot be read, so nothing was written.", path);
        return false;
    }
    const QByteArray bytes = in.readAll();
    in.close();
    if (!bytes.startsWith("\x89PNG\r\n\x1a\n") || bytes.size() < 33 || bytes.mid(12, 4) != "IHDR") {
        *said = i18nc("@info %1 is a file", "The correction for “%1” was not written into the file: this version writes PNG's own stereo mark only, which holds two eyes side by side whose width is a multiple of 8. The file is untouched, and your correction stays kept for it in this program.", path);
        return false;
    }
    const PhotoRead now = read(path, c);
    const quint32 width = qFromBigEndian<quint32>(bytes.constData() + 16);
    const bool sideBySide = c.packing == int(Picture::Layout::SideBySide) || (c.packing == 0 && now.ok && quint32(now.left.width()) * 2 == width);
    if (!now.ok || !sideBySide || width % 16 != 0) {
        *said = i18nc("@info %1 is a file", "The correction for “%1” was not written into the file: this version writes PNG's own stereo mark only, which holds two eyes side by side whose width is a multiple of 8. The file is untouched, and your correction stays kept for it in this program.", path);
        return false;
    }
    // which eye stands on the left of the file once the correction is applied: read plainly, as packed pixels
    const Picture plain = Picture::load(path, options({int(Picture::Layout::SideBySide), false}), Stereo::OutputMode::Stereo);
    const bool leftOnLeft = plain.isStereo() && plain.left == now.left.convertToFormat(plain.left.format());
    QByteArray chunk;
    chunk.append("sTER", 4);
    chunk.append(char(leftOnLeft ? 1 : 0));
    QByteArray out = bytes.left(33);
    quint32 be = qToBigEndian<quint32>(1);
    out.append(reinterpret_cast<const char *>(&be), 4);
    out.append(chunk);
    be = qToBigEndian<quint32>(crcOf(chunk));
    out.append(reinterpret_cast<const char *>(&be), 4);
    // the rest as it is, without a stereo mark the file had before
    qsizetype at = 33;
    while (at + 12 <= bytes.size()) {
        const quint32 len = qFromBigEndian<quint32>(bytes.constData() + at);
        const qsizetype whole = qsizetype(len) + 12;
        if (at + whole > bytes.size()) {
            *said = i18nc("@info %1 is a file", "“%1” cannot be read, so nothing was written.", path);
            return false;
        }
        if (bytes.mid(at + 4, 4) != "sTER") {
            out.append(bytes.constData() + at, whole);
        }
        at += whole;
    }
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(out) != out.size() || !file.commit()) {
        *said = i18nc("@info %1 is a file, %2 the system's reason", "“%1” could not be written (%2). Nothing was changed.", path, file.errorString());
        return false;
    }
    // read back with nothing chosen: the file itself must now give the eyes the correction gave
    const PhotoRead back = read(path, PhotoCorrection());
    if (!back.ok || back.left != now.left || back.right != now.right) {
        QSaveFile undo(path);
        if (undo.open(QIODevice::WriteOnly) && undo.write(bytes) == bytes.size()) {
            undo.commit();
        }
        *said = i18nc("@info %1 is a file", "The stereo mark was written into “%1”, and read back the file did not give the same two eyes, so the file was put back as it was. Your correction stays kept for it in this program.", path);
        return false;
    }
    *said = i18nc("@info %1 is a file", "“%1” now carries its stereo mark itself, and read back it gives the same two eyes. The correction kept for it in this program is no longer needed and was forgotten.", path);
    return true;
}
