#pragma once

#include <QDateTime>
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
    QString personal;     // ~/.local/state/jarvis/personal: interview.json (jarvis-personal's state)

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
    // Today's numbers for the HUD, whatever period the Usage view shows.
    Q_PROPERTY(QVariantMap todayStats READ todayStats NOTIFY todayStatsChanged)
    Q_PROPERTY(QString period READ period WRITE setPeriod NOTIFY statsChanged)
    Q_PROPERTY(bool tipsLoading READ tipsLoading NOTIFY statsChanged)
    Q_PROPERTY(QVariantList prs READ prs NOTIFY workChanged)
    Q_PROPERTY(QVariantList backlog READ backlog NOTIFY workChanged)
    Q_PROPERTY(bool workLoading READ workLoading NOTIFY workChanged)
    Q_PROPERTY(QStringList started READ started NOTIFY workChanged)
    // Runs restarted from the inspector this session (their old ids).
    Q_PROPERTY(QStringList retried READ retried NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList agents READ agents NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList night READ night NOTIFY nightChanged)
    Q_PROPERTY(QString nightReport READ nightReport NOTIFY nightChanged)
    Q_PROPERTY(QVariantList briefs READ briefs NOTIFY briefsChanged)
    // "For you" (jarvis-human): the steps only the person can do, from agent
    // reports, their Hub tasks and their own list.
    Q_PROPERTY(bool hasHuman READ hasHuman CONSTANT)
    Q_PROPERTY(QVariantList human READ human NOTIFY humanChanged)
    Q_PROPERTY(int humanOpen READ humanOpen NOTIFY humanChanged)
    Q_PROPERTY(QString humanHub READ humanHub NOTIFY humanChanged)        // ok | off | error
    Q_PROPERTY(QString humanName READ humanName NOTIFY humanChanged)
    Q_PROPERTY(bool humanLoading READ humanLoading NOTIFY humanChanged)
    // The agent loop's lane on this machine (jarvis-loop status --json --cached):
    // {shown, state on|off|paused, why, lane, at, builds, reviews, running,
    // counts {stage: n}, waiting, cards [{code, title, stage, blocked, pr, product}]}.
    Q_PROPERTY(QVariantMap loop READ loop NOTIFY loopChanged)
    // The daily get-to-know-you question (jarvis-personal interview), so it
    // can be answered by typing. `question` is {waiting, text, topic, number,
    // count, asked (a question set exists today), closed}.
    Q_PROPERTY(bool hasInterview READ hasInterview NOTIFY questionChanged)
    Q_PROPERTY(QVariantMap question READ question NOTIFY questionChanged)
    Q_PROPERTY(bool questionBusy READ questionBusy NOTIFY questionChanged)

