#include "connections.h"

#include "backend.h"

#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

namespace {
const QString kConnectorsPage = QStringLiteral("https://claude.ai/settings/connectors");
const QString kGitHubDevicePage = QStringLiteral("https://github.com/login/device");

QString plain(QString text) {
    static const QRegularExpression escapes(R"(\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07|\r)");
    return text.remove(escapes);
}

QByteArray readAll(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// The last line a command printed that says something (for an error message).
QString lastLine(const QString &output) {
    QStringList lines = plain(output).split('\n', Qt::SkipEmptyParts);
    while (!lines.isEmpty()) {
        const QString line = lines.takeLast().trimmed();
        if (!line.isEmpty() && !line.startsWith('<'))
            return line.left(240);
    }
    return {};
}

QString shellQuote(QString s) { return "'" + s.replace("'", "'\\''") + "'"; }
}  // namespace

ConnectionPaths ConnectionPaths::defaults() {
    const QString home = QDir::homePath();
    ConnectionPaths paths;
    paths.claude = BackendPaths::findProgram("claude");
    paths.gh = BackendPaths::findProgram("gh");
    paths.vercel = BackendPaths::findProgram("vercel");
    paths.script = BackendPaths::findProgram("script");
#ifdef Q_OS_WIN
    paths.script.clear();   // script(1)'s flags are Linux and macOS ones: vercel login runs as it is
#endif
    paths.systemctl = QStandardPaths::findExecutable("systemctl");
    paths.secretsFile = home + "/.config/jarvis/secrets.env";
    paths.claudeJson = home + "/.claude.json";
    paths.discordUnit = home + "/.config/systemd/user/jarvis-discord.service";
    paths.agentsProgram = home + "/.local/bin/jarvis-agent";
    return paths;
}

Connections::Connections(const ConnectionPaths &paths, QObject *parent)
    : QObject(parent), m_paths(paths), m_folder(QDir::homePath()) {}

Connections::~Connections() {
    QList<QPointer<QProcess>> all = m_running;
    all.append(m_login);
    for (const auto &process : std::as_const(all)) {
        if (process) {
            process->disconnect(this);
            process->kill();
            process->waitForFinished(500);
        }
    }
}

void Connections::setFolder(const QString &folder) {
    const QString f = folder.isEmpty() || !QFileInfo(folder).isDir() ? QDir::homePath() : folder;
    if (f == m_folder)
        return;
    m_folder = f;
    emit changed();
}

// ---- running the tools ----

QProcess *Connections::run(const QString &program, const QStringList &args, int timeoutMs, Done done,
                           const QString &directory) {
    if (program.isEmpty()) {
        done(-1, {});
        return nullptr;
    }
    auto *process = new QProcess(this);
    process->setProcessChannelMode(QProcess::MergedChannels);
    process->setProcessEnvironment(Backend::claudeEnvironment(QProcessEnvironment::systemEnvironment()));
    process->setWorkingDirectory(directory.isEmpty() ? QDir::homePath() : directory);
    m_running.append(process);
    auto *timer = new QTimer(process);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, process, [process] { process->kill(); });
    auto finish = [this, process, done](bool started) {
        if (!m_running.contains(process))
            return;
        m_running.removeAll(process);
        const QString out = QString::fromUtf8(process->readAll());
        const int code = started && process->exitStatus() == QProcess::NormalExit ? process->exitCode() : -1;
        process->deleteLater();
        done(code, out);
    };
    connect(process, &QProcess::finished, this, [finish] { finish(true); });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    timer->start(timeoutMs);
    process->start(program, args);
    process->closeWriteChannel();
    return process;
}

void Connections::refresh() {
    m_claudeJson = readAll(m_paths.claudeJson);
    checkMcp();
    checkGitHub();
    checkVercel();
    checkDiscord();
}

