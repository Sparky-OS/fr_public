// Stereo Werkkzeug, the editor's proof: milestone 10's scenarios. The fitter places glyph seeds by itself, as the
// person's choice in "How to Fit the Picture" and as a partner's argument; the drawing's notes are said in the
// person's language, in the window and in a partner's answer, and no language reaches the project's file.
// Included by editor-proof.cpp. Licence: BSD 2-clause, see ../../LICENSE.txt.

namespace
{
int classOnPage(Document *doc, int page, const char *className)
{
    int n = 0;
    if (page >= 0) {
        for (const OpView &o : doc->pageOps(page)) {
            n += o.className == QLatin1String(className);
        }
    }
    return n;
}

// A glyph index made earlier for this machine's fonts, when the rig has one (SWZ_SEED_GLYPHINDEX): laid where the
// editor keeps its own, so that the fit does not read every font's glyphs again. Without it the fit makes it.
bool layGlyphIndex()
{
    const QString made = qEnvironmentVariable("SWZ_SEED_GLYPHINDEX");
    if (made.isEmpty()) {
        return false;
    }
    const QString mine = Fonts::indexPath() + QStringLiteral(".glyphs");
    QFile::remove(mine);
    QFile::remove(mine + QStringLiteral(".of"));
    return QFile::copy(made, mine) && QFile::copy(made + QStringLiteral(".of"), mine + QStringLiteral(".of"));
}

// Fit the Picture by a real click; waits for the answer to be placed. The longest sentence the tool's state
// showed while the fitter ran is kept in *longest (the glyph index being made says itself there).
bool fitByClick(MainWindow *w, int stepsBefore, QString *longest, int msecs)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    // a long sentence in the tool's state can push the button out of the dock's view: the person scrolls to it
    if (QScrollArea *scroll = w->findChild<QScrollArea *>(QStringLiteral("fitScroll"))) {
        scroll->ensureWidgetVisible(fit->startButton());
        QTest::qWait(200);
    }
    if (!clickWidget(fit->startButton()) || !waitFor([&] { return fit->busy() || doc->journal().size() > stepsBefore; }, 10000)) {
        return false;
    }
    return waitFor([&] {
        const QString t = fit->stateLabel()->text();
        if (longest && t.size() > longest->size()) {
            *longest = t;
        }
        return !fit->busy() && doc->journal().size() > stepsBefore && fit->placedFirst() != 0;
    }, msecs);
}
}

