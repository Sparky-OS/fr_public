// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "partnershub.h"
#include "fittool.h"
#include "compareview.h"
#include "core.h"
#include "drawing.h"
#include "preview.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KMessageWidget>
#include <KSharedConfig>
#include <QButtonGroup>
#include <QDialog>
#include <QDialogButtonBox>
#include <QElapsedTimer>
#include <QFile>
#include <QGroupBox>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLabel>
#include <QListWidget>
#include <QLocalServer>
#include <QLocalSocket>
#include <QPushButton>
#include <QRadioButton>
#include <QStandardPaths>
#include <QTimer>
#include <QVBoxLayout>

#include <stereo_werkkzeug_front.h>
#include <sys/stat.h>

namespace
{
const char *const modeKeys[] = {"", "ApplyAndShow", "SuggestOnly", "AskEachTime"};
}

PartnersHub::PartnersHub(Document *doc, QWidget *window)
    : QObject(window)
    , m_doc(doc)
    , m_window(window)
    , m_panel(new QWidget(window))
    , m_server(new QLocalServer(this))
{
    auto *layout = new QVBoxLayout(m_panel);
    m_problem = new KMessageWidget(m_panel);
    m_problem->setMessageType(KMessageWidget::Warning);
    m_problem->setCloseButtonVisible(false);
    m_problem->setWordWrap(true);
    m_problem->hide();
    layout->addWidget(m_problem);
    m_listenLabel = new QLabel(m_panel);
    m_listenLabel->setObjectName(QStringLiteral("partnersListen"));
    m_listenLabel->setWordWrap(true);
    m_listenLabel->setTextInteractionFlags(Qt::TextSelectableByMouse);
    layout->addWidget(m_listenLabel);
    auto *modeRow = new QHBoxLayout;
    m_modeLabel = new QLabel(m_panel);
    m_modeLabel->setObjectName(QStringLiteral("partnersMode"));
    m_modeLabel->setWordWrap(true);
    modeRow->addWidget(m_modeLabel, 1);
    m_choose = new QPushButton(i18nc("@action:button", "Choose…"), m_panel);
    m_choose->setObjectName(QStringLiteral("partnersChoose"));
    modeRow->addWidget(m_choose);
    layout->addLayout(modeRow);
    connect(m_choose, &QPushButton::clicked, this, [this] {
        askMode(QString());
    });

    m_suggestion = new QGroupBox(i18nc("@title:group", "A suggestion waits for your answer"), m_panel);
    m_suggestion->setObjectName(QStringLiteral("partnersSuggestion"));
    auto *sl = new QVBoxLayout(m_suggestion);
    m_suggestionText = new QLabel(m_suggestion);
    m_suggestionText->setObjectName(QStringLiteral("partnersSuggestionText"));
    m_suggestionText->setWordWrap(true);
    sl->addWidget(m_suggestionText);
    auto *buttons = new QHBoxLayout;
    m_take = new QPushButton(QIcon::fromTheme(QStringLiteral("dialog-ok-apply")), i18nc("@action:button take a partner's suggestion into the project", "Take"), m_suggestion);
    m_take->setObjectName(QStringLiteral("partnersTake"));
    m_drop = new QPushButton(QIcon::fromTheme(QStringLiteral("edit-delete")), i18nc("@action:button drop a partner's suggestion", "Drop"), m_suggestion);
    m_drop->setObjectName(QStringLiteral("partnersDrop"));
    buttons->addWidget(m_take);
    buttons->addWidget(m_drop);
    buttons->addStretch(1);
    sl->addLayout(buttons);
    layout->addWidget(m_suggestion);
    connect(m_take, &QPushButton::clicked, this, &PartnersHub::takeSuggestion);
    connect(m_drop, &QPushButton::clicked, this, &PartnersHub::dropSuggestion);

    m_activity = new QListWidget(m_panel);
    m_activity->setObjectName(QStringLiteral("partnersActivity"));
    m_activity->setAccessibleName(i18nc("@info accessible name", "What partners did"));
    m_activity->setMinimumHeight(48);
    layout->addWidget(m_activity, 1);

    connect(m_server, &QLocalServer::newConnection, this, &PartnersHub::accept);
    connect(doc, &Document::changed, this, &PartnersHub::refreshPanel);
    refreshPanel();
}

void PartnersHub::takeSuggestion()
{
    const QList<StepView> j = m_doc->journal();
    QString partner, label;
    for (const StepView &s : j) {
        if (s.waiting) {
            partner = s.author;
            label = s.label;
        }
    }
    if (m_doc->take()) {
        log(i18nc("@info activity line: partner, step", "You took %1's suggestion: %2", partner, label));
        Q_EMIT applied(0, partner, label);
    }
}

