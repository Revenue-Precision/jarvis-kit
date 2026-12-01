#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

// Where the Jarvis kit keeps things. Tests point every path at a temp
// directory with fake scripts.
struct KitPaths {
    QString bin;          // ~/.local/bin: jarvis-ctl, jarvis-backlog, jarvis-agent, jtask, ...
    QString config;       // ~/.config/jarvis: agents.json, kit.env
    QString share;        // ~/.local/share/jarvis: jobs/, night/
    QString briefs;       // $JARVIS_BRIEFS_DIR, else ~/Work/briefs
    QString claudeHome;   // ~/.claude: commands/ and skills/

    static KitPaths defaults();
    // A value from kit.env (KEY=value lines, $HOME expanded), or empty.
    static QString kitEnv(const QString &configDir, const QString &key);
};

// The Jarvis panel's views, for the chat window. Everything comes from the
// same commands and files the Omarchy bar panel (jarviskit.panel) uses, run
// with fixed argument lists: jarvis-ctl for the switches, jarvis-backlog for
// PRs and the backlog, jarvis-stats and jarvis-insights for usage, jtask for
// the night list, agents.json and the jobs folder for agents. Without the kit
// (`available` false) the window shows only the chat and the commands list.
class Kit : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool hasWork READ hasWork CONSTANT)
    Q_PROPERTY(bool hasNight READ hasNight CONSTANT)
    Q_PROPERTY(QVariantMap status READ status NOTIFY statusChanged)
    Q_PROPERTY(QVariantMap stats READ stats NOTIFY statsChanged)
    Q_PROPERTY(QVariantMap insights READ insights NOTIFY statsChanged)
    Q_PROPERTY(QString period READ period WRITE setPeriod NOTIFY statsChanged)
    Q_PROPERTY(bool tipsLoading READ tipsLoading NOTIFY statsChanged)
    Q_PROPERTY(QVariantList prs READ prs NOTIFY workChanged)
    Q_PROPERTY(QVariantList backlog READ backlog NOTIFY workChanged)
    Q_PROPERTY(bool workLoading READ workLoading NOTIFY workChanged)
    Q_PROPERTY(QStringList started READ started NOTIFY workChanged)
    Q_PROPERTY(QVariantList agents READ agents NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList night READ night NOTIFY nightChanged)
    Q_PROPERTY(QString nightReport READ nightReport NOTIFY nightChanged)
    Q_PROPERTY(QVariantList briefs READ briefs NOTIFY briefsChanged)
    // The agents view (Crew), from jarvis-crew; hasCrew is false without it
    // (no kit, or a kit from before it), and the Agents tab shows the list.
    Q_PROPERTY(bool hasCrew READ hasCrew NOTIFY crewChanged)
    Q_PROPERTY(bool crewLoaded READ crewLoaded NOTIFY crewChanged)
    Q_PROPERTY(QString crewError READ crewError NOTIFY crewChanged)
    Q_PROPERTY(QVariantMap crew READ crew NOTIFY crewChanged)
    Q_PROPERTY(QVariantList crewSuggestions READ crewSuggestions NOTIFY crewChanged)
    Q_PROPERTY(QVariantMap crewSettings READ crewSettings NOTIFY crewChanged)
    Q_PROPERTY(QVariantMap crewChats READ crewChats NOTIFY crewChatsChanged)
    Q_PROPERTY(QStringList crewAsking READ crewAsking NOTIFY crewChatsChanged)
    Q_PROPERTY(bool councilRunning READ councilRunning NOTIFY crewChanged)
    Q_PROPERTY(QStringList crewPending READ crewPending NOTIFY crewChanged)

