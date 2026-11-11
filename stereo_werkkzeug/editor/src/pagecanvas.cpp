// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "pagecanvas.h"
#include "core.h"

#include <KLocalizedString>
#include <QApplication>
#include <QDragMoveEvent>
#include <QHelpEvent>
#include <QKeyEvent>
#include <QMimeData>
#include <QMouseEvent>
#include <QPainter>
#include <QToolTip>

#include <stereo_werkkzeug_front.h>

namespace
{
// the desktop's own colours for good, doubtful and refused (Breeze's positive, neutral and negative text)
const QColor goodColour(0x27, 0xae, 0x60), doubtColour(0xf6, 0x74, 0x00), refusedColour(0xda, 0x44, 0x53);
const int edgeGrip = 6; // the right edge of an operator, where a drag widens it
}

PageCanvas::PageCanvas(Document *doc, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
{
    setFocusPolicy(Qt::StrongFocus);
    setBackgroundRole(QPalette::Base);
    setAutoFillBackground(true);
    setAcceptDrops(true);
    setMouseTracking(true);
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
    if (page != m_page) {
        m_cursor = QPoint(-1, -1);
    }
    m_page = page;
    endDrag();
    reload();
    Q_EMIT pageShown(m_page);
}

void PageCanvas::reload()
{
    if (m_page >= m_doc->pageCount()) {
        m_page = 0;
    }
    m_ops = m_doc->isOpen() ? m_doc->pageOps(m_page) : QList<OpView>();
    bool still_there = false;
    for (const OpView &op : std::as_const(m_ops)) {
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
    // the whole page as werkkzeug3 has it: 192 columns, 96 rows
    return QSize(SWZ_PAGE_COLUMNS * m_cellW + 2 * m_margin, SWZ_PAGE_ROWS * m_cellH + 2 * m_margin);
}

QRect PageCanvas::placeRect(int x, int y, int width) const
{
    return QRect(m_margin + x * m_cellW, m_margin + y * m_cellH, qMax(1, width) * m_cellW, m_cellH).adjusted(0, 0, -1, -1);
}

QRect PageCanvas::cellRect(const OpView &op) const
{
    return placeRect(op.x, op.y, op.width);
}

QPoint PageCanvas::cellAt(const QPoint &pos) const
{
    const int x = (pos.x() - m_margin) / m_cellW, y = (pos.y() - m_margin) / m_cellH;
    return QPoint(qBound(0, x, SWZ_PAGE_COLUMNS - 1), qBound(0, y, SWZ_PAGE_ROWS - 1));
}

QRect PageCanvas::contentRect() const
{
    QRect all;
    for (const OpView &op : m_ops) {
        all |= cellRect(op);
    }
    return all;
}

void PageCanvas::setCursorCell(const QPoint &cell)
{
    m_cursor = cell;
    update();
}

QRect PageCanvas::opRect(quint32 id) const
{
    const OpView *op = opById(id);
    return op ? cellRect(*op) : QRect();
}

const OpView *PageCanvas::opById(quint32 id) const
{
    for (const OpView &op : m_ops) {
        if (op.id == id) {
            return &op;
        }
    }
    return nullptr;
}

const OpView *PageCanvas::opAt(const QPoint &pos) const
{
    for (const OpView &op : m_ops) {
        if (cellRect(op).contains(pos)) {
            return &op;
        }
    }
    return nullptr;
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
    if (id != 0) {
        m_cursor = QPoint(-1, -1); // the next operator from the list goes under the selected one
    }
    update();
    Q_EMIT selectionChanged(m_selected);
}

void PageCanvas::setMarks(const QList<Touched> &marks, const QString &who, const QString &label, bool waiting)
{
    m_marks = marks;
    m_marksWho = who;
    m_marksLabel = label;
    m_marksWaiting = waiting;
    update();
}

void PageCanvas::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    const QPalette pal = palette();
    // the page's edge: places beyond it are refused
    p.setPen(QPen(pal.color(QPalette::Mid), 1, Qt::DotLine));
    p.drawRect(QRect(m_margin, m_margin, SWZ_PAGE_COLUMNS * m_cellW, SWZ_PAGE_ROWS * m_cellH).adjusted(-2, -2, 1, 1));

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
        const bool moving = m_dragging && op.id == m_pressOp;
        p.setOpacity(moving ? 0.35 : 1.0);
        p.setPen(selected ? QPen(pal.color(QPalette::Highlight), 2) : QPen(pal.color(QPalette::Mid), 1));
        p.setBrush(selected ? pal.color(QPalette::Highlight) : fill);
        p.drawRect(r);
        if (feeds) { // the operators the selected one takes
            p.setPen(QPen(pal.color(QPalette::Highlight), 2, Qt::DashLine));
            p.setBrush(Qt::NoBrush);
            p.drawRect(r.adjusted(1, 1, -1, -1));
        }
        if (op.why != 0) { // the editor's rules do not draw it: said in the tooltip and the panel
            p.setPen(QPen(refusedColour, 3));
            p.drawLine(r.topLeft() + QPoint(1, 0), r.bottomLeft() + QPoint(1, 0));
        }
        p.setPen(selected ? pal.color(QPalette::HighlightedText) : pal.color(QPalette::Text));
        QFont f = font();
        f.setBold(!op.name.isEmpty());
        f.setStrikeOut(op.bypass);
        f.setItalic(op.hide);
        p.setFont(f);
        const QString text = op.name.isEmpty() ? op.className : op.name;
        p.drawText(r.adjusted(4, 0, -3, 0), Qt::AlignVCenter | Qt::AlignLeft, QFontMetrics(f).elidedText(text, Qt::ElideRight, r.width() - 7));
        p.setOpacity(1.0);
    }
    // what the compared step did: a bar over each operator it touched
    for (const Touched &t : std::as_const(m_marks)) {
        const OpView *op = opById(t.id);
        if (!op) {
            continue;
        }
        const QRect r = cellRect(*op);
        const QColor c = t.kind == SWZ_TOUCH_REMOVED ? refusedColour : t.kind == SWZ_TOUCH_ADDED ? goodColour : doubtColour;
        p.setPen(QPen(c, 2, m_marksWaiting ? Qt::DashLine : Qt::SolidLine));
        p.setBrush(Qt::NoBrush);
        p.drawRect(r.adjusted(-3, -3, 3, 3));
        p.fillRect(QRect(r.left() - 3, r.top() - 7, r.width() + 7, 4), c);
    }
    if (m_cursor.x() >= 0 && !m_dragging && m_ghostCells.isEmpty()) {
        p.setPen(QPen(pal.color(QPalette::Highlight), 1, Qt::DashLine));
        p.setBrush(Qt::NoBrush);
        p.drawRect(placeRect(m_cursor.x(), m_cursor.y(), 3));
    }
    if (!m_ghostCells.isEmpty()) {
        // the place under the drag, and what the rules would make of it
        auto outline = [&](const QList<quint32> &ids, const QPen &pen) {
            p.setPen(pen);
            p.setBrush(Qt::NoBrush);
            for (quint32 id : ids) {
                if (const OpView *o = opById(id)) {
                    p.drawRect(cellRect(*o).adjusted(-2, -2, 2, 2));
                }
            }
        };
        outline(m_trial.inputIds, QPen(goodColour, 2, Qt::DashLine));
        outline(m_trial.takerIds, QPen(goodColour, 2, Qt::DotLine));
        outline(m_trial.markedIds, QPen(refusedColour, 2, Qt::DashLine));
        const QColor c = m_dragState == 3 ? refusedColour : m_dragState == 2 ? doubtColour : goodColour;
        const QRect g = placeRect(m_ghostCells.x(), m_ghostCells.y(), m_ghostCells.width());
        QColor wash = c;
        wash.setAlpha(60);
        p.setPen(QPen(c, 2));
        p.setBrush(wash);
        p.drawRect(g);
        if (!m_dragSentence.isEmpty()) {
            QFont f = font();
            f.setBold(false);
            p.setFont(f);
            const QFontMetrics fm(f);
            QRect box = fm.boundingRect(QRect(0, 0, 420, 400), Qt::TextWordWrap, m_dragSentence).adjusted(0, 0, 12, 8);
            box.moveTopLeft(g.bottomLeft() + QPoint(0, m_cellH + 4));
            if (box.right() > width() - 4) {
                box.moveRight(width() - 4);
            }
            if (box.bottom() > height() - 4) {
                box.moveBottom(g.top() - m_cellH - 4);
            }
            p.setPen(QPen(c, 1));
            p.setBrush(pal.color(QPalette::ToolTipBase));
            p.drawRect(box);
            p.setPen(pal.color(QPalette::ToolTipText));
            p.drawText(box.adjusted(6, 4, -6, -4), Qt::TextWordWrap, m_dragSentence);
        }
    }
    if (m_ops.isEmpty() && m_doc->isOpen() && m_ghostCells.isEmpty()) {
        p.setPen(pal.color(QPalette::PlaceholderText));
        p.drawText(QRect(m_margin + 8, m_margin + 8 + 2 * m_cellH, 520, 200), Qt::AlignLeft | Qt::AlignTop | Qt::TextWordWrap,
                   i18nc("@info shown on an empty page", "This page has no operators. Drag one here from the operator list, or click a place and choose an operator in the list."));
    }
}

