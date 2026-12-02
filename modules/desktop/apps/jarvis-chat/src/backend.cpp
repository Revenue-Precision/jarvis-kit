#include "backend.h"

#include <algorithm>
#include <QClipboard>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QJsonDocument>
#include <QMimeData>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QTextList>
#include <QUrl>

#include "filepicker.h"

namespace {
// Tool output can be huge (a whole file); the expanded view only needs the start.
constexpr int kResultLimit = 4000;
constexpr int kSpeakLimit = 1200;
}

BackendPaths BackendPaths::defaults() {
    BackendPaths paths;
    paths.dataDirectory = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/jarvis-chat";
    paths.settingsFile = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                         + "/jarvis-chat/settings.json";
    paths.claude = findProgram("claude");
    const QString say = QDir::homePath() + "/.local/bin/say";
    paths.say = QFileInfo(say).isExecutable() ? say : QString();
#ifdef Q_OS_MACOS
    // The Mac's own voice when the Jarvis kit's isn't there. Superwhisper's
    // Mac app has no command line to drive; macOS Dictation works instead.
    if (paths.say.isEmpty() && QFileInfo("/usr/bin/say").isExecutable())
        paths.say = "/usr/bin/say";
#else
    paths.superwhisper = findProgram("superwhisper");
#endif
    paths.agy = findProgram("agy");
    paths.agyModelsCache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)
                           + "/jarvis-chat/agy-models.tsv";
    paths.kitConfig = QDir::homePath() + "/.config/jarvis/kit.env";
    // A kit installed before kit.env existed still has its control script.
    const QString ctl = QDir::homePath() + "/.local/bin/jarvis-ctl";
    if (!QFileInfo::exists(paths.kitConfig) && QFileInfo(ctl).isExecutable())
        paths.kitConfig = ctl;
    paths.defaultFolder = QDir::homePath() + "/Work";
    if (!QDir(paths.defaultFolder).exists())
        paths.defaultFolder = QDir::homePath();
    return paths;
}

void BackendPaths::adoptLoginShellPath() {
#ifdef Q_OS_MACOS
    QString shell = qEnvironmentVariable("SHELL");
    if (shell.isEmpty() || !QFileInfo(shell).isExecutable())
        shell = "/bin/zsh";
    // Markers around it, since an interactive shell's startup can print.
    QProcess process;
    process.start(shell, {"-ilc", "printf '\\n__JARVIS_PATH__%s__JARVIS_PATH__\\n' \"$PATH\""});
    QString found;
    if (process.waitForFinished(4000)) {
        static const QRegularExpression marked("__JARVIS_PATH__(.*)__JARVIS_PATH__");
        found = marked.match(QString::fromUtf8(process.readAllStandardOutput())).captured(1).trimmed();
    } else {
        process.kill();
        process.waitForFinished(500);
    }
    // The usual places, in case the shell said nothing useful.
    const QString home = QDir::homePath();
    QStringList parts = found.split(':', Qt::SkipEmptyParts);
    for (const QString &extra : {home + "/.local/bin", home + "/.claude/local", QString("/opt/homebrew/bin"),
                                 QString("/usr/local/bin")})
        if (!parts.contains(extra))
            parts.append(extra);
    for (const QString &existing : qEnvironmentVariable("PATH").split(':', Qt::SkipEmptyParts))
        if (!parts.contains(existing))
            parts.append(existing);
    qputenv("PATH", parts.join(':').toUtf8());
#endif
}

QString BackendPaths::findProgram(const QString &name) {
    const QString home = QDir::homePath();
    const QString onPath = QStandardPaths::findExecutable(name);
    if (!onPath.isEmpty())
        return onPath;
    return QStandardPaths::findExecutable(name, {home + "/.local/share/mise/command-wrappers/bin",
                                                 home + "/.local/share/mise/shims", home + "/.local/bin",
                                                 home + "/.claude/local", home + "/.npm-global/bin",
                                                 "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"});
}

Backend::Backend(const BackendPaths &paths, FilePicker *picker, QObject *parent)
    : QObject(parent), m_paths(paths), m_store(paths.dataDirectory + "/conversations"), m_picker(picker) {
    loadAgyModels();
    loadSettings();
    if (!m_paths.agy.isEmpty()) {
        // Once now (in the background), then a few times a day.
        QTimer::singleShot(0, this, &Backend::refreshAgyModels);
        m_agyModelsRefresh.setInterval(6 * 60 * 60 * 1000);
        connect(&m_agyModelsRefresh, &QTimer::timeout, this, &Backend::refreshAgyModels);
        m_agyModelsRefresh.start();
    }
    if (m_picker) {
        connect(m_picker, &FilePicker::folderSelected, this,
                [this](const QUrl &url) { setWorkingFolder(url.toLocalFile()); });
        connect(m_picker, &FilePicker::filesSelected, this, [this](const QList<QUrl> &urls) {
            QVariantList list;
            for (const auto &url : urls)
                list.append(url);
            attachUrls(list);
        });
        connect(m_picker, &FilePicker::failed, this, &Backend::problem);
    }
    m_dictationPoll.setInterval(700);
    connect(&m_dictationPoll, &QTimer::timeout, this, &Backend::pollDictation);
}

Backend::~Backend() {
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(1000);
    }
    if (m_sayProcess) {
        m_sayProcess->kill();
        m_sayProcess->waitForFinished(500);
    }
    for (QProcess *process : {m_statusProcess.data(), m_loginProcess.data(), m_installProcess.data(),
                              m_agyModelsProcess.data()}) {
        if (process) {
            process->disconnect(this);
            process->kill();
            process->waitForFinished(500);
        }
    }
}

// ---- Conversations ----

