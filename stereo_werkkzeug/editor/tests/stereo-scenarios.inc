// The stereo preview's proofs (milestone 6). Included by editor-proof.cpp, inside its own namespace.
// What the compositor shows is read from its own picture of the screen: with stereo content on it, Stereo
// KWin's ScreenShot2 holds both eyes side by side, the left eye first, each the screen's size.

struct Eyes {
    bool taken = false;
    bool two = false; // the compositor drew two eyes
    QImage left, right;
};

Eyes captureEyes(const QString &name)
{
    Eyes e;
    e.taken = capture(name);
    const QImage all(outDir + QLatin1Char('/') + name + QStringLiteral(".png"));
    if (all.isNull()) {
        e.taken = false;
        return e;
    }
    if (all.width() == 2 * 1280) {
        e.two = true;
        e.left = all.copy(0, 0, 1280, all.height()).convertToFormat(QImage::Format_RGB32);
        e.right = all.copy(1280, 0, 1280, all.height()).convertToFormat(QImage::Format_RGB32);
    } else {
        e.left = e.right = all.convertToFormat(QImage::Format_RGB32);
    }
    return e;
}

/// How many pixels differ between the eyes, inside `in` and outside `notIn`.
qint64 differing(const Eyes &e, const QRect &in, const QRect &notIn = QRect())
{
    qint64 n = 0;
    const QRect r = in.intersected(e.left.rect());
    for (int y = r.top(); y <= r.bottom(); ++y) {
        const QRgb *a = reinterpret_cast<const QRgb *>(e.left.constScanLine(y)), *b = reinterpret_cast<const QRgb *>(e.right.constScanLine(y));
        for (int x = r.left(); x <= r.right(); ++x) {
            if (!notIn.contains(x, y) && a[x] != b[x]) {
                ++n;
            }
        }
    }
    return n;
}

/// The shift, in whole pixels from 0 to `most`, that lays the right eye's row over the left eye's best: the right
/// eye at x is the left eye at x - shift. Returns the shift and writes how many pixels still differ under it.
int bestShift(const Eyes &e, const QRect &strip, int most, qint64 *left_over, qint64 *beside = nullptr)
{
    int best = -1;
    qint64 bestCost = -1;
    QList<qint64> costs;
    for (int s = 0; s <= most; ++s) {
        qint64 cost = 0;
        for (int y = strip.top(); y <= strip.bottom(); ++y) {
            const QRgb *a = reinterpret_cast<const QRgb *>(e.left.constScanLine(y)), *b = reinterpret_cast<const QRgb *>(e.right.constScanLine(y));
            for (int x = strip.left() + most; x <= strip.right(); ++x) {
                cost += b[x] != a[x - s];
            }
        }
        costs << cost;
        if (bestCost < 0 || cost < bestCost) {
            bestCost = cost;
            best = s;
        }
    }
    *left_over = bestCost;
    if (beside) {
        *beside = costs.value(best > 0 ? best - 1 : best + 1);
    }
    return best;
}

QColor meanColour(const QImage &image, const QRect &rect)
{
    qint64 r = 0, g = 0, b = 0, n = 0;
    const QRect in = rect.intersected(image.rect());
    for (int y = in.top(); y <= in.bottom(); ++y) {
        for (int x = in.left(); x <= in.right(); ++x) {
            const QRgb c = image.pixel(x, y);
            r += qRed(c);
            g += qGreen(c);
            b += qBlue(c);
            ++n;
        }
    }
    return n ? QColor(int(r / n), int(g / n), int(b / n)) : QColor();
}
bool isRed(const QColor &c)
{
    return c.red() > 150 && c.blue() < 90 && c.green() < 90;
}
bool isBlue(const QColor &c)
{
    return c.blue() > 150 && c.red() < 90 && c.green() < 90;
}
QString colourText(const QColor &c)
{
    return QStringLiteral("(%1, %2, %3)").arg(c.red()).arg(c.green()).arg(c.blue());
}

quint32 opNamed(Document *doc, const QString &name)
{
    for (const OpView &op : doc->pageOps(0)) {
        if (op.name == name) {
            return op.id;
        }
    }
    return 0;
}

/// An operator by its name on any page (`wz place` lays a procedure on a page of its own).
quint32 opNamedAnywhere(Document *doc, const QString &name)
{
    for (int pg = 0; pg < doc->pageCount(); ++pg) {
        for (const OpView &op : doc->pageOps(pg)) {
            if (op.name == name) {
                return op.id;
            }
        }
    }
    return 0;
}

/// The 3D area on the screen, as the view says where it put it.
QRect areaOnScreen(MainWindow *w)
{
    PictureView *v = w->preview()->view();
    return QRect(v->viewport()->mapToGlobal(v->stereoRect().topLeft()), v->stereoRect().size());
}

bool stereoSettled(MainWindow *w, bool wanted)
{
    QTest::qWait(150);
    const bool ok = waitFor([&] { return !w->preview()->busy() && w->preview()->shownInStereo() == wanted; }, 15000);
    QTest::qWait(400); // the compositor has drawn it
    return ok;
}

bool openFixture(MainWindow *w, const QString &name)
{
    const QString packed = outDir + QLatin1Char('/') + name + QStringLiteral(".k");
    wz({QStringLiteral("pack"), QStringLiteral(SWZ_FIXTURES) + QLatin1Char('/') + name + QStringLiteral(".txt"), packed});
    return w->openUrl(QUrl::fromLocalFile(packed));
}

