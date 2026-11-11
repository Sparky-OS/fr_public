// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "preview.h"
#include "core.h"
#include "pictureview.h"

#include <KLocalizedString>
#include <KMessageWidget>
#include <QAction>
#include <QHBoxLayout>
#include <QLabel>
#include <QLocale>
#include <QLineEdit>
#include <QToolButton>
#include <QVBoxLayout>
#include <cmath>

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

    m_pin = new QAction(QIcon::fromTheme(QStringLiteral("window-pin")), i18nc("@option:check keep the preview on one operator", "Pin the Preview"), this);
    m_pin->setCheckable(true);
    m_pin->setToolTip(i18nc("@info:tooltip", "Marked, the preview stays on the operator it shows now while you select and change others. Unmarked, it follows the selection."));
    m_fit = new QAction(QIcon::fromTheme(QStringLiteral("zoom-fit-best")), i18nc("@option:check show the picture as large as its room allows", "Fit the Picture"), this);
    m_fit->setCheckable(true);
    m_fit->setChecked(true);
    m_actual = new QAction(QIcon::fromTheme(QStringLiteral("zoom-original")), i18nc("@action one screen pixel for each pixel of the picture", "Pixel for Pixel"), this);
    m_zoomIn = new QAction(QIcon::fromTheme(QStringLiteral("zoom-in")), i18nc("@action", "Larger"), this);
    m_zoomOut = new QAction(QIcon::fromTheme(QStringLiteral("zoom-out")), i18nc("@action", "Smaller"), this);
    m_tiled = new QAction(QIcon::fromTheme(QStringLiteral("view-grid")), i18nc("@option:check show the picture three by three", "Tile Three by Three"), this);
    m_tiled->setCheckable(true);
    m_tiled->setToolTip(i18nc("@info:tooltip", "Shows the picture three by three, side by side, so that a seam between its edges can be seen."));

    auto *tools = new QHBoxLayout;
    for (QAction *a : {m_pin, m_fit, m_actual, m_zoomOut, m_zoomIn, m_tiled}) {
        auto *b = new QToolButton(this);
        b->setDefaultAction(a);
        b->setAutoRaise(true);
        tools->addWidget(b);
    }
    m_pin->setObjectName(QStringLiteral("previewPin"));
    tools->addStretch(1);
    layout->addLayout(tools);

    m_which = new QLabel(this);
    m_which->setObjectName(QStringLiteral("previewWhich"));
    m_which->setWordWrap(true);
    layout->addWidget(m_which);
    m_view = new PictureView(this);
    m_view->setObjectName(QStringLiteral("previewPicture"));
    m_view->setAccessibleName(i18nc("@info accessible name", "Picture of the operator"));
    layout->addWidget(m_view, 1);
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

    connect(m_pin, &QAction::toggled, this, &Preview::setPinned);
    connect(m_fit, &QAction::toggled, m_view, &PictureView::setFit);
    connect(m_actual, &QAction::triggered, this, [this] {
        m_view->setZoom(1.0);
    });
    connect(m_zoomIn, &QAction::triggered, this, [this] {
        m_view->setZoom(std::pow(2.0, std::floor(std::log2(m_view->zoom()) + 1.0001)));
    });
    connect(m_zoomOut, &QAction::triggered, this, [this] {
        m_view->setZoom(std::pow(2.0, std::ceil(std::log2(m_view->zoom()) - 1.0001)));
    });
    connect(m_tiled, &QAction::toggled, m_view, &PictureView::setTiled);
    connect(m_view, &PictureView::zoomChanged, this, [this] {
        const QSignalBlocker b(m_fit);
        m_fit->setChecked(m_view->fit());
        showFacts();
    });

    m_soon.setSingleShot(true);
    m_soon.setInterval(0);
    connect(&m_soon, &QTimer::timeout, this, &Preview::start);
    connect(&m_drawing, &Drawing::finished, this, &Preview::finished);
    connect(doc, &Document::changed, this, [this] {
        m_soon.start();
    });
}

Preview::~Preview() = default;

