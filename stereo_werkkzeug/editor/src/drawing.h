// Stereo Werkkzeug, the KDE editor: one drawing in a process of its own (swz-draw). The window never draws in
// its own thread: a slow operator does not hold it, a crashing one does not harm it, and the time limit ends
// the process.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <QByteArray>
#include <QImage>
#include <QObject>
#include <QString>
#include <QTimer>

class QProcess;

struct Drawn {
    bool ok = false;
    /// The picture: red, green, blue, alpha for each of width * height pixels; one byte a sample at 8 bits, two
    /// (the low byte first) at 16.
    QByteArray rgba;
    int bits = 8;
    quint32 width = 0, height = 0, ops = 0, textHandedOn = 0;
    double seconds = 0;
    quint64 peakBytes = 0;
    /// For the two eyes of a stereo job: the eye's width, the columns cut from each side of each eye, and the
    /// parallax in pixels of the deepest and the highest point. 0 for a picture with one view.
    quint32 eyeWidth = 0, cut = 0;
    float behindPx = 0, frontPx = 0;
    /// The SHA-256 `wz manifest` prints: width and height as two 32-bit numbers, then every byte.
    QString checksum;
    /// When not ok: why, in the person's language, and as the core said it in English (for a partner).
    QString refusal, refusalEnglish;
    /// What the drawing said beside its picture, one sentence per line, as the font renderer writes them: the
    /// font that drew each text, a font that stood in for a name, a character a font has no glyph for.
    QString notes;

    QImage image() const;
};

class Drawing : public QObject
{
    Q_OBJECT
public:
    explicit Drawing(QObject *parent = nullptr);
    ~Drawing() override;

    /// Draws a packed graph. A drawing still under way is ended first, without a word: a newer one replaced it.
    /// `canvas` is the side, in pixels, at which operators without a size of their own are drawn; 0 is 512.
    /// `bits` is 8 or 16 bits a channel for the picture that comes back.
    void start(const QByteArray &graph, int memoryMb, double seconds, bool textHandsOn, int canvas = 0, int bits = 8);
    void stop();
    bool busy() const { return m_process != nullptr; }

    /// Where the drawing program is; empty when it was not found.
    static QString program();

Q_SIGNALS:
    void finished(const Drawn &result);

private:
    void ended(int exitCode, bool crashed);

    QProcess *m_process = nullptr;
    QTimer m_limit;
    bool m_stoppedByLimit = false;
    double m_seconds = 30;
};
