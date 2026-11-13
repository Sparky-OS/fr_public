// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#include "preview.h"
#include "core.h"
#include "pictureview.h"
#include "stereoarea.h"

#include <KLocalizedString>
#include <KMessageWidget>
#include <QAction>
#include <QHBoxLayout>
#include <QLabel>
#include <QPainter>
#include <QLocale>
#include <QLineEdit>
#include <QToolButton>
#include <QVBoxLayout>
#include <cmath>

Preview::Preview(Document *doc, QWidget *parent)
    : QWidget(parent)
    , m_doc(doc)
{
    auto *layout = new QVBoxLayout(this);
    m_message = new KMessageWidget(this);
    m_message->setObjectName(QStringLiteral("previewMessage"));
    m_message->setCloseButtonVisible(false);
    m_message->setWordWrap(true);
    m_message->hide();
    layout->addWidget(m_message);
    m_stereoMessage = new KMessageWidget(this);
    m_stereoMessage->setObjectName(QStringLiteral("previewStereoMessage"));
    m_stereoMessage->setCloseButtonVisible(false);
    m_stereoMessage->setWordWrap(true);
    m_stereoMessage->setMessageType(KMessageWidget::Warning);
    m_stereoMessage->hide();
    layout->addWidget(m_stereoMessage);

    m_pin = new QAction(QIcon::fromTheme(QStringLiteral("window-pin")), i18nc("@option:check keep the preview on one operator", "Pin the Preview"), this);
    m_pin->setCheckable(true);
    m_pin->setToolTip(i18nc("@info:tooltip", "Marked, the preview stays on the operator it shows now while you select and change others. Unmarked, it follows the selection."));
    m_fit = new QAction(QIcon::fromTheme(QStringLiteral("zoom-fit-best")), i18nc("@option:check show the picture as large as its room allows", "Fit the Picture"), this);
    m_fit->setCheckable(true);
    m_fit->setChecked(true);
    m_actual = new QAction(QIcon::fromTheme(QStringLiteral("zoom-original")), i18nc("@action one screen pixel for each pixel of the picture", "Pixel for Pixel"), this);
    m_zoomIn = new QAction(QIcon::fromTheme(QStringLiteral("zoom-in")), i18nc("@action", "Larger"), this);
    m_zoomOut = new QAction(QIcon::fromTheme(QStringLiteral("zoom-out")), i18nc("@action", "Smaller"), this);
    m_tiled = new QAction(QIcon::fromTheme(QStringLiteral("view-grid")), i18nc("@option:check show the picture three by three", "Tile Three by Three"), this);
    m_tiled->setCheckable(true);
    m_tiled->setToolTip(i18nc("@info:tooltip", "Shows the picture three by three, side by side, so that a seam between its edges can be seen."));

    m_photo = new QAction(QIcon::fromTheme(QStringLiteral("image-x-generic")), i18nc("@option:check show the stereo photograph the project works from", "Show the Photograph"), this);
    m_photo->setCheckable(true);
    m_photo->setEnabled(false);
    m_photo->setToolTip(i18nc("@info:tooltip", "Marked, the preview shows the stereo photograph the project works from, with the two procedures beside it once both eyes have one."));
    connect(m_photo, &QAction::toggled, this, [this] {
        m_soon.start();
    });

    auto *tools = new QHBoxLayout;
    for (QAction *a : {m_pin, m_fit, m_actual, m_zoomOut, m_zoomIn, m_tiled}) {
        auto *b = new QToolButton(this);
        b->setDefaultAction(a);
        b->setAutoRaise(true);
        tools->addWidget(b);
    }
    m_pin->setObjectName(QStringLiteral("previewPin"));
    tools->addStretch(1);
    layout->addLayout(tools);

    m_which = new QLabel(this);
    m_which->setObjectName(QStringLiteral("previewWhich"));
    m_which->setWordWrap(true);
    layout->addWidget(m_which);
    m_view = new PictureView(this);
    m_view->setObjectName(QStringLiteral("previewPicture"));
    m_view->setAccessibleName(i18nc("@info accessible name", "Picture of the operator"));
    layout->addWidget(m_view, 1);
    m_facts = new QLabel(this);
    m_facts->setObjectName(QStringLiteral("previewFacts"));
    m_facts->setWordWrap(true);
    layout->addWidget(m_facts);
    m_sum = new QLineEdit(this);
    m_sum->setObjectName(QStringLiteral("previewChecksum"));
    m_sum->setReadOnly(true);
    m_sum->setToolTip(i18nc("@info:tooltip", "SHA-256 of the picture: its width and height, then every byte. The same procedure gives the same checksum on every system."));
    m_sum->setAccessibleName(i18nc("@info accessible name", "Checksum of the picture"));
    layout->addWidget(m_sum);

    connect(m_pin, &QAction::toggled, this, &Preview::setPinned);
    connect(m_fit, &QAction::toggled, m_view, &PictureView::setFit);
    connect(m_actual, &QAction::triggered, this, [this] {
        m_view->setZoom(1.0);
    });
    connect(m_zoomIn, &QAction::triggered, this, [this] {
        m_view->setZoom(std::pow(2.0, std::floor(std::log2(m_view->zoom()) + 1.0001)));
    });
    connect(m_zoomOut, &QAction::triggered, this, [this] {
        m_view->setZoom(std::pow(2.0, std::ceil(std::log2(m_view->zoom()) - 1.0001)));
    });
    connect(m_tiled, &QAction::toggled, m_view, &PictureView::setTiled);
    connect(m_tiled, &QAction::toggled, this, [this] {
        startEyes(); // a relief's pixels are for the eye it is shown in: three by three is three pictures wide
    });
    connect(&m_eyesDrawing, &Drawing::finished, this, &Preview::eyesFinished);
    connect(m_view, &PictureView::stereoChanged, this, [this] {
        sayStereo();
        showFacts();
        Q_EMIT settled();
    });
    connect(m_view, &PictureView::zoomChanged, this, [this] {
        const QSignalBlocker b(m_fit);
        m_fit->setChecked(m_view->fit());
        showFacts();
    });

    m_soon.setSingleShot(true);
    m_soon.setInterval(0);
    connect(&m_soon, &QTimer::timeout, this, &Preview::start);
    connect(&m_drawing, &Drawing::finished, this, &Preview::finished);
    connect(doc, &Document::changed, this, [this] {
        m_soon.start();
    });
}

