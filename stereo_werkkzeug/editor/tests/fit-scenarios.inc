// The Fit tool's proofs and the corrections of milestone 7. Included by editor-proof.cpp, inside its namespace,
// after stereo-scenarios.inc.
// The fitter itself is named by the environment: SWZ_FAKE_FITTER is tests/fake-fitter.sh, a stand-in that speaks as
// the fitter does and answers with the reference scripts (the tool's own behaviour is what these scenarios prove);
// SWZ_REAL_FITTER is the fitter built by fitter/pixels/build.sh, for the scenarios that fit real pictures.

void raiseDock(QDockWidget *dock)
{
    dock->show();
    dock->raise();
    QTest::qWait(250);
}

/// How many processes run whose command line holds `word` (the stand-in fitter, the fitter).
int processesNamed(const QString &word)
{
    int n = 0;
    const QStringList entries = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &pid : entries) {
        bool number = false;
        pid.toInt(&number);
        if (!number) {
            continue;
        }
        QFile f(QStringLiteral("/proc/") + pid + QStringLiteral("/cmdline"));
        if (f.open(QIODevice::ReadOnly) && QString::fromLocal8Bit(f.readAll().replace('\0', ' ')).contains(word)) {
            ++n;
        }
    }
    return n;
}

/// The window's heartbeat: the longest time between two turns of its event loop while `during` holds.
struct Heart {
    QElapsedTimer clock;
    QTimer timer;
    qint64 last = 0, longest = 0, beats = 0, during = 0;
    explicit Heart(const std::function<bool()> &counts)
    {
        clock.start();
        QObject::connect(&timer, &QTimer::timeout, [this, counts] {
            const qint64 now = clock.elapsed(), gap = now - last;
            last = now;
            if (counts()) {
                ++beats;
                during += gap;
                longest = qMax(longest, gap);
            }
        });
        timer.start(2);
    }
};

int pageNamed(Document *doc, const QString &name)
{
    for (int p = 0; p < doc->pageCount(); ++p) {
        if (doc->pageName(p) == name) {
            return p;
        }
    }
    return -1;
}

