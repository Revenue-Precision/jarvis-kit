#pragma once

#include <QAbstractListModel>
#include <QJsonArray>
#include <QJsonObject>

// The lines of the open conversation, in order. Each entry is a JSON object
// with a "kind": "user" (what the person sent, with any "attachments"),
// "text" (Jarvis's reply, Markdown), "tool" (a step Jarvis took: "label",
// "detail", "result", "running", "failed", plus "name", the tool's own name,
// and "object", the part of the label naming what it worked on), "error",
// or "notice". The same
// objects are what ConversationStore writes to disk.
class EntryModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    enum Role { KindRole = Qt::UserRole + 1, TextRole, LabelRole, DetailRole, ResultRole,
                RunningRole, FailedRole, AttachmentsRole, StartsReplyRole, ToolNameRole, StepObjectRole };

    using QAbstractListModel::QAbstractListModel;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_entries.size(); }
    QJsonArray toJson() const;
    void reset(const QJsonArray &entries);
    void append(const QJsonObject &entry);
    QJsonObject at(int row) const { return m_entries.value(row); }

    // Streaming text goes onto the reply text at the end, or starts a new one.
    void appendText(const QString &text, bool newBlock);
    // The row of the tool call with this id, or -1.
    int findTool(const QString &id) const;
    void update(int row, const QJsonObject &changes);
    // Marks every step still spinning as finished (used when a run stops).
    void settleRunning();
    // All reply text since the last thing the person sent.
    QString lastReply() const;

signals:
    void countChanged();

private:
    QList<QJsonObject> m_entries;
};
