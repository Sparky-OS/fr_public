// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "fitrun.h"
#include "core.h"
#include "fonts.h"

#include <KLocalizedString>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QProcess>
#include <QProcessEnvironment>
#include <QTemporaryDir>

#include "config-stereowerkkzeug.h"

FitRun::FitRun(QObject *parent)
    : QObject(parent)
{
}

FitRun::~FitRun()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(2000);
    }
}

QString FitRun::program()
{
    // another program that speaks swz-fit's lines (another fitter's adapter), named by the person's environment
    const QString named = qEnvironmentVariable("SWZ_FIT");
    if (!named.isEmpty()) {
        return QFileInfo(named).isExecutable() ? named : QString();
    }
    // beside the editor (a build tree, or the same folder), then where the package installs it
    const QString beside = QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("swz-fit"));
    if (QFileInfo(beside).isExecutable()) {
        return beside;
    }
    const QString installed = QStringLiteral(SWZ_LIBEXEC_DIR "/swz-fit");
    if (QFileInfo(installed).isExecutable()) {
        return installed;
    }
    return QString();
}

QImage FitRun::readable(const QImage &picture, QString *said)
{
    said->clear();
    const int side = qMin(picture.width(), picture.height());
    if (picture.isNull() || side < 64) {
        *said = i18nc("@info", "The picture is smaller than 64 pixels on a side. The fitter reads a square of 64 pixels or more.");
        return QImage();
    }
    int power = 64;
    while (power * 2 <= side && power < 2048) {
        power *= 2;
    }
    QImage square = picture.copy((picture.width() - side) / 2, (picture.height() - side) / 2, side, side).convertToFormat(QImage::Format_RGB888);
    if (side != picture.width() || side != picture.height()) {
        *said = i18nc("@info %1 %2 the picture's size, %3 the square's side", "The picture is %1 × %2 pixels; the fitter reads its largest square, %3 pixels on a side, from the middle.", picture.width(), picture.height(), side);
    }
    if (power != side) {
        square = square.scaled(power, power, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        if (!said->isEmpty()) {
            *said += QLatin1Char(' ');
        }
        *said += i18nc("@info %1 the side read, %2 the side before", "It is read at %1 pixels on a side (a power of two), made smaller from %2.", power, side);
    }
    return square;
}

namespace
{
QString recordText(const QByteArray &record, QJsonObject *data = nullptr, int depth = 0)
{
    if (depth > 3) {
        return {};
    }
    const qsizetype detail = record.indexOf('\x1d');
    const QByteArray outer = detail >= 0 ? record.left(detail) : record;
    const qsizetype context = outer.indexOf('\x1e');
    const QList<QByteArray> parts = outer.left(context >= 0 ? context : outer.size()).split('\t');
    bool valid = false;
    const quint32 number = parts.first().toUInt(&valid);
    if (!valid) {
        return {};
    }
    QStringList values;
    QJsonArray arguments;
    for (qsizetype i = 1; i < parts.size(); ++i) {
        if (parts[i].startsWith('\x1c')) {
            QJsonObject word;
            const QString said = recordText(parts[i].mid(1).replace('\x1b', '\t'), data ? &word : nullptr, depth + 1);
            if (said.isEmpty()) {
                return {};
            }
            values << said;
            if (data) {
                arguments.append(word);
            }
        } else {
            const QString value = QString::fromUtf8(parts[i]);
            values << value;
            if (data) {
                arguments.append(value);
            }
        }
    }
    if (data) {
        data->insert(QStringLiteral("number"), qint64(number));
        data->insert(QStringLiteral("values"), arguments);
    }
    if (detail >= 0) {
        QJsonObject inner;
        const QString child = recordText(record.mid(detail + 1), data ? &inner : nullptr, depth + 1);
        if (child.isEmpty() || values.isEmpty()) {
            return {};
        }
        if (data) {
            QJsonArray args = data->value(QStringLiteral("values")).toArray();
            args.replace(args.size() - 1, QJsonValue());
            data->insert(QStringLiteral("values"), args);
            data->insert(QStringLiteral("detail"), inner);
        }
        values.last() = child;
    }
    const QString sentence = Core::sentence(number, values, QString());
    if (context >= 0 && !sentence.isEmpty()) {
        QJsonObject prefix;
        const QString tag = recordText(outer.mid(context + 1), data ? &prefix : nullptr, depth + 1);
        if (data) {
            data->insert(QStringLiteral("context"), prefix);
        }
        return tag.isEmpty() ? QString() : tag + QStringLiteral(": ") + sentence;
    }
    return sentence;
}

bool writePpm(const QString &path, const QImage &rgb888)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly)) {
        return false;
    }
    f.write("P6\n" + QByteArray::number(rgb888.width()) + ' ' + QByteArray::number(rgb888.height()) + "\n255\n");
    for (int y = 0; y < rgb888.height(); ++y) {
        f.write(reinterpret_cast<const char *>(rgb888.constScanLine(y)), qint64(rgb888.width()) * 3);
    }
    return f.flush();
}
}

