// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "mainwindow.h"
#include "stereoarea.h"
#include "stereopanel.h"
#include "compareview.h"
#include "core.h"
#include "oppalette.h"
#include "pictureview.h"
#include "document.h"
#include "fittool.h"
#include "fonts.h"
#include "glyphbrowser.h"
#include "journalview.h"
#include "pagecanvas.h"
#include "parampanel.h"
#include "partnershub.h"
#include "preview.h"
#include "settingsdialog.h"

#include <KActionCollection>
#include <KActionMenu>
#include <KConfigGroup>
#include <KIO/StoredTransferJob>
#include <KLocalizedString>
#include <KMessageBox>
#include <KMessageWidget>
#include <KRecentFilesAction>
#include <KSharedConfig>
#include <KStandardAction>
#include <KStandardGuiItem>
#include <KToggleAction>
#include <QDockWidget>
#include <QFile>
#include <QFileDialog>
#include <QGuiApplication>
#include <QInputDialog>
#include <QMenu>
#include <QPainter>
#include <QSvgRenderer>
#include <QLabel>
#include <QListWidget>
#include <QScrollArea>
#include <QScrollBar>
#include <QStatusBar>
#include <QVBoxLayout>

MainWindow::MainWindow(QWidget *parent)
    : KXmlGuiWindow(parent)
    , m_doc(new Document(this))
{
    // before the window exists: where the desktop takes a stereo declaration, the window gets the alpha buffer
    // its 3D area's hole needs. Elsewhere it is the window it always was.
    StereoArea::prepareWindow(this);
    auto *centre = new QWidget(this);
    auto *layout = new QVBoxLayout(centre);
    layout->setContentsMargins(0, 0, 0, 0);
    m_message = new KMessageWidget(centre);
    m_message->setObjectName(QStringLiteral("windowMessage"));
    m_message->setWordWrap(true);
    m_message->hide();
    // a font the project names and this machine does not have: said for as long as it is so, with the person's
    // choices as buttons. Never another font in its place behind the person's back.
    m_fontMessage = new KMessageWidget(centre);
    m_fontMessage->setObjectName(QStringLiteral("fontMessage"));
    m_fontMessage->setWordWrap(true);
    m_fontMessage->setCloseButtonVisible(false);
    m_fontMessage->hide();
    m_chooseFont = new QAction(QIcon::fromTheme(QStringLiteral("preferences-desktop-font")), i18nc("@action:button", "Choose Another Font…"), this);
    m_chooseFont->setObjectName(QStringLiteral("fontChoose"));
    m_lookForFonts = new QAction(QIcon::fromTheme(QStringLiteral("view-refresh")), i18nc("@action:button", "Look for Fonts Again"), this);
    m_lookForFonts->setObjectName(QStringLiteral("fontLookAgain"));
    m_drawWithoutText = new QAction(QIcon::fromTheme(QStringLiteral("draw-text")), i18nc("@action:button", "Draw Without the Texts"), this);
    m_drawWithoutText->setObjectName(QStringLiteral("fontDrawWithout"));
    m_takeFont = new QAction(QIcon::fromTheme(QStringLiteral("dialog-ok-apply")), i18nc("@action:button", "Take This Machine's Font"), this);
    m_takeFont->setObjectName(QStringLiteral("fontTake"));
    connect(m_chooseFont, &QAction::triggered, this, &MainWindow::chooseAnotherFont);
    connect(m_lookForFonts, &QAction::triggered, this, &MainWindow::lookForFonts);
    connect(m_drawWithoutText, &QAction::triggered, this, [this] {
        m_textHandsOn->setChecked(true); // the View menu's own switch: the preview says how many texts were left out
    });
    connect(m_takeFont, &QAction::triggered, this, [this] {
        m_doc->takeFont(m_fontAsked);
    });
    m_canvas = new PageCanvas(m_doc, centre);
    m_canvas->setObjectName(QStringLiteral("pageCanvas"));
    m_scroll = new QScrollArea(centre);
    m_scroll->setWidget(m_canvas);
    m_scroll->setFrameShape(QFrame::NoFrame);
    layout->addWidget(m_scroll, 1);
    // under the page, so that the page does not move under the person's pointer when something is said
    layout->addWidget(m_fontMessage);
    layout->addWidget(m_message);
    setCentralWidget(centre);

    auto dock = [this](const QString &name, const QString &title, QWidget *widget, Qt::DockWidgetArea area) {
        auto *d = new QDockWidget(title, this);
        d->setObjectName(name);
        d->setWidget(widget);
        addDockWidget(area, d);
        actionCollection()->addAction(QStringLiteral("view_") + name, d->toggleViewAction());
        return d;
    };
    m_pages = new QListWidget(this);
    m_pages->setObjectName(QStringLiteral("pageList"));
    m_pages->setAccessibleName(i18nc("@info accessible name", "Pages of the project"));
    QDockWidget *pagesDock = dock(QStringLiteral("pages"), i18nc("@title:window the list of the project's pages", "Pages"), m_pages, Qt::LeftDockWidgetArea);
    m_palette = new OpPalette(this);
    QDockWidget *operatorsDock = dock(QStringLiteral("operators"), i18nc("@title:window the list of operator classes to build with", "Operators"), m_palette, Qt::LeftDockWidgetArea);
    m_preview = new Preview(m_doc, this);
    QDockWidget *previewDock = dock(QStringLiteral("preview"), i18nc("@title:window the picture of the selected operator", "Preview"), m_preview, Qt::RightDockWidgetArea);
    m_previewDock = previewDock;
    // floated, the preview is a window of its own: it gets the same alpha buffer the main window has, so that its
    // 3D area's hole works there too
    StereoArea::prepareWindow(previewDock);
    m_panel = new ParamPanel(m_doc, this);
    QDockWidget *parametersDock = dock(QStringLiteral("parameters"), i18nc("@title:window the selected operator's parameters", "Parameters"), m_panel, Qt::RightDockWidgetArea);
    m_journal = new JournalView(m_doc, this);
    QDockWidget *journalDock = dock(QStringLiteral("journal"), i18nc("@title:window every change with its author", "Journal"), m_journal, Qt::BottomDockWidgetArea);
    m_hub = new PartnersHub(m_doc, this);
    // in a scroll area, like the second preview: a waiting suggestion adds its own lines, and the dock keeps
    // the height the person gave it instead of pushing the page and the pictures away
    auto *partnersScroll = new QScrollArea(this);
    partnersScroll->setObjectName(QStringLiteral("partnersScroll"));
    partnersScroll->setWidgetResizable(true);
    partnersScroll->setFrameShape(QFrame::NoFrame);
    partnersScroll->setWidget(m_hub->panel());
    QDockWidget *partnersDock = dock(QStringLiteral("partners"), i18nc("@title:window what AI partners do in this project", "AI Partners"), partnersScroll, Qt::BottomDockWidgetArea);
    splitDockWidget(journalDock, partnersDock, Qt::Horizontal);
    m_stereo = new StereoPanel(m_doc, this);
    auto *stereoScroll = new QScrollArea(this);
    stereoScroll->setObjectName(QStringLiteral("stereoScroll"));
    m_stereoScroll = stereoScroll;
    stereoScroll->setWidget(m_stereo);
    stereoScroll->setWidgetResizable(true);
    stereoScroll->setFrameShape(QFrame::NoFrame);
    QDockWidget *stereoDock = dock(QStringLiteral("stereo"), i18nc("@title:window what makes the project stereo", "Stereo"), stereoScroll, Qt::RightDockWidgetArea);
    tabifyDockWidget(parametersDock, stereoDock);
    parametersDock->raise();
    m_hub->setPreview(m_preview);
    m_compare = new CompareView(m_doc, m_preview, true, this);
    // in a scroll area: in a small dock its parts keep their own room and a scroll bar appears, instead of
    // the pictures lying over the words
    auto *compareScroll = new QScrollArea(this);
    compareScroll->setObjectName(QStringLiteral("compareScroll"));
    compareScroll->setWidgetResizable(true);
    compareScroll->setFrameShape(QFrame::NoFrame);
    compareScroll->setWidget(m_compare);
    m_compareDock = dock(QStringLiteral("compare"), i18nc("@title:window the picture before and after a step", "Before and After"), compareScroll, Qt::RightDockWidgetArea);
    tabifyDockWidget(parametersDock, m_compareDock); // one place, two tabs: the parameters, or the two sides of a step
    parametersDock->raise();

    // the fitter as a tool: a picture's pixels in, operators on a page out
    m_fit = new FitTool(m_doc, this);
    auto *fitScroll = new QScrollArea(this);
    fitScroll->setObjectName(QStringLiteral("fitScroll"));
    fitScroll->setWidgetResizable(true);
    fitScroll->setFrameShape(QFrame::NoFrame);
    fitScroll->setWidget(m_fit);
    m_fitDock = dock(QStringLiteral("fit"), i18nc("@title:window find a procedure for a picture", "Fit a Picture"), fitScroll, Qt::RightDockWidgetArea);
    // in the preview's place, as a second tab: the tool has pictures of its own (the picture beside the procedure),
    // which need the room the preview has
    tabifyDockWidget(previewDock, m_fitDock);
    previewDock->raise();
    m_hub->setFitTool(m_fit);

    // the glyph browser: this machine's fonts, the fonts of drawings first; a glyph as a seed
    {
        QString said;
        if (!Fonts::self()->ensure(&said) && !said.isEmpty()) {
            QMetaObject::invokeMethod(this, [this, said] { say(said, true); }, Qt::QueuedConnection);
        }
    }
    m_glyphs = new GlyphBrowser(this);
    // in a scroll area, like the other tools: in a short dock the font's description and the buttons keep their
    // room and a scroll bar appears, instead of a sentence cut in the middle
    auto *glyphScroll = new QScrollArea(this);
    glyphScroll->setObjectName(QStringLiteral("glyphScroll"));
    glyphScroll->setWidgetResizable(true);
    glyphScroll->setFrameShape(QFrame::NoFrame);
    glyphScroll->setWidget(m_glyphs);
    // never sideways: the dock is as wide as the panel's widest part needs in the person's language (a button's
    // words are longer in German or Polish), with room for the upright scroll bar
    glyphScroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
    glyphScroll->setMinimumWidth(m_glyphs->minimumSizeHint().width() + glyphScroll->verticalScrollBar()->sizeHint().width() + 2 * glyphScroll->frameWidth());
    m_glyphDock = dock(QStringLiteral("glyphs"), i18nc("@title:window the glyphs of this machine's fonts", "Glyphs"), glyphScroll, Qt::LeftDockWidgetArea);
    tabifyDockWidget(operatorsDock, m_glyphDock);
    operatorsDock->raise();
    connect(m_glyphs, &GlyphBrowser::placeAsked, this, [this](quint32 fontIndex, quint32 character, const QString &glyphName) {
        placeSeed(fontIndex, character, glyphName);
    });
    connect(m_glyphs, &GlyphBrowser::lookAgainAsked, this, &MainWindow::lookForFonts);
    connect(Fonts::self(), &Fonts::changed, this, [this] {
        showFonts();
        m_preview->setTextHandsOn(m_textHandsOn && m_textHandsOn->isChecked()); // drawn again: a font that was missing may be here now
        m_compare->setTextHandsOn(m_textHandsOn && m_textHandsOn->isChecked());
    });
    connect(m_fit, &FitTool::chooseAsked, this, &MainWindow::chooseFitPicture);
    connect(m_fit, &FitTool::optionsAsked, this, [this] {
        // not modal for the whole program: the partners' socket and the previews go on behind it
        auto *dialog = new FitOptionsDialog(m_fit->options(), this);
        dialog->setAttribute(Qt::WA_DeleteOnClose);
        connect(dialog, &QDialog::accepted, this, [this, dialog] {
            m_fit->setOptions(dialog->options());
        });
        dialog->open();
    });
    connect(m_fit, &FitTool::said, this, [this](const QString &sentence, bool isRefusal) {
        say(sentence, isRefusal);
    });
    connect(m_fit, &FitTool::placed, this, [this](quint32 id) {
        m_canvas->select(id); // the window goes to what the fitter placed
    });

    m_facts = new QLabel(this);
    statusBar()->addPermanentWidget(m_facts);

    connect(m_pages, &QListWidget::currentRowChanged, this, [this](int row) {
        if (row >= 0 && row != m_canvas->page()) {
            m_canvas->setPage(row);
        }
    });
    connect(m_canvas, &PageCanvas::pageShown, this, [this](int page) {
        if (m_pages->currentRow() != page) {
            const QSignalBlocker b(m_pages);
            m_pages->setCurrentRow(page);
        }
        // the page's operators in view: its grid is werkkzeug3's whole page, and a project may use any part of it
        const QRect content = m_canvas->contentRect();
        m_scroll->horizontalScrollBar()->setValue(content.isEmpty() ? 0 : qMax(0, content.left() - 24));
        m_scroll->verticalScrollBar()->setValue(content.isEmpty() ? 0 : qMax(0, content.top() - 24));
    });
    connect(m_canvas, &PageCanvas::said, this, [this](const QString &sentence) {
        say(sentence, false);
    });
    connect(m_canvas, &PageCanvas::dragSaid, this, [this](const QString &sentence) {
        // what the connection rules make of the place under the drag, also where a screen reader finds it
        if (sentence.isEmpty()) {
            statusBar()->clearMessage();
        } else {
            statusBar()->showMessage(sentence);
            m_message->animatedHide(); // what was said before is about an earlier try
        }
    });
    connect(m_canvas, &PageCanvas::wantVisible, this, [this](const QRect &r) {
        m_scroll->ensureVisible(r.center().x(), r.center().y(), r.width() / 2 + 8, r.height() / 2 + 8);
    });
    connect(m_canvas, &PageCanvas::addAsked, m_palette, &OpPalette::focusSearch);
    m_canvas->setContextMenuPolicy(Qt::CustomContextMenu);
    connect(m_canvas, &QWidget::customContextMenuRequested, this, &MainWindow::canvasMenu);
    connect(m_palette, &OpPalette::chosen, this, [this](quint32 classId) {
        if (!m_doc->isOpen()) {
            say(i18nc("@info", "No project is open to add an operator to. Start a new project or open one first."), true);
            return;
        }
        if (m_canvas->addAtCursor(classId)) {
            m_canvas->setFocus(); // the next key goes to the page: b, h, Delete, the arrows
        }
    });
    connect(m_compare, &CompareView::takeAsked, m_hub, &PartnersHub::takeSuggestion);
    connect(m_compare, &CompareView::dropAsked, m_hub, &PartnersHub::dropSuggestion);
    connect(m_compare, &CompareView::undoAsked, m_doc, &Document::undo);
    connect(m_canvas, &PageCanvas::selectionChanged, this, [this](quint32 id) {
        m_panel->setOperator(id);
        m_preview->setOperator(id);
        m_stereo->setSelected(id);
        for (QAction *a : std::as_const(m_operatorActions)) {
            a->setEnabled(id != 0);
        }
        if (id != 0) {
            m_scroll->ensureVisible(m_canvas->opRect(id).center().x(), m_canvas->opRect(id).center().y(), 80, 60);
        }
    });
    connect(m_doc, &Document::changed, this, &MainWindow::projectChanged);
    connect(m_doc, &Document::refused, this, [this](const QString &sentence) {
        say(sentence, true); // every refusal of the core is shown as its sentence
    });
    connect(m_hub, &PartnersHub::notice, this, [this](const QString &text) {
        say(text, false);
        if (m_doc->suggestionWaits()) {
            m_compareDock->show();
            m_compareDock->raise();
        }
    });
    connect(m_hub, &PartnersHub::applied, this, [this](quint32 id, const QString &partner, const QString &label) {
        if (id != 0) {
            m_canvas->select(id); // "apply and show": the window goes to what the partner changed
        }
        say(i18nc("@info %1 is a partner's name, %2 what the step does", "%1 changed the project: %2. Undo takes it back.", partner, label), false);
        m_compareDock->show(); // the picture before and after, beside the marked operators
        m_compareDock->raise();
    });

    setupActions();
    // the first sizes; the person's own arrangement is kept and restored from then on
    resizeDocks({pagesDock, previewDock}, {200, 340}, Qt::Horizontal);
    resizeDocks({previewDock, parametersDock, journalDock}, {370, 270, 130}, Qt::Vertical);
    resizeDocks({pagesDock, operatorsDock}, {150, 320}, Qt::Vertical);
    setupGUI(QSize(1200, 760), Default, QStringLiteral(":/kxmlgui5/stereowerkkzeug/stereowerkkzeugui.rc"));
    applyLimits();
    m_hub->listen();
    projectChanged();
}

