// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "fittool.h"

#include "core.h"
#include "pictureview.h"

#include <KLocalizedString>
#include <QButtonGroup>
#include <QComboBox>
#include <QFileInfo>
#include <QHBoxLayout>
#include <QImageReader>
#include <QLabel>
#include <QListWidget>
#include <QLocale>
#include <QPlainTextEdit>
#include <QProgressBar>
#include <QPushButton>
#include <QRegularExpression>
#include <QScrollBar>
#include <QToolButton>
#include <QVBoxLayout>

// A label whose sentence changes while the person works keeps the room of its tallest sentence so far: the
// buttons below it never move under the pointer (real clicks were lost at a fit's end, measured).
static void keepRoom(QLabel *label)
{
    const int need = label->heightForWidth(label->width());
    if (need > label->minimumHeight()) {
        label->setMinimumHeight(need);
    }
}

FitTool::FitTool(Document *doc, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
{
    auto *layout = new QVBoxLayout(this);
    m_pictureLabel = new QLabel(this);
    m_pictureLabel->setObjectName(QStringLiteral("fitPicture"));
    m_pictureLabel->setWordWrap(true);
    m_pictureLabel->setTextInteractionFlags(Qt::TextSelectableByMouse);
    layout->addWidget(m_pictureLabel);
    m_choose = new QPushButton(QIcon::fromTheme(QStringLiteral("document-open")), i18nc("@action:button", "Choose a Picture…"), this);
    m_choose->setObjectName(QStringLiteral("fitChoose"));
    m_choose->setToolTip(i18nc("@info:tooltip", "The picture a procedure is to be found for: a photograph of a surface, or any picture. It is only read; nothing is written to it."));
    layout->addWidget(m_choose);
    m_start = new QPushButton(QIcon::fromTheme(QStringLiteral("media-playback-start")), i18nc("@action:button", "Fit the Picture"), this);
    m_start->setObjectName(QStringLiteral("fitStart"));
    m_start->setToolTip(i18nc("@info:tooltip", "Starts the fitter on the chosen picture. It reads the picture's pixels and finds operators that draw a picture like it; what it finds is laid on a new page, where you can change every operator."));
    m_optionsButton = new QPushButton(QIcon::fromTheme(QStringLiteral("configure")), i18nc("@action:button", "How to Fit…"), this);
    m_optionsButton->setObjectName(QStringLiteral("fitOptions"));
    m_optionsButton->setToolTip(i18nc("@info:tooltip", "How many procedures the picture gets (one, four, eight or sixteen), a result laid underneath, and what the fitter is asked for."));
    m_optionsSaid = new QLabel(this);
    m_optionsSaid->setObjectName(QStringLiteral("fitOptionsSaid"));
    m_optionsSaid->setWordWrap(true);
    m_optionsSaid->setText(m_options.said());
    auto *optionsRow = new QHBoxLayout;
    optionsRow->addWidget(m_optionsButton);
    optionsRow->addWidget(m_optionsSaid, 1);
    layout->addLayout(optionsRow);
    auto *startRow = new QHBoxLayout;
    startRow->addWidget(m_start, 1);
    layout->addLayout(startRow);
    m_usePhoto = new QPushButton(QIcon::fromTheme(QStringLiteral("view-preview")), i18nc("@action:button", "Fit the Stereo Photograph"), this);
    m_usePhoto->setObjectName(QStringLiteral("fitPhotograph"));
    m_usePhoto->setToolTip(i18nc("@info:tooltip", "Starts the fitter on the project's stereo photograph: once for the left eye's picture and once for the right eye's, each the regular way. The two procedures become the project's left and right procedures."));
    layout->addWidget(m_usePhoto);
    m_stop = new QPushButton(QIcon::fromTheme(QStringLiteral("media-playback-stop")), i18nc("@action:button", "Stop"), this);
    m_stop->setObjectName(QStringLiteral("fitStop"));
    m_stop->setToolTip(i18nc("@info:tooltip", "Ends the fit that is running. Nothing is placed."));
    startRow->addWidget(m_stop);
    m_state = new QLabel(this);
    m_state->setObjectName(QStringLiteral("fitState"));
    m_state->setWordWrap(true);
    // Room for seven lines from the start, and never less than the tallest sentence so far (keepRoom): the sentence at a fit's end is longer than the one while it runs, and
    // the buttons below must not move under the pointer at that moment (a real click was lost there, measured).
    m_state->setAlignment(Qt::AlignLeft | Qt::AlignTop);
    m_state->setMinimumHeight(7 * m_state->fontMetrics().lineSpacing());
    layout->addWidget(m_state);
    // what stands below keeps its place while the fit runs: the bar's room is kept when it is hidden
    QSizePolicy keep = QSizePolicy(QSizePolicy::Preferred, QSizePolicy::Fixed);
    keep.setRetainSizeWhenHidden(true);
    m_bar = new QProgressBar(this);
    m_bar->setObjectName(QStringLiteral("fitBar"));
    m_bar->setRange(0, 0); // the fitter does not say how far it is: the bar only shows that it works
    m_bar->setTextVisible(false);
    m_bar->setSizePolicy(keep);
    m_bar->hide();
    layout->addWidget(m_bar);
    // the picture beside the procedure
    auto *row = new QHBoxLayout;
    m_eye = new QComboBox(this);
    m_eye->setObjectName(QStringLiteral("fitEye"));
    m_eye->addItem(i18nc("@item:inlistbox which eye's picture and procedure are compared", "Left eye"));
    m_eye->addItem(i18nc("@item:inlistbox", "Right eye"));
    m_eye->hide();
    row->addWidget(m_eye);
    m_whole = new QToolButton(this);
    m_whole->setObjectName(QStringLiteral("fitWhole"));
    m_whole->setCheckable(true);
    m_whole->setChecked(true);
    m_whole->setText(i18nc("@option:radio show the two pictures whole", "Whole"));
    m_whole->setToolTip(i18nc("@info:tooltip", "The picture and the procedure, each whole, fitted to its room."));
    m_actual = new QToolButton(this);
    m_actual->setObjectName(QStringLiteral("fitActual"));
    m_actual->setCheckable(true);
    m_actual->setText(i18nc("@option:radio show the two pictures pixel for pixel", "1:1"));
    m_actual->setToolTip(i18nc("@info:tooltip", "The picture and the procedure pixel for pixel, at the same place: scrolling one scrolls the other."));
    auto *group = new QButtonGroup(this);
    group->addButton(m_whole);
    group->addButton(m_actual);
    row->addWidget(m_whole);
    row->addWidget(m_actual);
    row->addStretch(1);
    layout->addLayout(row);
    m_compareSaid = new QLabel(this);
    m_compareSaid->setObjectName(QStringLiteral("fitCompareSaid"));
    m_compareSaid->setWordWrap(true);
    // its sentence goes away when the procedure is placed: the room stays, so that nothing below moves up then
    m_compareSaid->setAlignment(Qt::AlignLeft | Qt::AlignTop);
    m_compareSaid->setMinimumHeight(3 * m_compareSaid->fontMetrics().lineSpacing());
    layout->addWidget(m_compareSaid);
    auto *views = new QHBoxLayout;
    auto column = [this, views](const QString &caption, const char *name) {
        auto *box = new QVBoxLayout;
        auto *label = new QLabel(caption, this);
        label->setWordWrap(true);
        box->addWidget(label);
        auto *view = new PictureView(this);
        view->setObjectName(QLatin1String(name));
        view->setLeastSize(QSize(128, 110));
        box->addWidget(view, 1);
        views->addLayout(box, 1);
        return view;
    };
    m_pictureView = column(i18nc("@label the picture the fitter read", "The picture"), "fitPictureView");
    m_procedureView = column(i18nc("@label the picture the found procedure draws", "The procedure"), "fitProcedureView");
    layout->addLayout(views, 1);
    // under the pictures: each step the fitter kept, and its own notes
    m_steps = new QListWidget(this);
    m_steps->setObjectName(QStringLiteral("fitSteps"));
    m_steps->setAccessibleName(i18nc("@info accessible name", "The steps the fitter kept"));
    m_steps->setWordWrap(true);
    m_steps->setMaximumHeight(120);
    m_steps->setToolTip(i18nc("@info:tooltip", "Each step the fitter kept, with the size of the procedure so far. Each is one step in the journal: Undo walks back to the simpler procedure."));
    layout->addWidget(m_steps);
    m_showNotes = new QToolButton(this);
    m_showNotes->setObjectName(QStringLiteral("fitShowNotes"));
    m_showNotes->setCheckable(true);
    m_showNotes->setToolButtonStyle(Qt::ToolButtonTextBesideIcon);
    m_showNotes->setArrowType(Qt::RightArrow);
    m_showNotes->setText(i18nc("@option:check", "What the Fitter Reads"));
    m_showNotes->setToolTip(i18nc("@info:tooltip", "The fitter's notes describe what it measures in the picture and what it tries."));
    layout->addWidget(m_showNotes);
    m_notes = new QPlainTextEdit(this);
    m_notes->setObjectName(QStringLiteral("fitNotes"));
    m_notes->setReadOnly(true);
    m_notes->setMaximumBlockCount(4000);
    m_notes->setLineWrapMode(QPlainTextEdit::NoWrap);
    m_notes->setMaximumHeight(140);
    m_notes->hide();
    layout->addWidget(m_notes);


    connect(m_choose, &QPushButton::clicked, this, &FitTool::chooseAsked);
    connect(m_optionsButton, &QPushButton::clicked, this, &FitTool::optionsAsked);
    connect(m_start, &QPushButton::clicked, this, [this] {
        QString text;
        if (!startFit(false, &text)) {
            Q_EMIT said(text, true);
        }
    });
    connect(m_usePhoto, &QPushButton::clicked, this, [this] {
        QString text;
        if (!startFit(true, &text)) {
            Q_EMIT said(text, true);
        }
    });
    connect(m_stop, &QPushButton::clicked, this, &FitTool::stopFit);
    connect(m_showNotes, &QToolButton::toggled, this, [this](bool on) {
        m_showNotes->setArrowType(on ? Qt::DownArrow : Qt::RightArrow);
        m_notes->setVisible(on);
    });
    connect(&m_run, &FitRun::note, this, [this](const QString &line, const QJsonObject &record) {
        ++m_noteCount;
        m_notes->appendPlainText(line);
        m_notesCatalogue.append(record.isEmpty() ? QJsonValue() : QJsonValue(record));
        if (m_notesCatalogue.size() > m_notes->maximumBlockCount()) {
            m_notesCatalogue.removeFirst();
        }
    });
    connect(&m_run, &FitRun::glyphIndexBeingMade, this, [this](int fonts) {
        m_glyphsSaid = i18ncp("@info", "First the shapes of the glyphs of %1 font are read, once; this takes a few minutes.", "First the shapes of the glyphs of %1 fonts are read, once; this takes a few minutes.", fonts);
        sayProgress();
    });
    connect(&m_run, &FitRun::glyphSeedsPlaced, this, [this](int placed, int procedures) {
        m_glyphsSaid = placed == 0 ? i18ncp("@info %1 is how many procedures the picture got", "The fitter placed no glyph seed: no glyph of this machine's fonts draws the picture's %1 procedure closer to its pixels.", "The fitter placed no glyph seed: no glyph of this machine's fonts draws any of the picture's %1 procedures closer to its pixels.", procedures)
                                   : i18nc("@info %1 and %2 are numbers: procedures with glyph seeds, and all the picture's procedures", "Glyph seeds the fitter placed by itself: in %1 of the picture's %2 procedures.", placed, procedures);
    });
    connect(&m_run, &FitRun::finished, this, &FitTool::runFinished);
    m_tick.setInterval(500);
    connect(&m_tick, &QTimer::timeout, this, &FitTool::sayProgress);
    auto mode = [this] {
        const bool whole = m_whole->isChecked();
        for (PictureView *v : {m_pictureView, m_procedureView}) {
            v->setFit(whole);
            if (!whole) {
                v->setZoom(1.0);
            }
        }
    };
    connect(m_whole, &QToolButton::toggled, this, mode);
    // pixel for pixel, the two views show the same place
    auto follow = [](PictureView *from, PictureView *to) {
        connect(from->horizontalScrollBar(), &QScrollBar::valueChanged, to->horizontalScrollBar(), &QScrollBar::setValue);
        connect(from->verticalScrollBar(), &QScrollBar::valueChanged, to->verticalScrollBar(), &QScrollBar::setValue);
    };
    follow(m_pictureView, m_procedureView);
    follow(m_procedureView, m_pictureView);
    connect(m_eye, &QComboBox::currentIndexChanged, this, &FitTool::showCompare);
    m_soon.setSingleShot(true);
    m_soon.setInterval(120);
    connect(&m_soon, &QTimer::timeout, this, &FitTool::drawProcedure);
    connect(&m_drawing, &Drawing::finished, this, [this](const Drawn &d) {
        if (d.ok) {
            m_procedureView->setImage(d.image());
            m_procedureSum = d.checksum;
            m_compareSaid->setText(i18nc("@info %1 %2 a size, %3 a number of operators", "The procedure is drawn at the picture's size, %1 × %2 pixels, from %3 operators.", d.width, d.height, d.ops));
            keepRoom(m_compareSaid);
        } else {
            m_procedureView->setImage(QImage());
            m_procedureSum.clear();
            m_compareSaid->setText(d.refusal);
            keepRoom(m_compareSaid);
        }
        Q_EMIT settled();
    });
    // the person changes the fitted operators: the comparison follows
    connect(m_doc, &Document::changed, this, [this] {
        if (m_doc->generation() != m_generation) {
            // another project was opened: what the last fit placed belongs to the project that was closed
            m_generation = m_doc->generation();
            m_placed[0] = m_placed[1] = 0;
            m_pages.clear();
            if (!busy()) {
                m_steps->clear();
                setState(QString());
            }
        }
        OpView op;
        for (quint32 &id : m_placed) {
            if (id != 0 && !m_doc->op(id, &op)) {
                id = 0; // undone or removed
            }
        }
        m_soon.start();
        refreshButtons();
    });
    setState(QString());
    refreshButtons();
    showCompare();
}

void FitTool::setState(const QString &text)
{
    m_state->setText(m_glyphsSaid.isEmpty() ? text : text + QLatin1Char(' ') + m_glyphsSaid);
    keepRoom(m_state);
}

// Which picture the fitter reads, and for how long: the fitter does not say how far it is.
void FitTool::sayProgress()
{
    if (!m_run.busy()) {
        return;
    }
    const int which = int(m_targets.size()) - m_queue; // 0 for the first picture of this start
    const QString time = QLocale().toString(m_clock.elapsed() / 1000);
    if (m_photograph) {
        setState(which == 0 ? i18nc("@info %1 is a number of seconds", "The fitter reads the left eye's picture: %1 s.", time) : i18nc("@info %1 is a number of seconds", "The fitter reads the right eye's picture: %1 s.", time));
    } else {
        setState(i18nc("@info %1 is a number of seconds", "The fitter reads the picture: %1 s.", time));
    }
}

void FitTool::setLimits(int memoryMb, double seconds)
{
    m_memoryMb = memoryMb;
    m_seconds = seconds;
}

void FitTool::refreshButtons()
{
    const bool running = busy();
    m_choose->setEnabled(!running);
    m_optionsButton->setEnabled(!running);
    m_start->setEnabled(!running && !m_picture.isNull() && m_doc->isOpen());
    const bool photo = m_doc->isOpen() && m_doc->stereo().kind == SWZ_STEREO_PHOTOGRAPH && !m_photoLeft.isNull() && !m_photoRight.isNull();
    m_usePhoto->setVisible(m_doc->isOpen() && m_doc->stereo().kind == SWZ_STEREO_PHOTOGRAPH);
    m_usePhoto->setEnabled(!running && photo);
    m_stop->setEnabled(running);
    m_bar->setVisible(running);
    if (m_picture.isNull()) {
        m_pictureLabel->setText(i18nc("@info", "No picture is chosen. Choose the picture a procedure is to be found for."));
    }
}

bool FitTool::choosePicture(const QString &path, QString *said)
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QImage image = reader.read();
    if (image.isNull()) {
        *said = i18nc("@info %1 a file, %2 the reader's reason", "“%1” could not be read as a picture (%2). Nothing was changed.", path, reader.errorString());
        return false;
    }
    QString prepared;
    const QImage square = FitRun::readable(image, &prepared);
    if (square.isNull()) {
        *said = prepared;
        return false;
    }
    m_path = path;
    m_picture = image;
    m_pictureLabel->setText(i18nc("@info %1 a file's name, %2 %3 its size", "%1, %2 × %3 pixels.", QFileInfo(path).fileName(), image.width(), image.height()) + (prepared.isEmpty() ? QString() : QLatin1Char(' ') + prepared));
    m_pictureLabel->setToolTip(path);
    m_shownTargets = {square};
    m_placed[0] = m_placed[1] = 0;
    m_eye->hide();
    showCompare();
    refreshButtons();
    return true;
}

