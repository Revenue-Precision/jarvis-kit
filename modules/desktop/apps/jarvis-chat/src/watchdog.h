#pragma once

// A window that has stopped answering can't say so, and nothing it was doing carries on: replies stop
// arriving, because the same thread reads them. This watches from a thread of its own. Every couple of
// seconds it asks the window's thread to answer; when no answer comes for a minute it writes down where
// the app was stuck (a report in <data>/freezes, on a Mac with every thread's stack), then closes the
// app and opens it again on the chat it had open.
//
// On by default on a Mac, where the freezes were seen; elsewhere JARVIS_CHAT_WATCHDOG=on (kit.env or the
// environment) switches it on, and =off switches it off anywhere.

#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <thread>

class HangWatchdog : public QObject {
    Q_OBJECT

public:
    struct Options {
        int limitMs = 60000;    // how long the window may go without answering
        int probeMs = 2000;     // how often it is asked
        QString directory;      // the reports, and what the next start reads
        QStringList relaunch;   // the program and arguments that open the app again (empty: it is only closed)
        bool sample = true;     // a Mac: every thread's stack goes in the report (takes a few seconds)
        bool act = true;        // false (tests): the report is written and the process is left alone
    };

    explicit HangWatchdog(const Options &options, QObject *parent = nullptr);
    ~HangWatchdog() override;

    void start();
    // The chat on screen (called on the window's thread): where the next start comes back to.
    void setConversation(const QString &id);
    // Freezes seen since start() (more than one only when act is false).
    int freezes() const { return m_freezes.load(); }
    QString lastReport() const;

    // JARVIS_CHAT_WATCHDOG: on or off from the environment, else from kit.env, else this system's default.
    static bool wanted(const QString &environment, const QString &kitEnv, bool byDefault);
    // JARVIS_CHAT_WATCHDOG_SECONDS, the same way: 10 seconds to an hour, else a minute.
    static int limitMs(const QString &environment, const QString &kitEnv);
    // A window that freezes as it opens isn't restarted for ever: three restarts in fifteen minutes, then no more.
    static bool mayRestart(const QList<qint64> &earlierMs, qint64 nowMs);
    // What opens the app again: on a Mac the bundle through open, elsewhere the program itself.
    static QStringList relaunchCommand(const QString &executable);

    // What a start finds when the one before it froze and was restarted. Read once: it is cleared.
    struct Restart {
        bool happened = false;
        QString conversation;   // the chat that was open (empty: a new chat, or one of the views)
    };
    static Restart takeRestart(const QString &directory);
    static void leaveRestart(const QString &directory, const QString &conversation);

private:
    void watch();
    void frozen();

    Options m_options;
    std::thread m_thread;
    mutable std::mutex m_mutex;
    std::condition_variable m_wake;
    bool m_stop = false;
    QString m_conversation;
    QString m_lastReport;
    std::atomic<bool> m_asked{false};
    std::atomic<int> m_freezes{0};
};