Preview::~Preview() = default;

void Preview::setOperator(quint32 id)
{
    m_id = id;
    if (!m_pinned) {
        m_soon.start();
    }
}

void Preview::setPinned(bool pinned)
{
    if (pinned && shownOperator() == 0) {
        // nothing to stay on: said, and the mark is taken back
        pinned = false;
        Q_EMIT m_doc->refused(i18nc("@info", "The preview shows no operator, so there is nothing to pin it to. Select an operator first."));
    }
    if (pinned != m_pin->isChecked()) {
        const QSignalBlocker b(m_pin);
        m_pin->setChecked(pinned);
    }
    if (pinned == m_pinned) {
        return;
    }
    m_pinnedId = pinned ? m_id : 0;
    m_pinned = pinned;
    m_soon.start();
    Q_EMIT pinnedChanged(m_pinned);
}

void Preview::setLimits(int memoryMb, double seconds)
{
    m_memoryMb = memoryMb;
    m_seconds = seconds;
    m_soon.start();
}

void Preview::setCanvas(int pixels)
{
    if (pixels == m_canvas) {
        return;
    }
    m_canvas = pixels;
    m_soon.start();
}

void Preview::setTextHandsOn(bool on)
{
    m_textHandsOn = on;
    m_soon.start();
}

void Preview::setShowAlpha(bool on)
{
    m_view->setShowAlpha(on);
}

void Preview::say(const QString &sentence)
{
    m_refusal = sentence;
    m_image = QImage();
    m_checksum.clear();
    m_facts_text.clear();
    m_seconds_taken = 0;
    m_view->setImage(QImage());
    if (!sentence.isEmpty()) {
        m_eyesDrawing.stop();
        m_left = QImage();
        m_right = QImage();
        m_view->setEyes(QImage(), QImage());
    }
    m_facts->clear();
    m_sum->clear();
    if (sentence.isEmpty()) {
        m_message->hide();
    } else {
        m_message->setMessageType(KMessageWidget::Error);
        m_message->setText(sentence);
        m_message->show();
    }
}