void Connections::checkMcp() {
    if (m_pending.contains("mcp"))
        return;
    if (m_paths.claude.isEmpty()) {
        m_mcpRead = true;
        m_mcpFailed = true;
        emit changed();
        return;
    }
    m_pending.insert("mcp");
    emit changed();
    // Checks each server's health, so it takes a few seconds.
    run(m_paths.claude, {"mcp", "list"}, 90000, [this](int code, const QString &out) {
        m_pending.remove("mcp");
        const QVariantList list = parseMcpList(out);
        m_mcpFailed = code != 0 && list.isEmpty();
        if (!m_mcpFailed)
            m_mcp = list;
        m_mcpRead = true;
        m_claudeJson = readAll(m_paths.claudeJson);
        emit changed();
    }, m_folder);
}

void Connections::checkGitHub() {
    if (m_pending.contains("github"))
        return;
    if (m_paths.gh.isEmpty()) {
        m_ghState = "missing";
        emit changed();
        return;
    }
    m_pending.insert("github");
    emit changed();
    run(m_paths.gh, {"auth", "status", "--hostname", "github.com"}, 20000, [this](int code, const QString &out) {
        m_pending.remove("github");
        m_ghState = code == 0 ? "ok" : "off";
        m_ghAccount = code == 0 ? parseGhAccount(out) : QString();
        emit changed();
    });
}

void Connections::checkVercel() {
    if (m_pending.contains("vercel"))
        return;
    if (m_paths.vercel.isEmpty()) {
        m_vercelState = "missing";
        emit changed();
        return;
    }
    m_pending.insert("vercel");
    emit changed();
    run(m_paths.vercel, {"whoami", "--no-color"}, 30000, [this](int code, const QString &out) {
        m_pending.remove("vercel");
        m_vercelState = code == 0 ? "ok" : "off";
        QString account;
        for (const QString &line : plain(out).split('\n', Qt::SkipEmptyParts)) {
            const QString l = line.trimmed();
            if (!l.isEmpty() && !l.startsWith('<') && !l.startsWith("Vercel CLI") && !l.startsWith('>'))
                account = l;
        }
        m_vercelAccount = code == 0 ? account.left(80) : QString();
        emit changed();
    });
}

void Connections::checkDiscord() {
    if (m_pending.contains("discord"))
        return;
    if (m_paths.discordUnit.isEmpty() || !QFileInfo::exists(m_paths.discordUnit) || m_paths.systemctl.isEmpty()) {
        m_discordState = "none";
        emit changed();
        return;
    }
    m_pending.insert("discord");
    emit changed();
    run(m_paths.systemctl, {"--user", "is-active", "jarvis-discord.service"}, 10000,
        [this](int code, const QString &) {
            m_pending.remove("discord");
            m_discordState = code == 0 ? "ok" : "off";
            emit changed();
        });
}

// ---- what the window shows ----

QVariantMap Connections::mcpEntry(const QString &name) const {
    for (const auto &value : m_mcp) {
        const QVariantMap entry = value.toMap();
        if (entry.value("name").toString() == name)
            return entry;
    }
    return {};
}

QVariantMap Connections::connectorService(const QString &id, const QString &name, const QString &what,
                                          const QString &mcpName) const {
    QVariantMap s{{"id", id}, {"name", name}, {"what", what}, {"kind", "connector"}};
    const QVariantMap entry = mcpEntry(mcpName);
    if (m_paths.claude.isEmpty()) {
        s.insert("state", "missing");
        s.insert("detail", tr("Needs Claude Code (the first screen installs it)"));
    } else if (!m_mcpRead) {
        s.insert("state", "checking");
        s.insert("detail", tr("Checking…"));
    } else if (m_mcpFailed) {
        s.insert("state", "attention");
        s.insert("detail", tr("Couldn't ask Claude Code. Is it signed in?"));
        s.insert("action", tr("Open connectors"));
    } else if (entry.isEmpty()) {
        s.insert("state", "off");
        s.insert("detail", tr("Not connected. Connect it on claude.ai, then come back."));
        s.insert("action", tr("Connect"));
    } else if (entry.value("status") == "ok") {
        s.insert("state", "ok");
        s.insert("detail", tr("Connected"));
    } else if (entry.value("status") == "auth") {
        s.insert("state", "attention");
        s.insert("detail", tr("Needs signing in again on claude.ai"));
        s.insert("action", tr("Sign in"));
    } else {
        s.insert("state", "attention");
        s.insert("detail", tr("Can't be reached right now"));
        s.insert("action", tr("Open connectors"));
    }
    return s;
}

