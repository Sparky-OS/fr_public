// Stereo Werkkzeug, the KDE editor: the window's stereo part. The program's 3D options are three and no more:
// show in 3D, the render resolution per eye, and a way to the desktop's Display Settings. The program draws its
// own pictures, so it has no eye swap and no output formats: those are the desktop's, per screen.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "compareview.h"
#include "partnershub.h"
#include "core.h"
#include "document.h"
#include "fittool.h"
#include "mainwindow.h"
#include "pictureview.h"
#include "preview.h"
#include "stereoarea.h"
#include "stereopanel.h"

#include <KActionCollection>
#include <KConfigGroup>
#include <KLocalizedString>
#include <KSelectAction>
#include <KSharedConfig>
#include <KToggleAction>
#include <QDockWidget>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>

QList<int> MainWindow::eyeWidths()
{
    return {0, 4096, 2048, 1024, 512};
}

QList<int> MainWindow::canvasSizes()
{
    return {256, 512, 1024, 2048, 4096};
}

void MainWindow::setupStereo()
{
    KActionCollection *ac = actionCollection();
    // The modern operators have no size of their own, as werkkzeug3's have: they are drawn at the size asked for.
    // The person chooses it here, for the preview, the two sides of a step, what is exported, and partners' pictures.
    m_canvasAction = new KSelectAction(i18nc("@title:menu", "Draw Procedures Without a Size At"), this);
    m_canvasAction->setToolTip(i18nc("@info:tooltip", "The modern operators (Noise, Tiles, Ramp and the others the fitter builds with) draw at any size. This is the size the preview draws them at, in pixels on a side; werkkzeug3's own operators keep the size their parameters give."));
    ac->addAction(QStringLiteral("preview_canvas"), m_canvasAction);
    for (int size : canvasSizes()) {
        m_canvasAction->addAction(i18nc("@item:inmenu a picture's size; %1 is a number of pixels", "%1 × %1 Pixels", size));
    }
    const int keptCanvas = qMax(0, int(canvasSizes().indexOf(KSharedConfig::openConfig()->group(QStringLiteral("Preview")).readEntry("Canvas", 512))));
    m_canvasAction->setCurrentItem(keptCanvas);
    auto applyCanvas = [this](int index) {
        const int size = canvasSizes().value(index, 512);
        m_preview->setCanvas(size);
        m_compare->setCanvas(size);
        m_hub->setCanvas(size);
    };
    applyCanvas(keptCanvas);
    connect(m_canvasAction, &KSelectAction::indexTriggered, this, [applyCanvas](int index) {
        KConfigGroup g = KSharedConfig::openConfig()->group(QStringLiteral("Preview"));
        g.writeEntry("Canvas", canvasSizes().value(index, 512));
        g.sync();
        applyCanvas(index);
    });
    const KConfigGroup group = KSharedConfig::openConfig()->group(QStringLiteral("3D"));

    m_show3D = new KToggleAction(QIcon::fromTheme(QStringLiteral("view-preview")), i18nc("@option:check", "Show in 3D"), this);
    m_show3D->setToolTip(i18nc("@info:tooltip", "Marked, the preview shows a stereo project's picture with a picture for each eye, inside this window. Everything else in the window stays as it is, and a project that is not stereo is shown as before. Unmark it to see stereo projects flat; the choice is kept."));
    ac->addAction(QStringLiteral("stereo_enable"), m_show3D);
    // a stereo project opens in 3D on a desktop that shows each eye its own picture; unmarking this is the
    // person's choice and is kept
    m_show3D->setChecked(group.readEntry("Show", true));
    connect(m_show3D, &KToggleAction::toggled, this, [this](bool on) {
        KConfigGroup g = KSharedConfig::openConfig()->group(QStringLiteral("3D"));
        g.writeEntry("Show", on);
        g.sync();
        m_preview->set3D(on);
    });

    m_resolution = new KSelectAction(i18nc("@title:menu", "Render Resolution per Eye"), this);
    m_resolution->setToolTip(i18nc("@info:tooltip", "The size of each eye's picture as it is handed to the desktop. The picture's own size hands over every pixel as it was drawn; a smaller size makes large pictures lighter to show."));
    ac->addAction(QStringLiteral("stereo_resolution"), m_resolution);
    for (int w : eyeWidths()) {
        m_resolution->addAction(w == 0 ? i18nc("@item:inmenu render resolution per eye", "The Picture's Own Size") : i18nc("@item:inmenu render resolution per eye; %1 is a number of pixels", "At Most %1 Pixels Wide", w));
    }
    const int kept = qMax(0, int(eyeWidths().indexOf(group.readEntry("LargestEye", 0))));
    m_resolution->setCurrentItem(kept);
    m_preview->setLargestEye(eyeWidths().at(kept));
    connect(m_resolution, &KSelectAction::indexTriggered, this, [this](int index) {
        const int w = eyeWidths().value(index, 0);
        KConfigGroup g = KSharedConfig::openConfig()->group(QStringLiteral("3D"));
        g.writeEntry("LargestEye", w);
        g.sync();
        m_preview->setLargestEye(w);
    });

    m_displaySettings = new QAction(QIcon::fromTheme(QStringLiteral("preferences-desktop-display")), i18nc("@action:inmenu", "Display Settings…"), this);
    m_displaySettings->setToolTip(i18nc("@info:tooltip", "Opens the desktop's Display Settings, where each screen's 3D is turned on and its format, eye order and depth are set."));
    ac->addAction(QStringLiteral("stereo_display_settings"), m_displaySettings);
    connect(m_displaySettings, &QAction::triggered, this, &MainWindow::openDisplaySettings);

    // the project's side: its stereo picture as a new file, and its photograph
    m_exportStereo = new QAction(QIcon::fromTheme(QStringLiteral("document-export")), i18nc("@action:inmenu", "Export the Stereo Picture…"), this);
    m_exportStereo->setToolTip(i18nc("@info:tooltip", "Writes the two eyes the preview shows to a new file you name: a stereo PNG (.pns), the left eye first, marked so that stereo viewers show it in 3D."));
    ac->addAction(QStringLiteral("file_export_stereo"), m_exportStereo);
    connect(m_exportStereo, &QAction::triggered, this, &MainWindow::exportStereo);
    ac->addAction(QStringLiteral("preview_photograph"), m_preview->photographAction());
    auto enable = [this] {
        m_exportStereo->setEnabled(!m_preview->leftEye().isNull());
    };
    connect(m_preview, &Preview::settled, this, enable);
    enable();

    connect(m_stereo, &StereoPanel::photographChanged, m_preview, &Preview::setPhotograph);
    connect(m_stereo, &StereoPanel::photographChanged, m_fit, &FitTool::setPhotograph);
    m_fit->setPhotograph(m_stereo->photographLeft(), m_stereo->photographRight());
    // the Fit tool from the menu: its panel comes forward, and the picture is chosen
    auto *fitAction = new QAction(QIcon::fromTheme(QStringLiteral("insert-image")), i18nc("@action:inmenu", "Fit a Picture…"), this);
    fitAction->setToolTip(i18nc("@info:tooltip", "Finds a procedure for a picture you choose: the fitter reads the picture's pixels and lays operators that draw a picture like it on a new page."));
    ac->addAction(QStringLiteral("tools_fit"), fitAction);
    connect(fitAction, &QAction::triggered, this, &MainWindow::chooseFitPicture);
    connect(m_stereo, &StereoPanel::said, this, [this](const QString &sentence, bool isRefusal) {
        say(sentence, isRefusal);
    });
    connect(m_stereo, &StereoPanel::choosePhotographAsked, this, &MainWindow::choosePhotograph);
    m_preview->setPhotograph(m_stereo->photographLeft(), m_stereo->photographRight());
    m_preview->set3D(m_show3D->isChecked());
}

