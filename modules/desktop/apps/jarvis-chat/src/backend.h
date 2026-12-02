#pragma once

#include <QElapsedTimer>
#include <QFileInfo>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariantList>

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
    QString defaultFolder;  // the working folder until one is picked
    QString kitConfig;      // ~/.config/jarvis/kit.env, there when the Jarvis kit is installed

    static BackendPaths defaults();
    // A program on PATH or in the places a desktop launch leaves off PATH
    // (mise's wrappers, ~/.local/bin, Claude's own installer, Homebrew).
    static QString findProgram(const QString &name);
    // An app opened from the Finder gets a bare PATH (/usr/bin:/bin:...), so
    // claude, node and the tools Claude runs aren't found. Asks the login
    // shell for the person's PATH once and adopts it. macOS only.
    static void adoptLoginShellPath();
};

// The app's one job: send a message to Jarvis (Claude Code) and show the
// reply as it streams in. Runs `claude -p` once per message and resumes the
// conversation's session after the first.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(EntryModel *entries READ entries CONSTANT)
    Q_PROPERTY(QVariantList conversations READ conversations NOTIFY conversationsChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY conversationsChanged)
    Q_PROPERTY(QString currentId READ currentId NOTIFY currentChanged)
    Q_PROPERTY(QString currentTitle READ currentTitle NOTIFY currentChanged)
    Q_PROPERTY(QString currentFolder READ currentFolder NOTIFY currentChanged)
    Q_PROPERTY(QString displayFolder READ displayFolder NOTIFY currentChanged)
    Q_PROPERTY(QString workingFolder READ workingFolder NOTIFY settingsChanged)
    Q_PROPERTY(bool readAloud READ readAloud WRITE setReadAloud NOTIFY settingsChanged)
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
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QStringList attachments READ attachments NOTIFY attachmentsChanged)
    // The model switcher: [{id, label, engine}], "" being the CLI's own default.
    Q_PROPERTY(QVariantList models READ models CONSTANT)
    Q_PROPERTY(QStringList efforts READ efforts CONSTANT)
    // This chat's choice (a new chat starts with the last one picked).
    Q_PROPERTY(QString model READ model WRITE setModel NOTIFY modelChanged)
    Q_PROPERTY(QString effort READ effort WRITE setEffort NOTIFY modelChanged)
    Q_PROPERTY(QString modelLabel READ modelLabel NOTIFY modelChanged)

public:
    explicit Backend(const BackendPaths &paths = BackendPaths::defaults(), FilePicker *picker = nullptr,
                     QObject *parent = nullptr);
    ~Backend() override;

    EntryModel *entries() { return &m_entries; }
    QVariantList conversations() const;
    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &query);
    QString currentId() const { return m_current.id; }
    QString currentTitle() const { return m_current.title; }
    QString currentFolder() const;
    QString displayFolder() const;
    QString workingFolder() const { return m_workingFolder; }
    bool readAloud() const { return m_readAloud; }
    void setReadAloud(bool on);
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
    bool busy() const { return m_process != nullptr; }
    QStringList attachments() const { return m_attachments; }
    const Conversation &current() const { return m_current; }
    QVariantList models() const { return modelChoices(!m_paths.agy.isEmpty()); }
    QStringList efforts() const { return {"", "low", "medium", "high", "xhigh", "max"}; }
    QString model() const { return m_model; }
    void setModel(const QString &model);
    QString effort() const { return m_effort; }
    void setEffort(const QString &effort);
    QString modelLabel() const;

    Q_INVOKABLE void newChat();
    Q_INVOKABLE void openConversation(const QString &id);
    Q_INVOKABLE void deleteConversation(const QString &id);
    Q_INVOKABLE bool send(const QString &text);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void pickFolder();
    Q_INVOKABLE void setWorkingFolder(const QString &folder);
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
    // A reply's Markdown as rich text with room between paragraphs and links
    // and inline code in the theme's colors (Text.MarkdownText has neither).
    Q_INVOKABLE QString markdownHtml(const QString &markdown, const QString &linkColor,
                                     const QString &codeBackground) const;

    // Pieces of a reply: prose (Markdown) and fenced code blocks, so code
    // can have its own box and copy button. [{code: bool, text, language}]
    static QVariantList splitMarkdown(const QString &markdown);
    // A reply as plain sentences for reading aloud.
    static QString speakable(const QString &markdown);
    static QStringList claudeArguments(const QString &sessionId, const QString &model = {},
                                       const QString &effort = {});
    // Claude's models, plus Gemini 4 Neon through the Antigravity CLI when it's there.
    static QVariantList modelChoices(bool withGemini);
    static bool isAgyModel(const QString &model) { return model.startsWith("gemini"); }
    // `agy -p` for a Gemini chat. Gemini's effort is part of the model name
    // (gemini-4-neon-high); max maps to xhigh, its top level.
    static QStringList agyArguments(const QString &conversationId, const QString &effort, const QString &prompt);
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

signals:
    void conversationsChanged();
    void currentChanged();
    void settingsChanged();
    void busyChanged();
    void attachmentsChanged();
    void modelChanged();
    void dictatingChanged();
    void setupChanged();
    // A reply finished (or failed); used by tests and to read aloud.
    void replyFinished(bool ok);
    void problem(const QString &message);

private:
    void startRun(const QString &prompt);
    void handleEvent(const ChatEvent &event);
    void finishRun();
    void save();
    void loadSettings();
    void saveSettings();
    void pollDictation();
    // Takes the chat's own model, or the last one picked for a new or older chat.
    void adoptModel();
    bool usesAgy() const { return isAgyModel(m_model) && !m_paths.agy.isEmpty(); }

    BackendPaths m_paths;
    ConversationStore m_store;
    FilePicker *m_picker = nullptr;
    EntryModel m_entries;
    Conversation m_current;
    QString m_searchQuery;
    QString m_workingFolder;
    bool m_readAloud = false;
    QString m_model;        // what the next message runs on
    QString m_effort;
    QString m_lastModel;    // the last choice, for new chats
    QString m_lastEffort;
    bool m_runAgy = false;  // the running message went to agy
    QStringList m_attachments;

    QPointer<QProcess> m_process;
    StreamParser m_parser;
    QByteArray m_stderr;
    QString m_runPrompt;
    bool m_stopped = false;
    bool m_retried = false;
    bool m_retryFresh = false;
    bool m_failed = false;
    bool m_needsPermission = false;
    QString m_resultText;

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