MainWindow::~MainWindow() = default;

void MainWindow::setupActions()
{
    KActionCollection *ac = actionCollection();
    KStandardAction::openNew(this, &MainWindow::newProject, ac);
    auto *examples = new KActionMenu(QIcon::fromTheme(QStringLiteral("document-new-from-template")), i18nc("@action:inmenu", "New from an Example"), this);
    ac->addAction(QStringLiteral("file_new_example"), examples);
    for (const QString &name : exampleNames()) {
        auto *a = new QAction(exampleTitle(name), this);
        ac->addAction(QStringLiteral("file_new_example_") + name, a);
        examples->addAction(a);
        connect(a, &QAction::triggered, this, [this, name] {
            newFromExample(name);
        });
    }
    KStandardAction::open(this, &MainWindow::fileOpen, ac);
    m_recent = KStandardAction::openRecent(this, &MainWindow::openUrl, ac);
    m_recent->loadEntries(KSharedConfig::openConfig()->group(QStringLiteral("Recent Files")));
    m_save = KStandardAction::save(this, &MainWindow::fileSave, ac);
    m_saveAs = KStandardAction::saveAs(this, &MainWindow::fileSaveAs, ac);
    m_undo = KStandardAction::undo(m_doc, &Document::undo, ac);
    m_redo = KStandardAction::redo(m_doc, &Document::redo, ac);
    KStandardAction::quit(this, &QWidget::close, ac);
    KStandardAction::preferences(this, &MainWindow::configure, ac);

    // building on the page
    auto add = [this, ac](const QString &name, const QString &icon, const QString &text, const QKeySequence &key, auto slot, bool needsOperator) {
        auto *a = new QAction(QIcon::fromTheme(icon), text, this);
        ac->addAction(name, a);
        if (!key.isEmpty()) {
            ac->setDefaultShortcut(a, key);
        }
        connect(a, &QAction::triggered, this, slot);
        (needsOperator ? m_operatorActions : m_projectActions) << a;
        a->setEnabled(false);
        return a;
    };
    add(QStringLiteral("op_add"), QStringLiteral("list-add"), i18nc("@action", "Add an Operator…"), QKeySequence(Qt::Key_Insert), [this] { m_palette->focusSearch(); }, false);
    add(QStringLiteral("op_rename"), QStringLiteral("edit-rename"), i18nc("@action", "Name the Operator…"), QKeySequence(Qt::Key_F2), [this] { renameOperator(); }, true);
    add(QStringLiteral("op_bypass"), QStringLiteral("media-skip-forward"), i18nc("@action switch an operator's bypass on or off", "Bypass"), QKeySequence(), [this] { m_canvas->toggleBypass(); }, true);
    add(QStringLiteral("op_hide"), QStringLiteral("view-hidden"), i18nc("@action switch an operator's hide mark on or off", "Hide"), QKeySequence(), [this] { m_canvas->toggleHide(); }, true);
    add(QStringLiteral("op_delete"), QStringLiteral("edit-delete"), i18nc("@action", "Remove the Operator"), QKeySequence(), [this] { m_canvas->removeSelected(); }, true);
    add(QStringLiteral("page_add"), QStringLiteral("list-add"), i18nc("@action", "Add a Page…"), QKeySequence(), [this] { addPage(); }, false);
    add(QStringLiteral("page_rename"), QStringLiteral("edit-rename"), i18nc("@action", "Name the Page…"), QKeySequence(), [this] { renamePage(); }, false);
    add(QStringLiteral("page_remove"), QStringLiteral("list-remove"), i18nc("@action", "Remove the Page"), QKeySequence(), [this] { removePage(); }, false);

    // looking: the preview's own switches, also in the View menu
    ac->addAction(QStringLiteral("preview_pin"), m_preview->pinAction());
    ac->addAction(QStringLiteral("preview_fit"), m_preview->fitAction());
    ac->addAction(QStringLiteral("preview_actual"), m_preview->actualSizeAction());
    ac->addAction(QStringLiteral("preview_larger"), m_preview->zoomInAction());
    ac->addAction(QStringLiteral("preview_smaller"), m_preview->zoomOutAction());
    ac->addAction(QStringLiteral("preview_tiled"), m_preview->tiledAction());
    ac->setDefaultShortcut(m_preview->pinAction(), QKeySequence(Qt::CTRL | Qt::Key_P));
    ac->setDefaultShortcut(m_preview->tiledAction(), QKeySequence(Qt::CTRL | Qt::Key_T));
    ac->setDefaultShortcut(m_preview->actualSizeAction(), QKeySequence(Qt::CTRL | Qt::Key_1));

    m_textHandsOn = new KToggleAction(i18nc("@option:check", "Draw Past Text Operators"), this);
    m_textHandsOn->setToolTip(i18nc("@info:tooltip", "Unmarked, a Text operator is drawn with its font; a font that is not on this machine is said by name, and nothing is drawn in its place. Marked, every Text operator hands its input on undrawn, and the preview says how many did."));
    m_textHandsOn->setChecked(KSharedConfig::openConfig()->group(QStringLiteral("Drawing")).readEntry("TextHandsOn", false));
    ac->addAction(QStringLiteral("view_text_hands_on"), m_textHandsOn);
    connect(m_textHandsOn, &KToggleAction::toggled, this, [this](bool on) {
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Drawing"));
        group.writeEntry("TextHandsOn", on);
        group.sync();
        m_preview->setTextHandsOn(on);
        m_compare->setTextHandsOn(on);
        showFonts(); // the font message says that the texts are left out, and no longer offers it
    });
    ac->addAction(QStringLiteral("tools_look_for_fonts"), m_lookForFonts);
    m_compare->setTextHandsOn(m_textHandsOn->isChecked());
    m_preview->setTextHandsOn(m_textHandsOn->isChecked());

    m_showAlpha = new KToggleAction(i18nc("@option:check", "Show the Picture Through Its Alpha"), this);
    m_showAlpha->setToolTip(i18nc("@info:tooltip", "Unmarked, the preview shows the colours as they are: many textures keep nothing in their alpha. Marked, it shows the picture through its alpha, over a checked ground."));
    m_showAlpha->setChecked(KSharedConfig::openConfig()->group(QStringLiteral("Drawing")).readEntry("ShowAlpha", false));
    ac->addAction(QStringLiteral("view_show_alpha"), m_showAlpha);
    connect(m_showAlpha, &KToggleAction::toggled, this, [this](bool on) {
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Drawing"));
        group.writeEntry("ShowAlpha", on);
        group.sync();
        m_preview->setShowAlpha(on);
    });
    m_preview->setShowAlpha(m_showAlpha->isChecked());
    setupStereo();
}