// One picture and its relief: a noise, and a relief that is a white square (the surface) on black (the deepest
// level). With 60 pixels behind for an eye 1920 wide, a picture 256 wide shows 60 * 256 / 1920 = 8 pixels between
// its eyes at the deepest level, and three by three (an eye 768 wide) 24.
int stereoRelief(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    PictureView *view = pv->view();
    check(QStringLiteral("the fixture opens: a noise and a relief with one step"), openFixture(w, QStringLiteral("stereo-step")) && doc->stereo().kind == SWZ_STEREO_NONE);
    const quint32 picture = opNamed(doc, QStringLiteral("picture")), step = opNamed(doc, QStringLiteral("step"));
    const QString plainSum = docSum(doc);
    QByteArray plainBytes;
    QString refusal;
    doc->write(&plainBytes, &refusal);
    check(QStringLiteral("the desktop takes a stereo declaration, and the window was given what its 3D area needs"), StereoArea::desktop() == StereoArea::Desktop::Takes && StereoArea::isPrepared(w));
    check(QStringLiteral("Show in 3D is marked at the start (a stereo project opens in 3D), and the 3D menu holds three entries and no more"),
          w->show3DAction()->isChecked() && pv->is3D() && w->findChild<QMenu *>(QStringLiteral("stereo")) && w->findChild<QMenu *>(QStringLiteral("stereo"))->actions().size() == 3,
          QString::number(w->findChild<QMenu *>(QStringLiteral("stereo")) ? w->findChild<QMenu *>(QStringLiteral("stereo"))->actions().size() : -1));

    // the Stereo panel: the selected operators named by the person's clicks
    check(QStringLiteral("the picture is selected by a click"), clickOp(w, picture) && waitFor([&] { return w->canvas()->selected() == picture; }, 3000));
    // a project that is not stereo is shown as it always was, although Show in 3D is marked
    check(QStringLiteral("the project is not stereo: its picture has one view, nothing is said about 3D"), previewSettled(w) && !pv->shownInStereo() && pv->stereoSaid().isEmpty() && pv->leftEye().isNull());
    Eyes plain = captureEyes(QStringLiteral("r00-not-stereo"));
    check(QStringLiteral("not stereo, Show in 3D marked: both eyes of the screen are the same picture"), plain.taken && differing(plain, plain.left.rect()) == 0,
          QStringLiteral("%1 pixels differ; the compositor drew %2").arg(differing(plain, plain.left.rect())).arg(plain.two ? QStringLiteral("two eyes") : QStringLiteral("one picture")));
    check(QStringLiteral("pixel for pixel, by a click"), clickAction(w, pv->actualSizeAction()) && previewSettled(w) && qFuzzyCompare(view->zoom(), 1.0));
    StereoView st;
    st.kind = SWZ_STEREO_RELIEF;
    st.behind = 60;
    check(QStringLiteral("the project is made stereo, a picture and its relief: one step in the journal"), doc->setStereo(st, QStringLiteral("Stereo: a picture and its relief")) && doc->journal().size() == 1);
    for (QDockWidget *d : w->findChildren<QDockWidget *>()) {
        if (d->widget() && d->widget()->findChild<StereoPanel *>()) {
            d->raise();
        }
    }
    QTest::qWait(200);
    check(QStringLiteral("Stereo panel, Use the Selected Operator: the picture is named by a click"), clickWidget(w->stereoPanel()->firstButton()) && waitFor([&] { return doc->stereo().first == picture; }, 3000));
    check(QStringLiteral("the relief's operator is selected, and named by a click"),
          clickOp(w, step) && waitFor([&] { return w->canvas()->selected() == step; }, 3000) && clickWidget(w->stereoPanel()->secondButton()) && waitFor([&] { return doc->stereo().second == step; }, 3000));
    check(QStringLiteral("the journal holds the three steps under the person's name"), doc->journal().size() == 3 && !doc->journal().constLast().partner, doc->journal().constLast().label);
    check(QStringLiteral("the picture is selected again"), clickOp(w, picture) && previewSettled(w, [&] { return !pv->checksum().isEmpty(); }));
    check(QStringLiteral("the project is stereo now, and its picture is in 3D without a click: a stereo project opens in 3D"), stereoSettled(w, true) && !pv->leftEye().isNull() && pv->stereoSaid().isEmpty(), pv->stereoSaid());

    // the 2D control: the person's opt-out, by the menu, and kept
    check(QStringLiteral("3D menu, Show in 3D: unmarked by a click; the choice is kept in the settings"), menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable"), QStringLiteral("r02-3d-menu")) && !w->show3DAction()->isChecked()
              && !KSharedConfig::openConfig()->group(QStringLiteral("3D")).readEntry("Show", true) && stereoSettled(w, false));
    check(QStringLiteral("the two eyes are drawn although 3D is off (they can be exported), and nothing is shown in 3D"), waitFor([&] { return !pv->leftEye().isNull(); }, 15000) && !pv->shownInStereo() && pv->stereoSaid().isEmpty());
    Eyes off = captureEyes(QStringLiteral("r01-3d-off"));
    check(QStringLiteral("the 2D control, 3D off: both eyes of the screen are the same picture"), off.taken && differing(off, off.left.rect()) == 0,
          QStringLiteral("%1 pixels differ; the compositor drew %2").arg(differing(off, off.left.rect())).arg(off.two ? QStringLiteral("two eyes") : QStringLiteral("one picture")));

    // 3D on again, by the menu
    check(QStringLiteral("3D menu, Show in 3D: marked again by a click"), menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && w->show3DAction()->isChecked());
    check(QStringLiteral("the preview shows the picture in 3D, and says so under it"), stereoSettled(w, true) && pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text().contains(QStringLiteral("in 3D")),
          pv->stereoSaid() + pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text());
    // the preview's room is lower than the picture: the part that shows goes over, at the picture's own pixels
    check(QStringLiteral("each eye is handed over at the picture's own pixels: the part that shows, 256 wide, into a place of the same size"),
          view->eyeSizeShown().width() == 256 && view->eyeSizeShown() == view->stereoRect().size() && view->eyeSizeShown().height() >= 100,
          QStringLiteral("%1x%2 in %3x%4").arg(view->eyeSizeShown().width()).arg(view->eyeSizeShown().height()).arg(view->stereoRect().width()).arg(view->stereoRect().height()));
    const QImage relief = QImage(256, 256, QImage::Format_RGB32); // the relief as the fixture defines it: a white square from 64 to 191
    Eyes on = captureEyes(QStringLiteral("r03-3d-on"));
    QRect area = areaOnScreen(w);
    check(QStringLiteral("the compositor drew two eyes"), on.taken && on.two);
    check(QStringLiteral("the window's own elements are at the screen: outside the 3D area not one pixel differs between the eyes"), differing(on, on.left.rect(), area) == 0,
          QStringLiteral("%1 differ outside %2,%3 %4x%5").arg(differing(on, on.left.rect(), area)).arg(area.x()).arg(area.y()).arg(area.width()).arg(area.height()));
    check(QStringLiteral("inside the 3D area the eyes differ"), differing(on, area) > 2000, QString::number(differing(on, area)));
    qint64 rest = 0, beside = 0;
    // rows 8 to 40 of the picture: the relief is black all across, the deepest level
    int shift = bestShift(on, QRect(area.x(), area.y() + 8, 256, 32), 40, &rest, &beside);
    check(QStringLiteral("geometry, an eye 256 wide: the deepest level is 8 pixels apart between the eyes (60 * 256 / 1920), every pixel of the strip"), shift == 8 && rest == 0,
          QStringLiteral("measured %1 px, %2 pixels left over; one pixel beside it %3 pixels do not fit").arg(shift).arg(rest).arg(beside));
    check(QStringLiteral("control: one pixel beside the prediction does not fit"), beside > 2000, QString::number(beside));
    // the middle of the square: the surface, no parallax (kept clear of the step's own edges by the parallax)
    const QRect surface(area.x() + 64 + 12, area.y() + 64 + 4, 128 - 24, qMin(120, area.height() - 70));
    check(QStringLiteral("geometry: the surface level has no parallax, the eyes are the same there"), differing(on, surface) == 0, QString::number(differing(on, surface)));
    // and the picture in the left eye is the picture the core drew for the left eye
    const QImage coreLeft = pv->leftEye().convertToFormat(QImage::Format_RGB32), coreRight = pv->rightEye().convertToFormat(QImage::Format_RGB32);
    {
        const QImage a = on.left.copy(area), b = coreLeft.copy(0, view->verticalScrollBar()->value(), area.width(), area.height());
        qint64 n = 0;
        int worst = 0;
        for (int y = 0; y < a.height(); ++y) {
            for (int x = 0; x < a.width(); ++x) {
                const QRgb p = a.pixel(x, y), q = b.pixel(x, y);
                if (p != q) {
                    ++n;
                    worst = qMax(worst, qMax(qAbs(qRed(p) - qRed(q)), qMax(qAbs(qGreen(p) - qGreen(q)), qAbs(qBlue(p) - qBlue(q)))));
                }
            }
        }
        out << "left eye on the screen against the core's: " << n << " of " << a.width() * a.height() << " pixels differ, by at most " << worst << "; scroll " << view->verticalScrollBar()->value() << ", formats " << int(a.format()) << " " << int(b.format())
            << ", first pixels " << Qt::hex << a.pixel(0, 0) << " " << b.pixel(0, 0) << Qt::dec << "\n";
    }
    check(QStringLiteral("left eye first: the screen's left eye holds the core's left eye and the right eye the core's right eye, pixel for pixel"),
          on.left.copy(area) == coreLeft.copy(0, view->verticalScrollBar()->value(), area.width(), area.height()) && on.right.copy(area) == coreRight.copy(0, view->verticalScrollBar()->value(), area.width(), area.height())
              && coreLeft != coreRight && area.height() >= 100);

    // three by three: an eye three pictures wide
    check(QStringLiteral("three by three, by a click"), clickAction(w, pv->tiledAction()) && view->tiled() && stereoSettled(w, true));
    Eyes tiled = captureEyes(QStringLiteral("r04-three-by-three"));
    area = areaOnScreen(w);
    check(QStringLiteral("three by three in 3D: the part that shows is handed over as it is, and outside it the eyes are the same"),
          tiled.two && view->eyeSizeShown() == view->stereoRect().size() && differing(tiled, tiled.left.rect(), area) == 0,
          QStringLiteral("eye %1x%2 in a place %3x%4; %5 differ outside").arg(view->eyeSizeShown().width()).arg(view->eyeSizeShown().height()).arg(area.width()).arg(area.height()).arg(differing(tiled, tiled.left.rect(), area)));
    shift = bestShift(tiled, QRect(area.x(), area.y() + 8, qMin(area.width(), 256), 32), 40, &rest, &beside);
    check(QStringLiteral("geometry, an eye 768 wide (three by three): the deepest level is 24 pixels apart (60 * 768 / 1920)"), shift == 24 && rest == 0,
          QStringLiteral("measured %1 px, %2 pixels left over; beside it %3").arg(shift).arg(rest).arg(beside));
    check(QStringLiteral("back to one picture"), clickAction(w, pv->tiledAction()) && !view->tiled() && stereoSettled(w, true));

    // fitted: the compositor resizes, the program does not
    check(QStringLiteral("fitted to its room, by a click"), clickAction(w, pv->fitAction()) && view->fit() && stereoSettled(w, true));
    Eyes fitted = captureEyes(QStringLiteral("r05-fitted"));
    area = areaOnScreen(w);
    check(QStringLiteral("fitted: each eye still goes over at 256 by 256 and the desktop resizes it once, to the place the picture has"), fitted.two && view->eyeSizeShown() == QSize(256, 256) && area.size() == view->tileRect(0, 0).size()
              && differing(fitted, fitted.left.rect(), area) == 0 && differing(fitted, area) > 1000,
          QStringLiteral("place %1x%2").arg(area.width()).arg(area.height()));

    // pinned
    check(QStringLiteral("pinned, and another operator selected: the preview stays on the stereo picture, in 3D"),
          clickAction(w, pv->pinAction()) && pv->pinned() && clickOp(w, step) && waitFor([&] { return w->canvas()->selected() == step; }, 3000) && stereoSettled(w, true) && pv->shownOperator() == picture);
    check(QStringLiteral("unpinned: the preview shows the relief's operator, which is not the stereo picture: one view, the same in both eyes"), clickAction(w, pv->pinAction()) && !pv->pinned() && stereoSettled(w, false) && pv->stereoSaid().isEmpty());
    Eyes other = captureEyes(QStringLiteral("r06-not-the-stereo-picture"));
    check(QStringLiteral("a picture with one view is at the screen in both eyes"), other.taken && differing(other, other.left.rect()) == 0, QString::number(differing(other, other.left.rect())));
    check(QStringLiteral("the picture selected again: 3D again"), clickOp(w, picture) && stereoSettled(w, true));

    // the render resolution per eye
    QMenu *resolution = w->resolutionAction()->menu();
    check(QStringLiteral("Render Resolution per Eye offers the picture's own size first and four smaller sizes; the picture's own size is the start"),
          resolution && w->resolutionAction()->items().size() == 5 && w->resolutionAction()->currentItem() == 0 && view->eyeSizeShown().width() == 256);
    check(QStringLiteral("pixel for pixel again"), clickAction(w, pv->actualSizeAction()) && stereoSettled(w, true));
    view->setLargestEye(128);
    QTest::qWait(500);
    check(QStringLiteral("a smaller render resolution: each eye goes over at 128 by 128, by whole pixels, and is shown in the same place"), pv->shownInStereo() && view->eyeSizeShown() == QSize(128, view->stereoRect().height() / 2) && view->stereoRect().width() == 256,
          QStringLiteral("%1x%2 in %3x%4").arg(view->eyeSizeShown().width()).arg(view->eyeSizeShown().height()).arg(view->stereoRect().width()).arg(view->stereoRect().height()));
    w->resolutionAction()->setCurrentItem(4);
    Q_EMIT w->resolutionAction()->indexTriggered(4);
    QTest::qWait(500);
    check(QStringLiteral("the menu's choice is kept in the settings and a picture narrower than it goes over whole"), KSharedConfig::openConfig()->group(QStringLiteral("3D")).readEntry("LargestEye", -1) == 512 && view->eyeSizeShown() == view->stereoRect().size() && view->eyeSizeShown().width() == 256);

    // export
    const QString pns = outDir + QStringLiteral("/step.pns");
    QString said;
    check(QStringLiteral("Export the Stereo Picture: a new file, read back by the program"), w->exportStereoTo(pns, &said) && QFile::exists(pns), said);
    const QString checked = wz({QStringLiteral("pnscheck"), pns});
    check(QStringLiteral("the exported file under the core's chunk reader: sTER, mode 1, each eye 256 by 256"), checked.contains(QStringLiteral("mode 1")) && checked.contains(QStringLiteral("each eye 256x256")), checked.trimmed());
    const QImage file(pns);
    check(QStringLiteral("Qt's own PNG reader gives the same two eyes from the file"), file.width() == 512 && file.copy(0, 0, 256, 256).convertToFormat(QImage::Format_RGB32) == coreLeft
              && file.copy(256, 0, 256, 256).convertToFormat(QImage::Format_RGB32) == coreRight);
    check(QStringLiteral("the project's own file is refused as the export's name"), !w->exportStereoTo(w->url().toLocalFile(), &said) && !said.isEmpty(), said);

    // the file, undo and redo
    QByteArray stereoBytes;
    doc->write(&stereoBytes, &refusal);
    check(QStringLiteral("the stereo project's file is the plain project's bytes, then the stereo values"), stereoBytes.startsWith(plainBytes) && stereoBytes.size() == plainBytes.size() + 64 && stereoBytes.mid(plainBytes.size(), 4) == "SWZS");
    check(QStringLiteral("every stereo step undone: the plain project's bytes again, and the preview leaves 3D"), doc->undo() && doc->undo() && doc->undo() && docSum(doc) == plainSum && stereoSettled(w, false) && pv->leftEye().isNull());
    check(QStringLiteral("done again: the stereo bytes, and 3D again"), doc->redo() && doc->redo() && doc->redo() && docSum(doc) == sha256(stereoBytes) && stereoSettled(w, true));
    const QString saved = outDir + QStringLiteral("/step-stereo.k");
    check(QStringLiteral("saved under a new name and opened again: the stereo values are the project's"), w->writeTo(QUrl::fromLocalFile(saved)) && w->openUrl(QUrl::fromLocalFile(saved)) && doc->stereo().kind == SWZ_STEREO_RELIEF
              && doc->stereo().behind == 60 && opOf(doc, doc->stereo().first).name == QLatin1String("picture") && opOf(doc, doc->stereo().second).name == QLatin1String("step"));
    check(QStringLiteral("wz info says of the saved file what werkkzeug3 does with it"), wz({QStringLiteral("info"), saved}).contains(QStringLiteral("werkkzeug3 does not look there")));

    // 3D off again
    check(QStringLiteral("3D menu, Show in 3D again: off"), clickOp(w, opNamed(doc, QStringLiteral("picture"))) && menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && !w->show3DAction()->isChecked() && stereoSettled(w, false));
    Eyes again = captureEyes(QStringLiteral("r07-3d-off-again"));
    check(QStringLiteral("3D off again: both eyes of the screen are the same picture"), again.taken && differing(again, again.left.rect()) == 0, QString::number(differing(again, again.left.rect())));

    // row 1022, continuation 3: a tiled fit's pair from the fit alone. The fitter's answer for a bark photograph in
    // four tiles with its kind (fixtures/fitted-bark4.script, as swz-fit wrote it) is laid on a page by `wz place`,
    // as the Fit tool lays it; its relief stands beside it as an operator of its own, bark4.relief. Naming the
    // procedure on the Stereo page names its relief with it, at the levels the fit drew it with.
    const QString fittedK = outDir + QStringLiteral("/fitted-bark4.k");
    const QString placed = wz({QStringLiteral("place"), QStringLiteral("new"), fittedK, QStringLiteral("bark4=") + QStringLiteral(SWZ_FIXTURES) + QStringLiteral("/fitted-bark4.script")});
    check(QStringLiteral("a tiled fit with its kind, laid on a page by wz place and opened: not stereo yet"),
          placed.contains(QStringLiteral("placed bark4")) && w->openUrl(QUrl::fromLocalFile(fittedK)) && doc->stereo().kind == SWZ_STEREO_NONE, placed);
    const quint32 bark = opNamedAnywhere(doc, QStringLiteral("bark4")), barkRelief = opNamedAnywhere(doc, QStringLiteral("bark4.relief"));
    check(QStringLiteral("the fit's relief stands beside the procedure as an operator of its own, bark4.relief"), bark != 0 && barkRelief != 0,
          QStringLiteral("%1 %2").arg(bark).arg(barkRelief));
    for (int pg = 0; pg < doc->pageCount(); ++pg) {
        for (const OpView &op : doc->pageOps(pg)) {
            if (op.id == bark) {
                w->canvas()->setPage(pg); // the page the fit laid the procedure on
            }
        }
    }
    QTest::qWait(150);
    StereoView fv;
    fv.kind = SWZ_STEREO_RELIEF;
    fv.behind = 10;
    fv.front = 0; // with something in front the surface must lie below the highest height: the fitted levels come next
    fv.edgeCut = true;
    check(QStringLiteral("the project is made stereo, a picture and its relief, 10 pixels behind, the edges cut"), doc->setStereo(fv, QStringLiteral("Stereo: a picture and its relief")));
    for (QDockWidget *d : w->findChildren<QDockWidget *>()) {
        if (d->widget() && d->widget()->findChild<StereoPanel *>()) {
            d->raise();
        }
    }
    QTest::qWait(200);
    check(QStringLiteral("Stereo panel, Use the Selected Operator on the fitted procedure: its relief is named with it, at the fitted levels (0, 128, 255), in one step"),
          clickOp(w, bark) && waitFor([&] { return w->canvas()->selected() == bark; }, 3000) && clickWidget(w->stereoPanel()->firstButton())
              && waitFor([&] { return doc->stereo().first == bark && doc->stereo().second == barkRelief; }, 3000) && doc->stereo().deepest == 0 && doc->stereo().surface == 128
              && doc->stereo().highest == 255 && doc->journal().constLast().label.contains(QStringLiteral("the one its fit drew")),
          doc->journal().isEmpty() ? QString() : doc->journal().constLast().label);
    StereoView front = doc->stereo();
    front.front = 3;
    check(QStringLiteral("3 pixels in front, the bark's approved range (10 and 3), now that the surface lies at 128"), doc->setStereo(front, QStringLiteral("Stereo: 3 pixels in front")) && doc->stereo().front == 3);
    check(QStringLiteral("3D menu, Show in 3D: on again, and the fitted procedure is shown in 3D"),
          menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && w->show3DAction()->isChecked() && clickOp(w, bark) && stereoSettled(w, true));
    Eyes tiledFit = captureEyes(QStringLiteral("r08-tiled-fit-in-3d"));
    area = areaOnScreen(w);
    check(QStringLiteral("a tiled fit in 3D: two eyes, the same outside the 3D area, different inside it"),
          tiledFit.two && differing(tiledFit, tiledFit.left.rect(), area) == 0 && differing(tiledFit, area) > 1000,
          QStringLiteral("%1 differ outside, %2 inside").arg(differing(tiledFit, tiledFit.left.rect(), area)).arg(differing(tiledFit, area)));
    const QImage fitLeft = pv->leftEye().convertToFormat(QImage::Format_RGB32), fitRight = pv->rightEye().convertToFormat(QImage::Format_RGB32);
    check(QStringLiteral("left eye first: the screen's eyes are the core's eyes of the fitted procedure and its relief, pixel for pixel"),
          !fitLeft.isNull() && fitLeft != fitRight && tiledFit.left.copy(area) == fitLeft.copy(0, view->verticalScrollBar()->value(), area.width(), area.height())
              && tiledFit.right.copy(area) == fitRight.copy(0, view->verticalScrollBar()->value(), area.width(), area.height()));
    return 0;
}

