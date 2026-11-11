// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "parampanel.h"
#include "core.h"

#include <KColorButton>
#include <KLocalizedString>
#include <KMessageWidget>
#include <QCheckBox>
#include <QComboBox>
#include <QDoubleSpinBox>
#include <QFormLayout>
#include <QGridLayout>
#include <QHBoxLayout>
#include <QInputDialog>
#include <QLabel>
#include <QLineEdit>
#include <QSignalBlocker>
#include <QSpinBox>
#include <QToolButton>
#include <cmath>
#include <cstring>

#include <stereo_werkkzeug_front.h>

namespace
{
float asFloat(quint32 w)
{
    float f;
    std::memcpy(&f, &w, 4);
    return f;
}

quint32 asWord(float f)
{
    quint32 w;
    std::memcpy(&w, &f, 4);
    return w;
}

}

ParamPanel::ParamPanel(Document *doc, QWidget *parent)
    : QScrollArea(parent)
    , m_doc(doc)
{
    setWidgetResizable(true);
    setFrameShape(QFrame::NoFrame);
    connect(doc, &Document::changed, this, &ParamPanel::refresh);
    rebuild();
}

void ParamPanel::setOperator(quint32 id)
{
    m_id = id;
    rebuild();
}

QString ParamPanel::title(const OpView &op) const
{
    return Document::title(op);
}

bool ParamPanel::setWord(quint32 word, quint32 value, const QString &label)
{
    OpView op;
    if (!m_doc->op(m_id, &op) || word >= quint32(op.words.size()) || op.words[word] == value) {
        return false;
    }
    const quint32 id = m_id;
    return m_doc->change(i18nc("a step in the journal: parameter, operator", "Change %1 of %2", label, title(op)), [id, word, value](swz_doc *d) {
        return swz_set_words(d, id, word, &value, 1) == 0;
    });
}

void ParamPanel::refresh()
{
    OpView op;
    const bool there = m_id != 0 && m_doc->op(m_id, &op);
    if (!there || op.classIndex != m_classIndex || op.words.size() != m_words) {
        rebuild();
        return;
    }
    for (const auto &update : std::as_const(m_updaters)) {
        update(op);
    }
}

