#pragma once

#include <QDateTime>
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>
#include <utility>

// Where the Jarvis kit keeps things. Tests point every path at a temp
// directory with fake scripts.
struct KitPaths {
    QString bin;          // ~/.local/bin: jarvis-ctl, jarvis-backlog, jarvis-agent, jtask, ...
    QString config;       // ~/.config/jarvis: agents.json, kit.env
    QString share;        // ~/.local/share/jarvis: jobs/, night/
    QString briefs;       // $JARVIS_BRIEFS_DIR, else ~/Work/briefs
    QString claudeHome;   // ~/.claude: commands/ and skills/
    QString state;        // ~/.local/state: brief/done, brief-watch's once-a-day stamp (empty: none)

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
    // what you approved (jarvis-approve) and the PRs merged for you, newest first, from jarvis/audit.jsonl
    Q_PROPERTY(QVariantList approved READ approved NOTIFY workChanged)
    Q_PROPERTY(bool workLoading READ workLoading NOTIFY workChanged)
    Q_PROPERTY(QStringList started READ started NOTIFY workChanged)
    Q_PROPERTY(QVariantList agents READ agents NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList night READ night NOTIFY nightChanged)
    Q_PROPERTY(QString nightReport READ nightReport NOTIFY nightChanged)
    Q_PROPERTY(QVariantList briefs READ briefs NOTIFY briefsChanged)
    // Your own tasks (jtask): "id" -> true when it is done, false while open.
    // The brief's checkboxes show and change these.
    Q_PROPERTY(QVariantMap tasks READ tasks NOTIFY tasksChanged)
    // The agents view, from jarvis-agents; hasAgentsView is false without it
    // (no kit, or a kit from before it), and the Agents tab shows the list.
    Q_PROPERTY(bool hasAgentsView READ hasAgentsView NOTIFY agentsViewChanged)
    Q_PROPERTY(bool agentsViewLoaded READ agentsViewLoaded NOTIFY agentsViewChanged)
    Q_PROPERTY(QString agentsViewError READ agentsViewError NOTIFY agentsViewChanged)
    Q_PROPERTY(QVariantMap agentsView READ agentsView NOTIFY agentsViewChanged)
    Q_PROPERTY(QVariantList agentSuggestions READ agentSuggestions NOTIFY agentsViewChanged)
    Q_PROPERTY(QVariantMap agentSettings READ agentSettings NOTIFY agentsViewChanged)
    Q_PROPERTY(QVariantMap agentChats READ agentChats NOTIFY agentChatsChanged)
    Q_PROPERTY(QStringList agentAsking READ agentAsking NOTIFY agentChatsChanged)
    Q_PROPERTY(bool reviewRunning READ reviewRunning NOTIFY agentsViewChanged)
    Q_PROPERTY(QStringList agentPending READ agentPending NOTIFY agentsViewChanged)
    // "plain" (the app's own look) or "hud"; changes at once when switched.
    Q_PROPERTY(QString agentsTheme READ agentsTheme NOTIFY agentsViewChanged)
    // Agent templates (jarvis-routine templates --json): the ready-made agents
    // New Agent offers. hasAgentTemplates is false without jarvis-routine (it
    // comes with Jarvis for Mac), and New Agent then asks in the chat as before.
    Q_PROPERTY(bool hasAgentTemplates READ hasAgentTemplates NOTIFY agentTemplatesChanged)
    Q_PROPERTY(QVariantList agentTemplates READ agentTemplates NOTIFY agentTemplatesChanged)
    Q_PROPERTY(QVariantList agentTemplateCategories READ agentTemplateCategories NOTIFY agentTemplatesChanged)
    Q_PROPERTY(bool agentTemplatesLoaded READ agentTemplatesLoaded NOTIFY agentTemplatesChanged)
    Q_PROPERTY(QString agentTemplatesError READ agentTemplatesError NOTIFY agentTemplatesChanged)
    // The key of the template being switched on, while jarvis-routine works.
    Q_PROPERTY(QString agentTemplateBusy READ agentTemplateBusy NOTIFY agentTemplatesChanged)
    // Make It Now on Today's empty brief: morning-brief is there, and it is running
    // (started here, or by brief-watch or another window: see lookForBrief).
    Q_PROPERTY(bool canMakeBrief READ canMakeBrief CONSTANT)
    Q_PROPERTY(bool makingBrief READ makingBrief NOTIFY briefsChanged)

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
    QVariantList approved() const { return m_approved; }
    // the approvals history from an audit log's text: [{kind: approved|merged, title, ts, url}], newest first
    static QVariantList parseApproved(const QByteArray &auditJsonl, int limit = 60);
    bool workLoading() const { return m_prsLoading || m_backlogLoading; }
    QStringList started() const { return m_started; }
    QVariantList agents() const { return m_agents; }
    QVariantList jobs() const { return m_jobs; }
    QVariantList night() const { return m_night; }
    QVariantMap tasks() const { return m_tasks; }
    QString nightReport() const { return m_nightReport; }
    QVariantList briefs() const { return m_briefs; }
    bool hasAgentsView() const { return available() && isProgram("jarvis-agents"); }
    bool agentsViewLoaded() const { return m_agentsViewLoaded; }
    QString agentsViewError() const { return m_agentsViewError; }
    QVariantMap agentsView() const { return m_agentsView; }
    QVariantList agentSuggestions() const { return m_agentSuggestions; }
    QVariantMap agentSettings() const { return m_agentSettings; }
    QVariantMap agentChats() const { return m_agentChats; }
    QStringList agentAsking() const { return m_agentAsking; }
    // While a review runs, whoever started it (the timer, a terminal, this window).
    bool reviewRunning() const { return m_reviewStarted || m_agentsView.value("reviewRunning").toBool(); }
    QString agentsTheme() const { return m_agentsTheme; }
    QStringList agentPending() const { return m_agentPending; }
    bool hasAgentTemplates() const { return isProgram("jarvis-routine"); }
    QVariantList agentTemplates() const { return m_agentTemplates; }
    QVariantList agentTemplateCategories() const { return m_agentTemplateCategories; }
    bool agentTemplatesLoaded() const { return m_agentTemplatesLoaded; }
    QString agentTemplatesError() const { return m_agentTemplatesError; }
    QString agentTemplateBusy() const { return m_agentTemplateBusy; }
    bool canMakeBrief() const { return isProgram("morning-brief"); }
    bool makingBrief() const { return m_briefPid > 0 || m_briefElsewhere || m_briefChecking; }
    // While pgrep is being asked whether a morning-brief is running (tests wait on it).
    bool lookingForBrief() const { return m_briefProbe; }