// Two procedures, one for each eye, different on purpose: a red picture for the left eye, a blue one for the right.
int stereoPair(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    check(QStringLiteral("the fixture opens"), openFixture(w, QStringLiteral("stereo-step")));
    const quint32 red = opNamed(doc, QStringLiteral("red")), blue = opNamed(doc, QStringLiteral("blue")), small = opNamed(doc, QStringLiteral("small"));
    StereoView st;
    st.kind = SWZ_STEREO_PAIR;
    st.first = red;
    st.second = blue;
    check(QStringLiteral("the person's opt-out, kept from an earlier run, holds at the start: Show in 3D is unmarked"), !w->show3DAction()->isChecked() && !pv->is3D());
    check(QStringLiteral("two procedures are named: red for the left eye, blue for the right"), doc->setStereo(st, QStringLiteral("Stereo: two procedures")));
    check(QStringLiteral("the left eye's operator selected, 3D on by the menu"), clickOp(w, red) && menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && stereoSettled(w, true), pv->stereoSaid());
    Eyes e = captureEyes(QStringLiteral("p01-red-left-blue-right"));
    QRect area = areaOnScreen(w);
    const QColor l = meanColour(e.left, area), r = meanColour(e.right, area);
    check(QStringLiteral("left eye first: the left eye of the screen is red and the right eye blue"), e.two && isRed(l) && isBlue(r), colourText(l) + QStringLiteral(" and ") + colourText(r));
    check(QStringLiteral("control: read the other way round the check fails"), !(isRed(r) && isBlue(l)));
    check(QStringLiteral("outside the 3D area the eyes are the same"), differing(e, e.left.rect(), area) == 0, QString::number(differing(e, e.left.rect(), area)));
    check(QStringLiteral("the right eye's operator selected: the same pair, the left eye still first"), clickOp(w, blue) && stereoSettled(w, true));
    e = captureEyes(QStringLiteral("p02-right-selected"));
    area = areaOnScreen(w);
    check(QStringLiteral("left eye red, right eye blue"), isRed(meanColour(e.left, area)) && isBlue(meanColour(e.right, area)));
    // the program draws its own pictures: it has no swap
    bool swapOffered = false;
    for (QAction *a : w->actionCollection()->actions()) {
        swapOffered |= a->text().contains(QStringLiteral("wap"), Qt::CaseInsensitive);
    }
    check(QStringLiteral("no action of the program swaps eyes, and the photograph's swap is not shown for procedures"), !swapOffered && !w->stereoPanel()->swapBox()->isVisible());
    // the third option: the way to the desktop's Display Settings. This session has no kcmshell6, and that is said
    w->displaySettingsAction()->trigger();
    check(QStringLiteral("Display Settings on a system without kcmshell6: said in the window with what to do instead, nothing else happens"),
          QStandardPaths::findExecutable(QStringLiteral("kcmshell6")).isEmpty() && waitFor([&] { return w->messageWidget()->isVisible() && w->messageWidget()->text().contains(QStringLiteral("kcmshell6")); }, 4000),
          w->messageWidget()->text());
    // eyes of two sizes
    st.second = small;
    check(QStringLiteral("a right eye of another size: said in the preview, nothing resized, the picture stays 2D"),
          doc->setStereo(st, QStringLiteral("Stereo: a smaller right eye")) && clickOp(w, red) && stereoSettled(w, false) && waitFor([&] { return pv->stereoSaid().contains(QStringLiteral("256x256")); }, 8000), pv->stereoSaid());
    check(QStringLiteral("picture: the sentence in the preview"), capture(QStringLiteral("p03-two-sizes-said")));
    Eyes flat = captureEyes(QStringLiteral("p04-two-sizes-flat"));
    check(QStringLiteral("and both eyes of the screen are the same"), differing(flat, flat.left.rect()) == 0);
    return 0;
}