QWidget *ParamPanel::fieldWidget(const OpView &op, quint32 f, const QString &lineLabel)
{
    swz_field_t fd;
    if (swz_panel_field(quint32(op.classIndex), f, &fd) != 0) {
        return nullptr;
    }
    const quint32 word = fd.word;
    const bool wordField = fd.kind <= SWZ_FIELD_BITS;
    if (wordField && word >= quint32(op.words.size())) {
        auto *missing = new QLabel(i18nc("@info a parameter the saved operator does not have", "Not in this operator: it was saved with fewer parameter words."), m_body);
        missing->setEnabled(false);
        return missing;
    }
    switch (fd.kind) {
    case SWZ_FIELD_WHOLE: {
        auto *spin = new QSpinBox(m_body);
        spin->setKeyboardTracking(false);
        spin->setRange(std::isfinite(fd.min) ? int(fd.min) : INT_MIN, std::isfinite(fd.max) ? int(fd.max) : INT_MAX);
        if (std::isfinite(fd.step) && fd.step >= 1) {
            spin->setSingleStep(int(fd.step));
        }
        spin->setAccessibleName(lineLabel);
        connect(spin, &QSpinBox::valueChanged, this, [this, word, lineLabel](int v) {
            setWord(word, quint32(v), lineLabel);
        });
        m_updaters << [spin, word](const OpView &o) {
            const QSignalBlocker b(spin);
            spin->setValue(qint32(o.words[word]));
        };
        return spin;
    }
    case SWZ_FIELD_DECIMAL: {
        auto *spin = new QDoubleSpinBox(m_body);
        spin->setKeyboardTracking(false);
        spin->setDecimals(5);
        spin->setRange(std::isfinite(fd.min) ? fd.min : -1e9, std::isfinite(fd.max) ? fd.max : 1e9);
        spin->setSingleStep(std::isfinite(fd.step) && fd.step > 0 ? fd.step : 0.01);
        spin->setAccessibleName(lineLabel);
        connect(spin, &QDoubleSpinBox::valueChanged, this, [this, word, lineLabel](double v) {
            setWord(word, asWord(float(v)), lineLabel);
        });
        m_updaters << [spin, word](const OpView &o) {
            const QSignalBlocker b(spin);
            spin->setValue(double(asFloat(o.words[word])));
        };
        return spin;
    }
    case SWZ_FIELD_COLOUR: {
        auto *button = new KColorButton(m_body);
        button->setAlphaChannelEnabled(true);
        button->setAccessibleName(lineLabel);
        connect(button, &KColorButton::changed, this, [this, word, lineLabel](const QColor &c) {
            setWord(word, quint32(c.alpha()) << 24 | quint32(c.red()) << 16 | quint32(c.green()) << 8 | quint32(c.blue()), lineLabel);
        });
        m_updaters << [button, word](const OpView &o) {
            const QSignalBlocker b(button);
            const quint32 w = o.words[word];
            button->setColor(QColor(int(w >> 16 & 255), int(w >> 8 & 255), int(w & 255), int(w >> 24)));
        };
        return button;
    }
    case SWZ_FIELD_CHOICE: {
        auto *combo = new QComboBox(m_body);
        combo->setAccessibleName(lineLabel);
        const quint32 mask = (fd.bits >= 32 ? 0xffffffffu : (1u << fd.bits) - 1u) << fd.shift;
        const quint32 shift = fd.shift;
        for (quint32 n = 0; n < fd.choices; ++n) {
            const char *text = nullptr;
            uint32_t len = 0, value = 0;
            if (swz_panel_choice(quint32(op.classIndex), f, n, &text, &len, &value) == 0 && len != 0) {
                combo->addItem(QString::fromLatin1(text, qsizetype(len)), value); // werkkzeug3's own names
            }
        }
        connect(combo, &QComboBox::activated, this, [this, combo, word, mask, shift, lineLabel](int index) {
            OpView now;
            if (m_doc->op(m_id, &now) && word < quint32(now.words.size())) {
                setWord(word, (now.words[word] & ~mask) | (combo->itemData(index).toUInt() << shift & mask), lineLabel);
            }
        });
        m_updaters << [combo, word, mask, shift](const OpView &o) {
            const QSignalBlocker b(combo);
            const quint32 v = (o.words[word] & mask) >> shift;
            int at = combo->findData(v);
            if (at < 0) { // a value werkkzeug3's panel has no name for: shown as it is
                combo->addItem(QString::number(v), v);
                at = combo->count() - 1;
            }
            combo->setCurrentIndex(at);
        };
        return combo;
    }
    case SWZ_FIELD_TOGGLE: {
        QString text;
        const char *name = nullptr;
        uint32_t len = 0, value = 0;
        if (fd.choices >= 2 && swz_panel_choice(quint32(op.classIndex), f, 1, &name, &len, &value) == 0) {
            text = QString::fromLatin1(name, qsizetype(len));
        }
        auto *box = new QCheckBox(text, m_body);
        box->setAccessibleName(text.isEmpty() ? lineLabel : text);
        const quint32 bit = 1u << fd.shift;
        const QString label = text.isEmpty() ? lineLabel : text;
        connect(box, &QCheckBox::clicked, this, [this, word, bit, label](bool on) {
            OpView now;
            if (m_doc->op(m_id, &now) && word < quint32(now.words.size())) {
                setWord(word, on ? now.words[word] | bit : now.words[word] & ~bit, label);
            }
        });
        m_updaters << [box, word, bit](const OpView &o) {
            const QSignalBlocker b(box);
            box->setChecked((o.words[word] & bit) != 0);
        };
        return box;
    }
    case SWZ_FIELD_BITS: {
        auto *row = new QWidget(m_body);
        auto *grid = new QGridLayout(row);
        grid->setContentsMargins(0, 0, 0, 0);
        grid->setSpacing(1);
        for (quint32 i = 0; i < fd.bits; ++i) {
            QString letter;
            const char *name = nullptr;
            uint32_t len = 0, value = 0;
            if (swz_panel_choice(quint32(op.classIndex), f, i / 8, &name, &len, &value) == 0) {
                letter = QString::fromLatin1(name, qsizetype(len));
            }
            auto *bitButton = new QToolButton(row);
            bitButton->setCheckable(true);
            bitButton->setText(letter + QString::number(i % 8));
            const quint32 bit = 1u << i;
            connect(bitButton, &QToolButton::clicked, this, [this, word, bit, lineLabel](bool on) {
                OpView now;
                if (m_doc->op(m_id, &now) && word < quint32(now.words.size())) {
                    setWord(word, on ? now.words[word] | bit : now.words[word] & ~bit, lineLabel);
                }
            });
            m_updaters << [bitButton, word, bit](const OpView &o) {
                const QSignalBlocker b(bitButton);
                bitButton->setChecked((o.words[word] & bit) != 0);
            };
            grid->addWidget(bitButton, int(i / 8), int(i % 8));
        }
        return row;
    }
    case SWZ_FIELD_LINK:
    case SWZ_FIELD_STRING: {
        const bool link = fd.kind == SWZ_FIELD_LINK;
        if (word >= (link ? op.links : op.strings)) {
            auto *missing = new QLabel(i18nc("@info a link or text the saved operator does not have", "Not in this operator."), m_body);
            missing->setEnabled(false);
            return missing;
        }
        auto *edit = new QLineEdit(m_body);
        edit->setAccessibleName(lineLabel);
        connect(edit, &QLineEdit::editingFinished, this, [this, edit, word, link, lineLabel] {
            OpView now;
            if (!m_doc->op(m_id, &now)) {
                return;
            }
            const QString old = link ? m_doc->opLink(m_id, word) : m_doc->opString(m_id, word);
            if (edit->text() == old) {
                return;
            }
            QByteArray bytes;
            QString refusal;
            if (!Document::projectText(edit->text(), &bytes, &refusal)) {
                Q_EMIT m_doc->refused(refusal);
                edit->setText(old);
                return;
            }
            const quint32 id = m_id;
            m_doc->change(i18nc("a step in the journal: parameter, operator", "Change %1 of %2", lineLabel, title(now)), [id, word, link, bytes](swz_doc *d) {
                return (link ? swz_set_link(d, id, word, bytes.constData(), uint32_t(bytes.size())) : swz_set_string(d, id, word, bytes.constData(), uint32_t(bytes.size()))) == 0;
            });
        });
        m_updaters << [this, edit, word, link](const OpView &o) {
            const QSignalBlocker b(edit);
            const QString text = link ? m_doc->opLink(o.id, word) : m_doc->opString(o.id, word);
            if (edit->text() != text) {
                edit->setText(text);
            }
        };
        if (!link) {
            return edit;
        }
        // a link names another operator: chosen from the project's named operators, or taken away
        edit->setObjectName(QStringLiteral("link_%1").arg(word));
        auto *row = new QWidget(m_body);
        auto *h = new QHBoxLayout(row);
        h->setContentsMargins(0, 0, 0, 0);
        h->addWidget(edit, 1);
        auto *choose = new QToolButton(row);
        choose->setObjectName(QStringLiteral("linkChoose_%1").arg(word));
        choose->setIcon(QIcon::fromTheme(QStringLiteral("insert-link")));
        choose->setToolTip(i18nc("@info:tooltip", "Link to a named operator of the project"));
        choose->setAccessibleName(i18nc("@info accessible name, %1 a parameter", "Choose the operator for %1", lineLabel));
        auto *unlink = new QToolButton(row);
        unlink->setObjectName(QStringLiteral("linkClear_%1").arg(word));
        unlink->setIcon(QIcon::fromTheme(QStringLiteral("remove-link")));
        unlink->setToolTip(i18nc("@info:tooltip", "Take the link away"));
        unlink->setAccessibleName(i18nc("@info accessible name, %1 a parameter", "Take the link away from %1", lineLabel));
        h->addWidget(choose);
        h->addWidget(unlink);
        auto setLink = [this, word, lineLabel](const QString &name) {
            OpView now;
            if (!m_doc->op(m_id, &now) || m_doc->opLink(m_id, word) == name) {
                return;
            }
            QByteArray bytes;
            QString refusal;
            if (!Document::projectText(name, &bytes, &refusal)) {
                Q_EMIT m_doc->refused(refusal);
                return;
            }
            const quint32 id = m_id;
            const QString label = name.isEmpty() ? i18nc("a step in the journal: parameter, operator", "Take the link %1 from %2", lineLabel, title(now))
                                                 : i18nc("a step in the journal: parameter, operator, the linked operator's name", "Link %1 of %2 to “%3”", lineLabel, title(now), name);
            m_doc->change(label, [id, word, bytes](swz_doc *d) {
                return swz_set_link(d, id, word, bytes.constData(), uint32_t(bytes.size())) == 0;
            });
        };
        connect(unlink, &QToolButton::clicked, this, [setLink] {
            setLink(QString());
        });
        connect(choose, &QToolButton::clicked, this, [this, setLink, word, lineLabel] {
            const QStringList names = m_doc->namedOperators();
            if (names.isEmpty()) {
                Q_EMIT m_doc->refused(i18nc("@info", "No operator of the project has a name yet, so there is nothing to link to. Name an operator first."));
                return;
            }
            bool ok = false;
            const QString now = m_doc->opLink(m_id, word);
            const QString name = QInputDialog::getItem(this, i18nc("@title:window", "Link to an Operator"), i18nc("@label:listbox %1 a parameter", "%1 takes the operator named:", lineLabel), names, qMax(0, int(names.indexOf(now))), false, &ok);
            if (ok) {
                setLink(name);
            }
        });
        return row;
    }
    default: {
        auto *note = new QLabel(i18nc("@info a line of werkkzeug3's panel this version only names", "Not edited in this version."), m_body);
        note->setEnabled(false);
        return note;
    }
    }
}

