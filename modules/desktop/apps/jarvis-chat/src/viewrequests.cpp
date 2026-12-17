#include "viewrequests.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocalSocket>
#include <QLockFile>
#include <QRegularExpression>
#include <QTimer>

#ifdef Q_OS_UNIX
#include <sys/stat.h>
#include <unistd.h>
#endif

const QStringList &ViewRequests::views() {
    static const QStringList names{"chat",     "today",    "work",        "agents", "night",
                                   "usage",    "pictures", "commands",    "controls", "connections", "guide",
                                   "foryou",   "timeline"};
    return names;
}

QString ViewRequests::parse(const QStringList &args, QString *error) {
    QString view;
    bool asked = false;
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        if (arg == "--view") {
            asked = true;
            view = args.value(i + 1);
            ++i;
        } else if (arg.startsWith("--view=")) {
            asked = true;
            view = arg.mid(7);
        }
    }
    view = view.trimmed().toLower();
    if (!asked)
        return {};
    if (!views().contains(view)) {
        if (error)
            *error = view.isEmpty() ? QStringLiteral("--view needs the name of a view: %1.").arg(views().join(", "))
                                    : QStringLiteral("There's no view called \"%1\". The views are: %2.")
                                          .arg(view, views().join(", "));
        return {};
    }
    return view;
}

bool ViewRequests::isAgentRequest(const QString &request) {
    static const QRegularExpression shape("^(talk|resume|session):[A-Za-z0-9][A-Za-z0-9_.@-]{0,79}$");
    return shape.match(request).hasMatch();
}

QString ViewRequests::parseAgent(const QStringList &args, QString *error) {
    QString request;
    bool asked = false;
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        if (arg == "--agent-chat") {
            asked = true;
            request = args.value(i + 1);
            ++i;
        } else if (arg.startsWith("--agent-chat=")) {
            asked = true;
            request = arg.mid(13);
        }
    }
    request = request.trimmed();
    if (!asked)
        return {};
    if (!isAgentRequest(request)) {
        if (error)
            *error = QStringLiteral("--agent-chat needs talk:<agent>, resume:<agent> or session:<agent>.");
        return {};
    }
    return request;
}

bool ViewRequests::isReport(const QString &path) {
    const QFileInfo info(path);
    static const QStringList kinds{"md", "markdown", "txt"};
    return info.isAbsolute() && info.isFile() && info.isReadable() && kinds.contains(info.suffix().toLower())
           && info.size() < 4 * 1024 * 1024 && !path.contains('\n');
}

QString ViewRequests::parseReport(const QStringList &args, QString *error) {
    QString path;
    bool asked = false;
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        if (arg == "--continue-report") {
            asked = true;
            path = args.value(i + 1);
            ++i;
        } else if (arg.startsWith("--continue-report=")) {
            asked = true;
            path = arg.mid(18);
        }
    }
    if (!asked)
        return {};
    path = path.isEmpty() ? path : QFileInfo(path).absoluteFilePath();
    if (!isReport(path)) {
        if (error)
            *error = QStringLiteral("--continue-report needs a Markdown or text file that is there to read.");
        return {};
    }
    return path;
}

bool ViewRequests::isSession(const QString &id) {
    // Claude Code's session ids are UUIDs; anything of that plain shape is let through, nothing else.
    static const QRegularExpression shape("^[A-Za-z0-9][A-Za-z0-9_-]{7,79}$");
    return shape.match(id).hasMatch();
}

QString ViewRequests::parseConversation(const QStringList &args, QString *error) {
    QString session;
    bool asked = false;
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        if (arg == "--conversation") {
            asked = true;
            session = args.value(i + 1);
            ++i;
        } else if (arg.startsWith("--conversation=")) {
            asked = true;
            session = arg.mid(15);
        }
    }
    session = session.trimmed();
    if (!asked)
        return {};
    if (!isSession(session)) {
        if (error)
            *error = QStringLiteral("--conversation needs the id of a Claude session.");
        return {};
    }
    return session;
}

#ifdef Q_OS_UNIX
namespace {
// A real folder (not a link), owned by this user, that nobody else can write to.
bool isPrivateFolder(const QString &path) {
    struct stat st;
    return !path.isEmpty() && ::lstat(QFile::encodeName(path).constData(), &st) == 0 && S_ISDIR(st.st_mode)
           && st.st_uid == ::getuid() && (st.st_mode & (S_IWGRP | S_IWOTH)) == 0;
}
}  // namespace
#endif

QString ViewRequests::socketDirectory() {
#ifdef Q_OS_UNIX
#ifdef Q_OS_MACOS
    // A Mac's temporary folder ($TMPDIR, /var/folders/…/T) is already this user's own.
    const QString own = QDir::tempPath();
#else
    const QString own = qEnvironmentVariable("XDG_RUNTIME_DIR");
#endif
    if (isPrivateFolder(own))
        return QDir::cleanPath(own);
    // Else a folder of its own under the temporary folder, made private. If
    // someone else made that name first it isn't ours, and nothing is used.
    const QString mine = QDir::cleanPath(QDir::tempPath()) + QStringLiteral("/jarvis-chat-run-%1").arg(uint(::getuid()));
    ::mkdir(QFile::encodeName(mine).constData(), 0700);  // fails harmlessly when it's there already
    if (isPrivateFolder(mine)) {
        ::chmod(QFile::encodeName(mine).constData(), 0700);
        return mine;
    }
    return {};
#else
    return {};
#endif
}

