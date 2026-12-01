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
//   build            from an empty page to a named texture, by real input events only (the compositor's fake input):
//                    new, the operator list's search, drag onto the page, the rules shown while dragging, a refused
//                    place said, move, widen across two inputs, bypass, hide, name, link, unlink, remove, pages
//                    added, named and removed, undo back to the empty project's bytes, redo, the save and open dialogs
//   look             the preview pinned and following, pixel for pixel, larger, three by three, time and size, and
//                    the second preview with the two sides of a step
//   examples         the three starting projects, each opened from the menu; none has a file; Save asks for a name
//   show-apply       "apply and show": the partner's change marked on the page, before and after side by side, undone
//   show-suggest     "suggest only": the suggestion marked, the picture as it is and as it would be, taken
//   show-drop        the same, dropped
//   show-ask         "ask each time": the question shows the two pictures
//   partner-draws    a partner draws every texture of the largest page while the person works: the window's
//                    longest standstill is measured
//   desktop          the program's icon and the type of werkkzeug3's project files, from the installed files
//   preview-room     the preview's picture stays inside the room its layout gives it and never covers the line of
//                    facts under it: the texture itself and each "Show the Picture On" choice, 3D on and off, at the
//                    session's scale and screen size, measured in the window and in the compositor's picture
//   capture          only take a picture of the screen (OUT_DIR/capture.png, or OUT_DIR/NAME.png with a fourth word)
// PARTNER_COMMAND is the program that plays the partner (tests/sdk-partner.py under the official MCP SDK).
//
// Prints one line per check, "N checks passed, M failed" at the end; exit status 1 when one failed.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "compareview.h"
#include "core.h"
#include "document.h"
#include "fittool.h"
#include "fitoptions.h"
#include "mainwindow.h"
#include "oppalette.h"
#include "pagecanvas.h"
#include "pictureview.h"
#include "realinput.h"
#include "parampanel.h"
#include "partnershub.h"
#include "preview.h"

#include <KAboutData>
#include <KActionCollection>
#include <KConfigGroup>
#include <KLocalizedString>
#include <KMessageWidget>
#include <KSelectAction>
#include <KSharedConfig>
#include <KToggleAction>
#include <QAbstractButton>
#include <QApplication>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusUnixFileDescriptor>
#include <QDialog>
#include <cmath>
#include <QImageReader>
#include <QDialogButtonBox>
#include <QDir>
#include <QFileInfo>
#include <QSet>
#include <QStandardPaths>
#include <QDockWidget>
#include <QDoubleSpinBox>
#include <QElapsedTimer>
#include <QFileDialog>
#include <QInputDialog>
#include <QMenu>
#include <QMenuBar>
#include <QMimeDatabase>
#include <QLayout>
#include <QScrollArea>
#include <QScrollBar>
#include <QToolButton>
#include <QTreeWidgetItem>
#include <QEventLoop>
#include <QFile>
#include <QImage>
#include <QDirIterator>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QGroupBox>
#include <QPlainTextEdit>
#include <QProcess>
#include <QProgressBar>
#include <QComboBox>
#include <QCheckBox>
#include <QPushButton>
#include <QScrollBar>
#include <QRadioButton>
#include <QRegularExpression>
#include <QTest>
#include <QTextStream>
#include <QThread>
#include <QTimer>
#include <QTreeWidget>
#include <cstring>
#include <sys/socket.h>
#include <sys/un.h>
#include <thread>
#include <unistd.h>

#include <stereo_werkkzeug_front.h>

#include "fonts.h"
#include "glyphbrowser.h"
#include "photograph.h"
#include <QCryptographicHash>
#include <QInputDialog>
#include <QListWidget>
#include <QStandardItemModel>
#include <QToolButton>
#include <stereo-layer/depthsettings.h>
#include "stereoarea.h"
#include "stereopanel.h"
#include <KMessageWidget>
#include <KSelectAction>
#include <KToggleAction>
#include <QCheckBox>
#include <QComboBox>
#include <QPushButton>
#include <QScrollBar>
#include <QDockWidget>
#include <QLabel>
#include <QMenu>
#include <QStandardPaths>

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


// ---- milestone 5: the person builds in the window, by real input ------------------------------------------------------

/// A picture of the screen from inside the input's own thread (the window's thread keeps turning).
bool captureInThread(const QString &name)
{
    QThread::msleep(350);
    QProcess taker;
    taker.setProcessChannelMode(QProcess::MergedChannels);
    taker.start(QCoreApplication::applicationFilePath(), {QStringLiteral("capture"), QStringLiteral("-"), outDir, name});
    const bool done = taker.waitForFinished(40000);
    const QByteArray said = taker.readAll();
    onWindow([&] {
        out << QString::fromUtf8(said);
        out.flush();
    });
    return done && taker.exitStatus() == QProcess::NormalExit && taker.exitCode() == 0;
}

QString docSum(Document *doc)
{
    QByteArray bytes;
    QString refusal;
    return doc->write(&bytes, &refusal) ? sha256(bytes) : QStringLiteral("refused: ") + refusal;
}

QPoint cellPoint(PageCanvas *canvas, int x, int y, int width)
{
    return canvas->mapToGlobal(canvas->placeRect(x, y, width).center());
}

/// The operator of the shown page that stands at a cell, or 0.
quint32 opAtCell(MainWindow *w, int x, int y)
{
    const QList<OpView> ops = w->document()->pageOps(w->canvas()->page());
    for (const OpView &op : ops) {
        if (op.y == y && op.x <= x && x < op.x + op.width) {
            return op.id;
        }
    }
    return 0;
}

OpView opOf(Document *doc, quint32 id)
{
    OpView v;
    doc->op(id, &v);
    return v;
}

/// The person types into the search line of the operator list and sees it narrow.
void searchFor(MainWindow *w, const QString &word)
{
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            p = w->palette()->searchLine()->mapToGlobal(QPoint(30, w->palette()->searchLine()->height() / 2));
        });
        in.click(p);
        in.key({RealInput::Ctrl, RealInput::A});
        in.text(word);
        in.wait(150);
    });
}

QPoint listPoint(MainWindow *w, quint32 classId)
{
    QTreeWidget *tree = w->palette()->tree();
    QTreeWidgetItem *item = w->palette()->itemOf(classId);
    if (!item) {
        return QPoint();
    }
    tree->scrollToItem(item);
    return tree->viewport()->mapToGlobal(tree->visualItemRect(item).center());
}

/// A widget of that kind that is the active modal window, waited for.
template<typename T> T *modal(int ms = 8000)
{
    T *found = nullptr;
    QTest::qWaitFor([&] {
        found = qobject_cast<T *>(QApplication::activeModalWidget());
        return found != nullptr && found->isVisible();
    }, ms);
    return found;
}

/// The same from the input's thread.
template<typename T> bool modalFromThread(int ms = 8000)
{
    QElapsedTimer t;
    t.start();
    bool there = false;
    while (!there && t.elapsed() < ms) {
        onWindow([&] {
            auto *m = qobject_cast<T *>(QApplication::activeModalWidget());
            there = m != nullptr && m->isVisible();
        });
        if (!there) {
            QThread::msleep(100);
        }
    }
    QThread::msleep(300);
    return there;
}

/// Opens a menu of the menu bar by a real click and clicks one of its actions. `then` goes on in the same
/// thread of input: an action that opens a dialog keeps the window's thread inside that dialog until it is
/// answered, so the answer has to come from here.
bool menuClick(MainWindow *w, const QString &menuActionName, const QString &actionName, const QString &picture = QString(), const std::function<void(RealInput &)> &then = {})
{
    QAction *action = w->actionCollection()->action(actionName);
    QAction *top = nullptr;
    for (QAction *a : w->menuBar()->actions()) {
        if (a->menu() && a->menu()->actions().contains(w->actionCollection()->action(menuActionName))) {
            top = a;
        }
    }
    if (!action || !top) {
        return false;
    }
    bool clicked = false;
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            p = w->menuBar()->mapToGlobal(w->menuBar()->actionGeometry(top).center());
        });
        in.click(p);
        in.wait(400);
        QPoint q;
        QMenu *sub = nullptr;
        onWindow([&] {
            if (top->menu()->isVisible()) {
                // an action inside a sub-menu: the sub-menu's own entry first
                for (QAction *a : top->menu()->actions()) {
                    if (a->menu() && a->menu()->actions().contains(action)) {
                        sub = a->menu();
                        q = top->menu()->mapToGlobal(top->menu()->actionGeometry(a).center());
                    }
                }
                if (!sub) {
                    q = top->menu()->mapToGlobal(top->menu()->actionGeometry(action).center());
                }
            }
        });
        if (q.isNull()) {
            return;
        }
        if (sub) {
            in.click(q);
            in.wait(500);
            onWindow([&] {
                q = sub->isVisible() ? sub->mapToGlobal(sub->actionGeometry(action).center()) : QPoint();
            });
            if (q.isNull()) {
                return;
            }
        }
        if (!picture.isEmpty()) {
            in.move(q);
            captureInThread(picture);
        }
        in.click(q);
        clicked = true;
        if (then) {
            then(in);
        }
    });
    return clicked;
}

/// For a dialog that asks for a text: wait for it, type, press Enter, all by real keys. False when it never came.
std::function<void(RealInput &)> typeAnswer(const QString &typed, bool *came)
{
    return [typed, came](RealInput &in) {
        *came = modalFromThread<QInputDialog>();
        if (*came) {
            in.text(typed);
            in.key({RealInput::Enter});
            in.wait(300);
        }
    };
}

/// What `wz` (the core's own command, another front end) says of a file.
QString wz(const QStringList &args)
{
    const QString program = qEnvironmentVariable("SWZ_WZ");
    if (program.isEmpty()) {
        return QStringLiteral("SWZ_WZ is not set");
    }
    QProcess p;
    p.setProcessChannelMode(QProcess::MergedChannels);
    p.start(program, args);
    p.waitForFinished(120000);
    return QString::fromLatin1(p.readAll());
}

