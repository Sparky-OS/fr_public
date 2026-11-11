// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "settingsdialog.h"
#include "partnershub.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>
#include <QButtonGroup>
#include <QDialogButtonBox>
#include <QDoubleSpinBox>
#include <QFormLayout>
#include <QLabel>
#include <QPushButton>
#include <QRadioButton>
#include <QSpinBox>
#include <QVBoxLayout>

#include <stereo_werkkzeug.h>

int SettingsDialog::memoryMb()
{
    return qBound(16, KSharedConfig::openConfig()->group(QStringLiteral("Drawing")).readEntry("MemoryMb", 256), 65536);
}

double SettingsDialog::seconds()
{
    return qBound(0.5, KSharedConfig::openConfig()->group(QStringLiteral("Drawing")).readEntry("Seconds", 30.0), 600.0);
}

SettingsDialog::SettingsDialog(PartnersHub *hub, QWidget *parent)
    : KPageDialog(parent)
    , m_hub(hub)
{
    setObjectName(QStringLiteral("settingsDialog"));
    setWindowTitle(i18nc("@title:window", "Configure Stereo Werkkzeug"));
    setFaceType(KPageDialog::List);
    setStandardButtons(QDialogButtonBox::Ok | QDialogButtonBox::Apply | QDialogButtonBox::Cancel);

    auto *partners = new QWidget(this);
    auto *pl = new QVBoxLayout(partners);
    auto *lead = new QLabel(i18nc("@info", "How should AI partners work on your projects?"), partners);
    lead->setWordWrap(true);
    pl->addWidget(lead);
    m_modes = new QButtonGroup(this);
    const quint32 kept = hub->mode();
    for (quint32 m = 1; m <= 3; ++m) {
        auto *radio = new QRadioButton(PartnersHub::modeName(m), partners);
        radio->setObjectName(QStringLiteral("settingsMode%1").arg(m));
        radio->setChecked(m == kept);
        m_modes->addButton(radio, int(m));
        pl->addWidget(radio);
        auto *text = new QLabel(PartnersHub::modeExplained(m), partners);
        text->setWordWrap(true);
        text->setIndent(24);
        pl->addWidget(text);
    }
    auto *none = new QRadioButton(i18nc("@option:radio take back the choice of how AI partners work", "No choice: ask me again when a partner connects"), partners);
    none->setObjectName(QStringLiteral("settingsMode0"));
    none->setChecked(kept == SWZ_MODE_NOT_CHOSEN);
    m_modes->addButton(none, 0);
    pl->addWidget(none);
    auto *noneText = new QLabel(PartnersHub::modeExplained(SWZ_MODE_NOT_CHOSEN), partners);
    noneText->setWordWrap(true);
    noneText->setIndent(24);
    pl->addWidget(noneText);
    pl->addStretch(1);
    KPageWidgetItem *page = addPage(partners, i18nc("@title:tab", "AI Partners"));
    page->setIcon(QIcon::fromTheme(QStringLiteral("system-users")));

    auto *drawing = new QWidget(this);
    auto *form = new QFormLayout(drawing);
    m_memory = new QSpinBox(drawing);
    m_memory->setObjectName(QStringLiteral("settingsMemory"));
    m_memory->setRange(16, 65536);
    m_memory->setSuffix(i18nc("@item:valuesuffix megabytes", " MB"));
    m_memory->setValue(memoryMb());
    form->addRow(i18nc("@label:spinbox", "Memory one drawing may hold:"), m_memory);
    m_seconds = new QDoubleSpinBox(drawing);
    m_seconds->setObjectName(QStringLiteral("settingsSeconds"));
    m_seconds->setRange(0.5, 600);
    m_seconds->setDecimals(1);
    m_seconds->setSuffix(i18nc("@item:valuesuffix seconds", " s"));
    m_seconds->setValue(seconds());
    form->addRow(i18nc("@label:spinbox", "Time one drawing may take:"), m_seconds);
    auto *why = new QLabel(i18nc("@info", "A drawing that needs more is stopped and says so. The limits hold for the preview and for the textures a partner draws."), drawing);
    why->setWordWrap(true);
    form->addRow(why);
    page = addPage(drawing, i18nc("@title:tab", "Drawing"));
    page->setIcon(QIcon::fromTheme(QStringLiteral("draw-brush")));

    connect(button(QDialogButtonBox::Ok), &QPushButton::clicked, this, &SettingsDialog::apply);
    connect(button(QDialogButtonBox::Apply), &QPushButton::clicked, this, &SettingsDialog::apply);
}

void SettingsDialog::apply()
{
    if (quint32(m_modes->checkedId()) != m_hub->mode()) {
        m_hub->setMode(quint32(m_modes->checkedId()));
    }
    KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("Drawing"));
    group.writeEntry("MemoryMb", m_memory->value());
    group.writeEntry("Seconds", m_seconds->value());
    group.sync();
    Q_EMIT limitsChanged();
}