void PartnersHub::dropSuggestion()
{
    if (m_doc->drop()) {
        log(i18nc("@info activity line", "You dropped the suggestion."));
    }
}

/// What the tools are told about this window; the texts it points to live as long as it does.
struct PartnersHub::Host {
    QByteArray projectName;
    swz_partner_host_t host{};
    Host(PartnersHub *hub)
        : projectName(hub->m_projectName.toUtf8())
    {
        host.mode = hub->mode();
        host.project_name = projectName.constData();
        host.how_to_choose = "The person's editor asks once, offering all three, and keeps the answer; the person can change it in the editor's settings. A partner cannot choose for the person.";
        host.limits.memory_mb = uint32_t(hub->m_memoryMb);
        host.limits.seconds = hub->m_seconds;
        host.limits.text_rule = 0;
        host.limits.apart = 1;
        host.limits.canvas = uint32_t(hub->m_canvas);
        host.user = hub;
        host.ask = &PartnersHub::askThunk;
        host.suggestion_waits = &PartnersHub::waitsThunk;
    }
};

PartnersHub::~PartnersHub()
{
    m_server->close(); // removes the socket this window made, and only that
}

bool PartnersHub::listening() const
{
    return m_server->isListening();
}

bool PartnersHub::listen()
{
    const QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (runtime.isEmpty()) {
        m_listenProblem = i18nc("@info", "No runtime folder is set for this session (XDG_RUNTIME_DIR), so the partners' socket cannot be made. AI partners cannot reach this window.");
        refreshPanel();
        return false;
    }
    m_path = runtime + QStringLiteral("/stereo-werkkzeug.sock");
    m_listenProblem.clear();
    // Whatever already has the name is looked at before anything is made: Qt puts a new socket in place by a
    // rename, which would replace a file of the person's without a word. Another window of the person's that
    // answers keeps the name; a socket nobody answers on was left by a window that was ended by force, and is
    // this program's own to clear; anything that is not a socket is left alone.
    struct stat there;
    if (::lstat(QFile::encodeName(m_path).constData(), &there) == 0) {
        if (!S_ISSOCK(there.st_mode)) {
            m_listenProblem = i18nc("@info %1 is a path", "%1 exists and is not a socket. It was left as it is, so the partners' socket cannot be made and AI partners cannot reach this window.", m_path);
        } else {
            QLocalSocket probe;
            probe.connectToServer(m_path);
            if (probe.waitForConnected(300)) {
                probe.disconnectFromServer();
                m_listenProblem = i18nc("@info %1 is a path", "Another Stereo Werkkzeug window holds the partners' socket (%1). AI partners work in that window; this one does not hear them.", m_path);
            } else {
                QLocalServer::removeServer(m_path);
            }
        }
    }
    if (m_listenProblem.isEmpty()) {
        m_server->setSocketOptions(QLocalServer::UserAccessOption); // this user alone
        if (!m_server->listen(m_path)) {
            m_listenProblem = i18nc("@info %1 is a path, %2 the system's reason", "The partners' socket could not be made at %1: %2. AI partners cannot reach this window.", m_path, m_server->errorString());
        }
    }
    refreshPanel();
    return m_server->isListening();
}

quint32 PartnersHub::mode() const
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig();
    config->reparseConfiguration();
    const QString key = config->group(QStringLiteral("Partners")).readEntry("Mode", QString());
    for (quint32 m = 1; m <= 3; ++m) {
        if (key == QLatin1String(modeKeys[m])) {
            return m;
        }
    }
    return SWZ_MODE_NOT_CHOSEN; // nothing kept, or a word this version does not know: nothing is assumed
}

void PartnersHub::setMode(quint32 mode)
{
    KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Partners"));
    if (mode >= 1 && mode <= 3) {
        group.writeEntry("Mode", modeKeys[mode]);
    } else {
        group.deleteEntry("Mode");
    }
    group.sync();
    refreshPanel();
    Q_EMIT modeChanged();
}

QString PartnersHub::modeName(quint32 mode)
{
    switch (mode) {
    case SWZ_MODE_APPLY_AND_SHOW:
        return i18nc("@option:radio a way AI partners work", "Apply and show");
    case SWZ_MODE_SUGGEST_ONLY:
        return i18nc("@option:radio a way AI partners work", "Suggest only");
    case SWZ_MODE_ASK_EACH_TIME:
        return i18nc("@option:radio a way AI partners work", "Ask each time");
    default:
        return i18nc("@info no way of working is chosen yet", "Not chosen yet");
    }
}

