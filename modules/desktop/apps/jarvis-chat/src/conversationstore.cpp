#include "conversationstore.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUuid>
#include <algorithm>

QJsonObject Conversation::toJson() const {
    QJsonObject object{
        {"id", id},           {"title", title},     {"sessionId", sessionId}, {"folder", folder},
        {"created", created}, {"updated", updated}, {"entries", entries},
    };
    if (hasModel) {
        object.insert("model", model);
        object.insert("effort", effort);
    }
    if (!agySessionId.isEmpty())
        object.insert("agySessionId", agySessionId);
    if (!localSessionId.isEmpty())
        object.insert("localSessionId", localSessionId);
    if (!codexSessionId.isEmpty())
        object.insert("codexSessionId", codexSessionId);
    if (!geminiSessionId.isEmpty())
        object.insert("geminiSessionId", geminiSessionId);
    if (!lastEngine.isEmpty())
        object.insert("lastEngine", lastEngine);
    if (!lastPick.isEmpty())
        object.insert("lastPick", lastPick);
    if (!agentKey.isEmpty()) {
        object.insert("agentKey", agentKey);
        object.insert("agentName", agentName);
        if (!agentSession.isEmpty())
            object.insert("agentSession", agentSession);
    }
    return object;
}

Conversation Conversation::fromJson(const QJsonObject &object) {
    Conversation c;
    c.id = object.value("id").toString();
    c.title = object.value("title").toString();
    c.sessionId = object.value("sessionId").toString();
    c.folder = object.value("folder").toString();
    c.created = object.value("created").toInteger();
    c.updated = object.value("updated").toInteger();
    c.entries = object.value("entries").toArray();
    c.hasModel = object.contains("model");
    c.model = object.value("model").toString();
    c.effort = object.value("effort").toString();
    c.agySessionId = object.value("agySessionId").toString();
    c.localSessionId = object.value("localSessionId").toString();
    c.codexSessionId = object.value("codexSessionId").toString();
    c.geminiSessionId = object.value("geminiSessionId").toString();
    c.lastEngine = object.value("lastEngine").toString();
    c.lastPick = object.value("lastPick").toString();
    c.agentKey = object.value("agentKey").toString();
    c.agentName = object.value("agentName").toString();
    c.agentSession = object.value("agentSession").toString();
    return c;
}

ConversationStore::ConversationStore(const QString &directory) : m_directory(directory) {}

QString ConversationStore::pathFor(const QString &id) const {
    return m_directory + "/" + id + ".json";
}

// Ids become file names, so only accept the ones newId() makes.
static bool validId(const QString &id) {
    static const QRegularExpression valid("^[A-Za-z0-9-]{1,64}$");
    return valid.match(id).hasMatch();
}

// The words a search looks through: the title and what was said (not the steps' output).
static QString wordsOf(const Conversation &c) {
    QString words = c.title;
    for (const auto &entry : c.entries) {
        words += QLatin1Char('\n');
        words += entry.toObject().value("text").toString();
    }
    return words;
}

QList<Conversation> ConversationStore::list() const {
    QList<Conversation> conversations;
    const QDir dir(m_directory);
    for (const auto &name : dir.entryList({"*.json"}, QDir::Files)) {
        QFile file(dir.filePath(name));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const Conversation c = Conversation::fromJson(QJsonDocument::fromJson(file.readAll()).object());
        if (!c.id.isEmpty())
            conversations.append(c);
    }
    std::sort(conversations.begin(), conversations.end(),
              [](const Conversation &a, const Conversation &b) { return a.updated > b.updated; });
    return conversations;
}

