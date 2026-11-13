// Milestone 9's proofs: the glyph browser and a glyph as a seed, a font the project names and the machine no
// longer has, and the real fitter with four, eight and sixteen procedures. Included by editor-proof.cpp, inside
// its own namespace, after m8-scenarios.inc.

/// The button of a message widget that stands for `action`, once the message stands still: it slides in, and a
/// click sent while it slides lands beside the button (a person waits for it too).
QToolButton *messageButton(KMessageWidget *message, QAction *action)
{
    QTest::qWaitFor([&] { return !message->isShowAnimationRunning() && !message->isHideAnimationRunning(); }, 3000);
    QTest::qWait(200);
    for (QToolButton *b : message->findChildren<QToolButton *>()) {
        if (b->defaultAction() == action && b->isVisible()) {
            return b;
        }
    }
    return nullptr;
}

/// A part of the glyph panel brought into view, as a person scrolls to it in a short dock, then clicked.
bool clickInPanel(MainWindow *w, QWidget *part)
{
    if (auto *area = w->glyphDock()->findChild<QScrollArea *>(QStringLiteral("glyphScroll"))) {
        area->ensureWidgetVisible(part, 0, 8);
        QTest::qWait(150);
    }
    return clickWidget(part);
}

/// A real click on a glyph of the browser's grid.
bool clickGlyph(GlyphBrowser *gb, int row)
{
    QListWidgetItem *item = gb->grid()->item(row);
    if (!item) {
        return false;
    }
    if (auto *area = gb->window()->findChild<QScrollArea *>(QStringLiteral("glyphScroll"))) {
        area->ensureWidgetVisible(gb->grid(), 0, 8);
    }
    gb->grid()->scrollToItem(item);
    QTest::qWait(120);
    const QPoint p = gb->grid()->viewport()->mapToGlobal(gb->grid()->visualItemRect(item).center());
    return runInput([&](RealInput &in) {
        in.click(p);
        in.wait(200);
    });
}

/// The operator of that name, on whichever page it stands.
quint32 opAnywhere(Document *doc, const QString &name)
{
    for (int p = 0; p < doc->pageCount(); ++p) {
        for (const OpView &op : doc->pageOps(p)) {
            if (op.name == name) {
                return op.id;
            }
        }
    }
    return 0;
}

int rowOfCharacter(GlyphBrowser *gb, quint32 character)
{
    for (int i = 0; i < gb->grid()->count(); ++i) {
        if (gb->grid()->item(i)->data(Qt::UserRole + 1).toUInt() == character) {
            return i;
        }
    }
    return -1;
}