// The id of a claude.ai connector by its name ("Google Drive" -> "drive", "HubSpot" ->
// "hubspot", "Acme CRM" -> "acme-crm"): the same one jarvis-agents gives that service
// when an agent uses it.
QString Connections::connectorId(const QString &name) {
    static const QRegularExpression other(QStringLiteral("[^a-z0-9]+"));
    QString id = name.toLower().replace(other, QStringLiteral("-"));
    while (id.startsWith('-'))
        id.remove(0, 1);
    while (id.endsWith('-'))
        id.chop(1);
    if (id == "google-drive")
        return QStringLiteral("drive");
    if (id == "google-calendar")
        return QStringLiteral("calendar");
    return id.left(40);
}

QVariantList Connections::services() const {
    QVariantList list;
    list << connectorService("gmail", "Gmail", tr("Read, search and draft email (the morning brief reads it)"),
                             "claude.ai Gmail");
    list << connectorService("calendar", "Google Calendar", tr("Your meetings: the brief, heads-ups and Join buttons"),
                             "claude.ai Google Calendar");
    // Slack: the agent templates that read it (Slack to tasks) say here whether they can.
    list << connectorService("slack", "Slack", tr("Messages and mentions (the Slack to tasks agent reads them)"),
                             "claude.ai Slack");

    QVariantMap gh{{"id", "github"}, {"name", "GitHub"}, {"kind", "cli"},
                   {"what", tr("Pull requests and the backlog; agents open PRs with it")}};
    if (m_loginFor == "github") {
        gh.insert("state", "checking");
        gh.insert("detail", tr("Waiting for you to finish in the browser…"));
    } else if (m_ghState == "missing") {
        gh.insert("state", "missing");
#ifdef Q_OS_MACOS
        gh.insert("detail", tr("The GitHub command line isn't installed. In Terminal: brew install gh"));
#elif defined(Q_OS_WIN)
        gh.insert("detail", tr("The GitHub command line isn't installed. In a terminal: winget install GitHub.cli"));
#else
        gh.insert("detail", tr("The GitHub command line isn't installed. In a terminal: omarchy pkg add github-cli"));
#endif
    } else if (m_ghState == "ok") {
        gh.insert("state", "ok");
        gh.insert("detail", m_ghAccount.isEmpty() ? tr("Signed in") : tr("Signed in as %1").arg(m_ghAccount));
    } else if (m_ghState == "off") {
        gh.insert("state", "off");
        gh.insert("detail", tr("Not signed in"));
        gh.insert("action", tr("Sign in"));
    } else {
        gh.insert("state", "checking");
        gh.insert("detail", tr("Checking…"));
    }
    list << gh;

    QVariantMap vc{{"id", "vercel"}, {"name", "Vercel"}, {"kind", "cli"},
                   {"what", tr("Deploys and logs, from the Vercel command line")}};
    if (m_loginFor == "vercel") {
        vc.insert("state", "checking");
        vc.insert("detail", tr("Waiting for you to finish in the browser…"));
    } else if (m_vercelState == "missing") {
        vc.insert("state", "missing");
        vc.insert("detail", tr("The Vercel command line isn't installed. In a terminal: npm i -g vercel"));
    } else if (m_vercelState == "ok") {
        vc.insert("state", "ok");
        vc.insert("detail", m_vercelAccount.isEmpty() ? tr("Signed in") : tr("Signed in as %1").arg(m_vercelAccount));
    } else if (m_vercelState == "off") {
        vc.insert("state", "off");
        vc.insert("detail", tr("Not signed in"));
        vc.insert("action", tr("Sign in"));
    } else {
        vc.insert("state", "checking");
        vc.insert("detail", tr("Checking…"));
    }
    list << vc;

    // The claude.ai Vercel and Supabase connectors, when this account has them
    // (Supabase also when the agents module, which uses it, is installed).
    if (!mcpEntry("claude.ai Vercel").isEmpty())
        list << connectorService("vercel-mcp", tr("Vercel connector"), tr("Projects, deployments and logs, in chats"),
                                 "claude.ai Vercel");
    if (!mcpEntry("claude.ai Supabase").isEmpty()
        || (!m_paths.agentsProgram.isEmpty() && QFileInfo::exists(m_paths.agentsProgram)))
        list << connectorService("supabase", "Supabase", tr("Databases: agents look things up and run migrations"),
                                 "claude.ai Supabase");

    // Every other connector this Claude account has (Google Drive, Notion, Meetings, …):
    // Claude Code lists each as "claude.ai <Name>". Its id is the one jarvis-agents gives
    // the same service as an agent's tool, so the Agents page can tell whether it works.
    QStringList taken;
    for (const auto &value : list)
        taken << value.toMap().value("id").toString();
    taken << "hub" << "discord" << "github" << "vercel";
    for (const auto &value : m_mcp) {
        const QString mcpName = value.toMap().value("name").toString();
        if (!mcpName.startsWith("claude.ai ") || mcpName == "claude.ai Gmail" || mcpName == "claude.ai Google Calendar"
            || mcpName == "claude.ai Slack" || mcpName == "claude.ai Vercel" || mcpName == "claude.ai Supabase")
            continue;
        const QString name = mcpName.mid(10).simplified();
        const QString id = connectorId(name);
        if (id.isEmpty() || taken.contains(id))
            continue;
        taken << id;
        list << connectorService(id, name,
                                 id == "drive" ? tr("Your files: agents search and read them")
                                 : id == "meetings" ? tr("Meeting notes, transcripts and action items")
                                 : tr("A connector from your Claude account"),
                                 mcpName);
    }

    QVariantMap hub{{"id", "hub"}, {"name", tr("The Hub")}, {"kind", "hub"},
                    {"what", tr("The team's tasks, projects, clients and messages")}};
    const QVariantMap hubEntry = mcpEntry("hub");
    if (m_paths.claude.isEmpty()) {
        hub.insert("state", "missing");
        hub.insert("detail", tr("Needs Claude Code (the first screen installs it)"));
    } else if (!m_mcpRead) {
        hub.insert("state", "checking");
        hub.insert("detail", tr("Checking…"));
    } else if (hubEntry.isEmpty()) {
        hub.insert("state", "off");
        hub.insert("detail", tr("Not connected"));
        hub.insert("action", tr("Connect…"));
    } else if (hubEntry.value("status") == "ok") {
        hub.insert("state", "ok");
        hub.insert("detail", hubEmail().isEmpty() ? tr("Connected") : tr("Connected as %1").arg(hubEmail()));
        hub.insert("secondary", tr("Change…"));
    } else {
        hub.insert("state", "attention");
        hub.insert("detail", tr("The Hub didn't accept the connection. Check the address and token."));
        hub.insert("action", tr("Update…"));
    }
    list << hub;

    if (m_discordState != "none") {
        QVariantMap dc{{"id", "discord"}, {"name", "Discord"}, {"kind", "service"},
                       {"what", tr("New direct messages read out (keep the Discord window open, notifications on)")}};
        if (m_discordState == "ok") {
            dc.insert("state", "ok");
            dc.insert("detail", tr("Alerts on"));
            dc.insert("secondary", tr("Turn off"));
        } else if (m_discordState == "off") {
            dc.insert("state", "off");
            dc.insert("detail", tr("Alerts off"));
            dc.insert("action", tr("Turn on"));
        } else {
            dc.insert("state", "checking");
            dc.insert("detail", tr("Checking…"));
        }
        list << dc;
    }
    return list;
}