QString PartnersHub::modeExplained(quint32 mode)
{
    switch (mode) {
    case SWZ_MODE_APPLY_AND_SHOW:
        return i18nc("@info", "A partner's change is applied at once, under the partner's name, and shown. You undo it like any other step.");
    case SWZ_MODE_SUGGEST_ONLY:
        return i18nc("@info", "A partner's change is kept as a suggestion. The project stays as it is until you take it.");
    case SWZ_MODE_ASK_EACH_TIME:
        return i18nc("@info", "You are asked about each change at once, and the partner waits for your answer.");
    default:
        return i18nc("@info", "Until you choose, every change of a partner is refused. Partners can still read and draw the project.");
    }
}

void PartnersHub::askMode(const QString &partner)
{
    if (m_modeDialog) {
        m_modeDialog->raise();
        return;
    }
    auto *dialog = new QDialog(m_window);
    m_modeDialog = dialog;
    dialog->setObjectName(QStringLiteral("partnersModeDialog"));
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->setWindowTitle(i18nc("@title:window", "How AI Partners Work"));
    dialog->setMinimumWidth(520);
    auto *layout = new QVBoxLayout(dialog);
    auto *lead = new QLabel(dialog);
    lead->setWordWrap(true);
    lead->setText(partner.isEmpty() ? i18nc("@info", "How should AI partners work on your projects?")
                                    : i18nc("@info %1 is the partner's name", "An AI partner has connected: %1. How should AI partners work on your projects?", partner));
    layout->addWidget(lead);
    auto *group = new QButtonGroup(dialog);
    const quint32 kept = mode();
    for (quint32 m = 1; m <= 3; ++m) {
        auto *radio = new QRadioButton(modeName(m), dialog);
        radio->setObjectName(QStringLiteral("mode%1").arg(m));
        radio->setChecked(m == kept); // nothing is set beforehand: only a choice already kept is marked
        group->addButton(radio, int(m));
        layout->addWidget(radio);
        auto *text = new QLabel(modeExplained(m), dialog);
        text->setWordWrap(true);
        text->setIndent(24);
        layout->addWidget(text);
    }
    auto *foot = new QLabel(i18nc("@info", "Your choice is kept and used from now on. You can change it at any time in the settings. Until you choose, every change of a partner is refused."), dialog);
    foot->setWordWrap(true);
    layout->addWidget(foot);
    auto *box = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel, dialog);
    box->button(QDialogButtonBox::Cancel)->setText(i18nc("@action:button close without choosing", "Not Now"));
    box->button(QDialogButtonBox::Ok)->setEnabled(group->checkedId() > 0);
    layout->addWidget(box);
    connect(group, &QButtonGroup::idClicked, dialog, [box] {
        box->button(QDialogButtonBox::Ok)->setEnabled(true);
    });
    connect(box, &QDialogButtonBox::accepted, dialog, [this, dialog, group] {
        if (group->checkedId() > 0) {
            setMode(quint32(group->checkedId()));
        }
        dialog->accept();
    });
    connect(box, &QDialogButtonBox::rejected, dialog, &QDialog::reject);
    dialog->open();
}

void PartnersHub::setLimits(int memoryMb, double seconds)
{
    m_memoryMb = memoryMb;
    m_seconds = seconds;
}

void PartnersHub::log(const QString &line)
{
    m_activity->addItem(line);
    while (m_activity->count() > 200) {
        delete m_activity->takeItem(0);
    }
    m_activity->scrollToBottom();
}

void PartnersHub::refreshPanel()
{
    if (!m_listenProblem.isEmpty() && !m_server->isListening()) {
        m_problem->setText(m_listenProblem);
        m_problem->show();
        m_listenLabel->hide();
    } else {
        m_problem->hide();
        m_listenLabel->show();
        m_listenLabel->setText(m_partners.isEmpty() ? i18nc("@info %1 is a path", "No partner is connected. A partner's server reaches this window at %1.", m_path)
                                                     : i18nc("@info %1 is a list of names", "Connected: %1", m_partners.join(i18nc("separator of a list of names", ", "))));
    }
    const quint32 m = mode();
    m_modeLabel->setText(i18nc("@info %1 is the way of working", "How partners work: %1", modeName(m)));
    m_modeLabel->setToolTip(modeExplained(m));
    bool waits = false;
    for (const StepView &s : m_doc->journal()) {
        if (s.waiting) {
            waits = true;
            m_suggestionText->setText(i18nc("@info %1 is a partner's name, %2 what the step does", "%1 wants to: %2", s.author, s.label));
        }
    }
    m_suggestion->setVisible(waits);
}

