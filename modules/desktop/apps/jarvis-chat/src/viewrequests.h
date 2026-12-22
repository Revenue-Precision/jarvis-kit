#pragma once

#include <QLocalServer>
#include <QObject>
#include <QStringList>

// "jarvis-chat --view agents" opens the window on one of its views. When the
// window is already open (or still starting), a second launch with --view
// hands the view to it over a local socket only this user can reach (the
// window comes forward on that view) and exits. A plain second launch, without
// --view, opens a second window as it always has.
//
// "jarvis-chat --agent-chat talk:eod" works the same way for one of the kit's
// agents: the window comes forward on a chat with it (talk: a new Claude
// session that knows the agent; resume: its last run; session: a product
// agent's own session). The kit's jarvis-agents and jarvis-agent launch that
// in place of a terminal.
//
// "jarvis-chat --continue-report FILE" opens a new chat that carries on from a
// report (a job's result, a brief): the report is attached and the chat works
// in the job's folder. The Mac reading window's Continue in Chat uses it.
//
// "jarvis-chat --conversation SESSION" brings the window forward on the
// conversation that holds that Claude session (the id Claude Code gave it).
// The kit's jarvis-needs uses it, so a click on a session that needs you lands
// in its chat.
//
// The socket lives in a folder only this user can write to: $XDG_RUNTIME_DIR
// on Linux, the per-user temporary folder on a Mac, else a folder of its own
// (mode 700) under the temporary folder. Never a guessable name in a shared
// /tmp, where another user could take the name first.
class ViewRequests : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString initialView READ initialView CONSTANT)
    // "talk:eod" when the window was started with --agent-chat, else empty.
    Q_PROPERTY(QString initialAgent READ initialAgent CONSTANT)
    // The report given with --continue-report, else empty.
    Q_PROPERTY(QString initialReport READ initialReport CONSTANT)
    // The Claude session given with --conversation, else empty.
    Q_PROPERTY(QString initialConversation READ initialConversation CONSTANT)

public:
    // The views --view can name.
    static const QStringList &views();
    // The view asked for on the command line ("--view agents" or
    // "--view=agents"); empty when none. `error` gets a plain reason when the
    // argument is there but names no view.
    static QString parse(const QStringList &args, QString *error = nullptr);
    // The agent asked for ("--agent-chat talk:eod" or "--agent-chat=talk:eod"),
    // as "kind:id"; empty when none, with `error` set when it isn't one.
    static QString parseAgent(const QStringList &args, QString *error = nullptr);
    // "talk:eod" is a kind (talk, resume, session) and a plain id.
    static bool isAgentRequest(const QString &request);
    // The report asked for ("--continue-report FILE" or "--continue-report=FILE"),
    // as an absolute path; empty when none, with `error` set when it is no
    // readable Markdown or text file.
    static QString parseReport(const QStringList &args, QString *error = nullptr);
    static bool isReport(const QString &path);
    // The Claude session asked for ("--conversation ID" or "--conversation=ID");
    // empty when none, with `error` set when it isn't shaped like a session id.
    static QString parseConversation(const QStringList &args, QString *error = nullptr);
    static bool isSession(const QString &id);
    // The socket's full path, in a folder only this user can write to; empty
    // when there is no such folder (then each launch opens its own window).
    static QString defaultName();
    // That folder, made when it has to be; empty when there is none to use.
    static QString socketDirectory();
    // Hands `view` to a window already listening on `name`; false when none
    // is. A window that is still starting answers once it is up, so this
    // waits up to `timeoutMs` for it.
    static bool forward(const QString &view, const QString &name = defaultName(), int timeoutMs = 15000);
    // The same for an agent ("talk:eod").
    static bool forwardAgent(const QString &request, const QString &name = defaultName(), int timeoutMs = 15000);
    // The same for a report to continue from.
    static bool forwardReport(const QString &path, const QString &name = defaultName(), int timeoutMs = 15000);
    // The same for the conversation of a Claude session.
    static bool forwardConversation(const QString &session, const QString &name = defaultName(), int timeoutMs = 15000);

    enum Start { Listening, HandedOver, Alone };

    explicit ViewRequests(const QString &initialView = {}, QObject *parent = nullptr);
    void setInitialAgent(const QString &request) { m_initialAgent = request; }
    QString initialAgent() const { return m_initialAgent; }
    void setInitialReport(const QString &path) { m_initialReport = path; }
    QString initialReport() const { return m_initialReport; }
    void setInitialConversation(const QString &session) { m_initialConversation = session; }
    QString initialConversation() const { return m_initialConversation; }
    // Starts listening for later launches; false when another window already
    // listens (this one is then a second window, as before).
    bool listen(const QString &name = defaultName());
    // At start-up, before anything slow: with a view, hand it to a window
    // that is already open (HandedOver: stop here); otherwise listen at once,
    // so a launch made while this window is still starting is handed over
    // too. Two launches at the same moment take turns (a lock file beside the
    // socket), so only one becomes the window. Alone: no socket to use, or
    // another window answers there (this one is then a second window).
    Start start(const QString &name = defaultName());
    QString initialView() const { return m_initialView; }

signals:
    void viewRequested(const QString &view);
    void agentRequested(const QString &kind, const QString &id);
    void reportRequested(const QString &path);
    void conversationRequested(const QString &session);

private:
    void readFrom(class QLocalSocket *socket);
    static bool send(const QByteArray &line, const QString &name, int timeoutMs);

    QString m_initialView;
    QString m_initialAgent;
    QString m_initialReport;
    QString m_initialConversation;
    QLocalServer m_server;
};