// The person asks the fitter to place glyph seeds by itself: the choice in the dialog (off from the start), a
// picture of four glyphs fitted with four procedures, the same picture without seeds, a picture without glyphs.
int fitSeeds(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    qputenv("SWZ_FITTER", qgetenv("SWZ_REAL_FITTER"));
    const QString dir = qEnvironmentVariable("SWZ_SEED_PICTURES");
    const QString quarters = dir + QStringLiteral("/quarters.ppm"), plain = dir + QStringLiteral("/plain.ppm");
    check(QStringLiteral("the fitter is the real one, and the proof's pictures are there: four glyphs drawn by the core, and a noise without a glyph"),
          QFileInfo(qEnvironmentVariable("SWZ_REAL_FITTER")).isExecutable() && QFileInfo::exists(quarters) && QFileInfo::exists(plain), dir);
    QString fontsSaid;
    check(QStringLiteral("the editor listed this machine's fonts"), Fonts::self()->ensure(&fontsSaid) && Fonts::self()->count() > 0, fontsSaid);
    const bool laid = layGlyphIndex();
    out << "glyph index: " << (laid ? "made earlier for this machine's fonts, laid in the editor's cache" : "not there: the first fit with glyph seeds makes it") << "\n";
    check(QStringLiteral("a new project"), w->newProject() && doc->journal().isEmpty());
    raiseDock(w->fitDock());
    QString said;
    check(QStringLiteral("the picture of four glyphs is chosen; nothing about glyphs is asked of a fit from the start"),
          fit->choosePicture(quarters, &said) && fit->options().arguments().isEmpty() && !fit->options().glyphSeeds, said);

    // the dialog, opened by a click: the choice is there, and off
    check(QStringLiteral("How to Fit, by a click: its window opens"), clickWidget(fit->optionsButton()) && waitFor([&] { return w->findChild<FitOptionsDialog *>() && w->findChild<FitOptionsDialog *>()->isVisible(); }, 5000));
    FitOptionsDialog *dialog = w->findChild<FitOptionsDialog *>();
    if (!dialog) {
        return 1;
    }
    QTest::qWait(400);
    QComboBox *seeds = dialog->glyphSeedsBox();
    check(QStringLiteral("“Glyph seeds are placed by” offers two: nobody, which stands chosen from the start, and the fitter; the dialog still fits the screen"),
          seeds && seeds->count() == 2 && seeds->currentIndex() == 0 && !seeds->currentData().toBool() && seeds->itemData(1).toBool() && !seeds->toolTip().isEmpty() && dialog->height() <= 800 && dialog->width() <= 1280,
          seeds ? QStringLiteral("%1 | %2 (%3x%4)").arg(seeds->itemText(0), seeds->itemText(1)).arg(dialog->width()).arg(dialog->height()) : QString());
    check(QStringLiteral("picture: the dialog with the new choice, in this language"), capture(QStringLiteral("s01-how-to-fit")));
    out << "said: " << (seeds ? seeds->itemText(0) + QStringLiteral(" | ") + seeds->itemText(1) + QStringLiteral(" | ") + seeds->toolTip() : QString()) << "\n";
    dialog->proceduresBox()->setCurrentIndex(dialog->proceduresBox()->findData(QStringLiteral("4")));
    seeds->setCurrentIndex(1);
    dialog->findChild<QDialogButtonBox *>()->button(QDialogButtonBox::Ok)->setFocus();
    runInput([&](RealInput &in) {
        in.key({RealInput::Enter});
        in.wait(300);
    });
    const QStringList asked = {QStringLiteral("--procedures"), QStringLiteral("4"), QStringLiteral("--glyphs"), QStringLiteral("fitter")};
    check(QStringLiteral("four procedures and the fitter's own seeds chosen; OK by the Enter key: the fit will be asked for both, and the tool's sentence says so"),
          waitFor([&] { return fit->options().glyphSeeds; }, 5000) && fit->options().arguments() == asked, fit->options().arguments().join(QLatin1Char(' ')));
    out << "said: " << fit->optionsLabel()->text() << "\n";

    // the fit: four procedures, each with the glyph of its own quarter as its seed
    QString longest;
    Heart heart([&] { return fit->busy(); });
    check(QStringLiteral("Fit the Picture, by a real click: the real fitter runs and its answer is placed"), fitByClick(w, 0, &longest, 1500000), fit->stateLabel()->text());
    OpView top;
    const int page = pageNamed(doc, fit->lastName());
    const bool have = doc->op(fit->placedFirst(), &top);
    const int texts = classOnPage(doc, page, "Text"), scatters = classOnPage(doc, page, "Scatter");
    check(QStringLiteral("what stands on the page: a Quad over four procedures, as without seeds, and in them four Text operators, one glyph a quarter, each laid by a Scatter; one step of the person's"),
          have && fit->lastAsk() == asked && top.className == QLatin1String("Quad") && texts == 4 && scatters >= 4 && doc->journal().size() == 1 && !doc->journal().constLast().partner,
          QStringLiteral("%1; %2 Text, %3 Scatter; asked %4; %5 steps").arg(top.className).arg(texts).arg(scatters).arg(fit->lastAsk().join(QLatin1Char(' '))).arg(doc->journal().size()));
    const QString stateSeeds = fit->stateLabel()->text();
    check(QStringLiteral("the tool says, in this language, in how many of the picture's procedures the fitter placed seeds: 4 of 4"), stateSeeds.count(QLatin1Char('4')) >= 2, stateSeeds);
    out << "said: " << stateSeeds << "\n";
    if (!laid) {
        check(QStringLiteral("the glyph index was made by this fit, and the tool said so while it waited: how many fonts, once, a few minutes"),
              QFileInfo::exists(Fonts::indexPath() + QStringLiteral(".glyphs")) && QFileInfo::exists(Fonts::indexPath() + QStringLiteral(".glyphs.of")) && longest.size() > stateSeeds.size() / 2 && longest.contains(QRegularExpression(QStringLiteral("[0-9]{2,}"))), longest);
        out << "said: " << longest << "\n";
    }
    const QList<DocFontView> fonts = doc->fonts();
    check(QStringLiteral("the project records the font whose glyphs the fitter placed: its name, its file's checksum, its licence class"),
          fonts.size() == 1 && fonts.constFirst().family.contains(QStringLiteral("Font Awesome")) && fonts.constFirst().sha256.size() == 64 && !fonts.constFirst().licence.isEmpty() && fonts.constFirst().state == 0,
          fonts.isEmpty() ? QString() : fonts.constFirst().key + QStringLiteral(", ") + fonts.constFirst().licence);
    check(QStringLiteral("the tool draws the four procedures as one picture beside the picture they were fitted to"), waitFor([&] { return !fit->comparing() && !fit->procedureView()->image().isNull(); }, 120000) && !fit->procedureChecksum().isEmpty(), fit->stateLabel()->text());
    check(QStringLiteral("the window stayed the person's while the fitter ran (its longest pause %1 ms)").arg(heart.longest), heart.longest < 1500, QString::number(heart.longest));
    const QString sumSeeds = fit->procedureChecksum();
    check(QStringLiteral("picture: four procedures with glyph seeds the fitter placed"), capture(QStringLiteral("s02-seeds-placed")));

    // the same picture as the fit always was: no seed, no Text
    FitOptions o;
    o.procedures = QStringLiteral("4");
    fit->setOptions(o);
    int steps = int(doc->journal().size());
    check(QStringLiteral("the same picture with “nobody”: the fit runs and its answer is placed"), fitByClick(w, steps, nullptr, 600000), fit->stateLabel()->text());
    const int pageNone = pageNamed(doc, fit->lastName());
    check(QStringLiteral("without the choice the fit is asked for four procedures and nothing more, holds no Text, and the tool says nothing about glyphs"),
          fit->lastAsk() == QStringList({QStringLiteral("--procedures"), QStringLiteral("4")}) && pageNone != page && classOnPage(doc, pageNone, "Text") == 0 && fit->stateLabel()->text() != stateSeeds,
          QStringLiteral("%1 Text; %2").arg(classOnPage(doc, pageNone, "Text")).arg(fit->stateLabel()->text()));
    check(QStringLiteral("the two results are two different pictures: both ways are the person's"), waitFor([&] { return !fit->comparing() && !fit->procedureChecksum().isEmpty(); }, 120000) && fit->procedureChecksum() != sumSeeds, fit->procedureChecksum().left(16) + QLatin1Char(' ') + sumSeeds.left(16));
    check(QStringLiteral("picture: the same picture fitted without seeds"), capture(QStringLiteral("s03-without-seeds")));

    // a picture without glyph-like ink: the fitter places none and says so
    check(QStringLiteral("the picture without a glyph is chosen"), fit->choosePicture(plain, &said), said);
    o.glyphSeeds = true;
    fit->setOptions(o);
    steps = int(doc->journal().size());
    check(QStringLiteral("a noise with the fitter's own seeds asked for: the fit runs and its answer is placed"), fitByClick(w, steps, nullptr, 600000), fit->stateLabel()->text());
    const int pagePlain = pageNamed(doc, fit->lastName());
    check(QStringLiteral("no glyph lies over a noise: no Text stands on the page, and the tool says that the fitter placed no seed"),
          classOnPage(doc, pagePlain, "Text") == 0 && fit->stateLabel()->text() != stateSeeds && fit->stateLabel()->text().contains(QLatin1Char('4')), fit->stateLabel()->text());
    out << "said: " << fit->stateLabel()->text() << "\n";
    return 0;
}

