// The window's proof. It drives the same window the person gets (the editor's own classes, no test doubles)
// inside a private compositor, takes pictures of the screen through KWin's ScreenShot2, and checks what it sees
// against things outside the window: the file's bytes, the core's reference table, the partner's own answers.
//
//   editor-proof SCENARIO FR_PUBLIC_DIR OUT_DIR [PARTNER_COMMAND...]
//
// Scenarios, each meant for a fresh session:
//   open-edit        open kkrieger.k, select, change a parameter, undo, redo, save as; the opened file is never
//                    written without the person's word
//   refusal          a damaged file is refused with the core's sentence (in the session's language)
//   partner-first    no way of working chosen: a partner connects, the question is asked with all three ways and
//                    none marked; the proof chooses "suggest only"; the partner's change waits; the person takes it
//   partner-apply    "apply and show": the partner's change is applied and the window goes to it
//   partner-suggest  "suggest only": the change waits in the panel; the person drops it
//   partner-ask      "ask each time": the person is asked at once and takes it
//   settings         the settings page offers the three ways again and keeps what is chosen there
//   socket-kept      a file of the person's has the socket's name: it is left alone, and the panel says so
//   socket-stale     a socket nobody answers on has the name: it is cleared, and the window listens
//   capture          only take a picture of the screen (OUT_DIR/capture.png, or OUT_DIR/NAME.png with a fourth word)
// PARTNER_COMMAND is the program that plays the partner (tests/sdk-partner.py under the official MCP SDK).
//
// Prints one line per check, "N checks passed, M failed" at the end; exit status 1 when one failed.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "document.h"
#include "mainwindow.h"
#include "pagecanvas.h"
#include "parampanel.h"
#include "partnershub.h"
#include "preview.h"

#include <KAboutData>
#include <KActionCollection>
#include <KConfigGroup>
#include <KLocalizedString>
#include <KMessageWidget>
#include <KSharedConfig>
#include <QAbstractButton>
#include <QApplication>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusUnixFileDescriptor>
#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QFileInfo>
#include <QSet>
#include <QStandardPaths>
#include <QDoubleSpinBox>
#include <QEventLoop>
#include <QFile>
#include <QImage>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QProcess>
#include <QPushButton>
#include <QRadioButton>
#include <QTest>
#include <QTextStream>
#include <QTimer>
#include <QTreeWidget>
#include <cstring>
#include <sys/socket.h>
#include <sys/un.h>
#include <thread>
#include <unistd.h>

#include <stereo_werkkzeug.h>

namespace
{
int passed = 0, failed = 0;
QString outDir;
QTextStream out(stdout);

void check(const QString &name, bool good, const QString &detail = QString())
{
    (good ? passed : failed)++;
    out << (good ? "ok    " : "FAIL  ") << name << (detail.isEmpty() ? QString() : QStringLiteral(": ") + detail.left(400)) << "\n";
    out.flush();
}

QString sha256(const QByteArray &bytes)
{
    return QString::fromLatin1(QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toHex());
}

QByteArray fileBytes(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

/// A picture of the screen as the compositor draws it (KWin's ScreenShot2), saved as OUT_DIR/NAME.png.
bool captureNow(const QString &name)
{
    int fds[2];
    if (pipe(fds) != 0) {
        return false;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/ScreenShot2"), QStringLiteral("org.kde.KWin.ScreenShot2"),
                                                       QStringLiteral("CaptureActiveScreen"));
    QVariantMap options{{QStringLiteral("native-resolution"), true}, {QStringLiteral("include-cursor"), false}};
    call << options << QVariant::fromValue(QDBusUnixFileDescriptor(fds[1]));
    ::close(fds[1]);
    QByteArray data;
    std::thread reader([&] { // KWin writes the picture before it answers
        char chunk[65536];
        ssize_t n;
        while ((n = ::read(fds[0], chunk, sizeof chunk)) > 0) {
            data.append(chunk, n);
        }
    });
    const QDBusMessage reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 30000);
    call = QDBusMessage(); // the message held a copy of the pipe's writing end; the reader sees the end only once it is gone
    reader.join();
    ::close(fds[0]);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        out << "capture " << name << ": " << reply.errorMessage() << "\n";
        return false;
    }
    const QVariantMap info = qdbus_cast<QVariantMap>(reply.arguments().constFirst());
    const int w = info.value(QStringLiteral("width")).toInt(), h = info.value(QStringLiteral("height")).toInt(), stride = info.value(QStringLiteral("stride")).toInt();
    const auto format = QImage::Format(info.value(QStringLiteral("format")).toInt());
    if (w <= 0 || h <= 0 || data.size() < qsizetype(stride) * h) {
        return false;
    }
    const QImage image(reinterpret_cast<const uchar *>(data.constData()), w, h, stride, format);
    const QImage rgb = image.convertToFormat(QImage::Format_RGB32);
    // a picture that is one colour all over is no witness
    bool flat = true;
    const QRgb first = rgb.pixel(0, 0);
    for (int y = 0; y < h && flat; y += 7) {
        for (int x = 0; x < w && flat; x += 7) {
            flat = rgb.pixel(x, y) == first;
        }
    }
    const bool saved = rgb.save(outDir + QLatin1Char('/') + name + QStringLiteral(".png"));
    qsizetype nonzero = 0;
    for (const char ch : std::as_const(data)) {
        nonzero += ch != 0;
    }
    out << "capture " << name << ".png " << w << "x" << h << " format " << int(format) << ", " << nonzero << " of " << data.size() << " bytes not zero" << (flat ? " FLAT" : "") << "\n";
    return saved && !flat;
}

