// Stereo Werkkzeug, the KDE editor: a second preview, for the two sides of one step. It shows one operator's
// picture before and after the step the journal is at: a partner's suggestion that waits (as the project is,
// and as it would be when taken), or the last applied step (as it was, and as it is). The person takes, drops
// or undoes from here.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"
#include "drawing.h"

#include <QTimer>
#include <QWidget>

class QLabel;
class QPushButton;
class PictureView;
class Preview;

class CompareView : public QWidget
{
    Q_OBJECT
public:
    /// `watched` is the window's preview: when it is pinned, its operator is the one compared. With
    /// `buttons` the person takes, drops or undoes here.
    CompareView(Document *doc, Preview *watched, bool buttons, QWidget *parent = nullptr);

    void setLimits(int memoryMb, double seconds);
    void setTextHandsOn(bool on);
    void setCanvas(int pixels);
    /// The step compared (its place in the journal) and the operator whose picture is shown; -1 and 0 when none.
    int step() const { return m_step; }
    quint32 operatorId() const { return m_id; }
    bool busy() const { return m_before.busy() || m_after.busy() || m_soon.isActive(); }
    QString beforeChecksum() const { return m_beforeSum; }
    QString afterChecksum() const { return m_afterSum; }
    QString headline() const;
    QPushButton *takeButton() const { return m_take; }
    QPushButton *dropButton() const { return m_drop; }
    QPushButton *undoButton() const { return m_undo; }
    PictureView *beforeView() const { return m_beforeView; }
    PictureView *afterView() const { return m_afterView; }

Q_SIGNALS:
    void takeAsked();
    void dropAsked();
    void undoAsked();
    void settled();

private:
    void refresh();
    void side(bool before, const Drawn &d);
    void verdict();

    Document *m_doc;
    Preview *m_watched;
    QTimer m_soon;
    Drawing m_before, m_after;
    int m_memoryMb = 256;
    double m_seconds = 30;
    bool m_textHandsOn = false;
    int m_canvas = 512;
    int m_step = -1;
    quint32 m_id = 0;
    QString m_beforeSum, m_afterSum;
    bool m_beforeDone = true, m_afterDone = true;
    QLabel *m_head;
    QLabel *m_beforeFacts;
    QLabel *m_afterFacts;
    QLabel *m_verdict;
    PictureView *m_beforeView;
    PictureView *m_afterView;
    QPushButton *m_take = nullptr;
    QPushButton *m_drop = nullptr;
    QPushButton *m_undo = nullptr;
};