// The fitter as a tool, with the stand-in fitter: choose, start, progress, each step, stop, the comparison.
int fitTool(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    qputenv("SWZ_FITTER", qgetenv("SWZ_FAKE_FITTER"));
    check(QStringLiteral("a new project"), w->newProject() && doc->pageCount() == 1 && doc->journal().isEmpty());
    const QString emptySum = docSum(doc);
    raiseDock(w->fitDock());
    check(QStringLiteral("the Fit tool is a dock of the window, and the Edit menu and the View menu name it"), w->fitDock()->isVisible() && w->actionCollection()->action(QStringLiteral("tools_fit")) && w->actionCollection()->action(QStringLiteral("view_fit")));
    check(QStringLiteral("nothing is chosen: Fit the Picture and Stop cannot be pressed, and the tool says to choose a picture"), !fit->startButton()->isEnabled() && !fit->stopButton()->isEnabled() && fit->chooseButton()->isEnabled()
              && fit->findChild<QLabel *>(QStringLiteral("fitPicture"))->text().contains(QStringLiteral("No picture is chosen")));
    check(QStringLiteral("a project that is not stereo offers no fit of a stereo photograph"), !fit->photographButton()->isVisible());
    QString said;
    check(QStringLiteral("a picture smaller than 64 pixels is refused with the reason"), !fit->choosePicture(fx + QStringLiteral("/tiny.png"), &said) && said.contains(QStringLiteral("64 pixels")), said);
    check(QStringLiteral("a file that is no picture is refused with the reason"), !fit->choosePicture(fx + QStringLiteral("/no-such-file.png"), &said) && said.contains(QStringLiteral("could not be read")), said);
    check(QStringLiteral("a picture that is not square: the tool says which square the fitter reads, and at what size"),
          fit->choosePicture(fx + QStringLiteral("/wide.png"), &said) && fit->findChild<QLabel *>(QStringLiteral("fitPicture"))->text().contains(QStringLiteral("300 × 200")) && fit->findChild<QLabel *>(QStringLiteral("fitPicture"))->text().contains(QStringLiteral("largest square, 200"))
              && fit->findChild<QLabel *>(QStringLiteral("fitPicture"))->text().contains(QStringLiteral("read at 128")) && fit->pictureView()->image().size() == QSize(128, 128),
          fit->findChild<QLabel *>(QStringLiteral("fitPicture"))->text());
    const QString wall = fx + QStringLiteral("/wall.png");
    const QString wallSum = sha256(fileBytes(wall));
    check(QStringLiteral("the wall picture is chosen: 256 by 256, read as it is; the comparison shows it"), fit->choosePicture(wall, &said) && fit->pictureView()->image().size() == QSize(256, 256) && fit->procedureView()->image().isNull()
              && fit->startButton()->isEnabled(), said);
    check(QStringLiteral("picture: the Fit tool with a picture chosen"), capture(QStringLiteral("t01-chosen")));

    // the fit, started by a click; it runs for three seconds outside the window's thread
    qputenv("FAKE_FITTER_SECONDS", "3");
    Heart heart([&] { return fit->busy(); });
    check(QStringLiteral("Fit the Picture, by a click: the fit runs"), clickWidget(fit->startButton()) && waitFor([&] { return fit->busy(); }, 5000));
    check(QStringLiteral("while it runs: Stop can be pressed, Fit and Choose cannot, a bar shows that it works"), fit->stopButton()->isEnabled() && !fit->startButton()->isEnabled() && !fit->chooseButton()->isEnabled()
              && fit->findChild<QProgressBar *>(QStringLiteral("fitBar"))->isVisible());
    check(QStringLiteral("the fitter's notes arrive while it still runs, and the tool says how long it has been reading"),
          waitFor([&] { return fit->noteCount() >= 2 && fit->busy(); }, 8000) && fit->stateLabel()->text().contains(QStringLiteral("reads the picture")), fit->stateLabel()->text() + QString::number(fit->noteCount()));
    check(QStringLiteral("nothing is placed while it runs"), docSum(doc) == emptySum && doc->journal().isEmpty());
    check(QStringLiteral("What the Fitter Reads, by a click: its notes are shown as it wrote them"), clickWidget(fit->findChild<QToolButton *>(QStringLiteral("fitShowNotes"))) && waitFor([&] { return fit->notes()->isVisible(); }, 3000)
              && fit->notes()->toPlainText().contains(QStringLiteral("the picture: 256 by 256")), fit->notes()->toPlainText().left(200));
    check(QStringLiteral("picture: the fit under way"), capture(QStringLiteral("t02-running")));
    check(QStringLiteral("the fit ends and its procedure is placed"), waitFor([&] { return !fit->busy() && fit->placedFirst() != 0; }, 30000), fit->stateLabel()->text());
    heart.timer.stop();
    const QString name = fit->lastName();
    const int page = pageNamed(doc, name);
    check(QStringLiteral("the procedure is named after the picture and stands on a page of that name: 16 operators"), name == QLatin1String("wall") && page == 1 && doc->pageOps(page).size() == 16, QStringLiteral("%1, page %2").arg(name).arg(page));
    const QList<StepView> journal = doc->journal();
    check(QStringLiteral("each step the fitter kept is one step in the journal under the person's name"), journal.size() == 2 && !journal[0].partner && journal[0].label.contains(QStringLiteral("step 1 of 2")) && journal[1].label.contains(QStringLiteral("step 2 of 2"))
              && journal[1].label.contains(name), journal.isEmpty() ? QString() : journal.constLast().label);
    check(QStringLiteral("the tool lists the two steps with their sizes and the fitter's own words"), fit->stepList()->count() == 2 && fit->stepList()->item(0)->text().contains(QStringLiteral("4 operators, 212 bytes"))
              && fit->stepList()->item(1)->text().contains(QStringLiteral("10 operators, 542 bytes")) && fit->stepList()->item(1)->text().contains(QStringLiteral("pits")), fit->stepList()->item(1) ? fit->stepList()->item(1)->text() : QString());
    const OpView root = opOf(doc, fit->placedFirst());
    check(QStringLiteral("the window went to the placed procedure: its page is shown and its picture's operator selected, a Shade named after the picture"),
          w->canvas()->page() == page && w->canvas()->selected() == root.id && root.className == QLatin1String("Shade") && root.name == name, root.className + QLatin1Char(' ') + root.name);
    bool allDrawn = true;
    for (const OpView &op : doc->pageOps(page)) {
        allDrawn = allDrawn && op.why == 0;
    }
    check(QStringLiteral("werkkzeug3's rules draw every placed operator"), allDrawn);
    out << "the window while the stand-in fit ran: " << heart.beats << " turns of its event loop in " << heart.during << " ms, the longest standstill " << heart.longest << " ms\n";
    check(QStringLiteral("while the fit ran the window never stood still for a quarter of a second"), heart.longest < 250 && heart.during > 2500, QStringLiteral("%1 ms in %2 ms").arg(heart.longest).arg(heart.during));

    // the comparison: the picture beside the procedure, whole and pixel for pixel
    check(QStringLiteral("the comparison draws the procedure at the picture's size, 256 by 256, beside the picture"),
          waitFor([&] { return !fit->comparing() && !fit->procedureView()->image().isNull(); }, 20000) && fit->procedureView()->image().size() == QSize(256, 256) && fit->pictureView()->image().size() == QSize(256, 256),
          fit->findChild<QLabel *>(QStringLiteral("fitCompareSaid"))->text());
    check(QStringLiteral("the preview draws the same procedure at 512 by 512 (a procedure of modern operators has no size of its own)"), previewSettled(w, [&] { return !w->preview()->checksum().isEmpty(); }) && w->preview()->image().size() == QSize(512, 512));
    check(QStringLiteral("whole: both pictures fitted to their room"), fit->wholeButton()->isChecked() && fit->pictureView()->fit() && fit->procedureView()->fit());
    check(QStringLiteral("1:1, by a click: both pixel for pixel"), clickWidget(fit->actualButton()) && waitFor([&] { return !fit->pictureView()->fit() && qFuzzyCompare(fit->pictureView()->zoom(), 1.0) && qFuzzyCompare(fit->procedureView()->zoom(), 1.0); }, 3000));
    fit->pictureView()->verticalScrollBar()->setValue(fit->pictureView()->verticalScrollBar()->maximum() / 2);
    fit->pictureView()->horizontalScrollBar()->setValue(fit->pictureView()->horizontalScrollBar()->maximum() / 2);
    check(QStringLiteral("pixel for pixel the two show the same place: scrolling the picture scrolls the procedure"),
          fit->pictureView()->verticalScrollBar()->maximum() > 0 && fit->procedureView()->verticalScrollBar()->value() == fit->pictureView()->verticalScrollBar()->value()
              && fit->procedureView()->horizontalScrollBar()->value() == fit->pictureView()->horizontalScrollBar()->value(),
          QStringLiteral("%1 of %2").arg(fit->pictureView()->verticalScrollBar()->value()).arg(fit->pictureView()->verticalScrollBar()->maximum()));
    check(QStringLiteral("picture: the picture beside the procedure, pixel for pixel"), capture(QStringLiteral("t03-compare-1to1")));
    check(QStringLiteral("Whole, by a click: fitted again"), clickWidget(fit->wholeButton()) && waitFor([&] { return fit->pictureView()->fit() && fit->procedureView()->fit(); }, 3000));
    check(QStringLiteral("picture: the picture beside the procedure, whole"), capture(QStringLiteral("t04-compare-whole")));

    // the person changes a fitted operator like any other; the comparison follows
    const QString sumBefore = fit->procedureChecksum();
    const quint32 strong = 0x3f800000u;
    check(QStringLiteral("the person changes the fitted Shade's strength: one more step, and the comparison's procedure is another picture"),
          doc->change(QStringLiteral("stronger light"), [&](swz_doc *d) { return swz_set_words(d, root.id, 5, &strong, 1) == 0; }) && doc->journal().size() == 3
              && waitFor([&] { return !fit->comparing() && !fit->procedureChecksum().isEmpty() && fit->procedureChecksum() != sumBefore; }, 20000));
    // undo walks back through the fitter's steps
    check(QStringLiteral("Undo, twice: the simpler procedure of the fitter's first step stands on the page, 6 operators"), doc->undo() && doc->undo() && doc->pageOps(page).size() == 6 && pageNamed(doc, name) == page);
    check(QStringLiteral("Undo once more: the page is gone and the project is the empty project's bytes"), doc->undo() && pageNamed(doc, name) < 0 && docSum(doc) == emptySum);
    check(QStringLiteral("Redo, twice: the whole procedure again"), doc->redo() && doc->redo() && doc->pageOps(page).size() == 16);
    check(QStringLiteral("the picture's file was only read"), sha256(fileBytes(wall)) == wallSum);

    // a second fit of the same picture gets a name of its own
    qputenv("FAKE_FITTER_SECONDS", "0");
    check(QStringLiteral("the same picture fitted again: a second page with a name of its own, the first untouched"),
          clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->lastName() == QLatin1String("wall2") && fit->placedFirst() != 0; }, 30000) && pageNamed(doc, QStringLiteral("wall2")) == 2 && doc->pageOps(1).size() == 16,
          fit->lastName());

    // stopped in the middle: nothing is placed, and the fitter's process is gone
    qputenv("FAKE_FITTER_SECONDS", "30");
    const QString beforeStop = docSum(doc);
    const int stepsBefore = int(doc->journal().size());
    check(QStringLiteral("a fit of thirty seconds is started"), clickWidget(fit->startButton()) && waitFor([&] { return fit->busy() && fit->noteCount() >= 2; }, 10000) && processesNamed(QStringLiteral("fake-fitter.sh")) >= 1);
    check(QStringLiteral("Stop, by a click: the fit ends at once, and the tool says that nothing was placed"), clickWidget(fit->stopButton()) && waitFor([&] { return !fit->busy(); }, 3000) && fit->stateLabel()->text().contains(QStringLiteral("stopped")),
          fit->stateLabel()->text());
    check(QStringLiteral("nothing was placed, and the fitter's process is gone"), docSum(doc) == beforeStop && doc->journal().size() == stepsBefore && waitFor([&] { return processesNamed(QStringLiteral("fake-fitter.sh")) == 0; }, 5000),
          QString::number(processesNamed(QStringLiteral("fake-fitter.sh"))));
    check(QStringLiteral("picture: the fit stopped"), capture(QStringLiteral("t05-stopped")));

    // what the fitter refuses is said with its own sentence, and nothing is placed
    qputenv("FAKE_FITTER_SECONDS", "0");
    qputenv("FAKE_FITTER_MODE", "refuse");
    check(QStringLiteral("a picture the fitter refuses: its own sentence is said in the tool and in the window, and nothing is placed"),
          clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->stateLabel()->text().contains(QStringLiteral("must be square")); }, 15000) && docSum(doc) == beforeStop
              && w->messageWidget()->isVisible() && w->messageWidget()->text().contains(QStringLiteral("must be square")),
          fit->stateLabel()->text());
    out << "said: " << fit->stateLabel()->text() << "\n";
    qputenv("FAKE_FITTER_MODE", "crash");
    check(QStringLiteral("a fitter that crashes: said, nothing placed, the window unharmed"), clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->stateLabel()->text().contains(QStringLiteral("fault")); }, 15000) && docSum(doc) == beforeStop,
          fit->stateLabel()->text());
    qputenv("FAKE_FITTER_MODE", "ok");
    qputenv("SWZ_FITTER", "/no/such/fitter");
    check(QStringLiteral("no fitter installed: said with what is missing, nothing placed"), clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->stateLabel()->text().contains(QStringLiteral("is not there")); }, 15000) && docSum(doc) == beforeStop,
          fit->stateLabel()->text());
    out << "said: " << fit->stateLabel()->text() << "\n";
    qputenv("SWZ_FITTER", qgetenv("SWZ_FAKE_FITTER"));

    // a fitter that answers with several procedures for one picture: the window places each on a page of its own,
    // with no change to the window (a stand-in for swz-fit speaks its lines with four procedures, one per quarter)
    {
        const QByteArray four = qgetenv("SWZ_FAKE_FITTER").replace("fake-fitter.sh", "fake-fit-four.sh");
        qputenv("SWZ_FIT", four);
        const int pagesBefore = doc->pageCount(), journalBefore = int(doc->journal().size());
        check(QStringLiteral("four procedures for one picture: the fit is started by the same click"), clickWidget(fit->startButton()) && waitFor([&] { return !fit->busy() && fit->placedPages().size() == 4; }, 30000), fit->stateLabel()->text());
        const QStringList pages = fit->placedPages();
        bool all = pages.size() == 4;
        for (int k = 0; k < pages.size(); ++k) {
            const int at = pageNamed(doc, pages.at(k));
            all = all && pages.at(k) == fit->lastName() + QLatin1Char('.') + QString::number(k + 1) && at >= 0 && doc->pageOps(at).size() == 16;
        }
        check(QStringLiteral("each of the four stands on a page of its own, NAME.1 to NAME.4, 16 operators each, two journalled steps each"),
              all && doc->pageCount() == pagesBefore + 4 && doc->journal().size() == journalBefore + 8 && fit->stepList()->count() == 8, pages.join(QLatin1Char(' ')));
        qunsetenv("SWZ_FIT");
    }

    // another project opened while a fit runs: its procedure is not put into the other project
    {
        qputenv("FAKE_FITTER_SECONDS", "2");
        const QString kept = outDir + QStringLiteral("/kept.k");
        check(QStringLiteral("the project is saved, and a fit of two seconds is started"), w->writeTo(QUrl::fromLocalFile(kept)) && clickWidget(fit->startButton()) && waitFor([&] { return fit->busy(); }, 5000));
        check(QStringLiteral("a new project is started while the fitter runs; when the fit ends nothing is placed in it, and that is said"),
              w->newProject() && waitFor([&] { return !fit->busy(); }, 30000) && doc->pageCount() == 1 && doc->journal().isEmpty() && fit->stateLabel()->text().contains(QStringLiteral("Another project was opened")) && fit->placedFirst() == 0,
              fit->stateLabel()->text());
        check(QStringLiteral("the saved project is opened again"), w->openUrl(QUrl::fromLocalFile(kept)) && pageNamed(doc, QStringLiteral("wall")) == 1);
        qputenv("FAKE_FITTER_SECONDS", "0");
    }

    // saved and opened again: the fitted operators are the project's
    const QString saved = outDir + QStringLiteral("/fitted.k");
    check(QStringLiteral("saved and opened again: the pages, the operators and the picture are the same"), w->writeTo(QUrl::fromLocalFile(saved)) && w->openUrl(QUrl::fromLocalFile(saved)) && pageNamed(doc, QStringLiteral("wall")) == 1
              && doc->pageOps(1).size() == 16 && wz({QStringLiteral("roundtrip"), saved}).contains(QStringLiteral("IDENTICAL")));
    return 0;
}

