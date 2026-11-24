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

    // ---- loading (each one is cheap to call again) ----
    Q_INVOKABLE void refresh();          // jarvis-ctl status
    Q_INVOKABLE void loadStats();        // jarvis-stats + jarvis-insights for the period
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

signals:
    void statusChanged();
    void statsChanged();
    void workChanged();
    void agentsChanged();
    void nightChanged();
    void briefsChanged();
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
    QTimer m_settle;
    QList<QPointer<QProcess>> m_running;
};