void Preview::start()
{
    m_drawing.stop(); // a newer picture is wanted: the older drawing ends
    OpView op;
    if (m_pinned && !m_doc->op(m_pinnedId, &op)) {
        // the operator the preview was pinned to is gone (removed, or its step undone): said, and it follows again
        setPinned(false);
        Q_EMIT m_doc->refused(i18nc("@info", "The operator the preview was pinned to is no longer in the project. The preview follows the selection again."));
        return;
    }
    const StereoView st = m_doc->stereo();
    m_photo->setEnabled(st.kind == SWZ_STEREO_PHOTOGRAPH && !m_photoLeft.isNull());
    if (m_photo->isChecked() && m_photo->isEnabled()) {
        // the photograph the project works from: its two eyes are the picture, the procedures stand beside them
        say(QString());
        m_which->setText(i18nc("@info what the preview shows", "The stereo photograph"));
        m_image = m_photoLeft;
        m_view->setImage(m_image);
        m_facts_text = i18nc("@info %1 width, %2 height", "each eye %1 × %2 pixels, as the photograph has them", QString::number(m_photoLeft.width()), QString::number(m_photoLeft.height()));
        showFacts();
        startEyes();
        Q_EMIT settled();
        return;
    }
    const quint32 id = shownOperator();
    if (id == 0 || !m_doc->op(id, &op)) {
        say(QString());
        m_which->clear();
        m_facts->setText(m_doc->isOpen() ? i18nc("@info", "No operator is selected.") : QString());
        Q_EMIT settled();
        return;
    }
    const QString title = op.name.isEmpty() ? op.className : i18nc("an operator's class and its name", "%1 “%2”", op.className, op.name);
    m_which->setText(m_pinned ? i18nc("@info %1 is an operator", "Pinned to %1", title) : title);
    QByteArray graph;
    QString refusal;
    if (!m_doc->packedGraph(id, &graph, &refusal)) {
        say(refusal);
        Q_EMIT settled();
        return;
    }
    m_drawing.start(graph, m_memoryMb, m_seconds, m_textHandsOn, m_canvas, m_doc->bits());
}

void Preview::setShownOn(int shape)
{
    if (shape == m_shape) {
        return;
    }
    m_shape = shape;
    m_soon.start();
}

void Preview::turnObject(double yaw, double pitch)
{
    m_yaw += yaw;
    m_yaw -= std::floor(m_yaw);
    m_pitch = qBound(-0.2, m_pitch + pitch, 0.2);
    if (m_shape >= 0) {
        startEyes();
    }
}

void Preview::finished(const Drawn &d)
{
    if (!d.ok) {
        say(d.refusal);
        Q_EMIT settled();
        return;
    }
    say(QString());
    m_image = d.image();
    m_texture = m_image;
    m_bitsDrawn = d.bits;
    m_checksum = d.checksum;
    m_seconds_taken = d.seconds;
    m_sum->setText(m_checksum);
    m_sum->setCursorPosition(0);
    m_facts_text = i18ncp("@info %2 width, %3 height, %4 seconds; %1 operators", "%2 × %3 pixels, %1 operator, %4 s", "%2 × %3 pixels, %1 operators, %4 s", int(d.ops), QString::number(d.width), QString::number(d.height),
                          QLocale().toString(d.seconds, 'f', 3));
    if (d.bits == 16) {
        // said, not passed over: where the chain is narrower than the project's pictures
        m_facts_text += QLatin1Char('\n') + i18nc("@info", "16 bits a channel (the operators hold 15). This window shows 8; saved and exported pictures keep 16.");
    }
    if (d.textHandedOn != 0) {
        m_facts_text += QLatin1Char('\n')
            + i18ncp("@info", "%1 Text operator handed its input on undrawn, as “Draw Past Text Operators” asks.", "%1 Text operators handed their input on undrawn, as “Draw Past Text Operators” asks.", int(d.textHandedOn));
    }
    if (!d.notes.isEmpty()) {
        // what the drawing said beside its picture (which font drew each text, a font that stood in, a missing
        // glyph): the core's sentences, said in the person's language by the catalogue
        m_facts_text += QLatin1Char('\n') + i18nc("@info %1 is one or more whole sentences about the picture just drawn, already in the person's language", "The drawing says: %1", d.notes);
    }
    if (m_shape < 0) {
        m_view->setImage(m_image);
    }
    showFacts();
    startEyes();
    if (m_shape < 0) {
        Q_EMIT settled();
    }
}

void Preview::set3D(bool on)
{
    if (on == m_3d) {
        return;
    }
    m_3d = on;
    startEyes();
}

void Preview::setLargestEye(int pixels)
{
    m_view->setLargestEye(pixels);
}

void Preview::setPhotograph(const QImage &left, const QImage &right)
{
    m_photoLeft = left;
    m_photoRight = right;
    m_soon.start();
}

bool Preview::shownInStereo() const
{
    return m_view->shownInStereo();
}

bool Preview::showsStereoPicture() const
{
    if (m_shape >= 0 && shownOperator() != 0 && !(m_photo->isChecked() && m_photo->isEnabled())) {
        return true; // the texture on an object is a scene with two eyes, whatever the project is
    }
    const StereoView st = m_doc->stereo();
    if (st.kind == SWZ_STEREO_NONE) {
        return false;
    }
    if (m_photo->isChecked() && m_photo->isEnabled()) {
        return true;
    }
    const quint32 id = shownOperator();
    if (id == 0) {
        return false;
    }
    return id == st.first || (st.kind != SWZ_STEREO_RELIEF && id == st.second);
}

