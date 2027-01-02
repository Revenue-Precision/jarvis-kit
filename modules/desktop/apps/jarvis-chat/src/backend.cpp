#include "backend.h"
#include "kit.h"

#include <algorithm>
#include <QClipboard>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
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
#include <utility>
#ifdef Q_OS_MACOS
#include <malloc/malloc.h>
#elif defined(__GLIBC__)
#include <malloc.h>
#endif

#include "filepicker.h"
#include "platform.h"

namespace {
// Tool output can be huge (a whole file); the expanded view only needs the start.
constexpr int kResultLimit = 4000;
constexpr int kSpeakLimit = 1200;
}

BackendPaths BackendPaths::defaults() {
    BackendPaths paths;
    // JARVIS_CHAT_DATA_DIR keeps chats and settings somewhere else (a demo or a snapshot run)
    const QString own = qEnvironmentVariable("JARVIS_CHAT_DATA_DIR");
    paths.dataDirectory = own.isEmpty()
                              ? QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/jarvis-chat"
                              : own;
    paths.settingsFile = own.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                                             + "/jarvis-chat/settings.json"
                                       : own + "/settings.json";
    paths.claude = findProgram("claude");
    const QString say = QDir::homePath() + "/.local/bin/say";
    paths.say = Platform::isProgram(say) ? say : QString();
#ifdef Q_OS_MACOS
    // The Mac's own voice when the Jarvis kit's isn't there. Superwhisper's
    // Mac app has no command line to drive; macOS Dictation works instead.
    if (paths.say.isEmpty() && QFileInfo("/usr/bin/say").isExecutable())
        paths.say = "/usr/bin/say";
#else
    paths.superwhisper = findProgram("superwhisper");
#endif
    paths.agy = findProgram("agy");
    paths.codex = findProgram("codex");
    paths.gemini = findProgram("gemini");
    const QString models = QDir::homePath() + "/.local/bin/jarvis-models";
    paths.models = QFileInfo(models).isExecutable() ? models : QString();
    paths.agyModelsCache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)
                           + "/jarvis-chat/agy-models.tsv";
    paths.kitConfig = QDir::homePath() + "/.config/jarvis/kit.env";
    // A kit installed before kit.env existed still has its control script.
    const QString ctl = QDir::homePath() + "/.local/bin/jarvis-ctl";
    if (!QFileInfo::exists(paths.kitConfig) && Platform::isProgram(ctl))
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
#elif defined(Q_OS_WIN)
    WinPlatform::adoptPath();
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
    : QObject(parent), m_paths(paths), m_store(paths.dataDirectory + "/conversations"), m_picker(picker),
      m_cur(new ChatSession(this)) {
    loadAgyModels();
    loadSettings();
    reloadModels();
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
    m_signInPoll.setInterval(3000);
    connect(&m_signInPoll, &QTimer::timeout, this, [this] {
        // Ten minutes is plenty for a sign-in; stop once it's done.
        if (m_authState == "signedIn" || m_signInClock.elapsed() > 10 * 60 * 1000)
            m_signInPoll.stop();
        else
            pollSignIn();
    });
}

