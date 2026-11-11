// Real input for the window's proof: pointer moves, buttons and keys sent to the compositor (KWin's
// org_kde_kwin_fake_input, as the edition's proof rig uses it), which hands them to the window as it hands a
// person's. Nothing is posted into the program from inside: a click that the compositor does not deliver
// changes nothing, and the proof fails.
//
// The steps run in a thread of their own, so that the window's thread stays in its event loop the whole time,
// also inside a drag (which runs a loop of its own until the button is let go).
// Licence: BSD 2-clause, see ../../LICENSE.txt. The protocol description (fake-input.xml) is KDE's, LGPL-2.1-or-later.
#pragma once

#include <QPoint>
#include <QString>
#include <functional>

struct wl_display;
struct org_kde_kwin_fake_input;

class RealInput
{
public:
    RealInput();
    ~RealInput();
    /// False when the compositor offers no fake input (KWin needs KWIN_WAYLAND_NO_PERMISSION_CHECKS=1).
    bool connected() const { return m_fake != nullptr; }

    // The steps. Each returns when the compositor has taken the request and a moment has passed for the window.
    void move(const QPoint &screen);
    void press(int button = 0x110);   // BTN_LEFT
    void release(int button = 0x110);
    void click(const QPoint &screen, int button = 0x110);
    /// Press at `from`, move to `to` in steps, call `held` (if any) with the button still down, let go.
    void drag(const QPoint &from, const QPoint &to, const std::function<void()> &held = {});
    /// Press and release evdev keys together: key({29, 49}) is Ctrl+N.
    void key(std::initializer_list<int> codes);
    /// Type text on a US layout: letters, digits, space and . / - _ only.
    void text(const QString &text);
    void wait(int ms);

    /// How many requests were sent, for the record.
    int sent() const { return m_sent; }

    enum Key { Esc = 1, Minus = 12, Backspace = 14, Tab = 15, Enter = 28, Ctrl = 29, Shift = 42, Alt = 56, Space = 57, F2 = 60, Up = 103, Left = 105, Right = 106, Down = 108, Insert = 110, Delete = 111,
               A = 30, B = 48, H = 35, N = 49, O = 24, P = 25, S = 31, T = 20, Z = 44, One = 2 };

private:
    void flush(int ms);

    wl_display *m_display = nullptr;
    org_kde_kwin_fake_input *m_fake = nullptr;
    int m_sent = 0;
};

/// Runs `steps` in a thread of its own while this thread, the window's, keeps its event loop turning; returns
/// when the steps are done. False when the compositor does not take fake input (nothing was sent), or when
/// the steps took longer than `seconds`.
bool runInput(const std::function<void(RealInput &)> &steps, int seconds = 120);
/// From inside the steps: run `f` in the window's thread and wait for it (to read what the window shows now).
void onWindow(const std::function<void()> &f);