void PartnersHub::accept()
{
    while (QLocalSocket *socket = m_server->nextPendingConnection()) {
        m_buffers.insert(socket, QByteArray());
        connect(socket, &QLocalSocket::readyRead, this, [this, socket] {
            m_buffers[socket] += socket->readAll();
            drain();
        });
        connect(socket, &QLocalSocket::disconnected, this, [this, socket] {
            const QString name = socket->property("partner").toString();
            m_buffers.remove(socket);
            m_waiting.remove(socket);
            if (Drawing *drawing = m_draws.take(socket)) { // nobody is left to hear the answer
                drawing->stop();
                drawing->deleteLater();
            }
            socket->deleteLater();
            if (!name.isEmpty()) {
                m_partners.removeOne(name);
                log(i18nc("@info activity line", "%1 disconnected.", name));
                refreshPanel();
            }
        });
    }
}

void PartnersHub::drain()
{
    if (m_busy) { // a call is under way (the person is being asked): the next waits its turn
        return;
    }
    bool again = true;
    while (again) {
        again = false;
        const QList<QLocalSocket *> sockets = m_buffers.keys();
        for (QLocalSocket *socket : sockets) {
            if (!m_buffers.contains(socket) || m_draws.contains(socket) || m_waiting.contains(socket)) {
                continue; // gone, or its picture is still being drawn: its next call waits for that answer
            }
            const qsizetype nl = m_buffers[socket].indexOf('\n');
            if (nl < 0) {
                if (m_buffers[socket].size() > (64 << 20)) { // no line is this long
                    socket->abort();
                }
                continue;
            }
            const QByteArray line = m_buffers[socket].left(nl);
            m_buffers[socket].remove(0, nl + 1);
            m_busy = true;
            QElapsedTimer held;
            held.start();
            handle(socket, line);
            m_busy = false;
            const QString tool = QJsonDocument::fromJson(line).object().value(QLatin1String("tool")).toString();
            if (tool == QLatin1String("draw_texture") || tool == QLatin1String("draw_stereo") || tool == QLatin1String("draw_material") || tool == QLatin1String("fit_picture")) {
                m_heldByDrawMs = qMax(m_heldByDrawMs, held.elapsed());
            } else if (held.elapsed() > m_heldMs && m_askDialog.isNull()) { // the person's own time to answer is not the tool's
                m_heldMs = held.elapsed();
                m_heldBy = tool;
            }
            again = true;
        }
    }
}

uint32_t PartnersHub::askThunk(void *user)
{
    return static_cast<PartnersHub *>(user)->askNow();
}

void PartnersHub::waitsThunk(void *)
{
    // the panel shows the waiting suggestion as soon as the call returns
}

quint32 PartnersHub::askNow()
{
    QString partner, label;
    for (const StepView &s : m_doc->journal()) {
        if (s.waiting) {
            partner = s.author;
            label = s.label;
        }
    }
    refreshPanel();
    QDialog dialog(m_window);
    m_askDialog = &dialog;
    dialog.setObjectName(QStringLiteral("partnersAskDialog"));
    dialog.setWindowTitle(i18nc("@title:window", "A Partner Asks"));
    dialog.setMinimumWidth(480);
    auto *layout = new QVBoxLayout(&dialog);
    auto *text = new QLabel(i18nc("@info %1 is a partner's name, %2 what the step does", "%1 wants to: %2", partner, label), &dialog);
    text->setWordWrap(true);
    layout->addWidget(text);
    auto *explain = new QLabel(i18nc("@info", "Take it and the change is made under the partner's name; you can undo it. Drop it and the project stays as it is."), &dialog);
    explain->setWordWrap(true);
    layout->addWidget(explain);
    if (m_preview) {
        // the picture as it is and as it would be, drawn while the question waits
        auto *compare = new CompareView(m_doc, m_preview, false, &dialog);
        compare->setObjectName(QStringLiteral("askCompare"));
        compare->setLimits(m_memoryMb, m_seconds);
        compare->setMinimumHeight(260);
        layout->addWidget(compare, 1);
    }
    auto *box = new QDialogButtonBox(&dialog);
    QPushButton *take = box->addButton(i18nc("@action:button take a partner's suggestion into the project", "Take"), QDialogButtonBox::AcceptRole);
    take->setObjectName(QStringLiteral("askTake"));
    QPushButton *drop = box->addButton(i18nc("@action:button drop a partner's suggestion", "Drop"), QDialogButtonBox::DestructiveRole);
    drop->setObjectName(QStringLiteral("askDrop"));
    QPushButton *later = box->addButton(i18nc("@action:button leave the suggestion waiting", "Decide Later"), QDialogButtonBox::RejectRole);
    later->setObjectName(QStringLiteral("askLater"));
    layout->addWidget(box);
    quint32 answer = SWZ_ASKED_NO_ANSWER;
    connect(take, &QPushButton::clicked, &dialog, [&] {
        answer = SWZ_ASKED_TOOK;
        dialog.accept();
    });
    connect(drop, &QPushButton::clicked, &dialog, [&] {
        answer = SWZ_ASKED_DROPPED;
        dialog.accept();
    });
    connect(later, &QPushButton::clicked, &dialog, &QDialog::reject);
    dialog.exec();
    if (answer == SWZ_ASKED_TOOK) {
        if (swz_take(m_doc->handle()) != 0) {
            Q_EMIT m_doc->refused(Core::said());
            return SWZ_ASKED_NO_ANSWER;
        }
    } else if (answer == SWZ_ASKED_DROPPED) {
        if (swz_drop(m_doc->handle()) != 0) {
            Q_EMIT m_doc->refused(Core::said());
            return SWZ_ASKED_NO_ANSWER;
        }
    }
    return answer;
}