// A stereo photograph fitted the plain way: one fit for each eye, the two results named as the project's left and
// right procedures. With the stand-in fitter (the tool's behaviour); the real fitter's pairs are fitDaniel's.
int fitPhoto(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    Preview *pv = w->preview();
    StereoPanel *panel = w->stereoPanel();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    qputenv("SWZ_FITTER", qgetenv("SWZ_FAKE_FITTER"));
    qputenv("FAKE_FITTER_SECONDS", "1");
    check(QStringLiteral("a new project"), w->newProject());
    // a plain cross-eyed JPEG, as stereo photographs are often shared: nothing in the file says stereo
    const QString cross = fx + QStringLiteral("/texture-cross.jpg");
    const QString crossSum = sha256(fileBytes(cross));
    check(QStringLiteral("a plain side by side JPEG is named as the photograph: the file says nothing, so it is read by its shape, the left half as the left eye"),
          panel->choosePhotograph(cross) && doc->stereo().kind == SWZ_STEREO_PHOTOGRAPH && panel->photographSaid().contains(QStringLiteral("by its shape")) && panel->photographLeft().size() == QSize(256, 256), panel->photographSaid());
    const QImage halfLeft = panel->photographLeft();
    raiseDock(w->fitDock());
    check(QStringLiteral("the Fit tool offers the stereo photograph"), fit->photographButton()->isVisible() && fit->photographButton()->isEnabled());
    PhotoCorrection c;
    c.swap = true; // cross-eyed: the right eye's picture stands on the left
    panel->setCorrection(c);
    check(QStringLiteral("Swap left and right eyes, kept for this file: the left eye is now the file's right half; two eyes of 256 by 256; the file untouched"), panel->photographLeft().size() == QSize(256, 256) && panel->photographRight() == halfLeft
              && panel->photographLeft() != panel->photographRight() && Photograph::stored(cross).swap && sha256(fileBytes(cross)) == crossSum, panel->photographSaid());
    const int stepsBefore = int(doc->journal().size());
    Heart heart([&] { return fit->busy(); });
    check(QStringLiteral("Fit the Stereo Photograph, by a click"), fit->photographButton()->isEnabled() && clickWidget(fit->photographButton()) && waitFor([&] { return fit->busy(); }, 5000));
    check(QStringLiteral("the tool says which eye the fitter reads: the left eye's picture first"), waitFor([&] { return fit->stateLabel()->text().contains(QStringLiteral("left eye")); }, 5000), fit->stateLabel()->text());
    check(QStringLiteral("then the right eye's"), waitFor([&] { return fit->stateLabel()->text().contains(QStringLiteral("right eye")); }, 15000), fit->stateLabel()->text());
    check(QStringLiteral("both fits end and both procedures are placed"), waitFor([&] { return !fit->busy() && fit->placedFirst() != 0 && fit->placedSecond() != 0; }, 30000), fit->stateLabel()->text());
    heart.timer.stop();
    const QString name = fit->lastName();
    const int left = pageNamed(doc, name + QStringLiteral(".L")), right = pageNamed(doc, name + QStringLiteral(".R"));
    check(QStringLiteral("a page for each eye, named after the photograph: NAME.L and NAME.R, 16 operators each"), left >= 0 && right >= 0 && doc->pageOps(left).size() == 16 && doc->pageOps(right).size() == 16, name);
    const StereoView st = doc->stereo();
    check(QStringLiteral("the two results are the project's left and right procedures; the photograph is still its source"),
          st.kind == SWZ_STEREO_PHOTOGRAPH && st.first == fit->placedFirst() && st.second == fit->placedSecond() && opOf(doc, st.first).page == quint32(left) && opOf(doc, st.second).page == quint32(right) && st.source == cross);
    const QList<StepView> journal = doc->journal();
    check(QStringLiteral("the journal: two steps for each eye's fit and one that names the two eyes' procedures, all the person's"),
          journal.size() == stepsBefore + 5 && journal.constLast().label.contains(QStringLiteral("two eyes")) && journal[stepsBefore].label.contains(name + QStringLiteral(".L")) && journal[stepsBefore + 2].label.contains(name + QStringLiteral(".R")),
          journal.constLast().label);
    check(QStringLiteral("the tool lists each eye's steps"), fit->stepList()->count() == 4 && fit->stepList()->item(0)->text().startsWith(QStringLiteral("Left eye")) && fit->stepList()->item(3)->text().startsWith(QStringLiteral("Right eye")));
    out << "the window while the two stand-in fits ran: longest standstill " << heart.longest << " ms in " << heart.during << " ms\n";
    check(QStringLiteral("the window never stood still for a quarter of a second"), heart.longest < 250 && heart.during > 1500, QString::number(heart.longest));
    // the comparison has both eyes
    check(QStringLiteral("the comparison offers the left and the right eye; the right eye's picture is the photograph's right eye"),
          fit->eyeBox()->isVisible() && fit->eyeBox()->count() == 2 && fit->pictureView()->image() == panel->photographLeft().convertToFormat(QImage::Format_RGB888)
              && (fit->eyeBox()->setCurrentIndex(1), true) && fit->pictureView()->image() == panel->photographRight().convertToFormat(QImage::Format_RGB888)
              && waitFor([&] { return !fit->comparing() && !fit->procedureView()->image().isNull(); }, 20000));
    // a stereo project opens in 3D: the preview shows the two procedures' eyes without a click on the 3D menu
    raiseDock(w->previewDock());
    check(QStringLiteral("the project is stereo, so the preview shows its picture in 3D: Show in 3D was never clicked"), w->show3DAction()->isChecked() && clickOp(w, doc->stereo().first) && stereoSettled(w, true), pv->stereoSaid());
    check(QStringLiteral("draw: the two eyes are the two fitted procedures' pictures, each 512 by 512"), pv->leftEye().size() == QSize(512, 512) && pv->rightEye().size() == QSize(512, 512));
    check(QStringLiteral("picture: the two eyes' procedures placed"), capture(QStringLiteral("u01-photograph-fitted")));
    // undo takes the naming back first, then the fits step by step
    check(QStringLiteral("Undo: the two eyes are not named any more, the pages stay"), doc->undo() && doc->stereo().first == 0 && pageNamed(doc, name + QStringLiteral(".R")) == right);
    check(QStringLiteral("Redo: named again"), doc->redo() && doc->stereo().first == st.first);
    check(QStringLiteral("the photograph's file was only read"), sha256(fileBytes(cross)) == crossSum);
    return 0;
}