void FitRun::stop()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->terminate(); // swz-fit ends the fitter with it
        QProcess *p = m_process;
        m_process = nullptr;
        connect(p, &QProcess::finished, p, &QObject::deleteLater);
        if (p->state() == QProcess::NotRunning) {
            p->deleteLater();
        }
    }
    m_dir.reset();
}

void FitRun::fail(const QString &refusal, const QString &partnerRefusal)
{
    m_dir.reset();
    Q_EMIT finished(false, refusal, partnerRefusal.isEmpty() ? refusal : partnerRefusal);
}

void FitRun::start(const QImage &square, const QStringList &ask)
{
    stop();
    m_steps.clear();
    m_stepLabels.clear();
    m_procedures.clear();
    m_pending.clear();
    m_done = false;
    m_refusedEnglish.clear();
    m_refusedLocalized.clear();
    m_receivedRefusalRecord = false;
    m_refusalCatalogue = {};
    m_seconds = 0;
    const QString path = program();
    if (path.isEmpty()) {
        fail(i18nc("@info", "The fit program (swz-fit) is not installed beside the editor, so no picture can be fitted. Install the package again."));
        return;
    }
    m_dir = std::make_unique<QTemporaryDir>();
    const QImage full = square.convertToFormat(QImage::Format_RGB888);
    // the fitter reads the whole at 512 pixels and its close-up marks on the full-size picture
    const QImage whole = full.width() > 512 ? full.scaled(512, 512, Qt::IgnoreAspectRatio, Qt::SmoothTransformation) : full;
    const QString wholePath = m_dir->filePath(QStringLiteral("whole.ppm")), fullPath = m_dir->filePath(QStringLiteral("full.ppm"));
    if (!m_dir->isValid() || !writePpm(wholePath, whole) || (full.width() > 512 && !writePpm(fullPath, full))) {
        fail(i18nc("@info", "The picture could not be written for the fitter: no room in the folder for temporary files."));
        return;
    }
    QStringList args = ask;
    const int glyphsAt = int(args.indexOf(QStringLiteral("--glyphs")));
    if (glyphsAt >= 0 && glyphsAt + 1 < args.size() && args.at(glyphsAt + 1) == QLatin1String("fitter")) {
        // glyph seeds: the fitter lays the picture's ink over the glyphs of this machine's fonts. Without a font
        // the fit that was asked for cannot be made, and it is not made without the seeds instead.
        QString why;
        if (!Fonts::self()->ensure(&why) || Fonts::self()->count() == 0) {
            if (why.isEmpty()) {
                why = i18nc("@info why no font is there; one whole sentence", "This machine's font folders hold no font the editor can read.");
            }
            fail(i18nc("@info %1 is the reason, one whole sentence in the person's language", "Glyph seeds were asked for, and the editor has no list of this machine's fonts. %1 Nothing was fitted. Fit with “Glyph seeds are placed by: Nobody”, or install fonts and choose “Look for Fonts Again” in the Glyphs panel.", why));
            return;
        }
        args << QStringLiteral("--font-index") << Fonts::indexPath() << QStringLiteral("--glyph-index") << Fonts::indexPath() + QStringLiteral(".glyphs");
    }
    if (full.width() > 512) {
        args << QStringLiteral("--full") << fullPath;
    }
    args << wholePath << m_dir->path();
    m_process = new QProcess(this);
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("SWZ_FIT_RECORDS"), QStringLiteral("1"));
    m_process->setProcessEnvironment(environment);
    m_process->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(m_process, &QProcess::readyReadStandardOutput, this, &FitRun::read);
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        ended(code, status == QProcess::CrashExit);
    });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_process->deleteLater();
            m_process = nullptr;
            fail(i18nc("@info", "The fit program (swz-fit) could not be started, so no picture can be fitted."));
        }
    });
    m_process->start(path, args);
}

