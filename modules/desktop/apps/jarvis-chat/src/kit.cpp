#include "kit.h"

#include <QDate>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>

#include "platform.h"

#ifdef Q_OS_UNIX
#include <signal.h>
#include <unistd.h>
#endif

namespace {
constexpr int kJobs = 12;
constexpr int kBriefs = 14;
constexpr int kDescription = 160;
constexpr int kBriefTickMs = 2000;
#ifndef Q_OS_UNIX
// Where it can't tell whether morning-brief is still running: give up after 20 minutes
// (its own timeouts add up to 990 s: 90 + 120 + 300 + 480). Where it can, never while it runs.
constexpr int kBriefTicks = 20 * 60 * 1000 / kBriefTickMs;
#endif
// brief-watch writes its stamp, waits 3 s, then starts morning-brief.
constexpr qint64 kStampFreshMs = 30 * 1000;

QByteArray readAll(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QString expandHome(QString path) {
    if (path.startsWith("~/"))
        path = QDir::homePath() + path.mid(1);
    path.replace("$HOME", QDir::homePath());
    path.replace("${HOME}", QDir::homePath());
    return path;
}

QString clip(QString text) {
    text = text.simplified();
    return text.size() > kDescription ? text.left(kDescription - 1).trimmed() + "…" : text;
}
}  // namespace

KitPaths KitPaths::defaults() {
    const QString home = QDir::homePath();
    KitPaths paths;
    paths.bin = home + "/.local/bin";
    paths.config = home + "/.config/jarvis";
    paths.share = home + "/.local/share/jarvis";
    const QString briefs = kitEnv(paths.config, "JARVIS_BRIEFS_DIR");
    paths.briefs = briefs.isEmpty() ? home + "/Work/briefs" : briefs;
    paths.claudeHome = home + "/.claude";
    // JARVIS_CHAT_PERSONAL_STATE: another interview state folder (screenshots).
    const QString personal = qEnvironmentVariable("JARVIS_CHAT_PERSONAL_STATE");
    paths.personal = personal.isEmpty() ? home + "/.local/state/jarvis/personal" : personal;
    paths.state = home + "/.local/state";
    return paths;
}

QString KitPaths::kitEnv(const QString &configDir, const QString &key) {
    const QString text = QString::fromUtf8(readAll(configDir + "/kit.env"));
    for (QString line : text.split('\n')) {
        line = line.trimmed();
        if (line.startsWith("export "))
            line = line.mid(7).trimmed();
        if (line.startsWith('#') || !line.startsWith(key + "="))
            continue;
        QString value = line.mid(key.size() + 1).trimmed();
        if (value.size() >= 2 && (value.startsWith('"') || value.startsWith('\'')) && value.endsWith(value.front()))
            value = value.mid(1, value.size() - 2);
        return expandHome(value);
    }
    return {};
}

Kit::Kit(const KitPaths &paths, QObject *parent) : QObject(parent), m_paths(paths) {
    // After a switch flips, read the real state back (the panel waits the same 900 ms).
    m_settle.setSingleShot(true);
    m_settle.setInterval(900);
    connect(&m_settle, &QTimer::timeout, this, &Kit::refresh);
    m_briefWatch.setInterval(kBriefTickMs);
    connect(&m_briefWatch, &QTimer::timeout, this, &Kit::briefTick);
    // The tab opens in the look agents-view.json names, Plain when it names none,
    // and follows it when the voice or a terminal changes it.
    m_agentsTheme = configAgentsTheme();
    connect(&m_configWatch, &QFileSystemWatcher::directoryChanged, this, &Kit::followConfigTheme);
    connect(&m_configWatch, &QFileSystemWatcher::fileChanged, this, &Kit::followConfigTheme);
    followConfigTheme();
}

QString Kit::configAgentsTheme() const {
    const QJsonDocument config = QJsonDocument::fromJson(readAll(m_paths.config + "/agents-view.json"));
    return config.isObject() && config.object().value("theme").toString() == "hud" ? "hud" : "plain";
}

void Kit::followConfigTheme() {
    // Watched again each time: the folder may come later, and a file replaced by a new one is no longer watched.
    if (!m_paths.config.isEmpty()) {
        const QString file = m_paths.config + "/agents-view.json";
        for (const QString &path : {m_paths.config, file})
            if (QFileInfo::exists(path) && !m_configWatch.files().contains(path)
                && !m_configWatch.directories().contains(path))
                m_configWatch.addPath(path);
    }
    // While this window's own switch is being written, the look it shows stands.
    if (m_themeWrites > 0)
        return;
    const QString theme = configAgentsTheme();
    if (theme != m_agentsTheme) {
        setShownAgentsTheme(theme);
        emit agentsViewChanged();
    }
}

void Kit::setShownAgentsTheme(const QString &theme) {
    if (theme == "plain" || theme == "hud")
        m_agentsTheme = theme;
}

Kit::~Kit() {
    for (const auto &process : std::as_const(m_running)) {
        if (process) {
            process->disconnect(this);
            process->kill();
            process->waitForFinished(500);
        }
    }
}

bool Kit::isProgram(const QString &name) const {
    return !m_paths.bin.isEmpty() && Platform::isProgram(program(name));
}

bool Kit::available() const { return isProgram("jarvis-ctl"); }

void Kit::run(const QString &name, const QStringList &args, int timeoutMs,
              std::function<void(const QByteArray &, bool)> done) {
    runFull(name, args, timeoutMs, [done](const QByteArray &out, const QByteArray &, bool ok) { done(out, ok); });
}

void Kit::runFull(const QString &name, const QStringList &args, int timeoutMs,
                  std::function<void(const QByteArray &, const QByteArray &, bool)> done) {
    if (!isProgram(name)) {
        done({}, {}, false);
        return;
    }
    auto *process = new QProcess(this);
    process->setProcessChannelMode(QProcess::SeparateChannels);
    process->setWorkingDirectory(QDir::homePath());
    m_running.append(process);
    auto *timer = new QTimer(process);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, process, [process] { process->kill(); });
    auto finish = [this, process, done](bool ok) {
        if (!m_running.contains(process))
            return;
        m_running.removeAll(process);
        const QByteArray out = process->readAllStandardOutput();
        const QByteArray err = process->readAllStandardError();
        process->deleteLater();
        done(out, err, ok);
    };
    connect(process, &QProcess::finished, this, [process, finish](int code, QProcess::ExitStatus status) {
        Q_UNUSED(process);
        finish(status == QProcess::NormalExit && code == 0);
    });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    timer->start(timeoutMs);
    Platform::start(process, program(name), args);
    process->closeWriteChannel();
}

void Kit::launch(const QString &name, const QStringList &args) {
    if (!isProgram(name)) {
        emit problem(tr("%1 isn't installed (it comes with the Jarvis kit).").arg(name));
        return;
    }
    Platform::startDetached(program(name), args, QDir::homePath());
    m_settle.start();
}

// ---- switches ----

void Kit::refresh() {
    if (m_statusLoading || !available())
        return;
    m_statusLoading = true;
    run("jarvis-ctl", {"status"}, 15000, [this](const QByteArray &out, bool) {
        m_statusLoading = false;
        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (doc.isObject()) {
            // Asked every few seconds, and nearly always the same: only a change is news
            // (everything showing a switch or a count would be worked out again for nothing).
            const QVariantMap status = doc.object().toVariantMap();
            if (status != m_status) {
                m_status = status;
                emit statusChanged();
            }
        }
    });
}

void Kit::setSwitch(const QString &key, bool on) {
    static const QStringList keys{"voice", "wake", "gestures", "saver", "theme", "nudges",
                                  "work", "pushrule", "updates", "trust", "send",  // these five: what a team install switches on
                                  "limits"};  // Claude's limits on the Usage page (jarvis-limits)
    if (!keys.contains(key))
        return;
    m_status.insert(key, on);  // flip it now, confirm on refresh
    emit statusChanged();
    launch("jarvis-ctl", {"set", key, on ? "on" : "off"});
}

void Kit::setMotion(const QString &motion) {
    if (!QStringList{"auto", "off", "on"}.contains(motion))
        return;
    m_status.insert("motion", motion);
    emit statusChanged();
    launch("jarvis-ctl", {"motion", motion});
}

void Kit::startFocus(int minutes) { launch("jarvis-focus", {"start", QString::number(qBound(1, minutes, 480))}); }
void Kit::stopFocus() { launch("jarvis-focus", {"stop"}); }
void Kit::stopSpeaking() { launch("jarvis-dismiss", {}); }
void Kit::whereWasI() { launch("jarvis-whereami", {}); }
void Kit::look() { launch("jarvis-look", {}); }
void Kit::readBriefAloud() { launch("jarvis-brief", {"say", "today"}); }

// Make It Now. morning-brief only reads (your tasks, yesterday's work, and with the
// work module the calendar and email through read-only tools), then writes today's
// brief, adds its tasks to your list, says it and opens it: it sends nothing to
// anyone. brief-watch's stamp is written first, so the next unlock doesn't make a
// second brief today.
void Kit::makeBrief() {
    if (makingBrief())
        return;
    if (!isProgram("morning-brief")) {
        emit problem(tr("%1 isn't installed (it comes with the Jarvis kit).").arg("morning-brief"));
        return;
    }
    // Already made today (brief-watch's run has finished): show it rather than make another.
    if (todaysBriefWritten()) {
        loadBriefs();
        return;
    }
    // brief-watch has just written its stamp: its morning-brief starts in a moment.
    if (stampSaysRunning()) {
        watchBriefElsewhere();
        return;
    }
    if (!m_paths.state.isEmpty() && QDir().mkpath(m_paths.state + "/brief")) {
        QSaveFile stamp(m_paths.state + "/brief/done");
        if (stamp.open(QIODevice::WriteOnly)) {
            stamp.write(QDate::currentDate().toString(Qt::ISODate).toUtf8() + "\n");
            if (stamp.commit())
                m_ownStamp = QFileInfo(m_paths.state + "/brief/done").lastModified();
        }
    }
    // Busy from now on. Whether one is already running is asked of pgrep without
    // waiting for it here; briefProbed starts ours only if none is.
    m_briefChecking = true;
    emit briefsChanged();
    if (!probeBriefElsewhere())
        briefProbed(0);
}

void Kit::startBrief() {
    qint64 pid = 0;
    if (!Platform::startDetached(program("morning-brief"), {}, QDir::homePath(), &pid) || pid <= 0) {
        emit briefsChanged();   // no longer busy
        emit problem(tr("Couldn't start the morning brief."));
        return;
    }
    m_briefPid = pid;
    m_ownBriefPids.append(pid);
    m_briefTicks = 0;
    m_briefWatch.start();
    emit briefsChanged();
}

