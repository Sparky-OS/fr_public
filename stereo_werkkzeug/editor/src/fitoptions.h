// Stereo Werkkzeug, the KDE editor: what the person asks of a fit. How many procedures the picture gets (one, or
// one for each of four, eight or sixteen tiles), a result laid underneath, how the tiles meet and how much of its
// neighbours' pixels each tile is fitted with, what the picture shows (its relief by its kind), and the choices
// the fitter itself has. Each starts as the fitter starts it; this file only turns the choices into the
// arguments of the fitter's adapter (swz-fit) and into one sentence that says them.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include <QDialog>
#include <QString>
#include <QStringList>

class QCheckBox;
class QComboBox;
class QDoubleSpinBox;

struct FitOptions {
    QString procedures = QStringLiteral("1"); // 1, 4, 4x2, 2x4, 16
    QString under;                            // empty: nothing; else a count laid underneath
    QString laidBy = QStringLiteral("alpha"); // alpha, height, dark, light
    double amount = 0.5;
    QString seam = QStringLiteral("smooth");  // cut, mix, keep, smooth
    bool sevenBands = false;                  // the noise's sizes read on the seven finest bands only
    bool jointsAsRead = false;                // a thin joint's wobble as the fitter reads it
    QStringList asks;                         // bevel, shadow, hue, darkjoint, finegrain, second, hollow, framed
    bool glyphSeeds = false;                  // the fitter may place glyph seeds by itself (off: the fit as it was)
    double overlap = 0.125;                   // row 1022: each tile fitted with this part of its neighbours' pixels (swz-fit --overlap)
    QString kind = QStringLiteral("none");    // row 1022: what the picture shows, said by the person: none, bark, brick (swz-fit --kind)

    /// The arguments for swz-fit; none for a fit as the adapter starts it.
    QStringList arguments() const;
    /// One sentence that says the choices, in the person's language.
    QString said() const;
    /// From a partner's call: the adapter's arguments as the core checked them, each ended by a zero byte.
    static QStringList fromPartner(const char *args, quint32 len);
};

class FitOptionsDialog : public QDialog
{
    Q_OBJECT
public:
    explicit FitOptionsDialog(const FitOptions &options, QWidget *parent = nullptr);
    FitOptions options() const;

    // for a look from outside (the proofs)
    QComboBox *proceduresBox() const { return m_procedures; }
    QComboBox *underBox() const { return m_under; }
    QComboBox *laidByBox() const { return m_laidBy; }
    QComboBox *seamBox() const { return m_seam; }
    QComboBox *bandsBox() const { return m_bands; }
    QComboBox *jointsBox() const { return m_joints; }
    QComboBox *glyphSeedsBox() const { return m_glyphSeeds; }
    QDoubleSpinBox *overlapBox() const { return m_overlap; }
    QComboBox *kindBox() const { return m_kind; }
    QList<QCheckBox *> askBoxes() const { return m_asks; }

private:
    void refresh();

    QComboBox *m_procedures;
    QComboBox *m_under;
    QComboBox *m_laidBy;
    QDoubleSpinBox *m_amount;
    QComboBox *m_seam;
    QComboBox *m_bands;
    QComboBox *m_joints;
    QComboBox *m_glyphSeeds;
    QDoubleSpinBox *m_overlap;
    QComboBox *m_kind;
    QList<QCheckBox *> m_asks;
};