public:
    explicit Kit(const KitPaths &paths = KitPaths::defaults(), QObject *parent = nullptr);
    ~Kit() override;

    bool available() const;
    bool hasWork() const { return available() && isProgram("jarvis-backlog"); }
    bool hasNight() const { return available() && isProgram("jtask"); }
    QVariantMap status() const { return m_status; }
    QVariantMap stats() const { return m_stats; }
    QVariantMap insights() const { return m_insights; }
    QString period() const { return m_period; }
    void setPeriod(const QString &period);
    bool tipsLoading() const { return m_tipsLoading; }
    QVariantList prs() const { return m_prs; }
    QVariantList backlog() const { return m_backlog; }
    bool workLoading() const { return m_prsLoading || m_backlogLoading; }
    QStringList started() const { return m_started; }
    QVariantList agents() const { return m_agents; }
    QVariantList jobs() const { return m_jobs; }
    QVariantList night() const { return m_night; }
    QString nightReport() const { return m_nightReport; }
    QVariantList briefs() const { return m_briefs; }
    bool hasCrew() const { return available() && isProgram("jarvis-crew"); }
    bool crewLoaded() const { return m_crewLoaded; }
    QString crewError() const { return m_crewError; }
    QVariantMap crew() const { return m_crew; }
    QVariantList crewSuggestions() const { return m_crewSuggestions; }
    QVariantMap crewSettings() const { return m_crewSettings; }
    QVariantMap crewChats() const { return m_crewChats; }
    QStringList crewAsking() const { return m_crewAsking; }
    bool councilRunning() const { return m_councilRunning; }
    QStringList crewPending() const { return m_crewPending; }

    // ---- loading (each one is cheap to call again) ----
    Q_INVOKABLE void refresh();          // jarvis-ctl status
    Q_INVOKABLE void loadStats();        // jarvis-stats + jarvis-insights for the period
    Q_INVOKABLE void newTips();          // jarvis-insights --refresh (asks Claude, about $0.001)
    Q_INVOKABLE void loadWork();         // jarvis-backlog prs / list --sync
    Q_INVOKABLE void loadAgents();       // agents.json and the jobs folder
    Q_INVOKABLE void loadNight();        // jtask json (Claude's list) and the latest night report
    Q_INVOKABLE void loadBriefs();       // the briefs folder

    // ---- the agents view: jarvis-crew, always with fixed argument lists ----
    Q_INVOKABLE void loadCrew();                         // list --json and suggestions --json
    Q_INVOKABLE void loadCrewChat(const QString &id);    // chat <id> --json
    Q_INVOKABLE bool crewAsk(const QString &id, const QString &message);  // ask <id> "<message>"
    Q_INVOKABLE void crewTalk(const QString &id);        // talk: a terminal, a new Claude session primed with the agent
    Q_INVOKABLE void crewResume(const QString &id);      // resume: the last run's Claude session
    Q_INVOKABLE void crewOpen(const QString &id);        // open: the full report in the reading window
    Q_INVOKABLE void crewRun(const QString &id);         // run: the agent now
    Q_INVOKABLE void crewCouncil(const QString &id);     // council [id]: new suggestions (a Claude call)
    Q_INVOKABLE void crewApply(const QString &suggestion);
    Q_INVOKABLE void crewSkip(const QString &suggestion);
    Q_INVOKABLE void crewAnswer(const QString &suggestion, const QString &answer);
    Q_INVOKABLE void crewSetting(const QString &kind, bool on);  // notes | improvements
    // The agent's last report, as text (at most 256 KB), or empty.
    Q_INVOKABLE QString crewReport(const QString &id) const;

    // ---- the panel's switches and buttons ----
    // voice, wake, gestures, saver, theme, nudges (jarvis-ctl set <key> on|off)
    Q_INVOKABLE void setSwitch(const QString &key, bool on);
    Q_INVOKABLE void setMotion(const QString &motion);  // auto, off, on
    Q_INVOKABLE void startFocus(int minutes);
    Q_INVOKABLE void stopFocus();
    Q_INVOKABLE void stopSpeaking();     // jarvis-dismiss
    Q_INVOKABLE void whereWasI();        // jarvis-whereami
    Q_INVOKABLE void look();             // jarvis-look
    Q_INVOKABLE void readBriefAloud();   // jarvis-brief say today
    Q_INVOKABLE void startBacklogItem(const QString &id);
    Q_INVOKABLE void openAgent(const QString &name);  // jarvis-agent open <name>: its terminal session
    Q_INVOKABLE void openJarvisTerminal();            // jarvis-session
    Q_INVOKABLE bool addToNight(const QString &text);
    // A Markdown file the views show in the reader: a brief, a job's report.
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE QString jobReport(const QString &id) const;

    // Custom slash commands and skills Claude Code has here: ~/.claude and the
    // working folder's .claude, each {name, description, kind}. Works without the kit.
    Q_INVOKABLE QVariantList slashCommands(const QString &folder) const;

    // Parsing, exposed for tests.
    static QVariantList parseAgents(const QByteArray &json);
    static QVariantList parseNight(const QByteArray &json);
    static QVariantMap parseJob(const QByteArray &json);
    static QString frontMatterValue(const QString &text, const QString &key);
    // jarvis-crew's JSON, checked and filled in: list --json (with "ok" false
    // when it isn't the contract's object), suggestions --json, chat <id> --json.
    // Times become milliseconds (lastMs, nextMs, nextReviewMs, atMs; 0 for none).
    static QVariantMap parseCrew(const QByteArray &json);
    static QVariantMap parseCrewSuggestions(const QByteArray &json);
    static QVariantList parseCrewChat(const QByteArray &json);
    static bool isCrewId(const QString &id);

