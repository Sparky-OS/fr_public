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
    /// The picture: width * height * 4 bytes of red, green, blue, alpha.
    QByteArray rgba;
    quint32 width = 0, height = 0, ops = 0, textHandedOn = 0;
    double seconds = 0;
    quint64 peakBytes = 0;
    /// The SHA-256 `wz manifest` prints: width and height as two 32-bit numbers, then every byte.
    QString checksum;
    /// When not ok: why, in the person's language, and as the core said it in English (for a partner).
    QString refusal, refusalEnglish;

    QImage image() const;
};

class Drawing : public QObject
{
    Q_OBJECT
public:
    explicit Drawing(QObject *parent = nullptr);
    ~Drawing() override;

    /// Draws a packed graph. A drawing still under way is ended first, without a word: a newer one replaced it.
    void start(const QByteArray &graph, int memoryMb, double seconds, bool textHandsOn);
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