// The glyph browser: this machine's fonts, the fonts of drawings first; a glyph chosen by a click and placed as
// a seed by a click; what the project keeps about the font when it is saved.
int glyphs(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    GlyphBrowser *gb = w->glyphBrowser();
    const QList<FontView> fonts = Fonts::self()->list();
    int ofDrawings = 0;
    for (const FontView &f : fonts) {
        ofDrawings += f.ofDrawings;
    }
    check(QStringLiteral("the editor listed this machine's fonts with the core's own command, into the person's cache folder: %1 fonts, %2 of them fonts of drawings").arg(fonts.size()).arg(ofDrawings),
          fonts.size() > 100 && ofDrawings > 5 && QFileInfo::exists(Fonts::indexPath()) && Fonts::indexPath().contains(QStringLiteral(".cache")), Fonts::indexPath() + QLatin1Char(' ') + Fonts::self()->problem());
    check(QStringLiteral("the list starts with the fonts of drawings, the purest first; every font stands in it once"),
          !fonts.isEmpty() && fonts.constFirst().ofDrawings && fonts.constFirst().drawings == fonts.constFirst().chars && !fonts.constLast().ofDrawings
              && std::none_of(fonts.cbegin(), fonts.cend(), [&](const FontView &f) { return std::count_if(fonts.cbegin(), fonts.cend(), [&](const FontView &g) { return g.key == f.key; }) != 1; }),
          fonts.isEmpty() ? QString() : fonts.constFirst().key);
    check(QStringLiteral("a new project"), w->newProject() && doc->journal().isEmpty());
    raiseDock(w->glyphDock());
    QComboBox *fb = gb->fontBox();
    auto *model = qobject_cast<QStandardItemModel *>(fb->model());
    int headings = 0, named = 0;
    QString namedText;
    for (int i = 0; model && i < model->rowCount(); ++i) {
        const bool font = model->item(i)->data(Qt::UserRole + 1).isValid();
        if (!font && model->item(i)->font().bold()) {
            ++headings;
        } else if (!font) {
            ++named;
            namedText = model->item(i)->text();
        }
    }
    check(QStringLiteral("the browser's list of fonts: three headings; a heading is not a font; the font shown first is a font of drawings"), model && headings == 3 && !(model->item(0)->flags() & Qt::ItemIsEnabled) && fb->currentIndex() == 1,
          QStringLiteral("%1 headings, current %2").arg(headings).arg(fb->currentIndex()));
    check(QStringLiteral("fonts of drawings that are not on this machine are named with their licence class and where they are published, and cannot be chosen: nothing is fetched"), named >= 5 && namedText.contains(QLatin1Char('(')), namedText);
    check(QStringLiteral("\"Only drawings\" is marked from the start; nothing is chosen yet, so nothing can be placed"), gb->onlyDrawings()->isChecked() && !gb->placeButton()->isEnabled());
    // a font of icons, its snowflake
    const QString key = QStringLiteral("Font Awesome 7 Free Solid/Solid");
    check(QStringLiteral("%1 is shown; its glyphs are drawn as pictures by the Text operator itself").arg(key), gb->choose(key, 0) && waitFor([&] { return gb->pending() == 0; }, 60000) && gb->grid()->count() > 1000 && !gb->grid()->item(0)->icon().isNull(),
          QStringLiteral("%1 glyphs").arg(gb->grid()->count()));
    const int row = rowOfCharacter(gb, 0xf2dc);
    check(QStringLiteral("the snowflake (U+F2DC), chosen by a real click on its picture"), row >= 0 && clickGlyph(gb, row) && waitFor([&] { return gb->character() == 0xf2dc; }, 3000) && gb->placeButton()->isEnabled(),
          QStringLiteral("row %1, chosen U+%2").arg(row).arg(gb->character(), 0, 16));
    check(QStringLiteral("the browser says the glyph's number, the name the font gives it, and what its Text costs as a seed: 82 bytes"), gb->glyphFacts()->text().contains(QStringLiteral("U+F2DC")) && gb->glyphFacts()->text().contains(QStringLiteral("snowflake"))
              && gb->glyphFacts()->text().contains(QStringLiteral("82")), gb->glyphFacts()->text());
    check(QStringLiteral("the browser says whose font it is and its licence class, in the font's own words"), gb->about()->text().contains(key) && gb->about()->text().contains(QLocale().toString(1422)), gb->about()->text());
    check(QStringLiteral("picture: the glyph browser"), capture(QStringLiteral("g01-glyph-browser")));
    // placed
    check(QStringLiteral("Place as a Seed, by a real click: one step of the person's; a page of its own with a Flat and a Text; the seed is selected"),
          clickInPanel(w, gb->placeButton()) && waitFor([&] { return doc->journal().size() == 1; }, 5000) && !doc->journal().constLast().partner && pageNamed(doc, QStringLiteral("seed.snowflake")) >= 0
              && doc->pageOps(pageNamed(doc, QStringLiteral("seed.snowflake"))).size() == 2 && w->canvas()->selected() == opAnywhere(doc, QStringLiteral("seed.snowflake")),
          doc->journal().isEmpty() ? QString() : doc->journal().constLast().label);
    OpView seed;
    doc->op(opAnywhere(doc, QStringLiteral("seed.snowflake")), &seed);
    check(QStringLiteral("the seed is a Text of version 2: twelve words, three strings, the glyph as UTF-8, the font by its name"), seed.className == QLatin1String("Text") && seed.words.size() == 12 && seed.words[9] == 2 && seed.strings == 3
              && doc->opString(seed.id, 1) == key, QStringLiteral("%1 words, font %2").arg(seed.words.size()).arg(doc->opString(seed.id, 1)));
    check(QStringLiteral("the window says the seed's name, its bytes, and how a procedure takes it"), w->messageWidget()->isVisible() && w->messageWidget()->text().contains(QStringLiteral("seed.snowflake")) && w->messageWidget()->text().contains(QStringLiteral("82")),
          w->messageWidget()->text());
    check(QStringLiteral("the preview draws the seed: 512 by 512, white in the middle, black in the corner; it says which font drew the text"),
          previewSettled(w) && pv->image().size() == QSize(512, 512) && qRed(pv->image().pixel(256, 256)) > 200 && qRed(pv->image().pixel(2, 2)) == 0 && pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text().contains(QStringLiteral("Font Awesome 7 Free Solid")),
          pv->refusal() + pv->findChild<QLabel *>(QStringLiteral("previewFacts"))->text());
    const QString sum = pv->checksum();
    // the same seed from the command line draws the same picture
    const QString typed = outDir + QStringLiteral("/seed.txt");
    QProcess seedMaker;
    seedMaker.setStandardOutputFile(typed);
    seedMaker.start(qEnvironmentVariable("SWZ_WZ"), {QStringLiteral("seed"), key, QStringLiteral("U+F2DC"), QStringLiteral("--fonts"), Fonts::indexPath()});
    seedMaker.waitForFinished(20000);
    const QByteArray graph = fileBytes(typed);
    swz_limits_t lim{256, 30.0, 0, 0, 0, 0};
    swz_picture_t pic{};
    QString direct;
    if (swz_draw_graph(reinterpret_cast<const uint8_t *>(graph.constData()), size_t(graph.size()), &lim, &pic) == 0) {
        QCryptographicHash hash(QCryptographicHash::Sha256);
        const quint32 wh[2] = {pic.width, pic.height};
        hash.addData(QByteArrayView(reinterpret_cast<const char *>(wh), 8));
        hash.addData(QByteArrayView(reinterpret_cast<const char *>(pic.rgba), qsizetype(pic.width) * pic.height * 4));
        direct = QString::fromLatin1(hash.result().toHex());
        swz_free(pic.rgba);
    }
    check(QStringLiteral("the seed the command line makes for the same glyph (wz seed) draws the same bytes as the seed the window placed"), !sum.isEmpty() && direct == sum, direct + QLatin1Char(' ') + sum);
    // a second glyph, by a real click on another picture
    const int other = rowOfCharacter(gb, 0xf06c);
    check(QStringLiteral("another glyph (the leaf, U+F06C) chosen and placed by real clicks: a second seed on its own page, a second step"),
          other >= 0 && clickGlyph(gb, other) && waitFor([&] { return gb->character() == 0xf06c; }, 3000) && clickInPanel(w, gb->placeButton()) && waitFor([&] { return doc->journal().size() == 2; }, 5000)
              && pageNamed(doc, QStringLiteral("seed.leaf")) >= 0);
    // a procedure takes the seed through a Load: here by the document's own step, as the page's canvas does
    // saved: what the project keeps about its font
    const QString saved = outDir + QStringLiteral("/seeds.k");
    check(QStringLiteral("before it is saved the project keeps no record of the font; the font is on this machine"), doc->fonts().size() == 1 && !doc->fonts().constFirst().recorded && doc->fonts().constFirst().state == 0 && doc->fonts().constFirst().uses == 2
              && !w->fontMessage()->isVisible());
    check(QStringLiteral("the project is saved"), w->writeTo(QUrl::fromLocalFile(saved)) && !w->modified());
    const QList<DocFontView> kept = doc->fonts();
    const QByteArray file = fileBytes(saved);
    check(QStringLiteral("the saved file holds a fonts part after everything werkkzeug3 reads: the font's name, its PostScript name, its file's name and SHA-256, its licence class"),
          kept.size() == 1 && kept.constFirst().recorded && kept.constFirst().sha256.size() == 64 && !kept.constFirst().postscript.isEmpty() && kept.constFirst().file.endsWith(QStringLiteral(".ttf")) && file.contains("SWZF") && file.contains("FZWS")
              && file.contains(kept.constFirst().sha256.toLatin1()) && file.contains(kept.constFirst().postscript.toLatin1()),
          kept.isEmpty() ? QString() : QStringLiteral("%1 | %2 | %3 | %4 | %5").arg(kept.constFirst().key, kept.constFirst().postscript, kept.constFirst().file, kept.constFirst().sha256, kept.constFirst().licence));
    out << "kept: " << (kept.isEmpty() ? QString() : QStringLiteral("%1; PostScript name %2; file %3; SHA-256 %4; licence class %5; by %6").arg(kept.constFirst().key, kept.constFirst().postscript, kept.constFirst().file, kept.constFirst().sha256, kept.constFirst().licence,
                                                                                                                                                   kept.constFirst().designer.isEmpty() ? kept.constFirst().copyright : kept.constFirst().designer)) << "\n";
    check(QStringLiteral("opened again, the project draws the seed to the same bytes"), w->openUrl(QUrl::fromLocalFile(saved)) && doc->fonts().size() == 1 && doc->fonts().constFirst().recorded && doc->fonts().constFirst().state == 0
              && (w->canvas()->select(opAnywhere(doc, QStringLiteral("seed.snowflake"))), true) && clickOp(w, opAnywhere(doc, QStringLiteral("seed.snowflake"))) && previewSettled(w) && pv->checksum() == sum && !w->fontMessage()->isVisible(), pv->checksum() + pv->refusal());
    // on an object, in 3D: the seed as a texture on the sphere
    w->shownOnAction()->setCurrentItem(1);
    Q_EMIT w->shownOnAction()->indexTriggered(1);
    check(QStringLiteral("View, Show the Picture On, A Sphere: the seed on a lit sphere, two cameras, in 3D from the start"), stereoSettled(w, true) && pv->shownOn() == 0 && !pv->leftEye().isNull() && pv->leftEye() != pv->rightEye(), pv->stereoSaid() + pv->refusal());
    Eyes e = captureEyes(QStringLiteral("g02-seed-on-a-sphere"));
    const QRect area = areaOnScreen(w);
    check(QStringLiteral("the compositor drew two eyes that differ inside the 3D area and nowhere else"), e.taken && e.two && differing(e, area) > 50 && differing(e, e.left.rect(), area) == 0, QString::number(differing(e, area)));
    w->shownOnAction()->setCurrentItem(0);
    Q_EMIT w->shownOnAction()->indexTriggered(0);
    check(QStringLiteral("in the dock as it opens, what places a glyph is in view without scrolling, and the panel is never wider than its dock: the grid, the chosen glyph's line and Place as a Seed"),
          [&] {
              auto *area = w->glyphDock()->findChild<QScrollArea *>(QStringLiteral("glyphScroll"));
              if (!area) {
                  return false;
              }
              area->verticalScrollBar()->setValue(0);
              QTest::qWait(100);
              const QRect view = area->viewport()->rect();
              return view.contains(gb->placeButton()->mapTo(area->viewport(), gb->placeButton()->rect().center())) && view.contains(gb->grid()->mapTo(area->viewport(), QPoint(4, 4)))
                  && gb->width() <= area->viewport()->width() && !area->horizontalScrollBar()->isVisible();
          }(),
          QStringLiteral("the panel is %1 by %2 px in a dock of %3 by %4 px").arg(gb->width()).arg(gb->height()).arg(w->glyphDock()->width()).arg(w->glyphDock()->height()));
    check(QStringLiteral("the glyph panel shows its two sentences whole (each has the height its words need at the panel's width), in a scroll area of its dock"),
          gb->about()->height() >= gb->about()->heightForWidth(gb->about()->width()) && gb->glyphFacts()->height() >= gb->glyphFacts()->heightForWidth(gb->glyphFacts()->width()) && !gb->about()->text().isEmpty()
              && w->glyphDock()->findChild<QScrollArea *>(QStringLiteral("glyphScroll")),
          QStringLiteral("%1 of %2 px, %3 of %4 px; the panel %5 px wide, its sentences %6 px wide, %7 letters")
              .arg(gb->about()->height())
              .arg(gb->about()->heightForWidth(gb->about()->width()))
              .arg(gb->glyphFacts()->height())
              .arg(gb->glyphFacts()->heightForWidth(gb->glyphFacts()->width()))
              .arg(gb->width())
              .arg(gb->about()->width())
              .arg(gb->about()->text().size()));
    out << "said: " << gb->onlyDrawings()->text() << " | " << gb->placeButton()->text() << " | " << gb->lookAgainButton()->text() << " | " << gb->filter()->placeholderText() << " | " << w->glyphDock()->windowTitle() << " | "
        << (model ? model->item(0)->text() : QString()) << " | " << gb->about()->text() << " | " << gb->glyphFacts()->text() << "\n";
    return 0;
}