void Kit::lookForBrief() {
    if (makingBrief() || !isProgram("morning-brief"))
        return;
    if (todaysBriefWritten()) {
        const QString today = QDate::currentDate().toString(Qt::ISODate);
        if (m_briefs.isEmpty() || m_briefs.first().toMap().value("date").toString() != today)
            loadBriefs();
        return;
    }
    if (stampSaysRunning())
        watchBriefElsewhere();
    else
        probeBriefElsewhere();   // briefProbed watches the run it finds
}

void Kit::watchBriefElsewhere() {
    m_briefElsewhere = true;
    m_briefTicks = 0;
    m_briefWatch.start();
    emit briefsChanged();
}

// brief-watch has just written today's stamp (it starts morning-brief 3 s later), and
// this window didn't write it.
bool Kit::stampSaysRunning() const {
    if (m_paths.state.isEmpty())
        return false;
    const QString stampPath = m_paths.state + "/brief/done";
    const QFileInfo stamp(stampPath);
    const QDateTime written = stamp.lastModified();
    return stamp.isFile() && written != m_ownStamp
        && qAbs(written.msecsTo(QDateTime::currentDateTime())) < kStampFreshMs
        && QString::fromUtf8(readAll(stampPath)).trimmed() == QDate::currentDate().toString(Qt::ISODate);
}

// Asks pgrep, in the background, whether a morning-brief this window didn't start is
// running: brief-watch's or another window's, its own path run by a shell or directly,
// with no arguments (a --dry-run doesn't count). The pattern starts with ^, so it
// matches neither pgrep itself nor this app. The answer goes to briefProbed: 1 running,
// 0 none, -1 unknown (pgrep didn't answer in time). Returns false, and asks nothing,
// where pgrep can't be used; true when an answer is coming (one already on its way counts).
bool Kit::probeBriefElsewhere() {
#ifdef Q_OS_UNIX
    if (m_briefProbe)
        return true;
    QString pgrep = QStandardPaths::findExecutable("pgrep");
    for (const char *candidate : {"/usr/bin/pgrep", "/bin/pgrep"}) {
        if (pgrep.isEmpty() && QFileInfo(QString::fromLatin1(candidate)).isExecutable())
            pgrep = QString::fromLatin1(candidate);
    }
    if (pgrep.isEmpty())
        return false;
    QString path;   // the program's path, as an extended regular expression
    for (const QChar c : program("morning-brief")) {
        if (QStringLiteral("\\.[]()*+?{}|^$").contains(c))
            path += QLatin1Char('\\');
        path += c;
    }
    auto *process = new QProcess(this);
    m_briefProbe = process;
    auto answer = [this, process](int running) {
        if (m_briefProbe != process)
            return;   // answered already
        m_briefProbe = nullptr;
        process->deleteLater();
        briefProbed(running);
    };
    connect(process, &QProcess::finished, this, [this, process, answer](int, QProcess::ExitStatus status) {
        if (status != QProcess::NormalExit) {
            answer(-1);
            return;
        }
        // Runs started here are left out: once they've written the brief, they are only saying it.
        bool found = false;
        const QStringList pids = QString::fromUtf8(process->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts);
        for (const QString &pid : pids)
            found = found || !m_ownBriefPids.contains(pid.trimmed().toLongLong());
        answer(found ? 1 : 0);
    });
    connect(process, &QProcess::errorOccurred, this, [answer](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            answer(0);
    });
    QTimer::singleShot(3000, process, [process] { process->kill(); });   // finished then says unknown
    process->start(pgrep, {"-U", QString::number(::getuid()), "-f", "^(([^ ]*/)?(ba|z|da)?sh )?" + path + "$"});
    return true;
#else
    return false;
#endif
}

void Kit::briefProbed(int running) {
    if (m_briefChecking) {   // Make It Now, waiting to start its own
        m_briefChecking = false;
        if (running == 1) {
            // Not ours after all: age the stamp written for it, so other windows don't
            // take it for brief-watch's start and wait on it after that run has ended.
            const QString stampPath = m_paths.state + "/brief/done";
            QFile stamp(stampPath);
            if (!m_paths.state.isEmpty() && QFileInfo(stampPath).lastModified() == m_ownStamp
                && stamp.open(QIODevice::ReadWrite)
                && stamp.setFileTime(QDateTime::currentDateTime().addMSecs(-2 * kStampFreshMs), QFileDevice::FileModificationTime))
                m_ownStamp = QFileInfo(stampPath).lastModified();
            watchBriefElsewhere();
        } else if (todaysBriefWritten())
            loadBriefs();   // emits briefsChanged
        else
            startBrief();
        return;
    }
    if (m_briefElsewhere) {   // still running? (an unknown answer keeps waiting)
        if (running == 0 && !stampSaysRunning() && !todaysBriefWritten())
            endBriefWatch(false);
        return;
    }
    if (running == 1 && !makingBrief() && !todaysBriefWritten())   // lookForBrief found one
        watchBriefElsewhere();
}

bool Kit::todaysBriefWritten() const {
    const QFileInfo brief(m_paths.briefs + "/" + QDate::currentDate().toString(Qt::ISODate) + ".md");
    return brief.isFile() && brief.size() > 0;
}

void Kit::briefTick() {
    // Done when today's brief is there (it is still being read aloud), or when
    // morning-brief has ended without one. Never while it's still running.
    ++m_briefTicks;
    if (todaysBriefWritten()) {
        endBriefWatch(true);
        return;
    }
    if (m_briefElsewhere) {
        if (stampSaysRunning())
            return;
#ifdef Q_OS_UNIX
        // Asked in the background; briefProbed ends the wait when none is running.
        if (!probeBriefElsewhere())
            endBriefWatch(false);
#else
        if (m_briefTicks >= kBriefTicks)
            endBriefWatch(false);
#endif
        return;
    }
#ifdef Q_OS_UNIX
    // Detached, it belongs to init, which collects it when it ends.
    const bool alive = ::kill(pid_t(m_briefPid), 0) == 0;
#elif defined(Q_OS_WIN)
    // Git Bash's bash.exe, which started it, waits for it to end.
    const bool alive = WinPlatform::processAlive(m_briefPid) && m_briefTicks < kBriefTicks;
#else
    const bool alive = m_briefTicks < kBriefTicks;
#endif
    if (!alive)
        endBriefWatch(false);
}

void Kit::endBriefWatch(bool written) {
    const bool ours = !m_briefElsewhere;
    m_briefWatch.stop();
    m_briefPid = 0;
    m_briefElsewhere = false;
    loadBriefs();   // emits briefsChanged
    // A run brief-watch started tells of its own failure (a notification and last.log).
    if (!written && ours)
        emit problem(tr("Couldn't make the brief. What went wrong is in ~/.local/state/brief/last.log."));
}
void Kit::openAgent(const QString &name) { launch("jarvis-agent", {"open", name}); }
void Kit::openJarvisTerminal() { launch("jarvis-session", {}); }

// ---- usage ----

void Kit::setPeriod(const QString &period) {
    if (period == m_period || !QStringList{"today", "week", "all"}.contains(period))
        return;
    m_period = period;
    emit statsChanged();
    loadStats();
}

void Kit::loadStats() {
    const QString period = m_period;
    run("jarvis-stats", {"--json", period}, 60000, [this, period](const QByteArray &out, bool) {
        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (doc.isObject() && period == m_period) {
            m_stats = doc.object().toVariantMap();
            emit statsChanged();
        }
    });
    run("jarvis-insights", {"--json", period}, 60000, [this, period](const QByteArray &out, bool) {
        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (doc.isObject() && period == m_period) {
            m_insights = doc.object().toVariantMap();
            emit statsChanged();
        }
    });
}

void Kit::loadTodayStats() {
    if (m_todayLoading || !isProgram("jarvis-stats"))
        return;
    m_todayLoading = true;
    run("jarvis-stats", {"--json", "today"}, 60000, [this](const QByteArray &out, bool) {
        m_todayLoading = false;
        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (doc.isObject()) {
            m_todayStats = doc.object().toVariantMap();
            emit todayStatsChanged();
        }
    });
}

void Kit::newTips() {
    if (m_tipsLoading)
        return;
    m_tipsLoading = true;
    emit statsChanged();
    run("jarvis-insights", {"--json", "--refresh", "all"}, 120000, [this](const QByteArray &out, bool) {
        m_tipsLoading = false;
        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (doc.isObject())  // only the tips; the counts stay for the period on screen
            m_insights.insert("tips", doc.object().value("tips").toVariant());
        emit statsChanged();
    });
}

// ---- work ----

QVariantList Kit::parseApproved(const QByteArray &auditJsonl, int limit) {
    // "Org/repo#514 merged into master as a merge commit 2d8a884b47 by someone (...)"
    static const QRegularExpression merge("^([\\w.-]+)/([\\w.-]+)#(\\d+) merged into ([\\w./-]+)");
    QVariantList out;
    const QList<QByteArray> lines = auditJsonl.split('\n');
    for (auto it = lines.crbegin(); it != lines.crend() && out.size() < limit; ++it) {
        if (!it->contains("\"approve-yes\"") && !it->contains("\"release-merge\""))
            continue;   // most lines: skipped without parsing
        const QJsonObject e = QJsonDocument::fromJson(*it).object();
        const QString event = e.value("event").toString(), detail = e.value("detail").toString().trimmed();
        if (detail.isEmpty())
            continue;
        QVariantMap row{{"ts", e.value("ts").toString()}};
        if (event == "approve-yes") {
            row["kind"] = "approved";
            row["title"] = detail;
            row["url"] = QString();
        } else if (event == "release-merge") {
            const auto m = merge.match(detail);
            if (!m.hasMatch())
                continue;
            row["kind"] = "merged";
            row["title"] = QString("%1 #%2 merged into %3").arg(m.captured(2), m.captured(3), m.captured(4));
            row["url"] = QString("https://github.com/%1/%2/pull/%3").arg(m.captured(1), m.captured(2), m.captured(3));
        } else {
            continue;
        }
        out.append(row);
    }
    return out;
}

