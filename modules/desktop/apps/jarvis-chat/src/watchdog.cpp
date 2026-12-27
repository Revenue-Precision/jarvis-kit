#include "watchdog.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSysInfo>

#include <algorithm>

#ifndef Q_OS_WIN
#include <csignal>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;
#endif

namespace {

const int kRestarts = 3;                       // this many restarts...
const qint64 kRestartWindowMs = 15 * 60 * 1000;   // ...in this long, then no more
const int kReportsKept = 10;

QString restartFile(const QString &directory) { return directory + "/restarted"; }
QString restartsLog(const QString &directory) { return directory + "/restarts"; }

void append(const QString &path, const QString &text) {
    QFile file(path);
    if (file.open(QIODevice::WriteOnly | QIODevice::Append))
        file.write(text.toUtf8());
}

QList<qint64> earlierRestarts(const QString &directory) {
    QList<qint64> times;
    QFile file(restartsLog(directory));
    if (file.open(QIODevice::ReadOnly)) {
        for (const QByteArray &line : file.readAll().split('\n')) {
            bool ok = false;
            const qint64 at = line.trimmed().toLongLong(&ok);
            if (ok)
                times << at;
        }
    }
    return times;
}

#ifndef Q_OS_WIN
// Starts a program in a session of its own (what stops this app's helpers doesn't reach it) and, when
// waitMs is given, waits that long for it to end. No Qt event loop: the window's thread is the one stuck.
bool run(const QStringList &command, int waitMs = 0) {
    if (command.isEmpty())
        return false;
    QList<QByteArray> bytes;
    for (const QString &part : command)
        bytes << part.toLocal8Bit();
    QList<char *> argv;
    for (QByteArray &part : bytes)
        argv << part.data();
    argv << nullptr;
    posix_spawnattr_t attributes;
    posix_spawnattr_init(&attributes);
#ifdef POSIX_SPAWN_SETSID
    posix_spawnattr_setflags(&attributes, POSIX_SPAWN_SETSID);
#endif
    pid_t pid = 0;
    const int failed = posix_spawn(&pid, argv.first(), nullptr, &attributes, argv.data(), environ);
    posix_spawnattr_destroy(&attributes);
    if (failed != 0)
        return false;
    for (int waited = 0; waited < waitMs; waited += 100) {
        int status = 0;
        if (waitpid(pid, &status, WNOHANG) != 0)
            return true;
        usleep(100 * 1000);
    }
    if (waitMs > 0) {   // it took too long: the report goes without it
        kill(pid, SIGKILL);
        waitpid(pid, nullptr, 0);
        return false;
    }
    return true;
}
#endif

}  // namespace

HangWatchdog::HangWatchdog(const Options &options, QObject *parent) : QObject(parent), m_options(options) {
    m_options.probeMs = std::max(10, m_options.probeMs);
    m_options.limitMs = std::max(m_options.probeMs * 2, m_options.limitMs);
}

HangWatchdog::~HangWatchdog() {
    {
        std::lock_guard<std::mutex> lock(m_mutex);
        m_stop = true;
    }
    m_wake.notify_all();
    if (m_thread.joinable())
        m_thread.join();
}

void HangWatchdog::start() {
    if (!m_thread.joinable())
        m_thread = std::thread([this] { watch(); });
}

void HangWatchdog::setConversation(const QString &id) {
    std::lock_guard<std::mutex> lock(m_mutex);
    m_conversation = id;
}

QString HangWatchdog::lastReport() const {
    std::lock_guard<std::mutex> lock(m_mutex);
    return m_lastReport;
}

bool HangWatchdog::wanted(const QString &environment, const QString &kitEnv, bool byDefault) {
    for (const QString &value : {environment, kitEnv}) {
        const QString word = value.trimmed().toLower();
        if (word == "on" || word == "1" || word == "yes" || word == "true")
            return true;
        if (word == "off" || word == "0" || word == "no" || word == "false")
            return false;
    }
    return byDefault;
}

int HangWatchdog::limitMs(const QString &environment, const QString &kitEnv) {
    for (const QString &value : {environment, kitEnv}) {
        bool ok = false;
        const int seconds = value.trimmed().toInt(&ok);
        if (ok && seconds >= 10 && seconds <= 3600)
            return seconds * 1000;
    }
    return 60000;
}

bool HangWatchdog::mayRestart(const QList<qint64> &earlierMs, qint64 nowMs) {
    int recent = 0;
    for (qint64 at : earlierMs)
        if (at <= nowMs && nowMs - at < kRestartWindowMs)
            ++recent;
    return recent < kRestarts;
}

QStringList HangWatchdog::relaunchCommand(const QString &executable) {
    if (executable.isEmpty())
        return {};
#ifdef Q_OS_MACOS
    // Jarvis Chat.app/Contents/MacOS/jarvis-chat: the bundle, opened the way the Dock opens it.
    const int inBundle = executable.indexOf(".app/Contents/MacOS/");
    if (inBundle > 0)
        return {"/usr/bin/open", "-n", executable.left(inBundle + 4)};
#endif
    return {executable};
}

HangWatchdog::Restart HangWatchdog::takeRestart(const QString &directory) {
    Restart restart;
    QFile file(restartFile(directory));
    if (!file.open(QIODevice::ReadOnly))
        return restart;
    restart.happened = true;
    restart.conversation = QString::fromUtf8(file.readAll()).trimmed();
    file.close();
    file.remove();
    return restart;
}