void MainWindow::applyLimits()
{
    m_preview->setLimits(SettingsDialog::memoryMb(), SettingsDialog::seconds());
    m_hub->setLimits(SettingsDialog::memoryMb(), SettingsDialog::seconds());
    m_compare->setLimits(SettingsDialog::memoryMb(), SettingsDialog::seconds());
    m_fit->setLimits(SettingsDialog::memoryMb(), SettingsDialog::seconds());
}

void MainWindow::configure()
{
    auto *dialog = new SettingsDialog(m_hub, this);
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    connect(dialog, &SettingsDialog::limitsChanged, this, &MainWindow::applyLimits);
    dialog->open();
}

QString MainWindow::journalState() const
{
    const QList<StepView> j = m_doc->journal();
    return QStringLiteral("%1/%2/%3/%4").arg(m_doc->generation()).arg(m_doc->appliedSteps()).arg(j.size()).arg(m_doc->suggestionWaits());
}

void MainWindow::say(const QString &sentence, bool isRefusal)
{
    m_messageState = journalState(); // the message is about the project as it stands now
    m_message->setMessageType(isRefusal ? KMessageWidget::Error : KMessageWidget::Information);
    m_message->setText(sentence);
    m_message->animatedShow();
}

bool MainWindow::modified() const
{
    return m_doc->isOpen() && (m_doc->appliedSteps() != m_savedSteps || m_doc->recordsTouched());
}

