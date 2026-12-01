// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "stereopanel.h"

#include <stereo-layer/depthcontrols.h>
#include <stereo-layer/depthsettings.h>
#include <KLocalizedString>
#include <QCheckBox>
#include <QComboBox>
#include <QDoubleSpinBox>
#include <QFileInfo>
#include <QFormLayout>
#include <QGroupBox>
#include <QLabel>
#include <QPushButton>
#include <QRadioButton>
#include <QSpinBox>
#include <QVBoxLayout>

StereoPanel::StereoPanel(Document *doc, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
{
    auto *layout = new QVBoxLayout(this);
    m_kind = new QComboBox(this);
    m_kind->setObjectName(QStringLiteral("stereoKind"));
    m_kind->addItem(i18nc("@item:inlistbox what makes the project stereo", "Not stereo"), SWZ_STEREO_NONE);
    m_kind->addItem(i18nc("@item:inlistbox", "A picture and its relief"), SWZ_STEREO_RELIEF);
    m_kind->addItem(i18nc("@item:inlistbox", "Two procedures, one for each eye"), SWZ_STEREO_PAIR);
    m_kind->addItem(i18nc("@item:inlistbox", "A stereo photograph and two procedures"), SWZ_STEREO_PHOTOGRAPH);
    m_kind->setToolTip(i18nc("@info:tooltip", "What makes this project stereo. It is a value of the project: changed by a step you can undo, and saved when you save."));
    layout->addWidget(m_kind);

    // the two operators every way names
    auto *ops = new QFormLayout;
    m_firstCaption = new QLabel(this);
    m_secondCaption = new QLabel(this);
    m_first = new QLabel(this);
    m_first->setObjectName(QStringLiteral("stereoFirst"));
    m_second = new QLabel(this);
    m_second->setObjectName(QStringLiteral("stereoSecond"));
    m_useFirst = new QPushButton(i18nc("@action:button", "Use the Selected Operator"), this);
    m_useFirst->setObjectName(QStringLiteral("stereoUseFirst"));
    m_useSecond = new QPushButton(i18nc("@action:button", "Use the Selected Operator"), this);
    m_useSecond->setObjectName(QStringLiteral("stereoUseSecond"));
    ops->addRow(m_firstCaption, m_first);
    ops->addRow(QString(), m_useFirst);
    ops->addRow(m_secondCaption, m_second);
    ops->addRow(QString(), m_useSecond);
    layout->addLayout(ops);

    m_reliefGroup = new QGroupBox(i18nc("@title:group", "The relief's depth"), this);
    auto *relief = new QFormLayout(m_reliefGroup);
    m_luma = new QCheckBox(i18nc("@option:check", "The relief is the picture's own brightness"), m_reliefGroup);
    m_luma->setObjectName(QStringLiteral("stereoLuma"));
    relief->addRow(m_luma);
    m_behind = new QDoubleSpinBox(m_reliefGroup);
    m_behind->setObjectName(QStringLiteral("stereoBehind"));
    m_behind->setRange(0, 1e9); // a tool: the depth is the person's value, with no upper limit
    m_behind->setDecimals(1);
    m_behind->setToolTip(i18nc("@info:tooltip", "How far the deepest point lies behind the picture's surface: pixels between the two eyes' pictures, for an eye 1920 pixels wide. It scales with the width of the eye the picture is shown in."));
    relief->addRow(i18nc("@label:spinbox", "Behind the surface:"), m_behind);
    m_front = new QDoubleSpinBox(m_reliefGroup);
    m_front->setObjectName(QStringLiteral("stereoFront"));
    m_front->setRange(0, 1e9);
    m_front->setDecimals(1);
    m_front->setToolTip(i18nc("@info:tooltip", "How far the highest point stands in front of the picture's surface, in the same pixels. A texture lies mostly behind its surface."));
    relief->addRow(i18nc("@label:spinbox", "In front of the surface:"), m_front);
    auto level = [this, relief](const QString &label, const char *name) {
        auto *box = new QSpinBox(m_reliefGroup);
        box->setObjectName(QLatin1String(name));
        box->setRange(0, 255);
        relief->addRow(label, box);
        return box;
    };
    m_deepest = level(i18nc("@label:spinbox a brightness of the relief, 0 to 255", "Brightness of the deepest point:"), "stereoDeepest");
    m_surface = level(i18nc("@label:spinbox", "Brightness of the surface:"), "stereoSurface");
    m_highest = level(i18nc("@label:spinbox", "Brightness of the highest point:"), "stereoHighest");
    m_tiles = new QCheckBox(i18nc("@option:check", "The picture tiles"), m_reliefGroup);
    m_tiles->setObjectName(QStringLiteral("stereoTiles"));
    m_tiles->setToolTip(i18nc("@info:tooltip", "Marked, the picture repeats at its edges and each eye keeps the picture's size. Unmarked, the same few columns are cut from both sides of both eyes, so that no strip shows in one eye only."));
    relief->addRow(m_tiles);
    layout->addWidget(m_reliefGroup);

    m_eyesGroup = nullptr;
    m_photoGroup = new QGroupBox(i18nc("@title:group", "The stereo photograph"), this);
    auto *photo = new QFormLayout(m_photoGroup);
    m_photoName = new QLabel(m_photoGroup);
    m_photoName->setObjectName(QStringLiteral("stereoPhotoName"));
    m_photoName->setWordWrap(true);
    m_photoName->setTextInteractionFlags(Qt::TextSelectableByMouse);
    photo->addRow(m_photoName);
    m_choose = new QPushButton(i18nc("@action:button", "Choose a Stereo Photograph…"), m_photoGroup);
    m_choose->setObjectName(QStringLiteral("stereoChoosePhoto"));
    photo->addRow(m_choose);
    m_photoFound = new QLabel(m_photoGroup);
    m_photoFound->setObjectName(QStringLiteral("stereoPhotoFound"));
    m_photoFound->setWordWrap(true);
    photo->addRow(m_photoFound);
    m_packing = new QComboBox(m_photoGroup);
    m_packing->setObjectName(QStringLiteral("stereoPacking"));
    m_packing->addItem(i18nc("@item:inlistbox read the photograph's packing from the file itself", "As the file says"), 0);
    for (const Photograph::Packing &p : Photograph::packings()) {
        m_packing->addItem(p.name, p.value);
    }
    m_packing->setToolTip(i18nc("@info:tooltip", "How this file packs its two eyes. Kept for this one file in this program, beside its other settings; the file itself is not changed."));
    photo->addRow(i18nc("@label:listbox", "Input packing:"), m_packing);
    m_swap = new QCheckBox(i18nc("@option:check", "Swap left and right eyes"), m_photoGroup);
    m_swap->setObjectName(QStringLiteral("stereoSwap"));
    m_swap->setToolTip(i18nc("@info:tooltip", "For a photograph whose eyes are the wrong way round. Kept for this one file in this program; the file itself is not changed. The procedures the program draws have no swap: each is drawn for its own eye."));
    photo->addRow(m_swap);
    m_saveToFile = new QPushButton(i18nc("@action:button", "Save the Correction to the File…"), m_photoGroup);
    m_saveToFile->setObjectName(QStringLiteral("stereoSaveToFile"));
    m_saveToFile->setToolTip(i18nc("@info:tooltip", "Writes the packing and the eye order into the photograph itself, as its format's own stereo mark, so that every program reads it right. The file is changed only when you press this."));
    photo->addRow(m_saveToFile);
    // a picture with a depth map: the two eyes are made by the edition's shared library, whose own controls stand
    // here, the same in every program. The library's best way is the start; the choice is kept for this one file.
    m_depth = new Stereo::DepthSettings(this);
    m_depthGroup = new QGroupBox(i18nc("@title:group", "The two eyes from the depth map"), m_photoGroup);
    m_depthGroup->setObjectName(QStringLiteral("stereoDepthGroup"));
    auto *depthLayout = new QVBoxLayout(m_depthGroup);
    depthLayout->addWidget(new Stereo::DepthControls(m_depth, m_depthGroup));
    m_depthGroup->hide();
    photo->addRow(m_depthGroup);
    layout->addWidget(m_photoGroup);
    // the panel fits a narrow dock: each label stands above its field, long words wrap, and a list is as wide as
    // its room, not as its longest entry
    for (QFormLayout *form : {ops, relief, photo}) {
        form->setRowWrapPolicy(QFormLayout::WrapAllRows);
        form->setFieldGrowthPolicy(QFormLayout::AllNonFixedFieldsGrow);
    }
    for (QComboBox *box : {m_kind, m_packing}) {
        box->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
        box->setMinimumContentsLength(12);
    }
    // The shared library's depth controls are narrowed as the panel's own: in English they fit a dock of 320 pixels
    // as the library lays them out, in Polish, Portuguese, French, German and Spanish they do not.
    for (QFormLayout *form : m_depthGroup->findChildren<QFormLayout *>()) {
        form->setRowWrapPolicy(QFormLayout::WrapAllRows);
        form->setFieldGrowthPolicy(QFormLayout::AllNonFixedFieldsGrow);
    }
    for (QComboBox *box : m_depthGroup->findChildren<QComboBox *>()) {
        box->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
        box->setMinimumContentsLength(12);
    }
    // A group box's title is one line and counts in the least width: a title longer than the dock allows
    // ("Les deux yeux à partir de la carte de profondeur") becomes a heading of several lines inside the group.
    for (QGroupBox *group : findChildren<QGroupBox *>()) {
        if (group->fontMetrics().horizontalAdvance(group->title()) <= 250) {
            continue;
        }
        auto *heading = new QLabel(group->title(), group);
        QFont bold = heading->font();
        bold.setBold(true);
        heading->setFont(bold);
        group->setAccessibleName(group->title());
        group->setTitle(QString());
        if (auto *form = qobject_cast<QFormLayout *>(group->layout())) {
            form->insertRow(0, heading);
        } else if (auto *box = qobject_cast<QBoxLayout *>(group->layout())) {
            box->insertWidget(0, heading);
        }
    }
    for (QLabel *label : findChildren<QLabel *>()) {
        label->setWordWrap(true);
    }
    for (QAbstractButton *button : findChildren<QAbstractButton *>()) {
        if (qobject_cast<QPushButton *>(button) || qobject_cast<QCheckBox *>(button) || qobject_cast<QRadioButton *>(button)) {
            button->setText(wrapped(button->text(), button->fontMetrics(), 250));
        }
    }
    layout->addStretch(1);

    connect(m_kind, &QComboBox::activated, this, [this] {
        StereoView v = m_doc->stereo();
        const int kind = m_kind->currentData().toInt();
        if (kind == v.kind) {
            return;
        }
        if (kind == SWZ_STEREO_PHOTOGRAPH && v.source.isEmpty()) {
            // a photograph is a file: it is chosen first, and the choice is the step
            reload();
            Q_EMIT choosePhotographAsked();
            return;
        }
        const bool eyesBefore = v.kind == SWZ_STEREO_PAIR || v.kind == SWZ_STEREO_PHOTOGRAPH;
        const bool eyesAfter = kind == SWZ_STEREO_PAIR || kind == SWZ_STEREO_PHOTOGRAPH;
        if (!(eyesBefore && eyesAfter)) {
            const QString source = v.source;
            v = StereoView();
            v.source = source;
        }
        v.kind = kind;
        apply(v, i18nc("a step in the journal", "Stereo: %1", m_kind->currentText()));
    });
    connect(m_useFirst, &QPushButton::clicked, this, [this] {
        StereoView v = m_doc->stereo();
        v.first = m_selected;
        // a procedure the fitter found with its kind's relief (row 1022): its relief, laid beside it by the fit, is
        // named with it at the levels the fit drew it with, in the same step; the person can name another after
        quint32 relief = 0;
        int levels[3] = {0, 0, 0};
        if (v.kind == SWZ_STEREO_RELIEF && m_doc->fittedRelief(m_selected, &relief, levels)) {
            v.second = relief;
            v.luma = false;
            v.deepest = levels[0];
            v.surface = levels[1];
            v.highest = levels[2];
            apply(v, i18nc("a step in the journal; %1 and %2 are operators", "Stereo: the picture is %1, and its relief %2, the one its fit drew", opTitle(m_selected), opTitle(relief)));
            return;
        }
        apply(v, v.kind == SWZ_STEREO_RELIEF ? i18nc("a step in the journal; %1 is an operator", "Stereo: the picture is %1", opTitle(m_selected))
                                              : i18nc("a step in the journal; %1 is an operator", "Stereo: the left eye is %1", opTitle(m_selected)));
    });
    connect(m_useSecond, &QPushButton::clicked, this, [this] {
        StereoView v = m_doc->stereo();
        v.second = m_selected;
        v.luma = false;
        apply(v, v.kind == SWZ_STEREO_RELIEF ? i18nc("a step in the journal; %1 is an operator", "Stereo: the relief is %1", opTitle(m_selected))
                                              : i18nc("a step in the journal; %1 is an operator", "Stereo: the right eye is %1", opTitle(m_selected)));
    });
    auto depth = [this] {
        if (m_loading) {
            return;
        }
        StereoView v = m_doc->stereo();
        v.luma = m_luma->isChecked();
        v.edgeCut = !m_tiles->isChecked();
        v.behind = m_behind->value();
        v.front = m_front->value();
        v.deepest = m_deepest->value();
        v.surface = m_surface->value();
        v.highest = m_highest->value();
        apply(v, i18nc("a step in the journal", "Stereo: the relief's depth"));
    };
    connect(m_luma, &QCheckBox::clicked, this, depth);
    connect(m_tiles, &QCheckBox::clicked, this, depth);
    for (QAbstractSpinBox *box : {static_cast<QAbstractSpinBox *>(m_behind), static_cast<QAbstractSpinBox *>(m_front), static_cast<QAbstractSpinBox *>(m_deepest),
                                  static_cast<QAbstractSpinBox *>(m_surface), static_cast<QAbstractSpinBox *>(m_highest)}) {
        connect(box, &QAbstractSpinBox::editingFinished, this, depth);
    }
    connect(m_choose, &QPushButton::clicked, this, &StereoPanel::choosePhotographAsked);
    auto corrected = [this] {
        if (m_loading || m_photoPath.isEmpty()) {
            return;
        }
        Photograph::store(m_photoPath, correction());
        readPhotograph();
    };
    connect(m_packing, &QComboBox::activated, this, corrected);
    connect(m_depth, &Stereo::DepthSettings::changed, this, corrected);
    connect(m_swap, &QCheckBox::clicked, this, corrected);
    connect(m_saveToFile, &QPushButton::clicked, this, &StereoPanel::saveCorrectionToFile);
    connect(doc, &Document::changed, this, &StereoPanel::reload);
    reload();
}

// A button's or a check box's words on as many lines as a width needs: such a control does not wrap by itself.
QString StereoPanel::wrapped(const QString &text, const QFontMetrics &metrics, int width)
{
    QString out, line;
    for (const QString &word : text.split(QLatin1Char(' '))) {
        const QString tried = line.isEmpty() ? word : line + QLatin1Char(' ') + word;
        if (!line.isEmpty() && metrics.horizontalAdvance(tried) > width) {
            out += line + QLatin1Char('\n');
            line = word;
        } else {
            line = tried;
        }
    }
    return out + line;
}

QString StereoPanel::opTitle(quint32 id) const
{
    OpView op;
    if (id == 0 || !m_doc->op(id, &op)) {
        return i18nc("@info no operator is named for this yet", "not named yet");
    }
    return Document::title(op);
}

void StereoPanel::setSelected(quint32 id)
{
    m_selected = id;
    const StereoView v = m_doc->stereo();
    m_useFirst->setEnabled(id != 0 && v.kind != SWZ_STEREO_NONE);
    m_useSecond->setEnabled(id != 0 && v.kind != SWZ_STEREO_NONE);
}

void StereoPanel::apply(const StereoView &v, const QString &label)
{
    if (!m_doc->setStereo(v, label)) {
        reload(); // the core refused and said why: the panel shows the project's values again
    }
}

void StereoPanel::reload()
{
    m_loading = true;
    const StereoView v = m_doc->stereo();
    setEnabled(m_doc->isOpen());
    m_kind->setCurrentIndex(qMax(0, m_kind->findData(v.kind)));
    const bool relief = v.kind == SWZ_STEREO_RELIEF, any = v.kind != SWZ_STEREO_NONE;
    m_firstCaption->setText(relief ? i18nc("@label", "Picture:") : i18nc("@label", "Left eye:"));
    m_secondCaption->setText(relief ? i18nc("@label", "Relief:") : i18nc("@label", "Right eye:"));
    m_first->setText(opTitle(v.first));
    m_second->setText(relief && v.luma ? i18nc("@info", "the picture's own brightness") : opTitle(v.second));
    for (QWidget *w : {static_cast<QWidget *>(m_firstCaption), static_cast<QWidget *>(m_secondCaption), static_cast<QWidget *>(m_first), static_cast<QWidget *>(m_second),
                       static_cast<QWidget *>(m_useFirst), static_cast<QWidget *>(m_useSecond)}) {
        w->setVisible(any);
    }
    m_reliefGroup->setVisible(relief);
    m_luma->setChecked(v.luma);
    m_tiles->setChecked(!v.edgeCut);
    m_behind->setValue(v.behind);
    m_front->setValue(v.front);
    m_deepest->setValue(v.deepest);
    m_surface->setValue(v.surface);
    m_highest->setValue(v.highest);
    m_photoGroup->setVisible(v.kind == SWZ_STEREO_PHOTOGRAPH);
    m_loading = false;
    setSelected(m_selected);
    const QString path = v.kind == SWZ_STEREO_PHOTOGRAPH ? v.source : QString();
    if (path != m_photoPath) {
        m_photoPath = path;
        readPhotograph();
    }
}

PhotoCorrection StereoPanel::correction() const
{
    PhotoCorrection c;
    c.packing = m_packing->currentData().toInt();
    c.swap = m_swap->isChecked();
    c.depth = m_depth->isDefault() ? QString() : m_depth->text();
    return c;
}

void StereoPanel::setCorrection(const PhotoCorrection &c)
{
    if (m_photoPath.isEmpty()) {
        return;
    }
    Photograph::store(m_photoPath, c);
    readPhotograph();
}

// The photograph as it is read now: by the file's own mark, with the corrections kept for this file on top.
void StereoPanel::readPhotograph()
{
    m_loading = true;
    m_read = PhotoRead();
    m_said.clear();
    if (m_photoPath.isEmpty()) {
        m_photoName->clear();
        m_photoFound->clear();
    } else {
        const PhotoCorrection c = Photograph::stored(m_photoPath);
        m_packing->setCurrentIndex(qMax(0, m_packing->findData(c.packing)));
        m_swap->setChecked(c.swap);
        if (c.depth.isEmpty()) {
            m_depth->reset();
        } else {
            m_depth->setText(c.depth);
        }
        m_read = Photograph::read(m_photoPath, c);
        m_photoName->setText(m_photoPath);
        m_said = m_read.ok ? m_read.found : m_read.refusal;
        m_photoFound->setText(m_said);
        m_saveToFile->setEnabled(m_read.ok && c.isSet());
        if (!m_read.ok) {
            Q_EMIT said(m_read.refusal, true);
        }
    }
    m_depthGroup->setVisible(m_read.ok && m_read.depthChoice);
    m_loading = false;
    Q_EMIT photographChanged(m_read.left, m_read.right);
}

bool StereoPanel::choosePhotograph(const QString &path)
{
    const PhotoRead r = Photograph::read(path, Photograph::stored(path));
    StereoView v = m_doc->stereo();
    const bool eyes = v.kind == SWZ_STEREO_PAIR || v.kind == SWZ_STEREO_PHOTOGRAPH;
    if (!eyes) {
        v = StereoView();
    }
    v.kind = SWZ_STEREO_PHOTOGRAPH;
    v.source = QFileInfo(path).absoluteFilePath();
    // a file that is not read as a pair yet is still named: its packing is chosen next, in this panel
    if (!m_doc->setStereo(v, i18nc("a step in the journal; %1 is a file's name", "Stereo: the photograph %1 is the source", QFileInfo(path).fileName()))) {
        reload();
        return false;
    }
    if (v.source == m_photoPath) {
        readPhotograph();
    }
    return r.ok;
}

bool StereoPanel::saveCorrectionToFile()
{
    if (m_photoPath.isEmpty()) {
        return false;
    }
    QString text;
    const bool ok = Photograph::saveToFile(m_photoPath, Photograph::stored(m_photoPath), &text);
    if (ok) {
        Photograph::store(m_photoPath, PhotoCorrection()); // the file carries it now: the option is unmarked again
    }
    readPhotograph();
    m_said = text;
    Q_EMIT said(text, !ok);
    return ok;
}