QVariantList Connections::servers() const {
    const QHash<QString, QString> where =
        scopes(m_claudeJson, m_folder, readAll(m_folder + "/.mcp.json"));
    QVariantList list;
    for (const auto &value : m_mcp) {
        QVariantMap entry = value.toMap();
        const QString name = entry.value("name").toString();
        if (name.startsWith("claude.ai ") || name == "hub")
            continue;
        entry.insert("scope", where.value(name));
        list << entry;
    }
    return list;
}

QString Connections::hubUrl() const {
    const QJsonObject hub = QJsonDocument::fromJson(m_claudeJson)
                                .object().value("mcpServers").toObject().value("hub").toObject();
    const QString configured = hub.value("url").toString();
    if (!configured.isEmpty())
        return configured;
    // Not a secret: the address the server module keeps next to the token.
    for (QString line : QString::fromUtf8(readAll(m_paths.secretsFile)).split('\n')) {
        line = line.trimmed();
        if (line.startsWith("export "))
            line = line.mid(7).trimmed();
        if (line.startsWith("JARVIS_HUB_MCP_URL="))
            return line.mid(19).trimmed().remove('"').remove('\'');
    }
    return {};
}

QString Connections::hubToken() const {
    const QJsonObject headers = QJsonDocument::fromJson(m_claudeJson)
                                    .object().value("mcpServers").toObject().value("hub").toObject()
                                    .value("headers").toObject();
    for (auto it = headers.begin(); it != headers.end(); ++it)
        if (it.key().compare("Authorization", Qt::CaseInsensitive) == 0 && it.value().toString().startsWith("Bearer "))
            return it.value().toString().mid(7).trimmed();
    for (QString line : QString::fromUtf8(readAll(m_paths.secretsFile)).split('\n')) {
        line = line.trimmed();
        if (line.startsWith("export "))
            line = line.mid(7).trimmed();
        if (line.startsWith("JARVIS_HUB_TOKEN="))
            return line.mid(17).trimmed().remove('"').remove('\'');
    }
    return {};
}