    // ---- loading (each one is cheap to call again) ----
    Q_INVOKABLE void refresh();          // jarvis-ctl status
    Q_INVOKABLE void loadStats();        // jarvis-stats + jarvis-insights for the period
    Q_INVOKABLE void newTips();          // jarvis-insights --refresh (asks Claude, about $0.001)
    Q_INVOKABLE void loadWork();         // jarvis-backlog prs / list --sync
    Q_INVOKABLE void loadAgents();       // agents.json and the jobs folder
    Q_INVOKABLE void loadNight();        // jtask json (Claude's list) and the latest night report
    Q_INVOKABLE void loadBriefs();       // the briefs folder
    Q_INVOKABLE void loadTasks();        // jtask json: which of your tasks are done

    // ---- the agents view: jarvis-agents, always with fixed argument lists ----
    Q_INVOKABLE void loadAgentsView();                         // list --json and suggestions --json
    Q_INVOKABLE void loadAgentChat(const QString &id);    // chat <id> --json
    Q_INVOKABLE bool agentAsk(const QString &id, const QString &message);  // ask <id> "<message>"
    Q_INVOKABLE void agentTalk(const QString &id);        // talk: a terminal, a new Claude session primed with the agent
    Q_INVOKABLE void agentResume(const QString &id);      // resume: the last run's Claude session
    // The same in a chat, no terminal: asks the kit what to open (jarvis-agents
    // talk|resume <id> --json, or jarvis-agent open <name> --json for kind
    // "session") and hands it over with agentChatReady. A kit from before
    // agents opened in a chat opens its terminal as it always did.
    Q_INVOKABLE void agentChat(const QString &kind, const QString &id);
    Q_INVOKABLE void agentOpen(const QString &id);        // open: the full report in the reading window
    Q_INVOKABLE void agentRun(const QString &id);         // run: the agent now
    Q_INVOKABLE void agentEnable(const QString &id);      // enable: switch its timer on here
    Q_INVOKABLE void agentDisable(const QString &id);     // disable: switch its timer off here
    Q_INVOKABLE void agentsReview(const QString &id);     // review [id]: new suggestions (a Claude call)
    Q_INVOKABLE void suggestionApply(const QString &suggestion);
    Q_INVOKABLE void suggestionSkip(const QString &suggestion);
    Q_INVOKABLE void suggestionAnswer(const QString &suggestion, const QString &answer);
    Q_INVOKABLE void agentsSetting(const QString &kind, bool on);  // notes | improvements
    Q_INVOKABLE void setAgentsTheme(const QString &theme);        // settings theme plain|hud
    // The agent's last report, as text (at most 256 KB), or empty.
    Q_INVOKABLE QString agentReport(const QString &id) const;