int build(MainWindow *w, const QString &fr)
{
    Q_UNUSED(fr);
    Document *doc = w->document();
    PageCanvas *canvas = w->canvas();
    OpPalette *pal = w->palette();
    const QString person = doc->personName();
    check(QStringLiteral("the window fills the private screen, so a place in it is a place on the screen"), w->isFullScreen() && w->size() == QSize(1280, 800), QStringLiteral("%1x%2").arg(w->width()).arg(w->height()));

    // ---- an empty project ----
    check(QStringLiteral("real input reaches the compositor"), runInput([&](RealInput &in) {
              in.move(QPoint(640, 400));
              in.key({RealInput::Ctrl, RealInput::N});
              in.wait(300);
          }));
    check(QStringLiteral("Ctrl+N starts an empty project: one page, no operator, no file"), doc->isOpen() && doc->pageCount() == 1 && doc->info().ops == 0 && w->url().isEmpty() && !w->modified(),
          QStringLiteral("%1 pages, %2 operators").arg(doc->pageCount()).arg(doc->info().ops));
    if (!doc->isOpen()) {
        // the compositor did not take the proof's input (its fake input needs KWIN_WAYLAND_NO_PERMISSION_CHECKS=1
        // in a private session): nothing after this could be the person's doing, so the scenario ends here
        out << "the first key did not arrive: the scenario ends\n";
        return 1;
    }
    const QString emptySum = docSum(doc);
    {
        // the same bytes the core itself gives for a new document
        swz_doc *fresh = swz_new();
        uint8_t *b = nullptr;
        size_t n = 0;
        swz_write_k(fresh, &b, &n);
        check(QStringLiteral("the empty project's bytes are the core's own new document"), emptySum == sha256(QByteArray(reinterpret_cast<const char *>(b), qsizetype(n))), emptySum);
        swz_free(b);
        swz_close(fresh);
    }
    check(QStringLiteral("picture: the empty project"), capture(QStringLiteral("b01-empty-project")));

    // ---- the operator list: search, then drag onto the page ----
    searchFor(w, QStringLiteral("perlin"));
    int named = 0; // counted from the core's table, not from the list
    for (quint32 i = 0; i < swz_class_count(); ++i) {
        swz_class_info_t ci;
        named += swz_class_at(i, &ci) == 0 && QString::fromLatin1(ci.name).contains(QLatin1String("perlin"), Qt::CaseInsensitive);
    }
    check(QStringLiteral("the list holds werkkzeug3's 218 classes, the 19 modern operators and the 30 of pull request #108; typing \"perlin\" leaves the ones the core's table has with that word"),
          pal->classCount() == 267 && named > 0 && named < 10 && pal->shownCount() == named && pal->searchLine()->text() == QLatin1String("perlin"),
          QStringLiteral("%1 classes, %2 shown, %3 in the table, \"%4\"").arg(pal->classCount()).arg(pal->shownCount()).arg(named).arg(pal->searchLine()->text()));
    int midState = -1;
    QString midSentence;
    bool midPicture = false;
    auto dragClass = [&](quint32 classId, int x, int y, const QString &picture) {
        const QPoint from = listPoint(w, classId), to = cellPoint(canvas, x, y, 3);
        midState = -1;
        midSentence.clear();
        runInput([&](RealInput &in) {
            in.drag(from, to, [&] {
                onWindow([&] {
                    midState = canvas->dragState();
                    midSentence = canvas->dragSentence();
                });
                midPicture = picture.isEmpty() || captureInThread(picture);
            });
        });
    };
    dragClass(0x22, 2, 1, QStringLiteral("b02-dragging-from-the-list"));
    check(QStringLiteral("while the class is dragged over a free place, the page says what the rules make of it"),
          midState == 1 && midSentence == i18ncp("@info the operators in the row above a place", "Takes %1 operator above.", "Takes %1 operators above.", 0), QStringLiteral("state %1: %2").arg(midState).arg(midSentence));
    check(QStringLiteral("picture: the class over the page, the button still held"), midPicture);
    const quint32 perlin = opAtCell(w, 2, 1);
    check(QStringLiteral("dropped, the page has a Perlin at column 2, row 1, three wide"), doc->info().ops == 1 && perlin != 0 && opOf(doc, perlin).className == QLatin1String("Perlin") && opOf(doc, perlin).x == 2 && opOf(doc, perlin).width == 3,
          QStringLiteral("%1 operators").arg(doc->info().ops));
    QList<StepView> j = doc->journal();
    check(QStringLiteral("it is one step in the journal, the person's"), j.size() == 1 && !j[0].partner && j[0].author == person && j[0].label == i18nc("a step in the journal: an operator class", "Add %1", QStringLiteral("Perlin")),
          j.isEmpty() ? QString() : j[0].label);
    check(QStringLiteral("the new operator is selected and the preview draws it"), canvas->selected() == perlin && previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }), w->preview()->refusal());
    const QString perlinSum = w->preview()->checksum();
    check(QStringLiteral("picture: the first operator on the page"), capture(QStringLiteral("b03-dropped")));

    // ---- by the keyboard: a, the class's name, Enter: it goes under the selected operator ----
    auto addByKeys = [&](const QPoint &clickAt, const QString &word) {
        runInput([&](RealInput &in) {
            in.click(clickAt);
            in.key({RealInput::A});
            in.text(word);
            in.key({RealInput::Enter});
            in.wait(300);
        });
    };
    addByKeys(cellPoint(canvas, 2, 1, 3), QStringLiteral("blur"));
    const quint32 blur = opAtCell(w, 2, 2);
    check(QStringLiteral("a, \"blur\", Enter: a Blur stands under the Perlin and takes it"), blur != 0 && opOf(doc, blur).className == QLatin1String("Blur") && doc->inputs(blur) == QList<quint32>{perlin} && canvas->selected() == blur,
          QStringLiteral("%1 operators").arg(doc->info().ops));
    check(QStringLiteral("the keyboard is back on the page"), canvas->hasFocus());
    check(QStringLiteral("the preview draws the Blur: another picture"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != perlinSum; }), w->preview()->checksum());

    // ---- a place the rules refuse: said while dragging, said when dropped, nothing put anywhere else ----
    searchFor(w, QStringLiteral("color"));
    const PlaceTrial taken = doc->tryPlace(0, 0x23, 0, 2, 1, 3);
    const QString takenEnglish = QString::fromUtf8(swz_message());
    const QString beforeRefused = docSum(doc);
    dragClass(0x23, 2, 1, QStringLiteral("b04-over-a-taken-place"));
    check(QStringLiteral("the core refuses that place with its own sentence"), !taken.allowed && takenEnglish.contains(QLatin1String("is taken")) && takenEnglish.contains(QLatin1String("Perlin")), takenEnglish);
    check(QStringLiteral("while the class is dragged over a taken place, the page says the core's sentence"), midState == 3 && midSentence.contains(taken.refusal), QStringLiteral("state %1: %2").arg(midState).arg(midSentence));
    check(QStringLiteral("picture: over the taken place"), midPicture);
    check(QStringLiteral("dropped there, nothing is added and nothing is journalled"), doc->info().ops == 2 && doc->journal().size() == 2 && docSum(doc) == beforeRefused, QStringLiteral("%1 operators").arg(doc->info().ops));
    check(QStringLiteral("the window says the refusal"), w->messageWidget()->isVisible() && w->messageWidget()->text() == taken.refusal, w->messageWidget()->text());
    check(QStringLiteral("picture: the refusal said"), capture(QStringLiteral("b05-refusal-said")));

    // ---- move by dragging: a place the rules take but would not draw from ----
    const PlaceTrial lonely = doc->tryPlace(blur, 0, 0, 6, 2, 3);
    const QString beforeMove = docSum(doc);
    midState = -1;
    runInput([&](RealInput &in) {
        QPoint from, to;
        onWindow([&] {
            from = cellPoint(canvas, 2, 2, 3);
            to = cellPoint(canvas, 6, 2, 3);
        });
        in.drag(from, to, [&] {
            onWindow([&] {
                midState = canvas->dragState();
                midSentence = canvas->dragSentence();
            });
            midPicture = captureInThread(QStringLiteral("b06-moving"));
        });
    });
    check(QStringLiteral("the rules take the place but would not draw the Blur there, and the page says why while it is dragged"),
          lonely.allowed && lonely.why != 0 && midState == 2 && midSentence.contains(Core::why(lonely.why)), QStringLiteral("state %1: %2").arg(midState).arg(midSentence));
    check(QStringLiteral("picture: the operator dragged to a place without an input"), midPicture);
    check(QStringLiteral("let go, the Blur stands at column 6 and is marked, and the window says so"),
          opOf(doc, blur).x == 6 && opOf(doc, blur).y == 2 && opOf(doc, blur).why == lonely.why && w->messageWidget()->isVisible() && w->messageWidget()->text().contains(Core::why(lonely.why)), w->messageWidget()->text());
    check(QStringLiteral("the preview says why it has no picture"), previewSettled(w, [&] { return !w->preview()->refusal().isEmpty(); }), w->preview()->refusal());
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::Z});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+Z: the Blur is back under the Perlin and the project's bytes are the ones before the move"), opOf(doc, blur).x == 2 && docSum(doc) == beforeMove, QString::number(opOf(doc, blur).x));

    // ---- a second generator at the page's cursor, a Merge, widened across both ----
    addByKeys(cellPoint(canvas, 5, 2, 1), QStringLiteral("perlin"));
    const quint32 perlin2 = opAtCell(w, 5, 2);
    check(QStringLiteral("a click on a free place sets the cursor; the next class from the list goes there"), perlin2 != 0 && perlin2 != perlin && opOf(doc, perlin2).x == 5 && opOf(doc, perlin2).className == QLatin1String("Perlin"),
          QStringLiteral("%1 operators").arg(doc->info().ops));
    addByKeys(cellPoint(canvas, 2, 2, 3), QStringLiteral("merge"));
    const quint32 merge = opAtCell(w, 2, 3);
    check(QStringLiteral("a Merge under the Blur takes the Blur alone"), merge != 0 && opOf(doc, merge).className == QLatin1String("Merge") && doc->inputs(merge) == QList<quint32>{blur}, QString::number(doc->inputs(merge).size()));
    check(QStringLiteral("the preview draws the Merge"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }), w->preview()->refusal());
    const QString mergeOne = w->preview()->checksum();
    midState = -1;
    runInput([&](RealInput &in) {
        QPoint from, to;
        onWindow([&] {
            const QRect now = canvas->placeRect(2, 3, 3), wide = canvas->placeRect(2, 3, 6);
            from = canvas->mapToGlobal(QPoint(now.right() - 2, now.center().y()));
            to = canvas->mapToGlobal(QPoint(wide.right() - 2, wide.center().y()));
        });
        in.drag(from, to, [&] {
            onWindow([&] {
                midState = canvas->dragState();
                midSentence = canvas->dragSentence();
            });
            midPicture = captureInThread(QStringLiteral("b07-widening"));
        });
    });
    check(QStringLiteral("dragged by its right edge across the second Perlin, the page says it would take two"),
          midState == 1 && midSentence.startsWith(i18ncp("@info the operators in the row above a place", "Takes %1 operator above.", "Takes %1 operators above.", 2)), QStringLiteral("state %1: %2").arg(midState).arg(midSentence));
    check(QStringLiteral("picture: the Merge being widened"), midPicture);
    check(QStringLiteral("let go, the Merge is six wide and takes the Blur and the Perlin, left to right"), opOf(doc, merge).width == 6 && doc->inputs(merge) == QList<quint32>{blur, perlin2}, QString::number(opOf(doc, merge).width));
    j = doc->journal();
    check(QStringLiteral("the journal names the step"), !j.isEmpty() && j.last().label == i18nc("a step in the journal: an operator", "Change the width of %1", QStringLiteral("Merge")), j.isEmpty() ? QString() : j.last().label);
    check(QStringLiteral("the Merge's picture is another now"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != mergeOne; }), w->preview()->checksum());
    const QString mergeTwo = w->preview()->checksum();

    // ---- bypass by the key, with the preview pinned on the Merge ----
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::P}); // the preview stays on the Merge
        QPoint p;
        onWindow([&] {
            p = cellPoint(canvas, 2, 2, 3);
        });
        in.click(p);
        in.key({RealInput::B});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+P pins the preview to the Merge; b bypasses the selected Blur"), w->preview()->pinned() && w->preview()->shownOperator() == merge && canvas->selected() == blur && opOf(doc, blur).bypass);
    check(QStringLiteral("the pinned picture changes: the Merge now takes the Perlin unblurred"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != mergeTwo; }), w->preview()->checksum());
    runInput([&](RealInput &in) {
        in.key({RealInput::B});
        in.wait(200);
    });
    check(QStringLiteral("b again: the bypass is off and the picture is the one before"), !opOf(doc, blur).bypass && previewSettled(w, [&] { return w->preview()->checksum() == mergeTwo; }), w->preview()->checksum());

    // ---- hide by the key; Insert puts the keyboard into the list's search line ----
    runInput([&](RealInput &in) {
        in.key({RealInput::H});
        in.wait(200);
    });
    check(QStringLiteral("h hides the selected Blur: the Merge takes the Perlin alone"), opOf(doc, blur).hide && doc->inputs(merge) == QList<quint32>{perlin2}, QString::number(doc->inputs(merge).size()));
    runInput([&](RealInput &in) {
        in.key({RealInput::H});
        in.wait(200);
    });
    check(QStringLiteral("h again shows it"), !opOf(doc, blur).hide && doc->inputs(merge).size() == 2);
    runInput([&](RealInput &in) {
        in.key({RealInput::Insert});
        in.wait(200);
    });
    check(QStringLiteral("Insert puts the keyboard into the operator list's search line"), pal->searchLine()->hasFocus());

    // ---- hide from the page's own menu ----
    bool menuPictured = false;
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            p = cellPoint(canvas, 5, 2, 3);
        });
        in.click(p, 0x111); // the right button
        in.wait(400);
        QPoint q;
        onWindow([&] {
            if (auto *menu = qobject_cast<QMenu *>(QApplication::activePopupWidget())) {
                q = menu->mapToGlobal(menu->actionGeometry(w->actionCollection()->action(QStringLiteral("op_hide"))).center());
            }
        });
        if (!q.isNull()) {
            in.move(q);
            menuPictured = captureInThread(QStringLiteral("b08-page-menu"));
            in.click(q);
        }
    });
    check(QStringLiteral("picture: the page's menu on the second Perlin"), menuPictured);
    check(QStringLiteral("Hide from the menu: the second Perlin is hidden and the Merge takes the Blur alone"), opOf(doc, perlin2).hide && doc->inputs(merge) == QList<quint32>{blur}, QString::number(doc->inputs(merge).size()));
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::Z});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+Z shows it again"), !opOf(doc, perlin2).hide && doc->inputs(merge).size() == 2);

    // ---- name the Merge: it becomes a texture others can link to ----
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            p = cellPoint(canvas, 2, 3, 6);
        });
        in.click(p);
        in.key({RealInput::F2});
        modalFromThread<QInputDialog>();
        in.text(QStringLiteral("my texture"));
        captureInThread(QStringLiteral("b09-naming"));
        in.key({RealInput::Enter});
        in.wait(300);
    });
    uint32_t *textureIds = nullptr, textureCount = 0;
    swz_textures(doc->handle(), &textureIds, &textureCount);
    check(QStringLiteral("F2, \"my texture\", Enter: the Merge has the name and the project has one named texture"), opOf(doc, merge).name == QLatin1String("my texture") && textureCount == 1 && textureIds[0] == merge, opOf(doc, merge).name);
    swz_free(textureIds);

    // ---- link and unlink: a Load that takes the named texture ----
    addByKeys(cellPoint(canvas, 10, 1, 1), QStringLiteral("load"));
    const quint32 load = opAtCell(w, 10, 1);
    check(QStringLiteral("a Load at the cursor"), load != 0 && opOf(doc, load).className == QLatin1String("Load") && canvas->selected() == load && doc->opLink(load, 0).isEmpty());
    bool linkPictured = false;
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            if (auto *b = w->panel()->widget()->findChild<QToolButton *>(QStringLiteral("linkChoose_0"))) {
                p = b->mapToGlobal(b->rect().center());
            }
        });
        if (p.isNull()) {
            return;
        }
        in.click(p);
        if (modalFromThread<QInputDialog>()) {
            linkPictured = captureInThread(QStringLiteral("b10-linking"));
            in.key({RealInput::Enter});
            in.wait(300);
        }
    });
    check(QStringLiteral("picture: choosing what the Load links to"), linkPictured);
    check(QStringLiteral("the link's button offers the named operators; Enter links the Load to \"my texture\""), doc->opLink(load, 0) == QLatin1String("my texture"), doc->opLink(load, 0));
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::P}); // the preview follows the selection again
        in.wait(200);
    });
    check(QStringLiteral("unpinned, the preview follows the selection: the Load's picture is the Merge's"), !w->preview()->pinned() && previewSettled(w, [&] { return w->preview()->checksum() == mergeTwo; }), w->preview()->checksum() + w->preview()->refusal());
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            if (auto *b = w->panel()->widget()->findChild<QToolButton *>(QStringLiteral("linkClear_0"))) {
                p = b->mapToGlobal(b->rect().center());
            }
        });
        if (!p.isNull()) {
            in.click(p);
        }
    });
    j = doc->journal();
    check(QStringLiteral("the unlink button takes the link away, as a step of its own"), doc->opLink(load, 0).isEmpty() && !j.isEmpty() && j.last().label.contains(QStringLiteral("Load")), j.isEmpty() ? QString() : j.last().label);

    // ---- remove, undo, redo ----
    const quint32 opsBefore = doc->info().ops;
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            p = cellPoint(canvas, 10, 1, 3);
        });
        in.click(p);
        in.key({RealInput::Delete});
        in.wait(200);
    });
    OpView gone;
    check(QStringLiteral("Delete removes the selected Load"), doc->info().ops == opsBefore - 1 && !doc->op(load, &gone) && canvas->selected() == 0);
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::Z});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+Z brings it back"), doc->info().ops == opsBefore && doc->op(load, &gone));
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::Shift, RealInput::Z});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+Shift+Z removes it again"), doc->info().ops == opsBefore - 1);

    // ---- pages: added, named, removed, each from the Page menu ----
    bool asked = false;
    check(QStringLiteral("Page, Add a Page: the menu is clicked and the dialog asks for the page's name"), menuClick(w, QStringLiteral("page_add"), QStringLiteral("page_add"), QStringLiteral("b11-page-menu"), typeAnswer(QStringLiteral("second"), &asked)) && asked);
    check(QStringLiteral("the project has a second page, named \"second\", and the window shows it, empty"), doc->pageCount() == 2 && doc->pageName(1) == QLatin1String("second") && canvas->page() == 1 && canvas->opCount() == 0 && w->pageList()->count() == 2,
          QStringLiteral("%1 pages").arg(doc->pageCount()));
    asked = false;
    // the old name is selected in the dialog: typing replaces it
    check(QStringLiteral("Page, Name the Page"), menuClick(w, QStringLiteral("page_add"), QStringLiteral("page_rename"), QString(), typeAnswer(QStringLiteral("details"), &asked)) && asked);
    check(QStringLiteral("the page is named \"details\", in the project and in the list"), doc->pageName(1) == QLatin1String("details") && w->pageList()->item(1)->text() == QLatin1String("details"), doc->pageName(1));
    check(QStringLiteral("Page, Remove the Page"), menuClick(w, QStringLiteral("page_add"), QStringLiteral("page_remove")));
    QTest::qWait(300);
    check(QStringLiteral("the page is gone, the window shows the first page and says undo brings it back"), doc->pageCount() == 1 && canvas->page() == 0 && canvas->opCount() == 4 && w->messageWidget()->isVisible(), w->messageWidget()->text());
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::Z});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+Z brings the page back"), doc->pageCount() == 2 && doc->pageName(1) == QLatin1String("details"));
    check(QStringLiteral("picture: the built page"), capture(QStringLiteral("b12-built")));

    // ---- all the way back, and forward again ----
    const QString builtSum = docSum(doc);
    const quint32 steps = doc->appliedSteps();
    runInput([&](RealInput &in) {
        for (quint32 i = 0; i < steps; ++i) {
            in.key({RealInput::Ctrl, RealInput::Z});
        }
        in.wait(300);
    });
    check(QStringLiteral("every step undone by Ctrl+Z: the project's bytes are the empty project's"), doc->appliedSteps() == 0 && docSum(doc) == emptySum, QStringLiteral("%1 steps were applied; %2 are now").arg(steps).arg(doc->appliedSteps()));
    check(QStringLiteral("picture: all undone"), capture(QStringLiteral("b13-all-undone")));
    runInput([&](RealInput &in) {
        for (quint32 i = 0; i < steps; ++i) {
            in.key({RealInput::Ctrl, RealInput::Shift, RealInput::Z});
        }
        in.wait(300);
    });
    check(QStringLiteral("every step done again: the project's bytes are the built project's"), doc->appliedSteps() == steps && docSum(doc) == builtSum, QStringLiteral("%1 steps").arg(doc->appliedSteps()));
    out << "the journal, " << steps << " steps:\n";
    for (const StepView &s : doc->journal()) {
        out << "  " << s.author << ": " << s.label << "\n";
    }

    // ---- save: the project has no file, so the dialog asks for one ----
    const QString saved = outDir + QStringLiteral("/built.k");
    QFile::remove(saved);
    bool savePictured = false;
    QString dialogClass;
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::S});
        if (!modalFromThread<QDialog>(10000)) {
            return;
        }
        onWindow([&] {
            dialogClass = QString::fromLatin1(QApplication::activeModalWidget()->metaObject()->className());
        });
        in.text(saved);
        savePictured = captureInThread(QStringLiteral("b14-save-dialog"));
        in.key({RealInput::Enter});
        in.wait(600);
    });
    out << "the save dialog is a " << dialogClass << "\n";
    check(QStringLiteral("picture: the save dialog with the name typed"), savePictured);
    check(QStringLiteral("Ctrl+S on a project without a file asks for one; the typed name is written"), QFileInfo::exists(saved) && w->url() == QUrl::fromLocalFile(saved) && !w->modified(), w->url().toString());
    check(QStringLiteral("the file holds the project as it stands"), sha256(fileBytes(saved)) == builtSum);
    // the core's own command, another front end, reads the file the window wrote
    const QString roundtrip = wz({QStringLiteral("roundtrip"), saved});
    check(QStringLiteral("wz roundtrip: the file reads and writes back to the same bytes"), roundtrip.contains(QLatin1String("IDENTICAL")), roundtrip.trimmed());
    const QString manifest = wz({QStringLiteral("manifest"), saved});
    QString manifestSum;
    for (const QString &line : manifest.split(QLatin1Char('\n'))) {
        const QStringList cols = line.split(QLatin1Char('\t'));
        if (cols.size() >= 4 && cols[3] == QLatin1String("my texture")) {
            manifestSum = cols[0];
        }
    }
    check(QStringLiteral("wz manifest draws \"my texture\" from the file to the picture the window showed"), !manifestSum.isEmpty() && manifestSum == mergeTwo, manifestSum + QStringLiteral(" / ") + mergeTwo);
    const QString info = wz({QStringLiteral("info"), saved});
    out << "wz info: " << info.trimmed().replace(QLatin1Char('\n'), QStringLiteral(" | ")) << "\n";

    // ---- open: a new project first, then the file through the open dialog ----
    bool openPictured = false;
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::N});
        in.wait(400);
        in.key({RealInput::Ctrl, RealInput::O});
        if (!modalFromThread<QDialog>(10000)) {
            return;
        }
        in.text(saved);
        openPictured = captureInThread(QStringLiteral("b15-open-dialog"));
        in.key({RealInput::Enter});
        in.wait(800);
    });
    check(QStringLiteral("picture: the open dialog with the name typed"), openPictured);
    check(QStringLiteral("Ctrl+O and the typed name open the saved project: its bytes, its two pages, its texture"), w->url() == QUrl::fromLocalFile(saved) && docSum(doc) == builtSum && doc->pageCount() == 2, w->url().toString());
    quint32 again = 0;
    for (const OpView &op : doc->pageOps(0)) {
        if (op.name == QLatin1String("my texture")) {
            again = op.id;
        }
    }
    runInput([&](RealInput &in) {
        QPoint p;
        onWindow([&] {
            p = cellPoint(canvas, 2, 3, 6);
        });
        in.click(p);
    });
    check(QStringLiteral("a click selects the texture, and its picture is the one that was built"), again != 0 && canvas->selected() == again && previewSettled(w, [&] { return w->preview()->checksum() == mergeTwo; }), w->preview()->checksum());
    check(QStringLiteral("picture: the saved project opened again"), capture(QStringLiteral("b16-opened-again")));
    return 0;
}

