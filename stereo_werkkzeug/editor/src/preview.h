// Stereo Werkkzeug, the KDE editor: the live picture of an operator. It follows the selection, or stays
// pinned to an operator the person chose while they work elsewhere. The core draws it in a process of its own
// (swz-draw), inside the memory and time limits, so a slow or crashing operator never holds or harms the window.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"
#include "drawing.h"

#include <QImage>
#include <QTimer>
#include <QWidget>

class QAction;
class QLabel;
class QLineEdit;
class KMessageWidget;
class PictureView;

class Preview : public QWidget
{
    Q_OBJECT
public:
    explicit Preview(Document *doc, QWidget *parent = nullptr);
    ~Preview() override;

    /// The selection moved. A pinned preview stays where it is and remembers the selection for later.
    void setOperator(quint32 id);
    /// The operator whose picture is shown: the pinned one, or the selected one.
    quint32 shownOperator() const { return m_pinned ? m_pinnedId : m_id; }
    /// Pins the preview to the operator it shows now, or lets it follow the selection again.
    void setPinned(bool pinned);
    bool pinned() const { return m_pinned; }
    void setLimits(int memoryMb, double seconds);
    void setTextHandsOn(bool on);
    /// Off (the first setting): the colours as they are. On: the picture over a checked ground, through its alpha.
    void setShowAlpha(bool on);
    /// The SHA-256 of the picture now shown (width and height as two 32-bit numbers, then the RGBA bytes: the
    /// checksum `wz manifest` prints), or empty while there is none.
    QString checksum() const { return m_checksum; }
    QString refusal() const { return m_refusal; }
    bool busy() const { return m_drawing.busy() || m_soon.isActive(); }
    QImage image() const { return m_image; }
    /// What the last drawing took, as the drawing process measured it; 0 while there is no picture.
    double drawSeconds() const { return m_seconds_taken; }
    PictureView *view() const { return m_view; }
    /// Where the drawing program is; empty when it was not found (then the preview says so).
    static QString drawProgram() { return Drawing::program(); }

    QAction *pinAction() const { return m_pin; }
    QAction *fitAction() const { return m_fit; }
    QAction *actualSizeAction() const { return m_actual; }
    QAction *zoomInAction() const { return m_zoomIn; }
    QAction *zoomOutAction() const { return m_zoomOut; }
    QAction *tiledAction() const { return m_tiled; }

Q_SIGNALS:
    /// A drawing ended: with a picture, or with a sentence.
    void settled();
    void pinnedChanged(bool pinned);

private:
    void start();
    void finished(const Drawn &result);
    void say(const QString &sentence);
    void showFacts();

    Document *m_doc;
    quint32 m_id = 0;
    quint32 m_pinnedId = 0;
    bool m_pinned = false;
    int m_memoryMb = 256;
    double m_seconds = 30;
    bool m_textHandsOn = false;
    Drawing m_drawing;
    QTimer m_soon;
    QImage m_image;
    QString m_checksum;
    QString m_refusal;
    QString m_facts_text;
    double m_seconds_taken = 0;
    PictureView *m_view;
    QLabel *m_which;
    QLabel *m_facts;
    QLineEdit *m_sum;
    KMessageWidget *m_message;
    QAction *m_pin;
    QAction *m_fit;
    QAction *m_actual;
    QAction *m_zoomIn;
    QAction *m_zoomOut;
    QAction *m_tiled;
};
