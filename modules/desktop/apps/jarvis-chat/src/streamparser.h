#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QList>
#include <QSet>
#include <QString>

// One thing the chat window shows, read from Claude Code's stream-json output.
struct ChatEvent {
    enum Kind {
        Session,     // text is the session id (from the init event)
        TextStart,   // a new block of reply text begins
        TextDelta,   // text is more reply text, as it streams in
        Text,        // text is a whole block of reply text that did not stream
        ToolStart,   // id, name and input of a tool call
        ToolResult,  // id of the call, text is its output, failed if it errored
        Result,      // the turn is over: text is the reply (or the error), failed if it errored
    };
    Kind kind = Result;
    QString id;
    QString name;
    QString text;
    QJsonObject input;
    bool failed = false;

    static ChatEvent make(Kind kind, const QString &text = {}, const QString &id = {}, const QString &name = {}) {
        ChatEvent event;
        event.kind = kind;
        event.text = text;
        event.id = id;
        event.name = name;
        return event;
    }
};

// Turns `claude -p --output-format stream-json --verbose
// --include-partial-messages` output into ChatEvents. Lines can arrive split
// across reads, so feed() buffers until each newline.
class StreamParser {
public:
    // Claude Code's stream-json, or the Antigravity CLI's (`agy -p
    // --output-format stream-json`), which has its own event shapes; codex's
    // (`codex exec --json`) and the Gemini command line's (`gemini
    // --output-format stream-json`) have theirs.
    enum Format { Claude, Agy, Codex, Gemini };
    explicit StreamParser(Format format = Claude) : m_format(format) {}

    QList<ChatEvent> feed(const QByteArray &chunk);
    // Parses whatever is left once the process has exited.
    QList<ChatEvent> finish();
    QList<ChatEvent> parseLine(const QByteArray &line);

    QString sessionId() const { return m_sessionId; }
    bool sawResult() const { return m_sawResult; }

private:
    QList<ChatEvent> parseAgy(const QJsonObject &event);
    QList<ChatEvent> parseCodex(const QJsonObject &event);
    QList<ChatEvent> parseGemini(const QJsonObject &event);

    Format m_format = Claude;
    int m_agyTextStep = -1;  // the agy step whose reply text is streaming
    QByteArray m_buffer;
    QString m_sessionId;
    QString m_streamingMessage;
    // Messages whose text already arrived as deltas, so the full copy that
    // follows in the "assistant" event isn't shown twice.
    QSet<QString> m_streamedMessages;
    QSet<QString> m_agyTools;  // agy tool calls already shown as started
    QSet<QString> m_startedTools;  // codex's and Gemini's calls already shown as started
    QString m_reply;           // codex's last message, Gemini's streamed text: the turn's reply
    QString m_lastError;       // what an error event said, for a turn that fails without words
    bool m_inText = false;     // Gemini: reply text is streaming (a tool call ends the block)
    bool m_sawResult = false;
};

// Plain words for a tool call, for people who don't know what "Bash" is:
// "Reading notes.md", "Running a command: List the files", "Searching the web…".
// Paths inside the working folder are shown relative to it. *object, when
// given, gets the part of the label that names what the step worked on
// (empty for a label without one), for showing it in Medium in any language.
QString describeTool(const QString &name, const QJsonObject &input, const QString &workingFolder,
                     QString *object = nullptr);
// The call's inputs as "key: value" lines for the expanded view, never JSON.
QString describeToolInput(const QString &name, const QJsonObject &input);
