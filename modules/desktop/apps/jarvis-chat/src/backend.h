#pragma once

#include <QDateTime>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QSet>
#include <QSize>
#include <QTimer>
#include <QVariantList>

#include "agymodels.h"
#include "conversationstore.h"
#include "entrymodel.h"
#include "streamparser.h"

class FilePicker;

// Where things live. Tests point every path at a temp directory and a fake
// claude script.
struct BackendPaths {
    QString dataDirectory;  // conversations/ and attachments/ go in here
    QString settingsFile;
    QString claude;         // the Claude Code CLI, empty when it isn't installed
    QString say;            // the kit's ~/.local/bin/say, or macOS's own; empty when there is none
    QString superwhisper;   // empty when Superwhisper's CLI isn't installed (always on macOS)
    QString agy;            // the Antigravity CLI, for Gemini; empty when it isn't installed
    QString codex;          // OpenAI's codex command line, for ChatGPT; empty when it isn't installed
    QString gemini;         // Google's Gemini command line; empty when it isn't installed
    QString defaultFolder;  // the working folder until one is picked
    QString kitConfig;      // ~/.config/jarvis/kit.env, there when the Jarvis kit is installed
    QString models;         // the kit's jarvis-models (which model answers what); empty without it
    QString agyModelsCache; // the last `agy models` output, so the list is there at once

    static BackendPaths defaults();
    // A program on PATH or in the places a desktop launch leaves off PATH
    // (mise's wrappers, ~/.local/bin, Claude's own installer, Homebrew).
    static QString findProgram(const QString &name);
    // An app opened from the Finder gets a bare PATH (/usr/bin:/bin:...), so
    // claude, node and the tools Claude runs aren't found. Asks the login
    // shell for the person's PATH once and adopts it. macOS only.
    static void adoptLoginShellPath();
};

// One chat while it is open or answering: its lines and the Claude (or Gemini)
// run behind its last message. The window shows one of these; the others keep
// running and are picked up again from the sidebar.
class ChatSession : public QObject {
public:
    explicit ChatSession(QObject *parent = nullptr) : QObject(parent), folded(&entries) {}
    bool busy() const { return running; }
    bool agy() const { return runEngine == "agy"; }

    Conversation conversation;
    EntryModel entries;
    FoldedEntries folded;

    bool running = false;       // from send() until the reply (or the error) is in
    QPointer<QProcess> process; // the model picker first (Auto), then Claude Code or agy
    StreamParser parser;
    QByteArray errorOutput;
    QString runPrompt;
    QString askedModel;         // the switcher's choice when the message was sent
    QString runEngine;          // "claude", "agy", "local", "codex" or "gemini": what the message went to
    QStringList runFiles;       // the files sent with it (Gemini may only read inside the folders it is given)
    QString runModel;           // --model for this run ("" = the CLI's own default)
    QString runEffort;
    QVariantMap runEnv;         // extra environment (a local model's address)
    bool runPlain = false;      // a local model that only answers (no tools, a short system prompt)
    QStringList runArgs;        // more options for Claude Code (a model on a provider's server: how it may act)
    QString resultText;
    bool stopped = false;
    bool retried = false;
    bool retryFresh = false;
    bool failed = false;
    bool needsPermission = false;
    // Messages written while it was answering, sent one by one when it's done:
    // {text, files, model, effort}.
    QList<QVariantMap> queued;
};

