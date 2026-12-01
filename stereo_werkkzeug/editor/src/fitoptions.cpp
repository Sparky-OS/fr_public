// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "fitoptions.h"

#include <KLocalizedString>
#include <QCheckBox>
#include <QComboBox>
#include <QDialogButtonBox>
#include <QDoubleSpinBox>
#include <QFormLayout>
#include <QGroupBox>
#include <QLabel>
#include <QVBoxLayout>

QStringList FitOptions::arguments() const
{
    QStringList a;
    if (!under.isEmpty()) {
        a << QStringLiteral("--layers") << under + QLatin1Char(',') + procedures << QStringLiteral("--mask") << laidBy << QStringLiteral("--amount") << QString::number(amount, 'f', 3);
    } else if (procedures != QLatin1String("1")) {
        a << QStringLiteral("--procedures") << procedures;
    }
    if (seam != QLatin1String("smooth")) {
        a << QStringLiteral("--seam") << seam;
    }
    if (qAbs(overlap - 0.125) > 1e-9) {
        a << QStringLiteral("--overlap") << QString::number(overlap, 'f', 3);
    }
    // the tone between tiles is sent only when the picture is cut into tiles (swz-fit refuses it for one procedure)
    if (tiled() && tileTone != tileToneDefault()) {
        a << QStringLiteral("--tile-tone") << tileTone;
    }
    if (tiled() && joinTone != joinToneDefault()) {
        a << QStringLiteral("--join-tone") << joinTone;
    }
    if (kind != QLatin1String("none")) {
        a << QStringLiteral("--kind") << kind;
    }
    if (sevenBands) {
        a << QStringLiteral("--option") << QStringLiteral("bands=7");
    }
    if (jointsAsRead) {
        a << QStringLiteral("--option") << QStringLiteral("jointwarp=keep");
    }
    if (!asks.isEmpty()) {
        a << QStringLiteral("--option") << QStringLiteral("on=") + asks.join(QLatin1Char(','));
    }
    if (glyphSeeds) {
        // which fonts, and where their glyphs' shapes are kept, is added where the fit is started (FitRun)
        a << QStringLiteral("--glyphs") << QStringLiteral("fitter");
    }
    return a;
}

bool FitOptions::tiled() const
{
    return procedures != QLatin1String("1") || (!under.isEmpty() && under != QLatin1String("1"));
}

static QString countSaid(const QString &count)
{
    if (count == QLatin1String("4")) {
        return i18nc("@info how many procedures a picture gets", "four procedures, one for each quarter");
    }
    if (count == QLatin1String("4x2")) {
        return i18nc("@info", "eight procedures, four across and two down");
    }
    if (count == QLatin1String("2x4")) {
        return i18nc("@info", "eight procedures, two across and four down");
    }
    if (count == QLatin1String("16")) {
        return i18nc("@info", "sixteen procedures, four across and four down");
    }
    if (count == QLatin1String("8x4")) {
        return i18nc("@info", "thirty-two procedures, eight across and four down");
    }
    if (count == QLatin1String("4x8")) {
        return i18nc("@info", "thirty-two procedures, four across and eight down");
    }
    return i18nc("@info", "one procedure for the whole picture");
}

QString FitOptions::said() const
{
    QString text = under.isEmpty() ? i18nc("@info %1 is a count such as 'four procedures, one for each quarter'", "The picture gets %1.", countSaid(procedures))
                                   : i18nc("@info %1 and %2 are counts such as 'one procedure for the whole picture'", "The picture gets %1, laid over %2.", countSaid(procedures), countSaid(under));
    const int more = (seam != QLatin1String("smooth")) + (qAbs(overlap - 0.125) > 1e-9) + sevenBands + jointsAsRead + int(asks.size())
        + (tiled() && tileTone != tileToneDefault()) + (tiled() && joinTone != joinToneDefault());
    if (more > 0) {
        text += QLatin1Char(' ') + i18nc("@info %1 is a number", "Choices that are not as the fitter starts: %1.", more);
    }
    if (glyphSeeds) {
        text += QLatin1Char(' ') + i18nc("@info", "The fitter may place glyph seeds by itself.");
    }
    if (kind == QLatin1String("bark")) {
        text += QLatin1Char(' ') + i18nc("@info", "The picture shows bark: its fissures sink and its knots stand out.");
    } else if (kind == QLatin1String("brick")) {
        text += QLatin1Char(' ') + i18nc("@info", "The picture shows a brick wall: the bricks stand out over the mortar.");
    }
    return text;
}