void Kit::loadWork() {
    if (!hasWork())
        return;
    if (!m_paths.state.isEmpty()) {   // the tail of the log is enough for the last few dozen
        QFile f(m_paths.state + "/jarvis/audit.jsonl");
        if (f.open(QIODevice::ReadOnly)) {
            const qint64 keep = 4 * 1024 * 1024;
            if (f.size() > keep)
                f.seek(f.size() - keep);
            m_approved = parseApproved(f.readAll());
        }
    }
    if (!m_prsLoading) {
        m_prsLoading = true;
        run("jarvis-backlog", {"prs", "--json"}, 180000, [this](const QByteArray &out, bool) {
            m_prsLoading = false;
            const QJsonDocument doc = QJsonDocument::fromJson(out);
            if (doc.isArray())
                m_prs = doc.array().toVariantList();
            emit workChanged();
        });
    }
    if (!m_backlogLoading) {
        // The file as it is shows at once; --sync (which asks GitHub about every
        // item's PRs and can take a minute or two) updates it after.
        m_backlogLoading = true;
        auto take = [this](const QByteArray &out) {
            const QJsonDocument doc = QJsonDocument::fromJson(out);
            if (!doc.isArray())
                return;
            m_backlog.clear();
            for (const auto &item : doc.array())
                if (item.toObject().value("startable").toBool())
                    m_backlog.append(item.toObject().toVariantMap());
        };
        run("jarvis-backlog", {"list", "--json"}, 30000, [this, take](const QByteArray &out, bool) {
            take(out);
            emit workChanged();
            run("jarvis-backlog", {"list", "--json", "--sync"}, 300000, [this, take](const QByteArray &out, bool) {
                m_backlogLoading = false;
                take(out);
                emit workChanged();
            });
        });
    }
    emit workChanged();
}

void Kit::startBacklogItem(const QString &id) {
    static const QRegularExpression safe("^[A-Za-z0-9_-]{1,64}$");
    if (!safe.match(id).hasMatch() || m_started.contains(id))
        return;
    m_started.append(id);
    emit workChanged();
    launch("jarvis-backlog", {"start", id});
}

// ---- agents and jobs ----

QVariantList Kit::parseAgents(const QByteArray &json) {
    // Same list as the panel's Sessions row: every agent but the main "jarvis" one.
    QVariantList list;
    const QJsonObject all = QJsonDocument::fromJson(json).object();
    for (auto it = all.begin(); it != all.end(); ++it) {
        if (it.key() == "jarvis")
            continue;
        const QJsonObject a = it.value().toObject();
        const QString title = a.value("title").toString(it.key());
        list.append(QVariantMap{{"name", it.key()},
                                {"title", title},
                                {"label", a.value("short").toString(title)},
                                {"repo", a.value("repo").toString()},
                                {"seeded", !a.value("session").toString().isEmpty()}});
    }
    return list;
}

QVariantMap Kit::parseJob(const QByteArray &json) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.value("id").toString().isEmpty())
        return {};
    return QVariantMap{{"id", o.value("id").toString()},
                       {"task", o.value("task").toString()},
                       {"status", o.value("status").toString()},
                       {"spoken", o.value("spoken").toString()},
                       {"source", o.value("source").toString()},
                       {"started", o.value("started").toString()},
                       {"finished", o.value("finished").toString()}};
}

void Kit::loadAgents() {
    m_agents = parseAgents(readAll(m_paths.config + "/agents.json"));
    // The same folders jarvis-jobs lists, newest first.
    m_jobs.clear();
    QDir dir(m_paths.share + "/jobs");
    QStringList names = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed);
    for (const QString &name : names) {
        if (m_jobs.size() >= kJobs)
            break;
        QVariantMap job = parseJob(readAll(dir.filePath(name + "/job.json")));
        if (job.isEmpty())
            continue;
        job.insert("hasReport", QFileInfo(dir.filePath(name + "/result.md")).size() > 0);
        m_jobs.append(job);
    }
    emit agentsChanged();
}

QString Kit::jobReport(const QString &id) const {
    static const QRegularExpression safe("^[A-Za-z0-9_.-]{1,80}$");
    if (!safe.match(id).hasMatch() || id.startsWith('.'))
        return {};
    return QString::fromUtf8(readAll(m_paths.share + "/jobs/" + id + "/result.md"));
}

QString Kit::jobReportPath(const QString &id) const {
    static const QRegularExpression safe("^[A-Za-z0-9_.-]{1,80}$");
    if (!safe.match(id).hasMatch() || id.startsWith('.'))
        return {};
    const QString path = m_paths.share + "/jobs/" + id + "/result.md";
    return QFileInfo(path).size() > 0 ? path : QString();
}

QString Kit::reportFolder(const QString &path) const {
    const QFileInfo report(path);
    if (report.fileName() != "result.md")
        return {};
    const QString cwd = QJsonDocument::fromJson(readAll(report.dir().filePath("job.json"))).object().value("cwd").toString();
    return !cwd.isEmpty() && QFileInfo(cwd).isDir() ? cwd : QString();
}

// ---- your tasks (the brief's checkboxes) ----

QVariantMap Kit::parseTasks(const QByteArray &json) {
    QVariantMap tasks;
    for (const auto &value : QJsonDocument::fromJson(json).object().value("tasks").toArray()) {
        const QJsonObject t = value.toObject();
        if (t.value("owner").toString() == "claude" || !t.value("id").isDouble())
            continue;
        const QJsonValue done = t.value("done");
        tasks.insert(QString::number(t.value("id").toInt()),
                     done.isString() ? !done.toString().isEmpty() : done.toBool());
    }
    return tasks;
}

void Kit::loadTasks() {
    if (!hasNight())
        return;
    run("jtask", {"json"}, 15000, [this](const QByteArray &out, bool ok) {
        if (!ok)
            return;
        m_tasks = parseTasks(out);
        emit tasksChanged();
    });
}

void Kit::setTaskDone(int id, bool done) {
    if (!hasNight() || id <= 0)
        return;
    // Show it at once; the list read afterwards says how it really is.
    m_tasks.insert(QString::number(id), done);
    emit tasksChanged();
    run("jtask", {done ? "done" : "undo", QString::number(id)}, 15000, [this, done](const QByteArray &, bool ok) {
        if (!ok)
            emit problem(done ? tr("Couldn't tick that task off.") : tr("Couldn't open that task again."));
        loadTasks();
    });
}

QString Kit::briefWithTasks(const QString &markdown, const QVariantMap &tasks) {
    static const QRegularExpression line("^(\\s*)[-*] \\[([ xX])\\] (#(\\d+)\\b.*)$");
    QStringList lines = markdown.split('\n');
    for (QString &l : lines) {
        const auto m = line.match(l);
        if (!m.hasMatch() || !tasks.contains(m.captured(4)))
            continue;
        const bool done = tasks.value(m.captured(4)).toBool();
        const QString text = m.captured(3).trimmed();
        l = m.captured(1) + QStringLiteral("- [%1](jtask:%2) ").arg(done ? QStringLiteral("☑") : QStringLiteral("☐"), m.captured(4))
            + (done ? QStringLiteral("~~%1~~").arg(text) : text);
    }
    return lines.join('\n');
}

QVariantMap Kit::retryPlan(const QByteArray &jobJson, const QVariantList &agents, const QString &jobsDir) {
    const QJsonObject job = QJsonDocument::fromJson(jobJson).object();
    const QString id = job.value("id").toString();
    QString task = job.value("task").toString().trimmed();
    const QString status = job.value("status").toString();
    if (id.isEmpty() || task.isEmpty() || status == "running")
        return {};
    if (job.value("source").toString() == "agent") {
        // jarvis-agent names its jobs <date>-<time>-<agent> and stores the
        // task as "<Title>: <task>".
        const QString name = id.section('-', 2);
        for (const auto &value : agents) {
            const QVariantMap agent = value.toMap();
            if (agent.value("name").toString() != name)
                continue;
            const QString prefix = agent.value("title").toString() + ": ";
            if (task.startsWith(prefix))
                task = task.mid(prefix.size());
            return {{"program", "jarvis-agent"}, {"args", QStringList{"run", name, task}}};
        }
        return {};
    }
    QStringList args;
    const QString cwd = job.value("cwd").toString();
    if (!cwd.isEmpty() && !QDir::cleanPath(cwd).startsWith(QDir::cleanPath(jobsDir) + "/"))
        args << "--cwd" << cwd;
    args << "--source" << "retry" << task;
    return {{"program", "jarvis-do"}, {"args", args}};
}

QString Kit::findPrUrl(const QString &text) {
    static const QRegularExpression pr(QStringLiteral("https://github\\.com/[\\w.-]+/[\\w.-]+/pull/\\d+"));
    const auto match = pr.match(text);
    return match.hasMatch() ? match.captured(0) : QString();
}

bool Kit::retryJob(const QString &id) {
    static const QRegularExpression safe("^[A-Za-z0-9_.-]{1,80}$");
    if (!safe.match(id).hasMatch() || id.startsWith('.') || m_retried.contains(id))
        return false;
    const QString jobs = m_paths.share + "/jobs";
    const QVariantList agents = parseAgents(readAll(m_paths.config + "/agents.json"));
    const QVariantMap plan = retryPlan(readAll(jobs + "/" + id + "/job.json"), agents, jobs);
    if (plan.isEmpty())
        return false;
    const QString program = plan.value("program").toString();
    if (!isProgram(program)) {
        emit problem(tr("%1 isn't installed (it comes with the Jarvis kit).").arg(program));
        return false;
    }
    m_retried.append(id);
    emit agentsChanged();
    launch(program, plan.value("args").toStringList());
    return true;
}

QString Kit::jobPrUrl(const QString &id) const {
    static const QRegularExpression safe("^[A-Za-z0-9_.-]{1,80}$");
    if (!safe.match(id).hasMatch() || id.startsWith('.'))
        return {};
    const QString folder = m_paths.share + "/jobs/" + id;
    QString url = findPrUrl(QString::fromUtf8(readAll(folder + "/result.md")));
    if (url.isEmpty())
        url = findPrUrl(QJsonDocument::fromJson(readAll(folder + "/job.json")).object().value("spoken").toString());
    return url;
}

// ---- night list ----

QVariantList Kit::parseNight(const QByteArray &json) {
    // jarvis-night works through these: open tasks owned by Claude.
    QVariantList list;
    for (const auto &value : QJsonDocument::fromJson(json).object().value("tasks").toArray()) {
        const QJsonObject t = value.toObject();
        const QJsonValue done = t.value("done");
        if (t.value("owner").toString() != "claude" || (done.isString() ? !done.toString().isEmpty() : done.toBool()))
            continue;
        list.append(QVariantMap{{"id", t.value("id").toVariant()},
                                {"text", t.value("text").toString()},
                                {"project", t.value("project").toString()}});
    }
    return list;
}

void Kit::loadNight() {
    run("jtask", {"json"}, 15000, [this](const QByteArray &out, bool) {
        m_night = parseNight(out);
        emit nightChanged();
    });
    const QStringList reports = QDir(m_paths.share + "/night").entryList({"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md"}, QDir::Files,
                                                                         QDir::Name | QDir::Reversed);
    m_nightReport = reports.isEmpty() ? QString() : m_paths.share + "/night/" + reports.first();
    emit nightChanged();
}

bool Kit::addToNight(const QString &rawText) {
    const QString text = rawText.simplified();
    if (text.isEmpty() || !hasNight())
        return false;
    run("jtask", {"add", text, "--for", "claude", "--source", "jarvis-chat"}, 15000,
        [this](const QByteArray &, bool ok) {
            if (!ok)
                emit problem(tr("Couldn't add that to the night list."));
            loadNight();
        });
    return true;
}

