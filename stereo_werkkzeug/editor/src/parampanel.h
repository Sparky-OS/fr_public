// Stereo Werkkzeug, the KDE editor: the parameter panel of the selected operator. Its lines, names, ranges
// and choices are werkkzeug3's own, read from Farbrausch's operator table through the front library; nothing
// about an operator is written by hand here.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"

#include <QList>
#include <QScrollArea>
#include <functional>

class QFormLayout;
class QLineEdit;
class KMessageWidget;
class QLabel;

class ParamPanel : public QScrollArea
{
    Q_OBJECT
public:
    explicit ParamPanel(Document *doc, QWidget *parent = nullptr);

    void setOperator(quint32 id);
    quint32 shownOperator() const { return m_id; }

private:
    void rebuild();
    void refresh();
    bool setWord(quint32 word, quint32 value, const QString &label);
    QString title(const OpView &op) const;
    QWidget *fieldWidget(const OpView &op, quint32 f, const QString &lineLabel);

    Document *m_doc;
    quint32 m_id = 0;
    int m_classIndex = -2;
    qsizetype m_words = -1;
    QWidget *m_body = nullptr;
    QList<std::function<void(const OpView &)>> m_updaters;
};
