#include "activity.h"
#include "platform.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <algorithm>

namespace {
constexpr int kPollMs = 5000;
constexpr int kJobsScanned = 150;
constexpr int kDays = 30;             // how far back the timeline goes
constexpr int kNotificationDays = 2;  // how far back the centre starts
constexpr int kMaxNotifications = 120;
constexpr int kMaxShown = 500;

QByteArray readAll(const QString &path, qint64 limit = -1) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return limit > 0 ? file.read(limit) : file.readAll();
}

QString tr(const char *text) {
    return QObject::tr(text);
}

// "owner/repo#12" (with anything after it) → its pull request page.
QString pullUrl(const QString &ref) {
    static const QRegularExpression pattern("^([\\w.-]+/[\\w.-]+)#(\\d+)");
    const auto match = pattern.match(ref);
    return match.hasMatch() ? QString("https://github.com/%1/pull/%2").arg(match.captured(1), match.captured(2))
                            : QString();
}

// GitHub PR links read as "repo #12" in a title.
QString shortenLinks(QString text) {
    static const QRegularExpression pull("https://github\\.com/[\\w.-]+/([\\w.-]+)/pull/(\\d+)");
    return text.replace(pull, "\\1 #\\2");
}

// A line split into a short title and the rest: at the first ": " when what
// comes before it is short, else after the first sentence.
QPair<QString, QString> splitLine(const QString &line, int titleLimit = 70) {
    const QString text = line.simplified();
    const int colon = text.indexOf(": ");
    if (colon > 0 && colon <= titleLimit)
        return {text.left(colon), text.mid(colon + 2)};
    const int stop = text.indexOf(". ");
    if (stop > 0 && stop <= titleLimit + 30)
        return {text.left(stop + 1), text.mid(stop + 2)};
    if (text.size() <= titleLimit + 30)
        return {text, {}};
    int cut = text.lastIndexOf(' ', titleLimit + 30);
    if (cut < titleLimit / 2)
        cut = titleLimit + 30;
    return {text.left(cut) + "…", text.mid(cut).trimmed()};
}

QVariantMap action(const QString &type, const QString &target) {
    return QVariantMap{{"type", type}, {"target", target}};
}

qint64 isoMs(const QString &iso) {
    QDateTime time = QDateTime::fromString(iso, Qt::ISODate);
    return time.isValid() ? time.toMSecsSinceEpoch() : 0;
}
}

ActivityPaths ActivityPaths::defaults(const QString &briefs, const QString &conversations) {
    ActivityPaths paths;
    const QString home = QDir::homePath();
    paths.state = home + "/.local/state/jarvis";
    paths.share = home + "/.local/share/jarvis";
    paths.briefs = briefs;
    paths.conversations = conversations;
    paths.seenFile = home + "/.config/jarvis-chat/notifications.json";
    paths.jobs = home + "/.local/bin/jarvis-jobs";
    return paths;
}

Activity::Activity(const ActivityPaths &paths, QObject *parent) : QObject(parent), m_paths(paths) {
    loadSeen();
    poll();
    m_poll.setInterval(kPollMs);
    connect(&m_poll, &QTimer::timeout, this, &Activity::poll);
    m_poll.start();
}

bool Activity::available() const {
    return QFileInfo::exists(m_paths.state + "/told.tsv") || QFileInfo::exists(m_paths.share + "/jobs");
}

// ---- reading ----

QList<QVariantMap> Activity::parseTold(const QByteArray &tsv) {
    QList<QVariantMap> list;
    for (const QByteArray &raw : tsv.split('\n')) {
        const QList<QByteArray> parts = raw.split('\t');
        if (parts.size() < 3)
            continue;
        const QDateTime time = QDateTime::fromString(QString::fromUtf8(parts[0]).trimmed(), "yyyy-MM-dd HH:mm");
        if (!time.isValid())
            continue;
        const QString line = QString::fromUtf8(parts.mid(2).join(' ')).trimmed();
        const QVariantMap entry = toldEntry(time, QString::fromUtf8(parts[1]).trimmed(), line);
        if (!entry.isEmpty())
            list.append(entry);
    }
    return list;
}

