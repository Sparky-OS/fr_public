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

protected:
    bool queryClose() override;

private:
    void setupActions();
    void projectChanged();
    void reloadPages();
    void say(const QString &sentence, bool isRefusal);
    void applyLimits();
    QString journalState() const;
    bool load(const QByteArray &bytes, const QUrl &url, const QString &shownName, QString *refusal);
    void showMarks();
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