/// A real click on the button that shows an action of the preview.
bool clickAction(MainWindow *w, QAction *action)
{
    QToolButton *button = nullptr;
    for (QToolButton *b : w->preview()->findChildren<QToolButton *>()) {
        if (b->defaultAction() == action) {
            button = b;
        }
    }
    if (!button) {
        return false;
    }
    const QPoint p = button->mapToGlobal(button->rect().center());
    return runInput([&](RealInput &in) {
        in.click(p);
        in.wait(150);
    });
}

bool clickWidget(QWidget *widget)
{
    if (!widget || !widget->isVisible()) {
        return false;
    }
    // a button below the fold of a scroll area is scrolled to first, as a person does
    for (QWidget *p = widget->parentWidget(); p; p = p->parentWidget()) {
        if (auto *area = qobject_cast<QScrollArea *>(p)) {
            area->ensureWidgetVisible(widget, 4, 4);
            QTest::qWait(120);
            break;
        }
    }
    const QPoint p = widget->mapToGlobal(widget->rect().center());
    return runInput([&](RealInput &in) {
        in.click(p);
        in.wait(200);
    });
}

bool clickOp(MainWindow *w, quint32 id)
{
    w->canvasScroll()->ensureVisible(w->canvas()->opRect(id).center().x(), w->canvas()->opRect(id).center().y(), 120, 80);
    QTest::qWait(80);
    const QPoint p = w->canvas()->mapToGlobal(w->canvas()->opRect(id).center());
    return runInput([&](RealInput &in) {
        in.click(p);
    });
}

