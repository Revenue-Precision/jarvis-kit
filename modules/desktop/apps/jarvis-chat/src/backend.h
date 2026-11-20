#pragma once

#include <QElapsedTimer>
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
    QString say;            // ~/.local/bin/say, empty when there is none
    QString superwhisper;   // empty when Superwhisper isn't installed
    QString defaultFolder;  // the working folder until one is picked

    static BackendPaths defaults();
    // A program on PATH or in the places a desktop launch leaves off PATH
    // (mise's wrappers, ~/.local/bin, Claude's own installer).
    static QString findProgram(const QString &name);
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
    Q_PROPERTY(bool claudeFound READ claudeFound CONSTANT)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QStringList attachments READ attachments NOTIFY attachmentsChanged)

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
    bool busy() const { return m_process != nullptr; }
    QStringList attachments() const { return m_attachments; }
    const Conversation &current() const { return m_current; }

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
    static QStringList claudeArguments(const QString &sessionId);
    static QProcessEnvironment claudeEnvironment(const QProcessEnvironment &base);
    // The prompt Claude gets: the message plus the paths of attached files.
    static QString promptFor(const QString &text, const QStringList &attachments);

signals:
    void conversationsChanged();
    void currentChanged();
    void settingsChanged();
    void busyChanged();
    void attachmentsChanged();
    void dictatingChanged();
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
    void speak(const QString &text);
    void pollDictation();

    BackendPaths m_paths;
    ConversationStore m_store;
    FilePicker *m_picker = nullptr;
    EntryModel m_entries;
    Conversation m_current;
    QString m_searchQuery;
    QString m_workingFolder;
    bool m_readAloud = false;
    QStringList m_attachments;

    QPointer<QProcess> m_process;
    StreamParser m_parser;
    QByteArray m_stderr;
    QString m_runPrompt;
    bool m_stopped = false;
    bool m_retried = false;
    bool m_retryFresh = false;
    bool m_failed = false;
    QString m_resultText;

    QProcess *m_sayProcess = nullptr;
    bool m_dictating = false;
    bool m_sawRecording = false;
    QTimer m_dictationPoll;
    QElapsedTimer m_dictationClock;
};
