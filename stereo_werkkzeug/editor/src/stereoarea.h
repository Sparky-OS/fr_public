// Stereo Werkkzeug, the KDE editor: the 3D area of the preview. One surface of its own below the window, shown
// through a hole in it, holding both eyes side by side (the left eye first, each at the resolution it has) and
// declared once to the compositor as full side by side (kde-stereo-content-v1, through libstereo-declare). The
// window around it stays an ordinary window: the compositor shows it the same in both eyes.
// The pattern is the edition's (skill stereo-window-3d-area; Marble's StereoLayer and stereo-layer's Surface went
// this way first). Nothing of two eyes is ever attached to a surface the compositor did not take as stereo.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include <QImage>
#include <QObject>
#include <QPointer>
#include <QRect>
#include <QString>
#include <memory>

class QWidget;
class QWindow;

class StereoArea : public QObject
{
    Q_OBJECT
public:
    /// What the desktop this program runs on does with a stereo declaration.
    enum class Desktop {
        Takes,          ///< the compositor offers the stereo protocol and the library took it
        NotWayland,     ///< the program does not run as a Wayland client
        NoProtocol,     ///< a Wayland compositor that does not offer the stereo protocol (or lacks subsurfaces, shm or the viewporter)
        LibraryFailed,  ///< the protocol is offered and the declaration library could not start; detail() says why
    };
    static Desktop desktop();
    /// With LibraryFailed: the system's own words for the failure.
    static QString detail();

    /// Before the window is created: an alpha buffer for it, and its own ground painted everywhere but in the
    /// holes its 3D areas ask for. False, and nothing changed, when the desktop takes no declaration or the
    /// window already exists.
    static bool prepareWindow(QWidget *window);
    static bool isPrepared(const QWidget *window);

    explicit StereoArea(QObject *parent = nullptr);
    ~StereoArea() override;

    /// Shows `eyes` (two eyes side by side, opaque) at `rect` of the window. True when the surface is declared and
    /// holds the picture. False when it is not shown: failure() says why when that is a failure.
    bool show(QWindow *window, const QRect &rect, const QImage &eyes);
    /// Takes the picture away; the surface stays for the next one.
    void hide();
    /// Lets the surface go, with its declaration.
    void reset();
    bool shown() const;
    /// The bits of a channel of the picture the surface holds: 16 when `eyes` had 16 and the desktop offers a
    /// buffer format of 16 bits a channel (wl_shm's xbgr16161616), else 8.
    int bitsShown() const;
    /// Why the compositor's declaration failed for this surface, in the system's words; empty when nothing failed.
    QString failure() const;

    /// For the proofs: 1 makes every declaration fail as a compositor's refusal would (SWZ_STEREO_REFUSE in the
    /// environment does the same).
    static void refuseForTest(bool refuse);

private:
    struct Private;
    std::unique_ptr<Private> d;
};