void FitRun::read()
{
    m_pending += m_process->readAllStandardOutput();
    qsizetype end;
    while ((end = m_pending.indexOf('\n')) >= 0) {
        line(m_pending.left(end));
        m_pending.remove(0, end + 1);
    }
}

void FitRun::line(const QByteArray &l)
{
    auto fileBytes = [](const QByteArray &path) {
        QFile f(QString::fromLocal8Bit(path));
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    };
    if (l.startsWith("note-record ")) {
        QJsonObject record;
        const QString said = recordText(l.mid(12), &record);
        if (!said.isEmpty()) {
            Q_EMIT note(said, record);
        }
    } else if (l.startsWith("note ")) {
        Q_EMIT note(QString::fromUtf8(l.mid(5)), {});
    } else if (l.startsWith("step-label ")) {
        const qsizetype valueAt = l.indexOf(' ', 11);
        bool indexOK = false;
        if (valueAt > 11) {
            const int index = l.mid(11, valueAt - 11).toInt(&indexOK);
            const QString label = recordText(l.mid(valueAt + 1));
            if (indexOK && !label.isEmpty()) {
                m_stepLabels.insert(index, label);
            }
        }
    } else if (l.startsWith("step ")) {
        // step P K OPERATORS BYTES FILE LABEL
        const QList<QByteArray> w = l.split(' ');
        if (w.size() >= 6) {
            FitStep s;
            s.procedure = w.at(1).toInt();
            s.index = w.at(2).toInt();
            s.operators = w.at(3).toInt();
            s.bytes = w.at(4).toInt();
            s.script = fileBytes(w.at(5));
            s.label = m_stepLabels.take(s.index);
            if (s.label.isEmpty()) {
                s.label = QString::fromUtf8(w.mid(6).join(' '));
            }
            if (!s.script.isEmpty()) {
                m_steps << s;
                Q_EMIT step(s);
            }
        }
    } else if (l.startsWith("procedure ")) {
        // procedure P X Y SIDE FILE
        const QList<QByteArray> w = l.split(' ');
        if (w.size() >= 6) {
            FitProcedure p;
            p.index = w.at(1).toInt();
            p.x = w.at(2).toDouble();
            p.y = w.at(3).toDouble();
            p.side = w.at(4).toDouble();
            p.script = fileBytes(w.mid(5).join(' '));
            if (!p.script.isEmpty()) {
                m_procedures << p;
            }
        }
    } else if (l.startsWith("glyphs index ")) {
        Q_EMIT glyphIndexBeingMade(l.mid(13).trimmed().toInt());
    } else if (l.startsWith("glyphs placed ")) {
        const QList<QByteArray> w = l.mid(14).trimmed().split(' ');
        if (w.size() == 2) {
            Q_EMIT glyphSeedsPlaced(w.at(0).toInt(), w.at(1).toInt());
        }
    } else if (l.startsWith("done ")) {
        m_seconds = l.mid(5).toDouble();
        m_done = true;
    } else if (l.startsWith("refused-record ")) {
        m_receivedRefusalRecord = true;
        m_refusalCatalogue = {};
        m_refusedLocalized = recordText(l.mid(15), &m_refusalCatalogue);
        if (m_refusedLocalized.isEmpty()) {
            m_refusalCatalogue = {};
        }
    } else if (l.startsWith("refused ")) {
        m_refusedEnglish = QString::fromUtf8(l.mid(8));
    }
}

void FitRun::ended(int exitCode, bool crashed)
{
    read();
    QProcess *p = m_process;
    m_process = nullptr;
    p->deleteLater();
    if (crashed) {
        m_refusalCatalogue = {};
        fail(i18nc("@info", "The fit program ended on a fault of its own. It ran in a process of its own, so the project and the window are unharmed; nothing was placed."));
    } else if (!m_refusedLocalized.isEmpty()) {
        fail(i18nc("@info %1 is the fitter's own sentence", "The fit was not made. The fitter says: %1", m_refusedLocalized), m_refusedLocalized);
    } else if (!m_receivedRefusalRecord && !m_refusedEnglish.isEmpty()) {
        // the fitter's reason is its own sentence, in the words it was written in
        fail(i18nc("@info %1 is the fitter's own sentence", "The fit was not made. The fitter says: %1", m_refusedEnglish), m_refusedEnglish);
    } else if (exitCode != 0 || !m_done || m_procedures.isEmpty()) {
        fail(i18nc("@info %1 is a number", "The fit program ended without a procedure (exit status %1); nothing was placed.", exitCode));
    } else {
        m_dir.reset();
        Q_EMIT finished(true, QString(), QString());
    }
}
