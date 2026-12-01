// The preview's picture and its place (row 1012). Included by editor-proof.cpp, inside its own namespace.
//
// A picture belongs inside the room the preview's layout gives it; the line under it ("the texture on an object,
// each eye 768 × 768 pixels") is the window's own text and is never covered. Measured for the texture itself and
// for each "Show the Picture On" choice, with Show in 3D on and off, at the scale and window size the session was
// started with (the window fills the private screen, so a place in the window is a place on the screen):
//   - in the window's own pixels: the room the layout gives the picture view, the view's own rectangle, the
//     picture's rectangle (the declared area's in 3D, the drawn picture's in 2D), and the line of facts under it;
//   - in device pixels, from the compositor's own picture of the screen: once as the person sees it, and once
//     with the preview's two lines of text drawn in a transparent colour (the same text, so the same layout), so
//     that every pixel inside the line's rectangle that is not the window's ground is the picture, in each eye.

/// The device pixels a rectangle of the window's own pixels covers, each edge rounded as QPainter's raster fill
/// rounds it (stereo-window-3d-area, fractional-scale.md, fact 1).
QRect deviceRect(const QRect &r, double s)
{
    const int x0 = qRound(r.x() * s), y0 = qRound(r.y() * s), x1 = qRound((r.x() + r.width()) * s), y1 = qRound((r.y() + r.height()) * s);
    return QRect(QPoint(x0, y0), QPoint(x1 - 1, y1 - 1));
}

QString rectText(const QRect &r)
{
    return r.isEmpty() ? QStringLiteral("none") : QStringLiteral("%1,%2 %3x%4").arg(r.x()).arg(r.y()).arg(r.width()).arg(r.height());
}

QRect inTop(QWidget *widget, QWidget *top)
{
    return QRect(widget->mapTo(top, QPoint(0, 0)), widget->size());
}

bool farFrom(QRgb a, QRgb b)
{
    return qAbs(qRed(a) - qRed(b)) > 24 || qAbs(qGreen(a) - qGreen(b)) > 24 || qAbs(qBlue(a) - qBlue(b)) > 24;
}

/// Pixels of `eye` inside `r` that are not the window's ground.
qint64 notGround(const QImage &eye, const QRect &r, QRgb ground)
{
    qint64 n = 0;
    const QRect in = r.intersected(eye.rect());
    for (int y = in.top(); y <= in.bottom(); ++y) {
        const QRgb *row = reinterpret_cast<const QRgb *>(eye.constScanLine(y));
        for (int x = in.left(); x <= in.right(); ++x) {
            n += farFrom(row[x], ground);
        }
    }
    return n;
}

/// The smallest rectangle that holds every pixel of `eye` inside `r` that is not the window's ground.
QRect notGroundBox(const QImage &eye, const QRect &r, QRgb ground)
{
    int x0 = INT_MAX, y0 = INT_MAX, x1 = -1, y1 = -1;
    const QRect in = r.intersected(eye.rect());
    for (int y = in.top(); y <= in.bottom(); ++y) {
        const QRgb *row = reinterpret_cast<const QRgb *>(eye.constScanLine(y));
        for (int x = in.left(); x <= in.right(); ++x) {
            if (farFrom(row[x], ground)) {
                x0 = qMin(x0, x);
                x1 = qMax(x1, x);
                y0 = qMin(y0, y);
                y1 = qMax(y1, y);
            }
        }
    }
    return x1 < 0 ? QRect() : QRect(QPoint(x0, y0), QPoint(x1, y1));
}

/// The compositor's picture of the screen, cut into its eyes when it holds two (each eye the screen's size).
Eyes captureScreen(const QString &name)
{
    Eyes e;
    e.taken = capture(name);
    const QImage all(outDir + QLatin1Char('/') + name + QStringLiteral(".png"));
    if (all.isNull()) {
        e.taken = false;
        return e;
    }
    if (all.width() > 2 * all.height()) {
        e.two = true;
        e.left = all.copy(0, 0, all.width() / 2, all.height()).convertToFormat(QImage::Format_RGB32);
        e.right = all.copy(all.width() / 2, 0, all.width() / 2, all.height()).convertToFormat(QImage::Format_RGB32);
    } else {
        e.left = e.right = all.convertToFormat(QImage::Format_RGB32);
    }
    return e;
}

