#include "kit.h"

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
