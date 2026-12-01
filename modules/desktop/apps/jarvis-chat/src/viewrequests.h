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
// The socket lives in a folder only this user can write to: $XDG_RUNTIME_DIR
// on Linux, the per-user temporary folder on a Mac, else a folder of its own
// (mode 700) under the temporary folder. Never a guessable name in a shared
// /tmp, where another user could take the name first.
class ViewRequests : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString initialView READ initialView CONSTANT)

public:
    // The views --view can name.
    static const QStringList &views();
    // The view asked for on the command line ("--view agents" or
    // "--view=agents"); empty when none. `error` gets a plain reason when the
    // argument is there but names no view.
    static QString parse(const QStringList &args, QString *error = nullptr);
    // The socket's full path, in a folder only this user can write to; empty
    // when there is no such folder (then each launch opens its own window).
    static QString defaultName();
    // That folder, made when it has to be; empty when there is none to use.
    static QString socketDirectory();
    // Hands `view` to a window already listening on `name`; false when none
    // is. A window that is still starting answers once it is up, so this
    // waits up to `timeoutMs` for it.
    static bool forward(const QString &view, const QString &name = defaultName(), int timeoutMs = 15000);

    enum Start { Listening, HandedOver, Alone };

    explicit ViewRequests(const QString &initialView = {}, QObject *parent = nullptr);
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

private:
    void readFrom(class QLocalSocket *socket);

    QString m_initialView;
    QLocalServer m_server;
};
