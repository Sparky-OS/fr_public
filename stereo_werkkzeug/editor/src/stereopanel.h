// Stereo Werkkzeug, the KDE editor: what makes the project stereo. These are the project's own values, changed
// by journalled steps like everything else in it and saved when the person saves; they are not the program's 3D
// options (those are three, in the 3D menu). Three ways, and nothing else: a picture and its relief, two
// procedures (one for each eye), a stereo photograph as the source of two procedures.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include "document.h"
#include "photograph.h"

#include <QWidget>

class QCheckBox;
class QComboBox;
class QDoubleSpinBox;
class QLabel;
class QPushButton;
class QSpinBox;
class QGroupBox;

class QFontMetrics;
namespace Stereo
{
class DepthSettings;
}

class StereoPanel : public QWidget
{
    Q_OBJECT
public:
    explicit StereoPanel(Document *doc, QWidget *parent = nullptr);

    /// The operator the "use the selected operator" buttons take.
    void setSelected(quint32 id);
    /// Names a stereo photograph as the project's source: one step. False, with the reason said, when the file
    /// is not a pair as it is read now.
    bool choosePhotograph(const QString &path);
    /// The correction for the project's photograph, kept for that file in the program's store.
    void setCorrection(const PhotoCorrection &correction);
    PhotoCorrection correction() const;
    /// Writes the correction into the photograph itself and forgets the stored one. Only on the person's word.
    bool saveCorrectionToFile();
    QString photographSaid() const { return m_said; }
    QImage photographLeft() const { return m_read.left; }
    QImage photographRight() const { return m_read.right; }

    QComboBox *kindBox() const { return m_kind; }
    QPushButton *firstButton() const { return m_useFirst; }
    QPushButton *secondButton() const { return m_useSecond; }
    QCheckBox *lumaBox() const { return m_luma; }
    QCheckBox *tilesBox() const { return m_tiles; }
    QDoubleSpinBox *behindBox() const { return m_behind; }
    QDoubleSpinBox *frontBox() const { return m_front; }
    QComboBox *packingBox() const { return m_packing; }
    QCheckBox *swapBox() const { return m_swap; }
    /// The shared library's own controls for a picture with a depth map; shown only for such a photograph.
    QGroupBox *depthGroup() const { return m_depthGroup; }
    Stereo::DepthSettings *depthSettings() const { return m_depth; }

Q_SIGNALS:
    /// The photograph's eyes changed (another file, another correction): null images when there is none.
    void photographChanged(const QImage &left, const QImage &right);
    void said(const QString &sentence, bool isRefusal);
    void choosePhotographAsked();

private:
    void reload();
    void apply(const StereoView &v, const QString &label);
    void readPhotograph();
    QString opTitle(quint32 id) const;
    static QString wrapped(const QString &text, const QFontMetrics &metrics, int width);

    Document *m_doc;
    quint32 m_selected = 0;
    bool m_loading = false;
    QString m_photoPath; // the photograph that is read now
    PhotoRead m_read;
    QString m_said;
    QComboBox *m_kind;
    QGroupBox *m_reliefGroup;
    QGroupBox *m_eyesGroup;
    QGroupBox *m_photoGroup;
    QLabel *m_first;
    QLabel *m_second;
    QLabel *m_firstCaption;
    QLabel *m_secondCaption;
    QPushButton *m_useFirst;
    QPushButton *m_useSecond;
    QCheckBox *m_luma;
    QCheckBox *m_tiles;
    QDoubleSpinBox *m_behind;
    QDoubleSpinBox *m_front;
    QSpinBox *m_deepest;
    QSpinBox *m_surface;
    QSpinBox *m_highest;
    QLabel *m_photoName;
    QLabel *m_photoFound;
    QPushButton *m_choose;
    QComboBox *m_packing;
    QCheckBox *m_swap;
    QPushButton *m_saveToFile;
    QGroupBox *m_depthGroup;
    Stereo::DepthSettings *m_depth;
};
