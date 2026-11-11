// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "realinput.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QThread>
#include <atomic>
#include <cstring>
#include <thread>
#include <wayland-client.h>

extern "C" {
#include "fake-input-client-protocol.h"
}

namespace
{
void global(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
    if (std::strcmp(interface, org_kde_kwin_fake_input_interface.name) == 0) {
        *static_cast<org_kde_kwin_fake_input **>(data) =
            static_cast<org_kde_kwin_fake_input *>(wl_registry_bind(registry, name, &org_kde_kwin_fake_input_interface, version < 4 ? version : 4));
    }
}
void globalRemove(void *, wl_registry *, uint32_t)
{
}
const wl_registry_listener listener = {global, globalRemove};
}

RealInput::RealInput()
{
    m_display = wl_display_connect(nullptr);
    if (!m_display) {
        return;
    }
    wl_registry *registry = wl_display_get_registry(m_display);
    wl_registry_add_listener(registry, &listener, &m_fake);
    wl_display_roundtrip(m_display);
    if (m_fake) {
        org_kde_kwin_fake_input_authenticate(m_fake, "editor-proof", "the window's proof sends the person's input");
        wl_display_roundtrip(m_display);
    }
}

RealInput::~RealInput()
{
    if (m_display) {
        wl_display_roundtrip(m_display);
        wl_display_disconnect(m_display);
    }
}

void RealInput::flush(int ms)
{
    ++m_sent;
    wl_display_roundtrip(m_display); // the compositor has taken the request
    QThread::msleep(ms);
}

void RealInput::wait(int ms)
{
    QThread::msleep(ms);
}

void RealInput::move(const QPoint &screen)
{
    org_kde_kwin_fake_input_pointer_motion_absolute(m_fake, wl_fixed_from_int(screen.x()), wl_fixed_from_int(screen.y()));
    flush(25);
}

void RealInput::press(int button)
{
    org_kde_kwin_fake_input_button(m_fake, uint32_t(button), WL_POINTER_BUTTON_STATE_PRESSED);
    flush(40);
}

void RealInput::release(int button)
{
    org_kde_kwin_fake_input_button(m_fake, uint32_t(button), WL_POINTER_BUTTON_STATE_RELEASED);
    flush(60);
}

void RealInput::click(const QPoint &screen, int button)
{
    move(screen);
    wait(60);
    press(button);
    release(button);
    wait(120);
}

void RealInput::drag(const QPoint &from, const QPoint &to, const std::function<void()> &held)
{
    move(from);
    wait(80);
    press();
    wait(80);
    // a hand's way: a first small move that starts the drag, then on to the place, slower at the end
    const int steps = 14;
    for (int i = 1; i <= steps; ++i) {
        move(QPoint(from.x() + (to.x() - from.x()) * i / steps, from.y() + (to.y() - from.y()) * i / steps));
    }
    move(to + QPoint(1, 1));
    move(to);
    wait(250);
    if (held) {
        held();
    }
    release();
    wait(250);
}

void RealInput::key(std::initializer_list<int> codes)
{
    for (int c : codes) {
        org_kde_kwin_fake_input_keyboard_key(m_fake, uint32_t(c), WL_KEYBOARD_KEY_STATE_PRESSED);
        flush(25);
    }
    for (auto it = std::rbegin(codes); it != std::rend(codes); ++it) {
        org_kde_kwin_fake_input_keyboard_key(m_fake, uint32_t(*it), WL_KEYBOARD_KEY_STATE_RELEASED);
        flush(25);
    }
    wait(60);
}

void RealInput::text(const QString &text)
{
    static const char row1[] = "qwertyuiop", row2[] = "asdfghjkl", row3[] = "zxcvbnm", digits[] = "1234567890";
    for (const QChar qc : text) {
        const char c = qc.toLatin1();
        const char lower = char(std::tolower(static_cast<unsigned char>(c)));
        int code = 0;
        bool shift = c != lower;
        if (const char *p = std::strchr(row1, lower); p && lower) {
            code = 16 + int(p - row1);
        } else if (const char *p2 = std::strchr(row2, lower); p2 && lower) {
            code = 30 + int(p2 - row2);
        } else if (const char *p3 = std::strchr(row3, lower); p3 && lower) {
            code = 44 + int(p3 - row3);
        } else if (const char *p4 = std::strchr(digits, c); p4 && c) {
            code = 2 + int(p4 - digits);
        } else if (c == ' ') {
            code = 57;
        } else if (c == '.') {
            code = 52;
        } else if (c == '/') {
            code = 53;
        } else if (c == '-') {
            code = 12;
        } else if (c == '_') {
            code = 12;
            shift = true;
        } else {
            qFatal("RealInput::text cannot type '%c'", c);
        }
        if (shift) {
            key({Shift, code});
        } else {
            key({code});
        }
    }
}

namespace
{
std::atomic<bool> inputDone{false};
std::atomic<bool> inputSent{false};
}

bool runInput(const std::function<void(RealInput &)> &steps, int seconds)
{
    inputDone = false;
    inputSent = false;
    std::thread worker([&] {
        RealInput input;
        if (input.connected()) { // without the compositor's leave nothing can be sent, and the caller is told
            steps(input);
            inputSent = true;
        }
        inputDone = true;
    });
    QElapsedTimer clock;
    clock.start();
    while (!inputDone && clock.elapsed() < qint64(seconds) * 1000) {
        QCoreApplication::processEvents(QEventLoop::AllEvents | QEventLoop::WaitForMoreEvents, 20);
    }
    const bool done = inputDone;
    if (!done) {
        // the steps stand still (a window that never answered): the proof ends here, said by the caller
        worker.detach();
        return false;
    }
    worker.join();
    return inputSent;
}

void onWindow(const std::function<void()> &f)
{
    QMetaObject::invokeMethod(QCoreApplication::instance(), f, Qt::BlockingQueuedConnection);
}