void PageCanvas::tryGhost(quint32 id, quint32 classId, int x, int y, int width)
{
    const QRect cells(x, y, width, 1);
    if (cells == m_ghostCells && m_dragState != 0) {
        return;
    }
    m_ghostCells = cells;
    m_trial = m_doc->tryPlace(id, classId, m_page, x, y, width);
    if (!m_trial.allowed) {
        m_dragState = 3;
        m_dragSentence = i18nc("@info %1 is the core's sentence about a place", "Not here: %1.", m_trial.refusal);
    } else {
        m_dragState = (m_trial.why != 0 || m_trial.newlyMarked != 0) ? 2 : 1;
        QStringList parts;
        parts << i18ncp("@info the operators in the row above a place", "Takes %1 operator above.", "Takes %1 operators above.", int(m_trial.inputs));
        if (m_trial.takers != 0) {
            parts << i18ncp("@info the operators in the row below a place", "%1 operator below takes it.", "%1 operators below take it.", int(m_trial.takers));
        }
        if (m_trial.why != 0) {
            parts << i18nc("@info %1 is the rules' reason", "The rules would not draw it here: %1.", Core::why(m_trial.why));
        }
        if (m_trial.newlyMarked != 0) {
            parts << i18ncp("@info", "%1 other operator would be marked as an error.", "%1 other operators would be marked as errors.", int(m_trial.newlyMarked));
        }
        m_dragSentence = parts.join(QLatin1Char(' '));
    }
    Q_EMIT dragSaid(m_dragSentence);
    Q_EMIT wantVisible(placeRect(x, y, width).adjusted(-m_cellW, -m_cellH, m_cellW, 3 * m_cellH));
    update();
}