// The app's one job: send a message to Jarvis (Claude Code) and show the
// reply as it streams in. Runs `claude -p` once per message and resumes the
// conversation's session after the first. Each chat has its own run, so one
// can be left answering while another is read or written to.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(EntryModel *entries READ entries NOTIFY currentChanged)
    // The same lines with finished runs of steps folded (the Mac chat's list).
    Q_PROPERTY(FoldedEntries *foldedEntries READ foldedEntries NOTIFY currentChanged)
    Q_PROPERTY(QVariantList conversations READ conversations NOTIFY conversationsChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY conversationsChanged)
    Q_PROPERTY(QString currentId READ currentId NOTIFY currentChanged)
    Q_PROPERTY(QString currentTitle READ currentTitle NOTIFY currentChanged)
    Q_PROPERTY(QString currentFolder READ currentFolder NOTIFY currentChanged)
    Q_PROPERTY(QString displayFolder READ displayFolder NOTIFY currentChanged)
    Q_PROPERTY(QString workingFolder READ workingFolder NOTIFY settingsChanged)
    Q_PROPERTY(bool readAloud READ readAloud WRITE setReadAloud NOTIFY settingsChanged)
    Q_PROPERTY(bool showPictures READ showPictures WRITE setShowPictures NOTIFY settingsChanged)
    // The timeline's Progress page: the projects pinned to the top (their keys) and its
    // order (a sort Kit::orderBetter knows; "attention" as jarvis-better lists them).
    Q_PROPERTY(QStringList progressPins READ progressPins NOTIFY progressChanged)
    Q_PROPERTY(QString progressSort READ progressSort WRITE setProgressSort NOTIFY progressChanged)
    Q_PROPERTY(bool canReadAloud READ canReadAloud CONSTANT)
    Q_PROPERTY(bool canDictate READ canDictate CONSTANT)
    Q_PROPERTY(bool dictating READ dictating NOTIFY dictatingChanged)
    Q_PROPERTY(bool claudeFound READ claudeFound NOTIFY setupChanged)
    // "checking", "signedIn", "signedOut", or "unknown" (an older Claude Code
    // that can't say; treated as fine). Only meaningful when claudeFound.
    Q_PROPERTY(QString authState READ authState NOTIFY setupChanged)
    Q_PROPERTY(QString account READ account NOTIFY setupChanged)
    Q_PROPERTY(bool signingIn READ signingIn NOTIFY setupChanged)
    Q_PROPERTY(QString signInUrl READ signInUrl NOTIFY setupChanged)
    Q_PROPERTY(bool installing READ installing NOTIFY setupChanged)
    Q_PROPERTY(QString installLog READ installLog NOTIFY setupChanged)
    // Everything needed to chat: Claude Code there and signed in.
    Q_PROPERTY(bool ready READ ready NOTIFY setupChanged)
    Q_PROPERTY(bool kitInstalled READ kitInstalled CONSTANT)
    // A terminal to carry a chat on in (approving a step, a long job, /commands).
    Q_PROPERTY(bool canOpenTerminal READ canOpenTerminal CONSTANT)
    Q_PROPERTY(QString displayDataDirectory READ displayDataDirectory CONSTANT)
    // The chat on screen is answering. Other chats may be too: runningCount.
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(int runningCount READ runningCount NOTIFY conversationsChanged)
    // When the chat on screen was last written to (ms since the epoch; 0 for a new one).
    Q_PROPERTY(qint64 currentUpdated READ currentUpdated NOTIFY conversationsChanged)
    Q_PROPERTY(QStringList attachments READ attachments NOTIFY attachmentsChanged)
    // What waits to be sent in the chat on screen, after the reply it is giving: [{text, files}].
    Q_PROPERTY(QVariantList queued READ queued NOTIFY queuedChanged)
    // The model switcher: [{id, label, engine}], "" being the CLI's own default.
    // With the kit's jarvis-models: "auto" (the kit picks per message) and the
    // models that run on this computer ("kit:<name>", engine "local").
    Q_PROPERTY(QVariantList models READ models NOTIFY modelsChanged)
    Q_PROPERTY(QStringList efforts READ efforts CONSTANT)
    // This chat's choice (a new chat starts with the last one picked).
    Q_PROPERTY(QString model READ model WRITE setModel NOTIFY modelChanged)
    Q_PROPERTY(QString effort READ effort WRITE setEffort NOTIFY modelChanged)
    Q_PROPERTY(QString modelLabel READ modelLabel NOTIFY modelChanged)