QVariantList Backend::conversations() const {
    QVariantList list;
    for (const auto &c : m_store.search(m_searchQuery))
        list.append(QVariantMap{{"id", c.id}, {"title", c.title}, {"updated", c.updated}});
    return list;
}

void Backend::setSearchQuery(const QString &query) {
    if (query == m_searchQuery)
        return;
    m_searchQuery = query;
    emit conversationsChanged();
}

QString Backend::currentFolder() const {
    return m_current.id.isEmpty() || m_current.folder.isEmpty() ? m_workingFolder : m_current.folder;
}

QString Backend::displayFolder() const {
    return tildePath(currentFolder());
}

void Backend::newChat() {
    if (busy())
        return;
    m_current = {};
    m_entries.reset({});
    m_attachments.clear();
    adoptModel();
    emit attachmentsChanged();
    emit currentChanged();
}

void Backend::openConversation(const QString &id) {
    if (busy() || id == m_current.id)
        return;
    const Conversation c = m_store.load(id);
    if (c.id.isEmpty()) {
        emit problem(tr("That conversation couldn't be opened."));
        return;
    }
    m_current = c;
    m_entries.reset(c.entries);
    adoptModel();
    emit currentChanged();
}

void Backend::deleteConversation(const QString &id) {
    if (busy() && id == m_current.id)
        return;
    m_store.remove(id);
    if (id == m_current.id)
        newChat();
    emit conversationsChanged();
}

void Backend::save() {
    if (m_current.id.isEmpty())
        return;
    m_current.entries = m_entries.toJson();
    m_current.updated = QDateTime::currentMSecsSinceEpoch();
    QString error;
    if (!m_store.save(m_current, &error))
        emit problem(tr("Couldn't save this conversation: %1").arg(error));
    emit conversationsChanged();
}

// ---- Sending ----

QString Backend::promptFor(const QString &text, const QStringList &attachments) {
    if (attachments.isEmpty())
        return text;
    QString prompt = text.isEmpty() ? QStringLiteral("Please look at the attached files.") : text;
    prompt += "\n\nAttached files (read them from these paths):";
    for (const auto &path : attachments)
        prompt += "\n- " + path;
    return prompt;
}

QStringList Backend::claudeArguments(const QString &sessionId, const QString &model, const QString &effort) {
    QStringList args{"-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                     "--permission-mode", "auto"};
    if (!model.isEmpty())
        args << "--model" << model;
    if (!effort.isEmpty())
        args << "--effort" << effort;
    if (!sessionId.isEmpty())
        args << "--resume" << sessionId;
    return args;
}

QStringList Backend::agyArguments(const QString &conversationId, const QString &agyModel, const QString &prompt) {
    QStringList args{"--model", agyModel, "--output-format", "stream-json"};
    if (!conversationId.isEmpty())
        args << "--conversation" << conversationId;
    // One argument, so a message starting with "-" is never read as a flag.
    args << "--print=" + prompt;
    return args;
}

QVariantList Backend::modelChoices(const QList<AgyFamily> &gemini) {
    const QStringList all{"low", "medium", "high", "xhigh", "max"};
    auto claude = [&all](const QString &id, const QString &label) {
        return QVariantMap{{"id", id}, {"label", label}, {"engine", "claude"}, {"group", "Claude"}, {"efforts", all}};
    };
    QVariantList list{
        claude("", tr("Default")),
        claude("claude-opus-5-5", "Opus 5.5"),
        claude("claude-sonnet-5-5", "Sonnet 5.5"),
        claude("claude-haiku-5-5", "Haiku 5.5"),
        claude("claude-fable-5-2", "Fable 5.2"),
    };
    for (const AgyFamily &family : gemini)
        list.append(QVariantMap{{"id", family.id},
                                {"label", family.label},
                                {"engine", "agy"},
                                {"group", "Antigravity"},
                                {"efforts", family.efforts}});
    return list;
}

const AgyFamily *Backend::agyFamily(const QString &model) const {
    if (m_paths.agy.isEmpty())
        return nullptr;
    for (const AgyFamily &family : m_agyFamilies)
        if (family.id == model)
            return &family;
    return nullptr;
}

QString Backend::effortFor(const QString &model, const QString &effort) const {
    if (const AgyFamily *family = agyFamily(model))
        return AgyModels::effortFor(*family, effort);
    return effort;
}

QString Backend::modelLabel() const {
    QString label = tr("Default");
    for (const auto &choice : models())
        if (choice.toMap().value("id").toString() == m_model)
            label = choice.toMap().value("label").toString();
    // Gemini shows the level it will really run at (Carbon has no xhigh).
    const QString effort = agyFamily(m_model) ? effortFor(m_model, m_effort) : m_effort;
    return effort.isEmpty() ? label : label + " · " + effort;
}

void Backend::loadAgyModels() {
    QFile cache(m_paths.agyModelsCache);
    QList<AgyFamily> families;
    if (!m_paths.agyModelsCache.isEmpty() && cache.open(QIODevice::ReadOnly))
        families = AgyModels::parse(cache.readAll());
    m_agyFamilies = families.isEmpty() ? AgyModels::parse(AgyModels::builtIn()) : families;
}

void Backend::refreshAgyModels() {
    if (m_paths.agy.isEmpty() || m_agyModelsProcess)
        return;
    auto *process = new QProcess(this);
    process->setProcessEnvironment(environment());
    m_agyModelsProcess = process;
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        const QByteArray output = process->readAllStandardOutput();
        const QList<AgyFamily> families = AgyModels::parse(output);
        // A failed or empty listing keeps what there is (the cache or the built-in list).
        if (status != QProcess::NormalExit || code != 0 || families.isEmpty())
            return;
        if (!m_paths.agyModelsCache.isEmpty()) {
            QDir().mkpath(QFileInfo(m_paths.agyModelsCache).absolutePath());
            QSaveFile cache(m_paths.agyModelsCache);
            if (cache.open(QIODevice::WriteOnly) && cache.write(output) >= 0)
                cache.commit();
        }
        if (families == m_agyFamilies)
            return;
        m_agyFamilies = families;
        emit modelsChanged();
        emit modelChanged();  // the label's effort may now differ
    });
    connect(process, &QProcess::errorOccurred, this, [process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            process->deleteLater();
    });
    // agy is normally quick (about a second); a slow one is given up on.
    QTimer::singleShot(15000, process, [process] {
        if (process->state() != QProcess::NotRunning)
            process->kill();
    });
    process->start(m_paths.agy, {"models"});
}