void FitTool::setPhotograph(const QImage &left, const QImage &right)
{
    m_photoLeft = left;
    m_photoRight = right;
    refreshButtons();
}

QString FitTool::freeName(const QString &wish) const
{
    // letters, digits, - and _; short enough for the names of its parts to fit werkkzeug3's limit
    QString base = wish;
    base.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9_-]")), QStringLiteral("_"));
    base = base.left(12);
    if (base.isEmpty()) {
        base = QStringLiteral("fit");
    }
    QStringList taken = m_doc->namedOperators();
    for (int p = 0; p < m_doc->pageCount(); ++p) {
        taken << m_doc->pageName(p);
    }
    auto isFree = [&taken](const QString &name) {
        for (const QString &t : std::as_const(taken)) {
            if (t == name || t.startsWith(name + QLatin1Char('.'))) {
                return false;
            }
        }
        return true;
    };
    QString name = base;
    for (int n = 2; !isFree(name); ++n) {
        name = base + QString::number(n);
    }
    return name;
}

bool FitTool::startFit(bool photograph, QString *said)
{
    if (busy()) {
        *said = i18nc("@info", "A fit is already running. Wait for it, or stop it first.");
        return false;
    }
    if (!m_doc->isOpen()) {
        *said = i18nc("@info", "No project is open to place a procedure in. Start a new project or open one first.");
        return false;
    }
    QList<QImage> pictures;
    QString prepared;
    if (photograph) {
        if (m_doc->stereo().kind != SWZ_STEREO_PHOTOGRAPH || m_photoLeft.isNull() || m_photoRight.isNull()) {
            *said = i18nc("@info", "The project has no stereo photograph with two eyes to fit. Choose one in the Stereo panel first.");
            return false;
        }
        const QImage l = FitRun::readable(m_photoLeft, &prepared), r = FitRun::readable(m_photoRight, &prepared);
        if (l.isNull() || r.isNull()) {
            *said = prepared;
            return false;
        }
        pictures << l << r;
        m_wish = QFileInfo(m_doc->stereo().source).completeBaseName();
    } else {
        if (m_picture.isNull()) {
            *said = i18nc("@info", "No picture is chosen. Choose the picture a procedure is to be found for.");
            return false;
        }
        pictures << FitRun::readable(m_picture, &prepared);
        m_wish = QFileInfo(m_path).completeBaseName();
    }
    m_photograph = photograph;
    m_forPartner = false;
    m_ask = m_options.arguments();
    begin(pictures);
    return true;
}