Backend::~Backend() {
    for (ChatSession *chat : std::as_const(m_running)) {
        if (chat->process) {
            chat->process->disconnect(this);
            chat->process->kill();
            chat->process->waitForFinished(1000);
        }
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

// QML reads a list property afresh at every list[i], so a sidebar of n chats asks n times
// or more each time it draws its rows. The list is therefore kept until something changes
// it (listChanged(), or the folder itself: another program put a chat there), and is put
// together once per change, not once per row read.
QVariantList Backend::conversations() const {
    const QDateTime folderChanged = QFileInfo(m_store.directory()).lastModified();
    if (m_listKept && folderChanged == m_listFolderChanged)
        return m_list;
    m_list = findChats(m_searchQuery);
    m_listKept = true;
    m_listFolderChanged = folderChanged;
    ++m_listBuilds;
    return m_list;
}

QVariantList Backend::findChats(const QString &words) const {
    QVariantList list;
    const bool searching = !words.trimmed().isEmpty();
    for (const auto &c : searching ? m_store.search(words) : m_store.summaries())
        list.append(QVariantMap{{"id", c.id},
                                {"title", c.title},
                                {"updated", c.updated},
                                {"running", m_running.contains(c.id)},
                                {"unread", m_unread.contains(c.id)},
                                {"agent", !c.agentKey.isEmpty()}});
    return list;
}

void Backend::listChanged() {
    m_listKept = false;
    emit conversationsChanged();
}

void Backend::setSearchQuery(const QString &query) {
    if (query == m_searchQuery)
        return;
    m_searchQuery = query;
    listChanged();
}

QString Backend::currentFolder() const {
    const Conversation &c = m_cur->conversation;
    // a new chat has no folder of its own, unless newChatIn gave it one
    return c.folder.isEmpty() ? m_workingFolder : c.folder;
}

QString Backend::displayFolder() const {
    return tildePath(currentFolder());
}

void Backend::show(ChatSession *chat) {
    if (chat == m_cur)
        return;
    ChatSession *before = m_cur;
    const bool wasBusy = before->busy();
    m_cur = chat;
    const bool wasUnread = m_unread.remove(chat->conversation.id);
    adoptModel();
    emit currentChanged();
    emit queuedChanged();
    if (wasBusy != chat->busy())
        emit busyChanged();
    if (wasUnread)
        listChanged();
    // A chat that is still answering stays alive (m_running has it) and is
    // picked up again from the sidebar; any other is on disk already.
    if (!wasBusy)
        before->deleteLater();
}

void Backend::newChat() {
    m_attachments.clear();
    emit attachmentsChanged();
    show(new ChatSession(this));
}

void Backend::newChatIn(const QString &folder) {
    newChat();
    if (folder.isEmpty() || !QDir(folder).exists())
        return;
    // this chat only: the working folder for new chats stays as it is
    m_cur->conversation.folder = QDir::cleanPath(folder);
    emit currentChanged();
}

void Backend::openConversation(const QString &id) {
    if (id == m_cur->conversation.id)
        return;
    if (ChatSession *running = m_running.value(id)) {
        show(running);
        return;
    }
    const Conversation c = m_store.load(id);
    if (c.id.isEmpty()) {
        emit problem(tr("That conversation couldn't be opened."));
        return;
    }
    auto *chat = new ChatSession(this);
    chat->conversation = c;
    chat->entries.reset(c.entries);
    chat->conversation.entries = {};  // the model has them now
    show(chat);
}

bool Backend::openSession(const QString &sessionId) {
    if (sessionId.isEmpty())
        return false;
    if (m_cur->conversation.sessionId == sessionId)
        return true;
    // A chat that is answering has its newest session id in memory, not yet on disk.
    for (ChatSession *running : std::as_const(m_running)) {
        if (running->conversation.sessionId == sessionId) {
            show(running);
            return true;
        }
    }
    const QList<Conversation> known = m_store.summaries();
    for (const Conversation &c : known) {
        if (c.sessionId == sessionId) {
            openConversation(c.id);
            return m_cur->conversation.id == c.id;
        }
    }
    return false;
}

void Backend::deleteConversation(const QString &id) {
    // A chat that is still answering is stopped first: nothing is left to write to.
    if (ChatSession *chat = m_running.take(id)) {
        if (chat->process) {
            chat->process->disconnect(this);
            chat->process->kill();
            chat->process->deleteLater();
            chat->process = nullptr;
        }
        chat->running = false;
        chat->queued.clear();
        chat->entries.settleRunning();
        chat->folded.setLive(false);
        if (chat == m_cur) {
            emit busyChanged();
            emit queuedChanged();
        }
        else
            chat->deleteLater();
    }
    m_unread.remove(id);
    m_store.remove(id);
    if (id == m_cur->conversation.id)
        newChat();
    listChanged();
}

void Backend::save(ChatSession *chat) {
    Conversation &c = chat->conversation;
    if (c.id.isEmpty())
        return;
    c.updated = QDateTime::currentMSecsSinceEpoch();
    Conversation onDisk = c;
    onDisk.entries = chat->entries.toJson();
    QString error;
    if (!m_store.save(onDisk, &error))
        emit problem(tr("Couldn't save this conversation: %1").arg(error));
    listChanged();
}

// ---- Agents, in a chat ----

bool Backend::startAgentChat(const QVariantMap &about) {
    const QString mode = about.value("mode").toString();
    const QString key = about.value("key").toString();
    const QString name = about.value("name").toString().simplified().left(60);
    const QString title = about.value("title").toString().simplified().left(80);
    const QString session = about.value("sessionId").toString();
    const QString prompt = about.value("prompt").toString();
    QString folder = about.value("cwd").toString();
    static const QRegularExpression sessionShape("^[0-9A-Fa-f-]{8,64}$");
    if (!QStringList{"talk", "resume", "session"}.contains(mode) || key.isEmpty() || title.isEmpty()
        || (!session.isEmpty() && !sessionShape.match(session).hasMatch()) || (mode == "resume" && session.isEmpty())
        || (mode == "talk" && prompt.trimmed().isEmpty())) {
        emit problem(tr("That agent couldn't be opened in a chat."));
        return false;
    }
    if (folder.isEmpty() || !QDir(folder).exists())
        folder = QDir::homePath();
    folder = QDir::cleanPath(folder);

    // One chat per agent conversation: the one already there comes back. A
    // talk is a look at the agent as it is now, so only a recent one counts.
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (const Conversation &c : m_store.summaries()) {
        if (c.agentKey != key)
            continue;
        if (mode == "talk" && now - c.updated > 12 * 60 * 60 * 1000)
            continue;
        if (mode != "talk" && !session.isEmpty() && c.agentSession != session)
            continue;
        openConversation(c.id);
        return true;
    }

    auto *chat = new ChatSession(this);
    Conversation &c = chat->conversation;
    c.id = ConversationStore::newId();
    c.title = title;
    c.folder = folder;
    c.created = now;
    c.sessionId = session;
    c.agentSession = session;
    c.agentKey = key;
    c.agentName = name.isEmpty() ? title : name;
    // An agent is a Claude Code session: Gemini and the local models have no part in it.
    c.model = isAgyModel(m_lastModel) || isRoutedModel(m_lastModel) || isToolModel(m_lastModel) ? QString() : m_lastModel;
    c.effort = m_lastEffort;
    c.hasModel = true;
    if (!session.isEmpty())
        c.lastEngine = "claude";
    const QString hello =
        mode == "talk" ? tr("A chat about your %1 agent. Jarvis is reading how it works; then say what you'd like to "
                            "know or change.").arg(c.agentName)
        : mode == "resume" ? tr("This carries on from the last run of %1. Ask what it did, or say what it should do next.")
                                 .arg(c.agentName)
                           : tr("Your %1 agent, working in %2.").arg(c.agentName, tildePath(folder));
    chat->entries.append({{"kind", "notice"}, {"text", hello}});
    m_attachments.clear();
    emit attachmentsChanged();
    show(chat);
    save(chat);
    if (mode == "talk") {
        chat->retried = false;
        chat->askedModel = m_model;
        chat->runEffort = m_effort;
        startRun(chat, prompt);
    }
    return true;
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

QStringList Backend::claudeArguments(const QString &sessionId, const QString &model, const QString &effort,
                                     bool plain, const QStringList &more) {
    QStringList args{"-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                     "--permission-mode", permissionMode()};
    if (plain)
        // --bare: none of the person's CLAUDE.md, memory or hooks either (thousands of tokens a small model
        // reads slowly and is confused by)
        args << "--bare" << "--tools" << "" << "--strict-mcp-config" << "--disable-slash-commands" << "--system-prompt"
             << "You are Jarvis, a helpful assistant running on this computer. Answer directly and briefly, in "
                "the language of the message. You have no tools here: you can't run commands, read files or "
                "browse, so never say you will.";
    if (!model.isEmpty())
        args << "--model" << model;
    if (!effort.isEmpty())
        args << "--effort" << effort;
    if (!sessionId.isEmpty())
        args << "--resume" << sessionId;
    return args + more;
}

QStringList Backend::agyArguments(const QString &conversationId, const QString &agyModel, const QString &prompt) {
    QStringList args{"--model", agyModel, "--output-format", "stream-json"};
    if (!conversationId.isEmpty())
        args << "--conversation" << conversationId;
    // One argument, so a message starting with "-" is never read as a flag.
    args << "--print=" + prompt;
    return args;
}

QString Backend::permissionMode() {
    // JARVIS_PERMISSION_MODE in the environment or kit.env: the mode Claude chats and their terminals start in.
    // The flag overrides permissions.defaultMode in Claude's settings.
    QString value = qEnvironmentVariable("JARVIS_PERMISSION_MODE");
    if (value.isEmpty())
        value = KitPaths::kitEnv(KitPaths::defaults().config, "JARVIS_PERMISSION_MODE");
    return QStringList{"bypassPermissions", "acceptEdits", "default"}.contains(value) ? value : QString("auto");
}

QString Backend::codexAccess(const QString &kitConfig) {
    // JARVIS_CHAT_CODEX_ACCESS in kit.env (or the environment): "network" or "full"; anything else is the folder.
    QString value = qEnvironmentVariable("JARVIS_CHAT_CODEX_ACCESS");
    QFile file(kitConfig);
    if (value.isEmpty() && file.open(QIODevice::ReadOnly)) {
        static const QRegularExpression line(R"(^\s*(?:export\s+)?JARVIS_CHAT_CODEX_ACCESS=["']?([A-Za-z]+)["']?\s*(?:#.*)?$)");
        for (const QString &text : QString::fromUtf8(file.readAll()).split('\n')) {
            const auto match = line.match(text);
            if (match.hasMatch())
                value = match.captured(1);   // the last one wins, as in a shell
        }
    }
    value = value.toLower();
    return value == "network" || value == "full" ? value : QString();
}

QString Backend::codexRulesFile() {
    const QString rules = QDir::homePath() + "/.config/jarvis/mac-rules.md";
    return QFileInfo::exists(rules) ? rules : QString();
}

QStringList Backend::codexArguments(const QString &threadId, const QString &effort, const QString &access,
                                    const QString &rules) {
    // In its sandbox codex can't reach the network or other programs, and what fails there looks like
    // "the server isn't running", not like a refusal. "network" keeps the sandbox and opens the network
    // (a model on this computer, the web); "full" runs it with no sandbox, as you, so it can drive the computer.
    QStringList args{"exec", "--json", "--skip-git-repo-check", "--sandbox",
                     access == "full" ? "danger-full-access" : "workspace-write"};
    if (access == "network")
        args << "-c" << "sandbox_workspace_write.network_access=true";
    if (access == "full" && !rules.isEmpty())
        args << "-c" << "developer_instructions=" + QString::fromUtf8(QJsonDocument(QJsonArray{
                            "You are running with no sandbox on the person's own computer, and may drive it for "
                            "them. Before you do, read " + rules + " and follow it: it lists the commands for "
                            "looking at and acting on this computer, and what needs the person's OK first."})
                            .toJson(QJsonDocument::Compact)).mid(1).chopped(1);
    if (!effort.isEmpty()) {
        const QString level = effort == "low" || effort == "medium" ? effort : QStringLiteral("high");
        args << "-c" << "model_reasoning_effort=\"" + level + "\"";
    }
    if (!threadId.isEmpty())
        args << "resume" << threadId;
    args << "-";   // the message, on stdin
    return args;
}

QStringList Backend::geminiArguments(const QString &sessionId, const QString &prompt, const QStringList &files) {
    QStringList args{"--output-format", "stream-json", "--approval-mode", "auto_edit"};
    if (!sessionId.isEmpty())
        args << "--resume" << sessionId;
    QStringList folders;
    for (const QString &file : files) {
        const QString folder = QFileInfo(file).absolutePath();
        if (!folders.contains(folder))
            folders << folder;
    }
    if (!folders.isEmpty())
        args << "--include-directories=" + folders.join(',');
    // One argument, so a message starting with "-" is never read as a flag.
    args << "--prompt=" + prompt;
    return args;
}

QVariantList Backend::toolChoices(bool codex, bool gemini) {
    QVariantList list;
    if (codex)
        list.append(QVariantMap{{"id", "tool:codex"}, {"label", "ChatGPT"}, {"engine", "codex"}, {"group", "Tools"}});
    if (gemini)
        list.append(QVariantMap{{"id", "tool:gemini"}, {"label", "Gemini"}, {"engine", "gemini"}, {"group", "Tools"}});
    return list;
}

QString Backend::directEngine(const QString &model) const {
    if (model == "tool:codex" && !m_paths.codex.isEmpty())
        return "codex";
    if (model == "tool:gemini" && !m_paths.gemini.isEmpty())
        return "gemini";
    return isAgyModel(model) && !m_paths.agy.isEmpty() ? "agy" : "claude";
}

QVariantList Backend::modelChoices(const QList<AgyFamily> &gemini) {
    const QStringList all{"low", "medium", "high", "xhigh", "max"};
    auto claude = [&all](const QString &id, const QString &label) {
        return QVariantMap{{"id", id}, {"label", label}, {"engine", "claude"}, {"group", "Claude"}, {"efforts", all}};
    };
    QVariantList list{
        claude("", tr("Default")),
        claude("claude-opus-5-6", "Opus 5.6"),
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

QString Backend::agyModelFor(const QString &model, const QString &effort) const {
    if (const AgyFamily *family = agyFamily(model))
        return AgyModels::modelFor(*family, effort);
    // A full id (the kit's router names one). Not every account has every model: one this account's own
    // listing doesn't have gives way to the first it does have, instead of a run that agy refuses.
    bool listed = !m_agyListed;
    for (const AgyFamily &family : m_agyFamilies)
        listed = listed || family.models.values().contains(model);
    if (!model.isEmpty() && (listed || !isAgyModel(model)))
        return model;
    if (!m_agyFamilies.isEmpty())
        return AgyModels::modelFor(m_agyFamilies.first(), effort);
    return QStringLiteral("gemini-4-neon-high");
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
    m_agyListed = !families.isEmpty();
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
        m_agyListed = true;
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
    const Conversation &c = m_cur->conversation;
    const QString model = c.hasModel ? c.model : m_lastModel;
    const QString effort = c.hasModel ? c.effort : m_lastEffort;
    bool known = false;
    for (const auto &choice : models())
        known = known || choice.toMap().value("id").toString() == model;
    // A chat that used Gemini on a machine without agy (or a local model that
    // is gone) falls back to the default.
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
    if (!m_cur->conversation.id.isEmpty()) {
        m_cur->conversation.model = m_model;
        m_cur->conversation.effort = m_effort;
        m_cur->conversation.hasModel = true;
        save(m_cur);
    }
    emit modelChanged();
}

void Backend::setEffort(const QString &effort) {
    if (!efforts().contains(effort) || effort == m_effort)
        return;
    m_effort = effort;
    m_lastEffort = effort;
    saveSettings();
    if (!m_cur->conversation.id.isEmpty()) {
        m_cur->conversation.model = m_model;
        m_cur->conversation.effort = m_effort;
        m_cur->conversation.hasModel = true;
        save(m_cur);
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
    // claude -p would stop background subagents 10 minutes after its last turn.
    if (!env.contains("CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS"))
        env.insert("CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS", "0");
    return env;
}

// ---- The kit's models: Auto, the ones on this computer and the ones on another provider's server ----

QVariantList Backend::kitModelChoices(const QByteArray &listJson) {
    const QJsonObject registry = QJsonDocument::fromJson(listJson).object();
    const QJsonArray models = registry.value("models").toArray();
    if (models.isEmpty())
        return {};
    QVariantList list{QVariantMap{{"id", "auto"}, {"label", tr("Auto")}, {"engine", "auto"}, {"group", "Jarvis"}}};
    for (const auto &value : models) {
        const QJsonObject model = value.toObject();
        const QString name = model.value("name").toString();
        const QString engine = model.value("engine").toString();
        // Only a model Claude Code runs through another server, on this computer or a provider's (DeepSeek ...):
        // Claude's and Gemini's have their own entries already, and the kit's other tools (ChatGPT, an API, ...)
        // answer one prompt at a time, with no thread for a chat to stay on.
        if (name.isEmpty() || engine != "local" || !model.value("enabled").toBool(true))
            continue;
        list.append(QVariantMap{{"id", "kit:" + name},
                                {"label", model.value("label").toString(name)},
                                {"engine", "local"},
                                {"group", "Jarvis"},
                                {"available", model.value("available").toBool(true)}});
    }
    return list;
}

QStringList Backend::routeArguments(const QString &asked, const QString &engine) {
    // A chat may use tools, which decides whether a model that can't may take the message.
    QStringList args{"route", "--feature", "chat", "--tools", "some", "--json"};
    if (asked.startsWith("kit:"))
        // With the mode this chat runs in: a model on a provider's server can't be run in "auto" (nothing there
        // checks what it does), so the kit answers with how it may act instead; another mode is kept.
        args << "--asked" << asked.mid(4) << "--permission-mode" << permissionMode();
    else if (engine == "claude" || engine == "agy" || engine == "local")   // not ChatGPT's or Gemini's: the kit routes no chat there
        args << "--engine" << engine;
    return args;
}

void Backend::reloadModels() {
    if (m_paths.models.isEmpty())
        return;
    auto *process = new QProcess(this);
    process->setProcessEnvironment(environment());
    connect(process, &QProcess::finished, this, [this, process] {
        const QVariantList found = process->exitStatus() == QProcess::NormalExit && process->exitCode() == 0
                                       ? kitModelChoices(process->readAllStandardOutput()) : QVariantList();
        process->deleteLater();
        if (found == m_kitModels)
            return;
        m_kitModels = found;
        emit modelsChanged();
        adoptModel();   // a chat on Auto or a local model shows it now
    });
    connect(process, &QProcess::errorOccurred, process, [process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            process->deleteLater();
    });
    QTimer::singleShot(10000, process, [process] { process->kill(); });
    process->start(m_paths.models, {"list", "--json"});
    process->closeWriteChannel();
}

// ---- Sending ----

QString &Backend::threadOf(Conversation &c, const QString &engine) {
    return engine == "agy" ? c.agySessionId : engine == "local" ? c.localSessionId
         : engine == "codex" ? c.codexSessionId : engine == "gemini" ? c.geminiSessionId : c.sessionId;
}

QString &Backend::sessionOf(ChatSession *chat) {
    return threadOf(chat->conversation, chat->runEngine);
}

// Claude, Gemini, ChatGPT and a local model each keep their own thread; say so
// when the chat moves from one to another.
void Backend::noteEngine(ChatSession *chat, const QString &engine) {
    Conversation &c = chat->conversation;
    if (!c.lastEngine.isEmpty() && c.lastEngine != engine) {
        const bool fresh = threadOf(c, engine).isEmpty();
        QString text;
        if (engine == "local")
            text = fresh ? tr("The local model starts fresh here: it hasn't seen the earlier messages in this chat.")
                         : tr("The local model hasn't seen what the other models wrote in this chat since its last "
                              "reply.");
        else
            text = (fresh ? tr("%1 starts fresh here: it hasn't seen the earlier messages in this chat.")
                          : tr("%1 hasn't seen what the other model wrote in this chat since its last reply."))
                       .arg(engine == "agy" || engine == "gemini" ? "Gemini" : engine == "codex" ? "ChatGPT" : "Claude");
        chat->entries.append({{"kind", "notice"}, {"text", text}});
    }
    c.lastEngine = engine;
}

bool Backend::send(const QString &rawText) {
    ChatSession *chat = m_cur;
    const QString text = rawText.trimmed();
    if (text.isEmpty() && m_attachments.isEmpty())
        return false;
    if (chat->busy()) {
        chat->queued.append({{"text", text}, {"files", m_attachments}, {"model", m_model}, {"effort", m_effort}});
        m_attachments.clear();
        emit attachmentsChanged();
        emit queuedChanged();
        return true;
    }
    const QStringList files = m_attachments;
    m_attachments.clear();
    emit attachmentsChanged();
    deliver(chat, text, files, m_model, m_effort);
    return true;
}

QVariantList Backend::queued() const {
    QVariantList out;
    for (const QVariantMap &item : m_cur->queued)
        out.append(QVariantMap{{"text", item.value("text")}, {"files", item.value("files")}});
    return out;
}

void Backend::removeQueued(int index) {
    if (index < 0 || index >= m_cur->queued.size())
        return;
    m_cur->queued.removeAt(index);
    emit queuedChanged();
}

QString Backend::takeQueued(int index) {
    if (index < 0 || index >= m_cur->queued.size())
        return QString();
    const QVariantMap item = m_cur->queued.takeAt(index);
    emit queuedChanged();
    const QStringList files = item.value("files").toStringList();
    if (!files.isEmpty()) {
        for (const QString &f : files)
            if (!m_attachments.contains(f))
                m_attachments.append(f);
        emit attachmentsChanged();
    }
    return item.value("text").toString();
}

void Backend::deliver(ChatSession *chat, const QString &text, const QStringList &files, const QString &model,
                      const QString &effort) {
    Conversation &c = chat->conversation;
    if (c.id.isEmpty()) {
        c.id = ConversationStore::newId();
        c.title = ConversationStore::titleFrom(text.isEmpty() ? fileName(files.first()) : text);
        if (c.folder.isEmpty())   // newChatIn may have given the new chat a folder of its own
            c.folder = m_workingFolder;
        c.created = QDateTime::currentMSecsSinceEpoch();
        c.model = model;
        c.effort = effort;
        c.hasModel = true;
        if (chat == m_cur)
            emit currentChanged();
    }

    // With Auto the engine is only known once the kit has picked (route()).
    const bool routed = isRoutedModel(model) && !m_paths.models.isEmpty();
    if (!routed)
        noteEngine(chat, directEngine(model));

    QJsonObject entry{{"kind", "user"}, {"text", text}};
    if (!files.isEmpty())
        entry.insert("attachments", QJsonArray::fromStringList(files));
    chat->entries.append(entry);
    const QString prompt = promptFor(text, files);
    save(chat);

    chat->retried = false;
    chat->askedModel = model;
    chat->runEffort = effort;
    chat->runFiles = files;
    startRun(chat, prompt);
}

bool Backend::retry() {
    if (m_cur->busy())
        return false;
    for (int row = m_cur->entries.count() - 1; row >= 0; --row) {
        const QJsonObject entry = m_cur->entries.at(row);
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

void Backend::startRun(ChatSession *chat, const QString &prompt) {
    chat->runPrompt = prompt;
    chat->stopped = false;
    chat->running = true;
    chat->folded.setLive(true);
    m_running.insert(chat->conversation.id, chat);
    if (chat == m_cur)
        emit busyChanged();
    listChanged();

    if (isRoutedModel(chat->askedModel) && !m_paths.models.isEmpty()) {
        route(chat);
        return;
    }
    chat->runEngine = directEngine(chat->askedModel);
    // Claude and Antigravity run the model as picked (a Gemini family becomes its full id at the
    // start); ChatGPT and Gemini through their own command lines use their own default model.
    const bool ownTool = chat->runEngine == "codex" || chat->runEngine == "gemini";
    chat->runModel = ownTool || isRoutedModel(chat->askedModel) ? QString() : chat->askedModel;
    chat->runEnv.clear();
    chat->runPlain = false;
    chat->runArgs.clear();
    launch(chat);
}

// What codex and the Gemini command line say when the session to resume isn't there.
static bool threadGone(const QString &said) {
    static const QRegularExpression gone(
        "((session|thread|conversation|rollout)[^.\\n]*not found|invalid (resumed thread id|session identifier)|"
        "no (previous |saved )?(sessions?|thread|conversation)[^.\\n]*found|no such (session|thread|conversation))",
        QRegularExpression::CaseInsensitiveOption);
    return gone.match(said).hasMatch();
}

// What a chat's lastPick holds after the kit gave no pick (never a model's label).
static const QString kNoPick = QStringLiteral("-");

// Auto (or a local model): the kit's jarvis-models says which model takes this
// message and how to reach it. Without an answer the message goes to Claude's
// default, and the chat says so.
void Backend::route(ChatSession *chat) {
    auto *process = new QProcess(this);
    process->setProcessEnvironment(environment());
    process->setWorkingDirectory(QDir::homePath());
    auto done = [this, chat, process] {
        if (chat->process != process)
            return;
        chat->process = nullptr;
        process->deleteLater();
        if (chat->stopped) {
            chat->entries.append({{"kind", "notice"}, {"text", tr("Stopped.")}});
            conclude(chat, false);
            return;
        }
        const bool ran = process->error() != QProcess::FailedToStart && process->exitStatus() == QProcess::NormalExit
                         && process->exitCode() == 0;
        const QJsonObject pick = ran ? QJsonDocument::fromJson(process->readAllStandardOutput().trimmed()).object()
                                     : QJsonObject();
        Conversation &c = chat->conversation;
        // No answer, or one that names no model (the kit's models file can't be read): Claude's default.
        if (!pick.contains("engine")
            || (pick.value("model").toString().isEmpty() && pick.value("name").toString().isEmpty())) {
            chat->runEngine = "claude";
            chat->runModel.clear();
            chat->runEnv.clear();
            chat->runPlain = false;
            chat->runArgs.clear();
            // said once, not under every message while it stays that way
            if (c.lastPick != kNoPick)
                chat->entries.append({{"kind", "notice"},
                                      {"text", tr("The kit couldn't pick a model for this message, so it went to "
                                                  "Claude's default.")}});
            c.lastPick = kNoPick;
        } else {
            const QString engine = pick.value("engine").toString();
            const bool agy = (engine == "agy" || engine == "gemini") && !m_paths.agy.isEmpty();
            chat->runEngine = agy ? "agy" : engine == "claude" || engine == "anthropic" || engine == "agy"
                                                || engine == "gemini" ? "claude" : "local";
            chat->runModel = pick.value("model").toString();
            chat->runEnv = pick.value("env").toObject().toVariantMap();
            chat->runPlain = chat->runEngine == "local" && pick.value("plain").toBool();
            chat->runArgs.clear();
            const QJsonArray more = chat->runEngine == "local" ? pick.value("args").toArray() : QJsonArray();
            for (const auto &value : more)
                if (value.isString())
                    chat->runArgs << value.toString();
            const QString label = pick.value("label").toString(pick.value("name").toString());
            const QString why = pick.value("why").toString().simplified();
            // Said when the pick changes, not under every message.
            if (chat->askedModel == "auto" && label != c.lastPick && !label.isEmpty())
                chat->entries.append({{"kind", "notice"},
                                      {"text", why.isEmpty() ? tr("Auto: %1").arg(label)
                                                             : tr("Auto: %1 (%2)").arg(label, why)}});
            else if (chat->askedModel != "auto" && pick.value("name").toString() != chat->askedModel.mid(4)
                     && !label.isEmpty())
                chat->entries.append({{"kind", "notice"},
                                      {"text", why.isEmpty() ? tr("Answered by %1 instead.").arg(label)
                                                             : tr("Answered by %1 instead: %2").arg(label, why)}});
            c.lastPick = label;
        }
        noteEngine(chat, chat->runEngine);
        launch(chat);
    };
    connect(process, &QProcess::finished, this, done);
    connect(process, &QProcess::errorOccurred, this, [done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            done();
    });
    QTimer::singleShot(15000, process, [process] { process->kill(); });
    chat->process = process;
    process->start(m_paths.models, routeArguments(chat->askedModel, chat->conversation.lastEngine));
    if (chat->process != process)
        return;
    process->write(chat->runPrompt.toUtf8());
    process->closeWriteChannel();
}

void Backend::launch(ChatSession *chat) {
    Conversation &c = chat->conversation;
    const QString engine = chat->runEngine;
    const bool agy = engine == "agy";
    if (m_paths.claude.isEmpty() && (engine == "claude" || engine == "local")) {
        chat->entries.append({{"kind", "error"},
                              {"text", tr("Claude Code isn't installed, so Jarvis can't answer. "
                                          "Use Install Claude Code on the welcome screen (start a new chat), "
                                          "then try again.")}});
        conclude(chat, false);
        return;
    }
    if (!QDir(c.folder).exists()) {
        chat->entries.append({{"kind", "error"},
                              {"text", tr("The working folder %1 doesn't exist any more. "
                                          "Pick another one in Settings and start a new chat.").arg(c.folder)}});
        conclude(chat, false);
        return;
    }

    chat->parser = StreamParser(agy ? StreamParser::Agy : engine == "codex" ? StreamParser::Codex
                                : engine == "gemini" ? StreamParser::Gemini : StreamParser::Claude);
    chat->errorOutput.clear();
    chat->stopped = false;
    chat->retryFresh = false;
    chat->failed = false;
    chat->needsPermission = false;
    chat->resultText.clear();

    auto *process = new QProcess(this);
    process->setWorkingDirectory(c.folder);
    QProcessEnvironment env = environment();
    for (auto it = chat->runEnv.constBegin(); it != chat->runEnv.constEnd(); ++it)
        env.insert(it.key(), it.value().toString());
    process->setProcessEnvironment(env);
    connect(process, &QProcess::readyReadStandardOutput, this, [this, chat, process] {
        for (const auto &event : chat->parser.feed(process->readAllStandardOutput()))
            handleEvent(chat, event);
    });
    connect(process, &QProcess::readyReadStandardError, this,
            [chat, process] { chat->errorOutput += process->readAllStandardError(); });
    connect(process, &QProcess::finished, this, [this, chat, process] {
        if (chat->process == process)
            finishRun(chat);
    });
    connect(process, &QProcess::errorOccurred, this, [this, chat, process, engine](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || chat->process != process)
            return;
        chat->errorOutput =
            (engine == "agy" ? tr("Couldn't start the Antigravity CLI (%1): %2").arg(m_paths.agy, process->errorString())
             : engine == "codex" ? tr("Couldn't start codex (%1): %2").arg(m_paths.codex, process->errorString())
             : engine == "gemini" ? tr("Couldn't start the Gemini command line (%1): %2").arg(m_paths.gemini, process->errorString())
                                  : tr("Couldn't start Claude Code (%1): %2").arg(m_paths.claude, process->errorString()))
                .toUtf8();
        finishRun(chat);
    });

    chat->process = process;
    if (agy)
        process->start(m_paths.agy, agyArguments(c.agySessionId, agyModelFor(chat->runModel, chat->runEffort),
                                                 chat->runPrompt));
    else if (engine == "codex")
        process->start(m_paths.codex, codexArguments(c.codexSessionId, chat->runEffort, codexAccess(m_paths.kitConfig),
                                                     codexRulesFile()));
    else if (engine == "gemini")
        process->start(m_paths.gemini, geminiArguments(c.geminiSessionId, chat->runPrompt, chat->runFiles));
    else
        process->start(m_paths.claude, claudeArguments(sessionOf(chat), chat->runModel, chat->runEffort,
                                                       chat->runEngine == "local" && chat->runPlain, chat->runArgs));
    if (chat->process != process)
        return;  // it failed to start and finishRun() already said so
    if (!agy && engine != "gemini")
        process->write(chat->runPrompt.toUtf8());
    process->closeWriteChannel();
}

void Backend::handleEvent(ChatSession *chat, const ChatEvent &event) {
    EntryModel &entries = chat->entries;
    switch (event.kind) {
    case ChatEvent::Session: {
        QString &session = sessionOf(chat);
        if (event.text != session) {
            session = event.text;
            save(chat);
        }
        break;
    }
    case ChatEvent::TextStart:
        entries.appendText({}, true);
        break;
    case ChatEvent::TextDelta:
        entries.appendText(event.text, false);
        break;
    case ChatEvent::Text:
        entries.appendText(event.text, true);
        break;
    case ChatEvent::ToolStart: {
        QString object;
        const QString label = describeTool(event.name, event.input, chat->conversation.folder, &object);
        entries.append({{"kind", "tool"},
                        {"toolId", event.id},
                        {"name", event.name},
                        {"label", label},
                        {"object", object},
                        {"detail", describeToolInput(event.name, event.input)},
                        {"running", true}});
        break;
    }
    case ChatEvent::ToolResult: {
        QString result = event.text;
        if (result.size() > kResultLimit)
            result = result.left(kResultLimit) + "\n…";
        entries.update(entries.findTool(event.id), {{"running", false}, {"failed", event.failed}, {"result", result}});
        if (event.failed && needsPermission(event.text))
            chat->needsPermission = true;
        break;
    }
    case ChatEvent::Result:
        chat->failed = event.failed;
        chat->resultText = event.text;
        // A session Claude no longer has (its files were cleaned up) would
        // fail every message; start a fresh one instead, once.
        if (event.failed && (chat->runEngine == "claude" || chat->runEngine == "local")
            && event.text.contains("No conversation found") && !chat->retried)
            chat->retryFresh = true;
        break;
    }
}

void Backend::finishRun(ChatSession *chat) {
    if (!chat->process)
        return;
    QProcess *process = chat->process;
    chat->process = nullptr;
    for (const auto &event : chat->parser.feed(process->readAllStandardOutput()))
        handleEvent(chat, event);
    for (const auto &event : chat->parser.finish())
        handleEvent(chat, event);
    chat->errorOutput += process->readAllStandardError();
    process->deleteLater();
#ifdef Q_OS_MACOS
    // A reply that read images passes lines of many megabytes through here; once they are gone,
    // hand the memory back so a long-running window doesn't keep it (and the Mac doesn't swap it).
    QTimer::singleShot(1000, this, [] { malloc_zone_pressure_relief(nullptr, 0); });
#elif defined(__GLIBC__)
    QTimer::singleShot(1000, this, [] { malloc_trim(0); });
#endif

    EntryModel &entries = chat->entries;
    const bool agy = chat->agy();
    entries.settleRunning();
    bool ok = false;
    // ChatGPT's or Gemini's thread is gone (its files were cleaned up, or the folder moved):
    // start a fresh one instead, once, as for Claude.
    if ((chat->runEngine == "codex" || chat->runEngine == "gemini") && !chat->stopped && !chat->retried
        && !sessionOf(chat).isEmpty() && (!chat->parser.sawResult() || chat->failed)
        && threadGone(chat->resultText + "\n" + QString::fromUtf8(chat->errorOutput)))
        chat->retryFresh = true;
    if (chat->stopped) {
        entries.append({{"kind", "notice"}, {"text", tr("Stopped.")}});
    } else if (chat->retryFresh) {
        chat->retried = true;
        sessionOf(chat).clear();
        entries.append({{"kind", "notice"},
                        {"text", tr("The earlier session couldn't be found, so Jarvis is starting fresh.")}});
        save(chat);
        launch(chat);
        return;
    } else if (!chat->parser.sawResult() || chat->failed) {
        QString message = chat->parser.sawResult() ? chat->resultText.trimmed() : QString();
        if (message.isEmpty())
            message = QString::fromUtf8(chat->errorOutput).trimmed();
        if (message.isEmpty())
            message = chat->parser.sawResult() ? tr("Jarvis ran into a problem and couldn't finish.")
                      : agy ? tr("Gemini (agy) stopped unexpectedly (exit code %1).").arg(process->exitCode())
                      : chat->runEngine == "codex" ? tr("ChatGPT (codex) stopped unexpectedly (exit code %1).").arg(process->exitCode())
                      : chat->runEngine == "gemini" ? tr("Gemini stopped unexpectedly (exit code %1).").arg(process->exitCode())
                            : tr("Claude Code stopped unexpectedly (exit code %1).").arg(process->exitCode());
        bool signedOut = false;
        const QString raw = message;
        message = friendlyError(message, &signedOut);
        const bool otherTool = chat->runEngine == "codex" || chat->runEngine == "gemini";
        if (otherTool && !signedOut && message != raw)   // offline: it was ChatGPT or Gemini that couldn't be reached
            message = tr("Jarvis couldn't reach %1. Check your internet connection and send the message again.")
                          .arg(chat->runEngine == "codex" ? "ChatGPT" : "Gemini") + "\n\n" + raw;
        if (signedOut && agy)
            message = tr("The Antigravity CLI isn't signed in. Run agy in a terminal once to sign in, then send "
                         "your message again.");
        else if (signedOut && chat->runEngine == "codex")
            message = tr("codex isn't signed in. Run codex in Terminal once and choose Sign in with ChatGPT, then "
                         "send your message again.");
        else if (signedOut && chat->runEngine == "gemini")
            message = tr("The Gemini command line isn't signed in. Run gemini in Terminal once and choose Login "
                         "with Google, then send your message again.");
        else if (signedOut && chat->runEngine == "claude")
            setAuthState("signedOut");
        else if (chat->runEngine == "local")
            message = tr("The local model didn't answer. Check that it is running (in a terminal: jarvis-models "
                         "test), or pick another model for this message.") + "\n\n" + message;
        entries.append({{"kind", "error"}, {"text", message}});
    } else {
        ok = true;
        if (m_authState != "signedIn" && chat->runEngine == "claude")
            setAuthState("signedIn", m_account);
        // Without streamed text (an older CLI), the final result is the reply.
        if (entries.lastReply().isEmpty() && !chat->resultText.trimmed().isEmpty())
            entries.appendText(chat->resultText, true);
        if (m_readAloud && chat == m_cur)
            speak(entries.lastReply());
    }
    if (chat->needsPermission && !chat->stopped && chat->runEngine == "claude" && !chat->conversation.sessionId.isEmpty())
        entries.append({{"kind", "permission"},
                        {"text", tr("Jarvis needed your OK for a step and can't ask in a chat. "
                                    "Continue this chat in the terminal to approve it there.")}});
    conclude(chat, ok);
}

void Backend::conclude(ChatSession *chat, bool ok) {
    const QString id = chat->conversation.id;
    chat->entries.settleRunning();
    chat->running = false;
    chat->folded.setLive(false);
    m_running.remove(id);
    const bool onScreen = chat == m_cur;
    // A message written while it answered goes out now (after a Stop too: it is
    // usually what the person wanted instead).
    if (!chat->queued.isEmpty()) {
        const QVariantMap next = chat->queued.takeFirst();
        if (onScreen)
            emit queuedChanged();
        save(chat);
        emit replyFinished(ok);
        deliver(chat, next.value("text").toString(), next.value("files").toStringList(),
                next.value("model").toString(), next.value("effort").toString());
        return;
    }
    if (!onScreen)
        m_unread.insert(id);
    save(chat);   // also tells the sidebar
    if (onScreen) {
        emit busyChanged();
    } else {
        emit finishedElsewhere(id, chat->conversation.title, ok);
        chat->deleteLater();   // it is on disk; opening it reads it back
    }
    emit replyFinished(ok);
}

void Backend::stopRun(ChatSession *chat) {
    if (!chat || !chat->process)
        return;
    chat->stopped = true;
    chat->process->terminate();
    QPointer<QProcess> process = chat->process;
    QTimer::singleShot(2000, this, [process] {
        if (process && process->state() != QProcess::NotRunning)
            process->kill();
    });
}

void Backend::stop() {
    if (m_sayProcess && m_sayProcess->state() != QProcess::NotRunning)
        m_sayProcess->kill();
    stopRun(m_cur);
}

void Backend::stopConversation(const QString &id) {
    stopRun(m_running.value(id));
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
    m_showPictures = settings.value("showPictures").toBool(false);
    m_progressPins = settings.value("progressPins").toVariant().toStringList();
    m_progressSort = settings.value("progressSort").toString("attention");
    m_lastModel = settings.value("model").toString();
    m_lastEffort = settings.value("effort").toString();
    adoptModel();
}

void Backend::saveSettings() {
    QDir().mkpath(QFileInfo(m_paths.settingsFile).absolutePath());
    QSaveFile file(m_paths.settingsFile);
    const QJsonObject settings{{"workingFolder", m_workingFolder},
                               {"readAloud", m_readAloud},
                               {"showPictures", m_showPictures},
                               {"progressPins", QJsonArray::fromStringList(m_progressPins)},
                               {"progressSort", m_progressSort},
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

void Backend::setShowPictures(bool on) {
    if (on == m_showPictures)
        return;
    m_showPictures = on;
    saveSettings();
    emit settingsChanged();
}

void Backend::setProgressPinned(const QString &project, bool pinned) {
    if (project.isEmpty() || pinned == m_progressPins.contains(project))
        return;
    if (pinned)
        m_progressPins.append(project);
    else
        m_progressPins.removeAll(project);
    saveSettings();
    emit progressChanged();
}

void Backend::setProgressSort(const QString &sort) {
    if (sort == m_progressSort)
        return;
    m_progressSort = sort;
    saveSettings();
    emit progressChanged();
}

void Backend::setWorkingFolder(const QString &folder) {
    if (folder.isEmpty() || !QDir(folder).exists()) {
        emit problem(tr("%1 isn't a folder.").arg(folder));
        return;
    }
    m_workingFolder = QDir::cleanPath(folder);
    if (m_cur->conversation.id.isEmpty())   // picked for the new chat on screen: it goes there too
        m_cur->conversation.folder.clear();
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
        const QString given = url.isLocalFile() ? url.toLocalFile() : value.toString();
        if (!QFileInfo::exists(given)) {
            emit problem(tr("Only files on this computer can be attached."));
            continue;
        }
        const QString path = keepAttachment(given);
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

bool Backend::isTemporaryPath(const QString &path) {
    const QString clean = QDir::cleanPath(path);
    QStringList roots{QDir::cleanPath(QDir::tempPath()), "/tmp", "/private/tmp", "/var/tmp", "/var/folders",
                      "/private/var/folders"};
    const QString canonical = QFileInfo(QDir::tempPath()).canonicalFilePath();
    if (!canonical.isEmpty())
        roots << canonical;
    for (const QString &root : std::as_const(roots))
        if (clean.startsWith(root + "/"))
            return true;
    return clean.contains("/TemporaryItems/");
}

// A file from a temporary folder is copied into the app's attachments folder,
// so it can still be opened from the chat later; anything else is used where it is.
QString Backend::keepAttachment(const QString &path) {
    const QString directory = m_paths.dataDirectory + "/attachments";
    const QFileInfo info(path);
    if (!info.isFile() || !isTemporaryPath(path) || QDir::cleanPath(path).startsWith(QDir::cleanPath(directory) + "/")
        || info.size() > 200ll * 1024 * 1024)
        return path;
    QDir().mkpath(directory);
    const QString stamp = QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss-zzz");
    const QString suffix = info.completeSuffix().isEmpty() ? QString() : "." + info.completeSuffix();
    const QString kept = directory + "/" + info.baseName().left(80) + "-" + stamp + suffix;
    return QFile::copy(path, kept) ? kept : path;
}

bool Backend::isImage(const QString &path) const {
    static const QStringList kinds{"png", "jpg", "jpeg", "gif", "webp", "bmp", "tif", "tiff", "heic", "heif", "svg"};
    return kinds.contains(QFileInfo(path).suffix().toLower());
}

QSize Backend::imageSize(const QString &path) const {
    if (!isImage(path))
        return {0, 0};
    QImageReader reader(path);
    reader.setAutoTransform(true);
    QSize size = reader.size();
    if (!size.isValid())
        return {0, 0};
    // a photo taken sideways is stored unrotated
    if (reader.transformation() & QImageIOHandler::TransformationRotate90)
        size.transpose();
    return size;
}

bool Backend::fileExists(const QString &path) const {
    return !path.isEmpty() && QFileInfo::exists(path);
}

QString Backend::fileUrl(const QString &path) const {
    return QUrl::fromLocalFile(path).toString();
}

void Backend::openFile(const QString &path) {
    if (!fileExists(path)) {
        emit problem(tr("%1 isn't there any more: it was moved or deleted after you sent it.").arg(tildePath(path)));
        return;
    }
    openLocalFile(path);
}

void Backend::openLocalFile(const QString &path) {
    if (!QDesktopServices::openUrl(QUrl::fromLocalFile(path)))
        emit problem(tr("Couldn't open %1.").arg(tildePath(path)));
}

void Backend::revealFile(const QString &path) {
    if (!fileExists(path)) {
        emit problem(tr("%1 isn't there any more: it was moved or deleted after you sent it.").arg(tildePath(path)));
        return;
    }
#ifdef Q_OS_MACOS
    QProcess::startDetached("/usr/bin/open", {"-R", path});
#else
    openLocalFile(QFileInfo(path).absolutePath());
#endif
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
    if (QProcess *old = m_sayProcess) {
        // Told to stop and let go when it has: the window doesn't stand still waiting for it.
        old->disconnect(this);
        if (old->state() == QProcess::NotRunning) {
            old->deleteLater();
        } else {
            connect(old, &QProcess::finished, old, &QObject::deleteLater);
            connect(old, &QProcess::errorOccurred, old, &QObject::deleteLater);
            old->kill();
        }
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
                Platform::start(m_sayProcess, m_paths.say, {text});
            }
        });
    }
    Platform::start(m_sayProcess, m_paths.say, arguments);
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
    runSignInCheck(false);
}

void Backend::pollSignIn() {
    runSignInCheck(true);
}

void Backend::runSignInCheck(bool quiet) {
    if (m_paths.claude.isEmpty() || m_statusProcess || m_loginProcess)
        return;
    auto *process = new QProcess(this);
    m_statusProcess = process;
    process->setProcessEnvironment(environment());
    process->setWorkingDirectory(QDir::homePath());
    // A quiet check (the poll after a terminal sign-in) keeps showing the last known state:
    // "checking" would count as ready and swap the sign-in screen for the chat every few seconds.
    if (!quiet)
        setAuthState("checking", m_account);
    auto done = [this, process, quiet] {
        if (process->property("done").toBool())
            return;
        process->setProperty("done", true);
        QString account;
        const QString state = process->error() == QProcess::FailedToStart
                                  ? QString("unknown") : parseAuthStatus(process->readAllStandardOutput(), &account);
        process->deleteLater();
        // Quietly, only a definite answer changes what's shown.
        if (quiet && state != "signedIn" && state != "signedOut")
            return;
        setAuthState(state, account);
        if (state == "signedIn")
            m_signInPoll.stop();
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
    m_signInPoll.stop();   // signing in in the browser instead of the terminal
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
#ifdef Q_OS_WIN
    QStringList installer = WinPlatform::installClaudeCommand();
    const QString installerProgram = installer.takeFirst();
    process->start(installerProgram, installer);
#else
    process->start("/bin/bash", {"-c", "curl -fsSL https://claude.ai/install.sh | bash"});
#endif
}

void Backend::openUrl(const QString &url) {
    QDesktopServices::openUrl(QUrl(url));
}

bool Backend::canOpenTerminal() const {
#ifdef Q_OS_MACOS
    return claudeFound();
#elif defined(Q_OS_WIN)
    return claudeFound();   // a console window of its own always opens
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
        QString shell = QString("cd %1 && env -u CLAUDE_CONFIG_DIR %2 --resume %3 --permission-mode %4")
                            .arg(quote(folder), quote(claude), quote(sessionId), permissionMode());
        for (const QString &arg : extra)
            shell += " " + quote(arg);
        QString script = shell;
        script.replace("\\", "\\\\").replace("\"", "\\\"");
        return {"/usr/bin/osascript", "-e", "tell application \"Terminal\" to activate", "-e",
                "tell application \"Terminal\" to do script \"" + script + "\""};
    }
    return QStringList{"xdg-terminal-exec", "--dir=" + folder, "--", "env", "-u", "CLAUDE_CONFIG_DIR",
                       "OMARCHY_AGENT_CLAUDE_HOME=", claude, "--resume", sessionId, "--permission-mode", permissionMode()}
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

QStringList Backend::toolTerminalCommand(const QString &program, const QStringList &args, const QString &folder,
                                         bool mac) {
    if (mac) {
        auto quote = [](QString s) { return "'" + s.replace("'", "'\\''") + "'"; };
        QString script = QString("cd %1 && %2").arg(quote(folder), quote(program));
        for (const QString &arg : args)
            script += " " + quote(arg);
        script.replace("\\", "\\\\").replace("\"", "\\\"");
        return {"/usr/bin/osascript", "-e", "tell application \"Terminal\" to activate", "-e",
                "tell application \"Terminal\" to do script \"" + script + "\""};
    }
    return QStringList{"xdg-terminal-exec", "--dir=" + folder, "--", program} + args;
}

QStringList Backend::kitTerminalArguments(const QString &claude, const QString &sessionId, const QString &folder) {
    // jarvis-term run "<window title>" <folder> <command> [arguments...]
    return {"run", "Jarvis Chat", folder, "env", "-u", "CLAUDE_CONFIG_DIR", claude, "--resume", sessionId,
            "--permission-mode", permissionMode()};
}

QStringList Backend::loginTerminalCommand(const QString &claude, const QString &folder, bool mac) {
    if (mac) {
        auto quote = [](QString s) { return "'" + s.replace("'", "'\\''") + "'"; };
        QString script = QString("cd %1 && env -u CLAUDE_CONFIG_DIR %2 /login").arg(quote(folder), quote(claude));
        script.replace("\\", "\\\\").replace("\"", "\\\"");
        return {"/usr/bin/osascript", "-e", "tell application \"Terminal\" to activate", "-e",
                "tell application \"Terminal\" to do script \"" + script + "\""};
    }
    return {"xdg-terminal-exec", "--dir=" + folder, "--", "env", "-u", "CLAUDE_CONFIG_DIR",
            "OMARCHY_AGENT_CLAUDE_HOME=", claude, "/login"};
}

void Backend::signInInTerminal() {
    if (!canOpenTerminal())
        return;
#ifdef Q_OS_WIN
    if (!WinPlatform::openTerminal(tr("Sign in to Claude"), QDir::homePath(), {m_paths.claude, "/login"})) {
        emit problem(tr("Couldn't open a terminal."));
        return;
    }
    m_signInClock.start();
    m_signInPoll.start();
    return;
#endif
    const QString home = QDir::homePath();
    bool started = false;
#ifdef Q_OS_MACOS
    // With the kit, the same terminal app as the rest of Jarvis.
    const QString kitTerminal = home + "/.local/bin/jarvis-term";
    started = QFileInfo(kitTerminal).isExecutable()
              && QProcess::startDetached(kitTerminal,
                                         {"run", "Sign in to Claude", home, "env", "-u", "CLAUDE_CONFIG_DIR",
                                          m_paths.claude, "/login"},
                                         home);
    const bool mac = true;
#else
    const bool mac = false;
#endif
    if (!started) {
        QStringList command = loginTerminalCommand(m_paths.claude, home, mac);
        const QString program = command.takeFirst();
        started = QProcess::startDetached(program, command, home);
    }
    if (!started) {
        emit problem(tr("Couldn't open a terminal."));
        return;
    }
    m_signInClock.start();
    m_signInPoll.start();
}

void Backend::openInTerminal() {
    // A chat ChatGPT or Gemini answered last carries on in that tool, on its own thread.
    {
        const Conversation &c = m_cur->conversation;
        const bool codex = c.lastEngine == "codex" && !m_paths.codex.isEmpty() && !c.codexSessionId.isEmpty();
        const bool gemini = c.lastEngine == "gemini" && !m_paths.gemini.isEmpty() && !c.geminiSessionId.isEmpty();
        if (codex || gemini) {
            if (busy() || !canOpenTerminal())
                return;
#ifdef Q_OS_MACOS
            const bool onMac = true;
#else
            const bool onMac = false;
#endif
            QStringList command = codex ? toolTerminalCommand(m_paths.codex, {"resume", c.codexSessionId}, currentFolder(), onMac)
                                        : toolTerminalCommand(m_paths.gemini, {"--resume", c.geminiSessionId}, currentFolder(), onMac);
            const QString program = command.takeFirst();
            if (!QProcess::startDetached(program, command, currentFolder()))
                emit problem(tr("Couldn't open a terminal."));
            return;
        }
    }
#ifdef Q_OS_MACOS
    // With the kit, the same terminal app as the agents and the main session.
    const QString kitTerminal = QDir::homePath() + "/.local/bin/jarvis-term";
    if (QFileInfo(kitTerminal).isExecutable()
        && QProcess::startDetached(kitTerminal,
                                   kitTerminalArguments(m_paths.claude, m_cur->conversation.sessionId, currentFolder()),
                                   currentFolder()))
        return;
    const bool mac = true;
#else
    const bool mac = false;
#endif
    // The thread the chat is on now: Gemini's when it last answered.
    const Conversation &c = m_cur->conversation;
    const bool agy = c.lastEngine == "agy" && !m_paths.agy.isEmpty();
    const QString session = agy ? c.agySessionId : c.sessionId;
    if (session.isEmpty() || busy() || !canOpenTerminal())
        return;
    QStringList extra;
    if (!m_model.isEmpty() && !isAgyModel(m_model) && !isRoutedModel(m_model) && !isToolModel(m_model))
        extra << "--model" << m_model;
    if (!m_effort.isEmpty() && !isAgyModel(m_model) && !isToolModel(m_model))
        extra << "--effort" << m_effort;
#ifdef Q_OS_WIN
    const QStringList run = agy ? QStringList{m_paths.agy, "--conversation", session}
                                : QStringList{m_paths.claude, "--resume", session, "--permission-mode", permissionMode()} + extra;
    if (!WinPlatform::openTerminal(QStringLiteral("Jarvis Chat"), currentFolder(), run))
        emit problem(tr("Couldn't open a terminal."));
    return;
#endif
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
                // a brief's task checkbox (Kit::briefWithTasks) is a box to click, not a link to read
                chars.setFontUnderline(!chars.anchorHref().startsWith("jtask:"));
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
