// Stereo Werkkzeug, the KDE editor: the partners' side of the window. The editor holds the partners' socket;
// the partners' server (swz-mcp --attach) passes each tool call of an AI partner to it, and the same tools the
// server has run here on the open project, under the way of working the person chose. Only the person
// chooses that way, takes or drops a suggestion, undoes and saves.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"

#include <QHash>
#include <QObject>
#include <QPointer>
#include <QStringList>

class QLocalServer;
class QLocalSocket;
class QLabel;
class QListWidget;
class QPushButton;
class QGroupBox;
class QWidget;
class QDialog;
class KMessageWidget;

class PartnersHub : public QObject
{
    Q_OBJECT
public:
    PartnersHub(Document *doc, QWidget *window);
    ~PartnersHub() override;

    /// The widget for the Partners dock.
    QWidget *panel() const { return m_panel; }
    /// Starts listening. False with the reason when the socket cannot be held.
    bool listen();
    QString socketPath() const { return m_path; }
    bool listening() const;

    /// The person's kept choice: SWZ_MODE_*, read from the settings every time (the file may be changed outside).
    quint32 mode() const;
    /// Keeps the person's choice; SWZ_MODE_NOT_CHOSEN forgets it.
    void setMode(quint32 mode);
    static QString modeName(quint32 mode);
    static QString modeExplained(quint32 mode);

    /// Asks the person how partners work, with all three ways offered and none set beforehand unless one is
    /// kept already. `partner` names the partner that connected, or is empty when the person opened it.
    void askMode(const QString &partner);
    /// The dialog that asks, while it is open.
    QDialog *modeDialog() const { return m_modeDialog; }
    QDialog *askDialog() const { return m_askDialog; }

    void setProjectName(const QString &name) { m_projectName = name; }
    void setLimits(int memoryMb, double seconds);

    QStringList partners() const { return m_partners; }

Q_SIGNALS:
    /// A partner's step was applied or taken: the operator it changed, when the call named one.
    void applied(quint32 operatorId, const QString &partner, const QString &label);
    /// Something to tell the person in the window.
    void notice(const QString &text);
    void modeChanged();

private:
    void accept();
    void drain();
    void handle(QLocalSocket *socket, const QByteArray &line);
    void refreshPanel();
    void log(const QString &line);
    quint32 askNow();
    static uint32_t askThunk(void *user);
    static void waitsThunk(void *user);

    Document *m_doc;
    QWidget *m_window;
    QWidget *m_panel;
    QLocalServer *m_server;
    QString m_path;
    QString m_listenProblem;
    QHash<QLocalSocket *, QByteArray> m_buffers;
    bool m_busy = false;
    QStringList m_partners;
    QString m_projectName;
    int m_memoryMb = 256;
    double m_seconds = 30;
    QPointer<QDialog> m_modeDialog;
    QPointer<QDialog> m_askDialog;

    KMessageWidget *m_problem;
    QLabel *m_listenLabel;
    QLabel *m_modeLabel;
    QPushButton *m_choose;
    QGroupBox *m_suggestion;
    QLabel *m_suggestionText;
    QPushButton *m_take;
    QPushButton *m_drop;
    QListWidget *m_activity;
};