void FitTool::setOptions(const FitOptions &options)
{
    m_options = options;
    m_optionsSaid->setText(m_options.said());
}

void FitTool::startForPartner(const QString &partner, bool photograph, const QString &name, const QStringList &ask, const PartnerDone &done)
{
    m_partnerRefusalCatalogue = {};
    if (busy()) {
        done(false, QStringLiteral("A fit is already running in the person's editor; call again when it has ended."), QString(), {});
        return;
    }
    QList<QImage> pictures;
    QString prepared;
    if (photograph) {
        if (m_doc->stereo().kind != SWZ_STEREO_PHOTOGRAPH || m_photoLeft.isNull() || m_photoRight.isNull()) {
            done(false, QStringLiteral("The project's stereo photograph is not read in the person's editor (its file may be missing); the person chooses it in the Stereo panel."), QString(), {});
            return;
        }
        pictures << FitRun::readable(m_photoLeft, &prepared) << FitRun::readable(m_photoRight, &prepared);
        m_wish = name.isEmpty() ? QFileInfo(m_doc->stereo().source).completeBaseName() : name;
    } else {
        if (m_picture.isNull()) {
            done(false, QStringLiteral("The person has not chosen a picture in the editor's Fit panel. Only the person chooses the picture; ask them to choose one, then call again."), QString(), {});
            return;
        }
        pictures << FitRun::readable(m_picture, &prepared);
        m_wish = name.isEmpty() ? QFileInfo(m_path).completeBaseName() : name;
    }
    for (const QImage &p : std::as_const(pictures)) {
        if (p.isNull()) {
            done(false, QStringLiteral("The picture is smaller than 64 pixels on a side; the fitter reads a square of 64 pixels or more."), QString(), {});
            return;
        }
    }
    m_photograph = photograph;
    m_forPartner = true;
    m_partner = partner;
    m_partnerDone = done;
    m_ask = ask;
    begin(pictures);
}

