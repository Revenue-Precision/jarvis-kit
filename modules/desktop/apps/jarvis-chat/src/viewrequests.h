#pragma once

#include <QLocalServer>
#include <QObject>
#include <QStringList>

// "jarvis-chat --view agents" opens the window on one of its views. When the
// window is already open, a second launch with --view hands the view to it
// over a local socket only this user can reach (the window comes forward on
// that view) and exits. A plain second launch, without --view, opens a second
// window as it always has.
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
    // The socket's name, per user.
    static QString defaultName();
    // Hands `view` to a window already listening on `name`; false when none is.
    static bool forward(const QString &view, const QString &name = defaultName(), int timeoutMs = 3000);

    explicit ViewRequests(const QString &initialView = {}, QObject *parent = nullptr);
    // Starts listening for later launches; false when another window already
    // listens (this one is then a second window, as before).
    bool listen(const QString &name = defaultName());
    QString initialView() const { return m_initialView; }

signals:
    void viewRequested(const QString &view);

private:
    void readFrom(class QLocalSocket *socket);

    QString m_initialView;
    QLocalServer m_server;
};