QString Connections::hubEmail() const {
    const QJsonObject headers = QJsonDocument::fromJson(m_claudeJson)
                                    .object().value("mcpServers").toObject().value("hub").toObject()
                                    .value("headers").toObject();
    for (auto it = headers.begin(); it != headers.end(); ++it)
        if (it.key().compare("x-emily-user-email", Qt::CaseInsensitive) == 0)
            return it.value().toString();
    return {};
}

// ---- fixing ----

void Connections::fix(const QString &id) {
    bool connector = id == "gmail" || id == "calendar" || id == "slack" || id == "vercel-mcp" || id == "supabase";
    if (!connector)   // any other connector of the Claude account
        for (const auto &value : m_mcp)
            connector = connector || (value.toMap().value("name").toString().startsWith("claude.ai ")
                                      && connectorId(value.toMap().value("name").toString().mid(10).simplified()) == id);
    if (connector) {
        QDesktopServices::openUrl(QUrl(kConnectorsPage));
        return;
    }
    if (id == "github" && !m_paths.gh.isEmpty()) {
        startLogin("github", m_paths.gh,
                   {"auth", "login", "--web", "--hostname", "github.com", "--git-protocol", "https", "--skip-ssh-key"});
        return;
    }
    if (id == "vercel" && !m_paths.vercel.isEmpty()) {
        // vercel login only prints its sign-in link to a terminal, so script(1)
        // gives it one. It opens the browser itself.
#ifdef Q_OS_MACOS
        if (!m_paths.script.isEmpty())
            startLogin("vercel", m_paths.script, {"-q", "/dev/null", m_paths.vercel, "login"});
#else
        if (!m_paths.script.isEmpty())
            startLogin("vercel", m_paths.script, {"-qfec", shellQuote(m_paths.vercel) + " login", "/dev/null"});
#endif
        else
            startLogin("vercel", m_paths.vercel, {"login"});
        return;
    }
    if (id == "discord" && m_discordState == "off") {
        m_discordState = "checking";
        emit changed();
        run(m_paths.systemctl, {"--user", "enable", "--now", "jarvis-discord.service"}, 20000,
            [this](int code, const QString &out) {
                if (code != 0)
                    emit problem(tr("Couldn't turn on Discord alerts: %1").arg(lastLine(out)));
                checkDiscord();
            });
    }
}