void PageCanvas::endDrag()
{
    const bool had = m_dragState != 0 || m_dragging;
    m_dragging = false;
    m_pressOp = 0;
    m_resizing = false;
    m_ghostClass = 0;
    m_ghostCells = QRect();
    m_dragState = 0;
    m_dragSentence.clear();
    m_trial = PlaceTrial();
    if (had) {
        Q_EMIT dragSaid(QString());
        update();
    }
}

void PageCanvas::mousePressEvent(QMouseEvent *event)
{
    setFocus();
    const OpView *op = opAt(event->pos());
    if (!op) {
        select(0);
        setCursorCell(cellAt(event->pos()));
        return;
    }
    const quint32 id = op->id;
    const bool edge = event->pos().x() >= cellRect(*op).right() - edgeGrip;
    if (event->button() == Qt::LeftButton) {
        m_press = event->pos();
        m_pressOp = id;
        m_resizing = edge;
        m_dragging = false;
    }
    select(id);
}

void PageCanvas::mouseMoveEvent(QMouseEvent *event)
{
    if (!(event->buttons() & Qt::LeftButton) || m_pressOp == 0) {
        const OpView *op = opAt(event->pos());
        setCursor(op && event->pos().x() >= cellRect(*op).right() - edgeGrip ? Qt::SizeHorCursor : Qt::ArrowCursor);
        return;
    }
    const OpView *op = opById(m_pressOp);
    if (!op) {
        endDrag();
        return;
    }
    if (!m_dragging && (event->pos() - m_press).manhattanLength() < QApplication::startDragDistance()) {
        return;
    }
    m_dragging = true;
    auto cells = [](int pixels, int cell) { // to the nearest cell, either way
        return pixels >= 0 ? (pixels + cell / 2) / cell : -((-pixels + cell / 2) / cell);
    };
    const int dx = cells(event->pos().x() - m_press.x(), m_cellW), dy = cells(event->pos().y() - m_press.y(), m_cellH);
    if (m_resizing) {
        tryGhost(op->id, 0, op->x, op->y, qMax(1, op->width + dx));
    } else {
        tryGhost(op->id, 0, op->x + dx, op->y + dy, op->width);
    }
}

