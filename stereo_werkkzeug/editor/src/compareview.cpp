// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "compareview.h"
#include "pictureview.h"
#include "preview.h"

#include <KLocalizedString>
#include <QGridLayout>
#include <QHBoxLayout>
#include <QLabel>
#include <QLocale>
#include <QPushButton>

CompareView::CompareView(Document *doc, Preview *watched, bool buttons, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
    , m_watched(watched)
{
    auto *layout = new QGridLayout(this);
    m_head = new QLabel(this);
    m_head->setObjectName(QStringLiteral("compareHead"));
    m_head->setWordWrap(true);
    layout->addWidget(m_head, 0, 0, 1, 2);
    auto *beforeTitle = new QLabel(i18nc("@title the picture before a step", "Before"), this);
    auto *afterTitle = new QLabel(i18nc("@title the picture after a step", "After"), this);
    QFont bold = font();
    bold.setBold(true);
    beforeTitle->setFont(bold);
    afterTitle->setFont(bold);
    layout->addWidget(beforeTitle, 1, 0);
    layout->addWidget(afterTitle, 1, 1);
    m_beforeView = new PictureView(this);
    m_beforeView->setObjectName(QStringLiteral("compareBefore"));
    m_beforeView->setAccessibleName(i18nc("@info accessible name", "Picture before the step"));
    m_afterView = new PictureView(this);
    m_afterView->setObjectName(QStringLiteral("compareAfter"));
    m_afterView->setAccessibleName(i18nc("@info accessible name", "Picture after the step"));
    // each picture keeps a room of its own; the dock scrolls when it is smaller than the whole
    m_beforeView->setLeastSize(QSize(120, 120));
    m_afterView->setLeastSize(QSize(120, 120));
    layout->addWidget(m_beforeView, 2, 0);
    layout->addWidget(m_afterView, 2, 1);
    layout->setRowStretch(2, 1);
    layout->setRowMinimumHeight(2, 120);
    layout->setSizeConstraint(QLayout::SetMinimumSize);
    m_beforeFacts = new QLabel(this);
    m_beforeFacts->setObjectName(QStringLiteral("compareBeforeFacts"));
    m_beforeFacts->setWordWrap(true);
    m_afterFacts = new QLabel(this);
    m_afterFacts->setObjectName(QStringLiteral("compareAfterFacts"));
    m_afterFacts->setWordWrap(true);
    layout->addWidget(m_beforeFacts, 3, 0);
    layout->addWidget(m_afterFacts, 3, 1);
    m_verdict = new QLabel(this);
    m_verdict->setObjectName(QStringLiteral("compareVerdict"));
    m_verdict->setWordWrap(true);
    layout->addWidget(m_verdict, 4, 0, 1, 2);
    if (buttons) {
        auto *row = new QHBoxLayout;
        m_take = new QPushButton(QIcon::fromTheme(QStringLiteral("dialog-ok-apply")), i18nc("@action:button take a partner's suggestion into the project", "Take"), this);
        m_take->setObjectName(QStringLiteral("compareTake"));
        m_drop = new QPushButton(QIcon::fromTheme(QStringLiteral("edit-delete")), i18nc("@action:button drop a partner's suggestion", "Drop"), this);
        m_drop->setObjectName(QStringLiteral("compareDrop"));
        m_undo = new QPushButton(QIcon::fromTheme(QStringLiteral("edit-undo")), i18nc("@action:button undo the step that is compared", "Undo This Step"), this);
        m_undo->setObjectName(QStringLiteral("compareUndo"));
        row->addWidget(m_take);
        row->addWidget(m_drop);
        row->addWidget(m_undo);
        row->addStretch(1);
        layout->addLayout(row, 5, 0, 1, 2);
        connect(m_take, &QPushButton::clicked, this, &CompareView::takeAsked);
        connect(m_drop, &QPushButton::clicked, this, &CompareView::dropAsked);
        connect(m_undo, &QPushButton::clicked, this, &CompareView::undoAsked);
    }
    m_soon.setSingleShot(true);
    m_soon.setInterval(0);
    connect(&m_soon, &QTimer::timeout, this, &CompareView::refresh);
    connect(doc, &Document::changed, this, [this] {
        m_soon.start();
    });
    connect(watched, &Preview::pinnedChanged, this, [this] {
        m_soon.start();
    });
    connect(&m_before, &Drawing::finished, this, [this](const Drawn &d) {
        side(true, d);
    });
    connect(&m_after, &Drawing::finished, this, [this](const Drawn &d) {
        side(false, d);
    });
    m_soon.start();
}

QString CompareView::headline() const
{
    return m_head->text();
}

void CompareView::setLimits(int memoryMb, double seconds)
{
    m_memoryMb = memoryMb;
    m_seconds = seconds;
    m_soon.start();
}

void CompareView::setCanvas(int pixels)
{
    m_canvas = pixels;
    m_soon.start();
}

void CompareView::setTextHandsOn(bool on)
{
    m_textHandsOn = on;
    m_soon.start();
}

void CompareView::refresh()
{
    m_before.stop();
    m_after.stop();
    m_beforeSum.clear();
    m_afterSum.clear();
    m_beforeView->setImage(QImage());
    m_afterView->setImage(QImage());
    m_beforeFacts->clear();
    m_afterFacts->clear();
    m_verdict->clear();
    m_beforeDone = m_afterDone = true;
    m_step = m_doc->isOpen() ? m_doc->comparedStep() : -1;
    m_id = 0;
    const QList<StepView> journal = m_doc->journal();
    const bool waiting = m_step >= 0 && m_step < journal.size() && journal[m_step].waiting;
    if (m_take) {
        m_take->setVisible(waiting);
        m_drop->setVisible(waiting);
        m_undo->setVisible(m_step >= 0 && !waiting);
        m_undo->setEnabled(m_doc->canUndo());
    }
    if (m_step < 0 || m_step >= journal.size()) {
        m_head->setText(m_doc->isOpen() ? i18nc("@info", "No step to compare yet. After a change, the picture before it and after it are shown here.") : QString());
        Q_EMIT settled();
        return;
    }
    const StepView &s = journal[m_step];
    // which operator: the one the preview is pinned to; else the first the step changed, added or removed
    const QList<Touched> touched = m_doc->stepOps(m_step);
    if (m_watched->pinned()) {
        m_id = m_watched->shownOperator();
    } else {
        for (int kind : {SWZ_TOUCH_CHANGED, SWZ_TOUCH_ADDED, SWZ_TOUCH_REMOVED}) {
            for (const Touched &t : touched) {
                if (m_id == 0 && t.kind == kind) {
                    m_id = t.id;
                }
            }
        }
    }
    const QString who = s.partner ? i18nc("@item a step's author: an AI partner, by its name", "%1 (AI partner)", s.author) : s.author;
    m_head->setText(waiting ? i18nc("@info %1 who, %2 what the step does", "%1 suggests: %2. The project is as it was until you take it.", who, s.label)
                            : i18nc("@info %1 who, %2 what the step does", "%1: %2", who, s.label));
    if (m_id == 0) {
        m_verdict->setText(i18nc("@info", "This step touched no operator, so there is no picture to compare."));
        Q_EMIT settled();
        return;
    }
    // the project as it stands is one side; the other side of the step is the other
    QByteArray here, across;
    QString hereRefusal, acrossRefusal;
    const bool hereOk = m_doc->packedGraph(m_id, &here, &hereRefusal);
    const bool acrossOk = m_doc->packedGraphAcross(m_id, &across, &acrossRefusal);
    auto start = [this](bool before, bool ok, const QByteArray &graph, const QString &refusal) {
        if (ok) {
            (before ? m_beforeDone : m_afterDone) = false;
            (before ? m_before : m_after).start(graph, m_memoryMb, m_seconds, m_textHandsOn, m_canvas);
        } else {
            (before ? m_beforeFacts : m_afterFacts)->setText(refusal);
        }
    };
    start(true, waiting ? hereOk : acrossOk, waiting ? here : across, waiting ? hereRefusal : acrossRefusal);
    start(false, waiting ? acrossOk : hereOk, waiting ? across : here, waiting ? acrossRefusal : hereRefusal);
    if (m_beforeDone && m_afterDone) {
        verdict();
    }
}

void CompareView::side(bool before, const Drawn &d)
{
    QLabel *facts = before ? m_beforeFacts : m_afterFacts;
    (before ? m_beforeDone : m_afterDone) = true;
    if (!d.ok) {
        facts->setText(d.refusal);
    } else {
        (before ? m_beforeView : m_afterView)->setImage(d.image());
        (before ? m_beforeSum : m_afterSum) = d.checksum;
        facts->setText(i18ncp("@info %2 width, %3 height, %4 seconds; %1 operators", "%2 × %3 pixels, %1 operator, %4 s", "%2 × %3 pixels, %1 operators, %4 s", int(d.ops), QString::number(d.width), QString::number(d.height),
                              QLocale().toString(d.seconds, 'f', 3)));
    }
    if (m_beforeDone && m_afterDone) {
        verdict();
    }
}

void CompareView::verdict()
{
    OpView op;
    const QString which = m_doc->op(m_id, &op) ? Document::title(op) : QString();
    if (!m_beforeSum.isEmpty() && !m_afterSum.isEmpty()) {
        m_verdict->setText(m_beforeSum == m_afterSum ? i18nc("@info %1 an operator", "%1: the two pictures are the same, byte for byte. This operator's picture does not depend on the step.", which)
                                                      : i18nc("@info %1 an operator", "%1: the two pictures differ.", which));
    } else if (!which.isEmpty()) {
        m_verdict->setText(i18nc("@info %1 an operator", "%1: only one side has a picture; the other says why it has none.", which));
    }
    Q_EMIT settled();
}
