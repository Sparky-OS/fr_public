// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "journalview.h"

#include <KLocalizedString>
#include <QHeaderView>

JournalView::JournalView(Document *doc, QWidget *parent)
    : QTreeWidget(parent)
    , m_doc(doc)
{
    setObjectName(QStringLiteral("journal"));
    setRootIsDecorated(false);
    setUniformRowHeights(true);
    setHeaderLabels({i18nc("@title:column the step's number", "Step"), i18nc("@title:column who made the step", "By"), i18nc("@title:column what the step does", "What"),
                     i18nc("@title:column applied, undone or waiting", "State")});
    header()->setSectionResizeMode(2, QHeaderView::Stretch);
    setAccessibleName(i18nc("@info accessible name", "Journal of changes"));
    connect(doc, &Document::changed, this, &JournalView::reload);
    reload();
}

void JournalView::reload()
{
    clear();
    const QList<StepView> steps = m_doc->journal();
    int n = 0;
    for (const StepView &s : steps) {
        auto *item = new QTreeWidgetItem(this);
        item->setText(0, QString::number(++n));
        item->setIcon(1, QIcon::fromTheme(s.partner ? QStringLiteral("computer") : QStringLiteral("user-identity")));
        item->setText(1, s.partner ? i18nc("@item a step's author: an AI partner, by its name", "%1 (AI partner)", s.author) : s.author);
        item->setText(2, s.label);
        item->setText(3, s.waiting ? i18nc("@item a step's state", "Suggestion, waits for you") : s.applied ? i18nc("@item a step's state", "Applied") : i18nc("@item a step's state", "Undone"));
        if (!s.applied) {
            for (int c = 0; c < 4; ++c) {
                item->setForeground(c, palette().brush(QPalette::Disabled, QPalette::Text));
            }
        }
    }
    resizeColumnToContents(0);
    resizeColumnToContents(1);
    resizeColumnToContents(3);
    if (topLevelItemCount() > 0) {
        scrollToItem(topLevelItem(topLevelItemCount() - 1));
    }
}