void Backend::adoptModel() {
    const QString model = m_current.hasModel ? m_current.model : m_lastModel;
    const QString effort = m_current.hasModel ? m_current.effort : m_lastEffort;
    bool known = false;
    for (const auto &choice : models())
        known = known || choice.toMap().value("id").toString() == model;
    // A chat that used Gemini on a machine without agy falls back to the default.
    m_model = known ? model : QString();
    m_effort = efforts().contains(effort) ? effort : QString();
    emit modelChanged();
}

void Backend::setModel(const QString &model) {
    bool known = false;
    for (const auto &choice : models())
        known = known || choice.toMap().value("id").toString() == model;
    if (!known || model == m_model)
        return;
    m_model = model;
    m_lastModel = model;
    saveSettings();
    if (!m_current.id.isEmpty()) {
        m_current.model = m_model;
        m_current.effort = m_effort;
        m_current.hasModel = true;
        save();
    }
    emit modelChanged();
}

void Backend::setEffort(const QString &effort) {
    if (!efforts().contains(effort) || effort == m_effort)
        return;
    m_effort = effort;
    m_lastEffort = effort;
    saveSettings();
    if (!m_current.id.isEmpty()) {
        m_current.model = m_model;
        m_current.effort = m_effort;
        m_current.hasModel = true;
        save();
    }
    emit modelChanged();
}

// The same environment jarvis-session gives the Jarvis terminal: Claude's own
// config home, not one an Omarchy agent terminal may have redirected it to.
QProcessEnvironment Backend::claudeEnvironment(const QProcessEnvironment &base) {
    QProcessEnvironment env = base;
    env.remove("CLAUDE_CONFIG_DIR");
    env.insert("OMARCHY_AGENT_CLAUDE_HOME", "");
    // Nested inside another Claude Code session (an agent testing this app),
    // the child must not think it is that session.
    env.remove("CLAUDECODE");
    env.remove("CLAUDE_CODE_ENTRYPOINT");
    return env;
}

bool Backend::retry() {
    if (busy())
        return false;
    for (int row = m_entries.count() - 1; row >= 0; --row) {
        const QJsonObject entry = m_entries.at(row);
        if (entry.value("kind").toString() != "user")
            continue;
        QStringList files;
        for (const auto &value : entry.value("attachments").toArray())
            if (QFileInfo::exists(value.toString()))
                files.append(value.toString());
        m_attachments = files;
        emit attachmentsChanged();
        return send(entry.value("text").toString());
    }
    return false;
}

bool Backend::send(const QString &rawText) {
    const QString text = rawText.trimmed();
    if (busy() || (text.isEmpty() && m_attachments.isEmpty()))
        return false;

    if (m_current.id.isEmpty()) {
        m_current.id = ConversationStore::newId();
        m_current.title = ConversationStore::titleFrom(text.isEmpty() ? fileName(m_attachments.first()) : text);
        m_current.folder = m_workingFolder;
        m_current.created = QDateTime::currentMSecsSinceEpoch();
        m_current.model = m_model;
        m_current.effort = m_effort;
        m_current.hasModel = true;
        emit currentChanged();
    }

    // Claude and Gemini each keep their own thread; say so when the chat
    // moves from one to the other.
    const QString engine = usesAgy() ? "agy" : "claude";
    if (!m_current.lastEngine.isEmpty() && m_current.lastEngine != engine) {
        const bool fresh = engine == "agy" ? m_current.agySessionId.isEmpty() : m_current.sessionId.isEmpty();
        m_entries.append({{"kind", "notice"},
                          {"text", fresh ? tr("%1 starts fresh here: it hasn't seen the earlier messages in this chat.")
                                               .arg(engine == "agy" ? "Gemini" : "Claude")
                                         : tr("%1 hasn't seen what the other model wrote in this chat since its last reply.")
                                               .arg(engine == "agy" ? "Gemini" : "Claude")}});
    }
    m_current.lastEngine = engine;

    QJsonObject entry{{"kind", "user"}, {"text", text}};
    if (!m_attachments.isEmpty())
        entry.insert("attachments", QJsonArray::fromStringList(m_attachments));
    m_entries.append(entry);
    const QString prompt = promptFor(text, m_attachments);
    m_attachments.clear();
    emit attachmentsChanged();
    save();

    m_retried = false;
    startRun(prompt);
    return true;
}