void ParamPanel::rebuild()
{
    m_updaters.clear();
    m_body = new QWidget(this);
    auto *form = new QFormLayout(m_body);
    OpView op;
    const bool there = m_id != 0 && m_doc->op(m_id, &op);
    m_classIndex = there ? op.classIndex : -2;
    m_words = there ? op.words.size() : -1;
    if (!there) {
        auto *hint = new QLabel(m_doc->isOpen() ? i18nc("@info", "Select an operator on the page to see its parameters.") : i18nc("@info", "Start a new project or open a werkkzeug3 project to begin."), m_body);
        hint->setWordWrap(true);
        hint->setEnabled(false);
        form->addRow(hint);
        setWidget(m_body);
        return;
    }
    auto *head = new QLabel(m_body);
    head->setObjectName(QStringLiteral("panelClass"));
    QFont big = head->font();
    big.setBold(true);
    big.setPointSizeF(big.pointSizeF() * 1.2);
    head->setFont(big);
    head->setText(op.className); // werkkzeug3's own name of the class
    form->addRow(head);
    if (op.why != 0) {
        auto *note = new KMessageWidget(i18nc("@info %1 is the reason, a sentence", "The editor's rules do not draw this operator: %1.", Core::why(op.why)), m_body);
        note->setMessageType(KMessageWidget::Warning);
        note->setCloseButtonVisible(false);
        note->setWordWrap(true);
        form->addRow(note);
    }
    auto *name = new QLineEdit(m_body);
    name->setObjectName(QStringLiteral("panelName"));
    connect(name, &QLineEdit::editingFinished, this, [this, name] {
        OpView now;
        if (!m_doc->op(m_id, &now) || name->text() == now.name) {
            return;
        }
        QByteArray bytes;
        QString refusal;
        if (!Document::projectText(name->text(), &bytes, &refusal)) {
            Q_EMIT m_doc->refused(refusal);
            name->setText(now.name);
            return;
        }
        const quint32 id = m_id;
        m_doc->change(i18nc("a step in the journal: the operator", "Name %1", title(now)), [id, bytes](swz_doc *d) {
            return swz_set_name(d, id, bytes.constData(), uint32_t(bytes.size())) == 0;
        });
    });
    m_updaters << [name](const OpView &o) {
        const QSignalBlocker b(name);
        if (name->text() != o.name) {
            name->setText(o.name);
        }
    };
    form->addRow(i18nc("@label:textbox the operator's name", "Name:"), name);

    if (op.classIndex >= 0) {
        const quint32 lines = swz_panel_lines(quint32(op.classIndex));
        for (quint32 k = 0; k < lines; ++k) {
            swz_panel_line_t line;
            if (swz_panel_line(quint32(op.classIndex), k, &line) != 0) {
                continue;
            }
            const QString label = QString::fromLatin1(line.label); // the panel's own name
            if (line.kind == SWZ_PARAM_GROUP) {
                auto *group = new QLabel(label, m_body);
                QFont bold = group->font();
                bold.setBold(true);
                group->setFont(bold);
                form->addRow(group);
                continue;
            }
            auto *cell = new QWidget(m_body);
            auto *grid = new QGridLayout(cell);
            grid->setContentsMargins(0, 0, 0, 0);
            const int perRow = line.field_count > 4 ? 2 : int(qMax<quint32>(line.field_count, 1));
            for (quint32 i = 0; i < line.field_count; ++i) {
                if (QWidget *w = fieldWidget(op, line.first_field + i, label)) {
                    w->setObjectName(QStringLiteral("field_%1_%2").arg(label).arg(i));
                    grid->addWidget(w, int(i) / perRow, int(i) % perRow);
                }
            }
            form->addRow(i18nc("@label a parameter's name, as werkkzeug3 writes it, before its value", "%1:", label), cell);
        }
    } else {
        auto *unknown = new QLabel(i18nc("@info", "This operator's class is not one of werkkzeug3's table; its parameters are kept as they are."), m_body);
        unknown->setWordWrap(true);
        form->addRow(unknown);
    }
    for (const auto &update : std::as_const(m_updaters)) {
        update(op);
    }
    setWidget(m_body);
}