void PageCanvas::sayAfter(quint32 id, const QString &done)
{
    // a place the rules take may still be one they do not draw from: said, since the operator is then marked
    OpView now;
    if (m_doc->op(id, &now) && now.why != 0) {
        Q_EMIT said(i18nc("@info %1 what was done, %2 the rules' reason", "%1 The rules do not draw it there: %2.", done, Core::why(now.why)));
    }
}

bool PageCanvas::placeSelected(int x, int y, int width)
{
    OpView op;
    if (m_selected == 0 || !m_doc->op(m_selected, &op)) {
        return false;
    }
    if (op.x == x && op.y == y && op.width == width) {
        return true;
    }
    const quint32 id = op.id;
    const bool widened = op.x == x && op.y == y;
    const QString label = widened ? i18nc("a step in the journal: an operator", "Change the width of %1", Document::title(op)) : i18nc("a step in the journal: an operator", "Move %1", Document::title(op));
    if (!m_doc->change(label, [id, x, y, width](swz_doc *d) {
            return swz_place(d, id, x, y, width) == 0;
        })) {
        return false;
    }
    sayAfter(id, widened ? i18nc("@info %1 an operator", "%1 has its new width.", Document::title(op)) : i18nc("@info %1 an operator", "%1 was moved.", Document::title(op)));
    return true;
}

void PageCanvas::mouseReleaseEvent(QMouseEvent *event)
{
    if (event->button() != Qt::LeftButton) {
        return;
    }
    if (m_dragging && !m_ghostCells.isEmpty()) {
        const QRect to = m_ghostCells;
        endDrag();
        // the core refuses a place its rules do not take, with its sentence: nothing is moved to somewhere else
        placeSelected(to.x(), to.y(), to.width());
        return;
    }
    endDrag();
}