QVariantMap Activity::toldEntry(const QDateTime &time, const QString &key, const QString &line) {
    if (key.isEmpty() || line.isEmpty())
        return {};
    const QString type = key.section(':', 0, 0);
    const QString rest = key.section(':', 1);
    const auto [title, detail] = splitLine(shortenLinks(line));
    QVariantMap entry{{"id", QString("told:%1@%2").arg(key).arg(time.toSecsSinceEpoch())},
                      {"time", time.toMSecsSinceEpoch()},
                      {"title", title},
                      {"detail", detail},
                      {"meta", QString()},
                      {"action", action("none", {})}};
    auto set = [&](const QString &kind, const QString &group, const QString &status) {
        entry.insert("kind", kind);
        entry.insert("group", group);
        entry.insert("status", status);
    };
    if (type == "agent-done") {
        set("run", "runs", "good");
        entry.insert("job", rest);
        entry.insert("action", action("job", rest));
    } else if (type == "merged") {
        set("merged", "prs", "good");
        entry.insert("action", action("url", pullUrl(rest)));
    } else if (type == "review") {
        set("review", "prs", "warn");
        entry.insert("action", action("url", pullUrl(rest)));
    } else if (type == "conflict") {
        set("conflict", "prs", "warn");
        entry.insert("action", action("url", pullUrl(rest)));
    } else if (type == "recheck") {
        set("recheck", "runs", "info");
        const QString url = rest.section(':', 0, 1);  // https://…/pull/N, before the ":days"
        if (url.startsWith("https://"))
            entry.insert("action", action("url", url));
    } else if (type == "rollup") {
        set("rollup", "runs", "info");
    } else if (type.endsWith("-fail") || type == "crash") {
        set("alert", "alerts", "bad");
    } else {
        set("alert", "alerts", "warn");
    }
    // A report path in the line opens in the reader.
    static const QRegularExpression file("(/[\\w./-]+\\.md)\\b");
    const auto match = file.match(line);
    if (match.hasMatch() && entry.value("action").toMap().value("type") == "none")
        entry.insert("action", action("file", match.captured(1)));
    return entry;
}

QVariantMap Activity::jobEntry(const QByteArray &json, bool hasReport) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    const QString id = o.value("id").toString();
    if (id.isEmpty())
        return {};
    const QString state = o.value("status").toString();
    const QString status = state == "running" ? "running"
                         : state == "done" ? "good"
                         : state == "failed" || state == "lost" ? "bad"
                         : "info";  // cancelled, stopped
    QString task = shortenLinks(o.value("task").toString().simplified());
    QString agent = o.value("source").toString();
    const int colon = task.indexOf(": ");
    if (colon > 0 && colon <= 40) {
        agent = task.left(colon);
        task = task.mid(colon + 2);
    }
    task = cleanTask(task);
    // Titles are plain text: no **bold** or `code` marks.
    task.remove(QStringLiteral("**")).remove(QChar('`'));
    // The first sentence (ignoring the full stop in "e.g." and decimals), cut
    // at a word if it's long.
    QString title = task;
    static const QRegularExpression sentence("[.!?](\\s|$)");
    const auto end = sentence.match(task, 20);
    if (end.hasMatch())
        title = task.left(end.capturedStart() + 1);
    if (title.size() > 140) {
        const int cut = title.lastIndexOf(' ', 136);
        title = title.left(cut > 80 ? cut : 136) + "…";
    }
    const qint64 started = isoMs(o.value("started").toString());
    const qint64 finished = isoMs(o.value("finished").toString());
    QString detail = o.value("spoken").toString().simplified();
    if (detail.isEmpty())
        detail = status == "running" ? tr("Working on it…") : status == "bad" ? tr("It stopped without a report.") : QString();
    return QVariantMap{{"id", "job:" + id},
                       {"job", id},
                       {"kind", "run"},
                       {"group", "runs"},
                       {"status", status},
                       {"time", status == "running" || finished == 0 ? started : finished},
                       {"started", started},
                       {"title", title},
                       {"detail", detail},
                       {"meta", agent},
                       {"task", o.value("task").toString()},
                       {"hasReport", hasReport},
                       {"action", action("job", id)}};
}

