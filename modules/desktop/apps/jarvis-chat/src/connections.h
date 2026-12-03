#pragma once

#include <QHash>
#include <QSet>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

// The programs and files the Connections view reads. Tests point them at fake
// scripts in a temp directory; an empty program means it isn't installed.
struct ConnectionPaths {
    QString claude;       // Claude Code: `claude mcp list/add/remove`
    QString gh;           // GitHub CLI: `gh auth status`, `gh auth login --web`
    QString vercel;       // Vercel CLI: `vercel whoami`, `vercel login`
    QString script;       // util-linux script(1): gives `vercel login` the terminal it wants
    QString systemctl;    // the Discord alerts unit
    QString secretsFile;  // ~/.config/jarvis/secrets.env (mode 600), where the kit keeps tokens
    QString claudeJson;   // ~/.claude.json: which scope each MCP server was added in
    QString discordUnit;  // ~/.config/systemd/user/jarvis-discord.service, there when the work module has it
    QString agentsProgram;  // ~/.local/bin/jarvis-agent: the agents module (it uses the Supabase connector)

    static ConnectionPaths defaults();
};

// What Jarvis is connected to, and a one-click way to connect or fix each:
// the claude.ai connectors (Gmail, Google Calendar, Vercel, Supabase), the
// GitHub and Vercel command lines, the Hub's MCP server, Discord alerts, and
// any MCP server added by hand. Every check runs in the background, with the
// tools' own commands and fixed argument lists; logins use the tools' own
// browser flows. A token the Hub needs goes to secrets.env and to Claude
// Code's config, and is never handed back to the window.
class Connections : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList services READ services NOTIFY changed)
    Q_PROPERTY(QVariantList servers READ servers NOTIFY changed)
    Q_PROPERTY(bool checking READ checking NOTIFY changed)
    Q_PROPERTY(bool working READ working NOTIFY changed)
    Q_PROPERTY(QString loginFor READ loginFor NOTIFY changed)
    Q_PROPERTY(QString loginCode READ loginCode NOTIFY changed)
    Q_PROPERTY(QString loginUrl READ loginUrl NOTIFY changed)
    Q_PROPERTY(QString hubUrl READ hubUrl NOTIFY changed)
    Q_PROPERTY(QString hubEmail READ hubEmail NOTIFY changed)
    // Whether a Hub token is already kept (the token itself never leaves C++).
    Q_PROPERTY(bool hasHubToken READ hasHubToken NOTIFY changed)
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY changed)

public:
    explicit Connections(const ConnectionPaths &paths = ConnectionPaths::defaults(), QObject *parent = nullptr);
    ~Connections() override;

    QVariantList services() const;
    QVariantList servers() const;
    bool checking() const { return !m_pending.isEmpty(); }
    bool working() const { return m_working; }
    QString loginFor() const { return m_loginFor; }
    QString loginCode() const { return m_loginCode; }
    QString loginUrl() const { return m_loginUrl; }
    QString hubUrl() const;
    QString hubEmail() const;
    bool hasHubToken() const { return !hubToken().isEmpty(); }
    QString folder() const { return m_folder; }
    void setFolder(const QString &folder);

    // Checks everything again (each check is skipped while it is still running).
    Q_INVOKABLE void refresh();
    // The one-click fix for a service: a browser sign-in, the claude.ai
    // connectors page, or switching Discord alerts on.
    Q_INVOKABLE void fix(const QString &id);
    Q_INVOKABLE void cancelLogin();
    Q_INVOKABLE void openLoginPage();
    // The Hub's MCP server: the URL, its token (empty keeps the one already
    // kept; none at all when the Hub doesn't ask for one) and the person's work email the Hub knows them by.
    Q_INVOKABLE bool connectHub(const QString &url, const QString &token, const QString &email);
    Q_INVOKABLE void turnOffDiscord();
    // A custom MCP server: a URL (http) or a command line (stdio). folderOnly
    // adds it for the working folder only (Claude Code's "local" scope),
    // otherwise for every chat ("user").
    Q_INVOKABLE bool addServer(const QString &name, const QString &target, bool folderOnly);
    Q_INVOKABLE void removeServer(const QString &name, const QString &scope);

    // Parsing and argument building, exposed for tests.
    // `claude mcp list` → [{name, target, status: ok|auth|failed|unknown}]
    static QVariantList parseMcpList(const QString &output);
    // "Google Drive" -> "drive": a claude.ai connector's id, the one jarvis-agents gives it
    static QString connectorId(const QString &name);
    // `gh auth status` → the account name ("" when it can't tell)
    static QString parseGhAccount(const QString &output);
    // A sign-in's one-time code (ABCD-1234) and first https link, escapes removed.
    static QString findCode(const QString &output);
    static QString findUrl(const QString &output);
    // `claude mcp add` arguments, or empty when the name or target isn't usable.
    static QStringList addArguments(const QString &name, const QString &target, const QString &scope);
    static bool validName(const QString &name);
    // secrets.env with KEY=value set (replaced in place, else appended), other lines as they were.
    static QString upsertSecrets(const QString &text, const QList<QPair<QString, QString>> &values);
    // Where Claude Code keeps each server for this folder: name → user|local|project.
    static QHash<QString, QString> scopes(const QByteArray &claudeJson, const QString &folder,
                                          const QByteArray &projectMcpJson);

signals:
    void changed();
    void problem(const QString &message);
    void done(const QString &message);

private:
    using Done = std::function<void(int code, const QString &out)>;
    QProcess *run(const QString &program, const QStringList &args, int timeoutMs, Done done,
                  const QString &directory = {});
    void checkMcp();
    void checkGitHub();
    void checkVercel();
    void checkDiscord();
    void startLogin(const QString &id, const QString &program, const QStringList &args);
    void runClaude(const QStringList &args, const QString &directory, const QString &okMessage,
                   const QString &failMessage);
    QVariantMap mcpEntry(const QString &name) const;
    QString hubToken() const;
    QVariantMap connectorService(const QString &id, const QString &name, const QString &what,
                                 const QString &mcpName) const;

    ConnectionPaths m_paths;
    QString m_folder;
    QByteArray m_claudeJson;     // ~/.claude.json as last read (scopes, the Hub's address and email)
    QSet<QString> m_pending;     // checks still running: mcp, github, vercel, discord
    QVariantList m_mcp;          // the last `claude mcp list`
    bool m_mcpRead = false;
    bool m_mcpFailed = false;
    QString m_ghState = "checking";
    QString m_ghAccount;
    QString m_vercelState = "checking";
    QString m_vercelAccount;
    QString m_discordState = "checking";
    bool m_working = false;
    QPointer<QProcess> m_login;
    QString m_loginFor;
    QString m_loginOutput;
    QString m_loginCode;
    QString m_loginUrl;
    QList<QPointer<QProcess>> m_running;
};