void Connections::turnOffDiscord() {
    if (m_discordState != "ok")
        return;
    m_discordState = "checking";
    emit changed();
    run(m_paths.systemctl, {"--user", "disable", "--now", "jarvis-discord.service"}, 20000,
        [this](int, const QString &) { checkDiscord(); });
}

void Connections::startLogin(const QString &id, const QString &program, const QStringList &args) {
    if (m_login)
        return;
    auto *process = new QProcess(this);
    m_login = process;
    m_loginFor = id;
    m_loginOutput.clear();
    m_loginCode.clear();
    m_loginUrl.clear();
    process->setProcessChannelMode(QProcess::MergedChannels);
    process->setProcessEnvironment(Backend::claudeEnvironment(QProcessEnvironment::systemEnvironment()));
    process->setWorkingDirectory(QDir::homePath());
    connect(process, &QProcess::readyRead, this, [this, process, id] {
        m_loginOutput = (m_loginOutput + QString::fromUtf8(process->readAll())).right(8000);
        const QString code = findCode(m_loginOutput);
        QString url = findUrl(m_loginOutput);
        if (id == "github" && !code.isEmpty())
            url = kGitHubDevicePage;  // gh prints the link but doesn't open it when it has no terminal
        if (code == m_loginCode && url == m_loginUrl)
            return;
        const bool first = m_loginUrl.isEmpty() && !url.isEmpty();
        m_loginCode = code;
        m_loginUrl = url;
        if (first && id == "github")
            QDesktopServices::openUrl(QUrl(url));
        emit changed();
    });
    auto finish = [this, process, id] {
        if (process->property("done").toBool())
            return;
        process->setProperty("done", true);
        const bool cancelled = process->property("cancelled").toBool();
        const bool ok = process->error() != QProcess::FailedToStart && process->exitStatus() == QProcess::NormalExit
                        && process->exitCode() == 0;
        const QString output = m_loginOutput;
        process->deleteLater();
        m_login = nullptr;
        m_loginFor.clear();
        m_loginCode.clear();
        m_loginUrl.clear();
        emit changed();
        const QString name = id == "github" ? QStringLiteral("GitHub") : QStringLiteral("Vercel");
        if (ok)
            emit done(tr("%1 is connected.").arg(name));
        else if (!cancelled)
            emit problem(tr("Signing in to %1 didn't finish. %2").arg(name, lastLine(output)).trimmed());
        if (id == "github")
            checkGitHub();
        else
            checkVercel();
    };
    connect(process, &QProcess::finished, this, finish);
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish();
    });
    // Nobody finishes a browser sign-in after ten minutes.
    QTimer::singleShot(600000, process, [process] { process->kill(); });
    emit changed();
    process->start(program, args);
    process->closeWriteChannel();
}

void Connections::cancelLogin() {
    if (!m_login)
        return;
    m_login->setProperty("cancelled", true);
    m_login->kill();
}

void Connections::openLoginPage() {
    if (!m_loginUrl.isEmpty())
        QDesktopServices::openUrl(QUrl(m_loginUrl));
}

// ---- the Hub ----

