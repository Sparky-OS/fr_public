// Stereo Werkkzeug, the KDE editor: one fit in a process of its own (swz-fit). The fitter reads a picture's pixels
// and finds a procedure for it; the window never runs it in its own thread, shows what it says while it reads,
// and can end it at any moment. This class knows only swz-fit's lines (note, step, procedure, done, refused): a
// later fitter that answers with several procedures for one picture needs no change here.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include <QByteArray>
#include <QHash>
#include <QImage>
#include <QJsonObject>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <memory>

class QProcess;
class QTemporaryDir;

/// One kept step of a procedure: the procedure so far, as the fitter's script.
struct FitStep {
    int procedure = 0;
    int index = 0;
    int operators = 0;
    int bytes = 0;
    QString label; // the fitter's own words for what the step added
    QByteArray script;
};

/// A procedure as found, and the window of the picture it draws, in parts of the picture (0, 0, 1: the whole).
struct FitProcedure {
    int index = 0;
    double x = 0, y = 0, side = 1;
    QByteArray script;
};

class FitRun : public QObject
{
    Q_OBJECT
public:
    explicit FitRun(QObject *parent = nullptr);
    ~FitRun() override;

    /// The square of the picture that the fitter reads: the largest centred square, at the largest power of two
    /// that fits it (2048 at most). `said` says what was done to the picture, when anything was. A null image with
    /// the reason in `said` when the picture is too small.
    static QImage readable(const QImage &picture, QString *said);

    /// Starts the fit of `square` (what readable() gave). A fit under way is ended first. `ask` is what is asked
    /// of the fit, as swz-fit's own arguments (how many procedures, a result laid underneath, the fitter's
    /// choices); empty for one procedure as the fitter starts.
    void start(const QImage &square, const QStringList &ask = {});
    void stop();
    bool busy() const { return m_process != nullptr; }
    /// Where the fit program is; empty when it was not found.
    static QString program();

    QList<FitStep> steps() const { return m_steps; }
    QList<FitProcedure> procedures() const { return m_procedures; }
    double seconds() const { return m_seconds; }
    const QJsonObject &refusalCatalogue() const { return m_refusalCatalogue; }

Q_SIGNALS:
    /// What the fitter says while it reads the picture, in its own words.
    void note(const QString &line, const QJsonObject &record);
    void step(const FitStep &step);
    /// A fit with glyph seeds: the glyphs' shapes of `fonts` fonts are being read first (once, minutes).
    void glyphIndexBeingMade(int fonts);
    /// A fit with glyph seeds ended: `placed` of the picture's `procedures` procedures carry seeds the fitter placed.
    void glyphSeedsPlaced(int placed, int procedures);
    /// The fit ended: with procedures, or with the reason for the window and for a partner.
    void finished(bool ok, const QString &refusal, const QString &partnerRefusal);

private:
    void read();
    void line(const QByteArray &line);
    void ended(int exitCode, bool crashed);
    void fail(const QString &refusal, const QString &partnerRefusal = {});

    QProcess *m_process = nullptr;
    std::unique_ptr<QTemporaryDir> m_dir;
    QByteArray m_pending;
    QList<FitStep> m_steps;
    QHash<int, QString> m_stepLabels;
    QList<FitProcedure> m_procedures;
    double m_seconds = 0;
    bool m_done = false;
    bool m_receivedRefusalRecord = false;
    QString m_refusedEnglish;
    QString m_refusedLocalized;
    QJsonObject m_refusalCatalogue;
};