bool PageCanvas::addOperator(quint32 classId, int x, int y, int width)
{
    if (!m_doc->isOpen()) {
        return false;
    }
    const int index = swz_class_index(classId);
    swz_class_info_t ci;
    const QString name = index >= 0 && swz_class_at(quint32(index), &ci) == 0 ? QString::fromLatin1(ci.name) : QStringLiteral("0x%1").arg(classId, 0, 16);
    quint32 id = 0;
    const int page = m_page;
    if (!m_doc->change(i18nc("a step in the journal: an operator class", "Add %1", name), [&id, classId, page, x, y, width](swz_doc *d) {
            return swz_add_op(d, classId, quint32(page), x, y, width, "", 0, &id) == 0;
        })) {
        return false;
    }
    select(id);
    sayAfter(id, i18nc("@info %1 an operator class", "%1 was added.", name));
    return true;
}

bool PageCanvas::addAtCursor(quint32 classId)
{
    int x = 0, y = 0, width = 3;
    OpView sel;
    if (m_cursor.x() >= 0) {
        x = m_cursor.x();
        y = m_cursor.y();
    } else if (m_selected != 0 && m_doc->op(m_selected, &sel)) {
        x = sel.x;
        y = sel.y + 1;
        width = sel.width;
    }
    return addOperator(classId, x, y, width);
}

bool PageCanvas::removeSelected()
{
    OpView op;
    if (m_selected == 0 || !m_doc->op(m_selected, &op)) {
        return false;
    }
    const quint32 id = op.id;
    return m_doc->change(i18nc("a step in the journal: an operator", "Remove %1", Document::title(op)), [id](swz_doc *d) {
        return swz_remove_op(d, id) == 0;
    });
}

bool PageCanvas::toggleBypass()
{
    OpView op;
    if (m_selected == 0 || !m_doc->op(m_selected, &op)) {
        return false;
    }
    const quint32 id = op.id;
    const bool on = !op.bypass;
    if (!m_doc->change(on ? i18nc("a step in the journal: an operator", "Bypass %1", Document::title(op)) : i18nc("a step in the journal: an operator", "Stop bypassing %1", Document::title(op)), [id, on](swz_doc *d) {
            return swz_set_bypass(d, id, on) == 0;
        })) {
        return false;
    }
    sayAfter(id, on ? i18nc("@info %1 an operator", "%1 is bypassed.", Document::title(op)) : i18nc("@info %1 an operator", "%1 is no longer bypassed.", Document::title(op)));
    return true;
}

bool PageCanvas::toggleHide()
{
    OpView op;
    if (m_selected == 0 || !m_doc->op(m_selected, &op)) {
        return false;
    }
    const quint32 id = op.id;
    const bool on = !op.hide;
    return m_doc->change(on ? i18nc("a step in the journal: an operator", "Hide %1", Document::title(op)) : i18nc("a step in the journal: an operator", "Show %1 again", Document::title(op)), [id, on](swz_doc *d) {
        return swz_set_hide(d, id, on) == 0;
    });
}

bool PageCanvas::renameSelected(const QString &name)
{
    OpView op;
    if (m_selected == 0 || !m_doc->op(m_selected, &op)) {
        return false;
    }
    QByteArray bytes;
    QString refusal;
    if (!Document::projectText(name, &bytes, &refusal)) {
        Q_EMIT m_doc->refused(refusal);
        return false;
    }
    const quint32 id = op.id;
    const QString label = name.isEmpty() ? i18nc("a step in the journal: an operator", "Take the name from %1", Document::title(op)) : i18nc("a step in the journal: an operator, its new name", "Name %1 “%2”", op.className, name);
    if (!m_doc->change(label, [id, bytes](swz_doc *d) {
            return swz_set_name(d, id, bytes.constData(), uint32_t(bytes.size())) == 0;
        })) {
        return false;
    }
    sayAfter(id, i18nc("@info %1 an operator class", "%1 has its new name.", op.className));
    return true;
}

