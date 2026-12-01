// Milestone 8's proofs: the material view (a real 3D scene, two cameras), 16 bits a channel, and what the person
// asks of a fit. Included by editor-proof.cpp, inside its own namespace, after stereo-scenarios.inc and
// fit-scenarios.inc.

/// The bounding box of the object's pixels (red well above blue; the wall is grey) inside `area`, in the area's
/// own pixels: first column, last column, first row, last row. -1 when there is none.
struct Box {
    int x0 = -1, x1 = -1, y0 = -1, y1 = -1;
    QString text() const { return QStringLiteral("columns %1..%2, rows %3..%4").arg(x0).arg(x1).arg(y0).arg(y1); }
    int apart(const Box &o) const { return qMax(qMax(qAbs(x0 - o.x0), qAbs(x1 - o.x1)), qMax(qAbs(y0 - o.y0), qAbs(y1 - o.y1))); }
};

Box objectBox(const QImage &eye, const QRect &area)
{
    Box b;
    for (int y = 0; y < area.height(); ++y) {
        const QRgb *row = reinterpret_cast<const QRgb *>(eye.constScanLine(area.y() + y)) + area.x();
        for (int x = 0; x < area.width(); ++x) {
            if (qRed(row[x]) - qBlue(row[x]) > 30) {
                if (b.x0 < 0 || x < b.x0) b.x0 = x;
                if (x > b.x1) b.x1 = x;
                if (b.y0 < 0) b.y0 = y;
                b.y1 = y;
            }
        }
    }
    return b;
}

/// Where the object's outline must fall in an eye's picture of `side` pixels, for the camera at `ex` across:
/// predicted here from the scene's published numbers alone (swz_material_scene), for two cameras with parallel
/// axes that look through one window at the object's centre.
Box predictedBox(int shape, double ex, int side, double yawTurns, double pitchTurns)
{
    float sc[7];
    swz_material_scene(sc);
    const double D = sc[0], HH = sc[1], R = sc[4], PH = sc[5], CH = sc[6];
    const double halfW = HH; // the picture is square
    QList<QPointF> pts;
    if (shape == 0) {
        // the tangent lines from the camera: across in the plane y = 0, upright at the tangent circle
        const double L = std::hypot(ex, D), al = std::asin(R / L), th = std::atan2(-ex, D);
        pts << QPointF(ex + D * std::tan(th - al), 0) << QPointF(ex + D * std::tan(th + al), 0);
        const double yt = R * std::sqrt(1 - (R / L) * (R / L)), zt = D * (1 - (R / L) * (R / L));
        pts << QPointF(0, yt * D / zt) << QPointF(0, -yt * D / zt);
    } else {
        const double half = shape == 1 ? PH : CH;
        const double sp = std::sin(2 * M_PI * pitchTurns), cp = std::cos(2 * M_PI * pitchTurns), sy = std::sin(2 * M_PI * yawTurns), cy = std::cos(2 * M_PI * yawTurns);
        for (int sx = -1; sx <= 1; sx += 2) {
            for (int syy = -1; syy <= 1; syy += 2) {
                for (int sz = -1; sz <= 1; sz += 2) {
                    if (shape == 1 && sz > 0) {
                        continue;
                    }
                    double x = sx * half, y = syy * half, z = shape == 1 ? 0 : sz * CH;
                    // turned about the axis across, then about the upright one, then set at the object's distance
                    const double y1 = y * cp - z * sp, z1 = y * sp + z * cp;
                    const double x2 = x * cy + z1 * sy, z2 = -x * sy + z1 * cy + D;
                    pts << QPointF(ex + (x2 - ex) * D / z2, y1 * D / z2);
                }
            }
        }
    }
    double xmin = 1e9, xmax = -1e9, ymin = 1e9, ymax = -1e9;
    for (const QPointF &p : std::as_const(pts)) {
        const double px = (p.x() / halfW + 1) / 2 * side, py = (1 - p.y() / HH) / 2 * side;
        xmin = qMin(xmin, px);
        xmax = qMax(xmax, px);
        ymin = qMin(ymin, py);
        ymax = qMax(ymax, py);
    }
    Box b;
    // a pixel belongs to the object when its centre does
    b.x0 = int(std::ceil(xmin - 0.5));
    b.x1 = int(std::floor(xmax - 0.5));
    b.y0 = int(std::ceil(ymin - 0.5));
    b.y1 = int(std::floor(ymax - 0.5));
    return b;
}