void Activity::readTold(bool announce) {
    const QString path = m_paths.state + "/told.tsv";
    const qint64 size = QFileInfo(path).size();
    if (size == m_toldSize)
        return;
    const QList<QVariantMap> fresh = parseTold(readAll(path));
    if (announce && m_toldSize >= 0) {
        // Lines added since the last read (the file only grows; a shorter
        // file was rotated, so nothing is announced).
        QSet<QString> known;
        for (const auto &e : m_told)
            known.insert(e.value("id").toString());
        if (size > m_toldSize)
            for (const auto &e : fresh)
                if (!known.contains(e.value("id").toString())) {
                    // A finished agent run is announced from its job.
                    if (e.value("kind") == "run" && m_jobs.contains("job:" + e.value("job").toString()))
                        continue;
                    addNotification(notificationFor(e, {}), true);
                }
    }
    m_told = fresh;
    m_toldSize = size;
}

void Activity::readJobs(bool announce) {
    QDir dir(m_paths.share + "/jobs");
    const QStringList names = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed);
    for (const QString &name : names.mid(0, kJobsScanned)) {
        const QString file = dir.filePath(name + "/job.json");
        const QFileInfo info(file);
        const qint64 stamp = info.exists() ? info.lastModified().toMSecsSinceEpoch() : -1;
        if (stamp < 0 || m_jobStamps.value(file, -2) == stamp)
            continue;
        m_jobStamps.insert(file, stamp);
        const QVariantMap entry = jobEntry(readAll(file), QFileInfo(dir.filePath(name + "/result.md")).size() > 0);
        if (entry.isEmpty())
            continue;
        const QString id = entry.value("id").toString();
        const QString previous = m_jobs.contains(id) ? m_jobs.value(id).value("status").toString() : QString();
        m_jobs.insert(id, entry);
        // One found lost long after it died is in the timeline at its own time, not announced as today's news.
        const qint64 recent = QDateTime::currentDateTime().addDays(-kNotificationDays).toMSecsSinceEpoch();
        if (announce && previous != entry.value("status").toString()
            && (entry.value("status") != "bad" || entry.value("time").toLongLong() >= recent))
            addNotification(notificationFor(entry, previous), true);
    }
}

void Activity::reapJobs() {
    // job.json says "running" until the job itself writes how it ended. One that was killed never does; jarvis-jobs
    // knows (its process is gone, or the number is another program's by now) and writes it down, and the next poll reads it.
    if (running() > 0 && !m_paths.jobs.isEmpty() && Platform::isProgram(m_paths.jobs))
        Platform::startDetached(m_paths.jobs, {"reap"}, QDir::homePath());
}

void Activity::readBriefs() {
    QList<QVariantMap> list;
    static const QRegularExpression briefName("^(\\d{4}-\\d{2}-\\d{2})(-eod)?\\.md$");
    const qint64 since = QDateTime::currentDateTime().addDays(-kDays).toMSecsSinceEpoch();
    auto add = [&](const QString &folder, const QString &file, const QString &title, const QString &kind) {
        const QString path = folder + "/" + file;
        const QFileInfo info(path);
        const qint64 time = info.lastModified().toMSecsSinceEpoch();
        if (time < since)
            return;
        list.append(QVariantMap{{"id", kind + ":" + file},
                                {"kind", kind},
                                {"group", "briefs"},
                                {"status", "info"},
                                {"time", time},
                                {"title", title},
                                {"detail", plainSnippet(QString::fromUtf8(readAll(path, 6000)))},
                                {"meta", QString()},
                                {"action", action("file", path)}});
    };
    for (const QString &file : QDir(m_paths.briefs).entryList({"*.md"}, QDir::Files)) {
        const auto match = briefName.match(file);
        if (match.hasMatch())
            add(m_paths.briefs, file, match.capturedLength(2) ? tr("Day wrap") : tr("Morning brief"), "brief");
    }
    const QString night = m_paths.share + "/night";
    for (const QString &file : QDir(night).entryList({"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md"}, QDir::Files))
        add(night, file, tr("Night shift report"), "night");

    // A brief that wasn't there before gets a toast.
    if (m_started) {
        QSet<QString> known;
        for (const auto &e : m_briefs)
            known.insert(e.value("id").toString());
        for (const auto &e : list)
            if (!known.contains(e.value("id").toString()))
                addNotification(notificationFor(e, {}), true);
    }
    m_briefs = list;
}