public:
    explicit Kit(const KitPaths &paths = KitPaths::defaults(), QObject *parent = nullptr);
    ~Kit() override;

    bool available() const;
    bool hasWork() const { return available() && isProgram("jarvis-backlog"); }
    bool hasNight() const { return available() && isProgram("jtask"); }
    bool hasHuman() const { return isProgram("jarvis-human"); }
    QVariantList human() const { return m_human; }
    int humanOpen() const { return m_humanOpen; }
    QString humanHub() const { return m_humanHub; }
    QString humanName() const { return m_humanName; }
    bool humanLoading() const { return m_humanLoading; }
    QVariantMap loop() const { return m_loop; }
    bool hasInterview() const;
    QVariantMap question() const { return m_question; }
    bool questionBusy() const { return m_questionBusy; }

    // ---- the daily question (jarvis-personal) ----
    Q_INVOKABLE void loadQuestion();     // reads interview.json; cheap
    // Typed answer, "skip" or "notnow". False when nothing is waiting, the
    // text is empty, or it would be read as skip / not now (see answerIntent).
    Q_INVOKABLE bool answerQuestion(const QString &text);
    Q_INVOKABLE bool skipQuestion();
    Q_INVOKABLE bool notNowQuestion();
    // Today's questions now, instead of waiting for the evening.
    Q_INVOKABLE bool askQuestionNow();
    // How jarvis-personal reads an answer's first words: "skip", "stop" or "".
    Q_INVOKABLE static QString answerIntent(const QString &text);
    // interview.json, checked: the map `question` holds (waiting false when
    // it isn't today's or is finished).
    static QVariantMap parseInterview(const QByteArray &json, const QString &today);
    QVariantMap status() const { return m_status; }
    QVariantMap stats() const { return m_stats; }
    QVariantMap insights() const { return m_insights; }
    QVariantMap todayStats() const { return m_todayStats; }
    QString period() const { return m_period; }
    void setPeriod(const QString &period);
    bool tipsLoading() const { return m_tipsLoading; }
    QVariantList prs() const { return m_prs; }
    QVariantList backlog() const { return m_backlog; }
    bool workLoading() const { return m_prsLoading || m_backlogLoading; }
    QStringList started() const { return m_started; }
    QStringList retried() const { return m_retried; }
    QVariantList agents() const { return m_agents; }
    QVariantList jobs() const { return m_jobs; }
    QVariantList night() const { return m_night; }
    QString nightReport() const { return m_nightReport; }
    QVariantList briefs() const { return m_briefs; }

    // ---- loading (each one is cheap to call again) ----
    Q_INVOKABLE void refresh();          // jarvis-ctl status
    Q_INVOKABLE void loadStats();        // jarvis-stats + jarvis-insights for the period
    Q_INVOKABLE void loadTodayStats();   // jarvis-stats --json today, for the HUD
    Q_INVOKABLE void newTips();          // jarvis-insights --refresh (asks Claude, about $0.001)
    Q_INVOKABLE void loadWork();         // jarvis-backlog prs / list --sync
    Q_INVOKABLE void loadAgents();       // agents.json and the jobs folder
    Q_INVOKABLE void loadNight();        // jtask json (Claude's list) and the latest night report
    Q_INVOKABLE void loadBriefs();       // the briefs folder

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
    // jarvis-human list --json (refresh: read the Hub now, not from its cache).
    Q_INVOKABLE void loadHuman(bool refresh = false);
    // done | undo | snooze | unsnooze on one step; `arg` is snooze's days or date.
    Q_INVOKABLE bool humanAction(const QString &action, const QString &uid, const QString &arg = QString());
    Q_INVOKABLE bool addHuman(const QString &text);
    // The loop's last pass, from its status.json (no Hub call); cheap.
    Q_INVOKABLE void loadLoop();
    // A Markdown file the views show in the reader: a brief, a job's report.
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE QString jobReport(const QString &id) const;
    // Run a finished or failed job again, the way it was first started: an
    // agent's run through `jarvis-agent run <name> <task>`, anything else
    // through `jarvis-do [--cwd DIR] --source retry <task>`. False when the
    // job can't be found or is still running.
    Q_INVOKABLE bool retryJob(const QString &id);
    // The first GitHub pull request link in a job's report or spoken line.
    Q_INVOKABLE QString jobPrUrl(const QString &id) const;

    // Custom slash commands and skills Claude Code has here: ~/.claude and the
    // working folder's .claude, each {name, description, kind}. Works without the kit.
    Q_INVOKABLE QVariantList slashCommands(const QString &folder) const;

    // Parsing, exposed for tests.
    static QVariantList parseAgents(const QByteArray &json);
    // What retryJob runs for a job.json: {program, args}, or empty. `agents`
    // is parseAgents' list; `jobsDir` is where plain jobs keep their folder
    // (a job that ran there gets no --cwd).
    static QVariantMap retryPlan(const QByteArray &jobJson, const QVariantList &agents, const QString &jobsDir);
    static QString findPrUrl(const QString &text);
    // The JSON jarvis-human prints, checked: {open, hub, me, items}. Items
    // without a valid id are dropped.
    static QVariantMap parseHuman(const QByteArray &json);
    static bool validHumanId(const QString &uid);
    // jarvis-loop's status JSON, checked and summed up for the view (the map
    // `loop` holds). shown is false when the lane is off and has no cards.
    static QVariantMap parseLoop(const QByteArray &json, const QDateTime &now = QDateTime::currentDateTime());
    static QString loopEventText(const QVariantMap &event);
    static QVariantList parseNight(const QByteArray &json);
    static QVariantMap parseJob(const QByteArray &json);
    static QString frontMatterValue(const QString &text, const QString &key);

signals:
    void statusChanged();
    void statsChanged();
    void todayStatsChanged();
    void workChanged();
    void agentsChanged();
    void nightChanged();
    void briefsChanged();
    void humanChanged();
    void loopChanged();
    void questionChanged();
    // After an answer: what Jarvis said back ("Noted.", "Thanks, noted.", ...).
    void questionAnswered(const QString &reply);
    void problem(const QString &message);

private:
    QString program(const QString &name) const { return m_paths.bin + "/" + name; }
    bool isProgram(const QString &name) const;
    // Runs a kit program and hands its standard output to done (ok false when
    // it couldn't run, timed out or failed).
    void run(const QString &name, const QStringList &args, int timeoutMs,
             std::function<void(const QByteArray &, bool)> done);
    // Fire and forget, then read the switches again shortly after.
    void launch(const QString &name, const QStringList &args);

    KitPaths m_paths;
    QVariantMap m_status;
    QVariantMap m_stats;
    QVariantMap m_insights;
    QVariantMap m_todayStats;
    bool m_todayLoading = false;
    QString m_period = "today";
    bool m_tipsLoading = false;
    QVariantList m_prs;
    QVariantList m_backlog;
    bool m_prsLoading = false;
    bool m_backlogLoading = false;
    QStringList m_started;
    QStringList m_retried;
    QVariantList m_human;
    int m_humanOpen = 0;
    QString m_humanHub = "off";
    QString m_humanName;
    bool m_humanLoading = false;
    bool m_humanAgain = false;
    QVariantMap m_loop;
    QVariantMap m_question;
    bool m_questionBusy = false;
    bool sendAnswer(const QString &text);
    QVariantList m_agents;
    QVariantList m_jobs;
    QVariantList m_night;
    QString m_nightReport;
    QVariantList m_briefs;
    bool m_statusLoading = false;
    QTimer m_settle;
    QList<QPointer<QProcess>> m_running;
};