// A partner starts the fitter through fit_picture: on the picture the person chose, in the person's way of working.
int fitPartner(MainWindow *w, const QString &, const QString &scenario, const QStringList &command)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    const bool suggest = scenario == QLatin1String("fit-partner-suggest");
    qputenv("SWZ_FITTER", qgetenv("SWZ_FAKE_FITTER"));
    qputenv("FAKE_FITTER_SECONDS", "2");
    check(QStringLiteral("a new project, and the person's way for partners is kept: %1").arg(suggest ? QStringLiteral("suggest only") : QStringLiteral("apply and show")),
          w->newProject() && w->partners()->mode() == quint32(suggest ? SWZ_MODE_SUGGEST_ONLY : SWZ_MODE_APPLY_AND_SHOW));
    const QString emptySum = docSum(doc);
    raiseDock(w->fitDock());
    Heart heart([&] { return w->partners()->fitsUnderWay() > 0; });
    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    args << w->partners()->socketPath() << scenario;
    partnerProcess.start(command.constFirst(), args);
    check(QStringLiteral("the partner starts"), partnerProcess.waitForStarted(10000));
    // the person has chosen no picture yet: the partner's call is refused; nothing runs
    check(QStringLiteral("the partner's first call is refused while the person has chosen no picture: no fit runs and nothing is changed"),
          waitFor([&] { return QFile::exists(w->partners()->socketPath() + QStringLiteral(".first-refusal")); }, 60000) && !fit->busy() && docSum(doc) == emptySum && w->partners()->fitsUnderWay() == 0,
          QString::fromUtf8(fileBytes(w->partners()->socketPath() + QStringLiteral(".first-refusal"))));
    QString said;
    check(QStringLiteral("the person chooses the wall picture"), fit->choosePicture(fx + QStringLiteral("/wall.png"), &said), said);
    check(QStringLiteral("the partner's next call starts the fit: the Fit tool shows it running, and the window says who started it"),
          waitFor([&] { return fit->busy() && w->partners()->fitsUnderWay() == 1; }, 15000) && w->messageWidget()->text().contains(QStringLiteral("sdk-partner")) && fit->stopButton()->isEnabled(), w->messageWidget()->text());
    check(QStringLiteral("picture: a partner's fit under way"), capture(QStringLiteral("q01-partner-fit-running")));
    check(QStringLiteral("the fit ends"), waitFor([&] { return !fit->busy(); }, 30000));
    if (suggest) {
        check(QStringLiteral("suggest only: the procedure waits as a suggestion; the project is unchanged"), waitFor([&] { return doc->suggestionWaits(); }, 10000) && docSum(doc) == emptySum && pageNamed(doc, QStringLiteral("wall")) < 0);
        QPushButton *take = w->partners()->panel()->findChild<QPushButton *>(QStringLiteral("partnersTake"));
        check(QStringLiteral("Take in the AI Partners panel, by a click: the procedure is the project's"), take && clickWidget(take) && waitFor([&] { return !doc->suggestionWaits() && pageNamed(doc, QStringLiteral("wall")) == 1; }, 10000));
    }
    check(QStringLiteral("the partner ends"), waitFor([&] { return partnerProcess.state() == QProcess::NotRunning; }, 120000));
    heart.timer.stop();
    const QByteArray answer = partnerProcess.readAllStandardOutput();
    QFile record(outDir + QLatin1Char('/') + scenario + QStringLiteral(".partner.json"));
    if (record.open(QIODevice::WriteOnly)) {
        record.write(answer);
        record.close();
    }
    const QJsonObject told = QJsonDocument::fromJson(answer).object();
    check(QStringLiteral("the partner's own record ends well"), partnerProcess.exitCode() == 0 && told.value(QLatin1String("failed")).toInt(-1) == 0, QString::fromUtf8(answer.left(600)));
    out << "the partner was refused " << told.value(QLatin1String("refusals")).toInt() << " times before the person chose; the refusal: " << told.value(QLatin1String("refusal")).toString() << "\n";
    const QList<StepView> journal = doc->journal();
    check(QStringLiteral("the fit is one step in the journal under the partner's name, and the page holds the procedure's 16 operators"),
          !journal.isEmpty() && doc->appliedSteps() == 1 && journal[0].partner && journal[0].author == QLatin1String("sdk-partner") && journal[0].label.contains(QStringLiteral("fit wall")) && journal[0].applied
              && pageNamed(doc, QStringLiteral("wall")) == 1 && doc->pageOps(1).size() == 16,
          journal.isEmpty() ? QString() : QStringLiteral("%1 steps, %2 applied: %3").arg(journal.size()).arg(doc->appliedSteps()).arg(journal[0].label));
    out << "the window while the partner's fit ran: longest standstill " << heart.longest << " ms in " << heart.during << " ms; held by the tool's two halves " << w->partners()->longestHeldByDrawingMs() << " ms\n";
    check(QStringLiteral("from the partner's call to its answer the window never stood still for a quarter of a second"), heart.longest < 250 && heart.during > 1500 && w->partners()->longestHeldByDrawingMs() < 250,
          QStringLiteral("%1 ms; halves %2 ms").arg(heart.longest).arg(w->partners()->longestHeldByDrawingMs()));
    check(QStringLiteral("only the person undoes: Undo takes the partner's fit back whole"), doc->undo() && docSum(doc) == emptySum);
    check(QStringLiteral("picture: after the partner's fit"), doc->redo() && capture(QStringLiteral("q02-partner-fit-placed")));
    return 0;
}

// A partner's draw_stereo no longer runs in the window's thread: the two eyes are drawn by the drawing process.
int stereoPartner(MainWindow *w, const QString &, const QStringList &command)
{
    Document *doc = w->document();
    check(QStringLiteral("the brick wall example opens: a stereo project (a picture and its relief)"), w->newFromExample(QStringLiteral("brick-wall")) && doc->stereo().kind == SWZ_STEREO_RELIEF);
    // the core's own drawing of the two eyes, in this thread, as the reference
    swz_limits_t lim{256, 30.0, 0, 0, 0};
    swz_pair_t pair{};
    QElapsedTimer direct;
    direct.start();
    const bool drawn = swz_draw_stereo(doc->handle(), 0, &lim, &pair) == 0;
    const qint64 directMs = direct.elapsed();
    QString want;
    if (drawn) {
        want = sha256(QByteArray(reinterpret_cast<const char *>(pair.pair.rgba), qsizetype(pair.pair.width) * pair.pair.height * 4));
        swz_free(pair.pair.rgba);
    }
    check(QStringLiteral("the core draws the example's two eyes"), drawn && !want.isEmpty());
    Heart heart([&] { return w->partners()->drawingsUnderWay() > 0; });
    QProcess partnerProcess;
    partnerProcess.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QStringList args = command.mid(1);
    args << w->partners()->socketPath() << QStringLiteral("stereo-partner");
    partnerProcess.start(command.constFirst(), args);
    check(QStringLiteral("the partner starts and ends"), partnerProcess.waitForStarted(10000) && waitFor([&] { return partnerProcess.state() == QProcess::NotRunning; }, 180000));
    heart.timer.stop();
    const QByteArray answer = partnerProcess.readAllStandardOutput();
    QFile record(outDir + QStringLiteral("/stereo-partner.partner.json"));
    if (record.open(QIODevice::WriteOnly)) {
        record.write(answer);
        record.close();
    }
    const QJsonObject told = QJsonDocument::fromJson(answer).object();
    const QJsonArray pairs = told.value(QLatin1String("pairs")).toArray();
    int same = 0;
    for (const QJsonValue &v : pairs) {
        same += v.toObject().value(QLatin1String("sha256")).toString() == want && v.toObject().value(QLatin1String("eye_width")).toInt() == int(pair.eye_width);
    }
    check(QStringLiteral("the partner's own record ends well"), partnerProcess.exitCode() == 0 && told.value(QLatin1String("failed")).toInt(-1) == 0, QString::fromUtf8(answer.left(500)));
    check(QStringLiteral("every pair the partner was given is the pair the core draws: the same checksum, eye width and parallax"), pairs.size() >= 5 && same == pairs.size(), QStringLiteral("%1 of %2").arg(same).arg(pairs.size()));
    out << "draw_stereo, " << pairs.size() << " calls: drawn in the window's thread one drawing takes " << directMs << " ms; the window's longest standstill while a partner's pair was drawn " << heart.longest << " ms (in " << heart.during
        << " ms of drawing); held by the tool's two halves " << w->partners()->longestHeldByDrawingMs() << " ms\n";
    check(QStringLiteral("while a partner's two eyes were drawn the window never stood still for a quarter of a second"), heart.longest < 250 && heart.during > 0 && w->partners()->longestHeldByDrawingMs() < 250,
          QStringLiteral("%1 ms; halves %2 ms").arg(heart.longest).arg(w->partners()->longestHeldByDrawingMs()));
    return 0;
}

/// The rectangle that holds every pixel in which the screen's two eyes differ.
QRect differingBox(const Eyes &e)
{
    int x0 = e.left.width(), y0 = e.left.height(), x1 = -1, y1 = -1;
    for (int y = 0; y < e.left.height(); ++y) {
        const QRgb *a = reinterpret_cast<const QRgb *>(e.left.constScanLine(y)), *b = reinterpret_cast<const QRgb *>(e.right.constScanLine(y));
        for (int x = 0; x < e.left.width(); ++x) {
            if (a[x] != b[x]) {
                x0 = qMin(x0, x);
                x1 = qMax(x1, x);
                y0 = qMin(y0, y);
                y1 = qMax(y1, y);
            }
        }
    }
    return x1 < 0 ? QRect() : QRect(QPoint(x0, y0), QPoint(x1, y1));
}

// Milestone 6's corrections: 3D from the start for a stereo project and the opt-out kept; no limit on the depth;
/// A JPEG file's parts: every segment before its first scan (marker, length, payload, as the file holds them),
/// and everything from the first start-of-scan marker to the file's end (the compressed picture).
struct JpegParts {
    QList<QByteArray> segments;
    QByteArray scans;
    /// The JPS descriptor's four bytes (separation, flags, layout, type), or empty when the file has no JPS block.
    QByteArray descriptor() const
    {
        for (const QByteArray &s : segments) {
            if (quint8(s[1]) == 0xe3 && s.mid(4, 8) == "_JPSJPS_" && s.size() >= 18) {
                return s.mid(14, 4);
            }
        }
        return QByteArray();
    }
    /// Whether every segment of `before` that is not a JPS block stands in this file too, in the same order.
    bool keeps(const JpegParts &before) const
    {
        int at = 0;
        for (const QByteArray &s : before.segments) {
            if (quint8(s[1]) == 0xe3 && s.mid(4, 8) == "_JPSJPS_") {
                continue;
            }
            while (at < segments.size() && segments[at] != s) {
                ++at;
            }
            if (at == segments.size()) {
                return false;
            }
            ++at;
        }
        return true;
    }
};