// Reads what has changed in the folder since the last look (a file is read again only when
// its time or size has), and gives the summaries newest first.
QList<ConversationStore::Summary> ConversationStore::refreshed() const {
    QList<Summary> all;
    QHash<QString, Summary> kept;
    const QDir dir(m_directory);
    for (const QFileInfo &info : dir.entryInfoList({"*.json"}, QDir::Files)) {
        const qint64 modified = info.lastModified().toMSecsSinceEpoch();
        Summary summary = m_summaries.value(info.fileName());
        if (summary.conversation.id.isEmpty() || summary.modified != modified || summary.size != info.size()) {
            QFile file(info.filePath());
            if (!file.open(QIODevice::ReadOnly))
                continue;
            summary.conversation = Conversation::fromJson(QJsonDocument::fromJson(file.readAll()).object());
            summary.words = wordsOf(summary.conversation);
            summary.conversation.entries = {};
            summary.modified = modified;
            summary.size = info.size();
        }
        if (summary.conversation.id.isEmpty())
            continue;
        kept.insert(info.fileName(), summary);
        all.append(summary);
    }
    m_summaries = kept;
    std::sort(all.begin(), all.end(),
              [](const Summary &a, const Summary &b) { return a.conversation.updated > b.conversation.updated; });
    return all;
}

QList<Conversation> ConversationStore::summaries() const {
    QList<Conversation> conversations;
    for (const Summary &summary : refreshed())
        conversations.append(summary.conversation);
    return conversations;
}

Conversation ConversationStore::load(const QString &id) const {
    if (!validId(id))
        return {};
    QFile file(pathFor(id));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return Conversation::fromJson(QJsonDocument::fromJson(file.readAll()).object());
}

bool ConversationStore::save(const Conversation &conversation, QString *error) const {
    if (!validId(conversation.id)) {
        if (error)
            *error = QStringLiteral("invalid conversation id");
        return false;
    }
    if (!QDir().mkpath(m_directory)) {
        if (error)
            *error = QStringLiteral("cannot create %1").arg(m_directory);
        return false;
    }
    // QSaveFile writes beside the target and renames over it, so a crash
    // mid-write never leaves half a conversation behind.
    QSaveFile file(pathFor(conversation.id));
    if (!file.open(QIODevice::WriteOnly)
        || file.write(QJsonDocument(conversation.toJson()).toJson(QJsonDocument::Indented)) < 0
        || !file.commit()) {
        if (error)
            *error = file.errorString();
        return false;
    }
    // The sidebar's summary of it comes from what was just written: the file (the whole
    // chat, every time) isn't read back and parsed to learn its title.
    const QFileInfo info(pathFor(conversation.id));
    Summary summary;
    summary.modified = info.lastModified().toMSecsSinceEpoch();
    summary.size = info.size();
    summary.words = wordsOf(conversation);
    Conversation bare = conversation;
    bare.entries = {};
    summary.conversation = Conversation::fromJson(bare.toJson());   // as a later read would give it
    m_summaries.insert(info.fileName(), summary);
    return true;
}

bool ConversationStore::remove(const QString &id) const {
    return validId(id) && QFile::remove(pathFor(id));
}

// Looks through the words kept with each summary, so typing in the search field reads no
// chat file that hasn't changed (it used to read and parse every one, for every letter).
QList<Conversation> ConversationStore::search(const QString &query) const {
    const QStringList terms = query.simplified().split(' ', Qt::SkipEmptyParts);
    QList<Conversation> found;
    for (const Summary &summary : refreshed()) {
        const bool matches = std::all_of(terms.begin(), terms.end(), [&](const QString &term) {
            return summary.words.contains(term, Qt::CaseInsensitive);
        });
        if (matches)
            found.append(summary.conversation);
    }
    return found;
}

QString ConversationStore::newId() {
    return QDateTime::currentDateTimeUtc().toString("yyyyMMdd-HHmmss") + "-"
           + QUuid::createUuid().toString(QUuid::Id128).left(8);
}

QString ConversationStore::titleFrom(const QString &text) {
    QString title;
    for (const auto &line : text.split('\n')) {
        if (!line.trimmed().isEmpty()) {
            title = line.simplified();
            break;
        }
    }
    if (title.size() > 60) {
        title = title.left(60);
        const int space = title.lastIndexOf(' ');
        if (space > 30)
            title = title.left(space);
        title += "…";
    }
    return title;
}
