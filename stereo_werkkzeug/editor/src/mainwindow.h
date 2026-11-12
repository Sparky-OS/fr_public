// Stereo Werkkzeug, the KDE editor: the window.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <KXmlGuiWindow>
#include <QIcon>
#include <QUrl>

class Document;
class PageCanvas;
class ParamPanel;
class Preview;
class JournalView;
class PartnersHub;
class OpPalette;
class CompareView;
class StereoPanel;
class FitTool;
class GlyphBrowser;
class KSelectAction;
class QDockWidget;
class KMessageWidget;
class KRecentFilesAction;
class KToggleAction;
class QListWidget;
class QLabel;
class QAction;
class QScrollArea;

class MainWindow : public KXmlGuiWindow
{
    Q_OBJECT
public:
    explicit MainWindow(QWidget *parent = nullptr);
    ~MainWindow() override;

    /// Opens a werkkzeug3 project. A file that is refused is said, and the project that was open stays.
    bool openUrl(const QUrl &url);
    /// An empty project, as werkkzeug3 itself saves one. It has no file until the person saves it.
    bool newProject();
    /// One of the small starting projects that travel inside the program: "noise-surface", "brick-wall",
    /// "metal-plate". It opens as a project without a file; the example itself is never written.
    bool newFromExample(const QString &name);
    /// The program's own icon: the desktop theme's when the package is installed, else the copy inside the program.
    static QIcon programIcon();
    static QStringList exampleNames();
    static QString exampleTitle(const QString &name);
    /// Writes the project to `url`. The file that was opened is written over only by the person's word
    /// (askedByPerson: the person named this file in the save dialog or confirmed writing over it).
    bool writeTo(const QUrl &url);

    Document *document() const { return m_doc; }
    PageCanvas *canvas() const { return m_canvas; }
    ParamPanel *panel() const { return m_panel; }
    Preview *preview() const { return m_preview; }
    PartnersHub *partners() const { return m_hub; }
    OpPalette *palette() const { return m_palette; }
    CompareView *compare() const { return m_compare; }
    QDockWidget *compareDock() const { return m_compareDock; }
    QScrollArea *canvasScroll() const { return m_scroll; }
    KMessageWidget *messageWidget() const { return m_message; }
    QListWidget *pageList() const { return m_pages; }
    StereoPanel *stereoPanel() const { return m_stereo; }
    FitTool *fitTool() const { return m_fit; }
    QDockWidget *fitDock() const { return m_fitDock; }
    GlyphBrowser *glyphBrowser() const { return m_glyphs; }
    QDockWidget *glyphDock() const { return m_glyphDock; }
    /// What the window says about a font the project names and this machine does not have (or has in another
    /// version), with the person's choices as its buttons.
    KMessageWidget *fontMessage() const { return m_fontMessage; }
    QAction *chooseFontAction() const { return m_chooseFont; }
    QAction *lookForFontsAction() const { return m_lookForFonts; }
    QAction *drawWithoutTextAction() const { return m_drawWithoutText; }
    QAction *takeFontAction() const { return m_takeFont; }
    KToggleAction *textHandsOnAction() const { return m_textHandsOn; }
    /// The person's "Choose Another Font": every Text of the project that names `from` names `to`.
    bool chooseFont(const QString &from, const QString &to);
    /// Lays the glyph on a page of its own as a seed named `name`; an empty name gives one from the glyph.
    bool placeSeed(quint32 fontIndex, quint32 character, const QString &glyphName, const QString &name = QString());
    QDockWidget *previewDock() const { return m_previewDock; }
    QScrollArea *stereoScroll() const { return m_stereoScroll; }
    /// The three 3D options, and nothing else: show in 3D, the render resolution per eye, Display Settings.
    KToggleAction *show3DAction() const { return m_show3D; }
    KSelectAction *resolutionAction() const { return m_resolution; }
    QAction *displaySettingsAction() const { return m_displaySettings; }
    /// The size at which procedures without a size of their own are drawn (View menu).
    KSelectAction *canvasAction() const { return m_canvasAction; }
    KSelectAction *shownOnAction() const { return m_shownOn; }
    KSelectAction *depthAction() const { return m_depthAction; }
    static QList<int> canvasSizes();
    /// Writes the two eyes the preview shows as a stereo PNG (sTER) to a new file and reads it back. False with
    /// the reason in `said`.
    bool exportStereoTo(const QString &path, QString *said);
    /// The widest eye for each entry of the resolution's list; 0 is the picture's own size.
    static QList<int> eyeWidths();
    QUrl url() const { return m_url; }
    bool modified() const;

public Q_SLOTS:
    void fileOpen();
    bool fileSave();
    bool fileSaveAs();
    void configure();
    void renameOperator();
    void addPage();
    void renamePage();
    void removePage();
    void exportStereo();
    void choosePhotograph();
    void chooseFitPicture();
    void openDisplaySettings();
    void lookForFonts();
    void chooseAnotherFont();

protected:
    bool queryClose() override;

private:
    void setupActions();
    void setupStereo();
    void projectChanged();
    void reloadPages();
    void say(const QString &sentence, bool isRefusal);
    void applyLimits();
    QString journalState() const;
    bool load(const QByteArray &bytes, const QUrl &url, const QString &shownName, QString *refusal);
    void showMarks();
    void showFonts();
    void canvasMenu(const QPoint &pos);

    Document *m_doc;
    PageCanvas *m_canvas;
    QScrollArea *m_scroll;
    ParamPanel *m_panel;
    Preview *m_preview;
    JournalView *m_journal;
    PartnersHub *m_hub;
    OpPalette *m_palette;
    CompareView *m_compare;
    QDockWidget *m_compareDock = nullptr;
    StereoPanel *m_stereo = nullptr;
    FitTool *m_fit = nullptr;
    QDockWidget *m_fitDock = nullptr;
    GlyphBrowser *m_glyphs = nullptr;
    QDockWidget *m_glyphDock = nullptr;
    KMessageWidget *m_fontMessage = nullptr;
    QAction *m_chooseFont = nullptr;
    QAction *m_lookForFonts = nullptr;
    QAction *m_drawWithoutText = nullptr;
    QAction *m_takeFont = nullptr;
    QString m_fontAsked; // the font the font message is about
    QString m_fontState; // what the font message says now, so that it is said once
    QDockWidget *m_previewDock = nullptr;
    QScrollArea *m_stereoScroll = nullptr;
    KToggleAction *m_show3D = nullptr;
    KSelectAction *m_resolution = nullptr;
    KSelectAction *m_canvasAction = nullptr;
    KSelectAction *m_shownOn = nullptr;
    KSelectAction *m_depthAction = nullptr;
    QAction *m_displaySettings = nullptr;
    QAction *m_exportStereo = nullptr;
    QString m_shownName; // what the title says for a project without a file
    QString m_messageState; // the journal's state when the window's message was said
    KMessageWidget *m_message;
    QListWidget *m_pages;
    QLabel *m_facts;
    KRecentFilesAction *m_recent = nullptr;
    KToggleAction *m_textHandsOn = nullptr;
    KToggleAction *m_showAlpha = nullptr;
    QAction *m_undo = nullptr;
    QAction *m_redo = nullptr;
    QAction *m_save = nullptr;
    QAction *m_saveAs = nullptr;
    QList<QAction *> m_operatorActions; // need a selected operator
    QList<QAction *> m_projectActions;  // need an open project
    QUrl m_url;       // where a plain Save writes
    QUrl m_openedUrl; // the file the project was read from
    bool m_overwriteAllowed = false;
    quint32 m_savedSteps = 0;
    int m_pageCountShown = -1;
};