signals:
    void statusChanged();
    void statsChanged();
    void workChanged();
    void agentsChanged();
    void nightChanged();
    void briefsChanged();
    void crewChanged();
    void crewChatsChanged();
    void problem(const QString &message);
    // A short confirmation from jarvis-crew ("Opened a terminal for eod.").
    void done(const QString &message);

private:
    QString program(const QString &name) const { return m_paths.bin + "/" + name; }
    bool isProgram(const QString &name) const;
    // Runs a kit program and hands its standard output to done (ok false when
    // it couldn't run, timed out or failed).
    void run(const QString &name, const QStringList &args, int timeoutMs,
             std::function<void(const QByteArray &, bool)> done);
    // The same, with standard error too (for a plain reason when it fails).
    void runFull(const QString &name, const QStringList &args, int timeoutMs,
                 std::function<void(const QByteArray &, const QByteArray &, bool)> done);
    // One jarvis-crew action: its line goes to done() or problem(), then the view reloads.
    void crewAction(const QStringList &args, int timeoutMs = 30000);
    QString crewReason(const QByteArray &out, const QByteArray &err, const QString &fallback) const;
    // Fire and forget, then read the switches again shortly after.
    void launch(const QString &name, const QStringList &args);

    KitPaths m_paths;
    QVariantMap m_status;
    QVariantMap m_stats;
    QVariantMap m_insights;
    QString m_period = "today";
    bool m_tipsLoading = false;
    QVariantList m_prs;
    QVariantList m_backlog;
    bool m_prsLoading = false;
    bool m_backlogLoading = false;
    QStringList m_started;
    QVariantList m_agents;
    QVariantList m_jobs;
    QVariantList m_night;
    QString m_nightReport;
    QVariantList m_briefs;
    bool m_statusLoading = false;
    bool m_crewLoaded = false;
    bool m_crewLoading = false;
    bool m_suggestionsLoading = false;
    bool m_councilRunning = false;
    QString m_crewError;
    QVariantMap m_crew;
    QVariantList m_crewSuggestions;
    QVariantMap m_crewSettings;
    QVariantMap m_crewChats;
    QStringList m_crewAsking;
    QStringList m_crewPending;   // suggestions being applied, skipped or answered
    QTimer m_settle;
    QList<QPointer<QProcess>> m_running;
};