void Preview::setOperator(quint32 id)
{
    m_id = id;
    if (!m_pinned) {
        m_soon.start();
    }
}

void Preview::setPinned(bool pinned)
{
    if (pinned && shownOperator() == 0) {
        // nothing to stay on: said, and the mark is taken back
        pinned = false;
        Q_EMIT m_doc->refused(i18nc("@info", "The preview shows no operator, so there is nothing to pin it to. Select an operator first."));
    }
    if (pinned != m_pin->isChecked()) {
        const QSignalBlocker b(m_pin);
        m_pin->setChecked(pinned);
    }
    if (pinned == m_pinned) {
        return;
    }
    m_pinnedId = pinned ? m_id : 0;
    m_pinned = pinned;
    m_soon.start();
    Q_EMIT pinnedChanged(m_pinned);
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

void Preview::setShowAlpha(bool on)
{
    m_view->setShowAlpha(on);
}

void Preview::say(const QString &sentence)
{
    m_refusal = sentence;
    m_image = QImage();
    m_checksum.clear();
    m_facts_text.clear();
    m_seconds_taken = 0;
    m_view->setImage(QImage());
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
    m_drawing.stop(); // a newer picture is wanted: the older drawing ends
    OpView op;
    if (m_pinned && !m_doc->op(m_pinnedId, &op)) {
        // the operator the preview was pinned to is gone (removed, or its step undone): said, and it follows again
        setPinned(false);
        Q_EMIT m_doc->refused(i18nc("@info", "The operator the preview was pinned to is no longer in the project. The preview follows the selection again."));
        return;
    }
    const quint32 id = shownOperator();
    if (id == 0 || !m_doc->op(id, &op)) {
        say(QString());
        m_which->clear();
        m_facts->setText(m_doc->isOpen() ? i18nc("@info", "No operator is selected.") : QString());
        Q_EMIT settled();
        return;
    }
    const QString title = op.name.isEmpty() ? op.className : i18nc("an operator's class and its name", "%1 “%2”", op.className, op.name);
    m_which->setText(m_pinned ? i18nc("@info %1 is an operator", "Pinned to %1", title) : title);
    QByteArray graph;
    QString refusal;
    if (!m_doc->packedGraph(id, &graph, &refusal)) {
        say(refusal);
        Q_EMIT settled();
        return;
    }
    m_drawing.start(graph, m_memoryMb, m_seconds, m_textHandsOn);
}

void Preview::finished(const Drawn &d)
{
    if (!d.ok) {
        say(d.refusal);
        Q_EMIT settled();
        return;
    }
    say(QString());
    m_image = d.image();
    m_checksum = d.checksum;
    m_seconds_taken = d.seconds;
    m_sum->setText(m_checksum);
    m_sum->setCursorPosition(0);
    m_facts_text = i18ncp("@info %2 width, %3 height, %4 seconds; %1 operators", "%2 × %3 pixels, %1 operator, %4 s", "%2 × %3 pixels, %1 operators, %4 s", int(d.ops), QString::number(d.width), QString::number(d.height),
                          QLocale().toString(d.seconds, 'f', 3));
    if (d.textHandedOn != 0) {
        m_facts_text += QLatin1Char('\n')
            + i18ncp("@info", "%1 Text operator handed its input on undrawn: the Text operator comes with a later version.", "%1 Text operators handed their input on undrawn: the Text operator comes with a later version.", int(d.textHandedOn));
    }
    m_view->setImage(m_image);
    showFacts();
    Q_EMIT settled();
}

void Preview::showFacts()
{
    if (m_image.isNull()) {
        return;
    }
    // the drawing's size and time, and the size it is shown at
    const QString shown = m_view->tiled() ? i18nc("@info %1 is a percentage", "shown at %1 %, three by three", QLocale().toString(m_view->zoom() * 100, 'f', 0))
                                           : i18nc("@info %1 is a percentage", "shown at %1 %", QLocale().toString(m_view->zoom() * 100, 'f', 0));
    m_facts->setText(m_facts_text + QLatin1Char('\n') + shown);
}
