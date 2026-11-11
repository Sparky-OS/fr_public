// Stereo Werkkzeug, the KDE editor: one page of the project, its operators stacked as werkkzeug3 stacks them.
// An operator takes the ones in the row right above it that overlap it sideways.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"

#include <QWidget>

class PageCanvas : public QWidget
{
    Q_OBJECT
public:
    explicit PageCanvas(Document *doc, QWidget *parent = nullptr);

    void setPage(int page);
    int page() const { return m_page; }
    quint32 selected() const { return m_selected; }
    /// Selects the operator; with reveal the page it is on is shown too. 0 selects nothing.
    void select(quint32 id);
    /// Where the operator is drawn, for tests and for scrolling to it.
    QRect opRect(quint32 id) const;
    int opCount() const { return int(m_ops.size()); }

    QSize sizeHint() const override;

Q_SIGNALS:
    void selectionChanged(quint32 id);
    void pageShown(int page);

protected:
    void paintEvent(QPaintEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void keyPressEvent(QKeyEvent *event) override;
    void changeEvent(QEvent *event) override;

private:
    void reload();
    QRect cellRect(const OpView &op) const;
    void metrics();

    Document *m_doc;
    int m_page = 0;
    quint32 m_selected = 0;
    QList<OpView> m_ops;
    QList<quint32> m_inputs; // the selected operator's inputs
    int m_cellW = 28, m_cellH = 22;
    int m_minX = 0, m_minY = 0, m_maxX = 0, m_maxY = 0;
};