/// The picture is taken by a second process while this one keeps drawing and answering the compositor: a
/// window whose program is stopped inside a call is not what the person sees.
bool capture(const QString &name)
{
    QTest::qWait(350); // what was just changed is on the screen
    QProcess taker;
    taker.setProcessChannelMode(QProcess::MergedChannels);
    taker.start(QCoreApplication::applicationFilePath(), {QStringLiteral("capture"), QStringLiteral("-"), outDir, name});
    QEventLoop loop;
    QObject::connect(&taker, &QProcess::finished, &loop, &QEventLoop::quit);
    QObject::connect(&taker, &QProcess::errorOccurred, &loop, &QEventLoop::quit);
    QTimer::singleShot(40000, &loop, &QEventLoop::quit);
    if (taker.state() != QProcess::NotRunning) {
        loop.exec();
    }
    out << QString::fromUtf8(taker.readAll());
    out.flush();
    return taker.state() == QProcess::NotRunning && taker.exitStatus() == QProcess::NormalExit && taker.exitCode() == 0;
}

/// Waits until `done` holds, with the window alive meanwhile.
bool waitFor(const std::function<bool()> &done, int ms = 30000)
{
    return QTest::qWaitFor(done, ms);
}

bool previewSettled(MainWindow *w, const std::function<bool()> &also = [] { return true; })
{
    QTest::qWait(60);
    return waitFor([&] {
        return !w->preview()->busy() && also();
    });
}

/// The first HSCB operator above the named texture, found by walking the inputs.
quint32 findOp(Document *doc, const QString &texture, const QString &wantedClass, quint32 *textureId)
{
    const quint32 n = doc->info().ops;
    quint32 start = 0;
    for (quint32 i = 0; i < n && start == 0; ++i) {
        swz_op_info_t o;
        if (swz_op_at(doc->handle(), i, &o) == 0 && QString::fromLatin1(o.name, o.name_len) == texture) {
            start = o.id;
        }
    }
    *textureId = start;
    QList<quint32> queue{start};
    QSet<quint32> seen;
    while (!queue.isEmpty()) {
        const quint32 id = queue.takeFirst();
        if (id == 0 || seen.contains(id)) {
            continue;
        }
        seen.insert(id);
        OpView op;
        if (doc->op(id, &op) && op.className == wantedClass) {
            return id;
        }
        queue += doc->inputs(id);
    }
    return 0;
}

/// Runs `trigger`, which opens a modal dialog, and `inside` once that dialog is up.
void withModal(const std::function<void()> &trigger, const std::function<void(QWidget *)> &inside)
{
    bool handled = false;
    auto *timer = new QTimer;
    QObject::connect(timer, &QTimer::timeout, [&, timer] {
        if (QWidget *modal = QApplication::activeModalWidget()) {
            timer->stop();
            handled = true;
            inside(modal);
        }
    });
    timer->start(100);
    trigger();
    timer->stop();
    timer->deleteLater();
    check(QStringLiteral("a dialog came up and was answered"), handled);
}

QAbstractButton *buttonWithText(QWidget *dialog, const QString &text)
{
    const auto buttons = dialog->findChildren<QAbstractButton *>();
    for (QAbstractButton *b : buttons) {
        if (QString(b->text()).remove(QLatin1Char('&')) == text) {
            return b;
        }
    }
    return nullptr;
}

