// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "drawing.h"
#include "core.h"

#include <KLocalizedString>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QProcess>
#include <cstring>

#include "config-stereowerkkzeug.h"

namespace
{
quint32 u32(const QByteArray &b, qsizetype at)
{
    if (at < 0 || at + 4 > b.size()) {
        return 0;
    }
    uchar bytes[4];
    std::memcpy(bytes, b.constData() + at, 4);
    return quint32(bytes[0]) | quint32(bytes[1]) << 8 | quint32(bytes[2]) << 16 | quint32(bytes[3]) << 24;
}

/// Reads "length, bytes" at *at and moves past it.
QString piece(const QByteArray &b, qsizetype *at)
{
    const quint32 n = u32(b, *at);
    *at += 4;
    if (*at + qsizetype(n) > b.size()) {
        *at = b.size();
        return QString();
    }
    const QString s = QString::fromUtf8(b.constData() + *at, qsizetype(n));
    *at += n;
    return s;
}
}

QImage Drawn::image() const
{
    if (ok && bits == 16 && rgba.size() == qsizetype(width) * height * 8) {
        // sixteen bits a channel: Qt's RGBA64 holds the samples in the machine's own byte order, as they came
        return QImage(reinterpret_cast<const uchar *>(rgba.constData()), int(width), int(height), int(width) * 8, QImage::Format_RGBA64).copy();
    }
    if (!ok || rgba.size() != qsizetype(width) * height * 4) {
        return QImage();
    }
    return QImage(reinterpret_cast<const uchar *>(rgba.constData()), int(width), int(height), int(width) * 4, QImage::Format_RGBA8888).copy();
}

Drawing::Drawing(QObject *parent)
    : QObject(parent)
{
    m_limit.setSingleShot(true);
    connect(&m_limit, &QTimer::timeout, this, [this] {
        if (m_process) { // the time is up while an operator still runs: the process ends, and that is said
            m_stoppedByLimit = true;
            m_process->kill();
        }
    });
}

Drawing::~Drawing()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(2000);
    }
}

QString Drawing::program()
{
    // beside the editor (a build tree, or the same folder), then where the package installs it
    const QString beside = QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("swz-draw"));
    if (QFileInfo(beside).isExecutable()) {
        return beside;
    }
    const QString installed = QStringLiteral(SWZ_LIBEXEC_DIR "/swz-draw");
    if (QFileInfo(installed).isExecutable()) {
        return installed;
    }
    return QString();
}

void Drawing::stop()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->deleteLater();
        m_process = nullptr;
        m_limit.stop();
    }
}

void Drawing::start(const QByteArray &graph, int memoryMb, double seconds, bool textHandsOn, int canvas, int bits)
{
    stop();
    const QString path = program();
    if (path.isEmpty()) {
        Drawn d;
        d.refusal = i18nc("@info", "The drawing program (swz-draw) is not installed beside the editor, so no picture can be drawn. Install the package again.");
        d.refusalEnglish = QStringLiteral("The drawing program (swz-draw) is not installed beside the editor, so no picture can be drawn.");
        Q_EMIT finished(d);
        return;
    }
    QStringList args{QStringLiteral("--mb"), QString::number(memoryMb), QStringLiteral("--seconds"), QString::number(seconds, 'f', 3)};
    if (textHandsOn) {
        args << QStringLiteral("--text-hands-on");
    }
    if (canvas > 0) {
        args << QStringLiteral("--canvas") << QString::number(canvas);
    }
    if (bits == 16) {
        args << QStringLiteral("--bits") << QStringLiteral("16");
    }
    m_stoppedByLimit = false;
    m_seconds = seconds;
    m_process = new QProcess(this);
    m_process->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        ended(code, status == QProcess::CrashExit);
    });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_process->deleteLater();
            m_process = nullptr;
            m_limit.stop();
            Drawn d;
            d.refusal = i18nc("@info", "The drawing program (swz-draw) could not be started, so no picture can be drawn.");
            d.refusalEnglish = QStringLiteral("The drawing program (swz-draw) could not be started, so no picture can be drawn.");
            Q_EMIT finished(d);
        }
    });
    m_process->start(path, args);
    m_process->write(graph);
    m_process->closeWriteChannel();
    m_limit.start(int(seconds * 1000) + 1000);
}