bool Connections::connectHub(const QString &rawUrl, const QString &rawToken, const QString &rawEmail) {
    const QString url = rawUrl.trimmed();
    const QString token = rawToken.trimmed().isEmpty() ? hubToken() : rawToken.trimmed();
    const QString email = rawEmail.trimmed();
    static const QRegularExpression space("\\s");
    static const QRegularExpression address("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$");
    if (m_paths.claude.isEmpty() || m_working)
        return false;
    if (!(url.startsWith("https://") || url.startsWith("http://")) || url.contains(space)) {
        emit problem(tr("The Hub address should start with https://"));
        return false;
    }
    if (token.contains(space) || token.contains('\'') || token.contains('"')) {
        emit problem(tr("That token has spaces or quotes in it. Copy it again."));
        return false;
    }
    if (!email.isEmpty() && !address.match(email).hasMatch()) {
        emit problem(tr("That email address doesn't look right."));
        return false;
    }

    // Kept the way the kit keeps tokens: secrets.env, mode 600.
    QDir().mkpath(QFileInfo(m_paths.secretsFile).absolutePath());
    QList<QPair<QString, QString>> values{{"JARVIS_HUB_MCP_URL", url}};
    if (!token.isEmpty())
        values.append({"JARVIS_HUB_TOKEN", token});
    const QString text = upsertSecrets(QString::fromUtf8(readAll(m_paths.secretsFile)), values);
    QFile file(m_paths.secretsFile);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit problem(tr("Couldn't save the token in %1.").arg(m_paths.secretsFile));
        return false;
    }
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    file.write(text.toUtf8());
    file.close();

    QStringList add{"mcp", "add", "--scope", "user", "--transport", "http", "hub", url};
    if (!token.isEmpty())
        add << "--header" << "Authorization: Bearer " + token;
    if (!email.isEmpty())
        add << "--header" << "x-emily-user-email: " + email;
    const QString scope = scopes(m_claudeJson, m_folder, {}).value("hub");
    m_working = true;
    emit changed();
    auto addIt = [this, add] {
        run(m_paths.claude, add, 60000, [this](int code, const QString &out) {
            m_working = false;
            if (code == 0)
                emit done(tr("The Hub is connected. New chats can use it."));
            else
                emit problem(tr("Claude Code didn't add the Hub: %1").arg(lastLine(out)));
            emit changed();
            checkMcp();
        });
    };
    if (scope.isEmpty())
        addIt();
    else  // replace the one there (same name), wherever it was added
        run(m_paths.claude, {"mcp", "remove", "hub", "--scope", scope}, 60000,
            [addIt](int, const QString &) { addIt(); }, m_folder);
    return true;
}

// ---- custom MCP servers ----

bool Connections::validName(const QString &name) {
    static const QRegularExpression safe("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$");
    return safe.match(name).hasMatch() && name != "hub";
}

QStringList Connections::addArguments(const QString &rawName, const QString &rawTarget, const QString &scope) {
    const QString name = rawName.trimmed();
    const QString target = rawTarget.trimmed();
    if (!validName(name) || target.isEmpty() || !QStringList{"user", "local"}.contains(scope))
        return {};
    if (target.startsWith("https://") || target.startsWith("http://")) {
        if (target.contains(QRegularExpression("\\s")))
            return {};
        const bool sse = QUrl(target).path().endsWith("/sse");
        return {"mcp", "add", "--scope", scope, "--transport", sse ? "sse" : "http", name, target};
    }
    const QStringList command = QProcess::splitCommand(target);
    if (command.isEmpty())
        return {};
    return QStringList{"mcp", "add", "--scope", scope, name, "--"} + command;
}

bool Connections::addServer(const QString &name, const QString &target, bool folderOnly) {
    const QStringList args = addArguments(name, target, folderOnly ? "local" : "user");
    if (args.isEmpty()) {
        emit problem(validName(name.trimmed())
                         ? tr("Give a web address (https://…) or the command that starts the server.")
                         : tr("Use a short name: letters, numbers, dashes (and not “hub”)."));
        return false;
    }
    if (m_paths.claude.isEmpty() || m_working)
        return false;
    runClaude(args, m_folder, tr("Added %1. New chats can use it.").arg(name.trimmed()),
              tr("Claude Code didn't add it: %1"));
    return true;
}

void Connections::removeServer(const QString &name, const QString &scope) {
    if (!validName(name) || !QStringList{"user", "local", "project"}.contains(scope) || m_paths.claude.isEmpty()
        || m_working)
        return;
    runClaude({"mcp", "remove", name, "--scope", scope}, m_folder, tr("Removed %1.").arg(name),
              tr("Claude Code didn't remove it: %1"));
}

