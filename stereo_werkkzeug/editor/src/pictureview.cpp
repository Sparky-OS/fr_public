// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "pictureview.h"
#include "stereoarea.h"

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
    QRect hole; // where the two eyes show through from their surface below the window

protected:
    void paintEvent(QPaintEvent *) override
    {
        if (image.isNull() || tile.isEmpty()) {
            return;
        }
        QPainter p(this);
        if (!hole.isEmpty()) {
            // the picture is in its own surface below the window: the window is clear exactly there
            p.setCompositionMode(QPainter::CompositionMode_Source);
            p.fillRect(hole, Qt::transparent);
            return;
        }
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
    setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Expanding);
    m_area = new StereoArea(this);
    m_follow.setInterval(100);
    connect(&m_follow, &QTimer::timeout, this, &PictureView::updateStereo);
}

void PictureView::setEyes(const QImage &left, const QImage &right)
{
    const bool had = !m_left.isNull();
    if (left.isNull() || right.isNull() || left.size() != right.size()) {
        m_left = QImage();
        m_right = QImage();
    } else {
        // eyes of 16 bits a channel stay so on their way to the desktop
        m_deep = left.depth() == 64;
        m_left = left.convertToFormat(m_deep ? QImage::Format_RGBX64 : QImage::Format_RGB32);
        m_right = right.convertToFormat(m_deep ? QImage::Format_RGBX64 : QImage::Format_RGB32);
    }
    ++m_serial;
    if (m_left.isNull() && !m_stereoFailure.isEmpty()) {
        // the failure belonged to the picture that is gone; the next pair asks again
        m_stereoFailure.clear();
        m_stereoFailureKind = 0;
        m_area->reset();
    }
    if (had || !m_left.isNull()) {
        layoutPicture();
    }
}

void PictureView::setLargestEye(int pixels)
{
    m_largestEye = qMax(0, pixels);
    updateStereo();
}

void PictureView::showEvent(QShowEvent *event)
{
    QScrollArea::showEvent(event);
    updateStereo();
}

void PictureView::hideEvent(QHideEvent *event)
{
    QScrollArea::hideEvent(event);
    updateStereo();
}

void PictureView::scrollContentsBy(int dx, int dy)
{
    QScrollArea::scrollContentsBy(dx, dy);
    updateStereo();
}