// ---- For you (jarvis-human) ----

bool Kit::validHumanId(const QString &uid) {
    static const QRegularExpression id(QStringLiteral("^(t:\\d{1,9}|r:[A-Za-z0-9_.-]{1,80}:[0-9a-f]{8}|hub:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_.-]{1,64})?)$"));
    return id.match(uid).hasMatch();
}

QVariantMap Kit::parseHuman(const QByteArray &json) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.isEmpty())
        return {};
    QVariantList items;
    int open = 0;
    for (const auto &value : o.value("items").toArray()) {
        QVariantMap item = value.toObject().toVariantMap();
        if (!validHumanId(item.value("uid").toString()) || item.value("text").toString().trimmed().isEmpty())
            continue;
        if (item.value("open").toBool())
            ++open;
        items.append(item);
    }
    const QString hub = o.value("hub").toString();
    return {{"items", items}, {"open", open},
            {"hub", hub == "ok" || hub == "error" ? hub : QStringLiteral("off")},
            {"me", o.value("me").toString()}};
}

void Kit::loadHuman(bool refresh) {
    if (!hasHuman())
        return;
    if (m_humanLoading) {
        m_humanAgain = true;
        return;
    }
    m_humanLoading = true;
    emit humanChanged();
    QStringList args{"list", "--json"};
    if (refresh)
        args << "--refresh";
    run("jarvis-human", args, 90000, [this](const QByteArray &out, bool) {
        const QVariantMap parsed = parseHuman(out);
        if (!parsed.isEmpty()) {
            m_human = parsed.value("items").toList();
            m_humanOpen = parsed.value("open").toInt();
            m_humanHub = parsed.value("hub").toString();
            m_humanName = parsed.value("me").toString();
        }
        m_humanLoading = false;
        emit humanChanged();
        if (m_humanAgain) {
            m_humanAgain = false;
            loadHuman(false);
        }
    });
}

bool Kit::humanAction(const QString &action, const QString &uid, const QString &arg) {
    static const QStringList actions{"done", "undo", "snooze", "unsnooze"};
    static const QRegularExpression when(QStringLiteral("^(\\d{1,3}|\\d{4}-\\d{2}-\\d{2})$"));
    if (!hasHuman() || !actions.contains(action) || !validHumanId(uid))
        return false;
    QStringList args{action, uid};
    if (action == "snooze" && !arg.isEmpty()) {
        if (!when.match(arg).hasMatch())
            return false;
        args << arg;
    } else if (action == "done" && !arg.trimmed().isEmpty()) {
        // An answer for a loop card on hold, or for a step an agent left in its report: one argument, never an
        // option (jarvis-human takes everything after the id as the answer), at most 2000 characters.
        if (!uid.startsWith("hub:") && !uid.startsWith("r:"))
            return false;
        args << arg.simplified().left(2000);
    }
    // Show it straight away; the list read afterwards has the final word.
    for (auto &value : m_human) {
        QVariantMap item = value.toMap();
        if (item.value("uid").toString() != uid)
            continue;
        const QString now = QDateTime::currentDateTime().toString("yyyy-MM-dd HH:mm");
        if (action == "done") {
            item.insert("done", now);
            if (uid.startsWith("r:") && !arg.trimmed().isEmpty())
                item.insert("answer", arg.simplified().left(2000));
        } else if (action == "undo") item.insert("done", QString());
        else if (action == "snooze") item.insert("snooze", QStringLiteral("later"));
        else item.insert("snooze", QString());
        const bool wasOpen = item.value("open").toBool();
        const bool open = item.value("done").toString().isEmpty() && item.value("snooze").toString().isEmpty();
        item.insert("open", open);
        m_humanOpen += int(open) - int(wasOpen);
        value = item;
    }
    emit humanChanged();
    run("jarvis-human", args, 60000, [this](const QByteArray &, bool ok) {
        if (!ok)
            emit problem(tr("That step couldn't be updated. Try again in a moment."));
        loadHuman(false);
    });
    return true;
}

bool Kit::addHuman(const QString &rawText) {
    const QString text = rawText.simplified();
    if (text.isEmpty() || !hasHuman())
        return false;
    run("jarvis-human", {"add", text.left(500)}, 15000, [this](const QByteArray &, bool ok) {
        if (!ok)
            emit problem(tr("Couldn't add that to your list."));
        loadHuman(false);
    });
    return true;
}

// ---- the agent loop (jarvis-loop) ----

QString Kit::loopEventText(const QVariantMap &e) {
    const QString kind = e.value("event").toString();
    if (kind == "claimed") return tr("picked up");
    if (kind == "build_started") return tr("build started");
    if (kind == "build_deferred") return tr("build put off for now");
    if (kind == "build_finished") {
        const QString outcome = e.value("outcome").toString();
        return outcome == "pr" ? tr("build finished with a pull request")
             : outcome == "timeout" ? tr("build ran out of time") : tr("build finished without a pull request");
    }
    if (kind == "waiting_on_human") return tr("waiting for a person's answer");
    if (kind == "blocked") return tr("on hold");
    if (kind == "sent_back") return tr("sent back for another build");
    if (kind == "review_done") return tr("reviewed: %1").arg(e.value("verdict").toString().left(20));
    if (kind == "review_failed") return tr("the review didn't finish");
    if (kind == "stage") return tr("moved to %1").arg(e.value("to").toString().left(32));
    if (kind == "flagged") return tr("flagged for a person");
    if (kind == "run_orphaned") return tr("build stopped: the card moved on");
    if (kind == "hub_down") return tr("the Hub stopped answering");
    if (kind == "hub_up") return tr("the Hub is back");
    if (kind == "error") return tr("a step failed (see jarvis-loop log)");
    return {};
}

QVariantMap Kit::parseLoop(const QByteArray &json, const QDateTime &now) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.isEmpty() || !o.value("lane").isString())
        return {};
    const auto pair = [](const QJsonValue &v) {
        const QJsonArray a = v.toArray();
        return a.size() == 2 ? QStringLiteral("%1/%2").arg(a.at(0).toInt()).arg(a.at(1).toInt()) : QString();
    };
    const auto https = [](const QJsonValue &v) {
        const QString url = v.toString().left(400);
        return url.startsWith("https://") ? url : QString();
    };
    const QString why = o.value("not_now").toString().left(160);
    const bool on = o.value("enabled").toBool();
    QVariantMap counts;
    QVariantList cards;
    int waiting = 0;
    QString hubError;
    const QJsonArray tickErrors = o.value("last_tick").toObject().value("hub_errors").toArray();
    if (!tickErrors.isEmpty())
        hubError = tickErrors.at(0).toString().left(160);
    const QJsonObject products = o.value("products").toObject();
    for (auto it = products.begin(); it != products.end(); ++it) {
        const QJsonObject product = it.value().toObject();
        if (product.contains("error") && hubError.isEmpty())
            hubError = QStringLiteral("%1: %2").arg(it.key().left(40), product.value("error").toString().left(120));
        for (const auto &value : product.value("active").toArray()) {
            const QJsonObject c = value.toObject();
            const QString stage = c.value("stage").toString();
            if (c.value("code").toString().isEmpty() || stage.isEmpty())
                continue;
            const bool blocked = c.value("blocked").toBool();
            counts.insert(stage, counts.value(stage).toInt() + 1);
            if (blocked)
                ++waiting;
            cards.append(QVariantMap{{"code", c.value("code").toString().left(32)},
                                     {"title", c.value("title").toString().left(120)},
                                     {"stage", stage.left(32)}, {"blocked", blocked},
                                     {"pr", https(c.value("pr"))}, {"preview", https(c.value("preview"))},
                                     {"product", it.key().left(40)},
                                     {"why", c.value("why").toString().left(20)},
                                     {"since", c.value("since").toString().left(16)},
                                     {"waitingOn", c.value("waiting_on").toString().section('@', 0, 0).left(60)},
                                     {"attempts", c.value("attempts").toInt()},
                                     {"mine", c.value("mine").toBool(true)}});
        }
    }
    // Newest first, in plain words.
    QVariantList recent;
    const QJsonArray events = o.value("recent").toArray();
    for (auto i = events.size() - 1; i >= 0 && recent.size() < 6; --i) {
        const QVariantMap e = events.at(i).toObject().toVariantMap();
        const QString text = loopEventText(e);
        if (text.isEmpty())
            continue;
        const QString ts = e.value("ts").toString();
        recent.append(QVariantMap{{"time", ts.mid(11, 5)}, {"day", ts.left(10)},
                                  {"card", e.value("card").toString().left(32)}, {"text", text}});
    }
    // A lane that's on but hasn't written a pass in half an hour isn't running (the timer, launchd or the machine).
    const QString at = o.value("at").toString().left(16);
    const QDateTime when = QDateTime::fromString(at, "yyyy-MM-dd HH:mm");
    const int ago = when.isValid() ? int(when.secsTo(now) / 60) : -1;
    const int running = o.value("running").toArray().size();
    const QString state = !on ? QStringLiteral("off") : !why.isEmpty() ? QStringLiteral("paused") : QStringLiteral("on");
    return {{"shown", on || !cards.isEmpty() || running > 0}, {"state", state}, {"why", why},
            {"lane", o.value("lane").toString().left(60)}, {"at", at}, {"ago", ago},
            {"stale", on && ago > 30}, {"hubError", hubError},
            {"builds", pair(o.value("budget").toObject().value("builds"))},
            {"reviews", pair(o.value("budget").toObject().value("reviews"))},
            {"running", running}, {"counts", counts}, {"waiting", waiting}, {"cards", cards}, {"recent", recent}};
}

void Kit::loadLoop() {
    if (!isProgram("jarvis-loop"))
        return;
    run("jarvis-loop", {"status", "--json", "--cached"}, 15000, [this](const QByteArray &out, bool) {
        const QVariantMap parsed = parseLoop(out);
        if (parsed != m_loop) {
            m_loop = parsed;
            emit loopChanged();
        }
    });
}

// ---- 1% better (jarvis-better) ----

QVariantMap Kit::parseBetter(const QByteArray &json) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    QVariantList projects;
    for (const auto &value : o.value("projects").toArray()) {
        const QJsonObject p = value.toObject();
        if (p.value("key").toString().isEmpty())
            continue;
        QVariantMap project = p.toVariantMap();
        project["days"] = p.value("days").toArray().toVariantList();
        project["today"] = p.value("today").toObject().toVariantMap();
        project["number"] = p.value("number").toObject().toVariantMap();
        project["pushes"] = p.value("pushes").toArray().toVariantList();
        project["done"] = p.value("done").toArray().toVariantList();
        project["used"] = p.value("used").toArray().toVariantList();
        projects.append(project);
    }
    if (projects.isEmpty())
        return {};
    return {{"at", o.value("at").toString()}, {"error", o.value("error").toString()},
            {"today", o.value("today").toString()},
            {"people", o.value("people").toArray().toVariantList()}, {"projects", projects}};
}