void FitTool::begin(const QList<QImage> &pictures)
{
    m_targets = pictures;
    m_found.clear();
    m_procedures.clear();
    m_final.clear();
    m_queue = int(pictures.size());
    m_steps->clear();
    m_notes->clear();
    m_noteCount = 0;
    m_notesCatalogue = {};
    m_fitSeconds = 0;
    m_name = freeName(m_wish);
    m_fitGeneration = m_doc->generation();
    m_clock.start();
    m_tick.start();
    if (m_forPartner) {
        Q_EMIT said(i18nc("@info %1 is a partner's name", "%1 started the fitter on the picture you chose. The Fit panel shows it; Stop ends it.", m_partner), false);
    }
    refreshButtons();
    next();
}

void FitTool::next()
{
    const int which = int(m_targets.size()) - m_queue;
    m_glyphsSaid.clear();
    m_run.start(m_targets.at(which), m_ask);
    refreshButtons();
    sayProgress();
}

void FitTool::stopFit()
{
    if (!busy()) {
        return;
    }
    m_run.stop();
    m_queue = 0;
    m_tick.stop();
    setState(i18nc("@info", "The fit was stopped. Nothing was placed."));
    refreshButtons();
    if (m_forPartner && m_partnerDone) {
        const PartnerDone done = m_partnerDone;
        m_partnerDone = nullptr;
        done(false, QStringLiteral("The person stopped the fit; nothing was placed."), QString(), {});
    }
    Q_EMIT settled();
}

