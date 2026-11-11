// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "preview.h"
#include "core.h"

#include <KLocalizedString>
#include <KMessageWidget>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QLabel>
#include <QLineEdit>
#include <QPainter>
#include <QProcess>
#include <QStandardPaths>
#include <QVBoxLayout>
#include <cstring>

#include "config-stereowerkkzeug.h"

Preview::Preview(Document *doc, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
{
    auto *layout = new QVBoxLayout(this);
    m_message = new KMessageWidget(this);
    m_message->setObjectName(QStringLiteral("previewMessage"));
    m_message->setCloseButtonVisible(false);
    m_message->setWordWrap(true);
    m_message->hide();
    layout->addWidget(m_message);
    m_picture = new QLabel(this);
    m_picture->setObjectName(QStringLiteral("previewPicture"));
    m_picture->setAlignment(Qt::AlignCenter);
    m_picture->setMinimumSize(128, 128);
    m_picture->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Expanding);
    m_picture->setAccessibleName(i18nc("@info accessible name", "Picture of the selected operator"));
    layout->addWidget(m_picture, 1);
    m_facts = new QLabel(this);
    m_facts->setObjectName(QStringLiteral("previewFacts"));
    m_facts->setWordWrap(true);
    layout->addWidget(m_facts);
    m_sum = new QLineEdit(this);
    m_sum->setObjectName(QStringLiteral("previewChecksum"));
    m_sum->setReadOnly(true);
    m_sum->setToolTip(i18nc("@info:tooltip", "SHA-256 of the picture: its width and height, then every byte. The same procedure gives the same checksum on every system."));
    m_sum->setAccessibleName(i18nc("@info accessible name", "Checksum of the picture"));
    layout->addWidget(m_sum);

    m_limit.setSingleShot(true);
    connect(&m_limit, &QTimer::timeout, this, [this] {
        if (m_process) { // the time is up while an operator still runs: the process ends, and that is said
            m_stoppedByLimit = true;
            m_process->kill();
        }
    });
    m_soon.setSingleShot(true);
    m_soon.setInterval(0);
    connect(&m_soon, &QTimer::timeout, this, &Preview::start);
    connect(doc, &Document::changed, this, [this] {
        m_soon.start();
    });
}

Preview::~Preview()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(2000);
    }
}

QString Preview::drawProgram()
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

void Preview::setOperator(quint32 id)
{
    m_id = id;
    m_soon.start();
}

void Preview::setLimits(int memoryMb, double seconds)
{
    m_memoryMb = memoryMb;
    m_seconds = seconds;
    m_soon.start();
}

void Preview::setTextHandsOn(bool on)
{
    m_textHandsOn = on;
    m_soon.start();
}

void Preview::say(const QString &sentence)
{
    m_refusal = sentence;
    m_image = QImage();
    m_checksum.clear();
    m_picture->setPixmap(QPixmap());
    m_facts->clear();
    m_sum->clear();
    if (sentence.isEmpty()) {
        m_message->hide();
    } else {
        m_message->setMessageType(KMessageWidget::Error);
        m_message->setText(sentence);
        m_message->show();
    }
}

void Preview::start()
{
    if (m_process) { // a newer picture is wanted: the older drawing ends
        m_process->disconnect(this);
        m_process->kill();
        m_process->deleteLater();
        m_process = nullptr;
        m_limit.stop();
    }
    OpView op;
    if (m_id == 0 || !m_doc->op(m_id, &op)) {
        say(QString());
        m_facts->setText(m_doc->isOpen() ? i18nc("@info", "No operator is selected.") : QString());
        Q_EMIT settled();
        return;
    }
    QByteArray graph;
    QString refusal;
    if (!m_doc->packedGraph(m_id, &graph, &refusal)) {
        say(refusal);
        Q_EMIT settled();
        return;
    }
    const QString program = drawProgram();
    if (program.isEmpty()) {
        say(i18nc("@info", "The drawing program (swz-draw) is not installed beside the editor, so no picture can be drawn. Install the package again."));
        Q_EMIT settled();
        return;
    }
    QStringList args{QStringLiteral("--mb"), QString::number(m_memoryMb), QStringLiteral("--seconds"), QString::number(m_seconds, 'f', 3)};
    if (m_textHandsOn) {
        args << QStringLiteral("--text-hands-on");
    }
    m_stoppedByLimit = false;
    m_process = new QProcess(this);
    m_process->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        finished(code, status == QProcess::CrashExit);
    });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_process->deleteLater();
            m_process = nullptr;
            m_limit.stop();
            say(i18nc("@info", "The drawing program (swz-draw) could not be started, so no picture can be drawn."));
            Q_EMIT settled();
        }
    });
    m_process->start(program, args);
    m_process->write(graph);
    m_process->closeWriteChannel();
    m_limit.start(int(m_seconds * 1000) + 1000);
}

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