// The material view: the texture on a sphere, a plane and a cube. A plain red texture, so that the object's
// outline can be read from the compositor's own picture of the screen: each eye against the prediction.
int materialView(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    PictureView *view = pv->view();
    check(QStringLiteral("the fixture opens (a project that is not stereo)"), openFixture(w, QStringLiteral("stereo-step")) && doc->stereo().kind == SWZ_STEREO_NONE);
    const quint32 red = opNamed(doc, QStringLiteral("red"));
    check(QStringLiteral("the desktop takes a stereo declaration; Show in 3D is marked from the start"), StereoArea::desktop() == StereoArea::Desktop::Takes && StereoArea::isPrepared(w) && w->show3DAction()->isChecked());
    // room for a picture of 512 pixels at its own size: the other panels are put away and the preview's is widened
    for (QDockWidget *d : w->findChildren<QDockWidget *>()) {
        if (d != w->previewDock()) {
            d->hide();
        }
    }
    QTest::qWait(300);
    w->resizeDocks({w->previewDock()}, {640}, Qt::Horizontal);
    w->resizeDocks({w->previewDock()}, {700}, Qt::Vertical);
    QTest::qWait(400);
    check(QStringLiteral("the red texture is selected by a click"), clickOp(w, red) && waitFor([&] { return w->canvas()->selected() == red; }, 3000) && previewSettled(w));
    check(QStringLiteral("the texture itself, in a project that is not stereo: one view, nothing in 3D"), !pv->shownInStereo() && pv->leftEye().isNull() && pv->shownOn() == -1);
    // render resolution per eye: at most 512 pixels (the 3D menu's second entry), so that a pixel of the scene is a pixel of the screen
    w->resolutionAction()->setCurrentItem(int(MainWindow::eyeWidths().indexOf(512)));
    Q_EMIT w->resolutionAction()->indexTriggered(int(MainWindow::eyeWidths().indexOf(512)));
    check(QStringLiteral("View, Show the Picture On: the menu offers the texture itself, a sphere, a plane and a cube; the texture itself is the start"),
          w->shownOnAction()->actions().size() == 4 && w->shownOnAction()->currentItem() == 0 && w->actionCollection()->action(QStringLiteral("preview_shown_on")) == w->shownOnAction());
    const char *names[3] = {"sphere", "plane", "cube"};
    for (int shape = 0; shape < 3; ++shape) {
        const QString nm = QLatin1String(names[shape]);
        w->shownOnAction()->setCurrentItem(shape + 1);
        Q_EMIT w->shownOnAction()->indexTriggered(shape + 1);
        check(QStringLiteral("%1: chosen from the menu's entry, the preview is in 3D without another click (stereo by default)").arg(nm), stereoSettled(w, true) && pv->shownOn() == shape && !pv->leftEye().isNull() && pv->stereoSaid().isEmpty(),
              pv->stereoSaid() + pv->refusal());
        check(QStringLiteral("%1: pixel for pixel, by a click").arg(nm), clickAction(w, pv->actualSizeAction()) && stereoSettled(w, true) && qFuzzyCompare(view->zoom(), 1.0));
        check(QStringLiteral("%1: each eye is 512 by 512 pixels and is handed over whole, into a place of that size").arg(nm), pv->leftEye().size() == QSize(512, 512) && view->eyeSizeShown() == QSize(512, 512) && view->stereoRect().size() == QSize(512, 512),
              QStringLiteral("eye %1x%2, shown %3x%4 in %5x%6").arg(pv->leftEye().width()).arg(pv->leftEye().height()).arg(view->eyeSizeShown().width()).arg(view->eyeSizeShown().height()).arg(view->stereoRect().width()).arg(view->stereoRect().height()));
        Eyes e = captureEyes(QStringLiteral("m0%1-%2-two-cameras").arg(shape + 1).arg(nm));
        const QRect area = areaOnScreen(w);
        check(QStringLiteral("%1: the compositor drew two eyes; outside the 3D area not one pixel differs between them").arg(nm), e.taken && e.two && differing(e, e.left.rect(), area) == 0,
              QStringLiteral("%1 differ outside").arg(differing(e, e.left.rect(), area)));
        float sc[7];
        swz_material_scene(sc);
        const double apart = sc[2];
        const Box got[2] = {objectBox(e.left, area), objectBox(e.right, area)};
        const Box want[2] = {predictedBox(shape, -apart / 2, 512, pv->objectYaw(), pv->objectPitch()), predictedBox(shape, apart / 2, 512, pv->objectYaw(), pv->objectPitch())};
        for (int k = 0; k < 2; ++k) {
            check(QStringLiteral("%1, the %2 eye of the screen: the object's outline lies where two cameras with parallel axes put it, within one pixel").arg(nm, k ? QStringLiteral("right") : QStringLiteral("left")), got[k].x0 >= 0 && got[k].apart(want[k]) <= 1,
                  QStringLiteral("measured %1; predicted %2").arg(got[k].text(), want[k].text()));
        }
        check(QStringLiteral("%1: no vertical difference between the eyes").arg(nm), got[0].y0 == got[1].y0 && got[0].y1 == got[1].y1, got[0].text() + QStringLiteral(" and ") + got[1].text());
        const int dl = got[1].x0 - got[0].x0, dr = got[1].x1 - got[0].x1, wl = want[1].x0 - want[0].x0, wr = want[1].x1 - want[0].x1;
        check(QStringLiteral("%1: its left and right edge lie %2 and %3 pixels apart between the eyes (the right eye minus the left); predicted %4 and %5").arg(nm).arg(dl).arg(dr).arg(wl).arg(wr),
              qAbs(dl - wl) <= 1 && qAbs(dr - wr) <= 1 && (dl != 0 || dr != 0));
        // control: cameras twice as far apart would put the outline elsewhere
        if (shape == 2) {
            const Box wide[2] = {predictedBox(shape, -apart, 512, pv->objectYaw(), pv->objectPitch()), predictedBox(shape, apart, 512, pv->objectYaw(), pv->objectPitch())};
            check(QStringLiteral("control: a prediction for cameras twice as far apart does not fit the cube"), got[0].apart(wide[0]) > 1 || got[1].apart(wide[1]) > 1,
                  QStringLiteral("measured %1; for the wrong cameras %2").arg(got[0].text(), wide[0].text()));
        }
    }
    // the object is turned by the menu's entry: another picture
    const QImage before = pv->leftEye();
    w->actionCollection()->action(QStringLiteral("preview_turn_right"))->trigger();
    check(QStringLiteral("Turn the Object Right: the cube is drawn again, turned"), waitFor([&] { return !pv->busy() && pv->leftEye() != before; }, 15000) && stereoSettled(w, true));
    check(QStringLiteral("picture: the cube, turned, in the window"), capture(QStringLiteral("m04-cube-turned")));
    // exported as the two eyes the preview shows
    const QString path = outDir + QStringLiteral("/cube.pns");
    QString said;
    const bool exported = w->exportStereoTo(path, &said);
    swz_pns_info_t info{};
    const QByteArray bytes = fileBytes(path);
    check(QStringLiteral("Export the Stereo Picture: the two eyes of the object as a stereo PNG with sTER, each eye 512 by 512, read back"),
          exported && swz_pns_info(reinterpret_cast<const uint8_t *>(bytes.constData()), size_t(bytes.size()), &info) == 0 && info.eye_width == 512 && info.height == 512 && info.mode == 1 && info.bits == 8, said);
    // the 2D control: the person's opt-out. One camera, in the middle; both eyes of the screen the same picture
    check(QStringLiteral("3D menu, Show in 3D: unmarked by a click"), menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && !w->show3DAction()->isChecked() && stereoSettled(w, false));
    check(QStringLiteral("with 3D off the object is drawn by one camera: the two halves that were drawn are the same picture"), waitFor([&] { return !pv->busy() && !pv->leftEye().isNull() && pv->leftEye() == pv->rightEye(); }, 15000));
    Eyes off = captureEyes(QStringLiteral("m05-cube-one-camera"));
    check(QStringLiteral("the 2D control: both eyes of the screen are the same picture, to the last pixel"), off.taken && differing(off, off.left.rect()) == 0, QStringLiteral("%1 pixels differ").arg(differing(off, off.left.rect())));
    check(QStringLiteral("3D menu, Show in 3D: marked again by a click, and the cube is in 3D again"), menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && w->show3DAction()->isChecked() && stereoSettled(w, true));
    // the program draws its own scene: three 3D options and no more, and no swap
    bool swapOffered = false;
    for (QAction *a : w->actionCollection()->actions()) {
        swapOffered |= a->text().contains(QStringLiteral("wap"), Qt::CaseInsensitive);
    }
    check(QStringLiteral("the 3D menu still holds its three entries and no more; no action swaps eyes"), w->findChild<QMenu *>(QStringLiteral("stereo")) && w->findChild<QMenu *>(QStringLiteral("stereo"))->actions().size() == 3 && !swapOffered);
    // back to the texture itself
    w->shownOnAction()->setCurrentItem(0);
    Q_EMIT w->shownOnAction()->indexTriggered(0);
    check(QStringLiteral("The Texture Itself: the preview shows the texture again, one view"), stereoSettled(w, false) && pv->shownOn() == -1 && pv->leftEye().isNull() && pv->image().size() == QSize(256, 256),
          QStringLiteral("%1x%2").arg(pv->image().width()).arg(pv->image().height()));
    return 0;
}