QString referenceChecksum(const QString &fr, const QString &texture)
{
    QFile f(QStringLiteral(SWZ_REFERENCE_TABLE));
    Q_UNUSED(fr);
    if (!f.open(QIODevice::ReadOnly)) {
        return QString();
    }
    while (!f.atEnd()) {
        const QList<QByteArray> cols = f.readLine().trimmed().split('\t');
        if (cols.size() >= 4 && QString::fromLatin1(cols[3]) == texture) {
            return QString::fromLatin1(cols[0]);
        }
    }
    return QString();
}

const QString texture = QStringLiteral("f.wall.bricks.01");

int openEdit(MainWindow *w, const QString &fr)
{
    const QString original = fr + QStringLiteral("/werkkzeug3/data/kkrieger.k");
    const QByteArray originalBytes = fileBytes(original);
    // a copy of its own, so that "the opened file" can be watched without touching Farbrausch's tree
    const QString opened = outDir + QStringLiteral("/opened.k");
    QFile::remove(opened);
    QFile::copy(original, opened);
    check(QStringLiteral("kkrieger.k opens"), w->openUrl(QUrl::fromLocalFile(opened)));
    const swz_doc_info_t info = w->document()->info();
    check(QStringLiteral("the project is the one the core reads: version 13, 217 pages, 29347 operators"), info.version == 13 && info.pages == 217 && info.ops == 29347,
          QStringLiteral("%1, %2, %3").arg(info.version).arg(info.pages).arg(info.ops));
    check(QStringLiteral("the page list shows every page by its name"), w->pageList()->count() == 217 && w->pageList()->item(0)->text() == w->document()->pageName(0), w->pageList()->item(0)->text());
    check(QStringLiteral("the canvas shows the first page (which has no operators in this project)"), w->canvas()->page() == 0 && w->canvas()->opCount() == w->document()->pageOps(0).size(), QString::number(w->canvas()->opCount()));
    check(QStringLiteral("picture: the project open"), capture(QStringLiteral("01-open")));

    quint32 textureId = 0;
    const quint32 hscb = findOp(w->document(), texture, QStringLiteral("HSCB"), &textureId);
    check(QStringLiteral("the texture and an HSCB operator above it are found"), textureId != 0 && hscb != 0);

    // the named texture: selected by a click on the canvas, its picture is the reference table's
    OpView named;
    w->document()->op(textureId, &named);
    w->pageList()->setCurrentRow(int(named.page));
    QTest::qWait(100);
    check(QStringLiteral("choosing a page in the list shows it and its operators"), w->canvas()->page() == int(named.page) && w->canvas()->opCount() == w->document()->pageOps(int(named.page)).size() && w->canvas()->opCount() > 0,
          QString::number(w->canvas()->opCount()));
    QTest::mouseClick(w->canvas(), Qt::LeftButton, Qt::NoModifier, w->canvas()->opRect(textureId).center());
    check(QStringLiteral("a click on an operator selects it"), w->canvas()->selected() == textureId);
    check(QStringLiteral("the preview draws"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }), w->preview()->refusal());
    const QString want = referenceChecksum(fr, texture);
    check(QStringLiteral("the preview's checksum is the reference table's for %1").arg(texture), !want.isEmpty() && w->preview()->checksum() == want, w->preview()->checksum());
    check(QStringLiteral("picture: the named texture selected"), capture(QStringLiteral("02-texture-selected")));

    // the HSCB above it: the panel is made from the table
    w->canvas()->select(hscb);
    QTest::qWait(100);
    QStringList labels;
    const auto fields = w->panel()->widget()->findChildren<QDoubleSpinBox *>();
    for (const QDoubleSpinBox *s : fields) {
        labels << s->accessibleName();
    }
    labels.sort();
    check(QStringLiteral("the panel has werkkzeug3's four lines for HSCB"), labels == QStringList{QStringLiteral("Brightness"), QStringLiteral("Contrast"), QStringLiteral("Hue"), QStringLiteral("Saturation")}, labels.join(QLatin1Char(' ')));
    auto *brightness = w->panel()->widget()->findChild<QDoubleSpinBox *>(QStringLiteral("field_Brightness_0"));
    check(QStringLiteral("Brightness has the panel's own range, 0 to 64"), brightness && brightness->minimum() == 0 && brightness->maximum() == 64,
          brightness ? QStringLiteral("%1..%2").arg(brightness->minimum()).arg(brightness->maximum()) : QString());
    check(QStringLiteral("the preview draws the HSCB"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }), w->preview()->refusal());
    const QString before = w->preview()->checksum();
    const double oldValue = brightness ? brightness->value() : 0;
    w->preview()->image().save(outDir + QStringLiteral("/picture-before.png"));
    check(QStringLiteral("picture: the operator selected, before the change"), capture(QStringLiteral("03-before")));

    // the person types a new value
    if (brightness) {
        brightness->setFocus();
        brightness->selectAll();
        QTest::keyClicks(brightness, QLocale().toString(oldValue * 0.5, 'f', 3));
        QTest::keyClick(brightness, Qt::Key_Return);
    }
    check(QStringLiteral("the picture changes with the parameter"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != before; }), w->preview()->checksum());
    const QString after = w->preview()->checksum();
    w->preview()->image().save(outDir + QStringLiteral("/picture-after.png"));
    const QList<StepView> journal = w->document()->journal();
    check(QStringLiteral("the journal has the step with the person as its author"), journal.size() == 1 && !journal[0].partner && journal[0].author == w->document()->personName() && journal[0].applied,
          journal.isEmpty() ? QString() : journal[0].author + QStringLiteral(": ") + journal[0].label);
    auto *tree = w->findChild<QTreeWidget *>(QStringLiteral("journal"));
    check(QStringLiteral("the journal's panel shows it"), tree && tree->topLevelItemCount() == 1 && tree->topLevelItem(0)->text(1) == w->document()->personName(), tree && tree->topLevelItemCount() ? tree->topLevelItem(0)->text(2) : QString());
    check(QStringLiteral("the window says the project is changed"), w->modified());
    check(QStringLiteral("picture: after the change"), capture(QStringLiteral("04-changed")));

    // undo, redo
    w->actionCollection()->action(QStringLiteral("edit_undo"))->trigger();
    check(QStringLiteral("undone, the picture is the first one"), previewSettled(w, [&] { return w->preview()->checksum() == before; }), w->preview()->checksum());
    QByteArray bytes;
    QString refusal;
    w->document()->write(&bytes, &refusal);
    check(QStringLiteral("undone, the project's bytes are the opened file's"), sha256(bytes) == sha256(originalBytes));
    check(QStringLiteral("undone, the panel shows the old value"), brightness && qAbs(brightness->value() - oldValue) < 1e-4, brightness ? QString::number(brightness->value()) : QString());
    check(QStringLiteral("picture: undone"), capture(QStringLiteral("05-undone")));
    w->actionCollection()->action(QStringLiteral("edit_redo"))->trigger();
    check(QStringLiteral("done again, the picture is the changed one"), previewSettled(w, [&] { return w->preview()->checksum() == after; }), w->preview()->checksum());
    out << "checksums: before " << before << " after " << after << "\n";

    // Save on the opened file asks first; "Cancel" leaves the file as it was
    withModal([&] { w->fileSave(); }, [&](QWidget *dialog) {
        check(QStringLiteral("picture: Save asks before writing over the opened file"), capture(QStringLiteral("06-write-over-question")));
        if (auto *box = dialog->findChild<QDialogButtonBox *>()) {
            box->button(QDialogButtonBox::Cancel)->click();
        } else {
            dialog->close();
        }
    });
    check(QStringLiteral("after Cancel the opened file is untouched"), sha256(fileBytes(opened)) == sha256(originalBytes));
    // Save As to a new name (the dialog's own part is the desktop's; the writing behind it is the window's)
    const QString savedAs = outDir + QStringLiteral("/saved-as.k");
    QFile::remove(savedAs);
    check(QStringLiteral("save as writes the new file"), w->writeTo(QUrl::fromLocalFile(savedAs)));
    w->document()->write(&bytes, &refusal);
    check(QStringLiteral("the saved file holds the project as it stands"), sha256(fileBytes(savedAs)) == sha256(bytes) && sha256(bytes) != sha256(originalBytes));
    check(QStringLiteral("the opened file is still untouched"), sha256(fileBytes(opened)) == sha256(originalBytes));
    check(QStringLiteral("the window now saves to the new name and is unchanged"), w->url() == QUrl::fromLocalFile(savedAs) && !w->modified());
    // the saved file reads back, and the core draws the changed picture from it
    Document again;
    check(QStringLiteral("the saved file opens again"), again.open(fileBytes(savedAs), &refusal), refusal);
    // with the person's word the opened file is written
    w->openUrl(QUrl::fromLocalFile(opened));
    w->canvas()->select(hscb);
    QTest::qWait(100);
    brightness = w->panel()->widget()->findChild<QDoubleSpinBox *>(QStringLiteral("field_Brightness_0"));
    if (brightness) {
        brightness->setFocus();
        brightness->selectAll();
        QTest::keyClicks(brightness, QLocale().toString(oldValue * 0.5, 'f', 3));
        QTest::keyClick(brightness, Qt::Key_Return);
    }
    withModal([&] { w->fileSave(); }, [&](QWidget *dialog) {
        if (QAbstractButton *b = buttonWithText(dialog, i18nc("@action:button", "Write Over It"))) {
            b->click();
        } else {
            dialog->close();
        }
    });
    check(QStringLiteral("with the person's word the opened file is written"), sha256(fileBytes(opened)) == sha256(fileBytes(savedAs)));
    previewSettled(w);
    return 0;
}