QString ViewRequests::defaultName() {
#ifdef Q_OS_UNIX
    const QString folder = socketDirectory();
    return folder.isEmpty() ? QString() : folder + QStringLiteral("/jarvis-chat.sock");
#else
    return QStringLiteral("jarvis-chat-%1").arg(qEnvironmentVariable("USERNAME"));
#endif
}

bool ViewRequests::forward(const QString &view, const QString &name, int timeoutMs) {
    return views().contains(view) && send(QByteArray("view ") + view.toUtf8() + "\n", name, timeoutMs);
}

bool ViewRequests::forwardAgent(const QString &request, const QString &name, int timeoutMs) {
    return isAgentRequest(request) && send(QByteArray("agent ") + request.toUtf8() + "\n", name, timeoutMs);
}

bool ViewRequests::forwardReport(const QString &path, const QString &name, int timeoutMs) {
    return isReport(path) && send(QByteArray("report ") + path.toUtf8() + "\n", name, timeoutMs);
}

bool ViewRequests::forwardConversation(const QString &session, const QString &name, int timeoutMs) {
    return isSession(session) && send(QByteArray("conversation ") + session.toUtf8() + "\n", name, timeoutMs);
}

bool ViewRequests::send(const QByteArray &line, const QString &name, int timeoutMs) {
    if (name.isEmpty())
        return false;
    QLocalSocket socket;
    socket.connectToServer(name);
    if (!socket.waitForConnected(timeoutMs))
        return false;
    socket.write(line);
    if (!socket.waitForBytesWritten(timeoutMs))
        return false;
    // Wait for the window to say it has it, so a stale socket doesn't swallow the view.
    if (!socket.waitForReadyRead(timeoutMs))
        return false;
    const bool ok = socket.readAll().startsWith("ok");
    socket.disconnectFromServer();
    return ok;
}

ViewRequests::ViewRequests(const QString &initialView, QObject *parent)
    : QObject(parent), m_initialView(initialView) {
    connect(&m_server, &QLocalServer::newConnection, this, [this] {
        while (QLocalSocket *socket = m_server.nextPendingConnection()) {
            connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
            connect(socket, &QLocalSocket::readyRead, this, [this, socket] { readFrom(socket); });
            // Nothing sensible within a few seconds: let it go.
            QTimer::singleShot(5000, socket, [socket] { socket->abort(); });
            if (socket->bytesAvailable() > 0)
                readFrom(socket);
        }
    });
}

bool ViewRequests::listen(const QString &name) {
    if (name.isEmpty())
        return false;
    // Someone answers there: another window, which keeps the name.
    QLocalSocket probe;
    probe.connectToServer(name);
    if (probe.waitForConnected(300)) {
        probe.disconnectFromServer();
        return false;
    }
    // Nobody answers: whatever is left there is from a window that ended.
    QLocalServer::removeServer(name);
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    return m_server.listen(name);
}

ViewRequests::Start ViewRequests::start(const QString &name) {
    if (name.isEmpty())
        return Alone;
    // One launch at a time from here to listening. A lock left by a launch
    // that crashed is taken over; after 20 seconds this goes on without it.
    QLockFile lock(name + QStringLiteral(".lock"));
    lock.setStaleLockTime(30000);
    lock.tryLock(20000);
    if (!m_initialAgent.isEmpty() && forwardAgent(m_initialAgent, name))
        return HandedOver;
    if (!m_initialReport.isEmpty() && forwardReport(m_initialReport, name))
        return HandedOver;
    if (!m_initialConversation.isEmpty() && forwardConversation(m_initialConversation, name))
        return HandedOver;
    if (m_initialAgent.isEmpty() && m_initialReport.isEmpty() && m_initialConversation.isEmpty() && !m_initialView.isEmpty()
        && forward(m_initialView, name))
        return HandedOver;
    return listen(name) ? Listening : Alone;
}

void ViewRequests::readFrom(QLocalSocket *socket) {
    if (!socket->canReadLine()) {
        if (socket->bytesAvailable() > 4096)
            socket->abort();
        return;
    }
    const QString line = QString::fromUtf8(socket->readLine(4096)).trimmed();
    const QString report = line.startsWith("report ") ? line.mid(7) : QString();
    if (isReport(report)) {
        socket->write("ok\n");
        socket->flush();
        socket->disconnectFromServer();
        emit reportRequested(report);
        return;
    }
    const QString agent = line.startsWith("agent ") ? line.mid(6).trimmed() : QString();
    if (isAgentRequest(agent)) {
        socket->write("ok\n");
        socket->flush();
        socket->disconnectFromServer();
        emit agentRequested(agent.section(':', 0, 0), agent.section(':', 1));
        return;
    }
    const QString session = line.startsWith("conversation ") ? line.mid(13).trimmed() : QString();
    if (isSession(session)) {
        socket->write("ok\n");
        socket->flush();
        socket->disconnectFromServer();
        emit conversationRequested(session);
        return;
    }
    const QString view = line.startsWith("view ") ? line.mid(5).trimmed() : QString();
    if (!views().contains(view)) {
        socket->write("no\n");
        socket->flush();
        socket->disconnectFromServer();
        return;
    }
    socket->write("ok\n");
    socket->flush();
    socket->disconnectFromServer();
    emit viewRequested(view);
}