void Activity::readChats() {
    m_chats.clear();
    const qint64 since = QDateTime::currentDateTime().addDays(-kDays).toMSecsSinceEpoch();
    const QDir dir(m_paths.conversations);
    for (const QString &name : dir.entryList({"*.json"}, QDir::Files)) {
        if (QFileInfo(dir.filePath(name)).lastModified().toMSecsSinceEpoch() < since)
            continue;
        const QJsonObject c = QJsonDocument::fromJson(readAll(dir.filePath(name))).object();
        const QString id = c.value("id").toString();
        if (id.isEmpty())
            continue;
        QString reply;
        for (const auto &value : c.value("entries").toArray()) {
            const QJsonObject e = value.toObject();
            if (e.value("kind").toString() == "text" && !e.value("text").toString().trimmed().isEmpty())
                reply = e.value("text").toString();
        }
        m_chats.append(QVariantMap{{"id", "chat:" + id},
                                   {"kind", "chat"},
                                   {"group", "chats"},
                                   {"status", "info"},
                                   {"time", c.value("updated").toInteger()},
                                   {"title", c.value("title").toString()},
                                   {"detail", reply.isEmpty() ? QString() : plainSnippet(reply)},
                                   {"meta", tr("Chat")},
                                   {"action", action("chat", id)}});
    }
}

void Activity::reloadChats() {
    readChats();
    rebuild();
}

void Activity::poll() {
    const bool announce = m_started;
    const qint64 toldBefore = m_toldSize;
    const auto jobsBefore = m_jobStamps;
    readJobs(announce);
    readTold(announce);
    bool changed = toldBefore != m_toldSize || jobsBefore != m_jobStamps;
    // Briefs and chats change rarely: every minute (chats also on reloadChats()).
    if (m_tick++ % 12 == 0) {
        reapJobs();
        readBriefs();
        if (!m_started)
            readChats();
        changed = true;
    }
    if (!m_started) {
        // The notification centre starts with the last two days, nothing toasted.
        const qint64 since = QDateTime::currentDateTime().addDays(-kNotificationDays).toMSecsSinceEpoch();
        QList<QVariantMap> recent;
        for (const auto &e : m_jobs)
            recent.append(e);
        for (const auto &e : m_told)
            if (!(e.value("kind") == "run" && m_jobs.contains("job:" + e.value("job").toString())))
                recent.append(e);
        recent += m_briefs;
        for (const auto &e : recent) {
            if (e.value("time").toLongLong() < since)
                continue;
            const bool run = e.value("kind") == "run";
            QVariantMap n = notificationFor(e, run && e.value("status") != "running" ? "running" : QString());
            if (n.isEmpty())
                continue;
            n.insert("time", e.value("time"));
            addNotification(n, false);
        }
        std::sort(m_notifications.begin(), m_notifications.end(), [](const QVariantMap &a, const QVariantMap &b) {
            return a.value("time").toLongLong() > b.value("time").toLongLong();
        });
        m_started = true;
        emit notificationsChanged();
    }
    if (changed)
        rebuild();
}

void Activity::rebuild() {
    const qint64 since = QDateTime::currentDateTime().addDays(-kDays).toMSecsSinceEpoch();
    m_all.clear();
    for (const auto &e : m_jobs)
        if (e.value("time").toLongLong() >= since)
            m_all.append(e);
    for (const auto &e : m_told) {
        if (e.value("time").toLongLong() < since)
            continue;
        // The run's own entry (with its report) stands for "agent finished".
        if (e.value("kind") == "run" && m_jobs.contains("job:" + e.value("job").toString()))
            continue;
        m_all.append(e);
    }
    m_all += m_briefs;
    m_all += m_chats;

    QVariantMap counts{{"all", 0}, {"chats", 0}, {"runs", 0}, {"prs", 0}, {"alerts", 0}, {"briefs", 0}};
    for (const auto &e : m_all) {
        counts["all"] = counts["all"].toInt() + 1;
        const QString group = e.value("group").toString();
        counts[group] = counts[group].toInt() + 1;
    }
    m_counts = counts;
    m_view = grouped(m_all, m_filter, m_query);
    emit itemsChanged();
}