// The two eyes of the project's stereo picture, drawn by the core in a process of its own like every picture.
void Preview::startEyes()
{
    m_eyesDrawing.stop();
    m_eyesRefusal.clear();
    if (!showsStereoPicture() || m_image.isNull()) {
        m_left = QImage();
        m_right = QImage();
        showEyes();
        return;
    }
    const StereoView st = m_doc->stereo();
    if (m_shape >= 0 && !(m_photo->isChecked() && m_photo->isEnabled())) {
        // the texture on an object: one world, two cameras. With 3D off, or on a desktop that takes no stereo
        // declaration, one camera in the middle draws the one picture the window shows.
        QByteArray job;
        QString refusal;
        const bool two = m_3d && StereoArea::isPrepared(window());
        const int largest = m_view->largestEye();
        const int side = largest > 0 ? qMin(largest, 1024) : 768;
        if (!m_doc->materialJob(shownOperator(), m_shape, two, side, side, m_yaw, m_pitch, &job, &refusal)) {
            m_left = QImage();
            m_right = QImage();
            m_eyesRefusal = refusal;
            say(refusal);
            showEyes();
            Q_EMIT settled();
            return;
        }
        m_eyesDrawing.start(job, m_memoryMb, m_seconds, m_textHandsOn, m_canvas, m_doc->bits());
        return;
    }
    if (st.kind == SWZ_STEREO_PHOTOGRAPH && (st.first == 0 || st.second == 0)) {
        // the procedures are still to be made: the photograph's eyes alone
        m_left = QImage();
        m_right = QImage();
        showEyes();
        return;
    }
    QByteArray job;
    QString refusal;
    // a relief's pixels are for an eye 1920 wide and scale with the eye the picture is shown in
    const quint32 eyeWidth = st.kind == SWZ_STEREO_RELIEF && m_view->tiled() ? quint32(m_image.width()) * 3 : 0;
    if (!m_doc->stereoJob(eyeWidth, &job, &refusal)) {
        m_left = QImage();
        m_right = QImage();
        m_eyesRefusal = refusal;
        showEyes();
        return;
    }
    m_eyesDrawing.start(job, m_memoryMb, m_seconds, m_textHandsOn, m_canvas, m_doc->bits());
}

void Preview::eyesFinished(const Drawn &d)
{
    if (!d.ok || d.width % 2 != 0) {
        m_left = QImage();
        m_right = QImage();
        m_eyesRefusal = d.refusal;
    } else {
        const QImage both = d.image();
        m_left = both.copy(0, 0, int(d.width / 2), int(d.height));
        m_right = both.copy(int(d.width / 2), 0, int(d.width / 2), int(d.height));
    }
    if (m_shape >= 0 && !(m_photo->isChecked() && m_photo->isEnabled())) {
        if (d.ok) {
            // what the window itself shows is the scene too: the left camera's picture (the one camera's, in 2D)
            m_image = m_left;
            m_view->setImage(m_image);
            m_facts_text = i18nc("@info %1 width, %2 height, %3 seconds", "the texture on an object, each eye %1 × %2 pixels, %3 s", QString::number(m_left.width()), QString::number(m_left.height()), QLocale().toString(d.seconds, 'f', 3));
            if (d.bits == 16) {
                m_facts_text += QLatin1Char('\n') + i18nc("@info", "16 bits a channel (the operators hold 15). This window shows 8; saved and exported pictures keep 16.");
            }
            if (!d.notes.isEmpty()) {
                // what the drawing of the texture said beside it: on an object it is said as on the flat picture
                m_facts_text += QLatin1Char('\n') + i18nc("@info %1 is one or more whole sentences about the picture just drawn, already in the person's language", "The drawing says: %1", d.notes);
            }
        } else {
            say(d.refusal);
        }
    }
    showEyes();
    Q_EMIT settled();
}