namespace
{
void answer(QLocalSocket *socket, bool refused, const QByteArray &text, const QByteArray &png, const QJsonObject &refusalCatalogue = {})
{
    QJsonObject o;
    o.insert(QLatin1String("refused"), refused);
    o.insert(QLatin1String("text"), QString::fromUtf8(text));
    if (!png.isEmpty()) {
        o.insert(QLatin1String("png"), QString::fromLatin1(png));
    }
    if (!refusalCatalogue.isEmpty()) {
        o.insert(QLatin1String("refusal_catalogue"), refusalCatalogue);
    }
    socket->write(QJsonDocument(o).toJson(QJsonDocument::Compact) + '\n');
    socket->flush();
}
}

// A partner's picture is drawn like the preview's: by swz-draw, in a process of its own, while the window goes
// on answering the person. The tool's own two halves stand around the drawing (the front library), so the
// answer is the one draw_texture gives everywhere.
void PartnersHub::handleDraw(QLocalSocket *socket, const QString &partner, const QByteArray &args)
{
    const Host hostHolder(this);
    swz_partner_draw_t begun{};
    const int rc = swz_partner_draw_begin(m_doc->handle(), &hostHolder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), &begun);
    if (rc != 0) {
        answer(socket, true, rc == 2 ? QByteArray("The call's arguments are not a JSON object.") : QByteArray("The editor ran out of memory for the answer."), QByteArray());
        return;
    }
    if (begun.refused) {
        answer(socket, true, QByteArray(begun.text, qsizetype(begun.text_len)), QByteArray());
        swz_free(begun.text);
        return;
    }
    const QByteArray graph(reinterpret_cast<const char *>(begun.graph), qsizetype(begun.graph_len));
    swz_free(begun.graph);
    const quint32 id = begun.id, generation = m_doc->generation();
    auto *drawing = new Drawing(this);
    m_draws.insert(socket, drawing);
    connect(drawing, &Drawing::finished, this, [this, socket, partner, args, id, generation](const Drawn &d) {
        drawEnded(socket, partner, args, id, generation, d);
    });
    drawing->start(graph, m_memoryMb, m_seconds, begun.text_rule != 0, m_canvas, int(swz_bits(m_doc->handle())));
}

void PartnersHub::drawEnded(QLocalSocket *socket, const QString &partner, const QByteArray &args, quint32 id, quint32 generation, const Drawn &d)
{
    Drawing *drawing = m_draws.value(socket);
    if (!drawing) {
        return; // the partner left meanwhile
    }
    QElapsedTimer held;
    held.start();
    if (!d.ok) {
        answer(socket, true, d.refusalEnglish.toUtf8(), QByteArray());
    } else if (generation != m_doc->generation() || !m_doc->isOpen()) {
        answer(socket, true, "The person opened another project while the picture was being drawn; call draw_texture again.", QByteArray());
    } else {
        const Host hostHolder(this);
        swz_picture_t picture{};
        picture.width = d.width;
        picture.height = d.height;
        picture.rgba = reinterpret_cast<uint8_t *>(const_cast<char *>(d.rgba.constData())); // read only by the second half
        picture.ops = d.ops;
        picture.text_handed_on = d.textHandedOn;
        picture.seconds = d.seconds;
        picture.peak_bytes = d.peakBytes;
        picture.bits = quint32(d.bits);
        swz_partner_answer_t out{};
        // what the drawing said beside the picture, as the window says it to the person
        const QByteArray saidNotes = d.notes.toUtf8();
        swz_partner_draw_notes(saidNotes.constData(), size_t(saidNotes.size()));
        const int rc = swz_partner_draw_end(m_doc->handle(), &hostHolder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), id, &picture, &out);
        if (rc != 0) {
            answer(socket, true, "The editor ran out of memory for the answer.", QByteArray());
        } else {
            answer(socket, out.refused != 0, QByteArray(out.text, qsizetype(out.text_len)), out.png_base64 ? QByteArray(out.png_base64, qsizetype(out.png_base64_len)) : QByteArray());
            swz_free(out.text);
            swz_free(out.png_base64);
        }
    }
    m_draws.remove(socket);
    drawing->deleteLater();
    m_heldByDrawMs = qMax(m_heldByDrawMs, held.elapsed());
    QTimer::singleShot(0, this, &PartnersHub::drain); // what that partner sent meanwhile has its turn now
}

