// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "stereoarea.h"

#include "wayland-viewporter-client-protocol.h"

#include <QEvent>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QPaintEvent>
#include <QPainter>
#include <QStyle>
#include <QStyleOption>
#include <QVariant>
#include <QWidget>
#include <QWindow>
#include <QtGui/qpa/qplatformwindow_p.h>

#include <cerrno>
#include <cstring>
#include <stereo-declare.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

Q_LOGGING_CATEGORY(lcStereoArea, "org.sparkylinux.stereowerkkzeug.stereoarea")

namespace
{
bool s_refuse = false;

// ---- the connection: Qt's own, with a queue of ours for what the area owns -----------------------------------
struct Link {
    wl_display *display = nullptr;
    wl_event_queue *queue = nullptr;
    wl_registry *registry = nullptr;
    wl_compositor *compositor = nullptr;
    wl_subcompositor *subcompositor = nullptr;
    wl_shm *shm = nullptr;
    wp_viewporter *viewporter = nullptr;
    bool deepFormat = false; // wl_shm offers xbgr16161616: 16 bits a channel
    bool announced = false; // the compositor offers kde_stereo_content_manager_v1
    bool started = false;   // the declaration library took it
    int error = 0;
    StereoArea::Desktop state = StereoArea::Desktop::NotWayland;
};

// what buffer formats the compositor takes through wl_shm (wl_shm.format, sent once for each)
void onShmFormat(void *data, wl_shm *, uint32_t format)
{
    if (format == WL_SHM_FORMAT_XBGR16161616) {
        static_cast<Link *>(data)->deepFormat = true;
    }
}
const wl_shm_listener shmListener = {onShmFormat};

void onGlobal(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
    auto *l = static_cast<Link *>(data);
    if (!strcmp(interface, wl_compositor_interface.name)) {
        l->compositor = static_cast<wl_compositor *>(wl_registry_bind(registry, name, &wl_compositor_interface, qMin(version, 4u)));
    } else if (!strcmp(interface, wl_subcompositor_interface.name)) {
        l->subcompositor = static_cast<wl_subcompositor *>(wl_registry_bind(registry, name, &wl_subcompositor_interface, 1));
    } else if (!strcmp(interface, wl_shm_interface.name)) {
        l->shm = static_cast<wl_shm *>(wl_registry_bind(registry, name, &wl_shm_interface, 1));
        wl_shm_add_listener(l->shm, &shmListener, l);
    } else if (!strcmp(interface, wp_viewporter_interface.name)) {
        l->viewporter = static_cast<wp_viewporter *>(wl_registry_bind(registry, name, &wp_viewporter_interface, 1));
    } else if (!strcmp(interface, "kde_stereo_content_manager_v1")) {
        l->announced = true;
    }
}
void onGlobalRemove(void *, wl_registry *, uint32_t)
{
}
const wl_registry_listener registryListener = {onGlobal, onGlobalRemove};

Link &link()
{
    static Link l;
    static bool asked = false;
    if (asked || !qGuiApp) {
        return l;
    }
    asked = true;
    if (QGuiApplication::platformName() != QLatin1String("wayland")) {
        return l;
    }
    auto *app = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
    l.display = app ? app->display() : nullptr;
    if (!l.display) {
        return l;
    }
    l.queue = wl_display_create_queue(l.display);
    auto *wrapper = static_cast<wl_display *>(wl_proxy_create_wrapper(l.display));
    wl_proxy_set_queue(reinterpret_cast<wl_proxy *>(wrapper), l.queue);
    l.registry = wl_display_get_registry(wrapper);
    wl_proxy_wrapper_destroy(wrapper);
    wl_registry_add_listener(l.registry, &registryListener, &l);
    wl_display_roundtrip_queue(l.display, l.queue);
    wl_display_roundtrip_queue(l.display, l.queue); // once more: wl_shm says its formats after it is bound
    if (!l.announced || !l.compositor || !l.subcompositor || !l.shm || !l.viewporter) {
        l.state = StereoArea::Desktop::NoProtocol;
        return l;
    }
    const int rc = stereo_declare_wayland_init(l.display, l.queue);
    if (rc < 0) {
        l.error = -rc;
        l.state = StereoArea::Desktop::LibraryFailed;
        return l;
    }
    wl_display_roundtrip_queue(l.display, l.queue);
    if (!stereo_supported_wayland()) {
        l.error = ENOTSUP;
        l.state = StereoArea::Desktop::LibraryFailed;
        stereo_declare_wayland_finish();
        return l;
    }
    l.started = true;
    l.state = StereoArea::Desktop::Takes;
    // the library's state ends with the program, before Qt lets the connection go
    QObject::connect(qGuiApp, &QCoreApplication::aboutToQuit, qGuiApp, [] {
        Link &k = link();
        if (k.started) {
            stereo_declare_wayland_finish();
            k.started = false;
            k.state = StereoArea::Desktop::NoProtocol;
        }
    });
    return l;
}

// ---- the window's ground: Qt paints none for a window with an alpha buffer -----------------------------------
class Ground : public QObject
{
public:
    using QObject::QObject;
    bool eventFilter(QObject *object, QEvent *event) override
    {
        if (event->type() != QEvent::Paint) {
            return false;
        }
        auto *window = static_cast<QWidget *>(object);
        QPainter painter(window);
        painter.setClipRegion(static_cast<QPaintEvent *>(event)->region());
        painter.fillRect(window->rect(), window->palette().brush(window->backgroundRole()));
        QStyleOption option;
        option.initFrom(window);
        window->style()->drawPrimitive(QStyle::PE_Widget, &option, &painter, window);
        return false;
    }
};

struct Buffer {
    bool deep = false; // 16 bits a channel
    wl_buffer *buffer = nullptr;
    uchar *data = nullptr;
    size_t size = 0;
    QSize pixels;
    bool busy = false;
};
void onRelease(void *data, wl_buffer *)
{
    static_cast<Buffer *>(data)->busy = false;
}
const wl_buffer_listener bufferListener = {onRelease};

void dropBuffer(Buffer &b)
{
    if (b.buffer) {
        wl_buffer_destroy(b.buffer);
    }
    if (b.data) {
        munmap(b.data, b.size);
    }
    b = {};
}

bool makeBuffer(Buffer &b, Link &l, const QSize &pixels, bool deep)
{
    const int stride = pixels.width() * (deep ? 8 : 4);
    const size_t size = size_t(stride) * size_t(pixels.height());
    const int fd = memfd_create("stereowerkkzeug-eyes", MFD_CLOEXEC);
    if (fd < 0) {
        return false;
    }
    if (ftruncate(fd, off_t(size)) < 0) {
        close(fd);
        return false;
    }
    void *data = mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (data == MAP_FAILED) {
        close(fd);
        return false;
    }
    wl_shm_pool *pool = wl_shm_create_pool(l.shm, fd, int(size));
    close(fd);
    // 16 bits a channel: red, green, blue and an unused fourth, each two bytes, the low byte first; that is
    // wl_shm's xbgr16161616 and the bytes of Qt's RGBX64 on this machine
    b.buffer = wl_shm_pool_create_buffer(pool, 0, pixels.width(), pixels.height(), stride, deep ? WL_SHM_FORMAT_XBGR16161616 : WL_SHM_FORMAT_XRGB8888);
    b.deep = deep;
    wl_shm_pool_destroy(pool);
    wl_proxy_set_queue(reinterpret_cast<wl_proxy *>(b.buffer), l.queue);
    wl_buffer_add_listener(b.buffer, &bufferListener, &b);
    b.data = static_cast<uchar *>(data);
    b.size = size;
    b.pixels = pixels;
    return true;
}
}