QVariantList Activity::grouped(const QList<QVariantMap> &entries, const QString &filter, const QString &query) {
    QList<QVariantMap> list;
    const QStringList words = query.simplified().split(' ', Qt::SkipEmptyParts);
    for (const auto &e : entries) {
        // "progress" is the timeline's own page; the feed behind it stays whole.
        if (filter != "all" && filter != "progress" && !filter.isEmpty() && e.value("group").toString() != filter)
            continue;
        if (!words.isEmpty()) {
            const QString haystack = e.value("title").toString() + "\n" + e.value("detail").toString() + "\n"
                                     + e.value("meta").toString();
            const bool all = std::all_of(words.begin(), words.end(), [&](const QString &w) {
                return haystack.contains(w, Qt::CaseInsensitive);
            });
            if (!all)
                continue;
        }
        list.append(e);
    }
    std::stable_sort(list.begin(), list.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return a.value("time").toLongLong() > b.value("time").toLongLong();
    });
    QVariantList out;
    QString day;
    for (const auto &e : list.mid(0, kMaxShown)) {
        const QString d = QDateTime::fromMSecsSinceEpoch(e.value("time").toLongLong()).toString("yyyy-MM-dd");
        if (d != day) {
            day = d;
            out.append(QVariantMap{{"header", true}, {"day", d}, {"id", "day:" + d}});
        }
        out.append(e);
    }
    return out;
}

// ---- filter and search ----

void Activity::setFilter(const QString &filter) {
    if (filter == m_filter)
        return;
    m_filter = filter;
    m_view = grouped(m_all, m_filter, m_query);
    emit itemsChanged();
}

void Activity::setQuery(const QString &query) {
    if (query == m_query)
        return;
    m_query = query;
    m_view = grouped(m_all, m_filter, m_query);
    emit itemsChanged();
}

// ---- HUD counts ----

int Activity::running() const {
    return std::count_if(m_jobs.begin(), m_jobs.end(), [](const QVariantMap &e) { return e.value("status") == "running"; });
}

int Activity::doneToday() const {
    const QDate today = QDate::currentDate();
    return std::count_if(m_jobs.begin(), m_jobs.end(), [&](const QVariantMap &e) {
        return e.value("status") == "good" && QDateTime::fromMSecsSinceEpoch(e.value("time").toLongLong()).date() == today;
    });
}

int Activity::failedToday() const {
    const QDate today = QDate::currentDate();
    return std::count_if(m_jobs.begin(), m_jobs.end(), [&](const QVariantMap &e) {
        return e.value("status") == "bad" && QDateTime::fromMSecsSinceEpoch(e.value("time").toLongLong()).date() == today;
    });
}

// ---- notifications ----

QVariantMap Activity::notificationFor(const QVariantMap &entry, const QString &previousStatus) {
    const QString kind = entry.value("kind").toString();
    const QString status = entry.value("status").toString();
    QString kicker, tone = "info";
    bool quiet = false;
    if (kind == "run") {
        if (status == "running" && previousStatus.isEmpty()) {
            kicker = tr("Run started");
            tone = "accent";
            quiet = true;
        } else if (status == "good") {
            kicker = tr("Run complete");
            tone = "good";
        } else if (status == "bad") {
            kicker = tr("Run failed");
            tone = "bad";
        } else if (status == "info" && previousStatus == "running") {
            kicker = tr("Run stopped");
            quiet = true;
        }
    } else if (kind == "merged") {
        kicker = tr("PR merged");
        tone = "good";
    } else if (kind == "review") {
        kicker = tr("Review flagged");
        tone = "warn";
    } else if (kind == "conflict") {
        kicker = tr("Conflict");
        tone = "warn";
    } else if (kind == "recheck") {
        kicker = tr("Re-check");
        quiet = true;
    } else if (kind == "alert") {
        kicker = tr("Heads up");
        tone = status == "bad" ? "bad" : "warn";
    } else if (kind == "brief" || kind == "night") {
        kicker = kind == "night" ? tr("Night report") : tr("Brief ready");
        quiet = true;
    }
    if (kicker.isEmpty())
        return {};
    QString title = entry.value("title").toString();
    const QString meta = entry.value("meta").toString();
    if (kind == "run" && !meta.isEmpty())
        title = meta + " · " + title;
    return QVariantMap{{"id", entry.value("id").toString() + ":" + status},
                       {"entry", entry.value("id")},
                       {"kicker", kicker},
                       {"tone", tone},
                       {"quiet", quiet},
                       {"title", title},
                       {"detail", entry.value("detail")},
                       {"action", entry.value("action")},
                       {"time", QDateTime::currentMSecsSinceEpoch()}};
}

