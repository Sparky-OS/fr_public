// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "oppalette.h"
#include "pagecanvas.h"

#include <KLocalizedString>
#include <QHeaderView>
#include <QKeyEvent>
#include <QLineEdit>
#include <QMimeData>
#include <QTreeWidget>
#include <QVBoxLayout>

#include <stereo_werkkzeug_front.h>

namespace
{
const int classRole = Qt::UserRole + 1;

class ClassTree : public QTreeWidget
{
public:
    using QTreeWidget::QTreeWidget;

protected:
    QStringList mimeTypes() const override
    {
        return {PageCanvas::classMimeType()};
    }
    QMimeData *mimeData(const QList<QTreeWidgetItem *> &items) const override
    {
        if (items.isEmpty() || !items.constFirst()->data(0, classRole).isValid()) {
            return nullptr; // a group's heading is not an operator
        }
        auto *data = new QMimeData;
        data->setData(PageCanvas::classMimeType(), QByteArray::number(items.constFirst()->data(0, classRole).toUInt()));
        return data;
    }
};
}

QString OpPalette::groupName(int group)
{
    // werkkzeug3's own menu names
    switch (group) {
    case SWZ_GROUP_TEXTURE:
        return i18nc("@item a group of operator classes, as werkkzeug3 names it", "Texture");
    case SWZ_GROUP_MESH:
        return i18nc("@item a group of operator classes, as werkkzeug3 names it", "Mesh");
    case SWZ_GROUP_SCENE:
        return i18nc("@item a group of operator classes, as werkkzeug3 names it", "Scene");
    case SWZ_GROUP_IPP:
        return i18nc("@item a group of operator classes, as werkkzeug3 names it: image post-processing", "IPP");
    case SWZ_GROUP_MINMESH:
        return i18nc("@item a group of operator classes, as werkkzeug3 names it", "MinMesh");
    default:
        return i18nc("@item a group of operator classes, as werkkzeug3 names it", "Misc");
    }
}

OpPalette::OpPalette(QWidget *parent)
    : QWidget(parent)
{
    auto *layout = new QVBoxLayout(this);
    m_search = new QLineEdit(this);
    m_search->setObjectName(QStringLiteral("operatorSearch"));
    m_search->setClearButtonEnabled(true);
    m_search->setPlaceholderText(i18nc("@info:placeholder", "Search the operators…"));
    m_search->setAccessibleName(i18nc("@info accessible name", "Search the operators"));
    m_search->installEventFilter(this);
    layout->addWidget(m_search);
    m_tree = new ClassTree(this);
    m_tree->setObjectName(QStringLiteral("operatorList"));
    m_tree->setHeaderHidden(true);
    m_tree->setDragEnabled(true);
    m_tree->setDragDropMode(QAbstractItemView::DragOnly);
    m_tree->setAccessibleName(i18nc("@info accessible name", "Operator classes"));
    m_tree->setToolTip(i18nc("@info:tooltip", "Drag an operator onto the page. Or click a place on the page, then press Enter or double-click here."));
    layout->addWidget(m_tree, 1);

    QTreeWidgetItem *groups[SWZ_GROUP_COUNT];
    for (int g = 0; g < SWZ_GROUP_COUNT; ++g) {
        groups[g] = new QTreeWidgetItem(m_tree, {groupName(g)});
        groups[g]->setFlags(Qt::ItemIsEnabled);
        QFont f = font();
        f.setBold(true);
        groups[g]->setFont(0, f);
    }
    const quint32 n = swz_class_count();
    for (quint32 i = 0; i < n; ++i) {
        swz_class_info_t ci;
        const int g = swz_class_group(i);
        if (swz_class_at(i, &ci) != 0 || g < 0) {
            continue;
        }
        auto *item = new QTreeWidgetItem(groups[g], {QString::fromLatin1(ci.name)});
        item->setData(0, classRole, ci.id);
        item->setFlags(Qt::ItemIsEnabled | Qt::ItemIsSelectable | Qt::ItemIsDragEnabled);
        QString tip = ci.min_inputs == ci.max_inputs ? i18ncp("@info:tooltip how many operators a class takes", "Takes %1 operator.", "Takes %1 operators.", int(ci.min_inputs))
                                                     : i18nc("@info:tooltip how many operators a class takes", "Takes %1 to %2 operators.", QString::number(ci.min_inputs), QString::number(ci.max_inputs));
        if (ci.draws == 0) {
            // said where the person chooses, not only when a picture is refused
            tip += QLatin1Char('\n') + (g == SWZ_GROUP_TEXTURE ? i18nc("@info:tooltip", "This version does not draw it yet. It can be placed and is kept in the project.")
                                                                : i18nc("@info:tooltip", "This version draws textures only. It can be placed and is kept in the project."));
            QFont f = font();
            f.setItalic(true);
            item->setFont(0, f);
        }
        item->setToolTip(0, tip);
        ++m_classes;
    }
    for (int g = 0; g < SWZ_GROUP_COUNT; ++g) {
        groups[g]->sortChildren(0, Qt::AscendingOrder);
        groups[g]->setExpanded(g == SWZ_GROUP_TEXTURE);
    }
    connect(m_search, &QLineEdit::textChanged, this, &OpPalette::filter);
    connect(m_search, &QLineEdit::returnPressed, this, [this] {
        // Enter in the search line takes the marked class, or the first one the search shows
        QTreeWidgetItem *item = m_tree->currentItem();
        if (!item || item->isHidden() || !item->data(0, classRole).isValid()) {
            item = firstShown();
        }
        if (item) {
            Q_EMIT chosen(item->data(0, classRole).toUInt());
        }
    });
    connect(m_tree, &QTreeWidget::itemActivated, this, [this](QTreeWidgetItem *item) {
        if (item->data(0, classRole).isValid()) {
            Q_EMIT chosen(item->data(0, classRole).toUInt());
        }
    });
}

