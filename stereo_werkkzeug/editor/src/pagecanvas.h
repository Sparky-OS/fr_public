// Stereo Werkkzeug, the KDE editor: one page of the project, its operators stacked as werkkzeug3 stacks them.
// An operator takes the ones in the row right above it that overlap it sideways. The person builds here:
// operators are dropped onto the grid, moved, widened across the operators they should take, bypassed,
// hidden, named and removed. While something is dragged the page shows what the core's connection rules
// would make of the place; a place the rules refuse is said and never replaced by another.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"

#include <QHash>
#include <QWidget>

class PageCanvas : public QWidget
{
    Q_OBJECT
public:
    explicit PageCanvas(Document *doc, QWidget *parent = nullptr);

    /// What a drag carries from the operator list: the class's werkkzeug3 id as decimal text.
    static QString classMimeType() { return QStringLiteral("application/x-stereowerkkzeug-class"); }

    void setPage(int page);
    int page() const { return m_page; }
    quint32 selected() const { return m_selected; }
    /// Selects the operator and shows the page it is on. 0 selects nothing.
    void select(quint32 id);
    /// Where the operator is drawn, for tests and for scrolling to it.
    QRect opRect(quint32 id) const;
    int opCount() const { return int(m_ops.size()); }

    /// The grid: where a place is drawn, and the cell under a point.
    QRect placeRect(int x, int y, int width) const;
    QPoint cellAt(const QPoint &pos) const;
    /// The cell a new operator goes to when it is added from the list without dragging; (-1, -1) when none is set.
    QPoint cursorCell() const { return m_cursor; }
    void setCursorCell(const QPoint &cell);
    /// Where the page's operators are, to scroll to them; empty for an empty page.
    QRect contentRect() const;

    /// Adds an operator of that class at a place. A place the rules refuse is said, and nothing is added.
    bool addOperator(quint32 classId, int x, int y, int width);
    /// Adds it where the cursor is; without a cursor, right under the selected operator, as wide as it.
    bool addAtCursor(quint32 classId);
    bool removeSelected();
    bool toggleBypass();
    bool toggleHide();
    bool renameSelected(const QString &name);
    /// Moves or widens the selected operator; a refused place is said.
    bool placeSelected(int x, int y, int width);

    /// What a step did, shown on the operators it touched (SWZ_TOUCH_*), with whose step it is.
    void setMarks(const QList<Touched> &marks, const QString &who, const QString &label, bool waiting);
    QList<Touched> marks() const { return m_marks; }

    /// While something is dragged: 0 nothing, 1 a place the rules take, 2 a place they take but would not
    /// draw from, 3 a place they refuse; and the sentence the page shows for it.
    int dragState() const { return m_dragState; }
    QString dragSentence() const { return m_dragSentence; }

    QSize sizeHint() const override;

Q_SIGNALS:
    void selectionChanged(quint32 id);
    void pageShown(int page);
    /// Something to tell the person that is not a refusal.
    void said(const QString &sentence);
    /// What the place under the drag would be; empty when the drag ended.
    void dragSaid(const QString &sentence);
    /// The person pressed the key that adds an operator: the list's search line should have the keyboard.
    void addAsked();
    /// A part of the page that should be in view.
    void wantVisible(const QRect &rect);

protected:
    void paintEvent(QPaintEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void keyPressEvent(QKeyEvent *event) override;
    void changeEvent(QEvent *event) override;
    bool event(QEvent *event) override;
    void dragEnterEvent(QDragEnterEvent *event) override;
    void dragMoveEvent(QDragMoveEvent *event) override;
    void dragLeaveEvent(QDragLeaveEvent *event) override;
    void dropEvent(QDropEvent *event) override;

private:
    void reload();
    QRect cellRect(const OpView &op) const;
    const OpView *opAt(const QPoint &pos) const;
    const OpView *opById(quint32 id) const;
    void metrics();
    void tryGhost(quint32 id, quint32 classId, int x, int y, int width);
    void endDrag();
    void sayAfter(quint32 id, const QString &done);

    Document *m_doc;
    int m_page = 0;
    quint32 m_selected = 0;
    QList<OpView> m_ops;
    QList<quint32> m_inputs; // the selected operator's inputs
    int m_cellW = 28, m_cellH = 22, m_margin = 12;
    QPoint m_cursor{-1, -1};

    // a drag: an operator of the page moved or widened, or a class from the list
    QPoint m_press;
    quint32 m_pressOp = 0;
    bool m_resizing = false;
    bool m_dragging = false;
    quint32 m_ghostClass = 0; // a class from the list
    QRect m_ghostCells;       // x, y, width, 1 in cells; empty when there is no ghost
    PlaceTrial m_trial;
    int m_dragState = 0;
    QString m_dragSentence;

    QList<Touched> m_marks;
    QString m_marksWho, m_marksLabel;
    bool m_marksWaiting = false;
};