struct StereoArea::Private {
    int bits = 8;
    QPointer<QWindow> window;
    wl_surface *parent = nullptr;
    wl_surface *surface = nullptr;
    wl_subsurface *subsurface = nullptr;
    wp_viewport *viewport = nullptr;
    Buffer buffers[3];
    bool declared = false;
    bool shown = false;
    QRect placed;
    QString failure;
};

StereoArea::Desktop StereoArea::desktop()
{
    return link().state;
}

QString StereoArea::detail()
{
    const Link &l = link();
    return l.error ? QString::fromLocal8Bit(strerror(l.error)) : QString();
}

bool StereoArea::prepareWindow(QWidget *window)
{
    if (isPrepared(window)) {
        return true;
    }
    if (desktop() != Desktop::Takes || window->windowHandle() || window->testAttribute(Qt::WA_WState_Created)) {
        return false;
    }
    window->setAttribute(Qt::WA_TranslucentBackground);
    window->setProperty("swzStereoPrepared", true);
    window->installEventFilter(new Ground(window));
    return true;
}

bool StereoArea::isPrepared(const QWidget *window)
{
    return window && window->property("swzStereoPrepared").toBool();
}

void StereoArea::refuseForTest(bool refuse)
{
    s_refuse = refuse;
}

StereoArea::StereoArea(QObject *parent)
    : QObject(parent)
    , d(std::make_unique<Private>())
{
}

StereoArea::~StereoArea()
{
    reset();
}

bool StereoArea::shown() const
{
    return d->shown;
}

int StereoArea::bitsShown() const
{
    return d->shown ? d->bits : 8;
}

QString StereoArea::failure() const
{
    return d->failure;
}

void StereoArea::reset()
{
    Link &l = link();
    if (d->declared && l.started) {
        stereo_remove_wayland(d->surface);
    }
    if (d->viewport) {
        wp_viewport_destroy(d->viewport);
    }
    if (d->subsurface) {
        wl_subsurface_destroy(d->subsurface);
    }
    if (d->surface) {
        wl_surface_destroy(d->surface);
    }
    for (Buffer &b : d->buffers) {
        dropBuffer(b);
    }
    if (l.display && (d->surface || d->subsurface)) {
        wl_display_flush(l.display);
    }
    d = std::make_unique<Private>();
}