void Connections::runClaude(const QStringList &args, const QString &directory, const QString &okMessage,
                            const QString &failMessage) {
    m_working = true;
    emit changed();
    run(m_paths.claude, args, 60000, [this, okMessage, failMessage](int code, const QString &out) {
        m_working = false;
        if (code == 0)
            emit done(okMessage);
        else
            emit problem(failMessage.arg(lastLine(out)));
        emit changed();
        checkMcp();
    }, directory);
}

// ---- parsing ----

QVariantList Connections::parseMcpList(const QString &output) {
    // "claude.ai Gmail: https://… - ✔ Connected", "hub: https://… (HTTP) - ! Needs authentication",
    // "files: npx -y server - ✗ Failed to connect"
    QVariantList list;
    for (const QString &raw : plain(output).split('\n')) {
        const QString line = raw.trimmed();
        const int colon = line.indexOf(": ");
        const int dash = line.lastIndexOf(" - ");
        if (colon <= 0 || dash <= colon)
            continue;
        const QString state = line.mid(dash + 3).trimmed();
        QString status = "unknown";
        if (state.contains("authentication", Qt::CaseInsensitive))
            status = "auth";
        else if (state.startsWith(QString::fromUtf8("✗")) || state.contains("Failed", Qt::CaseInsensitive))
            status = "failed";
        else if (state.startsWith(QString::fromUtf8("✔")) || state.startsWith(QString::fromUtf8("✓"))
                 || state.contains("Connected"))
            status = "ok";
        else
            continue;  // not a server line ("Checking MCP server health…", warnings)
        QString target = line.mid(colon + 2, dash - colon - 2).trimmed();
        target.remove(QRegularExpression("\\s*\\((HTTP|SSE|stdio)\\)$", QRegularExpression::CaseInsensitiveOption));
        list.append(QVariantMap{{"name", line.left(colon).trimmed()}, {"target", target}, {"status", status}});
    }
    return list;
}

QString Connections::parseGhAccount(const QString &output) {
    static const QRegularExpression account(R"(Logged in to \S+ (?:account|as) ([A-Za-z0-9-]+))");
    return account.match(plain(output)).captured(1);
}

QString Connections::findCode(const QString &output) {
    static const QRegularExpression code(R"(\b([A-Z0-9]{4}-[A-Z0-9]{4})\b)");
    return code.match(plain(output)).captured(1);
}

QString Connections::findUrl(const QString &output) {
    static const QRegularExpression link(R"(https://[^\s\x1b\x07]+)");
    return link.match(plain(output)).captured(0);
}

QString Connections::upsertSecrets(const QString &text, const QList<QPair<QString, QString>> &values) {
    QStringList lines = text.isEmpty() ? QStringList() : text.split('\n');
    if (!lines.isEmpty() && lines.last().isEmpty())
        lines.removeLast();
    for (const auto &[key, value] : values) {
        bool found = false;
        for (QString &line : lines) {
            QString t = line.trimmed();
            if (t.startsWith("export "))
                t = t.mid(7).trimmed();
            if (t.startsWith(key + "=")) {
                if (!found)
                    line = key + "=" + value;
                else
                    line = "#" + line;  // a second copy would win in some readers
                found = true;
            }
        }
        if (!found)
            lines << key + "=" + value;
    }
    return lines.join('\n') + '\n';
}

QHash<QString, QString> Connections::scopes(const QByteArray &claudeJson, const QString &folder,
                                            const QByteArray &projectMcpJson) {
    QHash<QString, QString> where;
    const QJsonObject root = QJsonDocument::fromJson(claudeJson).object();
    for (const QString &name : root.value("mcpServers").toObject().keys())
        where.insert(name, "user");
    for (const QString &name : QJsonDocument::fromJson(projectMcpJson).object().value("mcpServers").toObject().keys())
        where.insert(name, "project");
    const QJsonObject project = root.value("projects").toObject().value(QDir::cleanPath(folder)).toObject();
    for (const QString &name : project.value("mcpServers").toObject().keys())
        where.insert(name, "local");  // local wins, as in Claude Code
    return where;
}