// The red control: glyph seeds asked for on a machine whose font folders hold no font. The fit is refused in the
// person's language, says which and why, and nothing is placed; the same picture is fitted when nobody places seeds.
int fitSeedsNoFonts(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    qputenv("SWZ_FITTER", qgetenv("SWZ_REAL_FITTER"));
    const QString quarters = qEnvironmentVariable("SWZ_SEED_PICTURES") + QStringLiteral("/quarters.ppm");
    QString fontsSaid;
    check(QStringLiteral("this proof's machine has no font: the editor's list is empty, and it says why"), !Fonts::self()->ensure(&fontsSaid) && Fonts::self()->count() == 0 && !fontsSaid.isEmpty(), fontsSaid);
    check(QStringLiteral("a new project"), w->newProject() && doc->journal().isEmpty());
    raiseDock(w->fitDock());
    QString said;
    check(QStringLiteral("the picture of four glyphs is chosen"), fit->choosePicture(quarters, &said), said);
    FitOptions o;
    o.procedures = QStringLiteral("4");
    o.glyphSeeds = true;
    fit->setOptions(o);
    check(QStringLiteral("Fit the Picture, by a real click, with the fitter's own seeds asked for: the fit is not made"),
          clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && !fit->stateLabel()->text().isEmpty(); }, 30000) && fit->placedFirst() == 0 && doc->journal().isEmpty(), fit->stateLabel()->text());
    const QString refusal = fit->stateLabel()->text();
    check(QStringLiteral("the tool says which and why: glyph seeds were asked for, there is no list of fonts, and nothing was fitted; nothing is placed, no page, no step"),
          refusal.size() > 60 && doc->pageCount() <= 1 && doc->journal().isEmpty() && !QFileInfo::exists(Fonts::indexPath() + QStringLiteral(".glyphs")), refusal);
    out << "said: " << refusal << "\n";
    check(QStringLiteral("picture: the refusal in the Fit tool"), capture(QStringLiteral("n01-no-fonts-refused")));
    o.glyphSeeds = false;
    fit->setOptions(o);
    check(QStringLiteral("the same picture with “nobody”: fitted and placed (the way without seeds is the person's to take)"), fitByClick(w, 0, nullptr, 600000) && doc->journal().size() == 1, fit->stateLabel()->text());
    return 0;
}

