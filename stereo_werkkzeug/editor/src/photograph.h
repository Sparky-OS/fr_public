// Stereo Werkkzeug, the KDE editor: the stereo photograph a project works from. It is a file of the person's:
// read through the edition's shared readers (stereo-layer: JPS, MPO, PNG with sTER, plain pairs, every packing
// the specifications list), with the person's corrections for this one file kept in the program's own store,
// and written into the file only when the person asks for that.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include <QImage>
#include <QList>
#include <QString>

/// The person's corrections for one photograph: how its two eyes are packed when the file does not say (or
/// says it wrong), and whether its eyes are the other way round. Nothing set: the file is read as it says.
struct PhotoCorrection {
    int packing = 0; // 0: as the file says; else a value of Photograph::packings()
    bool swap = false;
    /// For a picture with a depth map: how its two eyes are made from it, as the shared library's settings write
    /// themselves (Stereo::DepthSettings::text()); empty for the library's own choice.
    QString depth;
    bool isSet() const { return packing != 0 || swap || !depth.isEmpty(); }
    bool operator==(const PhotoCorrection &o) const = default;
};

struct PhotoRead {
    bool ok = false;
    QImage left, right;
    QString refusal; // when not ok: why, and what to do
    QString found;   // when ok: how the file was read, in words
    bool fromDepth = false; // when ok: the two eyes were made from a picture and its depth map
    bool depthChoice = false; // and how they are made can be chosen (the shared library's depth settings apply)
};

namespace Photograph
{
struct Packing {
    int value;
    QString name;
};
/// Every packing the shared reader can take a still picture apart by, for the person to choose from: the two-eye
/// packings, the pictures that carry a depth map (the shared library makes the two eyes from them), the anaglyphs.
QList<Packing> packings();
/// True for a packing of a picture with a depth map.
bool isDepthPacking(int packing);

PhotoRead read(const QString &path, const PhotoCorrection &correction);

/// The program's store, per file: beside the window's own state, never in the photograph.
PhotoCorrection stored(const QString &path);
void store(const QString &path, const PhotoCorrection &correction);

/// Writes the correction into the file itself, as the format's own stereo mark, and reads the file back. Only on
/// the person's word. False with the reason when this format or this correction cannot be written; the file is
/// then untouched and the correction stays in the store.
bool saveToFile(const QString &path, const PhotoCorrection &correction, QString *said);
}