void MainWindow::openDisplaySettings()
{
    // KDE's own Display Settings page, as System Settings opens it
    const QString program = QStandardPaths::findExecutable(QStringLiteral("kcmshell6"));
    if (program.isEmpty() || !QProcess::startDetached(program, {QStringLiteral("kcm_kscreen")})) {
        say(i18nc("@info", "Display Settings could not be opened: the program kcmshell6 was not found or did not start. Open System Settings and choose Display & Monitor there."), true);
    }
}

void MainWindow::choosePhotograph()
{
    const QString path = QFileDialog::getOpenFileName(this, i18nc("@title:window", "Choose a Stereo Photograph"), QString(),
        i18nc("file dialog filters; keep the patterns in parentheses", "Stereo pictures (*.jps *.mpo *.pns *.png *.jpg *.jpeg *.tif *.tiff *.heic *.avif);;All files (*)"));
    if (!path.isEmpty()) {
        m_stereo->choosePhotograph(path);
    }
}

void MainWindow::chooseFitPicture()
{
    m_fitDock->show();
    m_fitDock->raise();
    const QString path = QFileDialog::getOpenFileName(this, i18nc("@title:window", "Choose a Picture to Fit"), QString(),
        i18nc("file dialog filters; keep the patterns in parentheses", "Pictures (*.png *.jpg *.jpeg *.webp *.tif *.tiff *.bmp *.ppm *.avif *.heic *.jxl);;All files (*)"));
    if (path.isEmpty()) {
        return;
    }
    QString text;
    if (!m_fit->choosePicture(path, &text)) {
        say(text, true);
    }
}

