// Stereo Werkkzeug, the KDE editor: the open project. Everything goes through the core's C interface; this
// class only turns its answers into Qt's types and tells the window when something changed.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <QByteArray>
#include <QList>
#include <QObject>
#include <QString>
#include <functional>

#include <stereo_werkkzeug.h>

struct OpView {
    quint32 id = 0;
    quint32 opClass = 0;
    int classIndex = -1; // the class's number in the table, -1 when it is not one of werkkzeug3's
    quint32 page = 0;
    int x = 0, y = 0, width = 0;
    bool scratch = false, bypass = false, hide = false;
    QString name;
    QString className;
    quint32 why = 0;
    quint32 makes = 0; // what the class makes (1: a texture)
    QList<quint32> words;
    quint32 links = 0, strings = 0;
};

struct StepView {
    bool partner = false;
    QString author;
    QString label;
    quint32 changes = 0;
    bool applied = false;
    bool waiting = false; // a partner's suggestion that waits for the person's answer
};

class Document : public QObject
{
    Q_OBJECT
public:
    explicit Document(QObject *parent = nullptr);
    ~Document() override;

    /// Reads a werkkzeug3 project. False with `refusal` set to the core's sentence when it is refused.
    bool open(const QByteArray &bytes, QString *refusal);
    void close();
    bool isOpen() const { return m_doc != nullptr; }
    swz_doc *handle() const { return m_doc; }

    /// The project as the bytes of a .k file, as it stands now.
    bool write(QByteArray *bytes, QString *refusal);

    swz_doc_info_t info() const;
    int pageCount() const;
    QString pageName(int page) const;
    /// The operators the page shows, in the file's order.
    QList<OpView> pageOps(int page) const;
    bool op(quint32 id, OpView *out) const;
    QString opLink(quint32 id, quint32 k) const;
    QString opString(quint32 id, quint32 k) const;
    QList<quint32> inputs(quint32 id) const;

    /// One step of the person's: `body` makes the changes through the swz_* functions and returns false when
    /// the core refused one. A refused step is cancelled whole and said (refused()).
    bool change(const QString &label, const std::function<bool(swz_doc *)> &body);
    bool undo();
    bool redo();
    bool take();
    bool drop();
    bool canUndo() const;
    bool canRedo() const;
    bool suggestionWaits() const;
    QList<StepView> journal() const;
    /// How many steps are applied: what the window compares with the count at the last save.
    quint32 appliedSteps() const;

    /// The operator's texture as a packed graph for the drawing process. False with the core's sentence.
    bool packedGraph(quint32 id, QByteArray *graph, QString *refusal) const;

    QString personName() const { return m_person; }

    /// Something outside this class changed the document through its handle (a partner's tool).
    void changedOutside();

Q_SIGNALS:
    /// The project's content changed (a step, an undo, a new project).
    void changed();
    /// The core refused something the person asked for: its sentence.
    void refused(const QString &sentence);

private:
    swz_doc *m_doc = nullptr;
    QString m_person;
};
