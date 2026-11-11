// Stereo Werkkzeug, the KDE editor. The operators are Farbrausch's (werkkzeug3 and Werkkzeug4, fr_public).
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "mainwindow.h"

#include <KAboutData>
#include <KLocalizedString>
#include <QApplication>
#include <QCommandLineParser>
#include <QDir>
#include <QIcon>
#include <QUrl>

#include "config-stereowerkkzeug.h"

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("stereowerkkzeug");
    KAboutData about(QStringLiteral("stereowerkkzeug"),
                     i18nc("@title the program's name", "Stereo Werkkzeug"),
                     QStringLiteral(SWZ_VERSION),
                     i18nc("@info one line about the program", "Procedural textures, built by people and AI partners together"),
                     KAboutLicense::BSD_2_Clause,
                     i18nc("@info:credit", "© 2026 Daniel Campos Ramos. The operators: © 2002–2012 Farbrausch"),
                     i18nc("@info", "Stereo Werkkzeug is the work of Sparky Stereo OS on Farbrausch's werkkzeug. It is not a Farbrausch release. The texture operators are Farbrausch's own code, unchanged."),
                     QStringLiteral("https://github.com/Sparky-OS/sparky-stereo-os"));
    about.addAuthor(i18nc("@info:credit", "Daniel Campos Ramos"), i18nc("@info:credit", "Stereo Werkkzeug"));
    about.addCredit(i18nc("@info:credit", "Farbrausch"), i18nc("@info:credit", "werkkzeug3 and Werkkzeug4, the operators and the project format: Dierk Ohlerich, Fabian Giesen, Thomas Mahlke, Christoph Muetze, Tammo Hinrichs, Bastian Zuehlke"),
                    QString(), QStringLiteral("https://github.com/farbrausch/fr_public"));
    about.addCredit(i18nc("@info:credit", "musl"), i18nc("@info:credit", "The maths the operators draw with: Rich Felker and the musl contributors"), QString(), QStringLiteral("https://musl.libc.org"));
    about.setDesktopFileName(QStringLiteral("org.sparkylinux.sparkystereo.werkkzeug"));
    KAboutData::setApplicationData(about);
    // the program's own icon: from the desktop's theme when the package is installed, else the copy inside the program
    QApplication::setWindowIcon(MainWindow::programIcon());

    QCommandLineParser parser;
    about.setupCommandLine(&parser);
    parser.addPositionalArgument(QStringLiteral("project"), i18nc("@info:shell", "A werkkzeug3 project file (.k) to open"), QStringLiteral("[project]"));
    parser.process(app);
    about.processCommandLine(&parser);

    auto *window = new MainWindow;
    window->show();
    if (!parser.positionalArguments().isEmpty()) {
        window->openUrl(QUrl::fromUserInput(parser.positionalArguments().constFirst(), QDir::currentPath(), QUrl::AssumeLocalFile));
    } else {
        // started without a file, the person is on an empty page and can build at once
        window->newProject();
    }
    return app.exec();
}