// The last day a project moved: what was merged today, else its newest day marked better or shipped.
static QString lastProgress(const QVariantMap &project, const QString &today) {
    if (!project.value("done").toList().isEmpty())
        return today;
    QString last;
    for (const QVariant &value : project.value("days").toList()) {
        const QVariantMap day = value.toMap();
        const QString status = day.value("status").toString();
        if (status == "better" || status == "shipped")
            last = qMax(last, day.value("date").toString());
    }
    return last;
}

QVariantList Kit::orderBetter(const QVariantMap &better, const QStringList &pins, const QString &sort) {
    struct Row { QVariant project; bool pinned; QString text; int number; };
    QList<Row> rows;
    for (const QVariant &value : better.value("projects").toList()) {
        const QVariantMap p = value.toMap();
        rows.append({value, pins.contains(p.value("key").toString()),
                     sort == "progress" ? lastProgress(p, better.value("today").toString())
                                        : p.value(sort == "owner" ? "owner" : "title").toString(),
                     p.value("better").toInt()});
    }
    // Stable: equal projects, and any other sort, keep the order jarvis-better gave.
    std::stable_sort(rows.begin(), rows.end(), [&sort](const Row &a, const Row &b) {
        if (a.pinned != b.pinned)
            return a.pinned;
        if (sort == "better")
            return a.number > b.number;
        if (sort == "progress")
            return a.text > b.text;
        if (sort == "owner" && a.text.isEmpty() != b.text.isEmpty())
            return b.text.isEmpty();   // nobody's projects last
        if (sort == "name" || sort == "owner")
            return QString::localeAwareCompare(a.text.toCaseFolded(), b.text.toCaseFolded()) < 0;
        return false;
    });
    QVariantList out;
    for (const Row &row : rows)
        out.append(row.project);
    return out;
}

void Kit::loadBetter() {
    if (m_betterBusy || !isProgram("jarvis-better"))
        return;
    m_betterBusy = true;
    emit betterChanged();
    const auto take = [this](const QByteArray &out) {
        const QVariantMap parsed = parseBetter(out);
        if (!parsed.isEmpty())
            m_better = parsed;
    };
    const auto fresh = [this, take] {
        run("jarvis-better", {"show", "--json"}, 60000, [this, take](const QByteArray &out, bool) {
            take(out);
            m_betterBusy = false;
            emit betterChanged();
        });
    };
    if (!m_better.isEmpty()) {
        fresh();
        return;
    }
    run("jarvis-better", {"show", "--json", "--cached"}, 15000, [this, take, fresh](const QByteArray &out, bool) {
        take(out);
        emit betterChanged();
        fresh();
    });
}

bool Kit::answerBetter(const QString &project, const QString &date, bool worked, const QString &note) {
    if (project.startsWith('-') || date.startsWith('-'))
        return false;
    QStringList args{worked ? "confirm" : "notfixed", project, date};
    const QString text = note.simplified().left(300);
    if (!text.isEmpty())
        args << text;
    return saveBetter(args);
}

bool Kit::noteBetter(const QString &project, const QString &date, const QString &note) {
    const QString text = note.simplified().left(390);
    if (text.isEmpty() || project.startsWith('-') || date.startsWith('-'))
        return false;
    return saveBetter({"note", project, date, text});
}

bool Kit::ownBetter(const QString &project, const QString &name) {
    const QString owner = name.simplified().left(40);
    if (project.startsWith('-') || owner.startsWith('-'))
        return false;
    return saveBetter({"owner", project, owner});
}

bool Kit::aimBetter(const QString &project, const QString &goal) {
    if (project.startsWith('-') || goal.startsWith('-'))
        return false;
    return saveBetter({"goal", project, goal});
}

bool Kit::saveBetter(const QStringList &args) {
    if (m_betterBusy || !isProgram("jarvis-better"))
        return false;
    m_betterBusy = true;
    emit betterChanged();
    runFull("jarvis-better", args, 150000, [this](const QByteArray &, const QByteArray &err, bool ok) {
        m_betterBusy = false;
        emit betterChanged();
        if (!ok) {
            // The last line says why; without it, only that it didn't work.
            const QString why = QString::fromUtf8(err).trimmed().section('\n', -1).section("jarvis-better: ", -1).left(160);
            emit problem(why.isEmpty() ? tr("Your answer couldn't be saved on the Hub. Please try again.")
                                       : tr("Your answer couldn't be saved on the Hub: %1").arg(why));
        }
        loadBetter();
    });
    return true;
}

// ---- the daily question (jarvis-personal interview) ----

bool Kit::hasInterview() const {
    if (!isProgram("jarvis-personal"))
        return false;
    // Switched on in personal/settings.env (JARVIS_PERSONAL="... interview ...").
    const QString text = QString::fromUtf8(readAll(m_paths.config + "/personal/settings.env"));
    static const QRegularExpression line(QStringLiteral("^\\s*(?:export\\s+)?JARVIS_PERSONAL=(.*)$"),
                                         QRegularExpression::MultilineOption);
    QString value;
    for (auto it = line.globalMatch(text); it.hasNext();)
        value = it.next().captured(1);   // the last one wins, as in the shell
    const int hash = value.indexOf(" #");
    if (hash >= 0)
        value = value.left(hash);
    value.remove('"').remove('\'').replace(',', ' ');
    return value.split(' ', Qt::SkipEmptyParts).contains("interview");
}

