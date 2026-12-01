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

/// What the core's rules make of a place before it is taken (swz_place_check).
struct PlaceTrial {
    bool allowed = false;
    QString refusal; // when not allowed: the core's sentence
    quint32 why = 0; // allowed, but the rules would not draw the operator there: why
    quint32 inputs = 0, takers = 0, newlyMarked = 0, newlyCleared = 0;
    QList<quint32> inputIds, takerIds, markedIds;
};

/// What a step did to an operator (SWZ_TOUCH_*).
struct Touched {
    quint32 id = 0;
    int kind = 0;
};

/// What makes the project stereo (swz_stereo_t); kind 0 when it is not.
struct StereoView {
    int kind = 0;
    quint32 first = 0, second = 0; // relief: the picture and its relief. pair, photograph: the left and the right eye
    bool luma = false, edgeCut = false;
    double behind = 10, front = 0;
    int deepest = 0, surface = 255, highest = 255;
    QString source; // photograph: the photograph's file
    bool operator==(const StereoView &o) const = default;
};

/// A font the project's Text operators name: what the project keeps about it, and whether it is on this machine.
struct DocFontView {
    QString key, family, style, version, postscript, sha256, licence, file, designer, copyright, licenceUrl;
    QString hereVersion; // this machine's version, where another version than the project's is here
    /// 0 on this machine as the project names it; 1 the same file under another name; 2 another version of the
    /// font (drawn, and said); 3 not on this machine (refused by name, nothing drawn in its place).
    int state = 0;
    bool recorded = false; // the values are the project's own record of the font
    quint32 uses = 0;
};

class Document : public QObject
{
    Q_OBJECT
public:
    explicit Document(QObject *parent = nullptr);
    ~Document() override;

    /// Reads a werkkzeug3 project. False with `refusal` set to the core's sentence when it is refused.
    bool open(const QByteArray &bytes, QString *refusal);
    /// An empty project with one page, in the form werkkzeug3 itself saves.
    bool openNew(QString *refusal);
    void close();
    bool isOpen() const { return m_doc != nullptr; }
    /// Another number for every project opened or closed: what was asked of one project is not answered from another.
    quint32 generation() const { return m_generation; }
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
    /// The names of every named operator, sorted: what a link can name.
    QStringList namedOperators() const;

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
    /// The same on the other side of the compared step: with a waiting suggestion, as it would be when taken;
    /// otherwise as it was before the last applied step.
    bool packedGraphAcross(quint32 id, QByteArray *graph, QString *refusal) const;
    /// The step a comparison is about (a waiting suggestion, else the last applied step), or -1.
    int comparedStep() const;
    /// The operators a step touches, with what it does to each.
    QList<Touched> stepOps(int step) const;

    StereoView stereo() const;
    /// The relief a fit laid beside the procedure whose picture is `picture` (row 1022): its operator and the heights
    /// of its deepest point, its surface and its highest point. False when the picture has none.
    bool fittedRelief(quint32 picture, quint32 *relief, int levels[3]) const;
    /// One step of the person's that sets the stereo values as a whole.
    bool setStereo(const StereoView &values, const QString &label);
    /// What the drawing process needs to draw the project's two eyes (side by side, the left eye first).
    bool stereoJob(quint32 eyeWidth, QByteArray *job, QString *refusal) const;
    /// What the drawing process needs to draw the material view of operator `id`: the texture on a lit sphere
    /// (0), plane (1) or cube (2) with its relief, seen by two cameras (or by one, in the middle).
    bool materialJob(quint32 id, int shape, bool twoCameras, int eyeWidth, int eyeHeight, double yaw, double pitch, QByteArray *job, QString *refusal) const;
    /// The bits of each channel of the pictures the project gives: 8 or 16.
    int bits() const;
    /// One journalled step. False, with the reason said, when the core refuses.
    bool setBits(int bits, const QString &label);

    /// The fonts the project's Text operators name, each once.
    QList<DocFontView> fonts() const;
    /// One step of the person's: every Text that names `from` names `to`, a font of this machine, from now on.
    bool replaceFont(const QString &from, const QString &to, const QString &label);
    /// This machine's font of that name becomes the one the project keeps its record of. Not a step of the
    /// journal: the window asks again before it closes a project changed this way.
    bool takeFont(const QString &key);
    bool recordsTouched() const { return m_recordsTouched; }
    void recordsSaved() { m_recordsTouched = false; }
    /// One step of the person's: a new page named `name` with the glyph of `character` in the font at `fontIndex`
    /// as a named procedure (a black Flat, and under it a Text of the one glyph, centred). Returns the
    /// procedure's operator and what its Text costs in bytes.
    bool placeSeed(quint32 fontIndex, quint32 character, const QString &name, const QString &label, quint32 *root, quint32 *bytes);

    /// Tries a place without taking it: for the operator `id`, or with id 0 for a new one of `opClass` on `page`.
    PlaceTrial tryPlace(quint32 id, quint32 opClass, int page, int x, int y, int width) const;

    /// A text for the project, which keeps text as single bytes (Latin-1). False names the character it cannot hold.
    static bool projectText(const QString &text, QByteArray *bytes, QString *refusal);
    /// An operator as the journal and the window name it: its class, and its name when it has one.
    static QString title(const OpView &op);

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
    quint32 m_generation = 0;
    QString m_person;
    bool m_recordsTouched = false;
};