void Backend::startRun(const QString &prompt) {
    m_runAgy = usesAgy();
    if (m_paths.claude.isEmpty() && !m_runAgy) {
        m_entries.append({{"kind", "error"},
                          {"text", tr("Claude Code isn't installed, so Jarvis can't answer. "
                                      "Use Install Claude Code on the welcome screen (start a new chat), "
                                      "then try again.")}});
        save();
        emit replyFinished(false);
        return;
    }
    if (!QDir(m_current.folder).exists()) {
        m_entries.append({{"kind", "error"},
                          {"text", tr("The working folder %1 doesn't exist any more. "
                                      "Pick another one in Settings and start a new chat.").arg(m_current.folder)}});
        save();
        emit replyFinished(false);
        return;
    }

    m_runPrompt = prompt;
    m_parser = StreamParser(m_runAgy ? StreamParser::Agy : StreamParser::Claude);
    m_stderr.clear();
    m_stopped = false;
    m_retryFresh = false;
    m_failed = false;
    m_needsPermission = false;
    m_resultText.clear();

    auto *process = new QProcess(this);
    process->setWorkingDirectory(m_current.folder);
    process->setProcessEnvironment(environment());
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        for (const auto &event : m_parser.feed(process->readAllStandardOutput()))
            handleEvent(event);
    });
    connect(process, &QProcess::readyReadStandardError, this,
            [this, process] { m_stderr += process->readAllStandardError(); });
    connect(process, &QProcess::finished, this, [this] { finishRun(); });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        m_stderr = (m_runAgy ? tr("Couldn't start the Antigravity CLI (%1): %2").arg(m_paths.agy, process->errorString())
                             : tr("Couldn't start Claude Code (%1): %2").arg(m_paths.claude, process->errorString()))
                       .toUtf8();
        finishRun();
    });

    m_process = process;
    emit busyChanged();
    if (m_runAgy)
        process->start(m_paths.agy, agyArguments(m_current.agySessionId,
                                                 agyFamily(m_model) ? AgyModels::modelFor(*agyFamily(m_model), m_effort)
                                                                    : m_model,
                                                 prompt));
    else
        process->start(m_paths.claude, claudeArguments(m_current.sessionId, m_model, m_effort));
    if (m_process != process)
        return;  // it failed to start and finishRun() already said so
    if (!m_runAgy)
        process->write(prompt.toUtf8());
    process->closeWriteChannel();
}

void Backend::handleEvent(const ChatEvent &event) {
    switch (event.kind) {
    case ChatEvent::Session: {
        QString &session = m_runAgy ? m_current.agySessionId : m_current.sessionId;
        if (event.text != session) {
            session = event.text;
            save();
        }
        break;
    }
    case ChatEvent::TextStart:
        m_entries.appendText({}, true);
        break;
    case ChatEvent::TextDelta:
        m_entries.appendText(event.text, false);
        break;
    case ChatEvent::Text:
        m_entries.appendText(event.text, true);
        break;
    case ChatEvent::ToolStart:
        m_entries.append({{"kind", "tool"},
                          {"toolId", event.id},
                          {"name", event.name},
                          {"label", describeTool(event.name, event.input, m_current.folder)},
                          {"detail", describeToolInput(event.name, event.input)},
                          {"running", true}});
        break;
    case ChatEvent::ToolResult: {
        QString result = event.text;
        if (result.size() > kResultLimit)
            result = result.left(kResultLimit) + "\n…";
        m_entries.update(m_entries.findTool(event.id),
                         {{"running", false}, {"failed", event.failed}, {"result", result}});
        if (event.failed && needsPermission(event.text))
            m_needsPermission = true;
        break;
    }
    case ChatEvent::Result:
        m_failed = event.failed;
        m_resultText = event.text;
        // A session Claude no longer has (its files were cleaned up) would
        // fail every message; start a fresh one instead, once.
        if (event.failed && !m_runAgy && event.text.contains("No conversation found") && !m_retried)
            m_retryFresh = true;
        break;
    }
}

void Backend::finishRun() {
    if (!m_process)
        return;
    QProcess *process = m_process;
    m_process = nullptr;
    for (const auto &event : m_parser.feed(process->readAllStandardOutput()))
        handleEvent(event);
    for (const auto &event : m_parser.finish())
        handleEvent(event);
    m_stderr += process->readAllStandardError();
    process->deleteLater();

    m_entries.settleRunning();
    bool ok = false;
    if (m_stopped) {
        m_entries.append({{"kind", "notice"}, {"text", tr("Stopped.")}});
    } else if (m_retryFresh) {
        m_retried = true;
        m_current.sessionId.clear();
        m_entries.append({{"kind", "notice"},
                          {"text", tr("The earlier session couldn't be found, so Jarvis is starting fresh.")}});
        save();
        emit busyChanged();
        startRun(m_runPrompt);
        return;
    } else if (!m_parser.sawResult() || m_failed) {
        QString message = m_parser.sawResult() ? m_resultText.trimmed() : QString();
        if (message.isEmpty())
            message = QString::fromUtf8(m_stderr).trimmed();
        if (message.isEmpty())
            message = m_parser.sawResult() ? tr("Jarvis ran into a problem and couldn't finish.")
                                           : m_runAgy ? tr("Gemini (agy) stopped unexpectedly (exit code %1).")
                                                                         .arg(process->exitCode())
                                           : tr("Claude Code stopped unexpectedly (exit code %1).")
                                                 .arg(process->exitCode());
        bool signedOut = false;
        message = friendlyError(message, &signedOut);
        if (signedOut && m_runAgy)
            message = tr("The Antigravity CLI isn't signed in. Run agy in a terminal once to sign in, then send "
                         "your message again.");
        else if (signedOut)
            setAuthState("signedOut");
        m_entries.append({{"kind", "error"}, {"text", message}});
    } else {
        ok = true;
        if (m_authState != "signedIn" && !m_runAgy)
            setAuthState("signedIn", m_account);
        // Without streamed text (an older CLI), the final result is the reply.
        if (m_entries.lastReply().isEmpty() && !m_resultText.trimmed().isEmpty())
            m_entries.appendText(m_resultText, true);
        if (m_readAloud)
            speak(m_entries.lastReply());
    }
    if (m_needsPermission && !m_stopped && !m_runAgy && !m_current.sessionId.isEmpty())
        m_entries.append({{"kind", "permission"},
                          {"text", tr("Jarvis needed your OK for a step and can't ask in a chat. "
                                      "Continue this chat in the terminal to approve it there.")}});
    save();
    emit busyChanged();
    emit replyFinished(ok);
}