QString Kit::answerIntent(const QString &text) {
    // The same patterns jarvis-personal uses (SKIP_ONE and STOP).
    static const QRegularExpression skip(QStringLiteral("^\\W*(skip|pass|next|don.?t know|no idea)\\b"),
                                         QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    static const QRegularExpression stop(QStringLiteral("^\\W*(not now|stop|later|enough|no thanks|no more|leave it|cancel)\\b"),
                                         QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    if (stop.match(text).hasMatch())
        return QStringLiteral("stop");
    if (skip.match(text).hasMatch())
        return QStringLiteral("skip");
    return {};
}

QVariantMap Kit::parseInterview(const QByteArray &json, const QString &today) {
    QVariantMap q{{"waiting", false}, {"asked", false}, {"closed", false}};
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.value("date").toString() != today)
        return q;
    const QJsonArray questions = o.value("questions").toArray();
    const int i = o.value("i").toInt(-1);
    const bool closed = o.value("closed").toBool() || i < 0 || i >= questions.size();
    q.insert("asked", true);
    q.insert("closed", closed);
    q.insert("topic", o.value("topic").toString());
    q.insert("count", int(questions.size()));
    if (!closed) {
        const QString text = questions.at(i).toString().simplified();
        if (!text.isEmpty()) {
            q.insert("waiting", true);
            q.insert("text", text);
            q.insert("number", i + 1);
        }
    }
    return q;
}

void Kit::loadQuestion() {
    const QVariantMap q = hasInterview()
        ? parseInterview(readAll(m_paths.personal + "/interview.json"), QDate::currentDate().toString(Qt::ISODate))
        : QVariantMap{{"waiting", false}, {"asked", false}, {"closed", false}};
    if (q != m_question) {
        m_question = q;
        emit questionChanged();
    }
}

bool Kit::sendAnswer(const QString &text) {
    if (m_questionBusy || !m_question.value("waiting").toBool())
        return false;
    m_questionBusy = true;
    emit questionChanged();
    run("jarvis-personal", {"answer", text}, 30000, [this](const QByteArray &out, bool ok) {
        m_questionBusy = false;
        if (!ok)
            emit problem(tr("Jarvis couldn't take that answer. Try again in a moment."));
        else
            emit questionAnswered(QString::fromUtf8(out).trimmed().section('\n', 0, 0));
        emit questionChanged();
        loadQuestion();
    });
    return true;
}

bool Kit::answerQuestion(const QString &rawText) {
    const QString text = rawText.simplified().left(1000);
    if (text.isEmpty() || !answerIntent(text).isEmpty())
        return false;
    return sendAnswer(text);
}

bool Kit::skipQuestion() { return sendAnswer(QStringLiteral("skip")); }

bool Kit::notNowQuestion() { return sendAnswer(QStringLiteral("not now")); }

bool Kit::askQuestionNow() {
    if (m_questionBusy || !hasInterview() || m_question.value("asked").toBool())
        return false;
    m_questionBusy = true;
    emit questionChanged();
    // Thinking of questions goes through claude -p: give it a few minutes.
    run("jarvis-personal", {"interview"}, 300000, [this](const QByteArray &, bool ok) {
        m_questionBusy = false;
        emit questionChanged();
        loadQuestion();
        if (!ok || !m_question.value("waiting").toBool())
            emit problem(tr("Jarvis couldn't think of a question just now. Try again later."));
    });
    return true;
}

// ---- briefs ----

void Kit::loadBriefs() {
    m_briefs.clear();
    static const QRegularExpression name("^(\\d{4}-\\d{2}-\\d{2})(-eod)?\\.md$");
    QDir dir(m_paths.briefs);
    QList<QVariantMap> found;
    for (const QString &file : dir.entryList({"*.md"}, QDir::Files)) {
        const auto match = name.match(file);
        if (match.hasMatch())
            found.append(QVariantMap{{"path", dir.filePath(file)},
                                     {"date", match.captured(1)},
                                     {"eod", match.capturedLength(2) > 0}});
    }
    // Newest first; a day's wrap comes after its morning brief, so it goes above it.
    std::sort(found.begin(), found.end(), [](const QVariantMap &a, const QVariantMap &b) {
        if (a.value("date") != b.value("date"))
            return a.value("date").toString() > b.value("date").toString();
        return a.value("eod").toBool() && !b.value("eod").toBool();
    });
    for (const auto &brief : found.mid(0, kBriefs))
        m_briefs.append(brief);
    emit briefsChanged();
}

QString Kit::readFile(const QString &path) const {
    // Only the kit's own folders: briefs, night reports, job reports.
    const QString canonical = QFileInfo(path).canonicalFilePath();
    if (canonical.isEmpty() || !canonical.endsWith(".md"))
        return {};
    for (const QString &root : {m_paths.briefs, m_paths.share}) {
        const QString base = QFileInfo(root).canonicalFilePath();
        if (!base.isEmpty() && canonical.startsWith(base + "/"))
            return QString::fromUtf8(readAll(canonical));
    }
    return {};
}

// ---- the agents view (jarvis-agents) ----
//
// jarvis-agents does the work (systemd timers, the jobs folder, reports, the
// review, the quick chat); the window only shows what it says and runs its
// actions, each with a fixed argument list and never through a shell.

namespace {
constexpr int kAgentReport = 256 * 1024;
constexpr int kAgentMessage = 4000;
constexpr int kAgentTemplateNote = 600;   // the person's notes for a template's job (jarvis-routine keeps as many)
constexpr int kAgentLine = 240;
constexpr int kAgentDetail = 3000;

qint64 epochMs(const QJsonValue &value) {
    const double seconds = value.isDouble() ? value.toDouble() : value.isString() ? value.toString().toDouble() : 0;
    return seconds > 0 ? qint64(seconds * 1000) : 0;
}

QString clipLine(const QString &text) {
    return text.size() > kAgentLine ? text.left(kAgentLine - 1) + "…" : text;
}

QString firstLine(const QByteArray &out) {
    for (const QString &line : QString::fromUtf8(out).split('\n')) {
        const QString text = line.simplified();
        if (!text.isEmpty())
            return clipLine(text);
    }
    return {};
}

// A message as an argument: one that starts with a dash would read as an option.
QString asArgument(const QString &text) { return text.startsWith('-') ? " " + text : text; }

// The tab's look: "hud" only when jarvis-agents says so.
QString themeName(const QJsonValue &value) { return value.toString() == "hud" ? "hud" : "plain"; }
}  // namespace

bool Kit::isAgentId(const QString &id) {
    static const QRegularExpression safe("^[A-Za-z0-9][A-Za-z0-9_.@-]{0,79}$");
    return safe.match(id).hasMatch();
}

// The services an agent works with, as the kit lists them ([{id, name, used}]): the page
// shows their marks. An id is a short slug; anything else in the list is dropped.
static QVariantList agentTools(const QJsonValue &value) {
    static const QRegularExpression slug(QStringLiteral("^[a-z0-9][a-z0-9-]{0,39}$"));
    QVariantList tools;
    QStringList seen;
    for (const auto &item : value.toArray()) {
        const QJsonObject t = item.toObject();
        const QString id = t.value("id").toString();
        if (!slug.match(id).hasMatch() || seen.contains(id))
            continue;
        seen << id;
        const QString name = t.value("name").toString().simplified().left(60);
        tools.append(QVariantMap{{"id", id}, {"name", name.isEmpty() ? id : name}, {"used", t.value("used").toBool()}});
        if (tools.size() == 8)
            break;
    }
    return tools;
}

QVariantMap Kit::parseAgentsView(const QByteArray &json) {
    const QJsonDocument doc = QJsonDocument::fromJson(json);
    if (!doc.isObject() || !doc.object().value("agents").isArray())
        return {{"ok", false}};
    const QJsonObject all = doc.object();

    // Blocks, in the order given; "other" (agents no block claims) goes last.
    QVariantList groups;
    QHash<QString, int> sides;
    QVariantMap other;
    for (const auto &value : all.value("groups").toArray()) {
        const QJsonObject g = value.toObject();
        const QString key = g.value("key").toString().trimmed();
        if (key.isEmpty() || sides.contains(key))
            continue;
        const int side = g.value("side").toInt() == 1 ? 1 : 0;
        sides.insert(key, side);
        const QString title = g.value("title").toString().simplified();
        const QVariantMap group{{"key", key}, {"title", title.isEmpty() ? key : title}, {"side", side}};
        if (key == "other")
            other = group;
        else
            groups.append(group);
    }

    // Purposes (Marketing, Sales, ...): the person's own second way to sort the agents. All of
    // them, also one without agents yet, so it can be picked for an agent.
    QVariantList purposes;
    QStringList purposeKeys;
    for (const auto &value : all.value("purposes").toArray()) {
        const QJsonObject g = value.toObject();
        const QString key = g.value("key").toString().trimmed();
        if (key.isEmpty() || key == "other" || purposeKeys.contains(key) || purposes.size() == 24)
            continue;
        purposeKeys << key;
        const QString title = g.value("title").toString().simplified().left(40);
        purposes.append(QVariantMap{{"key", key}, {"title", title.isEmpty() ? key : title},
                                    {"side", g.value("side").toInt() == 1 ? 1 : 0}});
    }

    static const QStringList states{"running", "ok", "failed", "idle", "off"};
    QVariantList agents;
    QStringList seen;
    int running = 0, questions = 0, perSide[2] = {0, 0};
    bool anyOther = false;
    for (const auto &value : all.value("agents").toArray()) {
        const QJsonObject a = value.toObject();
        const QString id = a.value("id").toString();
        if (!isAgentId(id) || seen.contains(id))
            continue;
        seen << id;
        QString group = a.value("group").toString();
        if (group.isEmpty() || group == "other" || !sides.contains(group)) {
            group = "other";
            anyOther = true;
        } else {
            perSide[sides.value(group)]++;
        }
        QString purpose = a.value("purpose").toString();
        if (!purposeKeys.contains(purpose))
            purpose.clear();
        QString state = a.value("state").toString();
        if (!states.contains(state))
            state = "idle";
        if (a.value("running").toBool())
            state = "running";
        running += state == "running";
        const int waiting = qMax(0, a.value("questions").toInt());
        questions += waiting;
        const QString name = a.value("name").toString().simplified();
        const QString unit = a.value("unit").toString();
        agents.append(QVariantMap{{"id", id},
                                  {"unit", unit.isEmpty() ? "jarvis-" + id : unit},
                                  {"name", name.isEmpty() ? id : name},
                                  {"group", group},
                                  {"purpose", purpose},
                                  {"state", state},
                                  {"running", state == "running"},
                                  {"lastMs", epochMs(a.value("lastRun"))},
                                  {"nextMs", epochMs(a.value("nextRun"))},
                                  {"schedule", a.value("schedule").toString().simplified()},
                                  {"summary", a.value("summary").toString().simplified()},
                                  {"detail", a.value("detail").toString().trimmed().left(kAgentDetail)},
                                  {"report", a.value("report").toString()},
                                  {"jobId", a.value("jobId").toString()},
                                  {"sessionId", a.value("sessionId").toString()},
                                  {"script", a.value("script").toString()},
                                  {"brief", a.value("brief").toString()},
                                  {"tools", agentTools(a.value("tools"))},
                                  {"questions", waiting},
                                  {"suggestions", qMax(0, a.value("suggestions").toInt())}});
    }
    if (anyOther || !other.isEmpty()) {
        if (other.isEmpty())  // on whichever side has fewer agents
            other = QVariantMap{{"key", "other"}, {"title", "Other"}, {"side", perSide[0] <= perSide[1] ? 0 : 1}};
        groups.append(other);
    }

    const QJsonValue runningValue = all.value("running"), waitingValue = all.value("waiting");
    return QVariantMap{{"ok", true},
                       {"agents", agents},
                       {"groups", groups},
                       {"purposes", purposes},
                       {"groupBy", all.value("groupBy").toString() == "purpose" ? "purpose" : "groups"},
                       {"running", runningValue.isDouble() ? runningValue.toInt() : running},
                       {"waiting", waitingValue.isDouble() ? waitingValue.toInt() : questions},
                       {"nextReviewMs", epochMs(all.value("nextReview"))},
                       {"reviewRunning", all.value("reviewRunning").toBool()},
                       {"theme", themeName(all.value("theme"))},
                       {"you", all.value("you").toString().simplified()}};
}

QVariantMap Kit::parseAgentSuggestions(const QByteArray &json) {
    const QJsonDocument doc = QJsonDocument::fromJson(json);
    if (!doc.isObject() || !doc.object().value("items").isArray())
        return {{"ok", false}};
    static const QStringList kinds{"improve", "note", "question"};
    static const QStringList statuses{"pending", "applying", "failed"};
    QVariantList items;
    for (const auto &value : doc.object().value("items").toArray()) {
        const QJsonObject s = value.toObject();
        const QString id = s.value("id").toString();
        const QString title = s.value("title").toString().simplified();
        if (!isAgentId(id) || title.isEmpty())
            continue;
        QString kind = s.value("kind").toString();
        if (!kinds.contains(kind))
            kind = "improve";
        QString status = s.value("status").toString();
        if (!statuses.contains(status))
            status = "pending";
        QStringList answers;
        for (const auto &answer : s.value("answers").toArray())
            if (!answer.toString().simplified().isEmpty())
                answers << answer.toString().simplified();
        const QString from = s.value("from").toString(), to = s.value("to").toString();
        QString agent = s.value("agent").toString();
        if (agent.isEmpty())
            agent = !to.isEmpty() ? to : from;
        const QString error = s.value("error").toString().simplified();
        const QString detail = s.value("detail").toString().trimmed();
        // What saying yes does, in full ("change"), and why it came up ("why"):
        // jarvis-agents sends both, and whether yes starts a background job
        // ("startsJob"). An older jarvis-agents sent only "detail" (the why, a
        // blank line, then the change); its text is split only as a fallback.
        static const QStringList yesNo{QStringLiteral("Yes, go ahead"), QStringLiteral("No")};
        const bool modern = s.contains("change") || s.contains("why") || s.contains("startsJob");
        QString change = s.value("change").toString().trimmed();
        QString why = s.value("why").toString().trimmed();
        bool startsJob = false;
        if (modern) {
            if (change.isEmpty() && why.isEmpty())
                change = detail;
            startsJob = kind == "question" && s.value("startsJob").toBool();
        } else {
            static const QRegularExpression chatWhy(QStringLiteral("^[^\\n]{1,80} in a quick chat: [^\\n]*\\n\\s*\\n"));
            const QRegularExpressionMatch match = chatWhy.match(detail);
            change = match.hasMatch() ? detail.mid(match.capturedLength()).trimmed() : detail;
            if (match.hasMatch())
                why = match.captured(0).trimmed();
            startsJob = kind == "question" && answers == yesNo && title.startsWith("Start a job:");
        }
        // A question that starts a background job, or asks a plain yes to a
        // change: the card shows all of what would be done before the yes.
        const bool confirm = kind == "question" && (startsJob || answers == yesNo);
        // Words the person said: only for a job a quick chat proposed, as
        // jarvis-agents marks it (never because a why reads like a chat; a
        // review writes its own whys). "<name> in a quick chat: " goes.
        QString said;
        if (modern && startsJob && !why.isEmpty()) {
            static const QRegularExpression chatPrefix(QStringLiteral("^[^\\n]{1,80}? in a quick chat: "));
            said = why;
            said.remove(chatPrefix);
            said = said.trimmed();
        }
        items.append(QVariantMap{{"id", id}, {"agent", agent}, {"kind", kind}, {"title", title},
                                 {"detail", detail}, {"answers", answers},
                                 {"change", change}, {"why", why}, {"said", said}, {"startsJob", startsJob},
                                 {"confirm", confirm},
                                 {"from", from}, {"to", to}, {"status", status},
                                 {"error", status == "failed" ? clipLine(error) : QString()}});
    }
    const QJsonObject settings = doc.object().value("settings").toObject();
    return QVariantMap{{"ok", true},
                       {"items", items},
                       {"settings", QVariantMap{{"notesGoAhead", settings.value("notesGoAhead").toBool()},
                                                {"improvementsGoAhead", settings.value("improvementsGoAhead").toBool()}}}};
}

QVariantList Kit::parseAgentChat(const QByteArray &json) {
    QVariantList messages;
    for (const auto &value : QJsonDocument::fromJson(json).object().value("messages").toArray()) {
        const QJsonObject m = value.toObject();
        const QString text = m.value("text").toString().trimmed();
        if (text.isEmpty())
            continue;
        messages.append(QVariantMap{{"who", m.value("who").toString() == "you" ? "you" : "agent"},
                                    {"text", text},
                                    {"atMs", epochMs(m.value("at"))}});
    }
    return messages;
}

QString Kit::agentsReason(const QByteArray &out, const QByteArray &err, const QString &fallback) const {
    // The last thing it said on standard error, else on standard output.
    for (const QByteArray &stream : {err, out}) {
        const QStringList lines = QString::fromUtf8(stream).split('\n', Qt::SkipEmptyParts);
        for (auto it = lines.crbegin(); it != lines.crend(); ++it) {
            const QString text = it->simplified();
            if (!text.isEmpty())
                return clipLine(text);
        }
    }
    return fallback;
}

void Kit::loadAgentsView() {
    if (!hasAgentsView()) {
        emit agentsViewChanged();  // so hasAgentsView is read again
        return;
    }
    // A load asked for while one runs (after an action, say) runs again when
    // that one ends, so the screen never keeps what was read before the action.
    followConfigTheme();
    if (m_agentsViewLoading) {
        m_agentsViewReloadAgain = true;
    } else {
        m_agentsViewLoading = true;
        const int themeAsked = m_themeAsked;
        runFull("jarvis-agents", {"list", "--json"}, 30000,
                [this, themeAsked](const QByteArray &out, const QByteArray &err, bool) {
            m_agentsViewLoading = false;
            // The page asks again every half minute: the same answer isn't news, and
            // telling it so would have the whole map drawn again each time.
            bool changed = !m_agentsViewLoaded;
            const QString themeBefore = m_agentsTheme;
            const QVariantMap parsed = parseAgentsView(out);
            if (parsed.value("ok").toBool()) {
                changed = changed || parsed != m_agentsView || !m_agentsViewError.isEmpty();
                m_agentsView = parsed;
                m_agentsViewError.clear();
                // A list read before the person last switched the look still says the old one.
                if (themeAsked == m_themeAsked && m_themeWrites == 0)
                    setShownAgentsTheme(parsed.value("theme").toString());
            } else {
                const QString reason = agentsReason({}, err, tr("Couldn't list the agents."));
                changed = changed || reason != m_agentsViewError;
                m_agentsViewError = reason;
            }
            m_agentsViewLoaded = true;
            if (changed || m_agentsTheme != themeBefore)
                emit agentsViewChanged();
            if (std::exchange(m_agentsViewReloadAgain, false))
                loadAgentsView();
        });
    }
    if (m_suggestionsLoading) {
        m_suggestionsReloadAgain = true;
    } else {
        m_suggestionsLoading = true;
        run("jarvis-agents", {"suggestions", "--json"}, 30000, [this](const QByteArray &out, bool) {
            m_suggestionsLoading = false;
            const QVariantMap parsed = parseAgentSuggestions(out);
            if (parsed.value("ok").toBool()) {
                const QVariantList items = parsed.value("items").toList();
                const QVariantMap settings = parsed.value("settings").toMap();
                if (items != m_agentSuggestions || settings != m_agentSettings) {
                    m_agentSuggestions = items;
                    m_agentSettings = settings;
                    emit agentsViewChanged();
                }
            }
            if (std::exchange(m_suggestionsReloadAgain, false))
                loadAgentsView();
        });
    }
}

QVariantMap Kit::parseProgress(const QByteArray &json) {
    const QJsonDocument doc = QJsonDocument::fromJson(json);
    if (!doc.isObject())
        return {{"ok", false}};
    const QJsonObject o = doc.object();
    QVariantList running;
    for (const auto &value : o.value("running").toArray()) {
        const QJsonObject r = value.toObject();
        running.append(QVariantMap{{"id", r.value("id").toString()},
                                   {"source", r.value("source").toString()},
                                   {"description", r.value("description").toString()},
                                   {"kindLabel", r.value("kindLabel").toString()},
                                   {"elapsedMin", r.value("elapsedMin").toDouble()},
                                   {"toolCalls", r.value("toolCalls").isDouble() ? r.value("toolCalls").toInt() : -1},
                                   {"lastAction", r.value("lastAction").toString()},
                                   {"state", r.value("state").toString()},
                                   {"progress", qBound(0.0, r.value("progress").toDouble(), 1.0)},
                                   {"leftMin", r.value("leftMin").isDouble() ? r.value("leftMin").toDouble() : -1.0},
                                   {"leftLowMin", r.value("leftLowMin").isDouble() ? r.value("leftLowMin").toDouble() : -1.0},
                                   {"history", r.value("history").toObject().value("text").toString()}});
    }
    const QJsonObject accuracy = o.value("accuracy").toObject();
    return {{"ok", true}, {"count", running.size()}, {"running", running},
            {"summary", o.value("summary").toObject().value("text").toString()},
            {"scored", accuracy.value("n").toInt()}, {"withinPct", accuracy.value("withinPct").toInt()}};
}

void Kit::loadProgress() {
    if (!hasProgress() || m_progressLoading)
        return;
    m_progressLoading = true;
    run("jarvis-progress", {"--json"}, 30000, [this](const QByteArray &out, bool) {
        m_progressLoading = false;
        const QVariantMap parsed = parseProgress(out);
        if (parsed.value("ok").toBool() && parsed != m_progress) {
            m_progress = parsed;
            emit progressChanged();
        }
    });
}

void Kit::loadAgentChat(const QString &id) {
    if (!hasAgentsView() || !isAgentId(id))
        return;
    run("jarvis-agents", {"chat", id, "--json"}, 15000, [this, id](const QByteArray &out, bool) {
        if (!QJsonDocument::fromJson(out).isObject() || m_agentAsking.contains(id))
            return;  // keep what's on screen (a message still waiting for its reply)
        const QVariantList chat = parseAgentChat(out);
        if (chat.isEmpty() && !m_agentChats.value(id).toList().isEmpty())
            return;  // not written down yet: keep what was said here
        m_agentChats.insert(id, chat);
        emit agentChatsChanged();
    });
}

bool Kit::agentAsk(const QString &id, const QString &message) {
    const QString text = message.trimmed().left(kAgentMessage);
    if (!hasAgentsView() || !isAgentId(id) || text.isEmpty() || m_agentAsking.contains(id))
        return false;
    QVariantList chat = m_agentChats.value(id).toList();
    chat.append(QVariantMap{{"who", "you"}, {"text", text}, {"atMs", QDateTime::currentMSecsSinceEpoch()}});
    m_agentChats.insert(id, chat);
    m_agentAsking.append(id);
    emit agentChatsChanged();
    // jarvis-agents answers within 4 minutes; the window waits 5.
    runFull("jarvis-agents", {"ask", id, asArgument(text)}, 300000,
            [this, id](const QByteArray &out, const QByteArray &err, bool ok) {
        m_agentAsking.removeAll(id);
        const QString reply = ok ? QString::fromUtf8(out).trimmed()
                                 : agentsReason(out, err, tr("The agent didn't answer. Try again in a moment."));
        // The reply as printed for now; the conversation as jarvis-agents keeps it follows.
        QVariantList chat = m_agentChats.value(id).toList();
        if (!reply.isEmpty())
            chat.append(QVariantMap{{"who", "agent"}, {"text", reply},
                                    {"atMs", QDateTime::currentMSecsSinceEpoch()}, {"failed", !ok}});
        m_agentChats.insert(id, chat);
        emit agentChatsChanged();
        if (ok) {
            loadAgentChat(id);
            loadAgentsView();
        } else {
            emit problem(reply);
        }
    });
    return true;
}

void Kit::agentsAction(const QStringList &args, int timeoutMs, std::function<void(bool)> after) {
    if (!hasAgentsView()) {
        emit problem(tr("The agents view needs a newer kit. Update the kit to get it."));
        if (after)
            after(false);
        return;
    }
    // A suggestion shows as being handled until jarvis-agents has answered.
    const QString pending = QStringList{"apply", "skip", "answer"}.contains(args.value(0)) ? args.value(1) : QString();
    if (!pending.isEmpty()) {
        m_agentPending.append(pending);
        emit agentsViewChanged();
    }
    runFull("jarvis-agents", args, timeoutMs,
            [this, args, pending, after](const QByteArray &out, const QByteArray &err, bool ok) {
        if (!pending.isEmpty())
            m_agentPending.removeAll(pending);
        if (after)
            after(ok);
        if (ok) {
            const QString line = firstLine(out);
            if (!line.isEmpty())
                emit done(line);
        } else {
            emit problem(agentsReason(out, err, tr("That didn't work. Try again in a moment.")));
        }
        emit agentsViewChanged();
        loadAgentsView();
    });
}

void Kit::agentTalk(const QString &id) { if (isAgentId(id)) agentsAction({"talk", id}); }
void Kit::agentResume(const QString &id) { if (isAgentId(id)) agentsAction({"resume", id}); }
void Kit::agentOpen(const QString &id) { if (isAgentId(id)) agentsAction({"open", id}); }

void Kit::agentChat(const QString &kind, const QString &id) {
    if (!isAgentId(id) || !QStringList{"talk", "resume", "session"}.contains(kind))
        return;
    const bool session = kind == "session";
    const QString tool = session ? QStringLiteral("jarvis-agent") : QStringLiteral("jarvis-agents");
    if (!isProgram(tool)) {
        emit problem(tr("%1 isn't installed (it comes with the Jarvis kit).").arg(tool));
        return;
    }
    const QStringList args = session ? QStringList{"open", id, "--json"} : QStringList{kind, id, "--json"};
    runFull(tool, args, 20000, [this, kind](const QByteArray &out, const QByteArray &err, bool ok) {
        const QJsonObject about = QJsonDocument::fromJson(out.trimmed()).object();
        if (ok && about.value("mode").toString() == kind && about.value("live").toBool()) {
            // Its terminal is open right now: that comes forward, so one session isn't written from two windows.
            launch("jarvis-agent", {"open", about.value("id").toString(), "--terminal"});
        } else if (ok && about.value("mode").toString() == kind) {
            emit agentChatReady(about.toVariantMap());
        } else if (ok) {
            // An older kit doesn't know --json: it has opened its terminal and said so.
            const QString line = firstLine(out);
            if (!line.isEmpty())
                emit done(line);
        } else {
            emit problem(agentsReason(out, err, tr("That didn't work. Try again in a moment.")));
        }
    });
}
// ---- agent templates (jarvis-routine) ----

void Kit::loadAgentTemplates(const QString &language) { readAgentTemplates(language, {}); }

void Kit::readAgentTemplates(const QString &language, std::function<void()> after) {
    if (!hasAgentTemplates()) {
        emit agentTemplatesChanged();   // so hasAgentTemplates is read again
        if (after)
            after();
        return;
    }
    QStringList args{"templates", "--json"};
    if (language.startsWith("pt"))   // the catalogue's languages: English, and European Portuguese
        args << "--lang" << "pt";
    runFull("jarvis-routine", args, 20000, [this, after](const QByteArray &out, const QByteArray &, bool ok) {
        const QJsonObject root = QJsonDocument::fromJson(out.trimmed()).object();
        if (ok && root.value("templates").isArray()) {
            m_agentTemplates = root.value("templates").toArray().toVariantList();
            m_agentTemplateCategories = root.value("categories").toArray().toVariantList();
            m_agentTemplatesError.clear();
        } else {
            // A kit from before templates prints its help here: say what to do about it.
            m_agentTemplates.clear();
            m_agentTemplateCategories.clear();
            m_agentTemplatesError = tr("Couldn't read the agent templates. They come with the kit: update it, then try again.");
        }
        m_agentTemplatesLoaded = true;
        emit agentTemplatesChanged();
        if (after)
            after();
    });
}

void Kit::agentTemplateOn(const QString &key, const QString &at, const QString &folder, const QString &language) {
    agentTemplateSet(key, {{"at", at}, {"folder", folder}}, language);
}

// Switches a template on, or changes one that is on, with what the person made of it:
// "at" (its times of day), "folder" (the one it watches), "weekends" (true: Saturdays and
// Sundays too), "name" (their own name for it) and "note" (their notes for its job; given
// and empty takes the notes away). Each is one argument to jarvis-routine, never a shell line.
void Kit::agentTemplateSet(const QString &key, const QVariantMap &options, const QString &language) {
    static const QRegularExpression shape("^[a-z0-9][a-z0-9-]{1,40}$");
    if (!hasAgentTemplates() || !shape.match(key).hasMatch() || !m_agentTemplateBusy.isEmpty())
        return;   // one at a time, and only a template's key reaches the command line
    QStringList args{"add", "--template", key, "--no-check"};   // this window knows what is connected already
    const QString at = options.value("at").toString().simplified();
    const QString folder = options.value("folder").toString().trimmed();
    const QString name = options.value("name").toString().simplified().left(60);
    if (!at.isEmpty())
        args << "--at" << at;
    if (!folder.isEmpty())
        args << "--watch" << folder;
    if (options.value("weekends").toBool())
        args << "--weekends";
    if (!name.isEmpty())
        args << "--name" << name;
    if (options.contains("note"))
        args << "--note" << options.value("note").toString().left(kAgentTemplateNote).trimmed();
    if (language.startsWith("pt"))
        args << "--lang" << "pt";
    m_agentTemplateBusy = key;
    emit agentTemplatesChanged();
    runFull("jarvis-routine", args, 60000, [this, key, language](const QByteArray &out, const QByteArray &err, bool ok) {
        m_agentTemplateBusy.clear();
        if (!ok) {
            // jarvis-routine says why on standard output ("I can't find that folder ...").
            QString why = agentsReason({}, out, QString());
            if (why.isEmpty())
                why = agentsReason({}, err, tr("That didn't work. Try again in a moment."));
            emit agentTemplatesChanged();
            emit agentTemplateSwitched(key, false, why);
            return;
        }
        // Both again: the template now shows as on, and its agent is on the page.
        loadAgentsView();
        readAgentTemplates(language, [this, key] {
            QString line = tr("The agent is on.");
            for (const QVariant &value : std::as_const(m_agentTemplates)) {
                const QVariantMap row = value.toMap();
                const QString called = row.value("called").toString();   // the person's own name for it
                if (row.value("key").toString() == key && !row.value("name").toString().isEmpty())
                    line = tr("%1 is on · %2").arg(called.isEmpty() ? row.value("name").toString() : called,
                                                   row.value("when").toString());
            }
            emit done(line);
            emit agentTemplateSwitched(key, true, line);
        });
    });
}

void Kit::agentRun(const QString &id) { if (isAgentId(id)) agentsAction({"run", id}, 60000); }
void Kit::agentEnable(const QString &id) { if (isAgentId(id)) agentsAction({"enable", id}, 60000); }
void Kit::agentDisable(const QString &id) { if (isAgentId(id)) agentsAction({"disable", id}, 60000); }
void Kit::suggestionApply(const QString &suggestion) { if (isAgentId(suggestion)) agentsAction({"apply", suggestion}, 60000); }
void Kit::suggestionSkip(const QString &suggestion) { if (isAgentId(suggestion)) agentsAction({"skip", suggestion}); }

void Kit::suggestionAnswer(const QString &suggestion, const QString &answer) {
    const QString text = answer.simplified().left(kAgentMessage);
    if (isAgentId(suggestion) && !text.isEmpty())
        agentsAction({"answer", suggestion, asArgument(text)}, 60000);
}

void Kit::agentsReview(const QString &id) {
    if (reviewRunning() || !hasAgentsView() || (!id.isEmpty() && !isAgentId(id)))
        return;
    m_reviewStarted = true;
    emit agentsViewChanged();
    // A Claude review of every agent: minutes, not seconds.
    agentsAction(id.isEmpty() ? QStringList{"review"} : QStringList{"review", id}, 20 * 60 * 1000,
                 [this](bool) { m_reviewStarted = false; });
}

void Kit::agentsSetting(const QString &kind, bool on) {
    static const QHash<QString, QString> keys{{"notes", "notesGoAhead"}, {"improvements", "improvementsGoAhead"}};
    if (!keys.contains(kind))
        return;
    m_agentSettings.insert(keys.value(kind), on);  // shown at once, confirmed on reload
    emit agentsViewChanged();
    agentsAction({"settings", kind, on ? "on" : "off"});
}

void Kit::setAgentsTheme(const QString &theme) {
    if ((theme != "plain" && theme != "hud") || !hasAgentsView())
        return;
    // The look changes at once; jarvis-agents keeps it for next time.
    ++m_themeAsked;
    ++m_themeWrites;
    if (m_agentsTheme != theme) {
        setShownAgentsTheme(theme);
        emit agentsViewChanged();
    }
    agentsAction({"settings", "theme", theme}, 30000, [this](bool) {
        --m_themeWrites;
        followConfigTheme();  // kept, or not: the file says which
    });
}

void Kit::setAgentsGroupBy(const QString &by) {
    if (by == "groups" || by == "purpose")
        agentsAction({"settings", "groupby", by});
}

void Kit::agentPurpose(const QString &id, const QString &name) {
    const QString purpose = name.simplified().left(40);
    if (isAgentId(id))
        agentsAction({"purpose", id, purpose.isEmpty() ? QStringLiteral("none") : asArgument(purpose)});
}

QString Kit::agentReport(const QString &id) const {
    for (const auto &value : m_agentsView.value("agents").toList()) {
        const QVariantMap agent = value.toMap();
        if (agent.value("id").toString() != id)
            continue;
        QFile file(agent.value("report").toString());
        if (!QFileInfo(file).isFile() || !file.open(QIODevice::ReadOnly))
            return {};
        return QString::fromUtf8(file.read(kAgentReport));
    }
    return {};
}

// ---- slash commands and skills ----

QString Kit::frontMatterValue(const QString &text, const QString &key) {
    if (!text.startsWith("---"))
        return {};
    const QStringList lines = text.split('\n');
    for (int i = 1; i < lines.size(); ++i) {
        const QString line = lines[i];
        if (line.trimmed() == "---")
            break;
        if (!line.startsWith(key + ":"))
            continue;
        QString value = line.mid(key.size() + 1).trimmed();
        if (value.isEmpty() || value == ">" || value == "|" || value == ">-" || value == "|-") {
            QStringList parts;  // a folded block: the indented lines that follow
            for (int j = i + 1; j < lines.size() && (lines[j].startsWith(' ') || lines[j].startsWith('\t')); ++j)
                parts << lines[j].trimmed();
            value = parts.join(' ');
        }
        if (value.size() >= 2 && (value.startsWith('"') || value.startsWith('\'')) && value.endsWith(value.front()))
            value = value.mid(1, value.size() - 2);
        return value.trimmed();
    }
    return {};
}

QVariantList Kit::slashCommands(const QString &folder) const {
    QVariantList list;
    QStringList seen;
    auto add = [&](const QString &name, const QString &file, const QString &kind) {
        if (name.isEmpty() || seen.contains(name))
            return;
        const QString text = QString::fromUtf8(readAll(file).left(8000));
        QString description = frontMatterValue(text, "description");
        if (description.isEmpty()) {  // else the first line of text after any front matter
            QStringList lines = text.split('\n');
            bool inFront = text.startsWith("---");
            for (int i = inFront ? 1 : 0; i < lines.size(); ++i) {
                const QString line = lines[i].trimmed();
                if (inFront) {
                    if (line == "---")
                        inFront = false;
                    continue;
                }
                if (!line.isEmpty()) {
                    description = QString(line).remove(QRegularExpression("^#+\\s*"));
                    break;
                }
            }
        }
        seen << name;
        list.append(QVariantMap{{"name", name}, {"description", clip(description)}, {"kind", kind}});
    };
    QStringList roots;
    if (!folder.isEmpty() && QFileInfo(folder).isDir())
        roots << folder + "/.claude";
    if (!m_paths.claudeHome.isEmpty())
        roots << m_paths.claudeHome;
    for (const QString &root : roots) {
        // commands/<name>.md and commands/<group>/<name>.md (called /group:name)
        const QString commands = root + "/commands";
        QDirIterator it(commands, {"*.md"}, QDir::Files, QDirIterator::Subdirectories);
        QStringList files;
        while (it.hasNext())
            files << it.next();
        files.sort();
        for (const QString &file : files) {
            const QString relative = QDir(commands).relativeFilePath(file);
            if (relative.count('/') > 1)
                continue;
            add(relative.chopped(3).replace('/', ':'), file, "command");
        }
        // skills/<name>/SKILL.md
        const QDir skills(root + "/skills");
        for (const QString &name : skills.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            const QString file = skills.filePath(name + "/SKILL.md");
            if (QFileInfo::exists(file)) {
                const QString declared = frontMatterValue(QString::fromUtf8(readAll(file).left(4000)), "name");
                add(declared.isEmpty() ? name : declared, file, "skill");
            }
        }
    }
    return list;
}