void Preview::finished(int exitCode, bool crashed)
{
    QProcess *p = m_process;
    m_process = nullptr;
    m_limit.stop();
    const QByteArray out = p->readAllStandardOutput();
    p->deleteLater();
    if (m_stoppedByLimit) {
        say(i18nc("@info", "The drawing was stopped: it ran longer than the limit of %1 seconds. The limit is in the settings.", QLocale().toString(m_seconds, 'f', 1)));
    } else if (crashed) {
        say(i18nc("@info", "The operator code crashed while drawing. It ran in a process of its own, so the project and the window are unharmed."));
    } else if (exitCode == 0 && out.startsWith("SWZP") && out.size() >= 36) {
        const quint32 w = u32(out, 4), h = u32(out, 8), ops = u32(out, 12), handedOn = u32(out, 16);
        double seconds = 0;
        std::memcpy(&seconds, out.constData() + 20, 8);
        if (qint64(out.size()) - 36 != qint64(w) * h * 4 || w == 0 || h == 0) {
            say(i18nc("@info", "The drawing program's answer is not a whole picture."));
        } else {
            say(QString());
            m_image = QImage(reinterpret_cast<const uchar *>(out.constData()) + 36, int(w), int(h), int(w) * 4, QImage::Format_RGBA8888).copy();
            QCryptographicHash hash(QCryptographicHash::Sha256);
            hash.addData(QByteArrayView(out.constData() + 4, 8)); // width and height, as `wz manifest` hashes them
            hash.addData(QByteArrayView(out.constData() + 36, out.size() - 36));
            m_checksum = QString::fromLatin1(hash.result().toHex());
            m_sum->setText(m_checksum);
            m_sum->setCursorPosition(0);
            QString facts = i18ncp("@info %2 width, %3 height, %4 seconds; %1 operators", "%2 × %3 pixels, %1 operator, %4 s", "%2 × %3 pixels, %1 operators, %4 s", int(ops), QString::number(w), QString::number(h), QLocale().toString(seconds, 'f', 3));
            if (handedOn != 0) {
                facts += QLatin1Char('\n') + i18ncp("@info", "%1 Text operator handed its input on undrawn: the Text operator comes with a later version.", "%1 Text operators handed their input on undrawn: the Text operator comes with a later version.", int(handedOn));
            }
            m_facts->setText(facts);
            showImage();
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
        say(number != 0 ? Core::sentence(number, values, english) : english);
    } else {
        say(i18nc("@info %1 is a number", "The drawing program ended without an answer (exit status %1).", exitCode));
    }
    Q_EMIT settled();
}

void Preview::setShowAlpha(bool on)
{
    m_showAlpha = on;
    showImage();
}

void Preview::showImage()
{
    if (m_image.isNull()) {
        return;
    }
    // Two ways to look at one picture, the person's choice (View menu). The colours as they are, as werkkzeug3's
    // own view shows a texture: many textures keep nothing in their alpha and would show as nothing through it.
    // Or through the alpha, over a checked ground. Whole pixels when the picture is enlarged.
    const QSize room = m_picture->size().boundedTo(QSize(1024, 1024));
    const QSize size = m_image.size().scaled(room, Qt::KeepAspectRatio);
    const Qt::TransformationMode mode = size.width() < m_image.width() ? Qt::SmoothTransformation : Qt::FastTransformation;
    if (!m_showAlpha) {
        m_picture->setPixmap(QPixmap::fromImage(m_image.convertToFormat(QImage::Format_RGBX8888).scaled(size, Qt::KeepAspectRatio, mode)));
        return;
    }
    QImage shown(size, QImage::Format_RGB32);
    QPainter p(&shown);
    const QColor a = palette().color(QPalette::Base), b = palette().color(QPalette::AlternateBase);
    for (int y = 0; y < size.height(); y += 8) {
        for (int x = 0; x < size.width(); x += 8) {
            p.fillRect(x, y, 8, 8, ((x / 8 + y / 8) & 1) ? a : b);
        }
    }
    p.drawImage(QPoint(0, 0), m_image.scaled(size, Qt::KeepAspectRatio, mode));
    p.end();
    m_picture->setPixmap(QPixmap::fromImage(shown));
}

void Preview::resizeEvent(QResizeEvent *event)
{
    QWidget::resizeEvent(event);
    showImage();
}