QString FitTool::notesText() const
{
    return m_notes->toPlainText();
}

void FitTool::runFinished(bool ok, const QString &refusal, const QString &partnerRefusal)
{
    if (!ok) {
        m_queue = 0;
        m_tick.stop();
        setState(refusal);
        refreshButtons();
        if (m_forPartner && m_partnerDone) {
            const PartnerDone done = m_partnerDone;
            m_partnerDone = nullptr;
            m_partnerRefusalCatalogue = m_run.refusalCatalogue();
            done(false, partnerRefusal, QString(), {});
        } else {
            Q_EMIT said(refusal, true);
        }
        Q_EMIT settled();
        return;
    }
    // one procedure for the whole picture today; a fitter that answers with several gives several, each placed
    // on its own page by the same code
    const QList<FitProcedure> procedures = m_run.procedures();
    m_found << m_run.steps();
    m_procedures << procedures;
    m_final << procedures.constFirst().script;
    m_fitSeconds += m_run.seconds();
    const bool eyes = m_targets.size() == 2;
    const int which = int(m_targets.size()) - m_queue;
    for (const FitStep &s : m_run.steps()) {
        const QString size = i18nc("@item:inlistbox a step the fitter kept: how many operators the procedure has so far (%1, always several) and its size in bytes (%2)", "%1 operators, %2 bytes", s.operators, s.bytes);
        const QString head = !eyes ? QString() : which == 0 ? i18nc("@item:inlistbox prefix", "Left eye: ") : i18nc("@item:inlistbox prefix", "Right eye: ");
        m_steps->addItem(head + size + QStringLiteral(" — ") + s.label);
    }
    --m_queue;
    if (m_queue > 0) {
        next();
        return;
    }
    m_tick.stop();
    m_shownTargets = m_targets;
    m_eye->setVisible(m_targets.size() == 2);
    if (m_forPartner) {
        bool several = false;
        for (const QList<FitProcedure> &list : std::as_const(m_procedures)) {
            several = several || list.size() > 1;
        }
        setState(several ? i18nc("@info %1 a partner's name", "The fit %1 started has ended, and the fitter answered with several procedures for one picture. A partner's tool places one for each picture; start this fit yourself to place them all.", m_partner)
                         : i18nc("@info %1 a partner's name, %2 seconds", "The fit %1 started has ended after %2 s; its procedure goes to the project the way you chose for partners.", m_partner, QLocale().toString(m_fitSeconds, 'f', 0)));
        refreshButtons();
        const PartnerDone done = m_partnerDone;
        m_partnerDone = nullptr;
        if (done) {
            if (several) {
                done(false, QStringLiteral("The fitter answered with several procedures for one picture; fit_picture places one for each picture. The person starts this fit in the Fit panel to place them all."), QString(), {});
            } else {
                done(true, QString(), m_name, m_final);
            }
        }
        showCompare();
        Q_EMIT settled();
        return;
    }
    if (m_doc->generation() != m_fitGeneration || !m_doc->isOpen()) {
        // the fit was started for a project that is no longer the open one: its procedure is not put into another
        setState(i18nc("@info", "Another project was opened while the picture was being fitted. Nothing was placed; start the fit again for this project."));
        refreshButtons();
        Q_EMIT said(m_state->text(), true);
        Q_EMIT settled();
        return;
    }
    place();
}