JpegParts jpegParts(const QByteArray &b)
{
    JpegParts p;
    qsizetype at = 2;
    while (at + 4 <= b.size() && quint8(b[at]) == 0xff && quint8(b[at + 1]) != 0xda) {
        const qsizetype len = (qsizetype(quint8(b[at + 2])) << 8 | quint8(b[at + 3])) + 2;
        if (at + len > b.size()) {
            break;
        }
        p.segments << b.mid(at, len);
        at += len;
    }
    p.scans = b.mid(at);
    return p;
}

// the Stereo panel inside its dock; a picture with a depth map; JPS and MPO corrections saved; a floated preview.
int corrections(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    Preview *pv = w->preview();
    PictureView *view = pv->view();
    StereoPanel *panel = w->stereoPanel();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    const QString stateFile = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/stereowerkkzeugstaterc");
    auto red = [](const QImage &i) { return isRed(meanColour(i, i.rect())); };
    auto blue = [](const QImage &i) { return isBlue(meanColour(i, i.rect())); };
    QScrollArea *scroll = w->stereoScroll();
    auto fits = [&] {
        QTest::qWait(250);
        return scroll->horizontalScrollBar()->maximum() == 0 && panel->width() <= scroll->viewport()->width();
    };
    auto fitsSaid = [&] { return QStringLiteral("panel %1 wide (at least %2) in a room of %3; scroll %4").arg(panel->width()).arg(panel->minimumSizeHint().width()).arg(scroll->viewport()->width()).arg(scroll->horizontalScrollBar()->maximum()); };

    check(QStringLiteral("the fixture opens: not stereo"), openFixture(w, QStringLiteral("stereo-step")) && doc->stereo().kind == SWZ_STEREO_NONE);
    for (QDockWidget *d : w->findChildren<QDockWidget *>()) {
        if (d->widget() == scroll) {
            raiseDock(d);
        }
    }
    check(QStringLiteral("the window is 1280 by 800, and the Stereo panel fits its dock: not stereo"), w->size() == QSize(1280, 800) && fits(), fitsSaid());
    const quint32 picture = opNamed(doc, QStringLiteral("picture")), step = opNamed(doc, QStringLiteral("step"));
    StereoView st;
    st.kind = SWZ_STEREO_RELIEF;
    st.first = picture;
    st.second = step;
    st.behind = 600; // far beyond the 64 pixels that were the limit
    check(QStringLiteral("no limit on the depth: 600 pixels behind the surface is taken as the person's value, one step"), doc->setStereo(st, QStringLiteral("Stereo: a deep relief")) && doc->stereo().behind == 600, Core::said());
    check(QStringLiteral("the panel's own fields take it too: no upper limit of 64"), panel->behindBox()->maximum() > 1e6 && panel->frontBox()->maximum() > 1e6 && qFuzzyCompare(panel->behindBox()->value(), 600.0));
    check(QStringLiteral("the Stereo panel fits its dock: a picture and its relief"), fits(), fitsSaid());
    check(QStringLiteral("picture: the Stereo panel, a picture and its relief"), capture(QStringLiteral("c01-panel-relief")));
    check(QStringLiteral("the stereo picture is selected and pixel for pixel; it is in 3D without a click"), clickOp(w, picture) && clickAction(w, pv->actualSizeAction()) && stereoSettled(w, true), pv->stereoSaid());
    Eyes deep = captureEyes(QStringLiteral("c02-600-behind"));
    QRect area = areaOnScreen(w);
    qint64 rest = 0, beside = 0;
    const int shift = bestShift(deep, QRect(area.x(), area.y() + 8, 256, 32), 100, &rest, &beside);
    check(QStringLiteral("geometry at 600 pixels behind, an eye 256 wide: the deepest level is 80 pixels apart (600 * 256 / 1920), every pixel of the strip"), deep.two && shift == 80 && rest == 0,
          QStringLiteral("measured %1 px, %2 left over, beside it %3").arg(shift).arg(rest).arg(beside));
    check(QStringLiteral("no warning is forced on the person for it"), pv->stereoSaid().isEmpty() && !w->messageWidget()->isVisible());

    // two procedures: red for the left eye, blue for the right
    st = StereoView();
    st.kind = SWZ_STEREO_PAIR;
    st.first = opNamed(doc, QStringLiteral("red"));
    st.second = opNamed(doc, QStringLiteral("blue"));
    check(QStringLiteral("two procedures are named; the Stereo panel fits its dock"), doc->setStereo(st, QStringLiteral("Stereo: two procedures")) && fits(), fitsSaid());
    check(QStringLiteral("the left eye's operator selected: in 3D"), clickOp(w, st.first) && stereoSettled(w, true));

    // the preview floated: a window of its own, and still 3D
    Eyes docked = captureEyes(QStringLiteral("c03-docked"));
    area = areaOnScreen(w);
    check(QStringLiteral("docked: the left eye of the screen red, the right eye blue, inside the 3D area only"), docked.two && isRed(meanColour(docked.left, area)) && isBlue(meanColour(docked.right, area)) && differing(docked, docked.left.rect(), area) == 0);
    w->previewDock()->setFloating(true);
    QTest::qWait(800);
    const bool floated = w->previewDock()->isFloating() && w->previewDock()->isWindow() && stereoSettled(w, true);
    check(QStringLiteral("the preview dock is floated: a window of its own, prepared for a 3D area, and the preview says nothing against 3D"),
          floated && StereoArea::isPrepared(w->previewDock()) && pv->stereoSaid().isEmpty() && view->shownInStereo(), pv->stereoSaid());
    Eyes floating = captureEyes(QStringLiteral("c04-floated"));
    const QRect box = differingBox(floating);
    check(QStringLiteral("floated: the compositor draws two eyes; where they differ the left eye is red and the right eye blue, and the place has the 3D area's size"),
          floating.two && !box.isEmpty() && isRed(meanColour(floating.left, box)) && isBlue(meanColour(floating.right, box)) && box.size() == view->stereoRect().size(),
          QStringLiteral("differ in %1,%2 %3x%4; area %5x%6; %7 %8").arg(box.x()).arg(box.y()).arg(box.width()).arg(box.height()).arg(view->stereoRect().width()).arg(view->stereoRect().height())
              .arg(colourText(meanColour(floating.left, box)), colourText(meanColour(floating.right, box))));
    check(QStringLiteral("control: read the other way round the check fails"), !(isRed(meanColour(floating.right, box)) && isBlue(meanColour(floating.left, box))));
    w->previewDock()->setFloating(false);
    raiseDock(w->previewDock());
    QTest::qWait(800);
    check(QStringLiteral("docked again: 3D again, inside the main window"), !w->previewDock()->isFloating() && stereoSettled(w, true), pv->stereoSaid());
    Eyes back = captureEyes(QStringLiteral("c05-docked-again"));
    area = areaOnScreen(w);
    check(QStringLiteral("docked again: red and blue in the 3D area, the window around it the same in both eyes"), back.two && isRed(meanColour(back.left, area)) && isBlue(meanColour(back.right, area)) && differing(back, back.left.rect(), area) == 0,
          QString::number(differing(back, back.left.rect(), area)));

    // the opt-out: unmarked by the person, kept
    check(QStringLiteral("Show in 3D unmarked by the menu: the preview leaves 3D, and the choice is kept in the settings"),
          menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && !w->show3DAction()->isChecked() && stereoSettled(w, false) && !KSharedConfig::openConfig()->group(QStringLiteral("3D")).readEntry("Show", true));
    Eyes off = captureEyes(QStringLiteral("c06-opted-out"));
    check(QStringLiteral("opted out: both eyes of the screen are the same picture"), off.taken && differing(off, off.left.rect()) == 0, QString::number(differing(off, off.left.rect())));
    check(QStringLiteral("marked again by the menu: 3D again, and kept"), menuClick(w, QStringLiteral("stereo_enable"), QStringLiteral("stereo_enable")) && w->show3DAction()->isChecked() && stereoSettled(w, true)
              && KSharedConfig::openConfig()->group(QStringLiteral("3D")).readEntry("Show", false));

    // a picture with its depth map, through the shared library
    QStringList depthNames;
    for (int i = 0; i < panel->packingBox()->count(); ++i) {
        if (Photograph::isDepthPacking(panel->packingBox()->itemData(i).toInt())) {
            depthNames << panel->packingBox()->itemText(i);
        }
    }
    check(QStringLiteral("the manual input packing offers the five picture-with-depth layouts of the shared reader"), depthNames.size() == 5, depthNames.join(QStringLiteral("; ")));
    out << "input packings offered: " << panel->packingBox()->count() - 1 << "; with a depth map: " << depthNames.join(QStringLiteral("; ")) << "\n";
    for (const char *file : {"picture-depth-sbs.png", "picture-depth-tab.png"}) {
        const bool sideBySide = QByteArray(file).contains("sbs");
        const QString path = fx + QLatin1Char('/') + QLatin1String(file);
        const QString sum = sha256(fileBytes(path));
        panel->choosePhotograph(path);
        const QImage asPair = panel->photographLeft();
        PhotoCorrection c;
        c.packing = panel->packingBox()->itemData(panel->packingBox()->findText(sideBySide ? QStringLiteral("A picture and its depth map, side by side") : QStringLiteral("A picture and its depth map, top and bottom"))).toInt();
        panel->setCorrection(c);
        const QImage l = panel->photographLeft(), r = panel->photographRight();
        qint64 differ = 0;
        if (l.size() == r.size()) {
            for (int y = 0; y < l.height(); ++y) {
                for (int x = 0; x < l.width(); ++x) {
                    differ += l.pixel(x, y) != r.pixel(x, y);
                }
            }
        }
        check(QStringLiteral("%1 read as a picture and its depth map: two eyes of 256 by 192 made by the shared library, which differ where the depth map's square stands near").arg(QLatin1String(file)),
              c.packing != 0 && l.size() == QSize(256, 192) && r.size() == QSize(256, 192) && differ > 200 && panel->photographSaid().contains(QStringLiteral("depth map")),
              QStringLiteral("%1 pixels differ; %2").arg(differ).arg(panel->photographSaid()));
        check(QStringLiteral("%1: the shared library's own depth controls are shown for it, and the Stereo panel still fits its dock").arg(QLatin1String(file)), panel->depthGroup()->isVisible() && panel->depthSettings()->isDefault() && fits(), fitsSaid());
        check(QStringLiteral("%1: the file is untouched; the packing is kept for it in the program's state").arg(QLatin1String(file)), sha256(fileBytes(path)) == sum && Photograph::stored(path).packing == c.packing && Photograph::stored(path).depth.isEmpty());
        if (sideBySide) {
            check(QStringLiteral("picture: a picture with its depth map and the shared depth controls"), capture(QStringLiteral("c07-depth-controls")));
            // an option of the library changed by the person: kept for this file, and the eyes follow
            panel->depthSettings()->setStrength(panel->depthSettings()->strength() * 0.5);
            check(QStringLiteral("the depth's strength halved in the shared controls: the right eye changes (the shared reader's load makes the eyes the person's way; the editor makes none of its own), the left eye is the picture still, and the choice is kept for this file"),
                  waitFor([&] { return panel->photographRight() != r; }, 5000) && panel->photographLeft() == l && !Photograph::stored(path).depth.isEmpty() && QString::fromUtf8(fileBytes(stateFile)).contains(QStringLiteral("Depth=")),
                  Photograph::stored(path).depth);
            QString text;
            check(QStringLiteral("saving that into the file is refused with the reason: no picture format has a mark for it; the file is untouched"),
                  !panel->saveCorrectionToFile() && panel->photographSaid().contains(QStringLiteral("no picture format has a mark")) && sha256(fileBytes(path)) == sum, panel->photographSaid());
            panel->depthSettings()->reset();
            check(QStringLiteral("the library's own choice again: the kept depth choice is forgotten"), waitFor([&] { return Photograph::stored(path).depth.isEmpty(); }, 5000) && panel->photographRight() == r);
            Q_UNUSED(asPair)
        }
    }
    // shown in 3D: the picture's two eyes from its depth
    check(QStringLiteral("Show the Photograph: the two eyes made from the depth map are in the 3D preview"), (pv->photographAction()->setChecked(true), true) && stereoSettled(w, true), pv->stereoSaid());
    Eyes fromDepth = captureEyes(QStringLiteral("c08-from-depth-in-3d"));
    area = areaOnScreen(w);
    check(QStringLiteral("in the 3D area the screen's eyes differ, and outside it they are the same"), fromDepth.two && differing(fromDepth, area) > 200 && differing(fromDepth, fromDepth.left.rect(), area) == 0, QString::number(differing(fromDepth, area)));
    pv->photographAction()->setChecked(false);

    // a JPS file: the correction saved as the file's own block, the picture's bytes untouched
    {
        const QString jps = fx + QStringLiteral("/save.jps");
        const QByteArray before = fileBytes(jps);
        check(QStringLiteral("save.jps says nothing itself: read by the format's habit (the right eye first), its eyes come out the wrong way round"), panel->choosePhotograph(jps) && blue(panel->photographLeft()) && red(panel->photographRight()), panel->photographSaid());
        PhotoCorrection c;
        c.swap = true;
        panel->setCorrection(c);
        check(QStringLiteral("Swap left and right eyes: the left eye is red; kept in the program's state, the file untouched"), red(panel->photographLeft()) && blue(panel->photographRight()) && Photograph::stored(jps).swap && fileBytes(jps) == before);
        check(QStringLiteral("Save the Correction to the File: the shared library writes the JPS descriptor, and the file is read back"), panel->saveCorrectionToFile(), panel->photographSaid());
        out << "said: " << panel->photographSaid() << "\n";
        const QByteArray after = fileBytes(jps);
        const JpegParts was = jpegParts(before), now = jpegParts(after);
        check(QStringLiteral("the shared library wrote the file's own mark: a block _JPSJPS_ in an APP3 segment whose descriptor says a stereo picture, side by side, the left eye first"),
              was.descriptor().isEmpty() && now.descriptor().size() == 4 && quint8(now.descriptor()[3]) == 1 && quint8(now.descriptor()[2]) == 2 && (quint8(now.descriptor()[1]) & 4) != 0, QString::fromLatin1(now.descriptor().toHex(' ')));
        check(QStringLiteral("the save changed the file's metadata only and compressed nothing again: the scan data (%1 bytes, from the first start-of-scan marker to the file's end) is the same bytes before and after, and every segment the file had is still there, in its order")
                  .arg(was.scans.size()),
              !was.scans.isEmpty() && now.scans == was.scans && now.keeps(was) && now.segments.size() == was.segments.size() + 1 && after.left(2) == before.left(2),
              QStringLiteral("%1 and %2 segments; file %3 and %4 bytes").arg(was.segments.size()).arg(now.segments.size()).arg(before.size()).arg(after.size()));
        out << "save.jps: " << before.size() << " bytes before, " << after.size() << " after; scan data " << was.scans.size() << " bytes, SHA-256 " << sha256(was.scans).left(16) << " before and " << sha256(now.scans).left(16) << " after\n";
        check(QStringLiteral("the correction is forgotten and the option unmarked; read with nothing chosen, the file gives the left eye red"),
              !Photograph::stored(jps).isSet() && !panel->swapBox()->isChecked() && red(panel->photographLeft()) && blue(panel->photographRight()) && Photograph::read(jps, PhotoCorrection()).found.contains(QStringLiteral("as the file says")),
              Photograph::read(jps, PhotoCorrection()).found);
        // packed top and bottom
        const QString tabJps = fx + QStringLiteral("/save-tab.jps");
        const QByteArray tabBefore = fileBytes(tabJps);
        panel->choosePhotograph(tabJps);
        PhotoCorrection t;
        t.packing = panel->packingBox()->itemData(panel->packingBox()->findText(QStringLiteral("Top and bottom"))).toInt();
        panel->setCorrection(t);
        check(QStringLiteral("a JPS packed top and bottom, its packing chosen by hand: the left eye red (the top picture), each eye 256 by 192"), red(panel->photographLeft()) && blue(panel->photographRight()) && panel->photographLeft().size() == QSize(256, 192),
              panel->photographSaid());
        const bool tabSaved = panel->saveCorrectionToFile();
        const JpegParts tabWas = jpegParts(tabBefore), tabNow = jpegParts(fileBytes(tabJps));
        check(QStringLiteral("saved into the file: the descriptor says one over the other, the left eye first; read back with nothing chosen it gives the same eyes; the scan data is the same bytes"),
              tabSaved && tabNow.descriptor().size() == 4 && quint8(tabNow.descriptor()[3]) == 1 && quint8(tabNow.descriptor()[2]) == 3 && (quint8(tabNow.descriptor()[1]) & 4) != 0 && tabNow.scans == tabWas.scans && tabNow.keeps(tabWas)
                  && !Photograph::stored(tabJps).isSet() && red(panel->photographLeft()) && panel->photographLeft().size() == QSize(256, 192),
              panel->photographSaid() + QLatin1Char(' ') + QString::fromLatin1(tabNow.descriptor().toHex(' ')));
    }
    // an MPO file: the two pictures' numbers exchanged
    {
        const QString mpo = fx + QStringLiteral("/save.mpo");
        const QByteArray before = fileBytes(mpo);
        check(QStringLiteral("save.mpo: its two pictures carry each other's number, so its eyes come out the wrong way round"), panel->choosePhotograph(mpo) && blue(panel->photographLeft()) && red(panel->photographRight()), panel->photographSaid());
        PhotoCorrection wrongWay;
        wrongWay.packing = panel->packingBox()->itemData(panel->packingBox()->findText(QStringLiteral("Top and bottom"))).toInt();
        QString text;
        check(QStringLiteral("a packing chosen by hand has no place in an MPO: saving it is refused with the reason, the file untouched"), !Photograph::saveToFile(mpo, wrongWay, &text) && text.contains(QStringLiteral("MPO")) && text.contains(QStringLiteral("untouched")) && fileBytes(mpo) == before, text);
        PhotoCorrection c;
        c.swap = true;
        panel->setCorrection(c);
        check(QStringLiteral("Swap left and right eyes: the left eye is red"), red(panel->photographLeft()) && blue(panel->photographRight()) && fileBytes(mpo) == before);
        check(QStringLiteral("Save the Correction to the File: the MPO's two numbers are exchanged and the file is read back"), panel->saveCorrectionToFile(), panel->photographSaid());
        out << "said: " << panel->photographSaid() << "\n";
        const QByteArray after = fileBytes(mpo);
        int changed = 0;
        for (qsizetype i = 0; i < qMin(after.size(), before.size()); ++i) {
            changed += after[i] != before[i];
        }
        // every changed byte lies in an MPF segment (APP2, "MPF"), where the pictures' numbers are kept
        int outside = 0;
        for (qsizetype i = 0; i < qMin(after.size(), before.size()); ++i) {
            if (after[i] == before[i]) {
                continue;
            }
            bool inMpf = false;
            for (qsizetype m = before.indexOf(QByteArray("MPF\0", 4)); m >= 4 && !inMpf; m = before.indexOf(QByteArray("MPF\0", 4), m + 1)) {
                const qsizetype start = m - 4, len = (qsizetype(quint8(before[m - 2])) << 8 | quint8(before[m - 1])) + 2;
                inMpf = quint8(before[start]) == 0xff && quint8(before[start + 1]) == 0xe2 && i >= start && i < start + len;
            }
            outside += !inMpf;
        }
        check(QStringLiteral("the shared library changed %1 bytes of the file, every one inside an MPF segment, where the two pictures' numbers are kept; the file's size and both compressed pictures are as they were").arg(changed),
              after.size() == before.size() && changed >= 2 && changed <= 16 && outside == 0, QStringLiteral("%1 changed, %2 outside").arg(changed).arg(outside));
        check(QStringLiteral("the correction is forgotten and the option unmarked; read with nothing chosen, the file gives the left eye red"),
              !Photograph::stored(mpo).isSet() && !panel->swapBox()->isChecked() && red(panel->photographLeft()) && blue(panel->photographRight()));
    }
    // an MPO whose pictures do not say which view the pair is counted from: by the format's own rules it is not a
    // whole stereo pair, and the shared library leaves it as it is and says why
    {
        const QString incomplete = fx + QStringLiteral("/save-incomplete.mpo");
        const QByteArray before = fileBytes(incomplete);
        PhotoCorrection c;
        c.swap = true;
        QString text;
        check(QStringLiteral("an MPO without base-viewpoint numbers: the shared library refuses to write into it and says why; the file is untouched, and the editor writes nothing of its own"),
              !before.isEmpty() && !Photograph::saveToFile(incomplete, c, &text) && text.contains(QStringLiteral("base-viewpoint")) && text.contains(QStringLiteral("untouched")) && fileBytes(incomplete) == before, text);
        out << "said: " << text << "\n";
    }
    check(QStringLiteral("the Stereo panel fits its dock: a stereo photograph"), fits(), fitsSaid());
    check(QStringLiteral("picture: the Stereo panel, a stereo photograph"), capture(QStringLiteral("c09-panel-photograph")));
    return 0;
}