// 16 bits a channel: the project's own value, through the preview, the 3D area and the exported picture.
int depthSixteen(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    check(QStringLiteral("the fixture opens; its pictures have 8 bits a channel, and the View menu says so"), openFixture(w, QStringLiteral("stereo-step")) && doc->bits() == 8 && w->depthAction()->currentItem() == 0);
    const quint32 picture = opNamed(doc, QStringLiteral("picture"));
    check(QStringLiteral("the noise is selected and drawn with 8 bits"), clickOp(w, picture) && previewSettled(w, [&] { return !pv->checksum().isEmpty(); }) && pv->bitsDrawn() == 8 && pv->image().depth() == 32);
    const QString sum8 = pv->checksum();
    w->depthAction()->setCurrentItem(1);
    Q_EMIT w->depthAction()->indexTriggered(1);
    check(QStringLiteral("View, Bits per Channel, 16 Bits: one step in the journal under the person's name; the project says 16"), doc->bits() == 16 && doc->journal().size() == 1 && !doc->journal().constLast().partner, doc->journal().isEmpty() ? QString() : doc->journal().constLast().label);
    check(QStringLiteral("the preview's picture is drawn again with 16 bits a channel, and the window says what it shows of them"),
          previewSettled(w, [&] { return pv->bitsDrawn() == 16; }) && pv->image().depth() == 64 && pv->checksum() != sum8 && pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text().contains(QStringLiteral("16")),
          pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text());
    // how many different values red takes in the drawn picture: more than 8 bits can hold
    QSet<quint16> levels;
    const QImage deep = pv->image().convertToFormat(QImage::Format_RGBA64);
    for (int y = 0; y < deep.height(); ++y) {
        const QRgba64 *row = reinterpret_cast<const QRgba64 *>(deep.constScanLine(y));
        for (int x = 0; x < deep.width(); ++x) {
            levels.insert(row[x].red());
        }
    }
    check(QStringLiteral("the drawn picture holds %1 different values of red: more than the 256 that 8 bits hold").arg(levels.size()), levels.size() > 256);
    // the project made stereo, its own brightness the relief: the two eyes keep 16 bits to the desktop
    StereoView st;
    st.kind = SWZ_STEREO_RELIEF;
    st.first = picture;
    st.luma = true;
    st.behind = 60;
    check(QStringLiteral("the project is made stereo (the picture and its own brightness as the relief) and is in 3D"), doc->setStereo(st, QStringLiteral("Stereo: a picture and its relief")) && stereoSettled(w, true) && pv->leftEye().depth() == 64, pv->stereoSaid());
    const int shown = pv->view()->stereoBitsShown();
    const QString facts = pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text();
    check(QStringLiteral("the 3D area: the desktop took the two eyes with %1 bits a channel, and the window says which").arg(shown), (shown == 16 || shown == 8) && facts.count(QLatin1Char('\n')) >= 3, facts);
    out << "said: the 3D picture went to the desktop with " << shown << " bits a channel\n";
    Eyes e = captureEyes(QStringLiteral("d01-16-bits-in-3d"));
    check(QStringLiteral("the compositor drew two eyes, and they differ inside the 3D area"), e.taken && e.two && differing(e, areaOnScreen(w)) > 500, QString::number(differing(e, areaOnScreen(w))));
    // exported, and read back two ways: by the core's reader and by Qt's own PNG reader
    const QString path = outDir + QStringLiteral("/noise-16.pns");
    QString said;
    const bool exported = w->exportStereoTo(path, &said);
    swz_pns_info_t info{};
    const QByteArray bytes = fileBytes(path);
    check(QStringLiteral("Export the Stereo Picture: a stereo PNG of 16 bits a channel whose sBIT says 15 are significant; its samples hold more than 8 bits"),
          exported && swz_pns_info(reinterpret_cast<const uint8_t *>(bytes.constData()), size_t(bytes.size()), &info) == 0 && info.bits == 16 && info.significant == 15 && info.mode == 1 && info.red_levels > 256 && info.beyond_eight > 1000,
          said + QStringLiteral(" | red takes %1 values, %2 samples beyond 8 bits").arg(info.red_levels).arg(info.beyond_eight));
    QImageReader reader(path, "png");
    const QImage back = reader.read();
    QSet<quint16> backLevels;
    if (!back.isNull() && back.depth() == 64) {
        const QImage b64 = back.convertToFormat(QImage::Format_RGBA64);
        for (int y = 0; y < b64.height(); ++y) {
            const QRgba64 *row = reinterpret_cast<const QRgba64 *>(b64.constScanLine(y));
            for (int x = 0; x < int(info.eye_width); ++x) {
                backLevels.insert(row[x].red());
            }
        }
    }
    check(QStringLiteral("Qt's own PNG reader reads the file as 16 bits a channel, with %1 different values of red in the left eye").arg(backLevels.size()), !back.isNull() && back.depth() == 64 && backLevels.size() > 256,
          QStringLiteral("depth %1, %2").arg(back.depth()).arg(reader.errorString()));
    // undone: 8 bits again
    check(QStringLiteral("both steps undone: the project's pictures have 8 bits again, and the menu follows"), doc->undo() && doc->undo() && doc->bits() == 8 && w->depthAction()->currentItem() == 0 && previewSettled(w, [&] { return pv->bitsDrawn() == 8; }) && pv->checksum() == sum8);
    return 0;
}