int refusal(MainWindow *w, const QString &fr)
{
    const QByteArray good = fileBytes(fr + QStringLiteral("/werkkzeug3/data/kkrieger.k"));
    const QString damaged = outDir + QStringLiteral("/damaged.k");
    QFile f(damaged);
    if (f.open(QIODevice::WriteOnly)) {
        f.write(good.left(good.size() / 3)); // the file ends in the middle
        f.close();
    }
    QString said;
    withModal([&] { check(QStringLiteral("a damaged file is not opened"), !w->openUrl(QUrl::fromLocalFile(damaged))); }, [&](QWidget *dialog) {
        const auto labels = dialog->findChildren<QLabel *>();
        for (const QLabel *l : labels) {
            if (l->text().size() > said.size()) {
                said = l->text();
            }
        }
        check(QStringLiteral("picture: the refusal"), capture(QStringLiteral("refusal")));
        if (auto *box = dialog->findChild<QDialogButtonBox *>()) {
            box->button(QDialogButtonBox::Ok)->click();
        } else {
            dialog->close();
        }
    });
    out << "said: " << said << "\n";
    // what the core itself says, in English, for the comparison a script makes
    swz_doc *d = swz_open_k(reinterpret_cast<const uint8_t *>(good.constData()), size_t(good.size() / 3));
    out << "core: " << (d ? "opened" : swz_message()) << " (sentence " << swz_message_number() << ")\n";
    check(QStringLiteral("the core refused the same bytes with a numbered sentence"), d == nullptr && swz_message_number() != 0);
    check(QStringLiteral("the window shows a sentence"), said.size() > 20, said);
    check(QStringLiteral("nothing is open"), !w->document()->isOpen());
    return 0;
}

