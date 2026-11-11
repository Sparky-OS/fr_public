// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "pagecanvas.h"
#include "core.h"

#include <KLocalizedString>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPainter>
#include <QToolTip>

PageCanvas::PageCanvas(Document *doc, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
{
    setFocusPolicy(Qt::StrongFocus);
    setBackgroundRole(QPalette::Base);
    setAutoFillBackground(true);
    setAccessibleName(i18nc("@info accessible name of the page view", "Operators of the page"));
    metrics();
    connect(doc, &Document::changed, this, &PageCanvas::reload);
}

void PageCanvas::metrics()
{
    const QFontMetrics fm(font());
    m_cellH = fm.height() + 8;
    m_cellW = qMax(24, fm.averageCharWidth() * 4);
}

void PageCanvas::changeEvent(QEvent *event)
{
    if (event->type() == QEvent::FontChange) {
        metrics();
        reload();
    }
    QWidget::changeEvent(event);
}

void PageCanvas::setPage(int page)
{
    if (page < 0 || page >= m_doc->pageCount()) {
        page = 0;
    }
    m_page = page;
    reload();
    Q_EMIT pageShown(m_page);
}

void PageCanvas::reload()
{
    if (m_page >= m_doc->pageCount()) {
        m_page = 0;
    }
    m_ops = m_doc->isOpen() ? m_doc->pageOps(m_page) : QList<OpView>();
    m_minX = m_minY = 0;
    m_maxX = m_maxY = 0;
    bool first = true;
    bool still_there = false;
    for (const OpView &op : std::as_const(m_ops)) {
        if (first) {
            m_minX = op.x;
            m_minY = op.y;
            m_maxX = op.x + op.width;
            m_maxY = op.y + 1;
            first = false;
        }
        m_minX = qMin(m_minX, op.x);
        m_minY = qMin(m_minY, op.y);
        m_maxX = qMax(m_maxX, op.x + op.width);
        m_maxY = qMax(m_maxY, op.y + 1);
        still_there = still_there || op.id == m_selected;
    }
    m_inputs = still_there ? m_doc->inputs(m_selected) : QList<quint32>();
    updateGeometry();
    resize(sizeHint());
    update();
    if (!still_there && m_selected != 0) {
        OpView elsewhere;
        if (!m_doc->op(m_selected, &elsewhere)) { // the operator is gone (an undo took it away)
            m_selected = 0;
            Q_EMIT selectionChanged(0);
        }
    }
}

QSize PageCanvas::sizeHint() const
{
    return QSize((m_maxX - m_minX + 2) * m_cellW, (m_maxY - m_minY + 2) * m_cellH).expandedTo(QSize(m_cellW * 16, m_cellH * 4));
}

QRect PageCanvas::cellRect(const OpView &op) const
{
    return QRect((op.x - m_minX + 1) * m_cellW, (op.y - m_minY + 1) * m_cellH, qMax(1, op.width) * m_cellW, m_cellH).adjusted(0, 0, -1, -1);
}

QRect PageCanvas::opRect(quint32 id) const
{
    for (const OpView &op : m_ops) {
        if (op.id == id) {
            return cellRect(op);
        }
    }
    return QRect();
}

void PageCanvas::select(quint32 id)
{
    if (id != 0) {
        OpView op;
        if (!m_doc->op(id, &op)) {
            id = 0;
        } else if (int(op.page) != m_page) {
            m_selected = id;
            setPage(int(op.page));
        }
    }
    m_selected = id;
    m_inputs = id ? m_doc->inputs(id) : QList<quint32>();
    update();
    Q_EMIT selectionChanged(m_selected);
}

void PageCanvas::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    const QPalette pal = palette();
    for (const OpView &op : std::as_const(m_ops)) {
        const QRect r = cellRect(op);
        // werkkzeug3 colours an operator by what it makes; here the hue follows the same number, in the
        // colours of the person's own scheme
        QColor fill = QColor::fromHsv(int(op.makes * 47u % 360u), 70, pal.color(QPalette::Base).lightness() > 128 ? 235 : 90);
        if (op.bypass || op.hide) {
            fill = pal.color(QPalette::AlternateBase);
        }
        const bool selected = op.id == m_selected;
        const bool feeds = m_inputs.contains(op.id);
        p.setPen(selected ? QPen(pal.color(QPalette::Highlight), 2) : QPen(pal.color(QPalette::Mid), 1));
        p.setBrush(selected ? pal.color(QPalette::Highlight) : fill);
        p.drawRect(r);
        if (feeds) { // the operators the selected one takes
            p.setPen(QPen(pal.color(QPalette::Highlight), 2, Qt::DashLine));
            p.setBrush(Qt::NoBrush);
            p.drawRect(r.adjusted(1, 1, -1, -1));
        }
        if (op.why != 0) { // the editor's rules do not draw it: said in the tooltip and the panel
            p.setPen(QPen(pal.color(QPalette::Active, QPalette::LinkVisited), 2));
            p.drawLine(r.topLeft(), r.bottomLeft());
        }
        p.setPen(selected ? pal.color(QPalette::HighlightedText) : pal.color(QPalette::Text));
        QFont f = font();
        f.setBold(!op.name.isEmpty());
        p.setFont(f);
        const QString text = op.name.isEmpty() ? op.className : op.name;
        p.drawText(r.adjusted(3, 0, -3, 0), Qt::AlignVCenter | Qt::AlignLeft, QFontMetrics(f).elidedText(text, Qt::ElideRight, r.width() - 6));
    }
    if (m_ops.isEmpty() && m_doc->isOpen()) {
        p.setPen(pal.color(QPalette::PlaceholderText));
        p.drawText(rect().adjusted(8, 8, -8, -8), Qt::AlignLeft | Qt::AlignTop, i18nc("@info shown on an empty page", "This page has no operators."));
    }
}

void PageCanvas::mousePressEvent(QMouseEvent *event)
{
    for (const OpView &op : std::as_const(m_ops)) {
        if (cellRect(op).contains(event->pos())) {
            select(op.id);
            return;
        }
    }
    select(0);
}

void PageCanvas::keyPressEvent(QKeyEvent *event)
{
    // the arrows walk the stack: up to the first operator the selected one takes, down to one that takes it
    if (m_selected != 0 && event->key() == Qt::Key_Up && !m_inputs.isEmpty()) {
        select(m_inputs.first());
        return;
    }
    if (m_selected != 0 && event->key() == Qt::Key_Down) {
        for (const OpView &op : std::as_const(m_ops)) {
            if (m_doc->inputs(op.id).contains(m_selected)) {
                select(op.id);
                return;
            }
        }
    }
    if (event->key() == Qt::Key_Left || event->key() == Qt::Key_Right) {
        int at = -1;
        for (int i = 0; i < m_ops.size(); ++i) {
            if (m_ops[i].id == m_selected) {
                at = i;
            }
        }
        const int next = at + (event->key() == Qt::Key_Right ? 1 : -1);
        if (next >= 0 && next < m_ops.size()) {
            select(m_ops[next].id);
            return;
        }
    }
    QWidget::keyPressEvent(event);
}
