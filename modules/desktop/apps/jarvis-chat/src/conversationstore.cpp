#include "conversationstore.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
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
    if (!lastEngine.isEmpty())
        object.insert("lastEngine", lastEngine);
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
    c.lastEngine = object.value("lastEngine").toString();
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
    return true;
}

bool ConversationStore::remove(const QString &id) const {
    return validId(id) && QFile::remove(pathFor(id));
}

QList<Conversation> ConversationStore::search(const QString &query) const {
    const QStringList terms = query.simplified().split(' ', Qt::SkipEmptyParts);
    const QList<Conversation> all = list();
    if (terms.isEmpty())
        return all;
    QList<Conversation> found;
    for (const auto &c : all) {
        QString haystack = c.title;
        for (const auto &entry : c.entries)
            haystack += "\n" + entry.toObject().value("text").toString();
        const bool matches = std::all_of(terms.begin(), terms.end(), [&](const QString &term) {
            return haystack.contains(term, Qt::CaseInsensitive);
        });
        if (matches)
            found.append(c);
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
