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
    /// The side, in pixels, at which operators without a size of their own (the modern operators) are drawn: the
    /// preview's picture, the two eyes, and what is exported from them. 512 is the first setting.
    void setCanvas(int pixels);
    int canvas() const { return m_canvas; }
    /// Off (the first setting): the colours as they are. On: the picture over a checked ground, through its alpha.
    void setShowAlpha(bool on);
    /// The SHA-256 of the picture now shown (width and height as two 32-bit numbers, then the RGBA bytes: the
    /// checksum `wz manifest` prints), or empty while there is none.
    QString checksum() const { return m_checksum; }
    QString refusal() const { return m_refusal; }
    bool busy() const { return m_drawing.busy() || m_eyesDrawing.busy() || m_soon.isActive(); }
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
    QAction *photographAction() const { return m_photo; }

    /// 3D: the preview shows the project's stereo picture with its two eyes, where the desktop takes a stereo
    /// declaration. Off is the first setting. A picture that is not the project's stereo picture has one view and is
    /// shown as it always was: the same in both eyes, at the screen.
    void set3D(bool on);
    bool is3D() const { return m_3d; }
    /// The widest eye handed to the desktop, in pixels; 0 for the picture's own size.
    void setLargestEye(int pixels);
    /// The two eyes of the project's stereo photograph, as its reader gave them (null images when there is none).
    void setPhotograph(const QImage &left, const QImage &right);
    /// What the picture is shown on: -1 the texture itself (the first setting), 0 a lit sphere, 1 a plane, 2 a
    /// cube with the texture and its relief. On an object the preview is a real 3D scene, drawn with two cameras
    /// where the desktop takes a stereo declaration and 3D is on, with one camera otherwise.
    void setShownOn(int shape);
    int shownOn() const { return m_shape; }
    /// Turns the object: parts of a whole turn about its upright axis and about the axis across.
    void turnObject(double yaw, double pitch);
    double objectYaw() const { return m_yaw; }
    double objectPitch() const { return m_pitch; }
    /// The bits of a channel of the picture last drawn (8 or 16), and whether the desktop took the 3D picture at them.
    int bitsDrawn() const { return m_bitsDrawn; }
    /// True while what the preview shows is in 3D.
    bool shownInStereo() const;
    /// The two eyes the preview shows or would show in 3D, as they were drawn; null when the picture has one view.
    QImage leftEye() const { return m_left; }
    QImage rightEye() const { return m_right; }
    /// What the preview says about 3D (why it stays 2D), or empty.
    QString stereoSaid() const { return m_stereoSaid; }
    /// Whether the picture shown is the project's stereo picture (it has two eyes to show or to export).
    bool showsStereoPicture() const;

Q_SIGNALS:
    /// A drawing ended: with a picture, or with a sentence.
    void settled();
    void pinnedChanged(bool pinned);

private:
    void start();
    void finished(const Drawn &result);
    void say(const QString &sentence);
    void showFacts();
    void startEyes();
    void eyesFinished(const Drawn &result);
    void showEyes();
    void sayStereo();

    Document *m_doc;
    quint32 m_id = 0;
    quint32 m_pinnedId = 0;
    bool m_pinned = false;
    int m_memoryMb = 256;
    double m_seconds = 30;
    bool m_textHandsOn = false;
    int m_canvas = 512;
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
    QAction *m_photo;
    KMessageWidget *m_stereoMessage;
    Drawing m_eyesDrawing;
    bool m_3d = false;
    QImage m_left, m_right;         // the two eyes as the core drew them
    QImage m_photoLeft, m_photoRight;
    QString m_eyesRefusal;
    QString m_stereoSaid;
    int m_shape = -1;
    double m_yaw = 0.08, m_pitch = 0.06;
    QImage m_texture;               // the texture itself, kept while an object is shown
    int m_bitsDrawn = 8;
};
