// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "document.h"
#include "core.h"

#include <KLocalizedString>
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
    ++m_generation;
    m_recordsTouched = false;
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

bool Document::openNew(QString *refusal)
{
    swz_doc *doc = swz_new();
    if (!doc) {
        *refusal = Core::said();
        return false;
    }
    close();
    m_doc = doc;
    Q_EMIT changed();
    return true;
}

bool Document::projectText(const QString &text, QByteArray *bytes, QString *refusal)
{
    for (const QChar ch : text) {
        if (ch.unicode() > 0xff || ch.unicode() == 0) {
            *refusal = i18nc("@info", "The text holds the character “%1”. A werkkzeug3 project keeps text as single bytes (Latin-1), which cannot hold it.", QString(ch));
            return false;
        }
    }
    *bytes = text.toLatin1();
    return true;
}

QString Document::title(const OpView &op)
{
    return op.name.isEmpty() ? op.className : i18nc("an operator's class and its name, for the journal", "%1 “%2”", op.className, op.name);
}

bool Document::packedGraphAcross(quint32 id, QByteArray *graph, QString *refusal) const
{
    uint8_t *bytes = nullptr;
    size_t len = 0;
    if (!m_doc || swz_graph_pack_across(m_doc, id, &bytes, &len) != 0) {
        *refusal = Core::said();
        return false;
    }
    *graph = QByteArray(reinterpret_cast<const char *>(bytes), qsizetype(len));
    swz_free(bytes);
    return true;
}

int Document::comparedStep() const
{
    return m_doc ? int(swz_compared_step(m_doc)) : -1;
}

QList<Touched> Document::stepOps(int step) const
{
    QList<Touched> list;
    if (!m_doc || step < 0) {
        return list;
    }
    uint32_t ids[64], kinds[64];
    const int64_t n = swz_step_ops(m_doc, quint32(step), ids, kinds, 64);
    for (int64_t i = 0; i < qMin<int64_t>(n, 64); ++i) {
        list << Touched{ids[i], int(kinds[i])};
    }
    return list;
}