public:
    explicit Backend(const BackendPaths &paths = BackendPaths::defaults(), FilePicker *picker = nullptr,
                     QObject *parent = nullptr);
    ~Backend() override;

    EntryModel *entries() { return &m_cur->entries; }
    FoldedEntries *foldedEntries() { return &m_cur->folded; }
    // [{id, title, updated, running, unread}], newest first. "unread": it finished
    // answering while another chat was on screen.
    QVariantList conversations() const;
    // The same rows for other words (every chat when there are none), whatever the
    // sidebar is filtered by: the command palette's search.
    Q_INVOKABLE QVariantList findChats(const QString &words) const;
    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &query);
    QString currentId() const { return m_cur->conversation.id; }
    QString currentTitle() const { return m_cur->conversation.title; }
    qint64 currentUpdated() const { return m_cur->conversation.updated; }
    QString currentFolder() const;
    QString displayFolder() const;
    QString workingFolder() const { return m_workingFolder; }
    bool readAloud() const { return m_readAloud; }
    void setReadAloud(bool on);
    bool showPictures() const { return m_showPictures; }
    void setShowPictures(bool on);
    QStringList progressPins() const { return m_progressPins; }
    Q_INVOKABLE void setProgressPinned(const QString &project, bool pinned);
    QString progressSort() const { return m_progressSort; }
    void setProgressSort(const QString &sort);
    bool canReadAloud() const { return !m_paths.say.isEmpty(); }
    bool canDictate() const { return !m_paths.superwhisper.isEmpty(); }
    bool dictating() const { return m_dictating; }
    bool claudeFound() const { return !m_paths.claude.isEmpty(); }
    QString authState() const { return m_authState; }
    QString account() const { return m_account; }
    bool signingIn() const { return m_loginProcess != nullptr; }
    QString signInUrl() const { return m_signInUrl; }
    bool installing() const { return m_installProcess != nullptr; }
    QString installLog() const { return m_installLog; }
    bool ready() const { return claudeFound() && m_authState != "signedOut"; }
    bool kitInstalled() const { return !m_paths.kitConfig.isEmpty() && QFileInfo::exists(m_paths.kitConfig); }
    bool canOpenTerminal() const;
    QString displayDataDirectory() const { return tildePath(m_paths.dataDirectory); }
    bool busy() const { return m_cur->busy(); }
    int runningCount() const { return m_running.size(); }
    // How many times the sidebar's list has been put together (the tests count them:
    // reading the list, however often, must not build it again).
    int listBuilds() const { return m_listBuilds; }
    QStringList attachments() const { return m_attachments; }
    QVariantList queued() const;
    const Conversation &current() const { return m_cur->conversation; }
    QVariantList models() const {
        return modelChoices(m_paths.agy.isEmpty() ? QList<AgyFamily>() : m_agyFamilies)
               + toolChoices(!m_paths.codex.isEmpty(), !m_paths.gemini.isEmpty())
               + m_kitModels;
    }
    // The effort a model really runs at: for Gemini, the nearest level its
    // family has ("" when it has none); for Claude, the effort as picked.
    Q_INVOKABLE QString effortFor(const QString &model, const QString &effort) const;
    // The full `agy --model` id for a chat's model and effort (a family, a full id, or none). A full id this
    // account's own listing doesn't have gives way to the first family it does have.
    QString agyModelFor(const QString &model, const QString &effort) const;
    // Runs `agy models` in the background and updates the list (and the cache).
    Q_INVOKABLE void refreshAgyModels();
    // Ask the last message again (with its files, where they still exist).
    Q_INVOKABLE bool retry();
    QStringList efforts() const { return {"", "low", "medium", "high", "xhigh", "max"}; }
    QString model() const { return m_model; }
    void setModel(const QString &model);
    QString effort() const { return m_effort; }
    void setEffort(const QString &effort);
    QString modelLabel() const;

    Q_INVOKABLE void newChat();
    Q_INVOKABLE void openConversation(const QString &id);
    // Opens the conversation that holds this Claude session (jarvis-chat
    // --conversation); false when none of the conversations here does.
    Q_INVOKABLE bool openSession(const QString &sessionId);
    Q_INVOKABLE void deleteConversation(const QString &id);
    // While the chat is answering, the message waits in its queue and goes out
    // as soon as the reply is in.
    Q_INVOKABLE bool send(const QString &text);
    Q_INVOKABLE void removeQueued(int index);
    // Takes a waiting message out of the queue to edit it: its text (its files go
    // back to the attachments).
    Q_INVOKABLE QString takeQueued(int index);
    // Stops the chat on screen; stopConversation stops any chat by its id.
    Q_INVOKABLE void stop();
    Q_INVOKABLE void stopConversation(const QString &id);
    Q_INVOKABLE bool isRunning(const QString &id) const { return m_running.contains(id); }
    // A chat about one of the scheduled agents, in place of a terminal: `about` is
    // what `jarvis-agents talk|resume <id> --json` printed ({mode, id, name, title,
    // cwd, prompt, sessionId}). "talk" starts a chat that first reads how the agent
    // works; "resume" carries on the Claude session of its last run. A chat already
    // open on the same agent and mode from today is brought back instead.
    Q_INVOKABLE bool startAgentChat(const QVariantMap &about);
    // Reads the kit's model list again (jarvis-models list --json).
    Q_INVOKABLE void reloadModels();
    Q_INVOKABLE void pickFolder();
    Q_INVOKABLE void setWorkingFolder(const QString &folder);
    // A new chat that works in `folder` (a job's folder, for Continue in Chat),
    // without changing the working folder new chats start in.
    Q_INVOKABLE void newChatIn(const QString &folder);
    Q_INVOKABLE void pickAttachments();
    Q_INVOKABLE void attachUrls(const QVariantList &urls);
    Q_INVOKABLE void removeAttachment(int index);
    // Attaches an image or files from the clipboard; false when the clipboard
    // only holds text, so the input box pastes it as usual.
    Q_INVOKABLE bool pasteAttachment();
    Q_INVOKABLE void dictate();
    // Asks Claude Code whether it is signed in (claude auth status).
    Q_INVOKABLE void checkSignIn();
    // The same check without the passing "checking" state: authState only changes on a
    // definite answer (signedIn or signedOut). Used by the poll after a terminal sign-in.
    Q_INVOKABLE void pollSignIn();
    // Runs `claude auth login`, which opens the browser to sign in.
    Q_INVOKABLE void signIn();
    // The code the sign-in page shows, when the browser can't hand it back.
    Q_INVOKABLE void submitSignInCode(const QString &code);
    Q_INVOKABLE void cancelSignIn();
    // Runs Claude Code's official installer (claude.ai/install.sh).
    Q_INVOKABLE void installClaude();
    Q_INVOKABLE void openUrl(const QString &url);
    // Resumes this chat's Claude session in a terminal, where Claude Code can
    // ask before a step and slash commands and long jobs work as usual.
    Q_INVOKABLE void openInTerminal();
    // Signs in to Claude in a terminal (claude /login) for people who'd rather
    // not use the browser flow; looks again every few seconds until it's done.
    Q_INVOKABLE void signInInTerminal();
    // Reads a reply aloud now (the Read Aloud button under a reply), stopping
    // whatever is being read.
    Q_INVOKABLE void speak(const QString &markdown);
    // The language replies are read aloud in (macOS's say picks a voice).
    void setSpeechLanguage(const QString &language) { m_speechLanguage = language; }
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE QVariantList segments(const QString &markdown) const { return splitMarkdown(markdown); }
    Q_INVOKABLE QString fileName(const QString &path) const;
    // A file sent with a message: whether it is a picture (shown small in the
    // bubble), whether it is still there, and opening it (Preview, or whatever
    // the system opens that kind of file with).
    Q_INVOKABLE bool isImage(const QString &path) const;
    // A picture's own size in pixels (0 by 0 when it can't be read as one).
    Q_INVOKABLE QSize imageSize(const QString &path) const;
    Q_INVOKABLE bool fileExists(const QString &path) const;
    Q_INVOKABLE QString fileUrl(const QString &path) const;
    Q_INVOKABLE void openFile(const QString &path);
    Q_INVOKABLE void revealFile(const QString &path);
    // A reply's Markdown as rich text with room between paragraphs and links
    // and inline code in the theme's colors (Text.MarkdownText has neither).
    Q_INVOKABLE QString markdownHtml(const QString &markdown, const QString &linkColor,
                                     const QString &codeBackground) const;

    // Pieces of a reply: prose (Markdown) and fenced code blocks, so code
    // can have its own box and copy button. [{code: bool, text, language}]
    static QVariantList splitMarkdown(const QString &markdown);
    // A reply as plain sentences for reading aloud.
    static QString speakable(const QString &markdown);
    // plain: a small model on this computer that only answers (models.json "chat": "plain"): no tools, no
    // connectors or commands, and a short system prompt in place of Claude Code's own.
    // more: what the kit says a model on a provider's server needs (its mode, the sandbox, what it may use).
    // They go last, so they are the ones that count.
    static QStringList claudeArguments(const QString &sessionId, const QString &model = {},
                                       const QString &effort = {}, bool plain = false,
                                       const QStringList &more = {});
    // Claude's models, plus Gemini 4 Neon through the Antigravity CLI when it's there.
    // Claude's models, then the Gemini families agy offers (the "Antigravity" group).
    static QVariantList modelChoices(const QList<AgyFamily> &gemini);
    static bool isAgyModel(const QString &model) { return model.startsWith("gemini"); }
    // ChatGPT through codex ("tool:codex") and Gemini through its own command line
    // ("tool:gemini"), when they are installed: a whole chat can run on either.
    static QVariantList toolChoices(bool codex, bool gemini);
    static bool isToolModel(const QString &model) { return model.startsWith("tool:"); }
    // `codex exec --json` for a ChatGPT chat; the message goes in on stdin ("-").
    // It may change files in the chat's folder (its workspace-write sandbox) and
    // never stops to ask. Effort is codex's reasoning effort (xhigh and max: high).
    // access: "" (the folder only, the default), "network" (the sandbox, with the
    // network) or "full" (no sandbox; rules is the file it is told to read first).
    static QStringList codexArguments(const QString &threadId, const QString &effort, const QString &access = {},
                                      const QString &rules = {});
    // JARVIS_CHAT_CODEX_ACCESS, from the environment or the kit's settings file.
    static QString permissionMode();
    static QString codexAccess(const QString &kitConfig);
    // What a codex with the run of the computer reads first: the kit's rules for this computer, if any.
    static QString codexRulesFile();
    // `gemini --output-format stream-json` for a Gemini chat. Edits are allowed
    // (auto_edit); a step that would need asking is left out. files: what was
    // attached, whose folders it may read.
    static QStringList geminiArguments(const QString &sessionId, const QString &prompt, const QStringList &files);
    // "auto" and "kit:<name>" are answered by whatever jarvis-models route says.
    static bool isRoutedModel(const QString &model) { return model == "auto" || model.startsWith("kit:"); }
    // The switcher's extra entries from `jarvis-models list --json`.
    static QVariantList kitModelChoices(const QByteArray &listJson);
    // `jarvis-models route` for a chat message (the message goes in on stdin).
    // `engine`: the one this chat is on, so a follow-up stays with what has seen the chat.
    static QStringList routeArguments(const QString &asked, const QString &engine);
    // Files in a temporary folder (a screenshot dragged from its thumbnail, a
    // download not kept) are gone minutes later; those are copied into the app's
    // own attachments folder when attached.
    static bool isTemporaryPath(const QString &path);
    // `agy -p` for a Gemini chat. Gemini's effort is part of the model name
    // (gemini-4-neon-high); max maps to xhigh, its top level.
    static QStringList agyArguments(const QString &conversationId, const QString &agyModel, const QString &prompt);
    const QList<AgyFamily> &agyFamilies() const { return m_agyFamilies; }
    static QProcessEnvironment claudeEnvironment(const QProcessEnvironment &base);
    // The prompt Claude gets: the message plus the paths of attached files.
    static QString promptFor(const QString &text, const QStringList &attachments);
    // What went wrong, in words a non-technical person can act on, for the
    // errors people hit on day one (not signed in, no internet); anything
    // else comes back as it was. Sets *signedOut for a sign-in problem.
    static QString friendlyError(const QString &raw, bool *signedOut = nullptr);
    // `claude auth status --json` output: "signedIn", "signedOut" or "unknown".
    static QString parseAuthStatus(const QByteArray &json, QString *account = nullptr);
    // The first https link in `claude auth login` output (terminal escapes removed).
    static QString findSignInUrl(const QString &output);
    // The say command line for a reply: macOS's say gets a Portuguese voice
    // when the app is in Portuguese.
    static QStringList sayArguments(const QString &say, const QString &text, const QString &language);
    static QString tildePath(const QString &path);
    // A step Claude wasn't allowed to take on its own (the chat can't ask).
    static bool needsPermission(const QString &toolResult);
    // The program and arguments that resume a session in a terminal:
    // xdg-terminal-exec on Linux, Terminal.app (osascript) on a Mac.
    static QStringList terminalCommand(const QString &claude, const QString &sessionId, const QString &folder,
                                       bool mac, const QStringList &extra = {});
    // With the kit on a Mac, jarvis-term opens the terminal the rest of Jarvis
    // uses (Ghostty, iTerm or Terminal): these are its arguments.
    // `claude /login` in a terminal: Terminal.app (osascript) on a Mac,
    // xdg-terminal-exec on Linux.
    static QStringList loginTerminalCommand(const QString &claude, const QString &folder, bool mac);
    static QStringList kitTerminalArguments(const QString &claude, const QString &sessionId, const QString &folder);
    // The same for a Gemini chat: `agy --conversation <id>`.
    static QStringList agyTerminalCommand(const QString &agy, const QString &conversationId, const QString &folder,
                                          bool mac);
    // Any of the other tools, carried on in a terminal: `codex resume <id>`, `gemini --resume <id>`.
    static QStringList toolTerminalCommand(const QString &program, const QStringList &args, const QString &folder,
                                           bool mac);

