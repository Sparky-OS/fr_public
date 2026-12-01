// Stereo Werkkzeug, the KDE editor: a picture to look at closely. Fitted to its room or at a chosen size,
// pixel for pixel when enlarged, and tiled three by three to judge a texture's seam.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <QImage>
#include <QScrollArea>
#include <QTimer>

class PictureCanvas;
class StereoArea;

class PictureView : public QScrollArea
{
    Q_OBJECT
public:
    explicit PictureView(QWidget *parent = nullptr);

    void setImage(const QImage &image);
    QImage image() const { return m_image; }
    /// Fitted to the room the view has (the first setting), or at a chosen size: 1 is one screen pixel per pixel.
    void setFit(bool fit);
    bool fit() const { return m_fit; }
    void setZoom(double zoom);
    /// The size the picture is shown at now, as a factor: 1 is pixel for pixel.
    double zoom() const;
    /// One picture, or three by three of it side by side.
    void setTiled(bool tiled);
    bool tiled() const { return m_tiled; }
    /// Off: the colours as they are. On: through the alpha, over a checked ground.
    void setShowAlpha(bool on);
    /// The place of tile (column, row) inside this view's viewport, for a look from outside.
    QRect tileRect(int column, int row) const;
    /// The room the view asks its layout for, at least: 128 by 128 unless set. It is asked for, never forced: where
    /// a layout has less room (a line of text beside the view wraps to more lines than its window was sized for),
    /// the view takes the room it is given and fits its picture into it. A least size forced on the widget would make
    /// it larger than its room, and the picture, drawn or declared as the 3D area, would cover the text next to it.
    void setLeastSize(const QSize &size);
    QSize minimumSizeHint() const override;

    /// The picture's two eyes, each a whole picture of one size, or two null images for a picture that has one
    /// view. With two eyes the view shows them in 3D where the desktop takes a stereo declaration: one surface
    /// below the window, both eyes side by side in it, each at the resolution it has, the left eye first. The
    /// compositor resizes them, once. Fitting, the chosen size and three by three work as for one picture.
    void setEyes(const QImage &left, const QImage &right);
    bool hasEyes() const { return !m_left.isNull(); }
    /// True while the two eyes are in their declared surface: what the person sees there is 3D.
    bool shownInStereo() const { return m_stereoShown; }
    /// The widest eye handed to the compositor, in pixels; 0 for the picture's own size (the first setting). A
    /// wider eye is made smaller by a whole factor, each pixel the mean of its block.
    void setLargestEye(int pixels);
    /// The size of each eye in the surface now, and the rectangle of this view's viewport it is shown at; empty
    /// while nothing is shown in 3D.
    QSize eyeSizeShown() const { return m_eyeShown; }
    QRect stereoRect() const { return m_stereoRect; }
    /// Why the two eyes are not shown in 3D although they should be: the declaration's failure in the system's
    /// words, or the size that cannot be handed over. Empty when nothing failed.
    QString stereoFailure() const { return m_stereoFailure; }
    /// 1: the declaration failed. 2: the two eyes are larger than a surface can hold.
    int stereoFailureKind() const { return m_stereoFailureKind; }

    /// The bits of a channel the desktop took the 3D picture with (8 or 16).
    int stereoBitsShown() const { return m_stereoBits; }
    int largestEye() const { return m_largestEye; }

Q_SIGNALS:
    void zoomChanged();
    /// The 3D area came, went, or failed.
    void stereoChanged();

protected:
    void resizeEvent(QResizeEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    void showEvent(QShowEvent *event) override;
    void hideEvent(QHideEvent *event) override;
    void scrollContentsBy(int dx, int dy) override;

private:
    void layoutPicture();
    void updateStereo();
    const QImage &base() const { return m_left.isNull() ? m_image : m_left; }

    PictureCanvas *m_canvas;
    QImage m_image;
    bool m_fit = true;
    bool m_tiled = false;
    bool m_showAlpha = false;
    double m_zoom = 1.0;
    QSize m_least{128, 128};
    QImage m_left, m_right;
    StereoArea *m_area;
    QTimer m_follow; // the area's place in the window is looked at again: a dock moved, a window was covered
    bool m_stereoShown = false;
    int m_largestEye = 0;
    QSize m_eyeShown;
    QRect m_stereoRect;
    QString m_stereoFailure;
    int m_stereoFailureKind = 0;
    quint64 m_serial = 0;      // another number for every new pair of eyes
    QByteArray m_composedKey;  // what the surface holds now
    bool m_deep = false;    // the two eyes have 16 bits a channel
    int m_stereoBits = 8;
};