// What goes to the view: nothing in 2D; the two eyes in 3D. A photograph's eyes stand left of the procedures'.
void Preview::showEyes()
{
    QImage left = m_left, right = m_right;
    const bool photo = m_photo->isChecked() && m_photo->isEnabled();
    const StereoView st = m_doc->stereo();
    if (st.kind == SWZ_STEREO_PHOTOGRAPH && !m_photoLeft.isNull() && showsStereoPicture()) {
        if (left.isNull()) {
            left = m_photoLeft;
            right = m_photoRight;
        } else {
            // each as it is, side by side inside each eye: the photograph, then the procedure. Nothing is resized.
            const QSize size(m_photoLeft.width() + left.width(), qMax(m_photoLeft.height(), left.height()));
            QImage l(size, QImage::Format_RGB32), r(size, QImage::Format_RGB32);
            l.fill(Qt::black);
            r.fill(Qt::black);
            for (int e = 0; e < 2; ++e) {
                QPainter p(e ? &r : &l);
                p.drawImage(0, 0, e ? m_photoRight : m_photoLeft);
                p.drawImage(m_photoLeft.width(), 0, e ? right : left);
            }
            left = l;
            right = r;
        }
        if (photo) {
            m_image = left; // in 2D the photograph is shown by its left eye
            m_view->setImage(m_image);
        }
    }
    if (m_3d && StereoArea::isPrepared(window())) {
        m_view->setEyes(left, right);
    } else {
        m_view->setEyes(QImage(), QImage());
    }
    sayStereo();
    showFacts();
}

// Why a preview asked to show 3D stays 2D: said in the window, never a flat picture passed off as 3D.
void Preview::sayStereo()
{
    QString said;
    // 3D is marked from the start, so only a stereo project has something to say: one that is not stereo is
    // shown as it always was, on every desktop
    if (m_3d && (m_doc->stereo().kind != SWZ_STEREO_NONE || m_shape >= 0)) {
        const StereoArea::Desktop desk = StereoArea::desktop();
        if (desk == StereoArea::Desktop::NotWayland || desk == StereoArea::Desktop::NoProtocol) {
            said = i18nc("@info", "This desktop takes no stereo declaration, so the preview stays 2D. 3D needs a desktop that shows each eye its own picture, as the Stereo KWin desktop does; there, Display Settings turn a screen's 3D on.");
        } else if (desk == StereoArea::Desktop::LibraryFailed) {
            said = i18nc("@info %1 is the system's reason", "The desktop offers stereo, and declaring this picture to it failed (%1), so the preview stays 2D. Turn 3D off and on again, or start the program again; if it fails again, the desktop's stereo support needs repair.", StereoArea::detail());
        } else if (!StereoArea::isPrepared(window())) {
            said = i18nc("@info", "The preview is in a window of its own, where it cannot show 3D. Put it back into the main window to see the picture in 3D.");
        } else if (!m_eyesRefusal.isEmpty() && showsStereoPicture()) {
            said = m_eyesRefusal;
        } else if (m_view->stereoFailureKind() == 1) {
            said = i18nc("@info %1 is the system's reason", "The desktop offers stereo, and declaring this picture to it failed (%1), so the preview stays 2D. Turn 3D off and on again, or start the program again; if it fails again, the desktop's stereo support needs repair.", m_view->stereoFailure());
        } else if (m_view->stereoFailureKind() == 2) {
            said = i18nc("@info %1 is a size such as 6144 x 3072", "In this view each eye would be %1 pixels, more than one surface holds, so the preview stays 2D. Choose a smaller render resolution per eye in the 3D menu, or show the picture once instead of three by three.", m_view->stereoFailure());
        }
    }
    if (said == m_stereoSaid) {
        return;
    }
    m_stereoSaid = said;
    if (said.isEmpty()) {
        m_stereoMessage->hide();
    } else {
        m_stereoMessage->setText(said);
        m_stereoMessage->show();
    }
}

void Preview::showFacts()
{
    if (m_image.isNull()) {
        return;
    }
    // the drawing's size and time, and the size it is shown at
    const QString shown = m_view->tiled() ? i18nc("@info %1 is a percentage", "shown at %1 %, three by three", QLocale().toString(m_view->zoom() * 100, 'f', 0))
                                           : i18nc("@info %1 is a percentage", "shown at %1 %", QLocale().toString(m_view->zoom() * 100, 'f', 0));
    QString text = m_facts_text + QLatin1Char('\n') + shown;
    if (m_view->shownInStereo()) {
        const QSize eye = m_view->eyeSizeShown();
        text += i18nc("@info added to the line that says the size the picture is shown at; %1 width, %2 height", "; in 3D, each eye %1 × %2", QString::number(eye.width()), QString::number(eye.height()));
        if (m_bitsDrawn == 16) {
            text += QLatin1Char('\n') + (m_view->stereoBitsShown() == 16 ? i18nc("@info", "The desktop takes the 3D picture with 16 bits a channel.")
                                                                         : i18nc("@info", "The desktop takes no 16-bit picture here, so the 3D picture is handed over with 8 bits a channel."));
        }
    }
    m_facts->setText(text);
}