signals:
    void conversationsChanged();
    void currentChanged();
    void settingsChanged();
    void progressChanged();
    void busyChanged();
    void attachmentsChanged();
    void queuedChanged();
    void modelChanged();
    void modelsChanged();
    void dictatingChanged();
    void setupChanged();
    // A reply finished (or failed); used by tests and to read aloud.
    void replyFinished(bool ok);
    void problem(const QString &message);
    // A chat that isn't on screen finished answering (the toast says so).
    void finishedElsewhere(const QString &id, const QString &title, bool ok);

private:
    void startRun(ChatSession *chat, const QString &prompt);
    void deliver(ChatSession *chat, const QString &text, const QStringList &files, const QString &model,
                 const QString &effort);
    void route(ChatSession *chat);
    void launch(ChatSession *chat);
    // The run is over: saved, and said to whoever is looking (or the sidebar).
    void conclude(ChatSession *chat, bool ok);
    void noteEngine(ChatSession *chat, const QString &engine);
    static QString &sessionOf(ChatSession *chat);
    QString keepAttachment(const QString &path);
    void handleEvent(ChatSession *chat, const ChatEvent &event);
    void finishRun(ChatSession *chat);
    void stopRun(ChatSession *chat);
    void save(ChatSession *chat);
    // Puts a chat on screen; the one it replaces is let go unless it is answering.
    void show(ChatSession *chat);
    void loadSettings();
    void saveSettings();
    void pollDictation();
    // Takes the chat's own model, or the last one picked for a new or older chat.
    void adoptModel();
    // What a message on this model runs on, when it isn't routed: "codex", "gemini", "agy" or "claude".
    QString directEngine(const QString &model) const;
    // A tool's thread in a chat (each engine resumes only what it wrote itself).
    static QString &threadOf(Conversation &c, const QString &engine);
    void loadAgyModels();
    const AgyFamily *agyFamily(const QString &model) const;
    bool usesAgy() const { return isAgyModel(m_model) && !m_paths.agy.isEmpty(); }
    virtual void openLocalFile(const QString &path);

    BackendPaths m_paths;
    ConversationStore m_store;
    // The sidebar's list, kept until it changes (see conversations()).
    void listChanged();
    mutable QVariantList m_list;
    mutable bool m_listKept = false;
    mutable QDateTime m_listFolderChanged;
    mutable int m_listBuilds = 0;
    FilePicker *m_picker = nullptr;
    ChatSession *m_cur = nullptr;               // the chat on screen, never null
    QHash<QString, ChatSession *> m_running;    // every chat that is answering, by id
    QSet<QString> m_unread;                     // finished while another chat was on screen
    QString m_searchQuery;
    QString m_workingFolder;
    bool m_readAloud = false;
    bool m_showPictures = false;
    QStringList m_progressPins;
    QString m_progressSort = QStringLiteral("attention");
    QString m_model;        // what the next message runs on
    QString m_effort;
    QString m_lastModel;    // the last choice, for new chats
    QString m_lastEffort;
    QStringList m_attachments;
    QList<AgyFamily> m_agyFamilies;
    bool m_agyListed = false;   // the families are this account's own (`agy models`, now or cached), not the built-in list
    QPointer<QProcess> m_agyModelsProcess;
    QTimer m_agyModelsRefresh;
    QVariantList m_kitModels;   // Auto and the local models, from jarvis-models

    void setAuthState(const QString &state, const QString &account = {});
    void runSignInCheck(bool quiet);
    QProcessEnvironment environment() const;

    QString m_authState = "unknown";
    QString m_account;
    QPointer<QProcess> m_statusProcess;
    QPointer<QProcess> m_loginProcess;
    QString m_loginOutput;
    QString m_signInUrl;
    QPointer<QProcess> m_installProcess;
    QString m_installLog;
    QString m_speechLanguage = "en";

    QProcess *m_sayProcess = nullptr;
    bool m_dictating = false;
    bool m_sawRecording = false;
    QTimer m_dictationPoll;
    QTimer m_signInPoll;            // after a terminal sign-in: pollSignIn (quiet) until signed in, a browser sign-in or 10 minutes
    QElapsedTimer m_signInClock;
    QElapsedTimer m_dictationClock;
};