void OpPalette::focusSearch()
{
    m_search->setFocus(Qt::ShortcutFocusReason);
    m_search->selectAll();
}

QTreeWidgetItem *OpPalette::firstShown() const
{
    for (int g = 0; g < m_tree->topLevelItemCount(); ++g) {
        QTreeWidgetItem *group = m_tree->topLevelItem(g);
        for (int i = 0; !group->isHidden() && i < group->childCount(); ++i) {
            if (!group->child(i)->isHidden()) {
                return group->child(i);
            }
        }
    }
    return nullptr;
}

int OpPalette::shownCount() const
{
    int n = 0;
    for (int g = 0; g < m_tree->topLevelItemCount(); ++g) {
        QTreeWidgetItem *group = m_tree->topLevelItem(g);
        for (int i = 0; !group->isHidden() && i < group->childCount(); ++i) {
            n += !group->child(i)->isHidden();
        }
    }
    return n;
}

QTreeWidgetItem *OpPalette::itemOf(quint32 classId) const
{
    for (int g = 0; g < m_tree->topLevelItemCount(); ++g) {
        QTreeWidgetItem *group = m_tree->topLevelItem(g);
        for (int i = 0; i < group->childCount(); ++i) {
            if (group->child(i)->data(0, classRole).toUInt() == classId) {
                return group->child(i);
            }
        }
    }
    return nullptr;
}

void OpPalette::filter(const QString &text)
{
    const QString want = text.trimmed();
    for (int g = 0; g < m_tree->topLevelItemCount(); ++g) {
        QTreeWidgetItem *group = m_tree->topLevelItem(g);
        int shown = 0;
        for (int i = 0; i < group->childCount(); ++i) {
            const bool match = want.isEmpty() || group->child(i)->text(0).contains(want, Qt::CaseInsensitive);
            group->child(i)->setHidden(!match);
            shown += match;
        }
        group->setHidden(shown == 0);
        if (!want.isEmpty()) {
            group->setExpanded(true); // what the search found is in view
        } else {
            group->setExpanded(g == SWZ_GROUP_TEXTURE);
        }
    }
    m_tree->setCurrentItem(want.isEmpty() ? nullptr : firstShown());
}

bool OpPalette::eventFilter(QObject *watched, QEvent *event)
{
    if (watched == m_search && event->type() == QEvent::KeyPress) {
        auto *key = static_cast<QKeyEvent *>(event);
        if (key->key() == Qt::Key_Down || key->key() == Qt::Key_Up) { // the arrows walk the list from the search line
            QTreeWidgetItem *item = m_tree->currentItem();
            QTreeWidgetItem *next = item ? (key->key() == Qt::Key_Down ? m_tree->itemBelow(item) : m_tree->itemAbove(item)) : firstShown();
            while (next && !next->data(0, classRole).isValid()) {
                next = key->key() == Qt::Key_Down ? m_tree->itemBelow(next) : m_tree->itemAbove(next);
            }
            if (next) {
                m_tree->setCurrentItem(next);
            }
            return true;
        }
    }
    return QWidget::eventFilter(watched, event);
}
