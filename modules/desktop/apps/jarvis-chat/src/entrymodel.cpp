#include "entrymodel.h"

int EntryModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_entries.size();
}

QVariant EntryModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_entries.size())
        return {};
    const QJsonObject &e = m_entries.at(index.row());
    switch (role) {
    case KindRole: return e.value("kind").toString();
    case TextRole: return e.value("text").toString();
    case LabelRole: return e.value("label").toString();
    case DetailRole: return e.value("detail").toString();
    case ResultRole: return e.value("result").toString();
    case RunningRole: return e.value("running").toBool();
    case FailedRole: return e.value("failed").toBool();
    case AttachmentsRole: return e.value("attachments").toArray().toVariantList();
    case ToolNameRole: return e.value("name").toString();
    // undefined in QML for a step saved before steps had it
    case StepObjectRole: return e.contains("object") ? QVariant(e.value("object").toString()) : QVariant();
    case StartsReplyRole: {
        // Jarvis's name goes above the first line of each reply.
        const QString kind = e.value("kind").toString();
        if (kind != "text" && kind != "tool")
            return false;
        const int row = index.row();
        return row == 0 || m_entries.at(row - 1).value("kind").toString() == "user";
    }
    }
    return {};
}

QHash<int, QByteArray> EntryModel::roleNames() const {
    return {{KindRole, "kind"},       {TextRole, "text"},         {LabelRole, "label"},
            {DetailRole, "detail"},   {ResultRole, "result"},     {RunningRole, "running"},
            {FailedRole, "failed"},   {AttachmentsRole, "attachments"}, {StartsReplyRole, "startsReply"},
            {ToolNameRole, "toolName"}, {StepObjectRole, "stepObject"}};
}

QJsonArray EntryModel::toJson() const {
    QJsonArray array;
    for (const auto &e : m_entries)
        array.append(e);
    return array;
}

void EntryModel::reset(const QJsonArray &entries) {
    beginResetModel();
    m_entries.clear();
    for (const auto &e : entries)
        m_entries.append(e.toObject());
    endResetModel();
    emit countChanged();
}

void EntryModel::append(const QJsonObject &entry) {
    beginInsertRows({}, m_entries.size(), m_entries.size());
    m_entries.append(entry);
    endInsertRows();
    emit countChanged();
}

void EntryModel::appendText(const QString &text, bool newBlock) {
    if (!m_entries.isEmpty() && m_entries.last().value("kind").toString() == "text") {
        QJsonObject &last = m_entries.last();
        QString current = last.value("text").toString();
        if (newBlock && !current.isEmpty() && !current.endsWith("\n\n"))
            current += "\n\n";
        last.insert("text", current + text);
        const QModelIndex index = this->index(m_entries.size() - 1);
        emit dataChanged(index, index, {TextRole});
        return;
    }
    if (text.isEmpty() && newBlock)
        return;  // wait for the first words before adding an empty line
    append({{"kind", "text"}, {"text", text}});
}

int EntryModel::findTool(const QString &id) const {
    for (int row = m_entries.size() - 1; row >= 0; --row)
        if (m_entries.at(row).value("toolId").toString() == id)
            return row;
    return -1;
}

void EntryModel::update(int row, const QJsonObject &changes) {
    if (row < 0 || row >= m_entries.size())
        return;
    for (auto it = changes.begin(); it != changes.end(); ++it)
        m_entries[row].insert(it.key(), it.value());
    emit dataChanged(index(row), index(row));
}

void EntryModel::settleRunning() {
    for (int row = 0; row < m_entries.size(); ++row)
        if (m_entries.at(row).value("running").toBool())
            update(row, {{"running", false}});
}

QString EntryModel::lastReply() const {
    QStringList parts;
    for (int row = m_entries.size() - 1; row >= 0; --row) {
        const QString kind = m_entries.at(row).value("kind").toString();
        if (kind == "user")
            break;
        if (kind == "text")
            parts.prepend(m_entries.at(row).value("text").toString());
    }
    return parts.join("\n\n");
}