// draw_stereo: the two eyes are drawn by swz-draw from the stereo job of this moment, like the preview's.
void PartnersHub::handleStereo(QLocalSocket *socket, const QString &partner, const QByteArray &args, bool material)
{
    const Host hostHolder(this);
    swz_partner_draw_t begun{};
    // draw_material is drawn the same way from its own job: the texture on an object, seen by two cameras
    const int rc = material ? swz_partner_material_begin(m_doc->handle(), &hostHolder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), &begun)
                            : swz_partner_stereo_begin(m_doc->handle(), &hostHolder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), &begun);
    if (rc != 0) {
        answer(socket, true, rc == 2 ? QByteArray("The call's arguments are not a JSON object.") : QByteArray("The editor ran out of memory for the answer."), QByteArray());
        return;
    }
    if (begun.refused) {
        answer(socket, true, QByteArray(begun.text, qsizetype(begun.text_len)), QByteArray());
        swz_free(begun.text);
        return;
    }
    const QByteArray job(reinterpret_cast<const char *>(begun.graph), qsizetype(begun.graph_len));
    swz_free(begun.graph);
    const quint32 generation = m_doc->generation();
    auto *drawing = new Drawing(this);
    m_draws.insert(socket, drawing);
    connect(drawing, &Drawing::finished, this, [this, socket, partner, args, generation, material](const Drawn &d) {
        Drawing *under = m_draws.value(socket);
        if (!under) {
            return; // the partner left meanwhile
        }
        QElapsedTimer held;
        held.start();
        if (!d.ok) {
            answer(socket, true, d.refusalEnglish.toUtf8(), QByteArray());
        } else if (generation != m_doc->generation() || !m_doc->isOpen()) {
            answer(socket, true, "The person opened another project while the two eyes were being drawn; call the tool again.", QByteArray());
        } else {
            const Host holder(this);
            swz_pair_t pair{};
            pair.pair.width = d.width;
            pair.pair.height = d.height;
            pair.pair.rgba = reinterpret_cast<uint8_t *>(const_cast<char *>(d.rgba.constData())); // read only by the second half
            pair.pair.ops = d.ops;
            pair.pair.text_handed_on = d.textHandedOn;
            pair.pair.seconds = d.seconds;
            pair.pair.peak_bytes = d.peakBytes;
            pair.pair.bits = quint32(d.bits);
            pair.eye_width = d.eyeWidth != 0 ? d.eyeWidth : d.width / 2;
            pair.cut = d.cut;
            pair.behind_px = d.behindPx;
            pair.front_px = d.frontPx;
            swz_partner_answer_t out{};
            const int ended = material ? swz_partner_material_end(m_doc->handle(), &holder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), &pair, &out)
                                       : swz_partner_stereo_end(m_doc->handle(), &holder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), &pair, &out);
            if (ended != 0) {
                answer(socket, true, "The editor ran out of memory for the answer.", QByteArray());
            } else {
                answer(socket, out.refused != 0, QByteArray(out.text, qsizetype(out.text_len)), out.png_base64 ? QByteArray(out.png_base64, qsizetype(out.png_base64_len)) : QByteArray());
                swz_free(out.text);
                swz_free(out.png_base64);
            }
        }
        m_draws.remove(socket);
        under->deleteLater();
        m_heldByDrawMs = qMax(m_heldByDrawMs, held.elapsed());
        QTimer::singleShot(0, this, &PartnersHub::drain);
    });
    drawing->start(job, m_memoryMb, m_seconds, begun.text_rule != 0, m_canvas, int(swz_bits(m_doc->handle())));
}

