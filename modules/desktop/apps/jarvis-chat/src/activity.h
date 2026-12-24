#pragma once

#include <QDate>
#include <QDateTime>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Where the timeline reads from. Tests point every path at a temp directory.
struct ActivityPaths {
    QString state;          // ~/.local/state/jarvis: told.tsv (everything jarvis-tell announced)
    QString share;          // ~/.local/share/jarvis: jobs/<id>/job.json + result.md, night/<date>.md
    QString briefs;         // the briefs folder: <date>.md and <date>-eod.md
    QString conversations;  // this app's chats
    QString seenFile;       // when the notification centre was last read
    QString jobs;           // jarvis-jobs, which marks a running job whose process has gone as lost; empty: nobody asks it

    static ActivityPaths defaults(const QString &briefs, const QString &conversations);
};

// One feed of what happened, for the timeline (quest log), the notification
// centre, toasts and the HUD. Everything comes from files Jarvis already
// writes: agent runs and jobs, jarvis-tell's history (merges, reviews,
// conflicts, re-checks, roll-ups, alerts), briefs, night reports and chats.
// Polled every few seconds; only changed files are read again.
//
// An entry: {id, kind, group, status, time (ms), title, detail, meta,
// action: {type: job|file|url|chat|none, target}}.
//   group: chats, runs, prs, alerts, briefs
//   status: running, good, bad, warn, info
class Activity : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY itemsChanged)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY itemsChanged)
    Q_PROPERTY(QVariantMap counts READ counts NOTIFY itemsChanged)
    Q_PROPERTY(int running READ running NOTIFY itemsChanged)
    Q_PROPERTY(int doneToday READ doneToday NOTIFY itemsChanged)
    Q_PROPERTY(int failedToday READ failedToday NOTIFY itemsChanged)
    Q_PROPERTY(QVariantList notifications READ notifications NOTIFY notificationsChanged)
    Q_PROPERTY(int unread READ unread NOTIFY notificationsChanged)
    // "Since you were last here": what happened since the app was last used
    // (see recapFor), for the start screen.
    Q_PROPERTY(QVariantMap recap READ recap NOTIFY itemsChanged)
    // Entries marked reviewed in the inspector: they leave the recap.
    Q_PROPERTY(QStringList reviewed READ reviewedList NOTIFY itemsChanged)

public:
    explicit Activity(const ActivityPaths &paths, QObject *parent = nullptr);

    bool available() const;
    QVariantList items() const { return m_view; }
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    QString query() const { return m_query; }
    void setQuery(const QString &query);
    QVariantMap counts() const { return m_counts; }
    int running() const;
    int doneToday() const;
    int failedToday() const;
    QVariantList notifications() const;
    int unread() const;
    QVariantMap recap() const;

    // Reads everything that changed and announces what's new since last time.
    Q_INVOKABLE void poll();
    // The chats changed (a reply came in); read them again.
    Q_INVOKABLE void reloadChats();
    Q_INVOKABLE void markAllRead();
    // The app is in use now: the next start's recap begins here. Called
    // while the window is active and when it closes.
    Q_INVOKABLE void markVisited();
    // "Mark reviewed" (or undo it) for an entry: remembered with the seen file.
    Q_INVOKABLE void setReviewed(const QString &id, bool reviewed);
    QStringList reviewedList() const { return QStringList(m_reviewed.begin(), m_reviewed.end()); }
    // "Got it": the recap starts over from now.
    Q_INVOKABLE void dismissRecap();
    // An entry by id (for the inspector), or an empty map.
    Q_INVOKABLE QVariantMap entry(const QString &id) const;
    // A job's report (result.md), for the reader.
    Q_INVOKABLE QString jobReport(const QString &id) const;
    // Where that report is ("" when there's none), to attach it to a chat.
    Q_INVOKABLE QString jobReportPath(const QString &id) const;
    // Entries matching a query, best first: each needs a "label" (and may
    // have "hint", also searched). For the command palette.
    Q_INVOKABLE QVariantList rank(const QVariantList &entries, const QString &query, int limit = 40) const;

    // ---- logic, exposed for tests ----
    static QList<QVariantMap> parseTold(const QByteArray &tsv);
    // A job's task without the launcher's preamble ("Backlog item from
    // /path/BACKLOG.md (Atilia), started by Kim with one click: …"), so
    // titles start with what the run is actually about.
    static QString cleanTask(const QString &task);
    static QVariantMap toldEntry(const QDateTime &time, const QString &key, const QString &line);
    static QVariantMap jobEntry(const QByteArray &json, bool hasReport);
    // The entries for a filter and search, newest first, with a {header: true,
    // day: "yyyy-MM-dd"} row before each day.
    static QVariantList grouped(const QList<QVariantMap> &entries, const QString &filter, const QString &query);
    // A toast for an entry that just appeared or changed (empty when it isn't
    // worth one). previousStatus is "" for an entry seen for the first time.
    static QVariantMap notificationFor(const QVariantMap &entry, const QString &previousStatus);
    // How well query matches text: -1 for no match, higher is better.
    static int fuzzyScore(const QString &query, const QString &text);
    static QString plainSnippet(const QString &markdown, int length = 160);
    // What happened after since (ms): {since, total, done, failed, merged,
    // attention, running: [entries], items: [up to limit entries, newest
    // first]}. Chats and roll-ups aren't news; running runs are listed
    // whenever they started.
    // Also `rows`: the news grouped by project (an entry's meta), one row
    // per project with its counts and its loudest, newest entry; entries
    // without a project get a row each. Reviewed ids are left out.
    static QVariantMap recapFor(const QList<QVariantMap> &entries, qint64 since, int limit = 6,
                                const QSet<QString> &reviewed = {});

signals:
    void itemsChanged();
    void notificationsChanged();
    // A live event for a toast (see notificationFor).
    void notify(const QVariantMap &notification);

private:
    void readTold(bool announce);
    void readJobs(bool announce);
    void reapJobs();
    void readBriefs();
    void readChats();
    void rebuild();
    void addNotification(const QVariantMap &notification, bool announce);
    void loadSeen();
    void saveSeen();

    ActivityPaths m_paths;
    QString m_filter = "all";
    QString m_query;
    QVariantList m_view;
    QVariantMap m_counts;

    // Sources, each kept separately and merged in rebuild().
    QList<QVariantMap> m_told;
    qint64 m_toldSize = -1;
    QHash<QString, QVariantMap> m_jobs;          // job id → entry
    QHash<QString, qint64> m_jobStamps;          // job.json path → mtime
    QList<QVariantMap> m_briefs;
    QList<QVariantMap> m_chats;
    QList<QVariantMap> m_all;

    QList<QVariantMap> m_notifications;          // newest first
    qint64 m_seen = 0;                           // ms: read up to here
    QSet<QString> m_reviewed;
    qint64 m_visited = 0;                        // ms: the app was last in use
    qint64 m_since = 0;                          // ms: this session's recap starts here
    bool m_started = false;
    QTimer m_poll;
    int m_tick = 0;
};