void MainWindow::exportStereo()
{
    QString path = QFileDialog::getSaveFileName(this, i18nc("@title:window", "Export the Stereo Picture"), QString(),
        i18nc("file dialog filter; keep the pattern in parentheses", "Stereo PNG pictures (*.pns)"));
    if (path.isEmpty()) {
        return;
    }
    if (!path.endsWith(QLatin1String(".pns"), Qt::CaseInsensitive)) {
        path += QLatin1String(".pns"); // the name desktops know a stereo PNG by
    }
    QString text;
    say(text, !exportStereoTo(path, &text));
}

bool MainWindow::exportStereoTo(const QString &path, QString *said)
{
    QImage left = m_preview->leftEye().convertToFormat(QImage::Format_RGBA8888), right = m_preview->rightEye().convertToFormat(QImage::Format_RGBA8888);
    if (!left.isNull() && left.size() == right.size() && m_preview->view()->tiled()) {
        // as the preview shows it: three by three, each eye the nine pictures side by side, copied
        QImage l(left.size() * 3, left.format()), r(left.size() * 3, left.format());
        for (int e = 0; e < 2; ++e) {
            const QImage &one = e ? right : left;
            QImage &sheet = e ? r : l;
            for (int y = 0; y < sheet.height(); ++y) {
                for (int k = 0; k < 3; ++k) {
                    memcpy(sheet.scanLine(y) + qsizetype(k) * one.width() * 4, one.constScanLine(y % one.height()), size_t(one.width()) * 4);
                }
            }
        }
        left = l;
        right = r;
    }
    if (left.isNull() || right.isNull() || left.size() != right.size()) {
        *said = i18nc("@info", "The preview shows no stereo picture to export. Select the project's stereo picture (the Stereo panel names it) and try again.");
        return false;
    }
    if (m_openedUrl.isLocalFile() && QFileInfo(path) == QFileInfo(m_openedUrl.toLocalFile())) {
        *said = i18nc("@info", "That is the project's own file. Choose another name for the picture.");
        return false;
    }
    const int w = left.width(), h = left.height();
    QByteArray pair(qsizetype(w) * 2 * h * 4, Qt::Uninitialized);
    for (int y = 0; y < h; ++y) {
        memcpy(pair.data() + qsizetype(y) * w * 8, left.constScanLine(y), size_t(w) * 4);
        memcpy(pair.data() + qsizetype(y) * w * 8 + qsizetype(w) * 4, right.constScanLine(y), size_t(w) * 4);
    }
    uint8_t *bytes = nullptr;
    size_t len = 0;
    if (swz_pns(reinterpret_cast<const uint8_t *>(pair.constData()), quint32(w), quint32(h), &bytes, &len) != 0) {
        *said = Core::said();
        return false;
    }
    QSaveFile file(path);
    const bool written = file.open(QIODevice::WriteOnly) && file.write(reinterpret_cast<const char *>(bytes), qint64(len)) == qint64(len) && file.commit();
    swz_free(bytes);
    if (!written) {
        *said = i18nc("@info %1 is a file, %2 the system's reason", "“%1” could not be written (%2). Nothing was changed.", path, file.errorString());
        return false;
    }
    // read back as any reader would: every part's checksum, the stereo mark in its place, each eye's size
    QFile back(path);
    quint32 eyeWidth = 0, height = 0, mode = 9;
    QByteArray read;
    if (!back.open(QIODevice::ReadOnly) || (read = back.readAll()).isEmpty()
        || swz_pns_check(reinterpret_cast<const uint8_t *>(read.constData()), size_t(read.size()), &eyeWidth, &height, &mode) != 0 || eyeWidth != quint32(w) || height != quint32(h)
        || mode != 1) {
        *said = i18nc("@info %1 is a file", "“%1” was written, and read back it is not the stereo picture that was exported. Do not rely on that file; export again.", path);
        return false;
    }
    *said = i18nc("@info %1 is a file, %2 and %3 a size", "Exported “%1”: a stereo PNG, the left eye first, each eye %2 × %3 pixels. It was read back and its stereo mark is in place.", path, QString::number(w), QString::number(h));
    return true;
}