// fit_picture: the fitter runs in the window's Fit tool, on the picture the person chose; what it finds is laid
// on its page by the tool's second half, as the partner's step, taken the way the person chose.
void PartnersHub::handleFit(QLocalSocket *socket, const QString &partner, const QByteArray &args)
{
    const Host hostHolder(this);
    swz_partner_fit_t begun{};
    const int rc = swz_partner_fit_begin(m_doc->handle(), &hostHolder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), &begun);
    if (rc != 0) {
        answer(socket, true, rc == 2 ? QByteArray("The call's arguments are not a JSON object.") : QByteArray("The editor ran out of memory for the answer."), QByteArray());
        return;
    }
    if (begun.refused) {
        answer(socket, true, QByteArray(begun.text, qsizetype(begun.text_len)), QByteArray());
        swz_free(begun.text);
        afterChange(partner, QStringLiteral("fit_picture"), true, QByteArray(), m_doc->appliedSteps(), 0);
        return;
    }
    if (!m_fitTool) {
        answer(socket, true, "This editor has no Fit tool.", QByteArray());
        return;
    }
    const quint32 generation = m_doc->generation();
    const QString name = partner.isEmpty() ? i18nc("a partner that gave no name", "an unnamed partner") : partner;
    m_waiting.insert(socket);
    log(i18nc("@info activity line", "%1 started the fitter on the picture you chose.", name));
    m_fitTool->startForPartner(name, begun.which == SWZ_FIT_PHOTOGRAPH, QString::fromLatin1(begun.name), FitOptions::fromPartner(begun.args, begun.args_len), [this, socket, partner, args, generation](bool ok, const QString &refusal, const QString &fitName, const QList<QByteArray> &scripts) {
        if (!m_waiting.contains(socket)) {
            return; // the partner left meanwhile
        }
        if (!ok) {
            answer(socket, true, refusal.toUtf8(), QByteArray(), m_fitTool->partnerRefusalCatalogue());
        } else if (generation != m_doc->generation() || !m_doc->isOpen()) {
            answer(socket, true, "The person opened another project while the picture was being fitted; nothing was placed.", QByteArray());
        } else {
            const Host holder(this);
            const char *texts[2] = {nullptr, nullptr};
            size_t lens[2] = {0, 0};
            for (int k = 0; k < scripts.size() && k < 2; ++k) {
                texts[k] = scripts.at(k).constData();
                lens[k] = size_t(scripts.at(k).size());
            }
            const quint32 appliedBefore = m_doc->appliedSteps();
            swz_partner_answer_t out{};
            m_busy = true; // the person may be asked about the step: no second call until this one has answered
            const int rc2 = swz_partner_fit_end(m_doc->handle(), &holder.host, partner.toUtf8().constData(), args.constData(), size_t(args.size()), fitName.toLatin1().constData(), texts, lens, quint32(qMin(qsizetype(2), scripts.size())), &out);
            m_busy = false;
            if (rc2 != 0) {
                answer(socket, true, "The editor ran out of memory for the answer.", QByteArray());
            } else {
                QByteArray text(out.text, qsizetype(out.text_len));
                if (!out.refused && !m_fitTool->notesCatalogue().isEmpty()) {
                    QJsonObject withNotes = QJsonDocument::fromJson(text).object();
                    withNotes.insert(QStringLiteral("notes"), m_fitTool->notesText());
                    withNotes.insert(QStringLiteral("notes_catalogue"), m_fitTool->notesCatalogue());
                    text = QJsonDocument(withNotes).toJson(QJsonDocument::Compact);
                }
                answer(socket, out.refused != 0, text, QByteArray());
                swz_free(out.text);
                swz_free(out.png_base64);
                const QJsonObject o = QJsonDocument::fromJson(text).object();
                afterChange(partner, QStringLiteral("fit_picture"), out.refused != 0, text, appliedBefore, quint32(o.value(QLatin1String("procedure")).toInteger(o.value(QLatin1String("left")).toInteger(0))));
            }
        }
        m_waiting.remove(socket);
        QTimer::singleShot(0, this, &PartnersHub::drain);
    });
}

