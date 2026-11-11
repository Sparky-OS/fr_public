// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "document.h"
#include "core.h"

#include <KUser>

#include <stereo_werkkzeug_front.h>

namespace
{
QString latin1(const char *text, quint32 len)
{
    return QString::fromLatin1(text, qsizetype(len));
}

OpView view(const swz_op_info_t &o)
{
    OpView v;
    v.id = o.id;
    v.opClass = o.op_class;
    v.classIndex = swz_class_index(o.op_class);
    v.page = o.page;
    v.x = o.x;
    v.y = o.y;
    v.width = o.width;
    v.scratch = o.scratch != 0;
    v.bypass = o.bypass != 0;
    v.hide = o.hide != 0;
    v.name = latin1(o.name, o.name_len);
    v.why = o.why;
    v.links = o.link_count;
    v.strings = o.string_count;
    v.words.reserve(o.word_count);
    for (quint32 i = 0; i < o.word_count; ++i) {
        v.words << o.words[i];
    }
    swz_class_info_t ci;
    if (v.classIndex >= 0 && swz_class_at(quint32(v.classIndex), &ci) == 0) {
        v.className = QString::fromLatin1(ci.name);
        v.makes = ci.output;
    } else {
        v.className = QStringLiteral("0x%1").arg(o.op_class, 0, 16);
    }
    return v;
}
}

Document::Document(QObject *parent)
    : QObject(parent)
{
    const KUser user;
    m_person = user.property(KUser::FullName).toString();
    if (m_person.isEmpty()) {
        m_person = user.loginName();
    }
    if (m_person.isEmpty()) {
        m_person = QStringLiteral("person");
    }
}

Document::~Document()
{
    close();
}

void Document::close()
{
    if (m_doc) {
        swz_close(m_doc);
        m_doc = nullptr;
    }
}

bool Document::open(const QByteArray &bytes, QString *refusal)
{
    swz_doc *doc = swz_open_k(reinterpret_cast<const uint8_t *>(bytes.constData()), size_t(bytes.size()));
    if (!doc) {
        *refusal = Core::said();
        return false;
    }
    close();
    m_doc = doc;
    Q_EMIT changed();
    return true;
}

bool Document::write(QByteArray *bytes, QString *refusal)
{
    uint8_t *data = nullptr;
    size_t len = 0;
    if (!m_doc || swz_write_k(m_doc, &data, &len) != 0) {
        *refusal = Core::said();
        return false;
    }
    *bytes = QByteArray(reinterpret_cast<const char *>(data), qsizetype(len));
    swz_free(data);
    return true;
}

swz_doc_info_t Document::info() const
{
    swz_doc_info_t i{};
    if (m_doc) {
        swz_doc_info(m_doc, &i);
    }
    return i;
}

int Document::pageCount() const
{
    return int(info().pages);
}

QString Document::pageName(int page) const
{
    swz_page_info_t p;
    if (!m_doc || swz_page_info(m_doc, quint32(page), &p) != 0) {
        return QString();
    }
    return latin1(p.name, p.name_len);
}

QList<OpView> Document::pageOps(int page) const
{
    QList<OpView> list;
    swz_page_info_t p;
    if (!m_doc || swz_page_info(m_doc, quint32(page), &p) != 0) {
        return list;
    }
    const quint32 n = info().ops;
    for (quint32 i = 0; i < n; ++i) {
        swz_op_info_t o;
        if (swz_op_at(m_doc, i, &o) != 0) {
            break;
        }
        // a page shows its own operators or its scratch list, as werkkzeug3 saved it
        if (o.page == quint32(page) && (o.scratch != 0) == (p.shows_scratch != 0)) {
            list << view(o);
        }
    }
    return list;
}

bool Document::op(quint32 id, OpView *out) const
{
    if (!m_doc) {
        return false;
    }
    const qint64 index = swz_op_index(m_doc, id);
    swz_op_info_t o;
    if (index < 0 || swz_op_at(m_doc, quint32(index), &o) != 0) {
        return false;
    }
    *out = view(o);
    return true;
}

QString Document::opLink(quint32 id, quint32 k) const
{
    const char *text = nullptr;
    uint32_t len = 0;
    if (!m_doc || swz_op_link(m_doc, id, k, &text, &len) != 0) {
        return QString();
    }
    return latin1(text, len);
}