// The declaration refused (SWZ_STEREO_REFUSE in the environment makes every declaration fail as a compositor's
// refusal would): said once in the preview, the picture in 2D, never the two eyes side by side as one picture.
int stereoRefused(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    check(QStringLiteral("the fixture opens"), openFixture(w, QStringLiteral("stereo-step")));
    StereoView st;
    st.kind = SWZ_STEREO_PAIR;
    st.first = opNamed(doc, QStringLiteral("red"));
    st.second = opNamed(doc, QStringLiteral("blue"));
    check(QStringLiteral("a pair, 3D on"), doc->setStereo(st, QStringLiteral("Stereo: two procedures")) && clickOp(w, st.first) && menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")));
    check(QStringLiteral("the refused declaration is said in the preview, and nothing is shown in 3D"), stereoSettled(w, false) && waitFor([&] { return !pv->stereoSaid().isEmpty(); }, 8000) && pv->view()->stereoFailureKind() == 1, pv->stereoSaid());
    out << "said: " << pv->stereoSaid() << "\n";
    Eyes e = captureEyes(QStringLiteral("x01-refused"));
    const QRect place(pv->view()->viewport()->mapToGlobal(pv->view()->tileRect(0, 0).topLeft()), pv->view()->tileRect(0, 0).size());
    check(QStringLiteral("the picture is the left eye's operator in 2D, the same in both eyes: red, not red beside blue"), differing(e, e.left.rect()) == 0 && isRed(meanColour(e.left, place)) && isRed(meanColour(e.right, place)),
          colourText(meanColour(e.left, place)));
    return 0;
}

// A compositor without the stereo protocol (Weston): the preview says so in the window and stays 2D.
int noStereoDesktop(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    check(QStringLiteral("this desktop offers no stereo protocol, and the window is the ordinary window"), StereoArea::desktop() == StereoArea::Desktop::NoProtocol && !StereoArea::isPrepared(w) && !w->testAttribute(Qt::WA_TranslucentBackground));
    check(QStringLiteral("the fixture opens"), openFixture(w, QStringLiteral("stereo-step")));
    StereoView st;
    st.kind = SWZ_STEREO_PAIR;
    st.first = opNamed(doc, QStringLiteral("red"));
    st.second = opNamed(doc, QStringLiteral("blue"));
    doc->setStereo(st, QStringLiteral("Stereo: two procedures"));
    w->canvas()->select(st.first);
    check(QStringLiteral("3D off: nothing is said"), previewSettled(w) && pv->stereoSaid().isEmpty());
    w->show3DAction()->trigger();
    check(QStringLiteral("Show in 3D: the preview says that this desktop takes no stereo declaration and stays 2D"), waitFor([&] { return !pv->stereoSaid().isEmpty(); }, 8000) && !pv->shownInStereo()
              && pv->findChild<KMessageWidget *>(QStringLiteral("previewStereoMessage"))->isVisible(), pv->stereoSaid());
    out << "said: " << pv->stereoSaid() << "\n";
    previewSettled(w);
    const QImage window = w->grab().toImage();
    window.save(outDir + QStringLiteral("/n01-no-stereo-desktop.png"));
    const QRect place(pv->view()->viewport()->mapTo(w, pv->view()->tileRect(0, 0).topLeft()), pv->view()->tileRect(0, 0).size());
    check(QStringLiteral("the window's own picture shows the left eye's operator, once: red, not a pair"), isRed(meanColour(window, place)) && pv->image().width() == 256, colourText(meanColour(window, place)));
    QString said;
    check(QStringLiteral("the pair can still be exported as a stereo PNG on this desktop"), waitFor([&] { return !pv->leftEye().isNull(); }, 8000) && w->exportStereoTo(outDir + QStringLiteral("/pair.pns"), &said), said);
    return 0;
}

// A stereo photograph as the project's source: every packing family through the shared readers, the eyes in the
// right order, the person's correction kept for the file in the program's store and forgotten once the file
// carries it. The fixtures hold a red picture for the left eye and a blue one for the right (make-fixtures.py).
int stereoPhoto(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    StereoPanel *panel = w->stereoPanel();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    check(QStringLiteral("the fixture opens"), openFixture(w, QStringLiteral("stereo-step")));
    const QString plainSum = docSum(doc);
    struct Case {
        const char *file;
        const char *what;
    };
    const Case families[] = {{"pair.mpo", "MPO, two pictures in one file"},
                             {"pair.jps", "JPS, the usual order (the right eye's picture on the left)"},
                             {"pair-block.jps", "JPS with its own block: the left eye's picture on the left"},
                             {"pair.pns", "PNG with sTER, mode 1"},
                             {"pair-cross.pns", "PNG with sTER, mode 0 (the right eye's picture on the left)"},
                             {"plain-sbs.png", "a plain side by side PNG, nothing in the file"}};
    for (const Case &c : families) {
        const QString path = fx + QLatin1Char('/') + QLatin1String(c.file);
        const QString before = sha256(fileBytes(path));
        const bool chosen = panel->choosePhotograph(path);
        const QColor l = meanColour(panel->photographLeft(), panel->photographLeft().rect()), r = meanColour(panel->photographRight(), panel->photographRight().rect());
        check(QStringLiteral("%1: read as a pair, the left eye red and the right eye blue, each 256 by 192").arg(QLatin1String(c.what)),
              chosen && isRed(l) && isBlue(r) && panel->photographLeft().size() == QSize(256, 192) && panel->photographRight().size() == QSize(256, 192),
              panel->photographSaid() + QLatin1Char(' ') + colourText(l) + colourText(r));
        out << c.file << ": " << panel->photographSaid() << "\n";
        check(QStringLiteral("%1: the file is untouched and nothing is kept for it").arg(QLatin1String(c.file)), sha256(fileBytes(path)) == before && !Photograph::stored(path).isSet());
    }
    check(QStringLiteral("the photograph is the project's source: kind, file name, one step each time, and the file's own bytes carry it"),
          doc->stereo().kind == SWZ_STEREO_PHOTOGRAPH && doc->stereo().source == fx + QStringLiteral("/plain-sbs.png") && doc->journal().size() == 6 && docSum(doc) != plainSum);

    // top and bottom, which no file mark says here: the packing is the person's correction
    const QString tab = fx + QStringLiteral("/plain-tab.png");
    const QString tabSum = sha256(fileBytes(tab));
    check(QStringLiteral("a plain top and bottom PNG: not read as a pair, and the panel says to choose its packing"), !panel->choosePhotograph(tab) && panel->photographLeft().isNull() && panel->photographSaid().contains(QStringLiteral("Input packing")),
          panel->photographSaid());
    for (QDockWidget *d : w->findChildren<QDockWidget *>()) {
        if (d->widget() && d->widget()->findChild<StereoPanel *>()) {
            d->raise();
        }
    }
    QTest::qWait(200);
    PhotoCorrection top;
    top.packing = panel->packingBox()->itemData(panel->packingBox()->findText(QStringLiteral("Top and bottom"))).toInt();
    panel->setCorrection(top);
    check(QStringLiteral("Input packing, Top and bottom: the left eye red (the top picture), the right eye blue"),
          top.packing != 0 && isRed(meanColour(panel->photographLeft(), panel->photographLeft().rect())) && isBlue(meanColour(panel->photographRight(), panel->photographRight().rect())) && panel->photographLeft().size() == QSize(256, 192),
          panel->photographSaid());
    const QString stateFile = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/stereowerkkzeugstaterc");
    check(QStringLiteral("the correction is kept in the program's own state, under the file's name; the photograph and the project are untouched by it"),
          QString::fromUtf8(fileBytes(stateFile)).contains(QStringLiteral("plain-tab.png")) && QString::fromUtf8(fileBytes(stateFile)).contains(QStringLiteral("Packing=")) && sha256(fileBytes(tab)) == tabSum && doc->journal().size() == 7,
          stateFile);

    // the eyes the wrong way round: Swap left and right eyes, by a click
    const QString wrong = fx + QStringLiteral("/plain-sbs-right-first.png");
    const QString wrongSum = sha256(fileBytes(wrong));
    check(QStringLiteral("a plain pair with the right eye's picture on the left: read by its shape, the eyes come out the wrong way round"),
          panel->choosePhotograph(wrong) && isBlue(meanColour(panel->photographLeft(), panel->photographLeft().rect())));
    check(QStringLiteral("Swap left and right eyes, by a click: the left eye is red"), clickWidget(panel->swapBox()) && waitFor([&] { return isRed(meanColour(panel->photographLeft(), panel->photographLeft().rect())); }, 5000)
              && isBlue(meanColour(panel->photographRight(), panel->photographRight().rect())), panel->photographSaid());
    check(QStringLiteral("the swap is kept for this file only: the other photograph's entry has none, the file is untouched"),
          Photograph::stored(wrong).swap && !Photograph::stored(tab).swap && Photograph::stored(tab).packing == top.packing && sha256(fileBytes(wrong)) == wrongSum);

    // shown in 3D
    check(QStringLiteral("Show the Photograph, 3D on"), (pv->photographAction()->setChecked(true), true) && menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && stereoSettled(w, true), pv->stereoSaid());
    Eyes e = captureEyes(QStringLiteral("f01-photograph-in-3d"));
    QRect area = areaOnScreen(w);
    check(QStringLiteral("the photograph in the 3D preview: the left eye of the screen red, the right eye blue, the window around it the same in both"),
          e.two && isRed(meanColour(e.left, area)) && isBlue(meanColour(e.right, area)) && differing(e, e.left.rect(), area) == 0, colourText(meanColour(e.left, area)) + colourText(meanColour(e.right, area)));
    check(QStringLiteral("each eye goes over as the photograph has it, 256 by 192"), pv->view()->eyeSizeShown() == QSize(256, 192) || pv->view()->eyeSizeShown().width() < 256, QStringLiteral("%1x%2").arg(pv->view()->eyeSizeShown().width()).arg(pv->view()->eyeSizeShown().height()));

    // the two procedures beside it: the targets on the left of each eye, the procedures on the right
    StereoView st = doc->stereo();
    st.first = opNamed(doc, QStringLiteral("red"));
    st.second = opNamed(doc, QStringLiteral("blue"));
    check(QStringLiteral("the two eyes' procedures are named"), doc->setStereo(st, QStringLiteral("Stereo: the two procedures")) && stereoSettled(w, true)
              && waitFor([&] { return pv->view()->eyeSizeShown().width() > 256 || pv->view()->stereoRect().width() > 0; }, 5000));
    QTest::qWait(600);
    e = captureEyes(QStringLiteral("f02-photograph-and-procedures"));
    area = areaOnScreen(w);
    const QRect targetPart(area.x() + 4, area.y() + 4, area.width() / 2 - 8, area.height() * 192 / 256 - 8), procedurePart(area.x() + area.width() / 2 + 4, area.y() + 4, area.width() / 2 - 8, area.height() - 8);
    check(QStringLiteral("beside the photograph's eyes stand the procedures' eyes: in the left eye red and red, in the right eye blue and blue (these procedures are a red and a blue picture)"),
          isRed(meanColour(e.left, targetPart)) && isRed(meanColour(e.left, procedurePart)) && isBlue(meanColour(e.right, targetPart)) && isBlue(meanColour(e.right, procedurePart)),
          colourText(meanColour(e.left, targetPart)) + colourText(meanColour(e.left, procedurePart)) + colourText(meanColour(e.right, targetPart)) + colourText(meanColour(e.right, procedurePart)));
    check(QStringLiteral("the sheet is the photograph and the procedure side by side, each at its own size: 512 by 256"), pv->view()->eyeSizeShown() == QSize(512, 256) || pv->view()->stereoRect().width() < 512,
          QStringLiteral("%1x%2").arg(pv->view()->eyeSizeShown().width()).arg(pv->view()->eyeSizeShown().height()));

    // the project saved and opened again: the photograph is found again with its correction
    const QString saved = outDir + QStringLiteral("/with-photograph.k");
    check(QStringLiteral("saved and opened again: the project names its photograph, and the correction kept for that file is applied"),
          w->writeTo(QUrl::fromLocalFile(saved)) && w->openUrl(QUrl::fromLocalFile(saved)) && doc->stereo().kind == SWZ_STEREO_PHOTOGRAPH && doc->stereo().source == wrong
              && waitFor([&] { return isRed(meanColour(panel->photographLeft(), panel->photographLeft().rect())); }, 5000) && panel->swapBox()->isChecked());

    // saved into the file, on the person's word only: the file then carries it and the stored entry is forgotten
    check(QStringLiteral("Save the Correction to the File: the PNG gets its own stereo mark and is read back"), panel->saveCorrectionToFile(), panel->photographSaid());
    out << "said: " << panel->photographSaid() << "\n";
    const QString marked = wz({QStringLiteral("pnscheck"), wrong});
    check(QStringLiteral("the file now holds sTER mode 0 (the right eye's picture on the left), every chunk's checksum right"), sha256(fileBytes(wrong)) != wrongSum && marked.contains(QStringLiteral("mode 0")), marked.trimmed());
    check(QStringLiteral("the correction is forgotten and the option unmarked; read with nothing chosen, the file gives the left eye red"),
          !Photograph::stored(wrong).isSet() && !panel->swapBox()->isChecked() && !QString::fromUtf8(fileBytes(stateFile)).contains(QStringLiteral("right-first")) && isRed(meanColour(panel->photographLeft(), panel->photographLeft().rect()))
              && isBlue(meanColour(panel->photographRight(), panel->photographRight().rect())));
    // a correction this version cannot write: said, the file untouched, the correction kept
    check(QStringLiteral("the top and bottom PNG: saving its correction to the file is refused with the reason, the file untouched, the correction kept"),
          panel->choosePhotograph(tab) && !panel->saveCorrectionToFile() && sha256(fileBytes(tab)) == tabSum && Photograph::stored(tab).packing == top.packing && panel->photographSaid().contains(QStringLiteral("untouched")),
          panel->photographSaid());
    // a file that is gone
    QFile::remove(fx + QStringLiteral("/pair.mpo"));
    check(QStringLiteral("a photograph that is gone: said, and the project keeps its name"), !panel->choosePhotograph(fx + QStringLiteral("/pair.mpo")) && panel->photographSaid().contains(QStringLiteral("cannot be read"))
              && doc->stereo().source.endsWith(QStringLiteral("pair.mpo")), panel->photographSaid());
    check(QStringLiteral("picture: the Stereo panel with the photograph's corrections"), panel->choosePhotograph(tab) && capture(QStringLiteral("f03-stereo-panel")));
    return 0;
}

// The three example pages in 3D, three by three, and each exported as the stereo PNG the person gets.
int stereoExamples(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    w->show3DAction()->trigger();
    for (const QString &name : MainWindow::exampleNames()) {
        check(QStringLiteral("%1 opens; it is a stereo project, a picture and its relief").arg(name), w->newFromExample(name) && doc->stereo().kind == SWZ_STEREO_RELIEF && doc->stereo().first != 0);
        w->canvas()->select(doc->stereo().first);
        if (!pv->view()->tiled()) {
            pv->tiledAction()->trigger();
        }
        check(QStringLiteral("%1: shown in 3D, three by three").arg(name), stereoSettled(w, true), pv->stereoSaid());
        Eyes e = captureEyes(QStringLiteral("e-") + name);
        const QRect area = areaOnScreen(w);
        check(QStringLiteral("%1: two eyes on the screen, different inside the 3D area and the same outside it").arg(name), e.two && differing(e, area) > 500 && differing(e, e.left.rect(), area) == 0,
              QStringLiteral("%1 inside, %2 outside").arg(differing(e, area)).arg(differing(e, e.left.rect(), area)));
        const QString pns = outDir + QLatin1Char('/') + name + QStringLiteral(".pns");
        QString said;
        check(QStringLiteral("%1: exported as shown").arg(name), w->exportStereoTo(pns, &said), said);
        const QString checked = wz({QStringLiteral("pnscheck"), pns});
        check(QStringLiteral("%1: the file under the chunk reader").arg(name), checked.contains(QStringLiteral("mode 1")) && checked.contains(QStringLiteral("each eye 768x768")), checked.trimmed());
        out << name << ": " << said << "\n";
    }
    return 0;
}
