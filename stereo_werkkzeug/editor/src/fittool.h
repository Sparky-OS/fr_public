// Stereo Werkkzeug, the KDE editor: the fitter as a tool in the window. The person chooses a picture (or the
// project's stereo photograph, whose two eyes are fitted one after the other, each the regular way), starts the
// fit, sees what the fitter reads and each step it keeps, and can stop it. What it found is laid on a page of its
// own as operators, one journalled step for each step the fitter kept, so that Undo walks back to a simpler
// procedure. The picture stands beside the procedure, whole and pixel for pixel.
// A partner starts the same tool through fit_picture: on the picture the person chose, never on a file it names.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include "document.h"
#include "drawing.h"
#include "fitoptions.h"
#include "fitrun.h"

#include <QJsonArray>

#include <QElapsedTimer>
#include <QImage>
#include <QTimer>
#include <QWidget>
#include <functional>

class QComboBox;
class QLabel;
class QListWidget;
class QPlainTextEdit;
class QProgressBar;
class QPushButton;
class QToolButton;
class PictureView;

class FitTool : public QWidget
{
    Q_OBJECT
public:
    explicit FitTool(Document *doc, QWidget *parent = nullptr);

    /// The person's picture, from a file. False with the reason in *said when it cannot be read.
    bool choosePicture(const QString &path, QString *said);
    QString chosenPath() const { return m_path; }
    /// The two eyes of the project's stereo photograph, as its reader gave them (null images when there is none).
    void setPhotograph(const QImage &left, const QImage &right);
    void setLimits(int memoryMb, double seconds);

    /// Starts the person's fit: of the chosen picture, or with `photograph` of the stereo photograph's two eyes.
    /// False with the reason in *said when it cannot start.
    bool startFit(bool photograph, QString *said);
    void stopFit();
    bool busy() const { return m_run.busy() || m_queue > 0; }

    /// What a partner's fit_picture gets back: the name and the fitter's answers (one, or two with the left
    /// eye's first), or the reason the fit process gave.
    using PartnerDone = std::function<void(bool ok, const QString &refusal, const QString &name, const QList<QByteArray> &scripts)>;
    /// The same fit started by a partner: nothing is placed here, the answers go to `done`.
    /// `ask` is what the partner asked of the fit, as the core checked it (swz-fit's arguments).
    void startForPartner(const QString &partner, bool photograph, const QString &name, const QStringList &ask, const PartnerDone &done);

    /// What the person asks of the next fit (how many procedures, a result laid underneath, the fitter's choices).
    FitOptions options() const { return m_options; }
    void setOptions(const FitOptions &options);

    // for a look from outside (the proofs)
    QPushButton *chooseButton() const { return m_choose; }
    QPushButton *photographButton() const { return m_usePhoto; }
    QPushButton *startButton() const { return m_start; }
    QPushButton *optionsButton() const { return m_optionsButton; }
    QLabel *optionsLabel() const { return m_optionsSaid; }
    /// What the last fit asked of the fitter (swz-fit's arguments).
    QStringList lastAsk() const { return m_ask; }
    QPushButton *stopButton() const { return m_stop; }
    QListWidget *stepList() const { return m_steps; }
    QPlainTextEdit *notes() const { return m_notes; }
    QString notesText() const;
    const QJsonArray &notesCatalogue() const { return m_notesCatalogue; }
    const QJsonObject &partnerRefusalCatalogue() const { return m_partnerRefusalCatalogue; }
    QLabel *stateLabel() const { return m_state; }
    PictureView *pictureView() const { return m_pictureView; }
    PictureView *procedureView() const { return m_procedureView; }
    QToolButton *wholeButton() const { return m_whole; }
    QToolButton *actualButton() const { return m_actual; }
    QComboBox *eyeBox() const { return m_eye; }
    /// The operators that stand for the last fit's procedures (one, or the left and the right eye's); 0 when none.
    quint32 placedFirst() const { return m_placed[0]; }
    quint32 placedSecond() const { return m_placed[1]; }
    /// Every page the last fit placed a procedure on, in the order placed.
    QStringList placedPages() const { return m_pages; }
    QString lastName() const { return m_name; }
    int noteCount() const { return m_noteCount; }
    double fitSeconds() const { return m_fitSeconds; }
    bool comparing() const { return m_drawing.busy() || m_soon.isActive(); }
    QString procedureChecksum() const { return m_procedureSum; }

Q_SIGNALS:
    void said(const QString &sentence, bool isRefusal);
    /// A fit's procedure now stands on a page: the window goes there.
    void placed(quint32 id);
    /// The fit ended (placed, refused or stopped).
    void settled();
    void chooseAsked();
    /// The person asks for the choices' dialog (the window opens it).
    void optionsAsked();

private:
    void begin(const QList<QImage> &pictures);
    void next();
    void runFinished(bool ok, const QString &refusal, const QString &partnerRefusal);
    void place();
    void refreshButtons();
    void showCompare();
    void drawProcedure();
    QString freeName(const QString &wish) const;
    void setState(const QString &text);
    void sayProgress();

    Document *m_doc;
    FitRun m_run;
    Drawing m_drawing;
    QTimer m_soon;
    QTimer m_tick;
    QElapsedTimer m_clock;
    QString m_path;
    QImage m_picture;           // the person's picture as read from its file
    QImage m_photoLeft, m_photoRight;
    QList<QImage> m_targets;    // what the fitter reads in this fit: one square, or the two eyes' squares
    QList<QList<FitStep>> m_found;          // for each picture of this start: every kept step of every procedure
    QList<QList<FitProcedure>> m_procedures; // for each picture: the procedures as found (one today; a fitter may give several)
    QList<QByteArray> m_final;
    int m_queue = 0;            // fits still to run in this start
    bool m_photograph = false;
    bool m_forPartner = false;
    QString m_partner;
    PartnerDone m_partnerDone;
    QString m_name, m_wish;
    quint32 m_placed[2] = {0, 0};
    QStringList m_pages;
    quint32 m_generation = 0;   // the project the placed operators belong to
    quint32 m_fitGeneration = 0; // the project the running fit was started for
    QList<QImage> m_shownTargets; // the squares of the last finished fit, for the comparison
    int m_noteCount = 0;
    QJsonArray m_notesCatalogue;
    QJsonObject m_partnerRefusalCatalogue;
    double m_fitSeconds = 0;
    int m_memoryMb = 256;
    double m_seconds = 30;
    QString m_procedureSum;

    FitOptions m_options;
    QStringList m_ask;          // what this fit asks of the fitter
    QPushButton *m_optionsButton;
    QLabel *m_optionsSaid;
    QLabel *m_pictureLabel;
    QPushButton *m_choose;
    QPushButton *m_usePhoto;
    QPushButton *m_start;
    QPushButton *m_stop;
    QLabel *m_state;
    QString m_glyphsSaid; // what a fit with glyph seeds has to say beside its state: the index being made, the seeds placed
    QProgressBar *m_bar;
    QListWidget *m_steps;
    QToolButton *m_showNotes;
    QPlainTextEdit *m_notes;
    QComboBox *m_eye;
    QToolButton *m_whole;
    QToolButton *m_actual;
    QLabel *m_compareSaid;
    PictureView *m_pictureView;
    PictureView *m_procedureView;
};