    // ---- agent templates (jarvis-routine) ----
    // templates --json, in the window's language where the catalogue has it (pt).
    Q_INVOKABLE void loadAgentTemplates(const QString &language = QString());
    // add --template <key> [--at "08:30"] [--watch <folder>]: switches it on (no
    // Claude call), then the templates and the agents are read again. A line
    // saying what is on and when goes to done(); agentTemplateSwitched says how
    // it went, with the kit's own words when it refused. agentTemplateSet does the
    // same with everything the person can make of a template (options: at, folder,
    // weekends, name, note), and also changes one that is already on.
    Q_INVOKABLE void agentTemplateSet(const QString &key, const QVariantMap &options, const QString &language = QString());
    Q_INVOKABLE void agentTemplateOn(const QString &key, const QString &at, const QString &folder,
                                     const QString &language = QString());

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
    // morning-brief now, as brief-watch runs it each morning (detached: it finishes
    // even if the window closes); the briefs reload once today's is written.
    // It starts nothing while a morning-brief is already running (it waits for that one),
    // or once today's brief is written (it shows it).
    Q_INVOKABLE void makeBrief();
    // Today's empty brief asks this now and then: it picks up a morning-brief that
    // brief-watch (first unlock after 07:00) or another window is making, and today's
    // brief once it's there. It starts nothing.
    Q_INVOKABLE void lookForBrief();
    Q_INVOKABLE void startBacklogItem(const QString &id);
    Q_INVOKABLE void openAgent(const QString &name);  // jarvis-agent open <name>: its terminal session
    Q_INVOKABLE void openJarvisTerminal();            // jarvis-session
    Q_INVOKABLE bool addToNight(const QString &text);
    // A Markdown file the views show in the reader: a brief, a job's report.
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE QString jobReport(const QString &id) const;
    // The file a job's report is in (for Continue in Chat), empty when there is none.
    Q_INVOKABLE QString jobReportPath(const QString &id) const;
    // The folder to carry on a report in: a job report's own working folder
    // (its job.json "cwd"), else empty.
    Q_INVOKABLE QString reportFolder(const QString &path) const;
    // Ticks a task off (jtask done <id>) or opens it again (jtask undo <id>), then reads the list again.
    Q_INVOKABLE void setTaskDone(int id, bool done);
    // A brief's Markdown with each "- [ ] #12 ..." task line made a checkbox
    // link ("jtask:12") that shows whether task 12 is done now. Lines for tasks
    // not in `tasks` are left as they are.
    static QString briefWithTasks(const QString &markdown, const QVariantMap &tasks);
    Q_INVOKABLE QString markTasks(const QString &markdown, const QVariantMap &tasks) const {
        return briefWithTasks(markdown, tasks);
    }

    // Custom slash commands and skills Claude Code has here: ~/.claude and the
    // working folder's .claude, each {name, description, kind}. Works without the kit.
    Q_INVOKABLE QVariantList slashCommands(const QString &folder) const;