void HangWatchdog::leaveRestart(const QString &directory, const QString &conversation) {
    QDir().mkpath(directory);
    QFile file(restartFile(directory));
    if (file.open(QIODevice::WriteOnly | QIODevice::Truncate))
        file.write(conversation.toUtf8());
}

void HangWatchdog::watch() {
    using Clock = std::chrono::steady_clock;
    const auto probe = std::chrono::milliseconds(m_options.probeMs);
    const auto limit = std::chrono::milliseconds(m_options.limitMs);
    std::unique_lock<std::mutex> lock(m_mutex);
    Clock::time_point previous = Clock::now();
    Clock::time_point askedAt = previous;
    bool reported = false;   // this freeze is written down already (only when the app is left open)
    while (!m_stop) {
        m_wake.wait_for(lock, probe);
        if (m_stop)
            break;
        const Clock::time_point now = Clock::now();
        // This thread didn't run either (the computer slept, the process was stopped): that isn't a
        // freeze. The window gets its full time again.
        if (now - previous > probe * 5 + std::chrono::seconds(1))
            askedAt = now;
        previous = now;
        if (!m_asked.load()) {
            // Asked through the event queue, not a timer: macOS slows a hidden app's timers down, and
            // a slow timer is not a frozen window.
            m_asked.store(true);
            askedAt = now;
            reported = false;
            QMetaObject::invokeMethod(this, [this] { m_asked.store(false); }, Qt::QueuedConnection);
            continue;
        }
        if (reported || now - askedAt < limit)
            continue;
        lock.unlock();
        frozen();
        lock.lock();
        if (m_options.act)
            return;   // it couldn't be restarted: one report is enough
        reported = true;
    }
}

// On the watching thread, with the window's thread stuck: nothing here may wait for it.
void HangWatchdog::frozen() {
    const QString directory = m_options.directory;
    QDir().mkpath(directory);
    const QDateTime now = QDateTime::currentDateTime();
    const QString report = directory + "/freeze-" + now.toString("yyyyMMdd-HHmmss") + ".txt";
    QString conversation;
    {
        std::lock_guard<std::mutex> lock(m_mutex);
        conversation = m_conversation;
        m_lastReport = report;
    }
    append(report, QStringLiteral("Jarvis Chat %1 stopped answering for %2 seconds.\nWhen: %3\nSystem: %4\n"
                                  "Chat on screen: %5\n\n")
                       .arg(QCoreApplication::applicationVersion())
                       .arg(m_options.limitMs / 1000)
                       .arg(now.toString(Qt::ISODate), QSysInfo::prettyProductName(),
                            conversation.isEmpty() ? QStringLiteral("(none)") : conversation));
#ifdef Q_OS_MACOS
    if (m_options.sample) {
        // Where every thread is: what says why it froze.
        const QString stacks = report + ".stacks";
        // (a few seconds as a rule; given up on after fifteen, so a Mac that can't sample still gets its app back)
        run({"/usr/bin/sample", QString::number(QCoreApplication::applicationPid()), "2", "-file", stacks}, 15000);
        QFile file(stacks);
        if (file.open(QIODevice::ReadOnly))
            append(report, QString::fromUtf8(file.readAll()));
        file.close();
        file.remove();
    }
#endif
    // The newest few are kept.
    QDir folder(directory);
    const QStringList reports = folder.entryList({"freeze-*.txt"}, QDir::Files, QDir::Name);
    for (int i = 0; i < reports.size() - kReportsKept; ++i)
        folder.remove(reports.at(i));
    m_freezes.fetch_add(1);
    if (!m_options.act)
        return;

#ifdef Q_OS_WIN
    append(report, QStringLiteral("\nNot restarted: this build only reports on Windows.\n"));
#else
    const qint64 nowMs = now.toMSecsSinceEpoch();
    QList<qint64> restarts = earlierRestarts(directory);
    if (!mayRestart(restarts, nowMs)) {
        append(report, QStringLiteral("\nNot restarted: it had already been restarted %1 times in the last "
                                      "fifteen minutes.\n").arg(kRestarts));
        return;
    }
    restarts << nowMs;
    while (restarts.size() > 20)
        restarts.removeFirst();
    QString log;
    for (qint64 at : std::as_const(restarts))
        log += QString::number(at) + "\n";
    {   // (closed here: the app ends below without unwinding, and what a file still held would be lost)
        QFile times(restartsLog(directory));
        if (times.open(QIODevice::WriteOnly | QIODevice::Truncate))
            times.write(log.toUtf8());
    }
    leaveRestart(directory, conversation);
    // The app is opened again by a small shell that waits for this one to be gone: a second window
    // started while this one is still here would only hand over to it and stop.
    if (!m_options.relaunch.isEmpty()) {
        QStringList command{"/bin/sh", "-c",
                            "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; exec \"$@\"",
                            QString::number(QCoreApplication::applicationPid())};
        command << m_options.relaunch;
        if (!run(command))
            append(report, QStringLiteral("\nIt couldn't be opened again: open Jarvis Chat yourself.\n"));
    }
    // The replies being written were started by this app and nobody is left to read them: they are
    // asked to stop (Claude Code keeps its session, so the chat carries on from there). Only when this
    // app leads its own process group, so nothing that started it is touched.
    if (getpgrp() == getpid()) {
        std::signal(SIGTERM, SIG_IGN);
        kill(0, SIGTERM);
        usleep(800 * 1000);
    }
    _exit(75);
#endif
}