bool compareSettled(MainWindow *w, const std::function<bool()> &also = [] { return true; })
{
    QTest::qWait(60);
    return waitFor([&] {
        return !w->compare()->busy() && also();
    });
}

int look(MainWindow *w, const QString &fr)
{
    Document *doc = w->document();
    PageCanvas *canvas = w->canvas();
    Preview *preview = w->preview();
    const QString original = fr + QStringLiteral("/werkkzeug3/data/kkrieger.k");
    check(QStringLiteral("kkrieger.k opens"), w->openUrl(QUrl::fromLocalFile(original)));
    const QString openedSum = docSum(doc);
    quint32 textureId = 0;
    const quint32 hscb = findOp(doc, texture, QStringLiteral("HSCB"), &textureId);
    canvas->select(textureId); // the way to the page is milestone 4's; from here on the person's hand is real input
    canvas->select(0);
    check(QStringLiteral("a real click on the texture selects it"), clickOp(w, textureId) && canvas->selected() == textureId);
    const QString want = referenceChecksum(fr, texture);
    check(QStringLiteral("the preview follows the selection: its checksum is the reference table's"), previewSettled(w, [&] { return preview->checksum() == want; }) && !want.isEmpty(), preview->checksum());

    // ---- the drawing's time and size ----
    const QString facts = w->findChild<QLabel *>(QStringLiteral("previewFacts"))->text();
    const QString drawn = wz({QStringLiteral("draw"), original, texture, outDir + QStringLiteral("/by-wz.png"), QStringLiteral("--png")});
    const QRegularExpressionMatch m = QRegularExpression(QStringLiteral("(\\d+) operators, (\\d+)x(\\d+), ([0-9.]+) s")).match(drawn);
    check(QStringLiteral("the preview says the picture's size and operators as the core's own command does, and the time the drawing took"),
          m.hasMatch() && facts.contains(QStringLiteral("%1 × %2").arg(m.captured(2), m.captured(3))) && facts.contains(i18ncp("@info %2 width, %3 height, %4 seconds; %1 operators", "%2 × %3 pixels, %1 operator, %4 s", "%2 × %3 pixels, %1 operators, %4 s", m.captured(1).toInt(), m.captured(2), m.captured(3), QLocale().toString(preview->drawSeconds(), 'f', 3))) && preview->drawSeconds() > 0,
          facts + QStringLiteral(" / wz: ") + drawn.trimmed());
    out << "time: the window's drawing process " << preview->drawSeconds() << " s; wz: " << m.captured(4) << " s\n";
    check(QStringLiteral("picture: the texture, fitted"), capture(QStringLiteral("l01-fitted")));

    // ---- pinned: the picture stays while the person works elsewhere ----
    check(QStringLiteral("a real click on the pin"), clickAction(w, preview->pinAction()) && preview->pinned() && preview->shownOperator() == textureId);
    check(QStringLiteral("a click on the HSCB above: the parameters are the HSCB's, the picture stays the texture's"),
          clickOp(w, hscb) && canvas->selected() == hscb && w->panel()->shownOperator() == hscb && preview->shownOperator() == textureId && previewSettled(w, [&] { return preview->checksum() == want; }), preview->checksum());
    check(QStringLiteral("the preview says what it is pinned to"), w->findChild<QLabel *>(QStringLiteral("previewWhich"))->text().contains(texture), w->findChild<QLabel *>(QStringLiteral("previewWhich"))->text());
    auto *brightness = w->panel()->widget()->findChild<QDoubleSpinBox *>(QStringLiteral("field_Brightness_0"));
    const double oldValue = brightness ? brightness->value() : 0;
    if (brightness) {
        // a field below the fold of the panel is scrolled to first, as a person does
        for (QWidget *up = brightness->parentWidget(); up; up = up->parentWidget()) {
            if (auto *area = qobject_cast<QScrollArea *>(up)) {
                area->ensureWidgetVisible(brightness, 4, 4);
                QTest::qWait(120);
                break;
            }
        }
        const QPoint p = brightness->mapToGlobal(QPoint(20, brightness->height() / 2));
        const QString typed = QLocale::c().toString(oldValue * 0.5, 'f', 3);
        runInput([&](RealInput &in) {
            in.click(p);
            in.key({RealInput::Ctrl, RealInput::A});
            in.text(typed);
            in.key({RealInput::Enter});
            in.wait(200);
        });
    }
    check(QStringLiteral("a new Brightness typed into the panel is one step"), doc->appliedSteps() == 1 && brightness && qAbs(brightness->value() - oldValue * 0.5) < 1e-3, brightness ? QString::number(brightness->value()) : QString());
    check(QStringLiteral("the pinned picture follows the change made elsewhere"), previewSettled(w, [&] { return !preview->checksum().isEmpty() && preview->checksum() != want; }), preview->checksum());
    const QString changed = preview->checksum();
    check(QStringLiteral("picture: pinned to the texture, the HSCB selected and changed"), capture(QStringLiteral("l02-pinned")));

    // ---- the second preview: the two sides of that step ----
    w->compareDock()->raise();
    check(QStringLiteral("the second preview shows the pinned texture before the step and after it"),
          compareSettled(w, [&] { return !w->compare()->afterChecksum().isEmpty(); }) && w->compare()->step() == 0 && w->compare()->operatorId() == textureId && w->compare()->beforeChecksum() == want && w->compare()->afterChecksum() == changed,
          w->compare()->beforeChecksum() + QStringLiteral(" / ") + w->compare()->afterChecksum());
    check(QStringLiteral("picture: before and after"), capture(QStringLiteral("l03-before-and-after")));
    check(QStringLiteral("a real click on its Undo button takes the step back: the project's bytes are the opened file's"), clickWidget(w->compare()->undoButton()) && doc->appliedSteps() == 0 && docSum(doc) == openedSum);
    check(QStringLiteral("the pinned picture is the reference again"), previewSettled(w, [&] { return preview->checksum() == want; }), preview->checksum());

    // ---- unpinned by Ctrl+P: it follows the selection again ----
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::P});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+P lets it follow again: it shows the selected HSCB"), !preview->pinned() && preview->shownOperator() == hscb && previewSettled(w, [&] { return !preview->checksum().isEmpty() && preview->checksum() != want; }), preview->checksum());

    // ---- the size it is shown at ----
    PictureView *view = preview->view();
    check(QStringLiteral("fitted at first"), view->fit());
    check(QStringLiteral("Pixel for Pixel: one screen pixel for each pixel"), clickAction(w, preview->actualSizeAction()) && !view->fit() && qAbs(view->zoom() - 1.0) < 1e-9, QString::number(view->zoom()));
    check(QStringLiteral("picture: pixel for pixel"), capture(QStringLiteral("l04-pixel-for-pixel")));
    check(QStringLiteral("Larger doubles it"), clickAction(w, preview->zoomInAction()) && qAbs(view->zoom() - 2.0) < 1e-9, QString::number(view->zoom()));
    check(QStringLiteral("Smaller, twice, halves it twice"), clickAction(w, preview->zoomOutAction()) && clickAction(w, preview->zoomOutAction()) && qAbs(view->zoom() - 0.5) < 1e-9, QString::number(view->zoom()));
    check(QStringLiteral("the preview says the size it is shown at"), w->findChild<QLabel *>(QStringLiteral("previewFacts"))->text().contains(i18nc("@info %1 is a percentage", "shown at %1 %", QLocale().toString(50.0, 'f', 0))),
          w->findChild<QLabel *>(QStringLiteral("previewFacts"))->text());
    check(QStringLiteral("Fit the Picture fits it again"), clickAction(w, preview->fitAction()) && view->fit());

    // ---- three by three: the seam ----
    clickOp(w, textureId);
    previewSettled(w, [&] { return preview->checksum() == want; });
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::T});
        in.wait(300);
    });
    check(QStringLiteral("Ctrl+T shows the picture three by three"), view->tiled());
    check(QStringLiteral("picture: three by three"), capture(QStringLiteral("l05-three-by-three")));
    {
        // read from the compositor's own picture of the screen: the tiles are the same picture, side by side
        const QImage screen(outDir + QStringLiteral("/l05-three-by-three.png"));
        const QRect t00 = view->tileRect(0, 0), t10 = view->tileRect(1, 0), t01 = view->tileRect(0, 1), t22 = view->tileRect(2, 2);
        auto onScreen = [&](const QRect &r) {
            return QRect(view->viewport()->mapToGlobal(r.topLeft()), r.size());
        };
        auto same = [&](const QRect &a, const QRect &b, int dx) {
            int differ = 0, looked = 0;
            for (int y = 2; y < a.height() - 2; y += 3) {
                for (int x = 2; x < a.width() - 2; x += 3) {
                    ++looked;
                    differ += screen.pixel(a.x() + x, a.y() + y) != screen.pixel(b.x() + x + dx, b.y() + y);
                }
            }
            return looked > 100 ? differ : -1;
        };
        const QRect a = onScreen(t00), b = onScreen(t10), c = onScreen(t01), d = onScreen(t22);
        const bool whole = screen.rect().contains(a) && screen.rect().contains(d);
        const int right = same(a, b, 0), below = same(a, c, 0), last = same(a, d, 0), shifted = same(a, b, t00.width() / 3);
        check(QStringLiteral("on the screen, the tile to the right, the one below and the last one are the first tile again"), whole && t00.width() > 20 && right == 0 && below == 0 && last == 0,
              QStringLiteral("tile %1x%2, differing samples: right %3, below %4, last %5").arg(t00.width()).arg(t00.height()).arg(right).arg(below).arg(last));
        check(QStringLiteral("control: a third of a tile further the pictures differ, so the comparison can fail"), shifted > 0, QString::number(shifted));
    }
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::T});
        in.wait(200);
    });
    check(QStringLiteral("Ctrl+T again shows one picture"), !view->tiled());
    check(QStringLiteral("Farbrausch's file was never written"), sha256(fileBytes(original)) == openedSum);
    return 0;
}

