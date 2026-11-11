// Stereo Werkkzeug, the KDE editor: a picture to look at closely. Fitted to its room or at a chosen size,
// pixel for pixel when enlarged, and tiled three by three to judge a texture's seam.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <QImage>
#include <QScrollArea>

class PictureCanvas;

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

Q_SIGNALS:
    void zoomChanged();

protected:
    void resizeEvent(QResizeEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;

private:
    void layoutPicture();

    PictureCanvas *m_canvas;
    QImage m_image;
    bool m_fit = true;
    bool m_tiled = false;
    bool m_showAlpha = false;
    double m_zoom = 1.0;
};