void Backend::stop() {
    if (m_sayProcess && m_sayProcess->state() != QProcess::NotRunning)
        m_sayProcess->kill();
    if (!m_process)
        return;
    m_stopped = true;
    m_process->terminate();
    QPointer<QProcess> process = m_process;
    QTimer::singleShot(2000, this, [process] {
        if (process && process->state() != QProcess::NotRunning)
            process->kill();
    });
}

// ---- Settings ----

void Backend::loadSettings() {
    QFile file(m_paths.settingsFile);
    QJsonObject settings;
    if (file.open(QIODevice::ReadOnly))
        settings = QJsonDocument::fromJson(file.readAll()).object();
    m_workingFolder = settings.value("workingFolder").toString();
    if (m_workingFolder.isEmpty() || !QDir(m_workingFolder).exists())
        m_workingFolder = m_paths.defaultFolder;
    m_readAloud = settings.value("readAloud").toBool() && canReadAloud();
    m_lastModel = settings.value("model").toString();
    m_lastEffort = settings.value("effort").toString();
    adoptModel();
}

void Backend::saveSettings() {
    QDir().mkpath(QFileInfo(m_paths.settingsFile).absolutePath());
    QSaveFile file(m_paths.settingsFile);
    const QJsonObject settings{{"workingFolder", m_workingFolder},
                               {"readAloud", m_readAloud},
                               {"model", m_lastModel},
                               {"effort", m_lastEffort}};
    if (!file.open(QIODevice::WriteOnly) || file.write(QJsonDocument(settings).toJson()) < 0 || !file.commit())
        emit problem(tr("Couldn't save settings: %1").arg(file.errorString()));
}

void Backend::setReadAloud(bool on) {
    on = on && canReadAloud();
    if (on == m_readAloud)
        return;
    m_readAloud = on;
    if (!on && m_sayProcess)
        m_sayProcess->kill();
    saveSettings();
    emit settingsChanged();
}

void Backend::setWorkingFolder(const QString &folder) {
    if (folder.isEmpty() || !QDir(folder).exists()) {
        emit problem(tr("%1 isn't a folder.").arg(folder));
        return;
    }
    m_workingFolder = QDir::cleanPath(folder);
    saveSettings();
    emit settingsChanged();
    emit currentChanged();
}

void Backend::pickFolder() {
    if (m_picker)
        m_picker->pickFolder(m_workingFolder);
}

// ---- Attachments ----

void Backend::pickAttachments() {
    if (m_picker)
        m_picker->pickFiles(currentFolder());
}

void Backend::attachUrls(const QVariantList &urls) {
    bool changed = false;
    for (const auto &value : urls) {
        const QUrl url = value.toUrl().isValid() && !value.toUrl().isRelative() ? value.toUrl()
                                                                                 : QUrl::fromUserInput(value.toString());
        const QString path = url.isLocalFile() ? url.toLocalFile() : value.toString();
        if (!QFileInfo::exists(path)) {
            emit problem(tr("Only files on this computer can be attached."));
            continue;
        }
        if (!m_attachments.contains(path)) {
            m_attachments.append(path);
            changed = true;
        }
    }
    if (changed)
        emit attachmentsChanged();
}

void Backend::removeAttachment(int index) {
    if (index < 0 || index >= m_attachments.size())
        return;
    m_attachments.removeAt(index);
    emit attachmentsChanged();
}

bool Backend::pasteAttachment() {
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime)
        return false;
    if (mime->hasUrls()) {
        QVariantList local;
        for (const auto &url : mime->urls())
            if (url.isLocalFile())
                local.append(url);
        if (!local.isEmpty()) {
            attachUrls(local);
            return true;
        }
    }
    if (mime->hasImage()) {
        const QImage image = qvariant_cast<QImage>(mime->imageData());
        const QString directory = m_paths.dataDirectory + "/attachments";
        QDir().mkpath(directory);
        const QString path = directory + "/pasted-"
                             + QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss-zzz") + ".png";
        if (image.isNull() || !image.save(path, "PNG")) {
            emit problem(tr("Couldn't save the pasted image."));
            return true;
        }
        attachUrls({QUrl::fromLocalFile(path)});
        return true;
    }
    return false;
}

QString Backend::fileName(const QString &path) const {
    return QFileInfo(path).fileName();
}

// ---- Voice ----

void Backend::dictate() {
    if (!canDictate())
        return;
    // Superwhisper types the words wherever the cursor is; the window has
    // already put it in the message box.
    if (!QProcess::startDetached(m_paths.superwhisper, {"record"})) {
        emit problem(tr("Couldn't start Superwhisper."));
        return;
    }
    m_dictating = !m_dictating;
    m_sawRecording = false;
    m_dictationClock.start();
    m_dictationPoll.start();
    emit dictatingChanged();
}

void Backend::pollDictation() {
    auto *status = new QProcess(this);
    connect(status, &QProcess::finished, this, [this, status] {
        const QString phase =
            QJsonDocument::fromJson(status->readAllStandardOutput()).object().value("phase").toString();
        status->deleteLater();
        const bool active = !phase.isEmpty() && phase != "idle";
        m_sawRecording = m_sawRecording || active;
        // Give it a moment to start before believing "idle".
        if (!active && (m_sawRecording || m_dictationClock.elapsed() > 3000)) {
            m_dictationPoll.stop();
            if (m_dictating) {
                m_dictating = false;
                emit dictatingChanged();
            }
        } else if (active != m_dictating) {
            m_dictating = active;
            emit dictatingChanged();
        }
    });
    status->start(m_paths.superwhisper, {"status"});
}