int examples(MainWindow *w, const QString &fr)
{
    Document *doc = w->document();
    const QString dir = qEnvironmentVariable("SWZ_EXAMPLES");
    int n = 0;
    for (const QString &name : MainWindow::exampleNames()) {
        ++n;
        const QString packed = dir + QLatin1Char('/') + name + QStringLiteral(".k");
        check(QStringLiteral("File, New from an Example, %1: the menus are clicked").arg(name),
              menuClick(w, QStringLiteral("file_new_example"), QStringLiteral("file_new_example_") + name, n == 1 ? QStringLiteral("e01-example-menu") : QString()));
        QTest::qWait(300);
        check(QStringLiteral("%1 opens as a project of the person's own: no file, nothing to save yet, the journal empty").arg(name), doc->isOpen() && w->url().isEmpty() && !w->modified() && doc->journal().isEmpty() && doc->pageCount() == 1);
        check(QStringLiteral("%1 is the project the build packed from examples/%1.txt").arg(name), docSum(doc) == sha256(fileBytes(packed)) && !fileBytes(packed).isEmpty(), packed);
        OpView sel = opOf(doc, w->canvas()->selected());
        const QString manifest = wz({QStringLiteral("manifest"), packed});
        QString sum;
        for (const QString &line : manifest.split(QLatin1Char('\n'))) {
            const QStringList cols = line.split(QLatin1Char('\t'));
            if (cols.size() >= 4 && cols[3] == sel.name) {
                sum = cols[0];
            }
        }
        check(QStringLiteral("its finished texture is selected and the preview's picture is the one wz draws from the packed file"),
              !sel.name.isEmpty() && previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }) && w->preview()->checksum() == sum, sel.name + QStringLiteral(": ") + w->preview()->checksum() + w->preview()->refusal());
        check(QStringLiteral("picture: %1").arg(name), capture(QStringLiteral("e0%1-%2").arg(n + 1).arg(name)));
        w->preview()->image().save(outDir + QLatin1Char('/') + name + QStringLiteral(".png"));
    }
    // the last one changed and saved: the dialog asks for a name; the example itself is not a file to write over
    const QString name = MainWindow::exampleNames().constLast();
    const QList<OpView> ops = doc->pageOps(0);
    quint32 firstOp = 0;
    for (const OpView &op : ops) {
        if (op.className == QLatin1String("Blur")) {
            firstOp = op.id;
        }
    }
    const QString before = w->preview()->checksum();
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::P});
        QPoint p;
        onWindow([&] {
            p = w->canvas()->mapToGlobal(w->canvas()->opRect(firstOp).center());
        });
        in.click(p);
        in.key({RealInput::B});
        in.wait(200);
    });
    check(QStringLiteral("a person changes the example (the Blur bypassed): the picture is another and the project wants saving"),
          firstOp != 0 && opOf(doc, firstOp).bypass && w->modified() && previewSettled(w, [&] { return !w->preview()->checksum().isEmpty() && w->preview()->checksum() != before; }), w->preview()->checksum());
    const QString saved = outDir + QStringLiteral("/my-plate.k");
    QFile::remove(saved);
    bool asked = false;
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::S});
        asked = modalFromThread<QDialog>(10000);
        if (asked) {
            in.text(saved);
            in.key({RealInput::Enter});
            in.wait(600);
        }
    });
    check(QStringLiteral("Ctrl+S asks for a name, since the example has no file; the changed project is written there"), asked && QFileInfo::exists(saved) && sha256(fileBytes(saved)) == docSum(doc) && w->url() == QUrl::fromLocalFile(saved));
    QFile inside(QStringLiteral(":/stereowerkkzeug/examples/%1.k").arg(name));
    check(QStringLiteral("the example inside the program is as it was"), inside.open(QIODevice::ReadOnly) && sha256(inside.readAll()) == sha256(fileBytes(dir + QLatin1Char('/') + name + QStringLiteral(".k"))));

    // ---- an empty project, saved: what reads it ----
    const QString empty = outDir + QStringLiteral("/empty.k");
    QFile::remove(empty);
    asked = false;
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::N});
        in.wait(400);
        in.key({RealInput::Ctrl, RealInput::S});
        asked = modalFromThread<QDialog>(10000);
        if (asked) {
            in.text(empty);
            in.key({RealInput::Enter});
            in.wait(600);
        }
    });
    const QByteArray emptyBytes = fileBytes(empty);
    check(QStringLiteral("an empty project is saved through the dialog"), asked && !emptyBytes.isEmpty() && w->url() == QUrl::fromLocalFile(empty), QString::number(emptyBytes.size()));
    const QString roundtrip = wz({QStringLiteral("roundtrip"), empty});
    check(QStringLiteral("the core's command reads it and writes the same bytes back"), roundtrip.contains(QLatin1String("IDENTICAL")), roundtrip.trimmed());
    Document again;
    QString refusal;
    char *remarks = nullptr;
    size_t remarksLen = 0;
    uint32_t remarkCount = 99;
    const bool reads = again.open(emptyBytes, &refusal);
    if (reads) {
        swz_remarks(again.handle(), &remarks, &remarksLen, &remarkCount);
    }
    check(QStringLiteral("read again, nothing in it differs from the way werkkzeug3 writes a file today (the core's own remarks: none)"), reads && remarkCount == 0, reads ? QString::fromLatin1(remarks, qsizetype(remarksLen)) : refusal);
    swz_free(remarks);
    // the outer form, against Farbrausch's own files of the same version: the same first 20 bytes
    QString like;
    QDir data(fr + QStringLiteral("/werkkzeug3/data"));
    for (const QString &f : data.entryList({QStringLiteral("*.k")}, QDir::Files)) {
        const QByteArray head = fileBytes(data.filePath(f)).left(20);
        if (like.isEmpty() && head == emptyBytes.left(20)) {
            like = f;
        }
    }
    check(QStringLiteral("its first 20 bytes (the word nova, 1, the document's mark, the editor's class, version 14) are those of a project file of Farbrausch's"), !like.isEmpty(), like);
    check(QStringLiteral("by its content it is the type the package installs for werkkzeug3's project files"), QMimeDatabase().mimeTypeForData(emptyBytes).name() == QLatin1String("application/x-werkkzeug3-project"),
          QMimeDatabase().mimeTypeForData(emptyBytes).name());
    out << "empty.k: " << emptyBytes.size() << " bytes, sha256 " << sha256(emptyBytes) << "; the same head as " << like << "\n";
    return 0;
}