void MainWindow::showFonts()
{
    // The first font of the project that is not on this machine, else the first that is here in another
    // version; nothing when every font is here as the project names it.
    const QList<DocFontView> fonts = m_doc->fonts();
    const DocFontView *missing = nullptr, *other = nullptr;
    for (const DocFontView &f : fonts) {
        if (f.state == 3 && !missing) {
            missing = &f;
        } else if (f.state == 2 && !other) {
            other = &f;
        }
    }
    // said once for each state: the message's buttons stay where they are while nothing about the fonts changes
    const QString state = missing ? QStringLiteral("missing %1 %2 %3 %4").arg(missing->key).arg(missing->uses).arg(missing->recorded).arg(m_textHandsOn && m_textHandsOn->isChecked())
                          : other ? QStringLiteral("other %1 %2 %3").arg(other->key, other->hereVersion, other->sha256)
                                  : QString();
    if (state == m_fontState && m_fontMessage->isVisible() == !state.isEmpty()) {
        return;
    }
    m_fontState = state;
    for (QAction *a : {m_chooseFont, m_lookForFonts, m_drawWithoutText, m_takeFont}) {
        m_fontMessage->removeAction(a);
    }
    auto orNotStated = [](const QString &v) {
        return v.isEmpty() ? i18nc("@info a value a font does not state", "not stated") : v;
    };
    if (missing) {
        m_fontAsked = missing->key;
        const QString by = !missing->designer.isEmpty() ? missing->designer : missing->copyright;
        QString text = missing->recorded
            ? i18ncp("@info %1 a number, %2 a font's family and style, %3 its PostScript name, %4 its file, %5 who made it, %6 its licence class",
                     "The font “%2” is not on this machine, and %1 text of this project is drawn with it. The project was made with it: PostScript name %3, file %4, made by: %5; its licence class: %6. Nothing is fetched, and no other font is drawn in its place.",
                     "The font “%2” is not on this machine, and %1 texts of this project are drawn with it. The project was made with it: PostScript name %3, file %4, made by: %5; its licence class: %6. Nothing is fetched, and no other font is drawn in its place.",
                     int(missing->uses), missing->family + QLatin1Char(' ') + missing->style, orNotStated(missing->postscript), orNotStated(missing->file), orNotStated(by.left(120)), Fonts::licenceShown(missing->licence))
            : i18ncp("@info %1 a number, %2 a font's name",
                     "The font “%2” is not on this machine, and %1 text of this project is drawn with it. The project keeps no record of where the font came from. Nothing is fetched, and no other font is drawn in its place.",
                     "The font “%2” is not on this machine, and %1 texts of this project are drawn with it. The project keeps no record of where the font came from. Nothing is fetched, and no other font is drawn in its place.", int(missing->uses), missing->key);
        if (m_textHandsOn && m_textHandsOn->isChecked()) {
            text += QLatin1Char(' ') + i18nc("@info", "The pictures are drawn without their texts, as you chose.");
        }
        m_fontMessage->setMessageType(KMessageWidget::Error);
        m_fontMessage->setText(text);
        m_fontMessage->addAction(m_chooseFont);
        m_fontMessage->addAction(m_lookForFonts);
        if (m_textHandsOn && !m_textHandsOn->isChecked()) {
            m_fontMessage->addAction(m_drawWithoutText);
        }
        m_fontMessage->animatedShow();
    } else if (other) {
        m_fontAsked = other->key;
        m_fontMessage->setMessageType(KMessageWidget::Warning);
        // two files of one font can name the same version (a distribution's rebuild): then the checksum is what differs
        m_fontMessage->setText(other->hereVersion == other->version
                                   ? i18nc("@info %1 a font, %2 the version both files name",
                                           "The font “%1” on this machine is not the file this project was made with: both name the version %2, and their checksums differ. It is drawn with this machine's, and the texts may look different.", other->key,
                                           orNotStated(other->version))
                                   : i18nc("@info %1 a font, %2 this machine's version, %3 the project's version",
                                           "The font “%1” on this machine is another version (%2) than the one this project was made with (%3). It is drawn with this machine's, and the texts may look different.", other->key,
                                           orNotStated(other->hereVersion), orNotStated(other->version)));
        m_fontMessage->addAction(m_takeFont);
        m_fontMessage->addAction(m_chooseFont);
        m_fontMessage->animatedShow();
    } else {
        m_fontAsked.clear();
        m_fontMessage->animatedHide();
    }
}