void Activity::addNotification(const QVariantMap &notification, bool announce) {
    if (notification.isEmpty())
        return;
    for (const auto &n : m_notifications)
        if (n.value("id") == notification.value("id"))
            return;
    m_notifications.prepend(notification);
    while (m_notifications.size() > kMaxNotifications)
        m_notifications.removeLast();
    if (announce) {
        emit notificationsChanged();
        emit notify(notification);
    }
}

QVariantList Activity::notifications() const {
    QVariantList list;
    for (QVariantMap n : m_notifications) {
        n.insert("unread", n.value("time").toLongLong() > m_seen);
        list.append(n);
    }
    return list;
}

int Activity::unread() const {
    return std::count_if(m_notifications.begin(), m_notifications.end(),
                         [this](const QVariantMap &n) { return n.value("time").toLongLong() > m_seen; });
}

void Activity::markAllRead() {
    qint64 newest = QDateTime::currentMSecsSinceEpoch();
    for (const auto &n : m_notifications)
        newest = std::max(newest, n.value("time").toLongLong());
    m_seen = newest;
    saveSeen();
    emit notificationsChanged();
}

void Activity::markVisited() {
    m_visited = QDateTime::currentMSecsSinceEpoch();
    saveSeen();
}

void Activity::dismissRecap() {
    m_since = QDateTime::currentMSecsSinceEpoch();
    markVisited();
    emit itemsChanged();
}

void Activity::saveSeen() {
    QDir().mkpath(QFileInfo(m_paths.seenFile).absolutePath());
    QSaveFile file(m_paths.seenFile);
    if (file.open(QIODevice::WriteOnly)) {
        QJsonObject o{{"seen", m_seen}};
        if (m_visited > 0)
            o.insert("visited", m_visited);
        if (!m_reviewed.isEmpty())
            o.insert("reviewed", QJsonArray::fromStringList(reviewedList()));
        file.write(QJsonDocument(o).toJson());
        file.commit();
    }
}

void Activity::loadSeen() {
    const QJsonObject o = QJsonDocument::fromJson(readAll(m_paths.seenFile)).object();
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    // The first time, everything before now counts as read.
    m_seen = o.contains("seen") ? o.value("seen").toInteger() : now;
    // The recap covers the time away; the first time, the last day.
    m_visited = o.value("visited").toInteger(0);
    m_since = m_visited > 0 ? m_visited : now - 24 * 3600 * 1000LL;
    m_reviewed.clear();
    for (const auto &value : o.value("reviewed").toArray())
        m_reviewed.insert(value.toString());
}

void Activity::setReviewed(const QString &id, bool reviewed) {
    if (id.isEmpty() || m_reviewed.contains(id) == reviewed)
        return;
    if (reviewed)
        m_reviewed.insert(id);
    else
        m_reviewed.remove(id);
    // Keep the file small: only ids still in the feed.
    QSet<QString> known;
    for (const auto &e : m_all)
        known.insert(e.value("id").toString());
    m_reviewed.intersect(known);
    if (reviewed)
        m_reviewed.insert(id);
    saveSeen();
    emit itemsChanged();
}

QVariantMap Activity::recap() const {
    return recapFor(m_all, m_since, 6, m_reviewed);
}

QVariantMap Activity::entry(const QString &id) const {
    for (const auto &e : m_all)
        if (e.value("id").toString() == id)
            return e;
    return {};
}