// The two eyes go to their surface as they are: the part of each eye that shows, read, copied and placed side by
// side, the left eye first. Nothing is fitted to the window here; the compositor resizes the surface, once.
void PictureView::updateStereo()
{
    const bool was = m_stereoShown;
    const QString failedBefore = m_stereoFailure;
    const QSize t = m_canvas->tile;
    const QRect seen = m_canvas->visibleRegion().boundingRect(); // in the canvas's own coordinates
    QWidget *top = window();
    const bool can = !m_left.isNull() && !t.isEmpty() && isVisible() && !seen.isEmpty() && StereoArea::isPrepared(top) && top->windowHandle()
        && m_stereoFailureKind != 1;
    if (!can) {
        m_area->hide();
        if (m_left.isNull()) {
            m_follow.stop();
        }
        m_stereoShown = false;
        m_composedKey.clear();
    } else {
        m_follow.start();
        const int w = m_left.width(), h = m_left.height();
        // the rectangle of the sheet (the picture once, or three by three) that shows, in the eye's own pixels
        const double sx = double(w) / t.width(), sy = double(h) / t.height();
        const int x0 = int(std::floor(seen.left() * sx)), y0 = int(std::floor(seen.top() * sy));
        const int x1 = qMin(w * m_canvas->tiles, int(std::ceil((seen.right() + 1) * sx))), y1 = qMin(h * m_canvas->tiles, int(std::ceil((seen.bottom() + 1) * sy)));
        const int cw = x1 - x0, ch = y1 - y0;
        // and where that rectangle lies in the window
        const QRect inCanvas(QPoint(int(std::lround(x0 / sx)), int(std::lround(y0 / sy))), QPoint(int(std::lround(x1 / sx)) - 1, int(std::lround(y1 / sy)) - 1));
        const QRect inWindow(m_canvas->mapTo(top, inCanvas.topLeft()), inCanvas.size());
        int k = 1;
        if (m_largestEye > 0 && cw > m_largestEye) {
            k = (cw + m_largestEye - 1) / m_largestEye;
        }
        const int ew = cw / k, eh = ch / k;
        if (cw <= 0 || ch <= 0 || ew < 1 || eh < 1) {
            m_area->hide();
            m_stereoShown = false;
        } else if (2 * ew > 16384 || eh > 16384 || qint64(2) * ew * eh > qint64(64) * 1024 * 1024) {
            // said, not silently made smaller: the person chooses the resolution
            m_area->hide();
            m_stereoShown = false;
            m_stereoFailureKind = 2;
            m_stereoFailure = QStringLiteral("%1 x %2").arg(ew).arg(eh);
            m_composedKey.clear();
        } else {
            if (m_stereoFailureKind == 2) {
                m_stereoFailureKind = 0;
                m_stereoFailure.clear();
            }
            const QByteArray key = QByteArray::number(m_serial) + ' ' + QByteArray::number(x0) + ' ' + QByteArray::number(y0) + ' ' + QByteArray::number(cw) + ' '
                + QByteArray::number(ch) + ' ' + QByteArray::number(k) + ' ' + QByteArray::number(inWindow.x()) + ' ' + QByteArray::number(inWindow.y()) + ' '
                + QByteArray::number(inWindow.width()) + ' ' + QByteArray::number(inWindow.height());
            if (key != m_composedKey || !m_area->shown()) {
                QImage eyes(2 * ew, eh, m_deep ? QImage::Format_RGBX64 : QImage::Format_RGB32);
                for (int e = 0; e < 2 && m_deep; ++e) {
                    // the same copying and the same mean of k by k pixels, on samples of 16 bits
                    const QImage &eye = e ? m_right : m_left;
                    for (int y = 0; y < eh; ++y) {
                        QRgba64 *out = reinterpret_cast<QRgba64 *>(eyes.scanLine(y)) + e * ew;
                        for (int x = 0; x < ew; ++x) {
                            quint64 r = 0, g = 0, b = 0;
                            for (int j = 0; j < k; ++j) {
                                const QRgba64 *in = reinterpret_cast<const QRgba64 *>(eye.constScanLine((y0 + y * k + j) % h));
                                for (int i = 0; i < k; ++i) {
                                    const QRgba64 c = in[(x0 + x * k + i) % w];
                                    r += c.red();
                                    g += c.green();
                                    b += c.blue();
                                }
                            }
                            const quint64 n = quint64(k) * quint64(k);
                            out[x] = QRgba64::fromRgba64(quint16((r + n / 2) / n), quint16((g + n / 2) / n), quint16((b + n / 2) / n), 0xffff);
                        }
                    }
                }
                for (int e = 0; e < 2 && !m_deep; ++e) {
                    const QImage &eye = e ? m_right : m_left;
                    for (int y = 0; y < eh; ++y) {
                        QRgb *out = reinterpret_cast<QRgb *>(eyes.scanLine(y)) + e * ew;
                        if (k == 1) {
                            const QRgb *in = reinterpret_cast<const QRgb *>(eye.constScanLine((y0 + y) % h));
                            int sxp = x0 % w;
                            for (int x = 0; x < ew; ++x) {
                                out[x] = in[sxp];
                                if (++sxp == w) {
                                    sxp = 0;
                                }
                            }
                        } else {
                            for (int x = 0; x < ew; ++x) {
                                quint32 r = 0, g = 0, b = 0;
                                for (int j = 0; j < k; ++j) {
                                    const QRgb *in = reinterpret_cast<const QRgb *>(eye.constScanLine((y0 + y * k + j) % h));
                                    for (int i = 0; i < k; ++i) {
                                        const QRgb c = in[(x0 + x * k + i) % w];
                                        r += qRed(c);
                                        g += qGreen(c);
                                        b += qBlue(c);
                                    }
                                }
                                const quint32 n = quint32(k) * quint32(k);
                                out[x] = qRgb(int((r + n / 2) / n), int((g + n / 2) / n), int((b + n / 2) / n));
                            }
                        }
                    }
                }
                const bool ok = m_area->show(top->windowHandle(), inWindow, eyes);
                m_stereoShown = ok;
                m_stereoBits = ok ? m_area->bitsShown() : 8;
                if (ok) {
                    m_composedKey = key;
                    m_eyeShown = QSize(ew, eh);
                    m_stereoRect = QRect(m_canvas->mapTo(viewport(), inCanvas.topLeft()), inCanvas.size());
                    if (m_canvas->hole != inCanvas) {
                        m_canvas->hole = inCanvas;
                        m_canvas->update();
                    }
                } else if (!m_area->failure().isEmpty()) {
                    m_stereoFailureKind = 1;
                    m_stereoFailure = m_area->failure();
                }
            }
        }
    }
    if (!m_stereoShown) {
        m_eyeShown = QSize();
        m_stereoRect = QRect();
        if (!m_canvas->hole.isEmpty()) {
            m_canvas->hole = QRect();
            m_canvas->update();
        }
    }
    if (was != m_stereoShown || failedBefore != m_stereoFailure) {
        Q_EMIT stereoChanged();
    }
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
    if (base().isNull() || m_canvas->tile.isEmpty()) {
        return m_zoom;
    }
    return double(m_canvas->tile.width()) / base().width();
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

void PictureView::setLeastSize(const QSize &size)
{
    m_least = size;
    updateGeometry();
}

QSize PictureView::minimumSizeHint() const
{
    return m_least;
}

QRect PictureView::tileRect(int column, int row) const
{
    const QSize t = m_canvas->tile;
    return QRect(m_canvas->mapTo(viewport(), QPoint(column * t.width(), row * t.height())), t);
}

void PictureView::layoutPicture()
{
    m_canvas->image = m_image.isNull() ? m_left : m_image;
    m_canvas->tiles = m_tiled ? 3 : 1;
    m_canvas->showAlpha = m_showAlpha;
    if (base().isNull()) {
        m_canvas->tile = QSize();
        m_canvas->resize(0, 0);
        updateStereo();
        Q_EMIT zoomChanged();
        return;
    }
    QSize tile;
    if (m_fit) {
        // the room without scroll bars; three by three shares it
        const QSize room = maximumViewportSize() / m_canvas->tiles;
        tile = base().size().scaled(room.boundedTo(QSize(4096, 4096)), Qt::KeepAspectRatio);
        if (tile.width() > base().width()) { // enlarged: whole pixels only
            const int k = qMax(1, tile.width() / base().width());
            tile = base().size() * k;
        }
    } else {
        tile = QSize(qMax(1, int(std::lround(base().width() * m_zoom))), qMax(1, int(std::lround(base().height() * m_zoom))));
    }
    m_canvas->tile = tile;
    m_canvas->resize(tile * m_canvas->tiles);
    m_canvas->update();
    updateStereo();
    Q_EMIT zoomChanged();
}

void PictureView::resizeEvent(QResizeEvent *event)
{
    QScrollArea::resizeEvent(event);
    if (m_fit) {
        layoutPicture();
    } else {
        updateStereo();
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