    // Parsing, exposed for tests.
    static QVariantList parseAgents(const QByteArray &json);
    static QVariantList parseNight(const QByteArray &json);
    static QVariantMap parseTasks(const QByteArray &json);
    static QVariantMap parseJob(const QByteArray &json);
    static QString frontMatterValue(const QString &text, const QString &key);
    // jarvis-agents' JSON, checked and filled in: list --json (with "ok" false
    // when it isn't the contract's object), suggestions --json, chat <id> --json.
    // Times become milliseconds (lastMs, nextMs, nextReviewMs, atMs; 0 for none).
    static QVariantMap parseAgentsView(const QByteArray &json);
    static QVariantMap parseAgentSuggestions(const QByteArray &json);
    static QVariantList parseAgentChat(const QByteArray &json);
    static bool isAgentId(const QString &id);

signals:
    void statusChanged();
    void statsChanged();
    void workChanged();
    void agentsChanged();
    void nightChanged();
    void briefsChanged();
    void tasksChanged();
    void agentsViewChanged();
    void agentChatsChanged();
    void agentTemplatesChanged();
    void agentTemplateSwitched(const QString &key, bool ok, const QString &message);
    void problem(const QString &message);
    // A short confirmation from jarvis-agents ("Opened a terminal for eod.").
    void done(const QString &message);
    // What Backend::startAgentChat opens: {mode, key, id, name, title, cwd, prompt, sessionId}.
    void agentChatReady(const QVariantMap &about);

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
    // One jarvis-agents action: its line goes to done() or problem(), then the
    // view reloads; `after` hears whether it worked before that.
    void agentsAction(const QStringList &args, int timeoutMs = 30000, std::function<void(bool)> after = {});
    QString agentsReason(const QByteArray &out, const QByteArray &err, const QString &fallback) const;
    void readAgentTemplates(const QString &language, std::function<void()> after);
    // Fire and forget, then read the switches again shortly after.
    void launch(const QString &name, const QStringList &args);
    // The Agents tab's look as ~/.config/jarvis/agents-view.json names it
    // (jarvis-agents writes it on every change: this window's switch, the
    // voice, a terminal), else Plain. Read before the first frame and again
    // whenever the file changes, so the tab never shows one look, then another.
    QString configAgentsTheme() const;
    void followConfigTheme();
    void setShownAgentsTheme(const QString &theme);

    KitPaths m_paths;
    QVariantMap m_status;
    QVariantMap m_stats;
    QVariantMap m_insights;
    QString m_period = "today";
    bool m_tipsLoading = false;
    QVariantList m_prs;
    QVariantList m_backlog;
    QVariantList m_approved;
    bool m_prsLoading = false;
    bool m_backlogLoading = false;
    QStringList m_started;
    QVariantList m_agents;
    QVariantList m_jobs;
    QVariantList m_night;
    QVariantMap m_tasks;
    QString m_nightReport;
    QVariantList m_briefs;
    bool m_statusLoading = false;
    bool m_agentsViewLoaded = false;
    bool m_agentsViewLoading = false;
    bool m_suggestionsLoading = false;
    bool m_agentsViewReloadAgain = false;
    bool m_suggestionsReloadAgain = false;
    QString m_agentsTheme = "plain";
    int m_themeAsked = 0;     // how many times the look was switched here
    int m_themeWrites = 0;    // settings theme calls still running
    bool m_reviewStarted = false;
    QString m_agentsViewError;
    QVariantMap m_agentsView;
    QVariantList m_agentSuggestions;
    QVariantMap m_agentSettings;
    QVariantMap m_agentChats;
    QStringList m_agentAsking;
    QStringList m_agentPending;   // suggestions being applied, skipped or answered
    QVariantList m_agentTemplates;
    QVariantList m_agentTemplateCategories;
    bool m_agentTemplatesLoaded = false;
    QString m_agentTemplatesError;
    QString m_agentTemplateBusy;
    QTimer m_settle;
    QFileSystemWatcher m_configWatch;   // agents-view.json and its folder (it is replaced, not rewritten)
    QList<QPointer<QProcess>> m_running;
    // Make It Now: the detached morning-brief's process id while it runs, and the
    // timer that looks for today's brief (and for the process ending without one).
    qint64 m_briefPid = 0;
    int m_briefTicks = 0;
    QTimer m_briefWatch;
    bool todaysBriefWritten() const;
    void briefTick();
    // A morning-brief this window didn't start (brief-watch's, another window's) is running.
    bool m_briefElsewhere = false;
    QList<qint64> m_ownBriefPids;   // runs started here: once they've written the brief, only saying it is left
    QDateTime m_ownStamp;           // when makeBrief last wrote brief-watch's stamp
    // Make It Now has asked whether one is running before starting its own.
    bool m_briefChecking = false;
    QPointer<QProcess> m_briefProbe;   // pgrep, asked in the background (never waited for)
    bool stampSaysRunning() const;
    bool probeBriefElsewhere();
    void briefProbed(int running);
    void watchBriefElsewhere();
    void startBrief();
    void endBriefWatch(bool written);
};