PlaceTrial Document::tryPlace(quint32 id, quint32 opClass, int page, int x, int y, int width) const
{
    PlaceTrial t;
    if (!m_doc) {
        return t;
    }
    swz_place_check_t c;
    if (swz_place_check(m_doc, id, opClass, quint32(page), x, y, width, &c) != 0) {
        t.refusal = Core::said();
        return t;
    }
    t.allowed = true;
    t.why = c.why;
    t.inputs = c.inputs;
    t.takers = c.takers;
    t.newlyMarked = c.newly_marked;
    t.newlyCleared = c.newly_cleared;
    for (quint32 i = 0; i < qMin<quint32>(c.inputs, 8); ++i) {
        t.inputIds << c.input_ids[i];
    }
    for (quint32 i = 0; i < qMin<quint32>(c.takers, 8); ++i) {
        t.takerIds << c.taker_ids[i];
    }
    for (quint32 i = 0; i < qMin<quint32>(c.newly_marked, 8); ++i) {
        t.markedIds << c.marked_ids[i];
    }
    return t;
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

QStringList Document::namedOperators() const
{
    QStringList names;
    const quint32 n = info().ops;
    for (quint32 i = 0; i < n; ++i) {
        swz_op_info_t o;
        if (swz_op_at(m_doc, i, &o) == 0 && o.name_len != 0) {
            names << latin1(o.name, o.name_len);
        }
    }
    names.sort();
    names.removeDuplicates();
    return names;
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

bool Document::fittedRelief(quint32 picture, quint32 *relief, int levels[3]) const
{
    float lv[3] = {0, 0, 0};
    quint32 r = 0;
    if (!m_doc || picture == 0 || swz_fitted_relief(m_doc, picture, &r, lv) != 0) {
        return false;
    }
    *relief = r;
    for (int k = 0; k < 3; ++k) {
        levels[k] = qRound(lv[k]);
    }
    return true;
}

StereoView Document::stereo() const
{
    StereoView v;
    if (!m_doc) {
        return v;
    }
    swz_stereo_t st;
    swz_stereo(m_doc, &st);
    v.kind = int(st.kind);
    v.first = st.first;
    v.second = st.second;
    v.luma = st.luma != 0;
    v.edgeCut = st.edge_cut != 0;
    v.behind = double(st.behind);
    v.front = double(st.front);
    v.deepest = int(st.deepest);
    v.surface = int(st.surface);
    v.highest = int(st.highest);
    v.source = QString::fromUtf8(st.source, qsizetype(st.source_len));
    return v;
}

bool Document::setStereo(const StereoView &v, const QString &label)
{
    const QByteArray source = v.source.toUtf8();
    return change(label, [&](swz_doc *d) {
        swz_stereo_t st{};
        st.kind = quint32(v.kind);
        st.first = v.first;
        st.second = v.second;
        st.luma = v.luma;
        st.edge_cut = v.edgeCut;
        st.behind = float(v.behind);
        st.front = float(v.front);
        st.deepest = quint32(v.deepest);
        st.surface = quint32(v.surface);
        st.highest = quint32(v.highest);
        st.source = source.constData();
        st.source_len = quint32(source.size());
        return swz_set_stereo(d, &st) == 0;
    });
}

bool Document::materialJob(quint32 id, int shape, bool twoCameras, int eyeWidth, int eyeHeight, double yaw, double pitch, QByteArray *job, QString *refusal) const
{
    swz_material_t view{};
    view.shape = quint32(shape);
    view.two_cameras = twoCameras ? 1 : 0;
    view.eye_width = quint32(eyeWidth);
    view.height = quint32(eyeHeight);
    view.yaw = float(yaw);
    view.pitch = float(pitch);
    view.relief = 0.06f; // the relief's deepest point, in parts of the object's radius
    view.repeats = 1;
    view.quality = 2;
    uint8_t *bytes = nullptr;
    size_t len = 0;
    if (!m_doc || swz_material_job(m_doc, id, &view, &bytes, &len) != 0) {
        *refusal = Core::said();
        return false;
    }
    *job = QByteArray(reinterpret_cast<const char *>(bytes), qsizetype(len));
    swz_free(bytes);
    return true;
}

int Document::bits() const
{
    return m_doc ? int(swz_bits(m_doc)) : 8;
}

bool Document::setBits(int bits, const QString &label)
{
    return change(label, [bits](swz_doc *d) {
        return swz_set_bits(d, quint32(bits)) == 0;
    });
}

bool Document::stereoJob(quint32 eyeWidth, QByteArray *job, QString *refusal) const
{
    uint8_t *bytes = nullptr;
    size_t len = 0;
    if (!m_doc || swz_stereo_job(m_doc, eyeWidth, &bytes, &len) != 0) {
        *refusal = Core::said();
        return false;
    }
    *job = QByteArray(reinterpret_cast<const char *>(bytes), qsizetype(len));
    swz_free(bytes);
    return true;
}

QList<DocFontView> Document::fonts() const
{
    QList<DocFontView> all;
    if (!m_doc) {
        return all;
    }
    auto text = [](const swz_text_t &t) {
        return QString::fromUtf8(t.text, qsizetype(t.len));
    };
    const uint32_t n = swz_doc_font_count(m_doc);
    for (uint32_t i = 0; i < n; ++i) {
        swz_doc_font_t f;
        if (swz_doc_font(m_doc, i, &f) != 0) {
            continue;
        }
        DocFontView v;
        v.key = text(f.key);
        v.family = text(f.family);
        v.style = text(f.style);
        v.version = text(f.version);
        v.postscript = text(f.postscript);
        v.sha256 = text(f.sha256);
        v.licence = text(f.licence);
        v.file = text(f.file);
        v.designer = text(f.designer);
        v.copyright = text(f.copyright);
        v.licenceUrl = text(f.licence_url);
        v.hereVersion = text(f.here_version);
        v.state = int(f.state);
        v.recorded = f.recorded != 0;
        v.uses = f.uses;
        all << v;
    }
    return all;
}

bool Document::replaceFont(const QString &from, const QString &to, const QString &label)
{
    const QByteArray a = from.toUtf8(), b = to.toUtf8();
    return change(label, [&](swz_doc *d) {
        uint32_t changed = 0;
        return swz_replace_font(d, a.constData(), uint32_t(a.size()), b.constData(), uint32_t(b.size()), &changed) == 0;
    });
}

bool Document::takeFont(const QString &key)
{
    if (!m_doc) {
        return false;
    }
    const QByteArray k = key.toUtf8();
    if (swz_take_font(m_doc, k.constData(), uint32_t(k.size())) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    m_recordsTouched = true;
    Q_EMIT changed();
    return true;
}

bool Document::placeSeed(quint32 fontIndex, quint32 character, const QString &name, const QString &label, quint32 *root, quint32 *bytes)
{
    if (!m_doc) {
        return false;
    }
    QByteArray pageName;
    QString refusal;
    if (!projectText(name, &pageName, &refusal)) {
        Q_EMIT refused(refusal);
        return false;
    }
    char *script = nullptr;
    size_t length = 0;
    uint32_t cost = 0;
    if (swz_seed_script(fontIndex, character, 0.75f, 1, 512, &script, &length, &cost) != 0) {
        Q_EMIT refused(Core::said());
        return false;
    }
    uint32_t id = 0;
    const bool placed = change(label, [&](swz_doc *d) {
        uint32_t page = 0;
        return swz_add_page(d, pageName.constData(), uint32_t(pageName.size()), &page) == 0
            && swz_place_procedure(d, page, pageName.constData(), uint32_t(pageName.size()), script, length, 0, &id) == 0;
    });
    swz_free(script);
    if (placed) {
        *root = id;
        *bytes = cost;
    }
    return placed;
}