QString Document::opString(quint32 id, quint32 k) const
{
    const char *text = nullptr;
    uint32_t len = 0;
    if (!m_doc || swz_op_string(m_doc, id, k, &text, &len) != 0) {
        return QString();
    }
    return latin1(text, len);
}

QList<quint32> Document::inputs(quint32 id) const
{
    QList<quint32> list;
    if (!m_doc) {
        return list;
    }
    const qint64 index = swz_op_index(m_doc, id);
    if (index < 0) {
        return list;
    }
    uint32_t ids[256];
    const uint32_t n = swz_op_inputs(m_doc, quint32(index), ids, 256);
    for (uint32_t i = 0; i < qMin<uint32_t>(n, 256); ++i) {
        list << ids[i];
    }
    return list;
}

bool Document::change(const QString &label, const std::function<bool(swz_doc *)> &body)
{
    if (!m_doc) {
        return false;
    }
    if (swz_begin(m_doc, SWZ_PERSON, m_person.toUtf8().constData(), label.toUtf8().constData()) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    if (!body(m_doc)) {
        const QString sentence = Core::said();
        swz_cancel(m_doc);
        Q_EMIT refused(sentence);
        Q_EMIT changed(); // the window shows the values as they still are
        return false;
    }
    uint32_t result = 0;
    if (swz_commit(m_doc, &result) != 0) {
        const QString sentence = Core::said();
        swz_cancel(m_doc);
        Q_EMIT refused(sentence);
        Q_EMIT changed();
        return false;
    }
    Q_EMIT changed();
    return true;
}

bool Document::undo()
{
    if (!m_doc || swz_undo(m_doc) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    Q_EMIT changed();
    return true;
}

bool Document::redo()
{
    if (!m_doc || swz_redo(m_doc) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    Q_EMIT changed();
    return true;
}

bool Document::take()
{
    if (!m_doc || swz_take(m_doc) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    Q_EMIT changed();
    return true;
}

bool Document::drop()
{
    if (!m_doc || swz_drop(m_doc) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    Q_EMIT changed();
    return true;
}

bool Document::canUndo() const
{
    if (!m_doc) {
        return false;
    }
    swz_journal_info_t j;
    swz_journal_info(m_doc, &j);
    return j.applied > 0 && j.held == 0;
}

bool Document::canRedo() const
{
    if (!m_doc) {
        return false;
    }
    swz_journal_info_t j;
    swz_journal_info(m_doc, &j);
    return j.applied < j.steps && j.held == 0;
}

bool Document::suggestionWaits() const
{
    if (!m_doc) {
        return false;
    }
    swz_journal_info_t j;
    swz_journal_info(m_doc, &j);
    return j.held != 0;
}

quint32 Document::appliedSteps() const
{
    if (!m_doc) {
        return 0;
    }
    swz_journal_info_t j;
    swz_journal_info(m_doc, &j);
    return j.applied;
}

QList<StepView> Document::journal() const
{
    QList<StepView> list;
    if (!m_doc) {
        return list;
    }
    swz_journal_info_t j;
    swz_journal_info(m_doc, &j);
    for (quint32 i = 0; i < j.steps; ++i) {
        swz_step_info_t s;
        if (swz_step_at(m_doc, i, &s) != 0) {
            break;
        }
        StepView v;
        v.partner = s.author_kind == SWZ_PARTNER;
        v.author = QString::fromUtf8(s.author, qsizetype(s.author_len));
        v.label = QString::fromUtf8(s.label, qsizetype(s.label_len));
        v.changes = s.changes;
        v.applied = s.applied != 0;
        v.waiting = j.held != 0 && i == j.applied;
        list << v;
    }
    return list;
}

bool Document::packedGraph(quint32 id, QByteArray *graph, QString *refusal) const
{
    uint8_t *bytes = nullptr;
    size_t len = 0;
    if (!m_doc || swz_graph_pack(m_doc, id, &bytes, &len) != 0) {
        *refusal = Core::said();
        return false;
    }
    *graph = QByteArray(reinterpret_cast<const char *>(bytes), qsizetype(len));
    swz_free(bytes);
    return true;
}

void Document::changedOutside()
{
    Q_EMIT changed();
}
