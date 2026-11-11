// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "pictureview.h"

#include <QPainter>
#include <QScrollBar>
#include <QWheelEvent>
#include <cmath>

class PictureCanvas : public QWidget
{
public:
    explicit PictureCanvas(QWidget *parent)
        : QWidget(parent)
    {
    }
    QImage image;
    QSize tile; // the size one picture is shown at
    int tiles = 1;
    bool showAlpha = false;

protected:
    void paintEvent(QPaintEvent *) override
    {
        if (image.isNull() || tile.isEmpty()) {
            return;
        }
        QPainter p(this);
        // whole pixels when the picture is enlarged, smoothed when it is made smaller
        p.setRenderHint(QPainter::SmoothPixmapTransform, tile.width() < image.width());
        const QImage shown = showAlpha ? image : image.convertToFormat(QImage::Format_RGBX8888);
        if (showAlpha) {
            const QColor a = palette().color(QPalette::Base), b = palette().color(QPalette::AlternateBase);
            for (int y = 0; y < height(); y += 8) {
                for (int x = 0; x < width(); x += 8) {
                    p.fillRect(x, y, 8, 8, ((x / 8 + y / 8) & 1) ? a : b);
                }
            }
        }
        for (int row = 0; row < tiles; ++row) {
            for (int column = 0; column < tiles; ++column) {
                p.drawImage(QRect(QPoint(column * tile.width(), row * tile.height()), tile), shown);
            }
        }
    }
};

PictureView::PictureView(QWidget *parent)
    : QScrollArea(parent)
    , m_canvas(new PictureCanvas(this))
{
    setWidget(m_canvas);
    setAlignment(Qt::AlignCenter);
    setFrameShape(QFrame::NoFrame);
    setMinimumSize(128, 128);
    setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Expanding);
}

void PictureView::setImage(const QImage &image)
{
    m_image = image;
    layoutPicture();
}

void PictureView::setFit(bool fit)
{
    if (!fit && m_fit) {
        m_zoom = zoom(); // the size goes on from where the fitted picture stood
    }
    m_fit = fit;
    layoutPicture();
}

void PictureView::setZoom(double zoom)
{
    m_fit = false;
    m_zoom = qBound(1.0 / 16, zoom, 32.0);
    layoutPicture();
}

double PictureView::zoom() const
{
    if (m_image.isNull() || m_canvas->tile.isEmpty()) {
        return m_zoom;
    }
    return double(m_canvas->tile.width()) / m_image.width();
}

void PictureView::setTiled(bool tiled)
{
    m_tiled = tiled;
    layoutPicture();
}

void PictureView::setShowAlpha(bool on)
{
    m_showAlpha = on;
    layoutPicture();
}

QRect PictureView::tileRect(int column, int row) const
{
    const QSize t = m_canvas->tile;
    return QRect(m_canvas->mapTo(viewport(), QPoint(column * t.width(), row * t.height())), t);
}

void PictureView::layoutPicture()
{
    m_canvas->image = m_image;
    m_canvas->tiles = m_tiled ? 3 : 1;
    m_canvas->showAlpha = m_showAlpha;
    if (m_image.isNull()) {
        m_canvas->tile = QSize();
        m_canvas->resize(0, 0);
        Q_EMIT zoomChanged();
        return;
    }
    QSize tile;
    if (m_fit) {
        // the room without scroll bars; three by three shares it
        const QSize room = maximumViewportSize() / m_canvas->tiles;
        tile = m_image.size().scaled(room.boundedTo(QSize(4096, 4096)), Qt::KeepAspectRatio);
        if (tile.width() > m_image.width()) { // enlarged: whole pixels only
            const int k = qMax(1, tile.width() / m_image.width());
            tile = m_image.size() * k;
        }
    } else {
        tile = QSize(qMax(1, int(std::lround(m_image.width() * m_zoom))), qMax(1, int(std::lround(m_image.height() * m_zoom))));
    }
    m_canvas->tile = tile;
    m_canvas->resize(tile * m_canvas->tiles);
    m_canvas->update();
    Q_EMIT zoomChanged();
}

void PictureView::resizeEvent(QResizeEvent *event)
{
    QScrollArea::resizeEvent(event);
    if (m_fit) {
        layoutPicture();
    }
}

void PictureView::wheelEvent(QWheelEvent *event)
{
    if (event->modifiers() & Qt::ControlModifier) { // Ctrl and the wheel change the size, as in the desktop's viewers
        setZoom(zoom() * (event->angleDelta().y() > 0 ? 2.0 : 0.5));
        event->accept();
        return;
    }
    QScrollArea::wheelEvent(event);
}