QStringList FitOptions::fromPartner(const char *args, quint32 len)
{
    QStringList a;
    quint32 at = 0;
    while (at < len) {
        const QByteArray word(args + at);
        a << QString::fromLatin1(word);
        at += quint32(word.size()) + 1;
    }
    return a;
}

static void addCounts(QComboBox *box, bool withNone)
{
    if (withNone) {
        box->addItem(i18nc("@item:inlistbox nothing is laid underneath", "Nothing"), QString());
    }
    box->addItem(i18nc("@item:inlistbox procedures for one picture", "One procedure"), QStringLiteral("1"));
    box->addItem(i18nc("@item:inlistbox", "Four procedures"), QStringLiteral("4"));
    box->addItem(i18nc("@item:inlistbox", "Eight, four across"), QStringLiteral("4x2"));
    box->addItem(i18nc("@item:inlistbox", "Eight, two across"), QStringLiteral("2x4"));
    box->addItem(i18nc("@item:inlistbox", "Sixteen procedures"), QStringLiteral("16"));
    box->addItem(i18nc("@item:inlistbox", "Thirty-two, eight across"), QStringLiteral("8x4"));
    box->addItem(i18nc("@item:inlistbox", "Thirty-two, four across"), QStringLiteral("4x8"));
}

FitOptionsDialog::FitOptionsDialog(const FitOptions &o, QWidget *parent)
    : QDialog(parent)
{
    setObjectName(QStringLiteral("fitOptionsDialog"));
    setWindowTitle(i18nc("@title:window", "How to Fit the Picture"));
    auto *layout = new QVBoxLayout(this);
    auto *lead = new QLabel(i18nc("@info", "Where a picture's detail is too fine for one procedure, give it four: each quarter gets a simple procedure of its own. Where four are not enough, eight, then sixteen, then thirty-two. Results can also be laid over each other. Every choice starts as the fitter itself starts."), this);
    lead->setWordWrap(true);
    layout->addWidget(lead);
    auto *form = new QFormLayout;
    m_procedures = new QComboBox(this);
    m_procedures->setObjectName(QStringLiteral("fitProcedures"));
    addCounts(m_procedures, false);
    m_procedures->setToolTip(i18nc("@info:tooltip", "How many procedures the picture gets. With more than one, the picture is cut into tiles and each tile is fitted as a picture of its own; the tiles' procedures are then laid together."));
    form->addRow(i18nc("@label:listbox", "Procedures for the picture:"), m_procedures);
    m_seam = new QComboBox(this);
    m_seam->setObjectName(QStringLiteral("fitSeam"));
    m_seam->addItem(i18nc("@item:inlistbox how tiles meet", "Smooth (the coarse colour runs through)"), QStringLiteral("smooth"));
    m_seam->addItem(i18nc("@item:inlistbox", "Keep (mixed, the detail keeps its contrast)"), QStringLiteral("keep"));
    m_seam->addItem(i18nc("@item:inlistbox", "Mix (mixed across a band)"), QStringLiteral("mix"));
    m_seam->addItem(i18nc("@item:inlistbox", "Cut (each tile up to its border)"), QStringLiteral("cut"));
    form->addRow(i18nc("@label:listbox", "Where tiles meet:"), m_seam);
    m_overlap = new QDoubleSpinBox(this);
    m_overlap->setObjectName(QStringLiteral("fitOverlap"));
    m_overlap->setRange(0, 0.5);
    m_overlap->setSingleStep(0.025);
    m_overlap->setDecimals(3);
    m_overlap->setToolTip(i18nc("@info:tooltip", "Each tile is fitted together with this much of its neighbours' own pixels on every side, a part of the tile, so that where two tiles meet, both procedures were fitted to the same pixels. 0 fits each tile on its own pixels alone, as before. The fitter starts at 0.125."));
    form->addRow(i18nc("@label:spinbox a part of a tile, 0 to 0.5", "Neighbours' margin (part of a tile):"), m_overlap);
    // row 1022, continuation 4: the tone between tiles, two choices that can be taken alone or together
    m_tileTone = new QComboBox(this);
    m_tileTone->setObjectName(QStringLiteral("fitTileTone"));
    m_tileTone->addItem(i18nc("@item:inlistbox who draws a tile's tone", "Its own procedure, at every size"), QStringLiteral("own"));
    m_tileTone->addItem(i18nc("@item:inlistbox", "The join, at the tile's size and above"), QStringLiteral("join"));
    m_tileTone->setToolTip(i18nc("@info:tooltip", "Each tile's procedure draws the picture's tone at every size, or leaves the tone at the tile's size and above to the join, which lays it as one field across the borders where tiles meet smoothly. The second takes away patches half a tile wide that meet nothing at a border; the detail inside a tile is drawn as before."));
    form->addRow(i18nc("@label:listbox", "A tile's tone is drawn by:"), m_tileTone);
    m_joinTone = new QComboBox(this);
    m_joinTone->setObjectName(QStringLiteral("fitJoinTone"));
    m_joinTone->addItem(i18nc("@item:inlistbox", "The photograph"), QStringLiteral("photograph"));
    m_joinTone->addItem(i18nc("@item:inlistbox which mean colour the join lays for each tile", "The tiles' own procedures"), QStringLiteral("tiles"));
    m_joinTone->setToolTip(i18nc("@info:tooltip", "The mean colour the join lays for each tile: the one the tile's procedure draws, or the mean of the tile's own pixels in the photograph. With the photograph, each tile's colour is moved to where the photograph has it, so a tile whose procedure drew its colour off no longer stands out; the detail inside a tile is drawn as before."));
    form->addRow(i18nc("@label:listbox", "Each tile's mean colour comes from:"), m_joinTone);
    m_under = new QComboBox(this);
    m_under->setObjectName(QStringLiteral("fitUnder"));
    addCounts(m_under, true);
    m_under->setToolTip(i18nc("@info:tooltip", "Another result of the same picture laid underneath: the result above lies over it, in the picture and in the relief."));
    form->addRow(i18nc("@label:listbox", "Laid over:"), m_under);
    m_laidBy = new QComboBox(this);
    m_laidBy->setObjectName(QStringLiteral("fitLaidBy"));
    m_laidBy->addItem(i18nc("@item:inlistbox how the upper result is laid over the lower", "Everywhere, by the amount"), QStringLiteral("alpha"));
    m_laidBy->addItem(i18nc("@item:inlistbox", "Where it stands high"), QStringLiteral("height"));
    m_laidBy->addItem(i18nc("@item:inlistbox", "Its dark marks"), QStringLiteral("dark"));
    m_laidBy->addItem(i18nc("@item:inlistbox", "Its light ink"), QStringLiteral("light"));
    form->addRow(i18nc("@label:listbox", "The upper result shows:"), m_laidBy);
    m_amount = new QDoubleSpinBox(this);
    m_amount->setObjectName(QStringLiteral("fitAmount"));
    m_amount->setRange(0, 1);
    m_amount->setSingleStep(0.05);
    m_amount->setDecimals(2);
    form->addRow(i18nc("@label:spinbox how strongly the upper result is laid over the lower, 0 to 1", "Amount:"), m_amount);
    m_bands = new QComboBox(this);
    m_bands->setObjectName(QStringLiteral("fitBands"));
    m_bands->addItem(i18nc("@item:inlistbox the sizes of noise the fitter reads", "Every size, down to the largest patches"), false);
    m_bands->addItem(i18nc("@item:inlistbox", "The seven finest sizes only"), true);
    form->addRow(i18nc("@label:listbox", "Noise is read on:"), m_bands);
    m_joints = new QComboBox(this);
    m_joints->setObjectName(QStringLiteral("fitJoints"));
    m_joints->addItem(i18nc("@item:inlistbox how thin joints between tiles or bricks are drawn", "Straight (no wider wobble than a quarter of the joint)"), false);
    m_joints->addItem(i18nc("@item:inlistbox", "As the fitter reads their wobble"), true);
    form->addRow(i18nc("@label:listbox", "Thin joints:"), m_joints);
    m_glyphSeeds = new QComboBox(this);
    m_glyphSeeds->setObjectName(QStringLiteral("fitGlyphSeeds"));
    m_glyphSeeds->addItem(i18nc("@item:inlistbox who places glyph seeds in a fit", "Nobody (the fit as it always was)"), false);
    m_glyphSeeds->addItem(i18nc("@item:inlistbox", "The fitter, by itself"), true);
    m_glyphSeeds->setToolTip(i18nc("@info:tooltip", "A glyph of a font is a small, exact drawing that a procedure calls in a few bytes. With “The fitter, by itself”, the fitter lays the ink of the picture, or of each of its tiles, over the glyphs of this machine's fonts, and where a glyph lies over it, tries a procedure with that glyph as its seed. A tile keeps that procedure only when it draws closer to the tile's own pixels than the procedure without a seed. The glyph is chosen from the pixels alone. The first such fit reads the shapes of every font's glyphs once, which takes a few minutes."));
    form->addRow(i18nc("@label:listbox", "Glyph seeds are placed by:"), m_glyphSeeds);
    m_kind = new QComboBox(this);
    m_kind->setObjectName(QStringLiteral("fitKind"));
    m_kind->addItem(i18nc("@item:inlistbox what the picture shows, said by the person", "Not said: the procedure's own relief"), QStringLiteral("none"));
    m_kind->addItem(i18nc("@item:inlistbox", "Bark: fissures sunk, knots popped"), QStringLiteral("bark"));
    m_kind->addItem(i18nc("@item:inlistbox", "A brick wall: the bricks popped, a rounded step into the mortar"), QStringLiteral("brick"));
    m_kind->setToolTip(i18nc("@info:tooltip", "Say what the picture shows, and the procedure's relief, the depth of its stereo picture, is that kind's. Bark: its dark fissures sink as deep as they are dark, each wall as its shading shows it, its knots stand out, the rest of the bark stays at the surface. A brick wall: each brick stands out, its edge rounds over into the mortar, and only the bottom of the mortar's hollow sinks. Only you say it; the fitter never guesses it from the pixels. In tiles, every tile draws its relief from its own pixels; a brick wall's tiles keep the whole picture's bricks, which takes 4 or 16 square tiles and no margin."));
    form->addRow(i18nc("@label:listbox", "The picture shows:"), m_kind);
    layout->addLayout(form);
    auto *asks = new QGroupBox(i18nc("@title:group", "Ask the fitter for"), this);
    asks->setToolTip(i18nc("@info:tooltip", "Layers the fitter leaves out when its own readings are too weak. Ask for one when your eye sees it in the picture."));
    auto *askLayout = new QVBoxLayout(asks);
    const struct { const char *key; QString label; } rows[] = {
        {"bevel", i18nc("@option:check", "A bevel around the shapes, lit")},
        {"shadow", i18nc("@option:check", "A relief with its cast shadow")},
        {"hue", i18nc("@option:check", "Colours told apart by their hue")},
        {"darkjoint", i18nc("@option:check", "The joint's colour from its darkest line")},
        {"finegrain", i18nc("@option:check", "The finest grain")},
        {"second", i18nc("@option:check", "A second material")},
        {"hollow", i18nc("@option:check", "Joints that lie in a hollow")},
        {"framed", i18nc("@option:check", "Framed tiles")},
    };
    for (const auto &r : rows) {
        auto *box = new QCheckBox(r.label, asks);
        box->setObjectName(QStringLiteral("fitAsk_") + QLatin1String(r.key));
        box->setProperty("fitAsk", QString::fromLatin1(r.key));
        box->setChecked(o.asks.contains(QLatin1String(r.key)));
        askLayout->addWidget(box);
        m_asks << box;
    }
    layout->addWidget(asks);
    auto *buttons = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel, this);
    buttons->setObjectName(QStringLiteral("fitOptionsButtons"));
    connect(buttons, &QDialogButtonBox::accepted, this, &QDialog::accept);
    connect(buttons, &QDialogButtonBox::rejected, this, &QDialog::reject);
    layout->addWidget(buttons);

    m_procedures->setCurrentIndex(qMax(0, m_procedures->findData(o.procedures)));
    m_under->setCurrentIndex(qMax(0, m_under->findData(o.under)));
    m_laidBy->setCurrentIndex(qMax(0, m_laidBy->findData(o.laidBy)));
    m_amount->setValue(o.amount);
    m_seam->setCurrentIndex(qMax(0, m_seam->findData(o.seam)));
    m_bands->setCurrentIndex(o.sevenBands ? 1 : 0);
    m_joints->setCurrentIndex(o.jointsAsRead ? 1 : 0);
    m_glyphSeeds->setCurrentIndex(o.glyphSeeds ? 1 : 0);
    m_overlap->setValue(o.overlap);
    m_kind->setCurrentIndex(qMax(0, m_kind->findData(o.kind)));
    m_tileTone->setCurrentIndex(qMax(0, m_tileTone->findData(o.tileTone)));
    m_joinTone->setCurrentIndex(qMax(0, m_joinTone->findData(o.joinTone)));
    connect(m_procedures, &QComboBox::currentIndexChanged, this, &FitOptionsDialog::refresh);
    connect(m_under, &QComboBox::currentIndexChanged, this, &FitOptionsDialog::refresh);
    refresh();
}