void MainWindow::lookForFonts()
{
    QString said;
    QGuiApplication::setOverrideCursor(Qt::WaitCursor);
    const bool found = Fonts::self()->lookAgain(&said);
    QGuiApplication::restoreOverrideCursor();
    if (!found) {
        say(said.isEmpty() ? i18nc("@info", "No font was found in this machine's font folders, so no text can be drawn.") : said, true);
        return;
    }
    say(i18ncp("@info", "This machine's font folders were read again: %1 font.", "This machine's font folders were read again: %1 fonts.", Fonts::self()->list().size()), false);
}

bool MainWindow::chooseFont(const QString &from, const QString &to)
{
    return m_doc->replaceFont(from, to, i18nc("a step in the journal: the font before, the font after", "Another font for the texts of %1: %2", from, to));
}

void MainWindow::chooseAnotherFont()
{
    if (m_fontAsked.isEmpty()) {
        return;
    }
    QStringList names;
    const QList<FontView> list = Fonts::self()->list();
    for (const FontView &f : list) {
        names << f.key; // the fonts of drawings first
    }
    if (names.isEmpty()) {
        say(i18nc("@info %1 is what the core said", "This machine's fonts are not listed: %1. “Look for Fonts Again” lists them.", Fonts::self()->problem()), true);
        return;
    }
    // not modal for the whole program: the partners' socket and the previews go on behind it
    const QString from = m_fontAsked;
    auto *dialog = new QInputDialog(this);
    dialog->setObjectName(QStringLiteral("fontChooser"));
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->setWindowTitle(i18nc("@title:window", "Choose Another Font"));
    dialog->setLabelText(i18nc("@label:listbox %1 a font", "The texts that name “%1” are drawn with:", from));
    dialog->setComboBoxItems(names);
    dialog->setComboBoxEditable(false);
    connect(dialog, &QInputDialog::textValueSelected, this, [this, from](const QString &to) {
        if (!to.isEmpty()) {
            chooseFont(from, to);
        }
    });
    dialog->open();
}

