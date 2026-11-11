// Stereo Werkkzeug, the KDE editor: the journal, every step with its author.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"

#include <QTreeWidget>

class JournalView : public QTreeWidget
{
    Q_OBJECT
public:
    explicit JournalView(Document *doc, QWidget *parent = nullptr);

private:
    void reload();
    Document *m_doc;
};
