#pragma once

#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QList>
#include <QString>

// A chat as it is kept on disk: one JSON file per conversation in
// ~/.local/share/jarvis-chat/conversations/<id>.json.
struct Conversation {
    QString id;
    QString title;
    QString sessionId;   // Claude Code's session, resumed for every later message
    QString folder;      // where Claude ran; a session only resumes from there
    qint64 created = 0;  // milliseconds since the epoch
    qint64 updated = 0;
    QJsonArray entries;  // what the window shows, see EntryModel
    // The model and effort picked for this chat ("" = the CLI's own default).
    // hasModel is false for chats from before the switcher, which then take
    // the last choice.
    QString model;
    QString effort;
    bool hasModel = false;
    QString agySessionId;  // Antigravity's conversation, when the chat used Gemini
    // Claude Code's session on a model that runs on this computer. Kept apart
    // from sessionId: each engine only resumes what it wrote itself.
    QString localSessionId;
    QString codexSessionId;   // codex's thread, when the chat used ChatGPT
    QString geminiSessionId;  // the Gemini command line's session
    QString lastEngine;    // "claude", "agy", "local", "codex" or "gemini": what answered the last message
    QString lastPick;      // the model Auto last chose here, so the chat only says so when it changes
    // A chat about one of the kit's agents (opened from the Agents tab in
    // place of a terminal): which one, and its name for the title.
    QString agentKey;
    QString agentName;
    QString agentSession;  // the agent's session the chat started from (Claude may renumber it)

    QJsonObject toJson() const;
    static Conversation fromJson(const QJsonObject &object);
};

class ConversationStore {
public:
    explicit ConversationStore(const QString &directory);

    QString directory() const { return m_directory; }
    // Newest first.
    QList<Conversation> list() const;
    // The same without the messages (entries stays empty), for the sidebar: a
    // file is only read again when it has changed on disk.
    QList<Conversation> summaries() const;
    Conversation load(const QString &id) const;
    bool save(const Conversation &conversation, QString *error = nullptr) const;
    bool remove(const QString &id) const;
    // Conversations whose title or text contains every word of the query, newest first,
    // without their messages (as summaries() gives them).
    QList<Conversation> search(const QString &query) const;

    static QString newId();
    // The first line of the first message, cut to a sidebar-friendly length.
    static QString titleFrom(const QString &text);

private:
    QString pathFor(const QString &id) const;
    QString m_directory;
    struct Summary {
        qint64 modified = 0;
        qint64 size = 0;
        Conversation conversation;
        QString words;   // the title and what was said: what a search looks through
    };
    QList<Summary> refreshed() const;
    mutable QHash<QString, Summary> m_summaries;  // by file name
};
