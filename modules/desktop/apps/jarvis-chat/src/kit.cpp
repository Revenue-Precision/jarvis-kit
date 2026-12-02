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

namespace {
constexpr int kJobs = 12;
constexpr int kBriefs = 14;
constexpr int kDescription = 160;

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
    return !m_paths.bin.isEmpty() && QFileInfo(program(name)).isExecutable();
}

bool Kit::available() const { return isProgram("jarvis-ctl"); }

void Kit::run(const QString &name, const QStringList &args, int timeoutMs,
              std::function<void(const QByteArray &, bool)> done) {
    if (!isProgram(name)) {
        done({}, false);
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
        process->deleteLater();
        done(out, ok);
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
    process->start(program(name), args);
    process->closeWriteChannel();
}

void Kit::launch(const QString &name, const QStringList &args) {
    if (!isProgram(name)) {
        emit problem(tr("%1 isn't installed (it comes with the Jarvis kit).").arg(name));
        return;
    }
    QProcess::startDetached(program(name), args, QDir::homePath());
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
            m_status = doc.object().toVariantMap();
            emit statusChanged();
        }
    });
}

void Kit::setSwitch(const QString &key, bool on) {
    static const QStringList keys{"voice", "wake", "gestures", "saver", "theme", "nudges"};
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

void Kit::loadWork() {
    if (!hasWork())
        return;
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
        // An answer for a loop card on hold: one argument, never an option, at most 2000 characters.
        if (!uid.startsWith("hub:"))
            return false;
        args << arg.simplified().left(2000);
    }
    // Show it straight away; the list read afterwards has the final word.
    for (auto &value : m_human) {
        QVariantMap item = value.toMap();
        if (item.value("uid").toString() != uid)
            continue;
        const QString now = QDateTime::currentDateTime().toString("yyyy-MM-dd HH:mm");
        if (action == "done") item.insert("done", now);
        else if (action == "undo") item.insert("done", QString());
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