void FitOptionsDialog::refresh()
{
    const QString count = m_procedures->currentData().toString();
    const QString under = m_under->currentData().toString();
    // a result is not laid over itself
    if (!under.isEmpty() && under == count) {
        m_under->setCurrentIndex(0);
    }
    const bool layered = !m_under->currentData().toString().isEmpty();
    m_laidBy->setEnabled(layered);
    m_amount->setEnabled(layered);
    const bool tiled = count != QLatin1String("1") || (layered && m_under->currentData().toString() != QLatin1String("1"));
    m_seam->setEnabled(tiled);
    m_overlap->setEnabled(tiled);
    m_tileTone->setEnabled(tiled);
    m_joinTone->setEnabled(tiled);
    // a relief by its kind is drawn for every procedure, in tiles and in layers too (row 1022); what swz-fit cannot
    // draw (a brick wall in tiles that are not square, or with a margin) it refuses with its sentence, and the tool
    // shows that sentence
}

FitOptions FitOptionsDialog::options() const
{
    FitOptions o;
    o.procedures = m_procedures->currentData().toString();
    o.under = m_under->currentData().toString();
    o.laidBy = m_laidBy->currentData().toString();
    o.amount = m_amount->value();
    o.seam = m_seam->currentData().toString();
    o.sevenBands = m_bands->currentData().toBool();
    o.jointsAsRead = m_joints->currentData().toBool();
    o.glyphSeeds = m_glyphSeeds->currentData().toBool();
    o.overlap = m_overlap->value();
    o.kind = m_kind->currentData().toString();
    o.tileTone = m_tileTone->currentData().toString();
    o.joinTone = m_joinTone->currentData().toString();
    for (QCheckBox *box : m_asks) {
        if (box->isChecked()) {
            o.asks << box->property("fitAsk").toString();
        }
    }
    return o;
}
