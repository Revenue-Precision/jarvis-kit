#pragma once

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
    QString lastEngine;    // "claude" or "agy": what answered the last message

    QJsonObject toJson() const;
    static Conversation fromJson(const QJsonObject &object);
};

class ConversationStore {
public:
    explicit ConversationStore(const QString &directory);

    QString directory() const { return m_directory; }
    // Newest first.
    QList<Conversation> list() const;
    Conversation load(const QString &id) const;
    bool save(const Conversation &conversation, QString *error = nullptr) const;
    bool remove(const QString &id) const;
    // Conversations whose title or text contains every word of the query.
    QList<Conversation> search(const QString &query) const;

    static QString newId();
    // The first line of the first message, cut to a sidebar-friendly length.
    static QString titleFrom(const QString &text);

private:
    QString pathFor(const QString &id) const;
    QString m_directory;
};