bool MainWindow::placeSeed(quint32 fontIndex, quint32 character, const QString &glyphName, const QString &name)
{
    if (!m_doc->isOpen()) {
        say(i18nc("@info", "No project is open to place a seed in. Start a new project or open one first."), true);
        return false;
    }
    const QString code = QStringLiteral("u%1").arg(character, 4, 16, QLatin1Char('0'));
    QString base = name;
    if (base.isEmpty()) {
        // the name the font gives the glyph where it is plain letters, else the character's number
        QString plain;
        for (const QChar c : glyphName) {
            if (c.unicode() < 128 && (c.isLetterOrNumber() || c == QLatin1Char('-') || c == QLatin1Char('_'))) {
                plain += c;
            }
        }
        base = QStringLiteral("seed.") + (plain.isEmpty() ? code : plain.left(20));
    }
    // a name of its own in the project: seed.snowflake, seed.snowflake.2 ...
    QString unique = base;
    const QStringList taken = m_doc->namedOperators();
    QStringList pages;
    for (int i = 0; i < m_doc->pageCount(); ++i) {
        pages << m_doc->pageName(i);
    }
    for (int n = 2; taken.contains(unique) || pages.contains(unique); ++n) {
        unique = base + QLatin1Char('.') + QString::number(n);
    }
    quint32 root = 0, bytes = 0;
    const QString label = i18nc("a step in the journal: a character's number, a font, the seed's name", "Place the glyph %1 of %2 as the seed %3", code.toUpper().replace(0, 1, QStringLiteral("U+")), m_glyphs->fontKey(), unique);
    if (!m_doc->placeSeed(fontIndex, character, unique, label, &root, &bytes)) {
        return false;
    }
    m_canvas->select(root);
    say(i18nc("@info %1 the seed's name, %2 a number of bytes", "The glyph is placed as the seed “%1”, on a page of its own: a black Flat and under it a Text of the one glyph, %2 bytes. A procedure takes it through a Load operator named “%1”.", unique,
              QLocale().toString(bytes)),
        false);
    return true;
}

void MainWindow::reloadPages()
{
    const QSignalBlocker b(m_pages);
    m_pages->clear();
    const int n = m_doc->pageCount();
    for (int i = 0; i < n; ++i) {
        m_pages->addItem(m_doc->pageName(i));
    }
    m_pageCountShown = n;
    m_pages->setCurrentRow(m_canvas->page());
}

void MainWindow::projectChanged()
{
    const bool open = m_doc->isOpen();
    bool namesDiffer = m_pageCountShown != m_doc->pageCount();
    for (int i = 0; !namesDiffer && i < m_pages->count(); ++i) {
        namesDiffer = m_pages->item(i)->text() != m_doc->pageName(i);
    }
    if (namesDiffer) {
        reloadPages();
    }
    m_undo->setEnabled(m_doc->canUndo());
    m_redo->setEnabled(m_doc->canRedo());
    m_save->setEnabled(open);
    m_saveAs->setEnabled(open);
    for (QAction *a : std::as_const(m_projectActions)) {
        a->setEnabled(open);
    }
    for (QAction *a : std::as_const(m_operatorActions)) {
        a->setEnabled(open && m_canvas->selected() != 0);
    }
    if (m_message->isVisible() && m_messageState != journalState()) {
        m_message->animatedHide(); // the project moved on (a step, an undo): what was said is about an earlier state
    }
    const QString name = !m_url.isEmpty() ? m_url.fileName() : open ? m_shownName : QString();
    setCaption(name, modified());
    showMarks();
    showFonts();
    if (open) {
        const swz_doc_info_t info = m_doc->info();
        m_facts->setText(i18nc("@info:status the open project: file format version, pages, operators", "werkkzeug3 project, version %1: %2 pages, %3 operators", QString::number(info.version), QLocale().toString(info.pages),
                               QLocale().toString(info.ops)));
    } else {
        m_facts->setText(i18nc("@info:status", "The operators are Farbrausch's."));
    }
}

void MainWindow::fileOpen()
{
    const QUrl url = QFileDialog::getOpenFileUrl(this, i18nc("@title:window", "Open a werkkzeug3 Project"), m_url.isEmpty() ? QUrl() : m_url.adjusted(QUrl::RemoveFilename),
                                                 i18nc("file dialog filter", "werkkzeug3 projects (*.k);;All files (*)"));
    if (!url.isEmpty()) {
        openUrl(url);
    }
}