// A font the project names and the machine no longer has. The machine's font folders are a folder of this proof
// (SWZ_FONT_DIRS, set before the window opened), so that a font can be taken away and put back.
int fontMissing(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    GlyphBrowser *gb = w->glyphBrowser();
    const QString dir = qEnvironmentVariable("SWZ_FONT_DIRS");
    const QString key = QStringLiteral("Font Awesome 7 Free Solid/Solid");
    const QString fontFile = dir + QStringLiteral("/fa-solid-900.ttf");
    const QByteArray fontBytes = fileBytes(fontFile);
    QLabel *facts = pv->findChild<QLabel *>(QStringLiteral("previewFacts"));
    check(QStringLiteral("this proof's machine has five font files, and the editor listed them"), Fonts::self()->list().size() == 5 && !fontBytes.isEmpty(), QString::number(Fonts::self()->list().size()));
    raiseDock(w->glyphDock());
    check(QStringLiteral("a new project; the snowflake of %1 is placed as a seed and drawn").arg(key), w->newProject() && gb->choose(key, 0xf2dc) && clickInPanel(w, gb->placeButton()) && waitFor([&] { return doc->journal().size() == 1; }, 5000) && previewSettled(w)
              && qRed(pv->image().pixel(256, 256)) > 200, pv->refusal());
    const QString sum = pv->checksum();
    const QString saved = outDir + QStringLiteral("/seed.k");
    check(QStringLiteral("saved: the project keeps its record of the font; nothing is said about fonts"), w->writeTo(QUrl::fromLocalFile(saved)) && doc->fonts().size() == 1 && doc->fonts().constFirst().recorded && !w->fontMessage()->isVisible());
    if (doc->fonts().isEmpty()) {
        return 1; // nothing was placed: what follows has nothing to stand on
    }
    const DocFontView rec = doc->fonts().constFirst();

    // the font is taken off the machine
    check(QStringLiteral("the font's file is removed from the machine's font folder"), QFile::remove(fontFile) && !QFileInfo::exists(fontFile));
    check(QStringLiteral("Look for Fonts Again, by a real click in the glyph browser: four fonts now"), clickInPanel(w, gb->lookAgainButton()) && waitFor([&] { return Fonts::self()->list().size() == 4; }, 20000), QString::number(Fonts::self()->list().size()));
    KMessageWidget *fm = w->fontMessage();
    check(QStringLiteral("the window says which font is missing: its family and style, its PostScript name, its file, whose work it is, its licence class, and that nothing is drawn in its place"),
          waitFor([&] { return fm->isVisible(); }, 5000) && fm->messageType() == KMessageWidget::Error && fm->text().contains(QStringLiteral("Font Awesome 7 Free Solid")) && fm->text().contains(rec.postscript) && fm->text().contains(QStringLiteral("fa-solid-900.ttf"))
              && fm->text().contains(Fonts::licenceShown(rec.licence)) && doc->fonts().constFirst().state == 3,
          fm->text());
    check(QStringLiteral("a licence class that is words is said in the window's language"), QLocale().language() == QLocale::English || !fm->text().contains(QStringLiteral("not stated in the font")), fm->text());
    out << "said: " << fm->text() << "\n";
    check(QStringLiteral("its three choices are buttons: Choose Another Font, Look for Fonts Again, Draw Without the Texts"), messageButton(fm, w->chooseFontAction()) && messageButton(fm, w->lookForFontsAction()) && messageButton(fm, w->drawWithoutTextAction())
              && !messageButton(fm, w->takeFontAction()));
    check(QStringLiteral("the preview draws nothing in the font's place: it refuses by the font's name"), previewSettled(w) && !pv->refusal().isEmpty() && pv->refusal().contains(QStringLiteral("Font Awesome 7 Free Solid")) && pv->checksum() != sum, pv->refusal());
    out << "said: " << pv->refusal() << "\n";
    check(QStringLiteral("the core's own words inside its refusal (what the font does not state, a licence class that is words) are in the window's language too"),
          QLocale().language() == QLocale::English || !pv->refusal().contains(QStringLiteral("not stated")), pv->refusal());
    check(QStringLiteral("picture: a font is missing"), capture(QStringLiteral("n01-font-missing")));

    // choice 1: without the texts
    check(QStringLiteral("Draw Without the Texts, by a real click: the picture is drawn without its text (black in the middle), and the preview says one Text handed its input on"),
          clickWidget(messageButton(fm, w->drawWithoutTextAction())) && waitFor([&] { return w->textHandsOnAction()->isChecked(); }, 3000) && previewSettled(w) && pv->refusal().isEmpty() && qRed(pv->image().pixel(256, 256)) == 0
              && facts->text().contains(QStringLiteral("1 ")),
          pv->refusal() + facts->text());
    check(QStringLiteral("the message says that the texts are left out, and no longer offers it"), fm->isVisible() && !messageButton(fm, w->drawWithoutTextAction()) && messageButton(fm, w->chooseFontAction()), fm->text());
    out << "said: " << fm->text() << "\n";
    w->textHandsOnAction()->setChecked(false);
    check(QStringLiteral("the switch unmarked again (View, Draw Past Text Operators): refused by the font's name as before"), previewSettled(w) && !pv->refusal().isEmpty());

    // choice 2: another font
    const int steps = int(doc->journal().size());
    QTest::qWait(600); // the message has settled after the switch
    QToolButton *chooser = messageButton(fm, w->chooseFontAction());
    check(QStringLiteral("Choose Another Font, by a real click: a list of this machine's fonts opens"), clickWidget(chooser) && waitFor([&] { return w->findChild<QInputDialog *>() && w->findChild<QInputDialog *>()->isVisible(); }, 5000),
          chooser ? QStringLiteral("the button stands at %1,%2, %3 by %4").arg(chooser->mapTo(w, QPoint(0, 0)).x()).arg(chooser->mapTo(w, QPoint(0, 0)).y()).arg(chooser->width()).arg(chooser->height()) : QStringLiteral("no button"));
    QInputDialog *dialog = w->findChild<QInputDialog *>();
    const QString offered = dialog ? dialog->comboBoxItems().join(QStringLiteral(", ")) : QString();
    check(QStringLiteral("the list holds the four fonts that are here, the fonts of drawings first"), dialog && dialog->comboBoxItems().size() == 4 && !dialog->comboBoxItems().contains(key), offered);
    check(QStringLiteral("picture: the list of fonts"), capture(QStringLiteral("n02-choose-another-font")));
    // the dialog is a window of its own, placed by the compositor: it is answered by the Enter key, a real key
    if (dialog) {
        dialog->setFocus();
    }
    QTest::qWait(300);
    runInput([&](RealInput &in) {
        in.key({RealInput::Enter});
        in.wait(400);
    });
    check(QStringLiteral("answered by the Enter key: one step of the person's; the text names the chosen font, and the message is gone"),
          waitFor([&] { return doc->journal().size() == steps + 1; }, 5000) && !doc->journal().constLast().partner && doc->fonts().size() == 1 && doc->fonts().constFirst().key != key && doc->fonts().constFirst().state == 0
              && waitFor([&] { return !fm->isVisible(); }, 3000),
          doc->fonts().isEmpty() ? QString() : doc->fonts().constFirst().key);
    check(QStringLiteral("the preview draws again, with the chosen font, and says so"), previewSettled(w) && pv->refusal().isEmpty() && !pv->image().isNull() && pv->checksum() != sum, pv->refusal() + facts->text());
    check(QStringLiteral("Undo takes the choice back like any other step: the font is missing again, and said"), doc->undo() && waitFor([&] { return fm->isVisible(); }, 3000) && doc->fonts().constFirst().key == key && doc->fonts().constFirst().state == 3);

    // choice 3: the font comes back
    QFile back(fontFile);
    check(QStringLiteral("the font's file is put back into the machine's font folder"), back.open(QIODevice::WriteOnly) && back.write(fontBytes) == fontBytes.size());
    back.close();
    check(QStringLiteral("Look for Fonts Again, by a real click on the message's own button: the message goes, and the seed is drawn to the bytes it had before the font went away"),
          clickWidget(messageButton(fm, w->lookForFontsAction())) && waitFor([&] { return Fonts::self()->list().size() == 5 && !fm->isVisible(); }, 20000) && previewSettled(w) && pv->refusal().isEmpty() && pv->checksum() == sum,
          pv->checksum() + QLatin1Char(' ') + sum + pv->refusal() + QLatin1Char(' ') + facts->text().replace(QLatin1Char('\n'), QStringLiteral(" / ")) + QStringLiteral(" | shown %1, selected %2, font %3").arg(pv->shownOperator()).arg(w->canvas()->selected()).arg(doc->fonts().isEmpty() ? QString() : doc->fonts().constFirst().key) + QStringLiteral("; the Text names %1; %2 steps applied of %3").arg(doc->opString(pv->shownOperator(), 1)).arg(doc->appliedSteps()).arg(doc->journal().size()));

    out << "state: preview busy " << pv->busy() << ", shows operator " << pv->shownOperator() << ", selected " << w->canvas()->selected() << ", the Text names " << doc->opString(pv->shownOperator(), 1) << ", steps " << doc->appliedSteps() << " of "
        << doc->journal().size() << ", fonts " << Fonts::self()->list().size() << ", message visible " << fm->isVisible() << ", refusal [" << pv->refusal() << "], sum " << pv->checksum() << "\n";

    // another version of the font: the same family and style, another file
    QFile changed(fontFile);
    check(QStringLiteral("the font's file is replaced by one with another checksum (the same font with one more byte after its end)"), changed.open(QIODevice::Append) && changed.write("\n", 1) == 1);
    changed.close();
    check(QStringLiteral("Look for Fonts Again: the window says that this machine's font is another version than the one the project was made with, and that it is drawn"),
          clickInPanel(w, gb->lookAgainButton()) && waitFor([&] { return fm->isVisible() && fm->messageType() == KMessageWidget::Warning; }, 20000) && doc->fonts().constFirst().state == 2 && fm->text().contains(key) && messageButton(fm, w->takeFontAction())
              && !messageButton(fm, w->drawWithoutTextAction()),
          fm->text());
    out << "said: " << fm->text() << "\n";
    // since milestone 10 the drawing's notes are said in the window's language: the note names the font; in English
    // it is the core's own sentence, in another language none of that sentence's English is left
    const auto saysOtherFile = [&] {
        const QString notes = facts->text().section(QLatin1Char('\n'), 1);
        const bool inEnglish = notes.contains(QStringLiteral("another version")) || notes.contains(QStringLiteral("is not the one the document was made with"));
        return notes.contains(QStringLiteral("Font Awesome 7 Free Solid")) && inEnglish == (QLocale().language() == QLocale::English);
    };
    check(QStringLiteral("the preview draws with this machine's font and says, in the window's language, that it is another file or version than the project's"), waitFor([&] { return previewSettled(w) && saysOtherFile(); }, 15000) && pv->refusal().isEmpty() && !pv->image().isNull(),
          facts->text());
    out << "said: " << facts->text().section(QLatin1Char('\n'), 1).replace(QLatin1Char('\n'), QStringLiteral(" / ")) << "\n";
    check(QStringLiteral("picture: another version of the font"), capture(QStringLiteral("n03-another-version")));
    check(QStringLiteral("Take This Machine's Font, by a real click: the project's record is this machine's file from now on; the message goes; the project counts as changed"),
          clickWidget(messageButton(fm, w->takeFontAction())) && waitFor([&] { return !fm->isVisible(); }, 3000) && doc->fonts().constFirst().state == 0 && doc->fonts().constFirst().sha256 != rec.sha256 && w->modified(), fm->text());
    return 0;
}

