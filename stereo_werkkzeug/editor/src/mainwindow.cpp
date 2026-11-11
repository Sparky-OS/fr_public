// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "mainwindow.h"
#include "core.h"
#include "document.h"
#include "journalview.h"
#include "pagecanvas.h"
#include "parampanel.h"
#include "partnershub.h"
#include "preview.h"
#include "settingsdialog.h"

#include <KActionCollection>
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
#include <QFileDialog>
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
    auto *centre = new QWidget(this);
    auto *layout = new QVBoxLayout(centre);
    layout->setContentsMargins(0, 0, 0, 0);
    m_message = new KMessageWidget(centre);
    m_message->setObjectName(QStringLiteral("windowMessage"));
    m_message->setWordWrap(true);
    m_message->hide();
    layout->addWidget(m_message);
    m_canvas = new PageCanvas(m_doc, centre);
    m_canvas->setObjectName(QStringLiteral("pageCanvas"));
    m_scroll = new QScrollArea(centre);
    m_scroll->setWidget(m_canvas);
    m_scroll->setFrameShape(QFrame::NoFrame);
    layout->addWidget(m_scroll, 1);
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
    m_preview = new Preview(m_doc, this);
    QDockWidget *previewDock = dock(QStringLiteral("preview"), i18nc("@title:window the picture of the selected operator", "Preview"), m_preview, Qt::RightDockWidgetArea);
    m_panel = new ParamPanel(m_doc, this);
    QDockWidget *parametersDock = dock(QStringLiteral("parameters"), i18nc("@title:window the selected operator's parameters", "Parameters"), m_panel, Qt::RightDockWidgetArea);
    m_journal = new JournalView(m_doc, this);
    QDockWidget *journalDock = dock(QStringLiteral("journal"), i18nc("@title:window every change with its author", "Journal"), m_journal, Qt::BottomDockWidgetArea);
    m_hub = new PartnersHub(m_doc, this);
    QDockWidget *partnersDock = dock(QStringLiteral("partners"), i18nc("@title:window what AI partners do in this project", "AI Partners"), m_hub->panel(), Qt::BottomDockWidgetArea);
    splitDockWidget(journalDock, partnersDock, Qt::Horizontal);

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
    });
    connect(m_canvas, &PageCanvas::selectionChanged, this, [this](quint32 id) {
        m_panel->setOperator(id);
        m_preview->setOperator(id);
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
    });
    connect(m_hub, &PartnersHub::applied, this, [this](quint32 id, const QString &partner, const QString &label) {
        if (id != 0) {
            m_canvas->select(id); // "apply and show": the window goes to what the partner changed
        }
        say(i18nc("@info %1 is a partner's name, %2 what the step does", "%1 changed the project: %2. Undo takes it back.", partner, label), false);
    });

    setupActions();
    // the first sizes; the person's own arrangement is kept and restored from then on
    resizeDocks({pagesDock, previewDock}, {190, 340}, Qt::Horizontal);
    resizeDocks({previewDock, parametersDock, journalDock}, {330, 260, 150}, Qt::Vertical);
    setupGUI(QSize(1200, 760), Default, QStringLiteral(":/kxmlgui5/stereowerkkzeug/stereowerkkzeugui.rc"));
    applyLimits();
    m_hub->listen();
    projectChanged();
}

MainWindow::~MainWindow() = default;

void MainWindow::setupActions()
{
    KActionCollection *ac = actionCollection();
    KStandardAction::open(this, &MainWindow::fileOpen, ac);
    m_recent = KStandardAction::openRecent(this, &MainWindow::openUrl, ac);
    m_recent->loadEntries(KSharedConfig::openConfig()->group(QStringLiteral("Recent Files")));
    m_save = KStandardAction::save(this, &MainWindow::fileSave, ac);
    m_saveAs = KStandardAction::saveAs(this, &MainWindow::fileSaveAs, ac);
    m_undo = KStandardAction::undo(m_doc, &Document::undo, ac);
    m_redo = KStandardAction::redo(m_doc, &Document::redo, ac);
    KStandardAction::quit(this, &QWidget::close, ac);
    KStandardAction::preferences(this, &MainWindow::configure, ac);

    m_textHandsOn = new KToggleAction(i18nc("@option:check", "Draw Past Text Operators"), this);
    m_textHandsOn->setToolTip(i18nc("@info:tooltip", "The Text operator comes with a later version. Unmarked, a texture that has one is not drawn, and that is said. Marked, a Text operator hands its input on undrawn, and the preview says how many did."));
    m_textHandsOn->setChecked(KSharedConfig::openConfig()->group(QStringLiteral("Drawing")).readEntry("TextHandsOn", false));
    ac->addAction(QStringLiteral("view_text_hands_on"), m_textHandsOn);
    connect(m_textHandsOn, &KToggleAction::toggled, this, [this](bool on) {
        KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Drawing"));
        group.writeEntry("TextHandsOn", on);
        group.sync();
        m_preview->setTextHandsOn(on);
    });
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
}

void MainWindow::applyLimits()
{
    m_preview->setLimits(SettingsDialog::memoryMb(), SettingsDialog::seconds());
    m_hub->setLimits(SettingsDialog::memoryMb(), SettingsDialog::seconds());
}

void MainWindow::configure()
{
    auto *dialog = new SettingsDialog(m_hub, this);
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    connect(dialog, &SettingsDialog::limitsChanged, this, &MainWindow::applyLimits);
    dialog->open();
}

void MainWindow::say(const QString &sentence, bool isRefusal)
{
    m_message->setMessageType(isRefusal ? KMessageWidget::Error : KMessageWidget::Information);
    m_message->setText(sentence);
    m_message->animatedShow();
}

bool MainWindow::modified() const
{
    return m_doc->isOpen() && m_doc->appliedSteps() != m_savedSteps;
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
    const QString name = m_url.isEmpty() ? QString() : m_url.fileName();
    setCaption(name, modified());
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
    if (!m_doc->open(job->data(), &refusal)) {
        // the file is not a project this program reads: the core's own sentence says why, and nothing else changes
        KMessageBox::error(this, i18nc("@info %1 file name, %2 the reason, a sentence", "“%1” was not opened: %2.", url.toDisplayString(QUrl::PreferLocalFile), refusal));
        return false;
    }
    m_url = url;
    m_openedUrl = url;
    m_overwriteAllowed = false;
    m_savedSteps = 0;
    m_message->hide();
    m_recent->addUrl(url);
    m_recent->saveEntries(KSharedConfig::openConfig()->group(QStringLiteral("Recent Files")));
    m_hub->setProjectName(url.fileName());
    reloadPages();
    m_canvas->select(0);
    m_canvas->setPage(0);
    projectChanged();
    return true;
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
    m_savedSteps = m_doc->appliedSteps();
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
    if (m_url == m_openedUrl && !m_overwriteAllowed) {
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
    if (url == m_openedUrl) {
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