bool MainWindow::openUrl(const QUrl &url)
{
    if (modified() && !queryClose()) {
        return false;
    }
    KIO::StoredTransferJob *job = KIO::storedGet(url, KIO::NoReload, KIO::HideProgressInfo);
    if (!job->exec()) {
        KMessageBox::error(this, i18nc("@info %1 file name, %2 the system's reason", "“%1” could not be read: %2", url.toDisplayString(QUrl::PreferLocalFile), job->errorString()));
        return false;
    }
    QString refusal;
    if (!load(job->data(), url, QString(), &refusal)) {
        // the file is not a project this program reads: the core's own sentence says why, and nothing else changes
        KMessageBox::error(this, i18nc("@info %1 file name, %2 the reason, a sentence", "“%1” was not opened: %2.", url.toDisplayString(QUrl::PreferLocalFile), refusal));
        return false;
    }
    m_recent->addUrl(url);
    m_recent->saveEntries(KSharedConfig::openConfig()->group(QStringLiteral("Recent Files")));
    return true;
}

/// Puts a project into the window: read from `url`, or with an empty url one that has no file yet.
bool MainWindow::load(const QByteArray &bytes, const QUrl &url, const QString &shownName, QString *refusal)
{
    if (bytes.isNull() ? !m_doc->openNew(refusal) : !m_doc->open(bytes, refusal)) {
        return false;
    }
    m_url = url;
    m_openedUrl = url;
    m_shownName = shownName;
    m_overwriteAllowed = false;
    m_savedSteps = 0;
    m_doc->recordsSaved();
    m_message->hide();
    m_hub->setProjectName(url.isEmpty() ? shownName : url.fileName());
    m_preview->setPinned(false); // a pin is to an operator of the project that was open
    reloadPages();
    m_canvas->select(0);
    m_canvas->setPage(0);
    projectChanged();
    return true;
}

bool MainWindow::newProject()
{
    if (modified() && !queryClose()) {
        return false;
    }
    QString refusal;
    if (!load(QByteArray(), QUrl(), i18nc("@title the name shown for a project that has no file yet", "Untitled"), &refusal)) {
        KMessageBox::error(this, i18nc("@info %1 the reason, a sentence", "A new project could not be started: %1.", refusal));
        return false;
    }
    return true;
}

QIcon MainWindow::programIcon()
{
    if (QIcon::hasThemeIcon(QStringLiteral("stereowerkkzeug"))) {
        return QIcon::fromTheme(QStringLiteral("stereowerkkzeug"));
    }
    // drawn here from the SVG inside the program, so that it needs no plugin of the desktop's
    QIcon icon;
    QSvgRenderer svg(QStringLiteral(":/stereowerkkzeug/stereowerkkzeug.svg"));
    if (svg.isValid()) {
        for (int size : {16, 22, 32, 48, 64, 128, 256}) {
            QPixmap pixmap(size, size);
            pixmap.fill(Qt::transparent);
            QPainter painter(&pixmap);
            svg.render(&painter);
            painter.end();
            icon.addPixmap(pixmap);
        }
    }
    return icon;
}

QStringList MainWindow::exampleNames()
{
    return {QStringLiteral("noise-surface"), QStringLiteral("brick-wall"), QStringLiteral("metal-plate")};
}

QString MainWindow::exampleTitle(const QString &name)
{
    if (name == QLatin1String("noise-surface")) {
        return i18nc("@action:inmenu a small starting project", "A Noise Surface");
    }
    if (name == QLatin1String("brick-wall")) {
        return i18nc("@action:inmenu a small starting project", "A Brick Wall");
    }
    return i18nc("@action:inmenu a small starting project", "A Metal Plate");
}

bool MainWindow::newFromExample(const QString &name)
{
    if (modified() && !queryClose()) {
        return false;
    }
    QFile f(QStringLiteral(":/stereowerkkzeug/examples/%1.k").arg(name));
    QString refusal;
    if (!f.open(QIODevice::ReadOnly)) {
        KMessageBox::error(this, i18nc("@info %1 an example's name", "The example “%1” is not inside this program, so it cannot be opened. Install the package again.", exampleTitle(name)));
        return false;
    }
    // the example opens as a project of the person's own, without a file: saving asks for a name
    if (!load(f.readAll(), QUrl(), exampleTitle(name), &refusal)) {
        KMessageBox::error(this, i18nc("@info %1 an example's name, %2 the reason, a sentence", "The example “%1” was not opened: %2.", exampleTitle(name), refusal));
        return false;
    }
    // the page with the operators, and the finished texture selected
    for (int page = 0; page < m_doc->pageCount(); ++page) {
        const QList<OpView> ops = m_doc->pageOps(page);
        for (const OpView &op : ops) {
            if (!op.name.isEmpty()) {
                m_canvas->select(op.id);
            }
        }
    }
    return true;
}

void MainWindow::showMarks()
{
    // what a partner did or suggests, on the operators themselves; the person's own steps are not marked
    const int step = m_doc->isOpen() ? m_doc->comparedStep() : -1;
    const QList<StepView> journal = m_doc->journal();
    if (step >= 0 && step < journal.size() && journal[step].partner) {
        m_canvas->setMarks(m_doc->stepOps(step), journal[step].author, journal[step].label, journal[step].waiting);
    } else {
        m_canvas->setMarks({}, QString(), QString(), false);
    }
}

void MainWindow::canvasMenu(const QPoint &pos)
{
    QMenu menu(this);
    KActionCollection *ac = actionCollection();
    for (const char *name : {"op_add", "op_rename", "op_bypass", "op_hide", "op_delete"}) {
        menu.addAction(ac->action(QLatin1String(name)));
    }
    menu.addSeparator();
    menu.addAction(m_preview->pinAction());
    menu.exec(m_canvas->mapToGlobal(pos));
}

