#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

// The program Settings › Models talks to. Tests point it at a stand-in script;
// empty means the kit's model layer isn't on this computer.
struct ModelsPaths {
    QString program;   // the kit's ~/.local/bin/jarvis-models
    static ModelsPaths defaults();
};

// The other models Jarvis can hand work to, and a way to connect each from the
// window instead of a terminal: the command-line tools you are signed in to
// (ChatGPT through codex, Gemini), a model on this computer (Ollama, LM Studio)
// and services paid per use with an API key (xAI's Grok, OpenAI, ...).
// Everything goes through the kit's jarvis-models, with fixed argument lists:
// `connect --json` says what is there, and connect, disconnect, key, give,
// test, local and `set routing` change it. An API key is written to that
// program's standard input and to nothing else: it is never kept here, logged,
// or handed back to the window.
class Models : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool installed READ installed CONSTANT)
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)       // the overview has arrived once
    Q_PROPERTY(bool checking READ checking NOTIFY changed)
    // What is being changed right now ("connect:xai", "test:codex", "lookup:xai", "routing" ...), "" when nothing is.
    Q_PROPERTY(QString busy READ busy NOTIFY changed)
    Q_PROPERTY(bool working READ working NOTIFY changed)
    Q_PROPERTY(QString routing READ routing NOTIFY changed)  // off, suggest or on
    // [{tool, group: plan|here|key|other, what, found, url?, key_env?, has?, models: [...]}], as `connect --json` gives it
    Q_PROPERTY(QVariantList tools READ tools NOTIFY changed)
    Q_PROPERTY(QVariantList local READ local NOTIFY changed)     // the models Claude Code runs on this computer
    Q_PROPERTY(QVariantList claude READ claude NOTIFY changed)
    Q_PROPERTY(QStringList ready READ ready NOTIFY changed)      // found, not connected yet
    Q_PROPERTY(QString error READ error NOTIFY changed)          // why there is no overview
    Q_PROPERTY(QVariantMap tests READ tests NOTIFY changed)      // model name -> {ok, detail}: its last test
    Q_PROPERTY(QVariantMap offers READ offers NOTIFY changed)    // tool -> {ok, models, reason, why, ...}: what its server has

public:
    explicit Models(const ModelsPaths &paths = ModelsPaths::defaults(), QObject *parent = nullptr);
    ~Models() override;

    bool installed() const { return !m_paths.program.isEmpty(); }
    bool loaded() const { return m_loaded; }
    bool checking() const { return m_checking; }
    QString busy() const { return m_busy; }
    bool working() const { return !m_busy.isEmpty(); }
    QString routing() const { return m_routing; }
    QVariantList tools() const { return m_tools; }
    QVariantList local() const { return m_local; }
    QVariantList claude() const { return m_claude; }
    QStringList ready() const { return m_ready; }
    QString error() const { return m_error; }
    QVariantMap tests() const { return m_tests; }
    QVariantMap offers() const { return m_offers; }

    // Looks again (skipped while a look is still running).
    Q_INVOKABLE void refresh();
    // Each of these starts one change and says whether it started: false while another is
    // running, or when what it was given isn't usable. done() or problem() says how it went.
    // model: the name the tool has for the model ("" for the tool's own choice); key: an API
    // key to keep for it once it is connected ("" for none).
    Q_INVOKABLE bool connectTool(const QString &tool, const QString &model = {}, const QString &key = {});
    Q_INVOKABLE bool connectAll();
    Q_INVOKABLE bool remove(const QString &name);
    Q_INVOKABLE bool saveKey(const QString &name, const QString &key);
    Q_INVOKABLE bool test(const QString &name);
    // What a model takes ahead of Claude: kinds of task (none: nothing by itself), up to a tier.
    Q_INVOKABLE bool give(const QString &name, const QStringList &types, const QString &upTo);
    Q_INVOKABLE bool setRouting(bool on);
    // The model Claude Code runs on this computer (the one a chat can be put on).
    Q_INVOKABLE bool setLocal(const QString &name, bool on, const QString &model = {}, const QString &url = {});
    // Asks a service which models it has; key: the API key to ask with ("" for the one kept).
    Q_INVOKABLE bool lookUp(const QString &tool, const QString &key = {});
    Q_INVOKABLE void forgetOffer(const QString &tool);

    // What is and isn't usable, and the argument lists, exposed for tests.
    static bool validName(const QString &name);     // a tool or a model's name: letters, digits, . _ -
    static bool validModel(const QString &model);   // a model id as a service spells it (grok-4, models/gemini-pro, qwen3:8b)
    static bool validKey(const QString &key);
    static bool validUrl(const QString &url);
    static QStringList connectArguments(const QString &tool, const QString &model);
    static QStringList giveArguments(const QString &name, const QStringList &types, const QString &upTo);
    static QStringList localArguments(const QString &name, bool on, const QString &model, const QString &url);
    // What a test said, without the name it starts with: after the ✓ or the ✗.
    static QString testDetail(const QString &output);

signals:
    void changed();
    void problem(const QString &message);
    void done(const QString &message);

private:
    using Done = std::function<void(int code, const QString &out)>;
    void run(const QStringList &args, int timeoutMs, const QByteArray &input, Done done);
    bool begin(const QString &what);
    void finish();
    void change(const QString &what, const QStringList &args, const QString &okMessage, int timeoutMs = 30000);
    static QString firstLine(const QString &out);

    ModelsPaths m_paths;
    QList<QPointer<QProcess>> m_running;
    bool m_loaded = false;
    bool m_checking = false;
    QString m_busy;
    QString m_routing = "off";
    QVariantList m_tools;
    QVariantList m_local;
    QVariantList m_claude;
    QStringList m_ready;
    QString m_error;
    QVariantMap m_tests;
    QVariantMap m_offers;
};