/// A partner beside the person: what it did or suggests is on the page and in the second preview.
int show(MainWindow *w, const QString &fr, const QString &scenario, const QStringList &command)
{
    Document *doc = w->document();
    PageCanvas *canvas = w->canvas();
    const QString original = fr + QStringLiteral("/werkkzeug3/data/kkrieger.k");
    check(QStringLiteral("kkrieger.k opens"), w->openUrl(QUrl::fromLocalFile(original)));
    const QString openedSum = docSum(doc);
    quint32 textureId = 0;
    const quint32 hscb = findOp(doc, texture, QStringLiteral("HSCB"), &textureId);
    canvas->select(textureId);
    const QString want = referenceChecksum(fr, texture);
    check(QStringLiteral("the preview draws the texture: the reference table's checksum"), previewSettled(w, [&] { return w->preview()->checksum() == want; }) && !want.isEmpty(), w->preview()->checksum());
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::P});
        in.wait(200);
    });
    check(QStringLiteral("the person pins the preview to the texture (Ctrl+P) and looks at the operators above"), w->preview()->pinned() && w->preview()->shownOperator() == textureId);
    check(QStringLiteral("before the partner comes nothing is marked on the page"), canvas->marks().isEmpty());

    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    const QString partnerScenario = scenario == QLatin1String("show-apply") ? QStringLiteral("partner-apply") : scenario == QLatin1String("show-ask") ? QStringLiteral("partner-ask") : QStringLiteral("partner-suggest");
    args << w->partners()->socketPath() << partnerScenario;
    auto partnerDone = [&] {
        return partnerProcess.state() == QProcess::NotRunning;
    };
    CompareView *compare = w->compare();
    QString predicted; // the "after" picture the second preview showed for a suggestion

    if (scenario == QLatin1String("show-ask")) {
        // the question comes inside the partner's call, with the two pictures in it; the proof's person watches from a timer
        bool asked = false, pictured = false, settled = false;
        QString before, after, verdict;
        QTimer person;
        QObject::connect(&person, &QTimer::timeout, [&] {
            QDialog *dialog = w->partners()->askDialog();
            if (asked || !dialog || !dialog->isVisible()) {
                return;
            }
            auto *inside = dialog->findChild<CompareView *>(QStringLiteral("askCompare"));
            if (!inside || inside->busy() || inside->afterChecksum().isEmpty()) {
                return; // the pictures are still being drawn
            }
            asked = true;
            person.stop();
            settled = true;
            before = inside->beforeChecksum();
            after = inside->afterChecksum();
            verdict = dialog->findChild<QLabel *>(QStringLiteral("compareVerdict"))->text();
            pictured = capture(QStringLiteral("s40-asked-with-pictures"));
            dialog->findChild<QPushButton *>(QStringLiteral("askTake"))->click();
        });
        person.start(100);
        partnerProcess.start(command.constFirst(), args);
        check(QStringLiteral("the person is asked at once, and the question holds the two pictures"), waitFor([&] { return asked && w->partners()->askDialog() == nullptr; }, 90000) && settled);
        check(QStringLiteral("picture: the question with the pictures"), pictured);
        check(QStringLiteral("in the question: the texture as it is (the reference's checksum) and as it would be (another picture)"), before == want && !after.isEmpty() && after != want, before + QStringLiteral(" / ") + after);
        predicted = after;
        check(QStringLiteral("taken there, the pinned picture is the one the question showed as \"after\""), previewSettled(w, [&] { return w->preview()->checksum() == predicted; }), w->preview()->checksum());
    } else {
        partnerProcess.start(command.constFirst(), args);
    }
    check(QStringLiteral("the partner starts"), partnerProcess.state() != QProcess::NotRunning || partnerProcess.exitCode() == 0);

    if (scenario == QLatin1String("show-apply")) {
        check(QStringLiteral("the partner's step is applied"), waitFor([&] { return doc->appliedSteps() == 1; }, 90000));
        const QList<Touched> marks = canvas->marks();
        check(QStringLiteral("the operator the partner changed is marked on the page"), marks.size() == 1 && marks[0].id == hscb && marks[0].kind == SWZ_TOUCH_CHANGED, QString::number(marks.size()));
        check(QStringLiteral("the second preview comes forward"), waitFor([&] { return compare->isVisible(); }, 5000));
        check(QStringLiteral("it shows the pinned texture before the partner's step (the reference's checksum) and after it"),
              compareSettled(w, [&] { return !compare->afterChecksum().isEmpty(); }) && compare->operatorId() == textureId && compare->beforeChecksum() == want && compare->afterChecksum() != want && compare->headline().contains(QStringLiteral("sdk-partner")),
              compare->beforeChecksum() + QStringLiteral(" / ") + compare->afterChecksum() + QStringLiteral(" / ") + compare->headline());
        predicted = compare->afterChecksum();
        check(QStringLiteral("the pinned preview shows the same \"after\""), previewSettled(w, [&] { return w->preview()->checksum() == predicted; }), w->preview()->checksum());
        check(QStringLiteral("picture: the partner's change marked, before and after side by side"), capture(QStringLiteral("s20-applied-marked-compared")));
        check(QStringLiteral("the partner ends"), waitFor(partnerDone, 60000));
        check(QStringLiteral("where the person's way allows: Undo is offered, Take and Drop are not"), compare->undoButton()->isVisible() && !compare->takeButton()->isVisible() && !compare->dropButton()->isVisible());
        check(QStringLiteral("a real click on Undo This Step takes the partner's step back"), clickWidget(compare->undoButton()) && doc->appliedSteps() == 0 && docSum(doc) == openedSum);
        check(QStringLiteral("the mark is gone and the picture is the reference again"), canvas->marks().isEmpty() && previewSettled(w, [&] { return w->preview()->checksum() == want; }), w->preview()->checksum());
    } else if (scenario == QLatin1String("show-suggest") || scenario == QLatin1String("show-drop")) {
        check(QStringLiteral("the partner's change waits as a suggestion"), waitFor([&] { return doc->suggestionWaits(); }, 90000));
        const QList<Touched> marks = canvas->marks();
        check(QStringLiteral("the operator the partner wants to change is marked on the page"), marks.size() == 1 && marks[0].id == hscb && marks[0].kind == SWZ_TOUCH_CHANGED, QString::number(marks.size()));
        check(QStringLiteral("the project is as it was: its bytes, and the pinned picture"), docSum(doc) == openedSum && previewSettled(w, [&] { return w->preview()->checksum() == want; }), w->preview()->checksum());
        check(QStringLiteral("the second preview shows the texture as it is (the reference's checksum) and as it would be"),
              compareSettled(w, [&] { return !compare->afterChecksum().isEmpty(); }) && compare->operatorId() == textureId && compare->beforeChecksum() == want && compare->afterChecksum() != want && compare->headline().contains(QStringLiteral("sdk-partner")),
              compare->beforeChecksum() + QStringLiteral(" / ") + compare->afterChecksum());
        predicted = compare->afterChecksum();
        check(QStringLiteral("looking at the other side changed nothing"), docSum(doc) == openedSum && doc->suggestionWaits());
        check(QStringLiteral("picture: the suggestion marked, as it is and as it would be"), capture(scenario == QLatin1String("show-suggest") ? QStringLiteral("s30-suggestion-marked-compared") : QStringLiteral("s35-suggestion-before-drop")));
        check(QStringLiteral("where the person's way allows: Take and Drop are offered, Undo is not"), compare->takeButton()->isVisible() && compare->dropButton()->isVisible() && !compare->undoButton()->isVisible());
        if (scenario == QLatin1String("show-suggest")) {
            check(QStringLiteral("a real click on Take: the step is applied under the partner's name"), clickWidget(compare->takeButton()) && doc->appliedSteps() == 1 && doc->journal().constFirst().partner);
            check(QStringLiteral("the pinned picture is the one the second preview showed as \"after\""), previewSettled(w, [&] { return w->preview()->checksum() == predicted; }), w->preview()->checksum());
            check(QStringLiteral("the mark stays on the changed operator, and Undo is now offered"), canvas->marks().size() == 1 && compareSettled(w) && compare->undoButton()->isVisible());
            check(QStringLiteral("picture: taken"), capture(QStringLiteral("s31-taken")));
        } else {
            check(QStringLiteral("a real click on Drop: the journal is empty and the project's bytes are the opened file's"), clickWidget(compare->dropButton()) && doc->journal().isEmpty() && docSum(doc) == openedSum);
            check(QStringLiteral("the mark is gone"), canvas->marks().isEmpty());
            check(QStringLiteral("picture: dropped"), capture(QStringLiteral("s36-dropped")));
        }
        check(QStringLiteral("the partner ends"), waitFor(partnerDone, 60000));
    } else {
        check(QStringLiteral("the partner ends"), waitFor(partnerDone, 60000));
        check(QStringLiteral("the taken step is the partner's, and its operator is marked"), doc->appliedSteps() == 1 && doc->journal().constFirst().partner && canvas->marks().size() == 1 && canvas->marks()[0].id == hscb);
    }
    const QByteArray answer = partnerProcess.readAllStandardOutput();
    QFile record(outDir + QLatin1Char('/') + scenario + QStringLiteral(".partner.json"));
    if (record.open(QIODevice::WriteOnly)) {
        record.write(answer);
        record.close();
    }
    const QJsonObject said = QJsonDocument::fromJson(answer).object();
    check(QStringLiteral("the partner's own record ends well"), partnerProcess.exitCode() == 0 && said.value(QLatin1String("failed")).toInt(-1) == 0, QStringLiteral("exit %1, %2").arg(partnerProcess.exitCode()).arg(QString::fromUtf8(answer.left(300))));
    check(QStringLiteral("the partner drew the texture before its change to the reference's picture"), said.value(QLatin1String("before")).toString() == want, said.value(QLatin1String("before")).toString());
    if (scenario == QLatin1String("show-apply")) {
        check(QStringLiteral("the \"after\" the window showed is the picture the partner itself drew after its change"), said.value(QLatin1String("after")).toString() == predicted, said.value(QLatin1String("after")).toString());
    }
    check(QStringLiteral("Farbrausch's file was never written"), sha256(fileBytes(original)) == said.value(QLatin1String("file_sha256")).toString());
    return 0;
}

