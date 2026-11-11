// Stereo Werkkzeug, the KDE editor: the list of operator classes, all of werkkzeug3's, grouped as its own
// "add operator" menus group them, with a search line. A class is dragged from here onto the page, or chosen
// with Enter or a double click and then goes where the page's cursor is.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <QWidget>

class QLineEdit;
class QTreeWidget;
class QTreeWidgetItem;

class OpPalette : public QWidget
{
    Q_OBJECT
public:
    explicit OpPalette(QWidget *parent = nullptr);

    /// Puts the keyboard into the search line, with what was typed there selected.
    void focusSearch();
    QLineEdit *searchLine() const { return m_search; }
    QTreeWidget *tree() const { return m_tree; }
    /// How many classes the list holds, and how many the search shows now.
    int classCount() const { return m_classes; }
    int shownCount() const;
    /// The item of a class by its werkkzeug3 id, or nullptr.
    QTreeWidgetItem *itemOf(quint32 classId) const;
    static QString groupName(int group);

Q_SIGNALS:
    /// A class was chosen without dragging.
    void chosen(quint32 classId);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void filter(const QString &text);
    QTreeWidgetItem *firstShown() const;

    QLineEdit *m_search;
    QTreeWidget *m_tree;
    int m_classes = 0;
};