// A partner asks for the fitter's own seeds (fit_picture, glyph_seeds "fitter"); an unknown value is refused.
int fitSeedsPartner(MainWindow *w, const QString &, const QString &scenario, const QStringList &command)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    qputenv("SWZ_FITTER", qgetenv("SWZ_REAL_FITTER"));
    const QString quarters = qEnvironmentVariable("SWZ_SEED_PICTURES") + QStringLiteral("/quarters.ppm");
    QString fontsSaid;
    check(QStringLiteral("the editor listed this machine's fonts"), Fonts::self()->ensure(&fontsSaid) && Fonts::self()->count() > 0, fontsSaid);
    out << "glyph index: " << (layGlyphIndex() ? "laid in the editor's cache" : "the fit makes it") << "\n";
    check(QStringLiteral("a new project, and the person's way for partners is kept: apply and show"), w->newProject() && w->partners()->mode() == quint32(SWZ_MODE_APPLY_AND_SHOW));
    raiseDock(w->fitDock());
    QString said;
    check(QStringLiteral("the person chooses the picture of four glyphs"), fit->choosePicture(quarters, &said), said);
    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    args << w->partners()->socketPath() << scenario;
    partnerProcess.start(command.constFirst(), args);
    check(QStringLiteral("the partner starts"), partnerProcess.waitForStarted(10000));
    check(QStringLiteral("the partner's call starts the fit in the Fit tool, asked for four procedures and the fitter's own seeds"),
          waitFor([&] { return fit->busy() && w->partners()->fitsUnderWay() == 1; }, 60000) && fit->lastAsk() == QStringList({QStringLiteral("--procedures"), QStringLiteral("4"), QStringLiteral("--glyphs"), QStringLiteral("fitter")}),
          fit->lastAsk().join(QLatin1Char(' ')));
    check(QStringLiteral("the fit ends and its answer is placed under the partner's name"), waitFor([&] { return !fit->busy() && doc->journal().size() == 1 && w->partners()->fitsUnderWay() == 0; }, 1500000) && doc->journal().constLast().partner,
          fit->stateLabel()->text());
    const int page = pageNamed(doc, fit->lastName());
    check(QStringLiteral("what stands on the page: four Text operators, one glyph a quarter"), classOnPage(doc, page, "Text") == 4, QString::number(classOnPage(doc, page, "Text")));
    // the window goes on answering the partner while this proof waits for it to end
    check(QStringLiteral("the partner ends"), waitFor([&] { return partnerProcess.state() == QProcess::NotRunning; }, 300000) && partnerProcess.exitCode() == 0);
    const QJsonObject rec = QJsonDocument::fromJson(partnerProcess.readAllStandardOutput().trimmed()).object();
    for (const QJsonValue &c : rec.value(QStringLiteral("checks")).toArray()) {
        check(QStringLiteral("partner: ") + c.toObject().value(QStringLiteral("name")).toString(), c.toObject().value(QStringLiteral("ok")).toBool(), c.toObject().value(QStringLiteral("detail")).toString());
    }
    check(QStringLiteral("the partner made checks of its own, and none failed"), rec.value(QStringLiteral("checks")).toArray().size() >= 3 && rec.value(QStringLiteral("failed")).toInt(-1) == 0, QString::number(rec.value(QStringLiteral("failed")).toInt(-1)));
    check(QStringLiteral("picture: the partner's fit with glyph seeds"), capture(QStringLiteral("p01-partner-seeds")));
    return 0;
}