// The Stereo panel inside its dock, in the language the session runs in (the corrections scenario proves it in English).
// The three visible parts of a panel that ask for the most width, for a failure's sentence.
static QString widestParts(QWidget *panel)
{
    QList<QPair<int, QString>> all;
    for (QWidget *c : panel->findChildren<QWidget *>()) {
        if (c->isVisibleTo(panel) && c->findChildren<QWidget *>().isEmpty()) {
            all.append({c->minimumSizeHint().width(), QStringLiteral("%1 %2").arg(QString::fromLatin1(c->metaObject()->className()), c->property("text").toString().left(40))});
        }
    }
    std::sort(all.begin(), all.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QStringList out;
    for (int i = 0; i < all.size() && i < 3; ++i) {
        out.append(QStringLiteral("%1 px %2").arg(all[i].first).arg(all[i].second));
    }
    // and the groups of parts that ask for the most
    QList<QPair<int, QString>> groups;
    for (QWidget *c : panel->findChildren<QWidget *>()) {
        if (c->isVisibleTo(panel) && c->layout()) {
            QStringList parts;
            for (QWidget *d : c->findChildren<QWidget *>(QString(), Qt::FindDirectChildrenOnly)) {
                if (d->isVisibleTo(panel)) {
                    parts.append(QStringLiteral("%1 %2 at %3").arg(QString::fromLatin1(d->metaObject()->className())).arg(d->minimumSizeHint().width()).arg(d->x()));
                }
            }
            groups.append({c->minimumSizeHint().width(), QStringLiteral("group %1 (%2, %3) asks %4, least %5: %6").arg(QString::fromLatin1(c->metaObject()->className()), QString::fromLatin1(c->layout()->metaObject()->className()), c->property("title").toString()).arg(c->minimumSizeHint().width()).arg(c->minimumWidth()).arg(parts.join(QStringLiteral(", ")))});
        }
    }
    std::sort(groups.begin(), groups.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    for (int i = 0; i < groups.size() && i < 4; ++i) {
        fprintf(stderr, "widest: %s\n", qPrintable(groups[i].second)); // in proof.err: the sentence above is kept short
    }
    return out.join(QStringLiteral("; "));
}

int panelFits(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    StereoPanel *panel = w->stereoPanel();
    QScrollArea *scroll = w->stereoScroll();
    const QString fx = qEnvironmentVariable("SWZ_PHOTOS");
    check(QStringLiteral("the fixture opens"), openFixture(w, QStringLiteral("stereo-step")));
    for (QDockWidget *d : w->findChildren<QDockWidget *>()) {
        if (d->widget() == scroll) {
            raiseDock(d);
        }
    }
    auto fits = [&](const QString &what) {
        QTest::qWait(300);
        check(QStringLiteral("at 1280 by 800 the Stereo panel fits its dock: %1").arg(what), w->size() == QSize(1280, 800) && scroll->horizontalScrollBar()->maximum() == 0 && panel->width() <= scroll->viewport()->width(),
              QStringLiteral("panel %1 wide (at least %2) in a room of %3; the widest parts: %4").arg(panel->width()).arg(panel->minimumSizeHint().width()).arg(scroll->viewport()->width()).arg(widestParts(panel)));
    };
    fits(QStringLiteral("not stereo"));
    StereoView st;
    st.kind = SWZ_STEREO_RELIEF;
    st.first = opNamed(doc, QStringLiteral("picture"));
    doc->setStereo(st, QStringLiteral("relief"));
    fits(QStringLiteral("a picture and its relief"));
    st = StereoView();
    st.kind = SWZ_STEREO_PAIR;
    doc->setStereo(st, QStringLiteral("pair"));
    fits(QStringLiteral("two procedures"));
    panel->choosePhotograph(fx + QStringLiteral("/picture-depth-sbs.png"));
    PhotoCorrection c;
    for (int i = 0; i < panel->packingBox()->count(); ++i) {
        if (Photograph::isDepthPacking(panel->packingBox()->itemData(i).toInt()) && c.packing == 0) {
            c.packing = panel->packingBox()->itemData(i).toInt();
        }
    }
    panel->setCorrection(c);
    fits(QStringLiteral("a stereo photograph with its depth controls"));
    scroll->ensureWidgetVisible(panel->depthGroup(), 0, 0);
    scroll->verticalScrollBar()->setValue(panel->depthGroup()->mapTo(panel, QPoint(0, 0)).y());
    QTest::qWait(200);
    check(QStringLiteral("picture: the depth controls in this language"), panel->depthGroup()->isVisible() && capture(QStringLiteral("l02-depth-controls")));
    raiseDock(w->fitDock());
    QScrollArea *fitScroll = w->findChild<QScrollArea *>(QStringLiteral("fitScroll"));
    QTest::qWait(300);
    check(QStringLiteral("the Fit tool fits its dock too"), fitScroll && fitScroll->horizontalScrollBar()->maximum() == 0 && w->fitTool()->width() <= fitScroll->viewport()->width(),
          QStringLiteral("tool %1 wide (at least %2)").arg(w->fitTool()->width()).arg(w->fitTool()->minimumSizeHint().width()));
    check(QStringLiteral("picture: the panels in this language"), capture(QStringLiteral("l01-panels")));
    out << "said: " << w->fitTool()->findChild<QLabel *>(QStringLiteral("fitPicture"))->text() << " | " << w->fitTool()->startButton()->text() << " | " << w->fitDock()->windowTitle() << "\n";
    return 0;
}

// The real fitter in the window: stereo photographs of textures, each eye fitted the plain way, the pairs exported
// for a person to judge on a 3D screen. SWZ_FIT_PHOTOS is a folder of stereo PNG files (sTER), each eye a square
// whose side is a power of two; SWZ_REAL_FITTER the fitter. The window's standstill is measured while it runs.
int fitReal(MainWindow *w, const QString &)
{
    Document *doc = w->document();
    FitTool *fit = w->fitTool();
    Preview *pv = w->preview();
    StereoPanel *panel = w->stereoPanel();
    qputenv("SWZ_FITTER", qgetenv("SWZ_REAL_FITTER"));
    const QDir photos(qEnvironmentVariable("SWZ_FIT_PHOTOS"));
    const QStringList files = photos.entryList({QStringLiteral("*.pns")}, QDir::Files, QDir::Name);
    check(QStringLiteral("the fitter is the real one, and there are stereo photographs to fit"), QFileInfo(qEnvironmentVariable("SWZ_REAL_FITTER")).isExecutable() && !files.isEmpty(), files.join(QLatin1Char(' ')));
    int canvasIndex = -1;
    for (const QString &file : files) {
        const QString path = photos.filePath(file), base = QFileInfo(file).completeBaseName();
        const QString sum = sha256(fileBytes(path));
        check(QStringLiteral("%1: a new project, and the photograph is read as a pair by its own mark").arg(file), w->newProject() && panel->choosePhotograph(path) && panel->photographLeft().size() == panel->photographRight().size()
                  && panel->photographLeft().width() == panel->photographLeft().height(), panel->photographSaid());
        const int side = panel->photographLeft().width();
        // procedures without a size are drawn at the photograph's own size, so that each eye of the pair has the eye's pixels
        canvasIndex = int(MainWindow::canvasSizes().indexOf(side));
        if (canvasIndex >= 0) {
            w->canvasAction()->setCurrentItem(canvasIndex);
            Q_EMIT w->canvasAction()->indexTriggered(canvasIndex);
        }
        raiseDock(w->fitDock());
        Heart heart([&] { return fit->busy(); });
        QElapsedTimer wall;
        wall.start();
        check(QStringLiteral("%1: Fit the Stereo Photograph, by a click").arg(file), clickWidget(fit->photographButton()) && waitFor([&] { return fit->busy(); }, 5000));
        // meanwhile the person works in the window: real clicks that open and close the fitter's notes, each of
        // which must land
        int clicks = 0, landed = 0;
        QToolButton *toggle = fit->findChild<QToolButton *>(QStringLiteral("fitShowNotes"));
        while (fit->busy() && clicks < 2000) {
            const bool before = fit->notes()->isVisible();
            const QPoint at = toggle->mapTo(w, QPoint(0, 0));
            // where each part of the tool stands, for the line a lost click writes
            auto stand = [&] {
                QStringList l;
                const QList<QWidget *> parts = fit->findChildren<QWidget *>(QString(), Qt::FindDirectChildrenOnly);
                for (QWidget *x : parts) {
                    if (!x->objectName().isEmpty() && x->isVisible()) {
                        l << QStringLiteral("%1 %2+%3").arg(x->objectName()).arg(x->mapTo(w, QPoint(0, 0)).y()).arg(x->height());
                    }
                }
                return l.join(QStringLiteral(", "));
            };
            const QString stoodAt = stand();
            const QString stateBefore = fit->stateLabel()->text();
            clickWidget(toggle);
            const bool took = waitFor([&] { return fit->notes()->isVisible() != before; }, 1000);
            landed += took;
            ++clicks;
            if (!took) {
                const QPoint now = toggle->mapTo(w, QPoint(0, 0));
                out << file << ": click " << clicks << " at " << wall.elapsed() << " ms did not land: the button stood at " << at.x() << "," << at.y() << " and stands at " << now.x() << "," << now.y()
                    << "; the fitter " << (fit->busy() ? "still runs" : "has ended") << "; the tool said \"" << stateBefore.left(60) << "\" and says \"" << fit->stateLabel()->text().left(60) << "\"\n"
                    << file << ": the tool's parts stood at: " << stoodAt << "\n" << file << ": and stand at: " << stand() << "\n";
            }
            if (clicks == 3) {
                capture(QStringLiteral("d-%1-running").arg(base));
            }
        }
        if (fit->notes()->isVisible()) {
            toggle->click();
        }
        check(QStringLiteral("%1: both eyes are fitted and placed").arg(file), waitFor([&] { return !fit->busy(); }, 900000) && fit->placedFirst() != 0 && fit->placedSecond() != 0, fit->stateLabel()->text());
        heart.timer.stop();
        const qint64 wallMs = wall.elapsed();
        const StereoView st = doc->stereo();
        check(QStringLiteral("%1: the two results are the project's left and right procedures").arg(file), st.kind == SWZ_STEREO_PHOTOGRAPH && st.first == fit->placedFirst() && st.second == fit->placedSecond());
        out << file << ": two fits in " << wallMs / 1000.0 << " s (the fitter's own time " << fit->fitSeconds() << " s), eyes " << side << " px; " << fit->stepList()->count() << " kept steps; left " << doc->pageOps(int(opOf(doc, st.first).page)).size()
            << " operators on its page, right " << doc->pageOps(int(opOf(doc, st.second).page)).size() << "; the window: " << heart.beats << " turns of its event loop, the longest standstill " << heart.longest << " ms; " << clicks
            << " real clicks of the person meanwhile, " << landed << " landed\n";
        for (int i = 0; i < fit->stepList()->count(); ++i) {
            out << "   " << fit->stepList()->item(i)->text() << "\n";
        }
        check(QStringLiteral("%1: while the fitter ran (%2 s) the window never stood still for a quarter of a second, and the person's clicks landed").arg(file).arg(wallMs / 1000), heart.longest < 250 && heart.during > 5000 && clicks > 5 && landed == clicks,
              QStringLiteral("%1 ms; %2 of %3 clicks").arg(heart.longest).arg(landed).arg(clicks));
        // the pair as the preview shows it, exported as a stereo PNG
        check(QStringLiteral("%1: the left eye's procedure is selected and the preview has the two eyes, each at the photograph's size").arg(file),
              clickOp(w, st.first) && waitFor([&] { return !pv->busy() && pv->leftEye().width() == side && pv->rightEye().width() == side; }, 120000), QStringLiteral("%1").arg(pv->leftEye().width()));
        const QString pair = outDir + QLatin1Char('/') + base + QStringLiteral("-procedures.pns");
        QString said;
        check(QStringLiteral("%1: Export the Stereo Picture: the two procedures' eyes as a stereo PNG, read back").arg(file), w->exportStereoTo(pair, &said), said);
        const QString checked = wz({QStringLiteral("pnscheck"), pair});
        check(QStringLiteral("%1: the exported pair under the core's chunk reader: sTER, mode 1, each eye %2 by %2").arg(file).arg(side), checked.contains(QStringLiteral("mode 1")) && checked.contains(QStringLiteral("each eye %1x%1").arg(side)), checked.trimmed());
        check(QStringLiteral("%1: the two eyes' procedures are two procedures: their pictures differ").arg(file), pv->leftEye() != pv->rightEye());
        // the comparison in the window, whole and pixel for pixel, for the record
        raiseDock(w->fitDock());
        check(QStringLiteral("%1: the comparison shows the left eye's picture beside its procedure, at the same size").arg(file),
              waitFor([&] { return !fit->comparing() && fit->procedureView()->image().width() == side; }, 120000) && fit->pictureView()->image().width() == side);
        capture(QStringLiteral("d-%1-compare-whole").arg(base));
        clickWidget(fit->actualButton());
        QTest::qWait(400);
        capture(QStringLiteral("d-%1-compare-1to1").arg(base));
        clickWidget(fit->wholeButton());
        fit->pictureView()->image().save(outDir + QLatin1Char('/') + base + QStringLiteral("-left-picture.png"));
        fit->procedureView()->image().save(outDir + QLatin1Char('/') + base + QStringLiteral("-left-procedure.png"));
        const QString saved = outDir + QLatin1Char('/') + base + QStringLiteral(".k");
        check(QStringLiteral("%1: the project is saved, and the photograph was only read").arg(file), w->writeTo(QUrl::fromLocalFile(saved)) && sha256(fileBytes(path)) == sum);
        out << base << ".k: " << fileBytes(saved).size() << " bytes; " << wz({QStringLiteral("textures"), saved}).trimmed().split(QLatin1Char('\n')).constLast() << "\n";
    }
    return 0;
}