QVariantMap Activity::recapFor(const QList<QVariantMap> &entries, qint64 since, int limit,
                               const QSet<QString> &reviewed) {
    QList<QVariantMap> news, running;
    int done = 0, failed = 0, merged = 0, attention = 0;
    for (const auto &e : entries) {
        const QString kind = e.value("kind").toString(), status = e.value("status").toString();
        if (reviewed.contains(e.value("id").toString()))
            continue;
        if (kind == "run" && status == "running") {
            running.append(e);
            continue;
        }
        if (e.value("time").toLongLong() <= since || kind == "chat" || kind == "rollup")
            continue;
        news.append(e);
        if (kind == "run" && status == "good") ++done;
        else if (kind == "run" && status == "bad") ++failed;
        else if (kind == "merged") ++merged;
        else if (status == "bad" || status == "warn") ++attention;
    }
    auto newestFirst = [](const QVariantMap &a, const QVariantMap &b) {
        return a.value("time").toLongLong() > b.value("time").toLongLong();
    };
    std::sort(news.begin(), news.end(), newestFirst);
    std::sort(running.begin(), running.end(), newestFirst);
    // Failures and things that need a look come first, then the rest.
    std::stable_sort(news.begin(), news.end(), [](const QVariantMap &a, const QVariantMap &b) {
        auto loud = [](const QVariantMap &e) {
            const QString s = e.value("status").toString();
            return s == "bad" || s == "warn";
        };
        return loud(a) && !loud(b);
    });
    QVariantList items, runningList;
    for (int i = 0; i < news.size() && i < limit; ++i)
        items.append(news[i]);
    for (const auto &e : running)
        runningList.append(e);

    // One row per project: running ones, then the news (already loud-first,
    // newest-first, so a group's first entry is the one to show).
    QList<QVariantMap> rows;
    QHash<QString, int> rowOf;
    auto rank = [](const QString &s) { return s == "bad" ? 3 : s == "warn" ? 2 : s == "running" ? 1 : 0; };
    auto add = [&](const QVariantMap &e) {
        const QString project = e.value("meta").toString();
        const QString kind = e.value("kind").toString(), status = e.value("status").toString();
        int at = project.isEmpty() ? -1 : rowOf.value(project, -1);
        if (at < 0) {
            rows.append({{"project", project}, {"entry", e}, {"count", 0}, {"running", 0}, {"done", 0},
                         {"failed", 0}, {"merged", 0}, {"attention", 0}, {"status", status},
                         {"time", e.value("time")}});
            at = rows.size() - 1;
            if (!project.isEmpty())
                rowOf.insert(project, at);
        }
        QVariantMap &row = rows[at];
        auto bump = [&row](const char *key) { row.insert(key, row.value(key).toInt() + 1); };
        bump("count");
        if (status == "running") bump("running");
        else if (kind == "run" && status == "good") bump("done");
        else if (kind == "run" && status == "bad") bump("failed");
        else if (kind == "merged") bump("merged");
        else if (status == "bad" || status == "warn") bump("attention");
        if (rank(status) > rank(row.value("status").toString())) {
            row.insert("status", status);
            row.insert("entry", e);
        }
        if (e.value("time").toLongLong() > row.value("time").toLongLong())
            row.insert("time", e.value("time"));
    };
    for (const auto &e : running) add(e);
    for (const auto &e : news) add(e);
    std::stable_sort(rows.begin(), rows.end(), [&rank](const QVariantMap &a, const QVariantMap &b) {
        const int ra = rank(a.value("status").toString()), rb = rank(b.value("status").toString());
        if (ra != rb) return ra > rb;
        return a.value("time").toLongLong() > b.value("time").toLongLong();
    });
    QVariantList rowList;
    for (int i = 0; i < rows.size() && i < limit; ++i)
        rowList.append(rows[i]);

    return {{"since", since}, {"total", int(news.size())}, {"done", done}, {"failed", failed},
            {"merged", merged}, {"attention", attention}, {"running", runningList}, {"items", items},
            {"rows", rowList}, {"projects", int(rows.size())}};
}