QString Backend::speakable(const QString &markdown) {
    QString text;
    for (const auto &segment : splitMarkdown(markdown)) {
        const QVariantMap piece = segment.toMap();
        if (piece.value("code").toBool())
            text += "\n" + tr("(There's some code in the reply.)") + "\n";
        else
            text += piece.value("text").toString();
    }
    static const QRegularExpression link(R"(\[([^\]]+)\]\([^)]*\))");
    static const QRegularExpression marks(R"([*_`#>|]+)");
    static const QRegularExpression rules(R"(^\s*[-=]{3,}\s*$)", QRegularExpression::MultilineOption);
    static const QRegularExpression bullets(R"(^\s*[-+]\s+)", QRegularExpression::MultilineOption);
    text.replace(link, "\\1");
    text.replace(rules, "");
    text.replace(bullets, "");
    text.replace(marks, "");
    text = text.simplified();
    if (text.size() > kSpeakLimit) {
        text = text.left(kSpeakLimit);
        const int stop = text.lastIndexOf(". ");
        if (stop > kSpeakLimit / 2)
            text = text.left(stop + 1);
    }
    return text;
}

void Backend::speak(const QString &markdown) {
    const QString text = speakable(markdown);
    if (text.isEmpty() || m_paths.say.isEmpty())
        return;
    if (m_sayProcess) {
        m_sayProcess->kill();
        m_sayProcess->waitForFinished(300);
        m_sayProcess->deleteLater();
    }
    m_sayProcess = new QProcess(this);
    const QStringList arguments = sayArguments(m_paths.say, text, m_speechLanguage);
    // A Mac without the Portuguese voice says "Voice not found"; read it in
    // the default voice instead.
    if (arguments.size() > 1) {
        QPointer<QProcess> process = m_sayProcess;
        connect(m_sayProcess, &QProcess::finished, this, [this, process, text](int code, QProcess::ExitStatus status) {
            if (code != 0 && status == QProcess::NormalExit && process == m_sayProcess) {
                m_sayProcess->deleteLater();
                m_sayProcess = new QProcess(this);
                m_sayProcess->start(m_paths.say, {text});
            }
        });
    }
    m_sayProcess->start(m_paths.say, arguments);
}

QStringList Backend::sayArguments(const QString &say, const QString &text, const QString &language) {
    if (say == "/usr/bin/say" && language.startsWith("pt"))
        return {"-v", language == "pt-BR" ? "Luciana" : "Joana", text};
    return {text};
}

// ---- Setting up: Claude Code installed and signed in ----

QProcessEnvironment Backend::environment() const {
    return claudeEnvironment(QProcessEnvironment::systemEnvironment());
}

void Backend::setAuthState(const QString &state, const QString &account) {
    if (state == m_authState && account == m_account)
        return;
    m_authState = state;
    m_account = account;
    emit setupChanged();
}

QString Backend::parseAuthStatus(const QByteArray &json, QString *account) {
    QJsonParseError error;
    const QJsonObject status = QJsonDocument::fromJson(json.trimmed(), &error).object();
    if (error.error != QJsonParseError::NoError || !status.contains("loggedIn"))
        return "unknown";
    if (account)
        *account = status.value("email").toString();
    return status.value("loggedIn").toBool() ? "signedIn" : "signedOut";
}

void Backend::checkSignIn() {
    if (m_paths.claude.isEmpty() || m_statusProcess || m_loginProcess)
        return;
    auto *process = new QProcess(this);
    m_statusProcess = process;
    process->setProcessEnvironment(environment());
    process->setWorkingDirectory(QDir::homePath());
    setAuthState("checking", m_account);
    auto done = [this, process] {
        if (process->property("done").toBool())
            return;
        process->setProperty("done", true);
        QString account;
        const QString state = process->error() == QProcess::FailedToStart
                                  ? QString("unknown") : parseAuthStatus(process->readAllStandardOutput(), &account);
        process->deleteLater();
        setAuthState(state, account);
    };
    connect(process, &QProcess::finished, this, done);
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            done();
    });
    // A Claude Code that hangs mustn't leave the window saying "checking".
    QTimer::singleShot(20000, process, [process] { process->kill(); });
    process->start(m_paths.claude, {"auth", "status", "--json"});
    process->closeWriteChannel();
}

QString Backend::findSignInUrl(const QString &output) {
    static const QRegularExpression link(R"(https://[^\s\x1b\x07]+)");
    return link.match(output).captured(0);
}

void Backend::signIn() {
    if (m_paths.claude.isEmpty() || m_loginProcess)
        return;
    if (m_statusProcess)
        m_statusProcess->kill();
    auto *process = new QProcess(this);
    m_loginProcess = process;
    m_loginOutput.clear();
    m_signInUrl.clear();
    process->setProcessEnvironment(environment());
    process->setWorkingDirectory(QDir::homePath());
    process->setProcessChannelMode(QProcess::MergedChannels);
    connect(process, &QProcess::readyRead, this, [this, process] {
        m_loginOutput += QString::fromUtf8(process->readAll());
        const QString url = findSignInUrl(m_loginOutput);
        if (url != m_signInUrl) {
            m_signInUrl = url;
            emit setupChanged();
        }
    });
    auto done = [this, process] {
        if (process->property("done").toBool())
            return;
        process->setProperty("done", true);
        const bool cancelled = process->property("cancelled").toBool();
        const bool ok = process->exitStatus() == QProcess::NormalExit && process->exitCode() == 0
                        && process->error() != QProcess::FailedToStart;
        process->deleteLater();
        m_loginProcess = nullptr;
        m_signInUrl.clear();
        emit setupChanged();
        if (!ok && !cancelled)
            emit problem(tr("Signing in didn't finish. Try again, or run claude in Terminal once to sign in."));
        checkSignIn();
    };
    connect(process, &QProcess::finished, this, done);
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            done();
    });
    emit setupChanged();
    process->start(m_paths.claude, {"auth", "login"});
}