// What the fitter found, on the project's pages: a page for each procedure, a journalled step for each step the
// fitter kept; for the photograph's two eyes, one more step names the two results as the left and the right eye's.
void FitTool::place()
{
    const bool eyes = m_found.size() == 2;
    quint32 roots[2] = {0, 0};
    bool ok = true;
    m_pages.clear();
    for (int e = 0; e < m_found.size() && ok; ++e) {
        const QString eyeName = !eyes ? m_name : m_name + (e == 0 ? QStringLiteral(".L") : QStringLiteral(".R"));
        const int count = int(m_procedures.at(e).size());
        for (int p = 0; p < count && ok; ++p) {
            const int index = m_procedures.at(e).at(p).index;
            // one procedure for the picture: the page is named after it; several: NAME.1, NAME.2 ... in the fitter's order
            const QString name = count == 1 ? eyeName : eyeName + QLatin1Char('.') + QString::number(p + 1);
            const QByteArray nameBytes = name.toLatin1();
            QList<FitStep> steps;
            for (const FitStep &s : m_found.at(e)) {
                if (s.procedure == index) {
                    steps << s;
                }
            }
            if (steps.isEmpty()) { // a fitter that names no steps: the procedure as found is its one step
                FitStep whole;
                whole.procedure = index;
                whole.script = m_procedures.at(e).at(p).script;
                steps << whole;
            }
            quint32 root = 0;
            for (int k = 0; k < steps.size() && ok; ++k) {
                const QByteArray script = steps.at(k).script;
                const QString label = i18nc("a step in the journal; %1 the procedure's name, %2 the step's number, %3 how many steps", "Fit “%1”: step %2 of %3", name, k + 1, steps.size());
                ok = m_doc->change(label, [&](swz_doc *d) {
                    quint32 page = 0;
                    if (k == 0) {
                        if (swz_add_page(d, nameBytes.constData(), quint32(nameBytes.size()), &page) != 0) {
                            return false;
                        }
                    } else {
                        bool found = false;
                        for (int pg = 0; pg < m_doc->pageCount(); ++pg) {
                            if (m_doc->pageName(pg) == name) {
                                page = quint32(pg);
                                found = true;
                            }
                        }
                        if (!found) {
                            return false;
                        }
                    }
                    return swz_place_procedure(d, page, nameBytes.constData(), quint32(nameBytes.size()), script.constData(), size_t(script.size()), k == 0 ? 0 : 1, &root) == 0;
                });
            }
            if (ok) {
                m_pages << name;
                if (p == 0) {
                    roots[e] = root;
                }
            }
        }
    }
    if (ok && eyes) {
        StereoView v = m_doc->stereo();
        v.first = roots[0];
        v.second = roots[1];
        ok = m_doc->setStereo(v, i18nc("a step in the journal", "Stereo: the two eyes' procedures are the fitted ones"));
    }
    if (!ok) {
        setState(i18nc("@info", "The fitter's procedure could not be placed; the reason is said in the window. Undo takes back what was placed of it."));
        refreshButtons();
        Q_EMIT settled();
        return;
    }
    m_placed[0] = roots[0];
    m_placed[1] = roots[1];
    const QString time = QLocale().toString(m_fitSeconds, 'f', 0);
    setState(eyes ? i18nc("@info %1 %2 names of pages, %3 seconds", "Fitted in %3 s. The left eye's procedure is on the page “%1”, the right eye's on “%2”; they are now the project's two procedures. Every operator can be changed, and Undo walks back step by step.", m_name + QStringLiteral(".L"), m_name + QStringLiteral(".R"), time)
                  : i18nc("@info %1 a page's name, %2 seconds", "Fitted in %2 s. The procedure is on the page “%1”. Every operator can be changed, and Undo walks back step by step.", m_name, time));
    refreshButtons();
    showCompare();
    Q_EMIT placed(roots[0]);
}