/// A partner draws many pictures while the person goes on working: how long does the window stand still?
int partnerDraws(MainWindow *w, const QString &fr, const QStringList &command)
{
    Document *doc = w->document();
    PageCanvas *canvas = w->canvas();
    const QString original = fr + QStringLiteral("/werkkzeug3/data/kkrieger.k");
    check(QStringLiteral("kkrieger.k opens"), w->openUrl(QUrl::fromLocalFile(original)));
    // the largest page, by the operators it shows, and the page with 583
    int largest = 0, most = 0, page583 = -1;
    for (int page = 0; page < doc->pageCount(); ++page) {
        const int n = int(doc->pageOps(page).size());
        if (n > most) {
            most = n;
            largest = page;
        }
        if (n == 583) {
            page583 = page;
        }
    }
    check(QStringLiteral("the project's largest page shows 748 operators, and one page shows 583"), most == 748 && page583 >= 0,
          QStringLiteral("largest: page %1 \"%2\", %3 operators; 583: page %4 \"%5\"").arg(largest).arg(doc->pageName(largest)).arg(most).arg(page583).arg(page583 >= 0 ? doc->pageName(page583) : QString()));
    QElapsedTimer clock;
    for (int page : {page583, largest}) {
        if (page < 0) {
            continue;
        }
        clock.restart();
        canvas->setPage(page);
        canvas->repaint();
        QCoreApplication::processEvents();
        const qint64 showMs = clock.elapsed();
        const QList<OpView> onPage = doc->pageOps(page);
        // what a drag costs there: one trial of a place for each cell the pointer crosses
        clock.restart();
        int trials = 0;
        for (int i = 0; i < 40; ++i) {
            const OpView &op = onPage[i * 7 % onPage.size()];
            doc->tryPlace(op.id, 0, page, op.x + 1 + i % 3, op.y, op.width);
            ++trials;
        }
        const double trialMs = double(clock.elapsed()) / trials;
        out << "page \"" << doc->pageName(page) << "\", " << onPage.size() << " operators: shown and painted in " << showMs << " ms; a place tried there (the whole project's connections worked out again) "
            << QString::number(trialMs, 'f', 1) << " ms each, over " << trials << " trials\n";
        check(QStringLiteral("on the page with %1 operators a tried place answers fast enough to follow the pointer (under 50 ms), and the page shows in under half a second").arg(onPage.size()), trialMs < 50.0 && showMs < 500,
              QStringLiteral("%1 ms, %2 ms").arg(trialMs, 0, 'f', 1).arg(showMs));
    }
    const QList<OpView> ops = doc->pageOps(largest);
    check(QStringLiteral("picture: the largest page"), capture(QStringLiteral("p01-largest-page")));

    // the window's own heartbeat: the longest time between two turns of its event loop, while the partner draws
    QElapsedTimer beat;
    beat.start();
    qint64 lastBeat = 0, longest = 0, longestWhileDrawing = 0, beats = 0, drawingMs = 0;
    int mostAtOnce = 0;
    QTimer heart;
    QObject::connect(&heart, &QTimer::timeout, [&] {
        const qint64 now = beat.elapsed(), gap = now - lastBeat;
        lastBeat = now;
        ++beats;
        longest = qMax(longest, gap);
        if (w->partners()->drawingsUnderWay() > 0) {
            longestWhileDrawing = qMax(longestWhileDrawing, gap);
            drawingMs += gap;
            mostAtOnce = qMax(mostAtOnce, w->partners()->drawingsUnderWay());
        }
    });
    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    args << w->partners()->socketPath() << QStringLiteral("partner-draws") << QStringLiteral("%1,%2").arg(largest).arg(page583);
    heart.start(2);
    partnerProcess.start(command.constFirst(), args);
    check(QStringLiteral("the partner starts"), partnerProcess.waitForStarted(10000));
    // meanwhile the person selects operators on the page, by real clicks, one after the other
    int clicks = 0, landed = 0;
    const QString beforeSum = docSum(doc);
    while (partnerProcess.state() != QProcess::NotRunning && clicks < 400) {
        const OpView &op = ops[(clicks * 13 + 5) % ops.size()];
        w->canvasScroll()->ensureVisible(canvas->opRect(op.id).center().x(), canvas->opRect(op.id).center().y(), 120, 80);
        QCoreApplication::processEvents();
        const QPoint p = canvas->mapToGlobal(canvas->opRect(op.id).center());
        runInput([&](RealInput &in) {
            in.click(p);
        });
        ++clicks;
        landed += canvas->selected() == op.id;
    }
    check(QStringLiteral("the partner ends"), waitFor([&] { return partnerProcess.state() == QProcess::NotRunning; }, 180000));
    heart.stop();
    const QByteArray answer = partnerProcess.readAllStandardOutput();
    QFile record(outDir + QStringLiteral("/partner-draws.partner.json"));
    if (record.open(QIODevice::WriteOnly)) {
        record.write(answer);
        record.close();
    }
    const QJsonObject said = QJsonDocument::fromJson(answer).object();
    const QJsonArray drawn = said.value(QLatin1String("drawn")).toArray();
    int same = 0, onPage = 0;
    double drawSeconds = 0, slowest = 0, callSeconds = 0;
    QString slowestName;
    for (const QJsonValue &v : drawn) {
        const QJsonObject o = v.toObject();
        const QString name = o.value(QLatin1String("name")).toString();
        same += !o.value(QLatin1String("refused")).toBool() && o.value(QLatin1String("sha256")).toString() == referenceChecksum(fr, name);
        onPage += o.value(QLatin1String("page")).toInt() == largest || o.value(QLatin1String("page")).toInt() == page583;
        drawSeconds += o.value(QLatin1String("seconds")).toDouble();
        callSeconds += o.value(QLatin1String("call_seconds")).toDouble();
        if (o.value(QLatin1String("seconds")).toDouble() > slowest) {
            slowest = o.value(QLatin1String("seconds")).toDouble();
            slowestName = name;
        }
    }
    check(QStringLiteral("the partner's own record ends well"), partnerProcess.exitCode() == 0 && said.value(QLatin1String("failed")).toInt(-1) == 0, QStringLiteral("exit %1, %2").arg(partnerProcess.exitCode()).arg(QString::fromUtf8(answer.left(300))));
    check(QStringLiteral("every picture the partner was given is the reference table's for that texture"), !drawn.isEmpty() && same == drawn.size(), QStringLiteral("%1 of %2").arg(same).arg(drawn.size()));
    check(QStringLiteral("the partner drew the textures of the largest page and of the page with 583 operators, and the twenty heaviest of the project"), onPage >= said.value(QLatin1String("on_page")).toInt() && said.value(QLatin1String("on_page")).toInt() > 0 && drawn.size() == said.value(QLatin1String("on_page")).toInt() + 20,
          QStringLiteral("%1 on the page, %2 in all").arg(said.value(QLatin1String("on_page")).toInt()).arg(drawn.size()));
    check(QStringLiteral("every real click of the person's landed while the partner drew"), clicks > 5 && landed == clicks, QStringLiteral("%1 of %2").arg(landed).arg(clicks));
    check(QStringLiteral("the person's clicks changed nothing in the project, and the partner's drawings did not either"), docSum(doc) == beforeSum && doc->journal().isEmpty());
    check(QStringLiteral("the drawings ran in processes of their own: one at a time for this partner"), mostAtOnce == 1, QString::number(mostAtOnce));
    out << "the partner drew " << drawn.size() << " pictures in " << said.value(QLatin1String("wall_seconds")).toDouble() << " s (the operators' own time " << QString::number(drawSeconds, 'f', 3) << " s; the slowest, "
        << slowestName << ", " << QString::number(slowest, 'f', 3) << " s; the calls as the partner timed them " << QString::number(callSeconds, 'f', 3) << " s)\n";
    out << "the window: " << beats << " turns of its event loop; a drawing was under way for " << drawingMs << " ms; the longest standstill while one was under way " << longestWhileDrawing << " ms; the longest overall " << longest << " ms; "
        << clicks << " real clicks, " << landed << " landed\n";
    out << "the window's thread was held longest by a drawing's two halves (finding the texture, making the answer) for " << w->partners()->longestHeldByDrawingMs() << " ms; by another tool for " << w->partners()->longestHeldMs()
        << " ms (" << w->partners()->longestHeldBy() << ", which runs in the window's thread)\n";
    // A quarter of a second, and a fifth of the slowest picture's own time: the first holds on a machine at rest
    // (32 ms was measured), both hold while other work loads the machine (131 ms, with pictures that then took
    // up to 1.5 s each). Before this milestone the window stood still for each picture's whole time.
    check(QStringLiteral("from a partner's draw request to its answer the window never stood still for a quarter of a second, nor for a fifth of the slowest picture's own time"),
          longestWhileDrawing < 250 && drawingMs > 0 && w->partners()->longestHeldByDrawingMs() < 250 && double(longestWhileDrawing) < slowest * 1000 / 5,
          QStringLiteral("%1 ms between two turns; %2 ms held by a drawing's halves; the slowest picture took %3 ms").arg(longestWhileDrawing).arg(w->partners()->longestHeldByDrawingMs()).arg(slowest * 1000, 0, 'f', 0));
    check(QStringLiteral("drawn in the window's own thread, as before this milestone, the same pictures would have held it for their whole time"), drawSeconds * 1000 > 10 * longestWhileDrawing,
          QStringLiteral("%1 ms of drawing against %2 ms").arg(drawSeconds * 1000, 0, 'f', 0).arg(longestWhileDrawing));
    return 0;
}