void Backend::submitSignInCode(const QString &code) {
    if (m_loginProcess && !code.trimmed().isEmpty())
        m_loginProcess->write(code.trimmed().toUtf8() + "\n");
}

void Backend::cancelSignIn() {
    if (!m_loginProcess)
        return;
    m_loginProcess->setProperty("cancelled", true);
    m_loginProcess->kill();
}

void Backend::installClaude() {
    if (m_installProcess || !m_paths.claude.isEmpty())
        return;
    auto *process = new QProcess(this);
    m_installProcess = process;
    m_installLog.clear();
    process->setWorkingDirectory(QDir::homePath());
    process->setProcessChannelMode(QProcess::MergedChannels);
    connect(process, &QProcess::readyRead, this, [this, process] {
        static const QRegularExpression escapes(R"(\x1b\[[0-9;?]*[A-Za-z])");
        m_installLog += QString::fromUtf8(process->readAll()).remove(escapes);
        // The last line is enough to show it's moving.
        m_installLog = m_installLog.right(2000);
        emit setupChanged();
    });
    auto done = [this, process] {
        if (process->property("done").toBool())
            return;
        process->setProperty("done", true);
        process->deleteLater();
        m_installProcess = nullptr;
        m_paths.claude = BackendPaths::findProgram("claude");
        emit setupChanged();
        if (m_paths.claude.isEmpty())
            emit problem(tr("Claude Code didn't install. Check your internet connection and try again."));
        else
            checkSignIn();
    };
    connect(process, &QProcess::finished, this, done);
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            done();
    });
    emit setupChanged();
    process->start("/bin/bash", {"-c", "curl -fsSL https://claude.ai/install.sh | bash"});
}

void Backend::openUrl(const QString &url) {
    QDesktopServices::openUrl(QUrl(url));
}

bool Backend::canOpenTerminal() const {
#ifdef Q_OS_MACOS
    return claudeFound();
#else
    return claudeFound() && !QStandardPaths::findExecutable("xdg-terminal-exec").isEmpty();
#endif
}

bool Backend::needsPermission(const QString &toolResult) {
    static const QRegularExpression asked(
        "(requires? (your )?approval|permission to use|haven't granted|not granted|"
        "permission (was |has been )?denied|denied (by|in) (the )?(auto|permission)|needs your permission)",
        QRegularExpression::CaseInsensitiveOption);
    return asked.match(toolResult).hasMatch();
}

QStringList Backend::terminalCommand(const QString &claude, const QString &sessionId, const QString &folder,
                                     bool mac, const QStringList &extra) {
    // The same environment and permission mode as the chat and jarvis-session.
    if (mac) {
        auto quote = [](QString s) { return "'" + s.replace("'", "'\\''") + "'"; };
        QString shell = QString("cd %1 && env -u CLAUDE_CONFIG_DIR %2 --resume %3 --permission-mode auto")
                            .arg(quote(folder), quote(claude), quote(sessionId));
        for (const QString &arg : extra)
            shell += " " + quote(arg);
        QString script = shell;
        script.replace("\\", "\\\\").replace("\"", "\\\"");
        return {"/usr/bin/osascript", "-e", "tell application \"Terminal\" to activate", "-e",
                "tell application \"Terminal\" to do script \"" + script + "\""};
    }
    return QStringList{"xdg-terminal-exec", "--dir=" + folder, "--", "env", "-u", "CLAUDE_CONFIG_DIR",
                       "OMARCHY_AGENT_CLAUDE_HOME=", claude, "--resume", sessionId, "--permission-mode", "auto"}
           + extra;
}

QStringList Backend::agyTerminalCommand(const QString &agy, const QString &conversationId, const QString &folder,
                                        bool mac) {
    if (mac) {
        auto quote = [](QString s) { return "'" + s.replace("'", "'\\''") + "'"; };
        QString script = QString("cd %1 && %2 --conversation %3").arg(quote(folder), quote(agy), quote(conversationId));
        script.replace("\\", "\\\\").replace("\"", "\\\"");
        return {"/usr/bin/osascript", "-e", "tell application \"Terminal\" to activate", "-e",
                "tell application \"Terminal\" to do script \"" + script + "\""};
    }
    return {"xdg-terminal-exec", "--dir=" + folder, "--", agy, "--conversation", conversationId};
}

void Backend::openInTerminal() {
#ifdef Q_OS_MACOS
    const bool mac = true;
#else
    const bool mac = false;
#endif
    // The thread the chat is on now: Gemini's when it last answered.
    const bool agy = m_current.lastEngine == "agy" && !m_paths.agy.isEmpty();
    const QString session = agy ? m_current.agySessionId : m_current.sessionId;
    if (session.isEmpty() || busy() || !canOpenTerminal())
        return;
    QStringList extra;
    if (!m_model.isEmpty() && !isAgyModel(m_model))
        extra << "--model" << m_model;
    if (!m_effort.isEmpty() && !isAgyModel(m_model))
        extra << "--effort" << m_effort;
    QStringList command = agy ? agyTerminalCommand(m_paths.agy, session, currentFolder(), mac)
                              : terminalCommand(m_paths.claude, session, currentFolder(), mac, extra);
    const QString program = command.takeFirst();
    if (!QProcess::startDetached(program, command, currentFolder()))
        emit problem(tr("Couldn't open a terminal."));
}