int previewRoom(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    PictureView *view = pv->view();
    auto *facts = pv->findChild<QLabel *>(QStringLiteral("previewFacts"));
    auto *which = pv->findChild<QLabel *>(QStringLiteral("previewWhich"));
    auto *sum = pv->findChild<QLineEdit *>(QStringLiteral("previewChecksum"));
    const double s = w->windowHandle()->devicePixelRatio();
    const QString tag = QStringLiteral("%1-%2x%3").arg(qRound(s * 100)).arg(w->width()).arg(w->height());
    out << "room: scale " << s << ", the window " << w->width() << "x" << w->height() << " of the window's own pixels, full screen " << (w->isFullScreen() ? "yes" : "no")
        << ", the screen " << w->screen()->geometry().width() << "x" << w->screen()->geometry().height() << "\n";
    check(QStringLiteral("room %1: the preview's parts are there (the view, the line of facts, the operator's name, the checksum)").arg(tag), facts && which && sum && view);
    if (!facts || !which || !sum) {
        return 1;
    }
    check(QStringLiteral("room %1: the fixture opens and its red texture is selected").arg(tag),
          openFixture(w, QStringLiteral("stereo-step")) && clickOp(w, opNamed(doc, QStringLiteral("red"))) && previewSettled(w) && !pv->image().isNull());
    const char *names[4] = {"texture", "sphere", "plane", "cube"};
    for (int shape = -1; shape < 3; ++shape) {
        for (int on = 1; on >= 0; --on) {
            const QString state = QStringLiteral("%1 %2, 3D %3").arg(tag, QLatin1String(names[shape + 1]), on ? QStringLiteral("on") : QStringLiteral("off"));
            const QString file = QStringLiteral("room-%1-%2-3d%3").arg(tag, QLatin1String(names[shape + 1]), on ? QStringLiteral("on") : QStringLiteral("off"));
            if (w->show3DAction()->isChecked() != bool(on)) {
                w->show3DAction()->trigger();
            }
            if (pv->shownOn() != shape) {
                w->shownOnAction()->setCurrentItem(shape + 1);
                Q_EMIT w->shownOnAction()->indexTriggered(shape + 1);
            }
            const bool stereo = on && shape >= 0;
            const bool settled = stereoSettled(w, stereo) && previewSettled(w) && pv->shownOn() == shape && w->show3DAction()->isChecked() == bool(on);
            check(QStringLiteral("room %1: settled (shown in 3D: %2)").arg(state, stereo ? QStringLiteral("yes") : QStringLiteral("no")), settled, pv->stereoSaid() + pv->refusal());
            QTest::qWait(300);
            // the room the preview's layout gives the view, and where the view and its picture are, in the window's own
            // pixels. A box layout places its parts one after the other with its spacing between them, so the view's
            // room runs from below the operator's name to above the line of facts (QWidgetItem::geometry() is the
            // widget's own rectangle, which a widget's least size can make larger than the room it was given)
            QLayout *layout = pv->layout();
            const int spacing = layout->spacing();
            const QRect whichAt = inTop(which, w), factsAt = inTop(facts, w);
            const QRect slot(QPoint(whichAt.left(), whichAt.bottom() + 1 + spacing), QPoint(whichAt.right(), factsAt.top() - 1 - spacing));
            // every part of the preview's column: the slot its layout gives it, and where the part itself is
            for (int i = 0; i < layout->count(); ++i) {
                QLayoutItem *item = layout->itemAt(i);
                QWidget *part = item->widget();
                if (!part && item->layout()) {
                    continue; // the row of tool buttons
                }
                if (!part || !part->isVisible()) {
                    continue;
                }
                const QRect given(pv->mapTo(w, item->geometry().topLeft()), item->geometry().size());
                out << "room " << state << ": part " << (part->objectName().isEmpty() ? QString::fromLatin1(part->metaObject()->className()) : part->objectName()) << " at "
                    << rectText(given) << (part->hasHeightForWidth() ? QStringLiteral(" (height for width %1)").arg(part->heightForWidth(part->width())) : QString())
                    << ", least " << part->minimumSize().height() << ", least hint " << part->minimumSizeHint().height() << "\n";
            }
            const QRect viewRect = inTop(view, w), viewportRect = inTop(view->viewport(), w);
            QRect picture;
            if (view->shownInStereo()) {
                picture = QRect(view->viewport()->mapTo(w, view->stereoRect().topLeft()), view->stereoRect().size());
            } else {
                picture = inTop(view->widget(), w).intersected(viewportRect);
            }
            const QRect factsRect = inTop(facts, w), whichRect = inTop(which, w), sumRect = inTop(sum, w);
            out << "room " << state << ": the preview " << rectText(inTop(pv, w)) << " (its layout's least size " << layout->minimumSize().width() << "x" << layout->minimumSize().height()
                << ", the line of facts " << facts->heightForWidth(facts->width()) << " high at its width); the view's room " << rectText(slot) << ", the view " << rectText(viewRect)
                << " (its least size " << view->minimumSize().width() << "x" << view->minimumSize().height() << "), the picture " << rectText(picture) << ", the line of facts " << rectText(factsRect)
                << ", the checksum " << rectText(sumRect) << ", the layout's spacing " << spacing << "\n";
            const QRect dPicture = deviceRect(picture, s), dFacts = deviceRect(factsRect, s), dSlot = deviceRect(slot, s);
            const QRect dCover = dPicture.intersected(dFacts);
            out << "room " << state << ": in device pixels the picture " << rectText(dPicture) << ", the line of facts " << rectText(dFacts) << ", the two share "
                << (dCover.isEmpty() ? 0 : qint64(dCover.width()) * dCover.height()) << " pixels in " << (dCover.isEmpty() ? 0 : dCover.height()) << " rows\n";
            check(QStringLiteral("room %1: the view lies inside the room its layout gives it").arg(state), !slot.isEmpty() && slot.contains(viewRect),
                  QStringLiteral("room %1, view %2").arg(rectText(slot), rectText(viewRect)));
            check(QStringLiteral("room %1: the picture lies inside the view's room").arg(state), !picture.isEmpty() && slot.contains(picture), QStringLiteral("room %1, picture %2").arg(rectText(slot), rectText(picture)));
            check(QStringLiteral("room %1: the picture and the line of facts under it share no device pixel").arg(state), !dPicture.isEmpty() && dCover.isEmpty(),
                  QStringLiteral("%1 pixels in %2 rows").arg(dCover.isEmpty() ? 0 : qint64(dCover.width()) * dCover.height()).arg(dCover.isEmpty() ? 0 : dCover.height()));
            // what the person sees
            const Eyes seen = captureScreen(file);
            check(QStringLiteral("room %1: the compositor's picture of the screen (%2)").arg(state, seen.two ? QStringLiteral("two eyes") : QStringLiteral("one picture")), seen.taken && (seen.two || !stereo));
            if (!stereo && seen.taken) {
                // the 2D control: shown flat, the preview is the same picture in both eyes
                const qint64 apart = differing(seen, deviceRect(inTop(pv, w), s));
                check(QStringLiteral("room %1: shown flat, the preview is the same in both eyes").arg(state), apart == 0, QStringLiteral("%1 pixels differ").arg(apart));
            }
            // the same window with the preview's text in a transparent colour: what lies under the line shows
            const QPalette factsPalette = facts->palette(), whichPalette = which->palette();
            QPalette clear = factsPalette;
            clear.setColor(QPalette::WindowText, Qt::transparent);
            facts->setPalette(clear);
            which->setPalette(clear);
            const Eyes under = captureScreen(file + QStringLiteral("-under-the-text"));
            facts->setPalette(factsPalette);
            which->setPalette(whichPalette);
            if (!under.taken) {
                check(QStringLiteral("room %1: the picture with the text made transparent").arg(state), false);
                continue;
            }
            // the window's ground: the preview's own corner, right of its tool buttons
            const QRect dPreview = deviceRect(inTop(pv, w), s);
            const QRgb ground = under.left.pixel(dPreview.right() - 3, dPreview.top() + 3);
            for (int k = 0; k < 2; ++k) {
                const QImage &eye = k ? under.right : under.left;
                const QString side = k ? QStringLiteral("right") : QStringLiteral("left");
                // the picture as the compositor shows it: what is not ground from the top of the view's room down to the checksum
                const QRect search(QPoint(dSlot.left(), dSlot.top()), QPoint(dSlot.right(), deviceRect(sumRect, s).top() - 1));
                const QRect box = notGroundBox(eye, search, ground);
                const qint64 coverSeen = notGround(eye, dFacts, ground);
                out << "room " << state << ", the " << side << " eye: the picture seen " << rectText(box) << " (predicted " << rectText(dPicture) << "), " << coverSeen
                    << " pixels of it inside the line of facts " << rectText(dFacts) << "\n";
                check(QStringLiteral("room %1, the %2 eye: the picture is where the window put it, within a device pixel").arg(state, side),
                      !box.isEmpty() && qAbs(box.left() - dPicture.left()) <= 1 && qAbs(box.top() - dPicture.top()) <= 1 && qAbs(box.right() - dPicture.right()) <= 1
                          && qAbs(box.bottom() - dPicture.bottom()) <= 1,
                      QStringLiteral("seen %1, predicted %2").arg(rectText(box), rectText(dPicture)));
                check(QStringLiteral("room %1, the %2 eye: not one pixel of the picture inside the line of facts").arg(state, side), coverSeen == 0, QStringLiteral("%1 pixels").arg(coverSeen));
            }
        }
    }
    return 0;
}