/// The installed files: the program's icon and the type of werkkzeug3's project files.
int desktop(MainWindow *w, const QString &fr)
{
    const QIcon icon = MainWindow::programIcon();
    check(QStringLiteral("the desktop's icon theme has the program's icon (the installed SVG)"), QIcon::hasThemeIcon(QStringLiteral("stereowerkkzeug")));
    const QImage drawn = icon.pixmap(256, 256).toImage();
    drawn.save(outDir + QStringLiteral("/icon-256.png"));
    QSet<QRgb> colours;
    for (int y = 0; y < drawn.height(); y += 4) {
        for (int x = 0; x < drawn.width(); x += 4) {
            colours.insert(drawn.pixel(x, y));
        }
    }
    check(QStringLiteral("it draws: a picture with many colours, not an empty square"), !drawn.isNull() && colours.size() > 8, QString::number(colours.size()));
    check(QStringLiteral("the window carries it"), !w->windowIcon().isNull() || !QApplication::windowIcon().isNull());
    QMimeDatabase db;
    const QString type = QStringLiteral("application/x-werkkzeug3-project");
    check(QStringLiteral("the type is known to the desktop"), db.mimeTypeForName(type).isValid() && db.mimeTypeForName(type).iconName() == QLatin1String("stereowerkkzeug"), db.mimeTypeForName(type).iconName());
    // every project file of fr_public, by its content alone and by its name
    int files = 0, byContent = 0, byName = 0;
    QStringList missed;
    QDirIterator it(fr, {QStringLiteral("*.k")}, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString path = it.next();
        ++files;
        const bool c = db.mimeTypeForData(fileBytes(path)).name() == type;
        byContent += c;
        byName += db.mimeTypeForFile(path, QMimeDatabase::MatchExtension).name() == type;
        if (!c) {
            missed << QFileInfo(path).fileName();
        }
    }
    check(QStringLiteral("all 23 project files of fr_public are that type by their content (both outer forms, four versions)"), files == 23 && byContent == 23, QStringLiteral("%1 of %2; not: %3").arg(byContent).arg(files).arg(missed.join(QLatin1Char(' '))));
    check(QStringLiteral("and by their name"), byName == 23, QString::number(byName));
    check(QStringLiteral("control: a text file with the name's ending is not that type by its content"), db.mimeTypeForData(QByteArray("just some text\n")).name() != type);
    check(QStringLiteral("control: a file that only begins with \"nova\" is not"), db.mimeTypeForData(QByteArray("nova scotia is a province of Canada\n")).name() != type);
    // the desktop entry names the type and the icon
    const QByteArray entry = fileBytes(QStandardPaths::locate(QStandardPaths::ApplicationsLocation, QStringLiteral("org.sparkylinux.sparkystereo.werkkzeug.desktop")));
    check(QStringLiteral("the installed desktop entry opens that type and names the icon"), entry.contains("MimeType=application/x-werkkzeug3-project;") && entry.contains("Icon=stereowerkkzeug\n"));
    // opened as the desktop would open it: the file's name as the program's argument is milestone 4's; here the
    // open dialog, with the type's name in its filter
    const QString original = fr + QStringLiteral("/werkkzeug3/data/kkrieger.k");
    bool pictured = false;
    QString dialogClass;
    runInput([&](RealInput &in) {
        in.key({RealInput::Ctrl, RealInput::O});
        if (!modalFromThread<QDialog>(10000)) {
            return;
        }
        onWindow([&] {
            dialogClass = QString::fromLatin1(QApplication::activeModalWidget()->metaObject()->className());
        });
        in.text(original);
        pictured = captureInThread(QStringLiteral("d01-open-dialog"));
        in.key({RealInput::Enter});
        in.wait(1500);
    });
    out << "the open dialog is a " << dialogClass << "\n";
    check(QStringLiteral("picture: the open dialog"), pictured);
    check(QStringLiteral("the open dialog, driven by real keys, opens kkrieger.k"), w->url() == QUrl::fromLocalFile(original) && w->document()->info().ops == 29347, w->url().toString());
    check(QStringLiteral("picture: the window with its icon"), capture(QStringLiteral("d02-window")));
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
#include "stereo-scenarios.inc"
#include "fit-scenarios.inc"
#include "m8-scenarios.inc"
#include "m9-scenarios.inc"
#include "m10-scenarios.inc"
#include "room-scenarios.inc"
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
    const bool fills = QStringList{QStringLiteral("build"), QStringLiteral("look"), QStringLiteral("examples"), QStringLiteral("show-apply"), QStringLiteral("show-suggest"), QStringLiteral("show-drop"),
                                   QStringLiteral("show-ask"), QStringLiteral("partner-draws"), QStringLiteral("desktop"), QStringLiteral("stereo-relief"),
                                   QStringLiteral("stereo-pair"), QStringLiteral("stereo-refused"), QStringLiteral("stereo-photo"), QStringLiteral("stereo-examples"),
                                   QStringLiteral("fit-tool"), QStringLiteral("fit-photo"), QStringLiteral("fit-partner"), QStringLiteral("fit-partner-suggest"), QStringLiteral("stereo-partner"),
                                   QStringLiteral("corrections"), QStringLiteral("panel-fits"), QStringLiteral("fit-real"), QStringLiteral("material"), QStringLiteral("depth16"), QStringLiteral("fit-options"),
                                   QStringLiteral("glyphs"), QStringLiteral("font-missing"), QStringLiteral("fit-counts"),
                                   QStringLiteral("fit-seeds"), QStringLiteral("fit-seeds-nofonts"), QStringLiteral("fit-seeds-partner"), QStringLiteral("notes")}
                           .contains(scenario);
    if (scenario.startsWith(QLatin1String("fit-partner")) || scenario == QLatin1String("stereo-partner") || scenario == QLatin1String("fit-seeds-partner") || scenario == QLatin1String("notes")) {
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Partners"));
        group.writeEntry("Mode", scenario == QLatin1String("fit-partner-suggest") ? "SuggestOnly" : "ApplyAndShow");
        group.sync();
    }
    if (scenario == QLatin1String("stereo-pair") || scenario == QLatin1String("stereo-photo") || scenario == QLatin1String("stereo-examples") || scenario == QLatin1String("stereo-refused") || scenario == QLatin1String("stereo-none")) {
        // the person's opt-out, kept from an earlier run: these scenarios start flat and mark Show in 3D themselves
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("3D"));
        group.writeEntry("Show", false);
        group.sync();
    }
    if (scenario.startsWith(QLatin1String("show-")) || scenario == QLatin1String("partner-draws")) {
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Partners"));
        group.writeEntry("Mode", scenario == QLatin1String("show-ask") ? "AskEachTime" : scenario == QLatin1String("show-apply") || scenario == QLatin1String("partner-draws") ? "ApplyAndShow" : "SuggestOnly");
        group.sync();
    }
    if (scenario == QLatin1String("font-missing")) {
        // this proof's machine: its font folders are one folder with five font files, copied from the system's,
        // so that a font can be taken away and put back. Set before the window lists the machine's fonts.
        const QString dir = outDir + QStringLiteral("/machine-fonts");
        QDir().mkpath(dir);
        const QStringList wanted = {QStringLiteral("fa-solid-900.ttf"), QStringLiteral("DejaVuSans.ttf"), QStringLiteral("LiberationSans-Regular.ttf"), QStringLiteral("NotoSansSymbols2-Regular.ttf"), QStringLiteral("D050000L.otf")};
        QDirIterator it(QStringLiteral("/usr/share/fonts"), QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString f = it.next();
            if (wanted.contains(QFileInfo(f).fileName()) && !QFileInfo::exists(dir + QLatin1Char('/') + QFileInfo(f).fileName())) {
                QFile::copy(f, dir + QLatin1Char('/') + QFileInfo(f).fileName());
            }
        }
        qputenv("SWZ_FONT_DIRS", QFile::encodeName(dir));
    }
    if (scenario == QLatin1String("fit-seeds-nofonts")) {
        // this proof's machine has no font at all: its font folders are one empty folder
        const QString dir = outDir + QStringLiteral("/no-fonts");
        QDir().mkpath(dir);
        qputenv("SWZ_FONT_DIRS", QFile::encodeName(dir));
    }
    QApplication::setWindowIcon(MainWindow::programIcon());
    auto *window = new MainWindow;
    // the preview's room is measured at the size of whatever screen the session gives: the window fills it too
    const bool room = scenario == QLatin1String("preview-room");
    if (fills || room) {
        // the scenarios that send real input: the window fills the private screen, so that a place in the
        // window is the same place on the screen the compositor's pointer moves over
        window->showFullScreen();
    } else {
        window->resize(1240, 760);
        window->show();
    }
    if (!QTest::qWaitForWindowExposed(window, 20000)) {
        out << "the window never appeared\n";
        return 2;
    }
    if (fills) {
        QTest::qWaitFor([&] { return window->isFullScreen() && window->size() == QSize(1280, 800); }, 5000);
    }
    if (room) {
        QTest::qWaitFor([&] { return window->isFullScreen() && window->size() == window->screen()->geometry().size(); }, 5000);
    }
    if (scenario == QLatin1String("fit-tool")) {
        fitTool(window, fr);
    } else if (scenario == QLatin1String("fit-photo")) {
        fitPhoto(window, fr);
    } else if (scenario == QLatin1String("fit-partner") || scenario == QLatin1String("fit-partner-suggest")) {
        fitPartner(window, fr, scenario, args.mid(4));
    } else if (scenario == QLatin1String("stereo-partner")) {
        stereoPartner(window, fr, args.mid(4));
    } else if (scenario == QLatin1String("corrections")) {
        corrections(window, fr);
    } else if (scenario == QLatin1String("panel-fits")) {
        panelFits(window, fr);
    } else if (scenario == QLatin1String("fit-real")) {
        fitReal(window, fr);
    } else if (scenario == QLatin1String("stereo-relief")) {
        stereoRelief(window, fr);
    } else if (scenario == QLatin1String("stereo-pair")) {
        stereoPair(window, fr);
    } else if (scenario == QLatin1String("stereo-refused")) {
        stereoRefused(window, fr);
    } else if (scenario == QLatin1String("stereo-none")) {
        noStereoDesktop(window, fr);
    } else if (scenario == QLatin1String("stereo-photo")) {
        stereoPhoto(window, fr);
    } else if (scenario == QLatin1String("stereo-examples")) {
        stereoExamples(window, fr);
    } else if (scenario == QLatin1String("preview-room")) {
        previewRoom(window, fr);
    } else if (scenario == QLatin1String("material")) {
        materialView(window, fr);
    } else if (scenario == QLatin1String("depth16")) {
        depthSixteen(window, fr);
    } else if (scenario == QLatin1String("fit-options")) {
        fitOptions(window, fr);
    } else if (scenario == QLatin1String("glyphs")) {
        glyphs(window, fr);
    } else if (scenario == QLatin1String("font-missing")) {
        fontMissing(window, fr);
    } else if (scenario == QLatin1String("fit-counts")) {
        fitCounts(window, fr);
    } else if (scenario == QLatin1String("fit-seeds")) {
        fitSeeds(window, fr);
    } else if (scenario == QLatin1String("fit-seeds-nofonts")) {
        fitSeedsNoFonts(window, fr);
    } else if (scenario == QLatin1String("fit-seeds-partner")) {
        fitSeedsPartner(window, fr, scenario, args.mid(4));
    } else if (scenario == QLatin1String("notes")) {
        notesSaid(window, fr, scenario, args.mid(4));
    } else if (scenario == QLatin1String("open-edit")) {
        openEdit(window, fr);
    } else if (scenario == QLatin1String("build")) {
        build(window, fr);
    } else if (scenario == QLatin1String("look")) {
        look(window, fr);
    } else if (scenario == QLatin1String("examples")) {
        examples(window, fr);
    } else if (scenario.startsWith(QLatin1String("show-"))) {
        show(window, fr, scenario, args.mid(4));
    } else if (scenario == QLatin1String("partner-draws")) {
        partnerDraws(window, fr, args.mid(4));
    } else if (scenario == QLatin1String("desktop")) {
        desktop(window, fr);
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