void PageCanvas::keyPressEvent(QKeyEvent *event)
{
    if (event->key() == Qt::Key_Escape && (m_dragging || m_pressOp != 0)) {
        endDrag(); // the drag is given up; nothing moves
        return;
    }
    if (event->modifiers() == Qt::NoModifier || event->modifiers() == Qt::KeypadModifier) {
        // werkkzeug3's own keys on the page: a to add, b to bypass, h to hide; Delete removes
        switch (event->key()) {
        case Qt::Key_A:
            Q_EMIT addAsked();
            return;
        case Qt::Key_B:
            toggleBypass();
            return;
        case Qt::Key_H:
            toggleHide();
            return;
        case Qt::Key_Delete:
            removeSelected();
            return;
        default:
            break;
        }
    }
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

bool PageCanvas::event(QEvent *event)
{
    if (event->type() == QEvent::ToolTip) {
        auto *help = static_cast<QHelpEvent *>(event);
        if (const OpView *op = opAt(help->pos())) {
            QStringList lines{Document::title(*op)};
            if (op->why != 0) {
                lines << i18nc("@info:tooltip %1 is the rules' reason", "Not drawn: %1.", Core::why(op->why));
            }
            if (op->bypass) {
                lines << i18nc("@info:tooltip", "Bypassed: it stands for the first operator it takes.");
            }
            if (op->hide) {
                lines << i18nc("@info:tooltip", "Hidden: the operators below do not take it.");
            }
            for (const Touched &t : std::as_const(m_marks)) {
                if (t.id != op->id) {
                    continue;
                }
                if (m_marksWaiting) {
                    lines << (t.kind == SWZ_TOUCH_REMOVED ? i18nc("@info:tooltip %1 a partner or person, %2 the step", "%1 suggests removing it: %2", m_marksWho, m_marksLabel)
                                                           : i18nc("@info:tooltip %1 a partner or person, %2 the step", "%1 suggests changing it: %2", m_marksWho, m_marksLabel));
                } else {
                    lines << (t.kind == SWZ_TOUCH_ADDED ? i18nc("@info:tooltip %1 a partner or person, %2 the step", "Added by %1: %2", m_marksWho, m_marksLabel)
                                                         : i18nc("@info:tooltip %1 a partner or person, %2 the step", "Changed by %1: %2", m_marksWho, m_marksLabel));
                }
            }
            QToolTip::showText(help->globalPos(), lines.join(QLatin1Char('\n')), this);
        } else {
            QToolTip::hideText();
        }
        return true;
    }
    return QWidget::event(event);
}

// ---- an operator class dragged here from the list ---------------------------------------------------------------------

void PageCanvas::dragEnterEvent(QDragEnterEvent *event)
{
    if (event->mimeData()->hasFormat(classMimeType())) {
        // taken also without a project, so that the drop can say why nothing is added
        m_ghostClass = event->mimeData()->data(classMimeType()).toUInt();
        event->acceptProposedAction();
    }
}

void PageCanvas::dragMoveEvent(QDragMoveEvent *event)
{
    if (m_ghostClass == 0) {
        return;
    }
    if (!m_doc->isOpen()) {
        event->acceptProposedAction();
        return;
    }
    // the pointer holds the new operator by its middle cell
    const QPoint cell = cellAt(event->position().toPoint());
    tryGhost(0, m_ghostClass, qMax(0, cell.x() - 1), cell.y(), 3);
    // the drop is always taken, so that a refused place is said when the button is let go
    event->acceptProposedAction();
}

void PageCanvas::dragLeaveEvent(QDragLeaveEvent *)
{
    endDrag();
}

void PageCanvas::dropEvent(QDropEvent *event)
{
    if (m_ghostClass == 0) {
        return;
    }
    const quint32 classId = m_ghostClass;
    const QPoint cell = cellAt(event->position().toPoint());
    endDrag();
    event->acceptProposedAction();
    setFocus();
    if (!m_doc->isOpen()) {
        Q_EMIT m_doc->refused(i18nc("@info", "No project is open to add an operator to. Start a new project or open one first."));
        return;
    }
    addOperator(classId, qMax(0, cell.x() - 1), cell.y(), 3);
}