int partner(MainWindow *w, const QString &fr, const QString &scenario, const QStringList &command)
{
    const QString original = fr + QStringLiteral("/werkkzeug3/data/kkrieger.k");
    check(QStringLiteral("kkrieger.k opens"), w->openUrl(QUrl::fromLocalFile(original)));
    check(QStringLiteral("the window holds the partners' socket"), w->partners()->listening(), w->partners()->socketPath());
    const QFileInfo socketInfo(w->partners()->socketPath());
    check(QStringLiteral("the socket is the person's alone"), (socketInfo.permissions() & (QFile::ReadGroup | QFile::WriteGroup | QFile::ReadOther | QFile::WriteOther)) == 0);
    quint32 textureId = 0;
    const quint32 hscb = findOp(w->document(), texture, QStringLiteral("HSCB"), &textureId);
    w->canvas()->select(textureId);
    check(QStringLiteral("the preview draws the texture"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }), w->preview()->refusal());
    const QString before = w->preview()->checksum();
    QString windowAfter;
    w->canvas()->select(0); // the window is elsewhere when the partner comes

    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    args << w->partners()->socketPath() << scenario;
    partnerProcess.start(command.constFirst(), args);
    check(QStringLiteral("the partner starts"), partnerProcess.waitForStarted(10000));
    auto partnerDone = [&] {
        return partnerProcess.state() == QProcess::NotRunning;
    };

    if (scenario == QLatin1String("partner-first")) {
        check(QStringLiteral("no way of working is kept at the start"), w->partners()->mode() == SWZ_MODE_NOT_CHOSEN);
        check(QStringLiteral("the question comes up when the partner connects"), waitFor([&] { return w->partners()->modeDialog() != nullptr && w->partners()->modeDialog()->isVisible(); }));
        QDialog *dialog = w->partners()->modeDialog();
        const auto radios = dialog ? dialog->findChildren<QRadioButton *>() : QList<QRadioButton *>();
        bool none = true;
        for (const QRadioButton *r : radios) {
            none = none && !r->isChecked();
        }
        check(QStringLiteral("all three ways are offered and none is marked beforehand"), radios.size() == 3 && none);
        auto *okButton = dialog ? dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok) : nullptr;
        check(QStringLiteral("OK cannot be pressed before a way is chosen"), okButton && !okButton->isEnabled());
        check(QStringLiteral("picture: the first-time question"), capture(QStringLiteral("10-first-question")));
        QTest::qWait(1500); // the partner tries a change meanwhile: it is refused, nothing is assumed
        check(QStringLiteral("while the question is open nothing of the partner's is in the journal"), w->document()->journal().isEmpty());
        if (auto *radio = dialog ? dialog->findChild<QRadioButton *>(QStringLiteral("mode2")) : nullptr) {
            radio->click();
        }
        if (okButton) {
            okButton->click();
        }
        check(QStringLiteral("the choice is kept: suggest only"), w->partners()->mode() == SWZ_MODE_SUGGEST_ONLY);
        const QString rc = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/stereowerkkzeugrc");
        check(QStringLiteral("it is in the settings file the partners' server reads: [Partners] Mode=SuggestOnly"), fileBytes(rc).contains("[Partners]") && fileBytes(rc).contains("Mode=SuggestOnly"), rc);
    }
    if (scenario == QLatin1String("partner-first") || scenario == QLatin1String("partner-suggest")) {
        check(QStringLiteral("the partner's change waits as a suggestion"), waitFor([&] { return w->document()->suggestionWaits(); }, 60000));
        auto *box = w->partners()->panel()->findChild<QWidget *>(QStringLiteral("partnersSuggestion"));
        auto *text = w->partners()->panel()->findChild<QLabel *>(QStringLiteral("partnersSuggestionText"));
        check(QStringLiteral("the panel shows who wants what"), box && box->isVisible() && text && text->text().contains(QStringLiteral("sdk-partner")), text ? text->text() : QString());
        w->canvas()->select(textureId);
        check(QStringLiteral("while it waits the picture is the first one"), previewSettled(w, [&] { return w->preview()->checksum() == before; }), w->preview()->checksum());
        check(QStringLiteral("picture: the suggestion waits"), capture(scenario == QLatin1String("partner-first") ? QStringLiteral("11-suggestion-waits") : QStringLiteral("30-suggestion-waits")));
        if (scenario == QLatin1String("partner-first")) {
            w->partners()->panel()->findChild<QPushButton *>(QStringLiteral("partnersTake"))->click();
            check(QStringLiteral("taken by the person, the picture is another"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != before; }), w->preview()->checksum());
            const QList<StepView> j = w->document()->journal();
            check(QStringLiteral("the journal's step is the partner's, applied"), j.size() == 1 && j[0].partner && j[0].author == QLatin1String("sdk-partner") && j[0].applied, j.isEmpty() ? QString() : j[0].author);
            check(QStringLiteral("picture: the suggestion taken by the person"), capture(QStringLiteral("12-suggestion-taken")));
        } else {
            w->partners()->panel()->findChild<QPushButton *>(QStringLiteral("partnersDrop"))->click();
            QByteArray bytes;
            QString refusalText;
            w->document()->write(&bytes, &refusalText);
            check(QStringLiteral("dropped by the person, the project is the opened file's bytes and the journal is empty"), sha256(bytes) == sha256(fileBytes(original)) && w->document()->journal().isEmpty());
            check(QStringLiteral("picture: the suggestion dropped"), capture(QStringLiteral("31-suggestion-dropped")));
        }
    } else if (scenario == QLatin1String("partner-apply")) {
        check(QStringLiteral("the partner's step is applied"), waitFor([&] { return w->document()->appliedSteps() == 1; }, 60000));
        check(QStringLiteral("the window went to the operator the partner changed"), waitFor([&] { return w->canvas()->selected() == hscb; }), QString::number(w->canvas()->selected()));
        check(QStringLiteral("picture: the partner's change applied and shown"), capture(QStringLiteral("20-applied-and-shown")));
        w->canvas()->select(textureId);
        check(QStringLiteral("the texture's picture is another"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != before; }), w->preview()->checksum());
        windowAfter = w->preview()->checksum();
        const QList<StepView> j = w->document()->journal();
        check(QStringLiteral("the journal's step is the partner's"), j.size() == 1 && j[0].partner && j[0].author == QLatin1String("sdk-partner"), j.isEmpty() ? QString() : j[0].author);
        check(QStringLiteral("the window says who changed what"), w->messageWidget()->isVisible() && w->messageWidget()->text().contains(QStringLiteral("sdk-partner")), w->messageWidget()->text());
        w->actionCollection()->action(QStringLiteral("edit_undo"))->trigger();
        check(QStringLiteral("the person undoes it like any other step"), previewSettled(w, [&] { return w->preview()->checksum() == before; }), w->preview()->checksum());
    } else if (scenario == QLatin1String("partner-ask")) {
        w->canvas()->select(textureId);
        // The question is asked inside the partner's call, in a dialog of its own; the person answers there. The
        // proof's person watches for it from a timer, since this function stands still while the dialog is up.
        bool asked = false, pictured = false, partnerWaited = false;
        QTimer person;
        QObject::connect(&person, &QTimer::timeout, [&] {
            QDialog *dialog = w->partners()->askDialog();
            if (asked || !dialog || !dialog->isVisible()) {
                return;
            }
            asked = true;
            person.stop();
            pictured = capture(QStringLiteral("40-partner-asks"));
            partnerWaited = !partnerDone();
            dialog->findChild<QPushButton *>(QStringLiteral("askTake"))->click();
        });
        person.start(100);
        check(QStringLiteral("the person is asked at once"), waitFor([&] { return asked && w->partners()->askDialog() == nullptr; }, 60000));
        check(QStringLiteral("picture: the partner asks"), pictured);
        check(QStringLiteral("the partner's call waited for the answer"), partnerWaited);
        check(QStringLiteral("taken, the picture is another"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != before; }), w->preview()->checksum());
        const QList<StepView> j = w->document()->journal();
        check(QStringLiteral("the journal's step is the partner's, applied"), j.size() == 1 && j[0].partner && j[0].author == QLatin1String("sdk-partner") && j[0].applied, j.isEmpty() ? QString() : j[0].author);
        check(QStringLiteral("picture: taken"), capture(QStringLiteral("41-taken")));
    }
    check(QStringLiteral("the partner ends"), waitFor(partnerDone, 60000));
    const QByteArray answer = partnerProcess.readAllStandardOutput();
    QFile record(outDir + QLatin1Char('/') + scenario + QStringLiteral(".partner.json"));
    if (record.open(QIODevice::WriteOnly)) {
        record.write(answer);
        record.close();
    }
    const QJsonObject said = QJsonDocument::fromJson(answer).object();
    check(QStringLiteral("the partner's own record ends well"), partnerProcess.exitCode() == 0 && said.value(QLatin1String("failed")).toInt(-1) == 0,
          QStringLiteral("exit %1, %2").arg(partnerProcess.exitCode()).arg(QString::fromUtf8(answer.left(300))));
    // the partner drew the texture through its own tools before any change: the window's "before" is that picture
    if (!windowAfter.isEmpty()) {
        check(QStringLiteral("the partner's checksum of the texture after its change is the window's"), said.value(QLatin1String("after")).toString() == windowAfter, said.value(QLatin1String("after")).toString());
    }
    check(QStringLiteral("the partner's checksum of the texture before is the window's"), said.value(QLatin1String("before")).toString() == before, said.value(QLatin1String("before")).toString());
    check(QStringLiteral("Farbrausch's file was never written"), sha256(fileBytes(original)) == said.value(QLatin1String("file_sha256")).toString());
    return 0;
}
}

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("stereowerkkzeug");
    KAboutData about(QStringLiteral("stereowerkkzeug"), QStringLiteral("Stereo Werkkzeug"), QStringLiteral("proof"));
    KAboutData::setApplicationData(about);
    const QStringList args = app.arguments();
    if (args.size() < 4) {
        out << "usage: editor-proof SCENARIO FR_PUBLIC_DIR OUT_DIR [PARTNER_COMMAND...]\n";
        return 2;
    }
    const QString scenario = args[1], fr = args[2];
    outDir = args[3];
    QDir().mkpath(outDir);
    if (scenario == QLatin1String("capture")) {
        const bool good = captureNow(args.size() > 4 ? args[4] : QStringLiteral("capture"));
        out.flush();
        return good ? 0 : 1;
    }
    if (scenario == QLatin1String("partner-apply") || scenario == QLatin1String("partner-suggest") || scenario == QLatin1String("partner-ask")) {
        // the person's kept choice, as the question would have written it
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Partners"));
        group.writeEntry("Mode", scenario == QLatin1String("partner-apply") ? "ApplyAndShow" : scenario == QLatin1String("partner-suggest") ? "SuggestOnly" : "AskEachTime");
        group.sync();
    }
    const QString socketPath = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/stereo-werkkzeug.sock");
    if (scenario == QLatin1String("socket-kept")) {
        // something of the person's has the socket's name: it is not this program's to remove
        QFile f(socketPath);
        if (f.open(QIODevice::WriteOnly)) {
            f.write("the person's own file\n");
            f.close();
        }
    }
    if (scenario == QLatin1String("socket-stale")) {
        // a socket nobody answers on, as a window ended by force leaves it
        const QByteArray path = QFile::encodeName(socketPath);
        sockaddr_un address{};
        address.sun_family = AF_UNIX;
        std::strncpy(address.sun_path, path.constData(), sizeof address.sun_path - 1);
        const int fd = ::socket(AF_UNIX, SOCK_STREAM, 0);
        if (fd >= 0) {
            ::bind(fd, reinterpret_cast<const sockaddr *>(&address), sizeof address);
            ::close(fd);
        }
    }
    auto *window = new MainWindow;
    window->resize(1240, 760);
    window->show();
    if (!QTest::qWaitForWindowExposed(window, 20000)) {
        out << "the window never appeared\n";
        return 2;
    }
    if (scenario == QLatin1String("open-edit")) {
        openEdit(window, fr);
    } else if (scenario == QLatin1String("refusal")) {
        refusal(window, fr);
    } else if (scenario == QLatin1String("socket-kept")) {
        check(QStringLiteral("the window does not listen where the person's file is"), !window->partners()->listening());
        check(QStringLiteral("the person's file is as it was"), fileBytes(socketPath) == "the person's own file\n");
        const auto notes = window->partners()->panel()->findChildren<KMessageWidget *>();
        check(QStringLiteral("the panel says why partners cannot reach this window"), !notes.isEmpty() && notes.constFirst()->isVisible() && notes.constFirst()->text().contains(socketPath),
              notes.isEmpty() ? QString() : notes.constFirst()->text());
        check(QStringLiteral("picture: the socket's name is taken"), capture(QStringLiteral("50-socket-kept")));
    } else if (scenario == QLatin1String("settings")) {
        // the settings page offers the same three ways again, and "no choice"
        check(QStringLiteral("nothing is kept at the start"), window->partners()->mode() == SWZ_MODE_NOT_CHOSEN);
        window->configure();
        QDialog *dialog = nullptr;
        check(QStringLiteral("the settings open"), waitFor([&] { return (dialog = window->findChild<QDialog *>(QStringLiteral("settingsDialog"))) != nullptr && dialog->isVisible(); }, 10000));
        if (dialog) {
            int ways = 0;
            for (int m = 1; m <= 3; ++m) {
                ways += dialog->findChild<QRadioButton *>(QStringLiteral("settingsMode%1").arg(m)) != nullptr;
            }
            auto *none = dialog->findChild<QRadioButton *>(QStringLiteral("settingsMode0"));
            check(QStringLiteral("all three ways are offered, and none of them is marked"), ways == 3 && none && none->isChecked());
            check(QStringLiteral("picture: the settings page"), capture(QStringLiteral("60-settings")));
            dialog->findChild<QRadioButton *>(QStringLiteral("settingsMode3"))->click();
            dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Apply)->click();
            const QString rc = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/stereowerkkzeugrc");
            check(QStringLiteral("the choice made there is kept: ask each time"), window->partners()->mode() == SWZ_MODE_ASK_EACH_TIME && fileBytes(rc).contains("Mode=AskEachTime"));
            dialog->findChild<QRadioButton *>(QStringLiteral("settingsMode0"))->click();
            dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok)->click();
            check(QStringLiteral("\"no choice\" takes it back: nothing is kept"), window->partners()->mode() == SWZ_MODE_NOT_CHOSEN && !fileBytes(rc).contains("Mode="));
        }
    } else if (scenario == QLatin1String("socket-stale")) {
        check(QStringLiteral("a socket nobody answers on is cleared, and the window listens"), window->partners()->listening() && QFileInfo::exists(socketPath), window->partners()->socketPath());
    } else if (scenario.startsWith(QLatin1String("partner-"))) {
        partner(window, fr, scenario, args.mid(4));
    } else {
        out << "no scenario " << scenario << "\n";
        return 2;
    }
    out << passed << " checks passed, " << failed << " failed\n";
    out.flush();
    delete window;
    return failed ? 1 : 0;
}
