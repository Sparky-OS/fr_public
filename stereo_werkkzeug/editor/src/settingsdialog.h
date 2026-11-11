// Stereo Werkkzeug, the KDE editor: the settings. How AI partners work is offered here again, with all three
// ways, and the limits of a drawing.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <KPageDialog>

class PartnersHub;
class QButtonGroup;
class QSpinBox;
class QDoubleSpinBox;

class SettingsDialog : public KPageDialog
{
    Q_OBJECT
public:
    SettingsDialog(PartnersHub *hub, QWidget *parent);

    static int memoryMb();
    static double seconds();

Q_SIGNALS:
    void limitsChanged();

private:
    void apply();
    PartnersHub *m_hub;
    QButtonGroup *m_modes;
    QSpinBox *m_memory;
    QDoubleSpinBox *m_seconds;
};