void FitTool::showCompare()
{
    const int eye = m_shownTargets.size() == 2 ? qBound(0, m_eye->currentIndex(), 1) : 0;
    m_pictureView->setImage(m_shownTargets.value(eye));
    m_procedureView->setImage(QImage());
    m_procedureSum.clear();
    m_compareSaid->setText(m_shownTargets.isEmpty() ? QString() : m_placed[eye] == 0 ? i18nc("@info", "The square the fitter reads. The procedure is shown beside it once it is found.") : QString());
    keepRoom(m_compareSaid);
    m_soon.start();
}

void FitTool::drawProcedure()
{
    const int eye = m_shownTargets.size() == 2 ? qBound(0, m_eye->currentIndex(), 1) : 0;
    const quint32 id = m_placed[eye];
    const QImage target = m_shownTargets.value(eye);
    if (id == 0 || target.isNull() || !m_doc->isOpen()) {
        m_drawing.stop();
        return;
    }
    QByteArray graph;
    QString refusal;
    if (!m_doc->packedGraph(id, &graph, &refusal)) {
        m_procedureView->setImage(QImage());
        m_compareSaid->setText(refusal);
        keepRoom(m_compareSaid);
        return;
    }
    // at the picture's own size, so that 1:1 compares pixel with pixel
    m_drawing.start(graph, m_memoryMb, m_seconds, false, target.width());
}