// The real fitter inside the window with four, eight and sixteen procedures for one picture (milestone 8 proved
// these counts in the window with the stand-in only).
int fitCounts(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    qputenv("SWZ_FITTER", qgetenv("SWZ_REAL_FITTER"));
    const QString picture = qEnvironmentVariable("SWZ_FIT_PICTURE");
    check(QStringLiteral("the fitter is the real one, and there is a picture to fit"), QFileInfo(qEnvironmentVariable("SWZ_REAL_FITTER")).isExecutable() && QFileInfo::exists(picture), picture);
    check(QStringLiteral("a new project"), w->newProject() && doc->journal().isEmpty());
    raiseDock(w->fitDock());
    QString said;
    check(QStringLiteral("the picture is chosen"), fit->choosePicture(picture, &said), said);
    struct Count {
        const char *asked;
        const char *top;
        int procedures;
    };
    const Count counts[] = {{"4", "Quad", 4}, {"4x2", "Grid", 8}, {"2x4", "Grid", 8}, {"16", "Grid", 16}};
    QStringList sums;
    for (const Count &c : counts) {
        const QString asked = QLatin1String(c.asked);
        FitOptions o;
        o.procedures = asked;
        fit->setOptions(o);
        const int stepsBefore = int(doc->journal().size());
        QElapsedTimer wall;
        wall.start();
        Heart heart([&] { return fit->busy(); });
        check(QStringLiteral("%1 procedures: Fit the Picture, by a real click; the real fitter runs and its answer is placed").arg(asked),
              clickWidget(fit->startButton()) && waitFor([&] { return fit->busy() || doc->journal().size() > stepsBefore; }, 10000) && waitFor([&] { return !fit->busy() && doc->journal().size() > stepsBefore && fit->placedFirst() != 0; }, 1500000),
              fit->stateLabel()->text());
        OpView top;
        const bool have = doc->op(fit->placedFirst(), &top);
        const int page = pageNamed(doc, fit->lastName());
        int loads = 0;
        if (page >= 0) {
            for (const OpView &o2 : doc->pageOps(page)) {
                loads += o2.className == QLatin1String("Load") && o2.y == top.y - 1 && o2.x >= top.x && o2.x < top.x + top.width; // the Loads that stand on it
            }
        }
        check(QStringLiteral("%1 procedures: the adapter was asked for them; a %2 stands on the page with %3 procedures above it, each a named stack of its own; one step of the person's")
                  .arg(asked, QLatin1String(c.top))
                  .arg(c.procedures),
              have && fit->lastAsk() == QStringList({QStringLiteral("--procedures"), asked}) && top.className == QLatin1String(c.top) && loads == c.procedures && doc->journal().size() == stepsBefore + 1 && !doc->journal().constLast().partner,
              QStringLiteral("%1 with %2 Loads; asked %3; %4 steps").arg(top.className).arg(loads).arg(fit->lastAsk().join(QLatin1Char(' '))).arg(doc->journal().size() - stepsBefore));
        check(QStringLiteral("%1 procedures: the tool draws them as one picture beside the picture they were fitted to").arg(asked), waitFor([&] { return !fit->comparing() && !fit->procedureView()->image().isNull(); }, 120000) && !fit->procedureChecksum().isEmpty(),
              fit->stateLabel()->text());
        check(QStringLiteral("%1 procedures: the window stayed the person's while the fitter ran (its longest pause %2 ms)").arg(asked).arg(heart.longest), heart.longest < 1500, QString::number(heart.longest));
        out << asked << ": fitted and placed in " << wall.elapsed() / 1000 << " s; " << doc->pageOps(page).size() << " operators on the page; picture " << fit->procedureChecksum().left(16) << "\n";
        sums << fit->procedureChecksum();
        check(QStringLiteral("picture: %1 procedures placed by the real fitter").arg(asked), capture(QStringLiteral("r-%1-procedures").arg(asked)));
    }
    check(QStringLiteral("the four answers are four different pictures"), QSet<QString>(sums.cbegin(), sums.cend()).size() == 4, sums.join(QLatin1Char(' ')));
    return 0;
}