QString Activity::jobReportPath(const QString &id) const {
    static const QRegularExpression safe("^[A-Za-z0-9_.-]{1,80}$");
    if (!safe.match(id).hasMatch() || id.startsWith('.'))
        return {};
    const QString path = m_paths.share + "/jobs/" + id + "/result.md";
    return QFileInfo::exists(path) ? path : QString();
}

QString Activity::jobReport(const QString &id) const {
    static const QRegularExpression safe("^[A-Za-z0-9_.-]{1,80}$");
    if (!safe.match(id).hasMatch() || id.startsWith('.'))
        return {};
    return QString::fromUtf8(readAll(m_paths.share + "/jobs/" + id + "/result.md"));
}

// ---- text ----

QString Activity::plainSnippet(const QString &markdown, int length) {
    QStringList kept;
    int size = 0;
    for (QString line : markdown.split('\n')) {
        line = line.trimmed();
        if (line.isEmpty() || line.startsWith('#') || line.startsWith("---") || line.startsWith("```")
            || line.startsWith('|'))
            continue;
        line.remove(QRegularExpression("^([-*>]|\\d+\\.)\\s+"));
        line.remove(QRegularExpression("[*_`]"));
        line.replace(QRegularExpression("\\[([^\\]]*)\\]\\([^)]*\\)"), "\\1");
        kept << line;
        size += line.size();
        if (size >= length)
            break;
    }
    QString text = kept.join(' ').simplified();
    if (text.size() > length) {
        int cut = text.lastIndexOf(' ', length);
        text = text.left(cut > length / 2 ? cut : length) + "…";
    }
    return text;
}

int Activity::fuzzyScore(const QString &rawQuery, const QString &rawText) {
    const QString query = rawQuery.simplified().toLower();
    if (query.isEmpty())
        return 0;
    const QString text = rawText.toLower();
    if (text.isEmpty())
        return -1;
    int score = 0, from = 0, previous = -2;
    for (const QChar c : query) {
        if (c == ' ')
            continue;
        const int at = text.indexOf(c, from);
        if (at < 0)
            return -1;
        if (at == 0 || !text.at(at - 1).isLetterOrNumber())
            score += 10;  // the start of a word
        if (at == previous + 1)
            score += 6;   // right after the last match
        score -= std::min(at - from, 8);
        previous = at;
        from = at + 1;
    }
    if (text.startsWith(query))
        score += 25;
    else if (text.contains(query))
        score += 12;
    return std::max(0, score + 40 - int(text.size()) / 4);
}

QString Activity::cleanTask(const QString &task) {
    static const QRegularExpression preamble(
        QStringLiteral("^(.{1,200}?),\\s+started\\s+(?:by|automatically)(?:[^:.]|[:.](?!\\s)){0,80}[:.](?:\\s+|$)"));
    const auto m = preamble.match(task);
    if (!m.hasMatch())
        return task;
    QString lead = m.captured(1).trimmed();
    const QString rest = task.mid(m.capturedEnd()).trimmed();
    // "Backlog item from /path (Project)" says nothing the meta doesn't.
    static const QRegularExpression boilerplate(QStringLiteral("^\\w+(?: \\w+)? (?:item )?from [~/]"));
    if (boilerplate.match(lead).hasMatch() || lead.isEmpty())
        return rest.isEmpty() ? task : rest;
    if (rest.isEmpty())
        return lead;
    if (!lead.endsWith('.') && !lead.endsWith('!') && !lead.endsWith('?'))
        lead += '.';
    return lead + ' ' + rest;
}

QVariantList Activity::rank(const QVariantList &entries, const QString &query, int limit) const {
    if (query.trimmed().isEmpty())
        return entries.mid(0, limit);
    QList<QPair<int, QVariant>> scored;
    for (const auto &value : entries) {
        const QVariantMap entry = value.toMap();
        int best = fuzzyScore(query, entry.value("label").toString());
        const int hint = fuzzyScore(query, entry.value("hint").toString());
        if (hint >= 0)
            best = std::max(best, hint - 10);
        if (best >= 0)
            scored.append({best, value});
    }
    std::stable_sort(scored.begin(), scored.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QVariantList out;
    for (const auto &pair : scored.mid(0, limit))
        out.append(pair.second);
    return out;
}
