#pragma once

#include <QAbstractListModel>
#include <QJsonArray>
#include <QJsonObject>
#include <QSet>
#include <QTimer>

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

    explicit EntryModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_entries.size(); }
    QJsonArray toJson() const;
    void reset(const QJsonArray &entries);
    void append(const QJsonObject &entry);
    QJsonObject at(int row) const { return m_entries.value(row); }

    // Streaming text goes onto the reply text at the end, or starts a new one. The text is
    // in the entry at once; the views hear of it at most every kTextNoticeMs (a reply comes
    // in hundreds of small pieces, and a view lays the reply out again each time it hears).
    void appendText(const QString &text, bool newBlock);
    static constexpr int kTextNoticeMs = 40;
    // The row of the tool call with this id, or -1.
    int findTool(const QString &id) const;
    void update(int row, const QJsonObject &changes);
    // Marks every step still spinning as finished (used when a run stops).
    void settleRunning();
    // All reply text since the last thing the person sent.
    QString lastReply() const;
    // A row's kind ("" outside the list): what the folded view asks about neighbours.
    QString kindAt(int row) const { return m_entries.value(row).value("kind").toString(); }
    // The reply text of the turn this row belongs to (Copy under a reply).
    Q_INVOKABLE QString turnText(int row) const;
    // What the person asked before this row (Ask Again).
    Q_INVOKABLE QString questionBefore(int row) const;

signals:
    void countChanged();

private:
    // Tells the views of the reply text that has come in since they last heard.
    void tellText();
    QList<QJsonObject> m_entries;
    QTimer m_textNotice;
    int m_textRow = -1;   // the row whose text the views haven't heard of yet
};

// The conversation as the Mac chat lists it: a finished run of two or more tool
// steps shows as its first row alone ("N steps") until the person opens it. The
// rows of a closed run are left out of this model rather than drawn with no
// height: a list view makes a delegate for every row that takes no room, so a
// long run (an agent's hundred steps) made hundreds of them at once and each
// walked the whole run to learn where it stood, which locked the window when a
// turn was stopped and every time that chat was opened again.
// The run still under way (the last one, while a turn is running) stays open,
// one step per line.
class FoldedEntries : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    // After EntryModel's roles, which this model passes through.
    enum Role { SourceRowRole = Qt::UserRole + 100, RunLengthRole, RunHeaderRole, RunFoldsRole, RunOpenRole,
                PrevKindRole, NextKindRole };

    explicit FoldedEntries(EntryModel *source, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    int count() const { return m_rows.size(); }

    // A turn is under way: its last run of steps doesn't fold yet.
    void setLive(bool live);
    bool live() const { return m_live; }
    // Opens or closes a folded run, named by its first row in the entries.
    Q_INVOKABLE void setRunOpen(int sourceRow, bool open);
    Q_INVOKABLE bool runOpen(int sourceRow) const;
    // Where an entry is in this list, or -1 while its run is folded shut.
    Q_INVOKABLE int rowOf(int sourceRow) const;
    Q_INVOKABLE int sourceRow(int row) const { return m_rows.value(row, -1); }

signals:
    void countChanged();

private:
    struct Run { int first = -1; int length = 0; };
    void findRuns();
    QList<int> visibleRows() const;
    bool folds(const Run &run) const;
    void resync();

    EntryModel *m_source;
    QList<int> m_rows;       // the entries shown, by their row in the source
    QList<Run> m_runs;       // per entry: the run of steps it is in (first < 0 for anything else)
    QSet<int> m_open;        // opened runs, by first row
    bool m_live = false;
};