void PartnersHub::handle(QLocalSocket *socket, const QByteArray &line)
{
    const QJsonObject request = QJsonDocument::fromJson(line).object();
    const QString partner = request.value(QLatin1String("partner")).toString();
    if (request.contains(QLatin1String("hello"))) {
        // the partners' server tells who its client is, once it knows; nothing is answered
        const QString name = partner.isEmpty() ? i18nc("a partner that gave no name", "an unnamed partner") : partner;
        socket->setProperty("partner", name);
        m_partners << name;
        log(i18nc("@info activity line", "%1 connected.", name));
        refreshPanel();
        if (mode() == SWZ_MODE_NOT_CHOSEN) { // the first time a partner connects: asked once, all three offered
            QTimer::singleShot(0, this, [this, name] {
                askMode(name);
            });
        }
        return;
    }
    const QString tool = request.value(QLatin1String("tool")).toString();
    const QByteArray args = QJsonDocument(request.value(QLatin1String("arguments")).toObject()).toJson(QJsonDocument::Compact);
    auto reply = [socket](bool refused, const QByteArray &text, const QByteArray &png) {
        answer(socket, refused, text, png);
    };
    // What a partner reads is English: its reader is a model, like the tools' own sentences.
    if (tool.isEmpty()) {
        reply(true, "The editor did not understand the call: it names no tool.", QByteArray());
        return;
    }
    if (!m_doc->isOpen()) {
        reply(true, "The person's editor is open, but no project is open in it. The person opens a werkkzeug3 project; then call again.", QByteArray());
        return;
    }
    if (tool == QLatin1String("draw_texture")) {
        handleDraw(socket, partner, args); // answered when the picture is there; the window goes on meanwhile
        return;
    }
    if (tool == QLatin1String("draw_stereo") || tool == QLatin1String("draw_material")) {
        handleStereo(socket, partner, args, tool == QLatin1String("draw_material")); // the two eyes are drawn the same way, outside the window's thread
        return;
    }
    if (tool == QLatin1String("fit_picture")) {
        handleFit(socket, partner, args); // the fitter runs in a process of its own; the Fit panel shows it
        return;
    }
    const Host hostHolder(this);
    const swz_partner_host_t &host = hostHolder.host;
    const quint32 appliedBefore = m_doc->appliedSteps();
    swz_partner_answer_t answer{};
    const int rc = swz_partner_call(m_doc->handle(), &host, partner.toUtf8().constData(), tool.toUtf8().constData(), args.constData(), size_t(args.size()), &answer);
    if (rc != 0) {
        reply(true, rc == 1 ? QByteArray("The editor has no tool named ") + tool.toUtf8() + "." : rc == 2 ? QByteArray("The call's arguments are not a JSON object.") : QByteArray("The editor ran out of memory for the answer."), QByteArray());
        return;
    }
    const QByteArray text(answer.text, qsizetype(answer.text_len));
    const QByteArray png = answer.png_base64 ? QByteArray(answer.png_base64, qsizetype(answer.png_base64_len)) : QByteArray();
    swz_free(answer.text);
    swz_free(answer.png_base64);
    reply(answer.refused != 0, text, png);

    if (swz_partner_tool_changes(tool.toUtf8().constData()) != 1) {
        return; // a reading tool leaves the window as it is
    }
    afterChange(partner, tool, answer.refused != 0, text, appliedBefore, quint32(request.value(QLatin1String("arguments")).toObject().value(QLatin1String("id")).toInteger(0)));
}

// What the window does after a partner's changing call: the journal's line, and where the person is told.
void PartnersHub::afterChange(const QString &partner, const QString &tool, bool refused, const QByteArray &text, quint32 appliedBefore, quint32 shownId)
{
    const QString name = partner.isEmpty() ? i18nc("a partner that gave no name", "an unnamed partner") : partner;
    if (refused) {
        log(i18nc("@info activity line: partner, tool", "%1: %2 was refused.", name, tool));
        m_doc->changedOutside();
        return;
    }
    const QString outcome = QJsonDocument::fromJson(text).object().value(QLatin1String("outcome")).toString();
    QString label;
    const QList<StepView> journal = m_doc->journal();
    const quint32 appliedNow = m_doc->appliedSteps();
    if (appliedNow > 0 && appliedNow <= quint32(journal.size())) {
        label = journal[appliedNow - 1].label;
    }
    m_doc->changedOutside();
    if (outcome == QLatin1String("applied") || outcome == QLatin1String("taken")) {
        log(outcome == QLatin1String("applied") ? i18nc("@info activity line: partner, step", "%1 changed the project: %2", name, label)
                                                : i18nc("@info activity line: partner, step", "You took %1's suggestion: %2", name, label));
        Q_EMIT applied(shownId, name, label);
    } else if (outcome == QLatin1String("held") || outcome == QLatin1String("waiting")) {
        log(i18nc("@info activity line", "%1 made a suggestion; it waits for your answer.", name));
        Q_EMIT notice(i18nc("@info", "%1 made a suggestion. Take it or drop it in the Partners panel.", name));
    } else if (outcome == QLatin1String("dropped")) {
        log(i18nc("@info activity line", "You dropped %1's suggestion.", name));
    } else if (outcome == QLatin1String("undone")) {
        log(i18nc("@info activity line", "%1 took back its last step.", name));
        Q_EMIT notice(i18nc("@info", "%1 took back its last step.", name));
    } else if (appliedNow != appliedBefore) {
        log(i18nc("@info activity line: partner, step", "%1 changed the project: %2", name, label));
    }
}