// The drawing's notes in the person's language. A project whose textures make the font renderer and the core
// say something beside their pictures (a font that stands in, a missing glyph, variable axes, right-to-left runs,
// each colour glyph form) is opened; every texture is shown and what the window says is read; a partner draws
// the same textures and is told the same sentences; the project is written again and is the same file.
int notesSaid(MainWindow *w, const QString &, const QString &scenario, const QStringList &command)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    const QString project = qEnvironmentVariable("SWZ_NOTES_DOC");
    const QStringList names = qEnvironmentVariable("SWZ_NOTES_NAMES").split(QLatin1Char(','), Qt::SkipEmptyParts);
    const QByteArray original = fileBytes(project);
    QString fontsSaid;
    check(QStringLiteral("the editor listed this machine's fonts"), Fonts::self()->ensure(&fontsSaid) && Fonts::self()->count() > 0, fontsSaid);
    check(QStringLiteral("the project with %1 textures that have something to say opens").arg(names.size()), !original.isEmpty() && names.size() >= 8 && w->openUrl(QUrl::fromLocalFile(project)), project);
    QLabel *facts = pv->findChild<QLabel *>(QStringLiteral("previewFacts"));
    const bool english = QLocale().language() == QLocale::English;
    // words of the English sentences that must not stand in another language's notes
    const QStringList englishWords = {QStringLiteral("glyph(s)"), QStringLiteral("stands in for"), QStringLiteral("is drawn with"), QStringLiteral("no glyph for"), QStringLiteral("variable axes"), QStringLiteral("right-to-left"),
                                      QStringLiteral("drawn from"), QStringLiteral("not installed"), QStringLiteral("missing glyph"), QStringLiteral("foreground colour"), QStringLiteral("(machine)")};
    QHash<QString, QString> windowSaid;
    int withNotes = 0;
    for (const QString &name : names) {
        const int page = pageNamed(doc, name);
        const QList<OpView> ops = page >= 0 ? doc->pageOps(page) : QList<OpView>();
        if (ops.isEmpty()) {
            check(QStringLiteral("%1: the texture stands on a page of its own").arg(name), false);
            continue;
        }
        w->canvas()->setPage(page);
        QCoreApplication::processEvents();
        // the operator that carries the texture's name: the Text at the end of its stack
        quint32 id = ops.constLast().id;
        for (const OpView &o : ops) {
            if (o.name == name) {
                id = o.id;
            }
        }
        const bool shown = clickOp(w, id) && waitFor([&] { return w->canvas()->selected() == id; }, 3000) && previewSettled(w, [&] { return pv->shownOperator() == id; }) && pv->refusal().isEmpty();
        const QString text = facts ? facts->text() : QString();
        // the notes are the lines after the sentence that leads them in; the facts above them are the picture's size and time
        const int lead = int(text.lastIndexOf(QLatin1Char('\n'), text.indexOf(QStringLiteral(": "), text.indexOf(QLatin1Char('\n')))));
        Q_UNUSED(lead)
        QString foreign;
        for (const QString &word : englishWords) {
            if (text.contains(word)) {
                foreign += word + QStringLiteral("; ");
            }
        }
        check(QStringLiteral("%1: shown by a real click and drawn; the window says something beside its picture%2").arg(name, english ? QString() : QStringLiteral(", and none of it is left in English")),
              shown && text.count(QLatin1Char('\n')) >= 1 && (english || foreign.isEmpty()), shown ? (foreign.isEmpty() ? text.section(QLatin1Char('\n'), 1) : QStringLiteral("left in English: ") + foreign) : pv->refusal());
        out << "said: " << name << ": " << text.section(QLatin1Char('\n'), 1).replace(QLatin1Char('\n'), QStringLiteral(" / ")) << "\n";
        windowSaid.insert(name, text);
        withNotes += shown;
        if (name == names.constFirst() || name == QLatin1String("colr1")) {
            check(QStringLiteral("picture: %1 with its notes, in this language").arg(name), capture(QStringLiteral("d-%1").arg(name)));
        }
    }
    check(QStringLiteral("every texture was drawn and said something"), withNotes == names.size(), QString::number(withNotes));

    // a partner draws the same textures: its answers carry the notes as the window says them
    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    args << w->partners()->socketPath() << scenario;
    partnerProcess.start(command.constFirst(), args);
    check(QStringLiteral("the partner starts, draws the textures and ends"), partnerProcess.waitForStarted(10000) && waitFor([&] { return partnerProcess.state() == QProcess::NotRunning; }, 300000) && partnerProcess.exitCode() == 0);
    const QJsonObject rec = QJsonDocument::fromJson(partnerProcess.readAllStandardOutput().trimmed()).object();
    const QJsonObject told = rec.value(QStringLiteral("notes")).toObject();
    int same = 0;
    QString differs;
    for (const QString &name : names) {
        const QString t = told.value(name).toString();
        if (!t.isEmpty() && windowSaid.value(name).contains(t)) {
            ++same;
        } else {
            differs += name + QStringLiteral(": ") + t.left(120) + QStringLiteral("; ");
        }
    }
    check(QStringLiteral("the partner was told, for each of the %1 textures, the very sentences the window shows the person, in the person's language").arg(names.size()), same == names.size(), differs);
    out << "said: to the partner, " << names.constFirst() << ": " << told.value(names.constFirst()).toString().replace(QLatin1Char('\n'), QStringLiteral(" / ")) << "\n";
    check(QStringLiteral("the partner made no change: the journal is empty"), doc->journal().isEmpty());

    // no language in the project: written again after all that was said, it holds none of the sentences, and it is
    // the same file whatever the window's language (the runs in the ten languages print the same checksum below)
    const QString saved = outDir + QStringLiteral("/notes-saved.k");
    const bool wrote = w->writeTo(QUrl::fromLocalFile(saved));
    const QByteArray again = fileBytes(saved);
    int fragments = 0;
    QString found;
    for (const QString &name : names) {
        for (const QString &line : windowSaid.value(name).section(QLatin1Char('\n'), 1).split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
            // what the sentence says after the font's own name
            const QString part = line.contains(QStringLiteral(": ")) ? line.section(QStringLiteral(": "), -1) : line;
            if (part.size() < 6) { // a sentence in Chinese, Japanese or Korean is a few characters
                continue;
            }
            ++fragments;
            if (again.contains(part.toUtf8())) {
                found += part.left(60) + QStringLiteral("; ");
            }
        }
    }
    check(QStringLiteral("the project is written again after all that was said: none of the %1 sentences the window showed is in the file").arg(fragments), wrote && !again.isEmpty() && fragments >= names.size() && found.isEmpty(),
          found.isEmpty() ? QStringLiteral("%1 bytes").arg(again.size()) : found);
    out << "saved: sha256 " << QString::fromLatin1(QCryptographicHash::hash(again, QCryptographicHash::Sha256).toHex()) << "\n";
    return 0;
}