QString Backend::friendlyError(const QString &raw, bool *signedOut) {
    const QString lower = raw.toLower();
    if (signedOut)
        *signedOut = false;
    static const QStringList auth{"not logged in", "invalid api key", "/login", "oauth token has expired",
                                  "authentication_error", "authentication failed", "not signed in"};
    for (const auto &needle : auth) {
        if (lower.contains(needle)) {
            if (signedOut)
                *signedOut = true;
            return tr("Jarvis isn't signed in to Claude. Click Sign in, finish in your browser, then send your "
                      "message again.");
        }
    }
    static const QStringList offline{"enotfound", "econnrefused", "etimedout", "econnreset", "fetch failed",
                                     "connection error", "unable to connect", "network error", "getaddrinfo"};
    for (const auto &needle : offline)
        if (lower.contains(needle))
            return tr("Jarvis couldn't reach Claude. Check your internet connection and send the message again.")
                   + "\n\n" + raw;
    return raw;
}

QString Backend::tildePath(const QString &path) {
    const QString home = QDir::homePath();
    if (path == home)
        return "~";
    return path.startsWith(home + "/") ? "~" + path.mid(home.size()) : path;
}

void Backend::copyText(const QString &text) {
    QGuiApplication::clipboard()->setText(text);
}

QVariantList Backend::splitMarkdown(const QString &markdown) {
    QVariantList pieces;
    QString prose, code, language;
    bool inCode = false;
    QString fence;
    auto flushProse = [&] {
        if (!prose.trimmed().isEmpty())
            pieces.append(QVariantMap{{"code", false}, {"text", prose.trimmed()}, {"language", ""}});
        prose.clear();
    };
    static const QRegularExpression opening(R"(^\s{0,3}(```+|~~~+)\s*([\w+#.-]*).*$)");
    const QStringList lines = markdown.split('\n');
    for (const auto &line : lines) {
        if (!inCode) {
            const auto match = opening.match(line);
            if (match.hasMatch()) {
                flushProse();
                inCode = true;
                fence = match.captured(1);
                language = match.captured(2);
                code.clear();
            } else {
                prose += line + "\n";
            }
        } else if (line.trimmed().startsWith(fence) && line.trimmed().remove(fence.at(0)).isEmpty()) {
            pieces.append(QVariantMap{{"code", true}, {"text", code.endsWith('\n') ? code.chopped(1) : code},
                                      {"language", language}});
            inCode = false;
        } else {
            code += line + "\n";
        }
    }
    // A code block still streaming in has no closing fence yet.
    if (inCode)
        pieces.append(QVariantMap{{"code", true}, {"text", code.endsWith('\n') ? code.chopped(1) : code},
                                  {"language", language}});
    flushProse();
    return pieces;
}

QString Backend::markdownHtml(const QString &markdown, const QString &linkColor,
                              const QString &codeBackground) const {
    QTextDocument document;
    QFont font = QGuiApplication::font();
    font.setPixelSize(14);
    document.setDefaultFont(font);
    document.setMarkdown(markdown, QTextDocument::MarkdownDialectGitHub);

    for (QTextBlock block = document.begin(); block.isValid(); block = block.next()) {
        QTextCursor cursor(block);
        QTextBlockFormat format = block.blockFormat();
        format.setLineHeight(135, QTextBlockFormat::ProportionalHeight);
        if (format.headingLevel() > 0) {
            format.setTopMargin(block == document.begin() ? 0 : 12);
            format.setBottomMargin(6);
            // A calm heading scale: a step or two above body text, not a poster.
            static const int sizes[] = {0, 17, 15, 14, 14, 14, 14};
            for (auto it = block.begin(); !it.atEnd(); ++it) {
                const QTextFragment fragment = it.fragment();
                QTextCharFormat heading = fragment.charFormat();
                heading.clearProperty(QTextFormat::FontSizeAdjustment);
                heading.setProperty(QTextFormat::FontPixelSize, sizes[std::min(format.headingLevel(), 6)]);
                heading.setFontWeight(QFont::DemiBold);
                QTextCursor range(&document);
                range.setPosition(fragment.position());
                range.setPosition(fragment.position() + fragment.length(), QTextCursor::KeepAnchor);
                range.setCharFormat(heading);
            }
        } else if (block.textList()) {
            format.setTopMargin(1);
            format.setBottomMargin(block.next().isValid() && block.next().textList() ? 1 : 10);
        } else {
            format.setTopMargin(0);
            format.setBottomMargin(10);
        }
        if (!block.next().isValid())
            format.setBottomMargin(0);
        cursor.setBlockFormat(format);

        for (auto it = block.begin(); !it.atEnd(); ++it) {
            const QTextFragment fragment = it.fragment();
            QTextCharFormat chars = fragment.charFormat();
            bool changed = false;
            if (chars.isAnchor()) {
                chars.setForeground(QColor(linkColor));
                chars.setFontUnderline(true);
                changed = true;
            } else if (chars.fontFixedPitch() || chars.fontFamilies().toStringList().contains("monospace")) {
                chars.setBackground(QColor(codeBackground));
                changed = true;
            }
            if (changed) {
                QTextCursor range(&document);
                range.setPosition(fragment.position());
                range.setPosition(fragment.position() + fragment.length(), QTextCursor::KeepAnchor);
                range.setCharFormat(chars);
            }
        }
    }
    return document.toHtml();
}