void MainWindow::renameOperator()
{
    OpView op;
    if (m_canvas->selected() == 0 || !m_doc->op(m_canvas->selected(), &op)) {
        return;
    }
    bool ok = false;
    const QString name = QInputDialog::getText(this, i18nc("@title:window", "Name the Operator"),
                                               i18nc("@label:textbox %1 an operator class", "A named operator is a texture others can link to. Name of this %1 (empty takes the name away):", op.className), QLineEdit::Normal, op.name, &ok);
    if (ok) {
        m_canvas->renameSelected(name);
    }
}

void MainWindow::addPage()
{
    bool ok = false;
    const QString name = QInputDialog::getText(this, i18nc("@title:window", "Add a Page"), i18nc("@label:textbox", "Name of the new page:"), QLineEdit::Normal, QString(), &ok);
    if (!ok) {
        return;
    }
    QByteArray bytes;
    QString refusal;
    if (!Document::projectText(name, &bytes, &refusal)) {
        say(refusal, true);
        return;
    }
    quint32 index = 0;
    if (m_doc->change(i18nc("a step in the journal: a page's name", "Add the page “%1”", name), [&index, bytes](swz_doc *d) {
            return swz_add_page(d, bytes.constData(), uint32_t(bytes.size()), &index) == 0;
        })) {
        m_canvas->setPage(int(index));
    }
}

void MainWindow::renamePage()
{
    const int page = m_canvas->page();
    bool ok = false;
    const QString name = QInputDialog::getText(this, i18nc("@title:window", "Name the Page"), i18nc("@label:textbox", "Name of the page:"), QLineEdit::Normal, m_doc->pageName(page), &ok);
    if (!ok) {
        return;
    }
    QByteArray bytes;
    QString refusal;
    if (!Document::projectText(name, &bytes, &refusal)) {
        say(refusal, true);
        return;
    }
    m_doc->change(i18nc("a step in the journal: a page's old and new name", "Name the page “%1” “%2”", m_doc->pageName(page), name), [page, bytes](swz_doc *d) {
        return swz_rename_page(d, quint32(page), bytes.constData(), uint32_t(bytes.size())) == 0;
    });
}

void MainWindow::removePage()
{
    const int page = m_canvas->page();
    const QString name = m_doc->pageName(page);
    const int ops = int(m_doc->pageOps(page).size());
    if (m_doc->change(i18nc("a step in the journal: a page's name", "Remove the page “%1”", name), [page](swz_doc *d) {
            return swz_remove_page(d, quint32(page)) == 0;
        })) {
        m_canvas->setPage(qMin(page, m_doc->pageCount() - 1));
        say(i18ncp("@info %2 a page's name", "The page “%2” was removed with its %1 operator. Undo brings both back.", "The page “%2” was removed with its %1 operators. Undo brings them back.", ops, name), false);
    }
}

bool MainWindow::writeTo(const QUrl &url)
{
    QByteArray bytes;
    QString refusal;
    if (!m_doc->write(&bytes, &refusal)) {
        KMessageBox::error(this, i18nc("@info %1 the reason, a sentence", "The project was not saved: %1.", refusal));
        return false;
    }
    KIO::StoredTransferJob *job = KIO::storedPut(bytes, url, -1, KIO::Overwrite | KIO::HideProgressInfo);
    if (!job->exec()) {
        KMessageBox::error(this, i18nc("@info %1 file name, %2 the system's reason", "“%1” could not be written: %2", url.toDisplayString(QUrl::PreferLocalFile), job->errorString()));
        return false;
    }
    m_url = url;
    m_shownName.clear();
    m_savedSteps = m_doc->appliedSteps();
    m_doc->recordsSaved();
    m_recent->addUrl(url);
    m_recent->saveEntries(KSharedConfig::openConfig()->group(QStringLiteral("Recent Files")));
    m_hub->setProjectName(url.fileName());
    projectChanged();
    return true;
}

bool MainWindow::fileSave()
{
    if (!m_doc->isOpen()) {
        return false;
    }
    if (m_url.isEmpty()) {
        return fileSaveAs();
    }
    if (!m_openedUrl.isEmpty() && m_url == m_openedUrl && !m_overwriteAllowed) {
        // the file the person opened is never written over without the person's word
        const auto answer = KMessageBox::warningTwoActionsCancel(
            this,
            i18nc("@info %1 file name", "“%1” is the file you opened. Write the changed project over it? The file as it was is then gone.", m_url.fileName()),
            i18nc("@title:window", "Write Over the Opened File?"),
            KGuiItem(i18nc("@action:button", "Write Over It"), QStringLiteral("document-save")),
            KStandardGuiItem::saveAs());
        if (answer == KMessageBox::SecondaryAction) {
            return fileSaveAs();
        }
        if (answer != KMessageBox::PrimaryAction) {
            return false;
        }
        m_overwriteAllowed = true;
    }
    return writeTo(m_url);
}

bool MainWindow::fileSaveAs()
{
    if (!m_doc->isOpen()) {
        return false;
    }
    const QUrl url = QFileDialog::getSaveFileUrl(this, i18nc("@title:window", "Save the Project As"), m_url, i18nc("file dialog filter", "werkkzeug3 projects (*.k);;All files (*)"));
    if (url.isEmpty()) {
        return false;
    }
    if (!m_openedUrl.isEmpty() && url == m_openedUrl) {
        m_overwriteAllowed = true; // the person named the opened file in the dialog, which asked before replacing it
    }
    return writeTo(url);
}

bool MainWindow::queryClose()
{
    if (!modified()) {
        return true;
    }
    const auto answer = KMessageBox::warningTwoActionsCancel(this, i18nc("@info", "The project has changes that are not saved. Save them?"), i18nc("@title:window", "Unsaved Changes"), KStandardGuiItem::save(),
                                                             KStandardGuiItem::discard());
    if (answer == KMessageBox::PrimaryAction) {
        return fileSave();
    }
    return answer == KMessageBox::SecondaryAction;
}