void Drawing::ended(int exitCode, bool crashed)
{
    QProcess *p = m_process;
    m_process = nullptr;
    m_limit.stop();
    const QByteArray out = p->readAllStandardOutput();
    p->deleteLater();
    Drawn d;
    if (m_stoppedByLimit) {
        d.refusal = i18nc("@info", "The drawing was stopped: it ran longer than the limit of %1 seconds. The limit is in the settings.", QLocale().toString(m_seconds, 'f', 1));
        d.refusalEnglish = QStringLiteral("The drawing was stopped: it ran longer than the limit of %1 seconds, which the person sets in the editor's settings.").arg(m_seconds, 0, 'f', 1);
    } else if (crashed) {
        d.refusal = i18nc("@info", "The operator code crashed while drawing. It ran in a process of its own, so the project and the window are unharmed.");
        d.refusalEnglish = QStringLiteral("The operator code crashed while drawing. It ran in a process of its own, so the project is unharmed.");
    } else if (exitCode == 0 && (out.startsWith("SWZP") || out.startsWith("SWZS") || out.startsWith("SWP6") || out.startsWith("SWS6")) && out.size() >= 52) {
        // "SWZS": the two eyes of a stereo job, with four more numbers before the picture's bytes;
        // "SWP6" and "SWS6": the same at 16 bits a channel, two bytes a sample
        const bool pair = out.startsWith("SWZS") || out.startsWith("SWS6");
        d.bits = out.startsWith("SWP6") || out.startsWith("SWS6") ? 16 : 8;
        const qsizetype head = pair ? 52 : 36;
        d.width = u32(out, 4);
        d.height = u32(out, 8);
        d.ops = u32(out, 12);
        d.textHandedOn = u32(out, 16);
        std::memcpy(&d.seconds, out.constData() + 20, 8);
        std::memcpy(&d.peakBytes, out.constData() + 28, 8);
        if (head == 52) {
            d.eyeWidth = u32(out, 36);
            d.cut = u32(out, 40);
            std::memcpy(&d.behindPx, out.constData() + 44, 4);
            std::memcpy(&d.frontPx, out.constData() + 48, 4);
        }
        // after the picture's bytes, when the drawing has something to say beside it: "SWZN", a length, the lines
        const qint64 pictureBytes = qint64(d.width) * d.height * (d.bits == 16 ? 8 : 4);
        qint64 rest = qint64(out.size()) - head - pictureBytes;
        // (English, one sentence a line); then "SWZR", a length, the same notes without a language: one record a
        // line, the sentence's number in the core's catalogue and its values, each after a tab
        if (rest >= 8 && out.mid(head + pictureBytes, 4) == "SWZN" && qint64(u32(out, head + pictureBytes + 4)) <= rest - 8) {
            const qint64 at = head + pictureBytes;
            const qint64 nl = u32(out, at + 4);
            const QStringList english = QString::fromUtf8(out.constData() + at + 8, nl).trimmed().split(QLatin1Char('\n'));
            QStringList said = english;
            qint64 after = at + 8 + nl;
            if (qint64(out.size()) - after >= 8 && out.mid(after, 4) == "SWZR" && qint64(u32(out, after + 4)) == qint64(out.size()) - after - 8) {
                const QStringList records = QString::fromUtf8(out.constData() + after + 8, qint64(out.size()) - after - 8).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
                // each note in the person's language
                for (int i = 0; i < records.size() && i < said.size(); ++i) {
                    QStringList values = records.at(i).split(QLatin1Char('\t'));
                    const quint32 number = values.takeFirst().toUInt();
                    said[i] = Core::sentence(number, values, english.at(i));
                }
                after = out.size();
            }
            if (after == qint64(out.size())) {
                d.notes = said.join(QLatin1Char('\n'));
                rest = 0;
            }
        }
        if (rest != 0 || d.width == 0 || d.height == 0) {
            d.refusal = i18nc("@info", "The drawing program's answer is not a whole picture.");
            d.refusalEnglish = QStringLiteral("The drawing program's answer is not a whole picture.");
        } else {
            d.ok = true;
            d.rgba = out.mid(head, pictureBytes);
            QCryptographicHash hash(QCryptographicHash::Sha256);
            hash.addData(QByteArrayView(out.constData() + 4, 8)); // width and height, as `wz manifest` hashes them
            hash.addData(QByteArrayView(out.constData() + head, pictureBytes));
            d.checksum = QString::fromLatin1(hash.result().toHex());
        }
    } else if (exitCode == 1 && out.startsWith("SWZR")) {
        // the core's refusal: its number and values, so that it is said in the person's language
        qsizetype at = 4;
        const quint32 number = u32(out, at);
        at += 4;
        const quint32 n = u32(out, at);
        at += 4;
        QStringList values;
        for (quint32 i = 0; i < n && at < out.size(); ++i) {
            values << piece(out, &at);
        }
        const quint32 inner = u32(out, at);
        at += 4;
        const quint32 m = u32(out, at);
        at += 4;
        QStringList innerValues;
        for (quint32 i = 0; i < m && at < out.size(); ++i) {
            innerValues << piece(out, &at);
        }
        const QString english = piece(out, &at);
        if (inner != 0 && !values.isEmpty()) {
            values.last() = Core::sentence(inner, innerValues, values.last());
        }
        d.refusal = number != 0 ? Core::sentence(number, values, english) : english;
        d.refusalEnglish = english;
    } else {
        d.refusal = i18nc("@info %1 is a number", "The drawing program ended without an answer (exit status %1).", exitCode);
        d.refusalEnglish = QStringLiteral("The drawing program ended without an answer (exit status %1).").arg(exitCode);
    }
    Q_EMIT finished(d);
}