void StereoArea::hide()
{
    if (d->surface && d->shown) {
        wl_surface_attach(d->surface, nullptr, 0, 0);
        wl_surface_commit(d->surface);
        wl_display_flush(link().display);
    }
    d->shown = false;
}

bool StereoArea::show(QWindow *window, const QRect &rect, const QImage &eyes)
{
    Link &l = link();
    if (l.state != Desktop::Takes || !window || !window->isVisible() || rect.isEmpty() || eyes.isNull()) {
        hide();
        return false;
    }
    // 16 bits a channel go to the desktop as they are where it offers a buffer format that holds them
    const bool deep = eyes.depth() == 64 && l.deepFormat;
    auto *native = window->nativeInterface<QNativeInterface::Private::QWaylandWindow>();
    wl_surface *parent = native ? native->surface() : nullptr;
    if (!parent) {
        // the window has no surface yet (or no more): nothing to stand below. Not a failure: asked again later.
        hide();
        return false;
    }
    if (d->window != window || d->parent != parent) {
        reset();
    }
    if (!d->failure.isEmpty()) {
        return false; // said once; asked again only after reset()
    }
    if (!d->surface) {
        d->window = window;
        d->parent = parent;
        d->surface = wl_compositor_create_surface(l.compositor);
        d->subsurface = wl_subcompositor_get_subsurface(l.subcompositor, d->surface, parent);
        wl_subsurface_place_below(d->subsurface, parent);
        wl_subsurface_set_desync(d->subsurface);
        d->viewport = wp_viewporter_get_viewport(l.viewporter, d->surface);
        // the pointer goes to the window above, never to the picture
        wl_region *nothing = wl_compositor_create_region(l.compositor);
        wl_surface_set_input_region(d->surface, nothing);
        wl_region_destroy(nothing);
        // declared before the first picture is attached, once
        const int rc = s_refuse || qEnvironmentVariableIsSet("SWZ_STEREO_REFUSE")
            ? -ENOTSUP
            : stereo_declare_wayland(d->surface, STEREO_SBS_FULL, STEREO_CLASS_NONE, STEREO_SUBCLASS_UNSPECIFIED);
        if (rc < 0) {
            d->failure = QString::fromLocal8Bit(strerror(-rc));
            qCWarning(lcStereoArea).noquote() << "the compositor's stereo declaration failed (" << d->failure << "): the picture is shown in 2D";
            return false;
        }
        d->declared = true;
    }
    wl_display_dispatch_queue_pending(l.display, l.queue);
    Buffer *buffer = nullptr;
    for (Buffer &b : d->buffers) {
        if (b.busy) {
            continue;
        }
        if (b.buffer && (b.pixels != eyes.size() || b.deep != deep)) {
            dropBuffer(b);
        }
        if (!b.buffer && !makeBuffer(b, l, eyes.size(), deep)) {
            continue;
        }
        buffer = &b;
        break;
    }
    if (!buffer) {
        return d->shown; // every buffer is still with the compositor: the picture before stays a moment longer
    }
    const QImage::Format wanted = deep ? QImage::Format_RGBX64 : QImage::Format_RGB32;
    const QImage rgb = eyes.format() == wanted ? eyes : eyes.convertToFormat(wanted);
    const size_t rowBytes = size_t(rgb.width()) * (deep ? 8 : 4);
    for (int y = 0; y < rgb.height(); ++y) {
        memcpy(buffer->data + size_t(y) * rowBytes, rgb.constScanLine(y), rowBytes);
    }
    d->bits = deep ? 16 : 8;
    // the window's surface starts at Qt's own frame, when Qt draws one
    const QRect placed = rect.translated(window->frameMargins().left(), window->frameMargins().top());
    if (placed != d->placed) {
        wl_subsurface_set_position(d->subsurface, placed.x(), placed.y());
        wp_viewport_set_destination(d->viewport, placed.width(), placed.height());
        wl_region *opaque = wl_compositor_create_region(l.compositor);
        wl_region_add(opaque, 0, 0, placed.width(), placed.height());
        wl_surface_set_opaque_region(d->surface, opaque);
        wl_region_destroy(opaque);
        d->placed = placed;
        window->requestUpdate(); // the place of a subsurface is taken with its parent's next commit
    }
    buffer->busy = true;
    wl_surface_attach(d->surface, buffer->buffer, 0, 0);
    wl_surface_damage_buffer(d->surface, 0, 0, rgb.width(), rgb.height());
    wl_surface_commit(d->surface);
    wl_display_flush(l.display);
    d->shown = true;
    return true;
}