// What the person asks of a fit: four procedures, then sixteen laid over one. The stand-in fitter (it fits
// nothing) speaks the fitter's lines and joins as the fitter's own commands do; the window places what comes back
// with the code it had.
int fitOptions(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    qputenv("SWZ_FITTER", qgetenv("SWZ_FAKE_FITTER"));
    check(QStringLiteral("a new project"), w->newProject() && doc->journal().isEmpty());
    raiseDock(w->fitDock());
    QString said;
    check(QStringLiteral("a picture is chosen; the tool says how it will be fitted: as the fitter starts, with nothing asked"), fit->choosePicture(fx + QStringLiteral("/wall.png"), &said) && fit->options().arguments().isEmpty() && !fit->optionsLabel()->text().isEmpty(), said);
    QScrollArea *fitScroll = w->findChild<QScrollArea *>(QStringLiteral("fitScroll"));
    check(QStringLiteral("at 1280 by 800 the Fit tool with its new button and sentence fits its dock"), fitScroll && fitScroll->horizontalScrollBar()->maximum() == 0 && fit->width() <= fitScroll->viewport()->width(),
          QStringLiteral("tool %1 wide (at least %2)").arg(fit->width()).arg(fit->minimumSizeHint().width()));
    // the dialog, opened by a click
    check(QStringLiteral("How to Fit, by a click: its window opens"), clickWidget(fit->optionsButton()) && waitFor([&] { return w->findChild<FitOptionsDialog *>() && w->findChild<FitOptionsDialog *>()->isVisible(); }, 5000));
    FitOptionsDialog *dialog = w->findChild<FitOptionsDialog *>();
    if (!dialog) {
        return 1;
    }
    QTest::qWait(400);
    check(QStringLiteral("the dialog fits the screen, and every choice stands as the fitter starts: one procedure, nothing underneath, the seam smooth, every size of noise, straight thin joints, nothing asked for"),
          dialog->height() <= 800 && dialog->width() <= 1280 && dialog->proceduresBox()->currentData().toString() == QLatin1String("1") && dialog->underBox()->currentData().toString().isEmpty()
              && dialog->seamBox()->currentData().toString() == QLatin1String("smooth") && !dialog->bandsBox()->currentData().toBool() && !dialog->jointsBox()->currentData().toBool() && dialog->askBoxes().size() == 8
              && std::none_of(dialog->askBoxes().cbegin(), dialog->askBoxes().cend(), [](QCheckBox *b) { return b->isChecked(); }) && dialog->proceduresBox()->count() == 7,
          QStringLiteral("%1x%2").arg(dialog->width()).arg(dialog->height()));
    check(QStringLiteral("picture: the dialog in this language"), capture(QStringLiteral("f01-how-to-fit")));
    dialog->proceduresBox()->setCurrentIndex(dialog->proceduresBox()->findData(QStringLiteral("4")));
    // the dialog is a window of its own, placed by the compositor: it is answered by the Enter key, a real key
    dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok)->setFocus();
    runInput([&](RealInput &in) {
        in.key({RealInput::Enter});
        in.wait(300);
    });
    check(QStringLiteral("Four procedures chosen; OK by the Enter key: the tool says it, and the fit will be asked for four"),
          waitFor([&] { return fit->options().procedures == QLatin1String("4"); }, 5000) && fit->options().arguments() == QStringList({QStringLiteral("--procedures"), QStringLiteral("4")}),
          fit->options().arguments().join(QLatin1Char(' ')));
    const QString sentenceFour = fit->optionsLabel()->text();
    check(QStringLiteral("Fit the Picture, by a click: the fit runs and its procedure is placed"), clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->placedFirst() != 0; }, 60000), fit->stateLabel()->text());
    OpView top;
    check(QStringLiteral("what was asked of the fitter's adapter: four procedures; what stands on the page: a Quad over four procedures, each a stack of its own, as one step of the person's"),
          fit->lastAsk() == QStringList({QStringLiteral("--procedures"), QStringLiteral("4")}) && doc->op(fit->placedFirst(), &top) && top.className == QLatin1String("Quad") && doc->journal().size() == 1 && !doc->journal().constLast().partner
              && doc->pageOps(pageNamed(doc, fit->lastName())).size() > 41,
          QStringLiteral("%1, %2 operators, %3 steps").arg(top.className).arg(doc->pageOps(pageNamed(doc, fit->lastName())).size()).arg(doc->journal().size()));
    check(QStringLiteral("the comparison draws the four procedures as one picture"), waitFor([&] { return !fit->comparing() && !fit->procedureView()->image().isNull(); }, 60000) && !fit->procedureChecksum().isEmpty());
    check(QStringLiteral("picture: four procedures placed"), capture(QStringLiteral("f02-four-placed")));
    // sixteen laid over one, by their height, the tiles meeting by keep, a bevel asked for
    FitOptions o;
    o.procedures = QStringLiteral("16");
    o.under = QStringLiteral("1");
    o.laidBy = QStringLiteral("height");
    o.amount = 1.0;
    o.seam = QStringLiteral("keep");
    o.sevenBands = true;
    o.asks = {QStringLiteral("bevel")};
    fit->setOptions(o);
    check(QStringLiteral("other choices: the tool's sentence changes"), fit->optionsLabel()->text() != sentenceFour);
    const int stepsBefore = int(doc->journal().size());
    check(QStringLiteral("the fit runs again and places its answer"), clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->lastAsk().size() > 2 && fit->placedFirst() != 0 && doc->journal().size() >= stepsBefore + 3; }, 120000), fit->stateLabel()->text());
    const QStringList wanted = {QStringLiteral("--layers"), QStringLiteral("1,16"), QStringLiteral("--mask"), QStringLiteral("height"), QStringLiteral("--amount"), QStringLiteral("1.000"), QStringLiteral("--seam"), QStringLiteral("keep"),
                                QStringLiteral("--option"), QStringLiteral("bands=7"), QStringLiteral("--option"), QStringLiteral("on=bevel")};
    check(QStringLiteral("what was asked: sixteen procedures laid over one by their height, the seam keep, the seven finest bands, a bevel; what stands on the page: a Stack; each result alone and the two laid over each other are three steps"),
          fit->lastAsk() == wanted && doc->op(fit->placedFirst(), &top) && top.className == QLatin1String("Stack") && doc->journal().size() == stepsBefore + 3 && fit->stepList()->count() == 3,
          fit->lastAsk().join(QLatin1Char(' ')) + QStringLiteral(" | %1, %2 steps").arg(top.className).arg(doc->journal().size() - stepsBefore));
    check(QStringLiteral("Undo walks back: the sixteen alone stand on the page, a Grid"), doc->undo() && doc->op(doc->pageOps(pageNamed(doc, fit->lastName())).constLast().id, &top), top.className);
    check(QStringLiteral("picture: the layered result"), capture(QStringLiteral("f03-sixteen-over-one")));
    out << "said: " << fit->optionsButton()->text() << " | " << fit->optionsLabel()->text() << "\n";
    // row 1022: the neighbours' margin each tile is fitted with (swz-fit --overlap) and what the picture shows (swz-fit
    // --kind), in the same window, by real input
    fit->setOptions(FitOptions());
    const QString plainSaid = fit->optionsLabel()->text();
    // the dialog that is shown (a closed one deletes itself later)
    auto shownDialog = [&]() -> FitOptionsDialog * {
        const QList<FitOptionsDialog *> all = w->findChildren<FitOptionsDialog *>();
        for (FitOptionsDialog *d : all) {
            if (d->isVisible()) {
                return d;
            }
        }
        return nullptr;
    };
    // a check's detail is read after its condition (the arguments of a call are evaluated in no set order)
    const bool idle = waitFor([&] { return !fit->busy() && !fit->comparing() && fit->optionsButton()->isEnabled(); }, 120000);
    check(QStringLiteral("the tool is idle again: its How to Fit button can be pressed"), idle, fit->stateLabel()->text());
    // the layered fit, Undo and the capture leave another dock in front: the Fit tool is raised again, as at the start
    raiseDock(w->fitDock());
    QTest::qWait(200);
    const QString buttonSeen = QStringLiteral("button visible %1, enabled %2, %3 dialogs before").arg(fit->optionsButton()->isVisible()).arg(fit->optionsButton()->isEnabled()).arg(w->findChildren<FitOptionsDialog *>().size());
    check(QStringLiteral("How to Fit again, by a click: its window opens"), clickWidget(fit->optionsButton()) && waitFor([&] { return shownDialog() != nullptr; }, 5000), buttonSeen);
    dialog = shownDialog();
    if (!dialog) {
        return 1;
    }
    QTest::qWait(400);
    check(QStringLiteral("the neighbours' margin starts as the fitter starts, 0.125, and waits for tiles; what the picture shows starts not said, three choices, open for one procedure; the dialog still fits the screen"),
          qAbs(dialog->overlapBox()->value() - 0.125) < 1e-9 && !dialog->overlapBox()->isEnabled() && dialog->kindBox()->count() == 3 && dialog->kindBox()->currentData().toString() == QLatin1String("none")
              && dialog->kindBox()->isEnabled() && dialog->height() <= 800 && dialog->width() <= 1280,
          QStringLiteral("%1x%2, margin %3").arg(dialog->width()).arg(dialog->height()).arg(dialog->overlapBox()->value()));
    check(QStringLiteral("picture: How to Fit with the margin and the kind"), capture(QStringLiteral("f04-how-to-fit-margin-kind")));
    dialog->kindBox()->setCurrentIndex(dialog->kindBox()->findData(QStringLiteral("bark")));
    dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok)->setFocus();
    runInput([&](RealInput &in) {
        in.key({RealInput::Enter});
        in.wait(300);
    });
    const bool barkSaid = waitFor([&] { return fit->options().kind == QLatin1String("bark"); }, 5000);
    check(QStringLiteral("Bark chosen; OK by the Enter key: the fit will be asked for bark's relief, and the tool says so"),
          barkSaid && fit->options().arguments() == QStringList({QStringLiteral("--kind"), QStringLiteral("bark")}) && fit->optionsLabel()->text() != plainSaid,
          fit->options().arguments().join(QLatin1Char(' ')) + QStringLiteral(" | ") + fit->optionsLabel()->text());
    check(QStringLiteral("How to Fit once more, by a click"), waitFor([&] { return shownDialog() == nullptr && fit->optionsButton()->isEnabled(); }, 5000) && clickWidget(fit->optionsButton()) && waitFor([&] { return shownDialog() != nullptr; }, 5000));
    dialog = shownDialog();
    if (!dialog) {
        return 1;
    }
    QTest::qWait(400);
    check(QStringLiteral("the kind said before is shown"), dialog->kindBox()->currentData().toString() == QLatin1String("bark"));
    dialog->proceduresBox()->setCurrentIndex(dialog->proceduresBox()->findData(QStringLiteral("4")));
    check(QStringLiteral("four procedures: the margin opens, and the kind said before stays open and said (a kind's relief is drawn in tiles too)"),
          dialog->overlapBox()->isEnabled() && dialog->kindBox()->isEnabled() && dialog->kindBox()->currentData().toString() == QLatin1String("bark"));
    dialog->overlapBox()->setValue(0);
    dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok)->setFocus();
    runInput([&](RealInput &in) {
        in.key({RealInput::Enter});
        in.wait(300);
    });
    const bool bareSaid = waitFor([&] { return fit->options().procedures == QLatin1String("4") && fit->options().overlap == 0; }, 5000);
    check(QStringLiteral("a margin of 0 asked for four procedures of bark: each tile fitted on its own pixels alone, and its relief by its kind"),
          bareSaid && fit->options().arguments() == QStringList({QStringLiteral("--procedures"), QStringLiteral("4"), QStringLiteral("--overlap"), QStringLiteral("0.000"), QStringLiteral("--kind"), QStringLiteral("bark")}),
          fit->options().arguments().join(QLatin1Char(' ')));
    const bool fittedBare = clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->lastAsk().contains(QStringLiteral("--overlap")) && fit->lastAsk().contains(QStringLiteral("--kind")) && fit->placedFirst() != 0; }, 60000);
    check(QStringLiteral("Fit the Picture with a margin of 0: the adapter is asked for it and the procedure is placed"), fittedBare,
          fit->lastAsk().join(QLatin1Char(' ')) + QStringLiteral(" | ") + fit->stateLabel()->text());
    // row 1022, continuation 4: the tone between tiles, two choices of the person (swz-fit --tile-tone and --join-tone),
    // and thirty-two procedures, in the same window, by real input
    const bool idleAgain = waitFor([&] { return !fit->busy() && !fit->comparing() && fit->optionsButton()->isEnabled() && shownDialog() == nullptr; }, 120000);
    check(QStringLiteral("How to Fit for the tone between tiles, by a click"), idleAgain && clickWidget(fit->optionsButton()) && waitFor([&] { return shownDialog() != nullptr; }, 5000));
    dialog = shownDialog();
    if (!dialog) {
        return 1;
    }
    QTest::qWait(400);
    check(QStringLiteral("a tile's tone and each tile's mean colour start as the fitter starts (its own procedure, the photograph), two choices each, open for four procedures; the dialog still fits the screen"),
          dialog->tileToneBox()->count() == 2 && dialog->joinToneBox()->count() == 2 && dialog->tileToneBox()->currentData().toString() == QLatin1String("own")
              && dialog->joinToneBox()->currentData().toString() == QLatin1String("photograph") && dialog->tileToneBox()->isEnabled() && dialog->joinToneBox()->isEnabled() && dialog->height() <= 800 && dialog->width() <= 1280,
          QStringLiteral("%1x%2").arg(dialog->width()).arg(dialog->height()));
    dialog->proceduresBox()->setCurrentIndex(dialog->proceduresBox()->findData(QStringLiteral("1")));
    check(QStringLiteral("one procedure: both tone choices wait for tiles"), !dialog->tileToneBox()->isEnabled() && !dialog->joinToneBox()->isEnabled());
    dialog->proceduresBox()->setCurrentIndex(dialog->proceduresBox()->findData(QStringLiteral("8x4")));
    dialog->tileToneBox()->setCurrentIndex(dialog->tileToneBox()->findData(QStringLiteral("join")));
    dialog->joinToneBox()->setCurrentIndex(dialog->joinToneBox()->findData(QStringLiteral("tiles")));
    check(QStringLiteral("thirty-two procedures, eight across: both tone choices open; the other of each chosen (the join's tone, the tiles' own means)"),
          dialog->tileToneBox()->isEnabled() && dialog->joinToneBox()->isEnabled());
    check(QStringLiteral("picture: How to Fit with the tone between tiles"), capture(QStringLiteral("f05-how-to-fit-tone")));
    dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok)->setFocus();
    runInput([&](RealInput &in) {
        in.key({RealInput::Enter});
        in.wait(300);
    });
    const bool toneSaid = waitFor([&] { return fit->options().procedures == QLatin1String("8x4") && fit->options().joinTone == QLatin1String("tiles"); }, 5000);
    const QStringList toneWanted = {QStringLiteral("--procedures"), QStringLiteral("8x4"), QStringLiteral("--overlap"), QStringLiteral("0.000"), QStringLiteral("--tile-tone"), QStringLiteral("join"),
                                    QStringLiteral("--join-tone"), QStringLiteral("tiles"), QStringLiteral("--kind"), QStringLiteral("bark")};
    check(QStringLiteral("OK by the Enter key: the fit will be asked for thirty-two procedures with the join's tone and the tiles' own means, and the tool says thirty-two"),
          toneSaid && fit->options().arguments() == toneWanted && fit->optionsLabel()->text().contains(i18nc("@info", "thirty-two procedures, eight across and four down")),
          fit->options().arguments().join(QLatin1Char(' ')) + QStringLiteral(" | ") + fit->optionsLabel()->text());
    const bool fittedTone = clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->lastAsk().contains(QStringLiteral("--join-tone")) && fit->placedFirst() != 0; }, 120000);
    // (the tone as the fit starts, each tile's own and the photograph's means, is asked by sending nothing: swz-fit's own steps
    // in tests/run-all.sh show what it then gives the fitter)
    OpView toneTop;
    check(QStringLiteral("Fit the Picture with them: the adapter is asked for them and a Grid of eight by four stands on the page"),
          fittedTone && fit->lastAsk() == toneWanted && doc->op(fit->placedFirst(), &toneTop) && toneTop.className == QLatin1String("Grid"),
          fit->lastAsk().join(QLatin1Char(' ')) + QStringLiteral(" | ") + toneTop.className + QStringLiteral(" | ") + fit->stateLabel()->text());
    // with one procedure the choices are kept in the window but never sent (swz-fit refuses them there)
    FitOptions one;
    one.tileTone = QStringLiteral("join");
    one.joinTone = QStringLiteral("tiles");
    check(QStringLiteral("one procedure with both tone choices made: nothing is sent for them, and the sentence is the plain one"),
          one.arguments().isEmpty() && one.said() == FitOptions().said(), one.arguments().join(QLatin1Char(' ')));
    return 0;
}
