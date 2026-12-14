#include "entrymodel.h"

#include <algorithm>

EntryModel::EntryModel(QObject *parent) : QAbstractListModel(parent) {
    m_textNotice.setSingleShot(true);
    m_textNotice.setInterval(kTextNoticeMs);
    connect(&m_textNotice, &QTimer::timeout, this, &EntryModel::tellText);
}

void EntryModel::tellText() {
    m_textNotice.stop();
    const int row = m_textRow;
    m_textRow = -1;
    if (row >= 0 && row < m_entries.size())
        emit dataChanged(index(row), index(row), {TextRole});
}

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
    m_textNotice.stop();
    m_textRow = -1;
    beginResetModel();
    m_entries.clear();
    for (const auto &e : entries)
        m_entries.append(e.toObject());
    endResetModel();
    emit countChanged();
}

void EntryModel::append(const QJsonObject &entry) {
    tellText();   // what came before it is on screen first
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
        const qsizetype length = current.size() + text.size();
        last.insert("text", current + text);
        m_textRow = m_entries.size() - 1;
        // A view lays out the whole reply when it hears, so a very long one is told less
        // often: 25 times a second up to about 4,000 characters, twice a second from 50,000.
        if (!m_textNotice.isActive())
            m_textNotice.start(int(std::clamp<qsizetype>(length / 100, kTextNoticeMs, 500)));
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
    tellText();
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

QString EntryModel::turnText(int row) const {
    QStringList parts;
    for (int r = qMin(row, m_entries.size() - 1); r >= 0; --r) {
        const QString kind = m_entries.at(r).value("kind").toString();
        if (kind == "user")
            break;
        if (kind == "text")
            parts.prepend(m_entries.at(r).value("text").toString());
    }
    return parts.join("\n\n");
}

QString EntryModel::questionBefore(int row) const {
    for (int r = qMin(row, m_entries.size() - 1); r >= 0; --r)
        if (m_entries.at(r).value("kind").toString() == "user")
            return m_entries.at(r).value("text").toString();
    return {};
}

// ---- FoldedEntries ----

FoldedEntries::FoldedEntries(EntryModel *source, QObject *parent) : QAbstractListModel(parent), m_source(source) {
    connect(source, &QAbstractItemModel::modelAboutToBeReset, this, [this] { beginResetModel(); });
    connect(source, &QAbstractItemModel::modelReset, this, [this] {
        m_open.clear();
        findRuns();
        m_rows = visibleRows();
        endResetModel();
        emit countChanged();
    });
    connect(source, &QAbstractItemModel::rowsInserted, this, [this] { resync(); });
    connect(source, &QAbstractItemModel::rowsRemoved, this, [this] { resync(); });
    connect(source, &QAbstractItemModel::dataChanged, this,
            [this](const QModelIndex &from, const QModelIndex &to, const QList<int> &roles) {
        // Text streaming in and a step finishing change a row, never which rows show.
        for (int sourceRow = from.row(); sourceRow <= to.row(); ++sourceRow) {
            const int row = rowOf(sourceRow);
            if (row >= 0)
                emit dataChanged(index(row), index(row), roles);
        }
    });
    findRuns();
    m_rows = visibleRows();
}

int FoldedEntries::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_rows.size();
}

QHash<int, QByteArray> FoldedEntries::roleNames() const {
    QHash<int, QByteArray> names = m_source->roleNames();
    names.insert(SourceRowRole, "sourceRow");
    names.insert(RunLengthRole, "runLength");
    names.insert(RunHeaderRole, "runHeader");
    names.insert(RunFoldsRole, "runFolds");
    names.insert(RunOpenRole, "runOpen");
    names.insert(PrevKindRole, "prevKind");
    names.insert(NextKindRole, "nextKind");
    return names;
}

QVariant FoldedEntries::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const int sourceRow = m_rows.at(index.row());
    const Run run = m_runs.value(sourceRow);
    switch (role) {
    case SourceRowRole: return sourceRow;
    case RunLengthRole: return run.first < 0 ? 0 : run.length;
    case RunHeaderRole: return run.first == sourceRow;
    case RunFoldsRole: return folds(run);
    case RunOpenRole: return run.first >= 0 && m_open.contains(run.first);
    case PrevKindRole: return m_source->kindAt(sourceRow - 1);
    case NextKindRole: return m_source->kindAt(sourceRow + 1);
    }
    return m_source->data(m_source->index(sourceRow), role);
}

void FoldedEntries::findRuns() {
    const int count = m_source->count();
    m_runs.clear();
    m_runs.reserve(count);
    for (int row = 0; row < count; ++row) {
        Run run;
        if (m_source->kindAt(row) == "tool")
            run.first = row > 0 && m_runs.at(row - 1).first >= 0 ? m_runs.at(row - 1).first : row;
        m_runs.append(run);
    }
    for (int row = count - 1; row >= 0; --row) {
        Run &run = m_runs[row];
        if (run.first < 0)
            continue;
        run.length = row + 1 < count && m_runs.at(row + 1).first == run.first ? m_runs.at(row + 1).length
                                                                               : row - run.first + 1;
    }
}

bool FoldedEntries::folds(const Run &run) const {
    if (run.first < 0 || run.length < 2)
        return false;
    // the steps of the turn still under way stay open
    return !(m_live && run.first + run.length == m_source->count());
}

QList<int> FoldedEntries::visibleRows() const {
    QList<int> rows;
    const int count = m_source->count();
    rows.reserve(count);
    for (int row = 0; row < count; ++row) {
        const Run run = m_runs.at(row);
        if (run.first < 0 || row == run.first || !folds(run) || m_open.contains(run.first))
            rows.append(row);
    }
    return rows;
}

int FoldedEntries::rowOf(int sourceRow) const {
    const auto it = std::lower_bound(m_rows.constBegin(), m_rows.constEnd(), sourceRow);
    return it != m_rows.constEnd() && *it == sourceRow ? int(it - m_rows.constBegin()) : -1;
}

void FoldedEntries::resync() {
    findRuns();
    const QList<int> wanted = visibleRows();
    const int before = m_rows.size();
    // Both lists are in order. First the rows that go (from the end, so earlier rows keep
    // their place), then the ones that come.
    {
        int w = wanted.size() - 1;
        int row = m_rows.size() - 1;
        while (row >= 0) {
            while (w >= 0 && wanted.at(w) > m_rows.at(row))
                --w;
            if (w >= 0 && wanted.at(w) == m_rows.at(row)) {
                --row;
                continue;
            }
            int first = row;
            while (first > 0 && !std::binary_search(wanted.constBegin(), wanted.constEnd(), m_rows.at(first - 1)))
                --first;
            beginRemoveRows({}, first, row);
            m_rows.erase(m_rows.begin() + first, m_rows.begin() + row + 1);
            endRemoveRows();
            row = first - 1;
        }
    }
    for (int row = 0; row < wanted.size(); ++row) {
        if (row < m_rows.size() && m_rows.at(row) == wanted.at(row))
            continue;
        int last = row;
        while (last + 1 < wanted.size() && (row >= m_rows.size() || wanted.at(last + 1) < m_rows.at(row)))
            ++last;
        beginInsertRows({}, row, last);
        for (int i = row; i <= last; ++i)
            m_rows.insert(i, wanted.at(i));
        endInsertRows();
        row = last;
    }
    if (m_rows.size() != before)
        emit countChanged();
    // What a row says about its run and its neighbours may have changed with them.
    if (!m_rows.isEmpty())
        emit dataChanged(index(0), index(m_rows.size() - 1),
                         {RunLengthRole, RunHeaderRole, RunFoldsRole, RunOpenRole, PrevKindRole, NextKindRole,
                          EntryModel::StartsReplyRole});
}

void FoldedEntries::setLive(bool live) {
    if (live == m_live)
        return;
    m_live = live;
    resync();
}

bool FoldedEntries::runOpen(int sourceRow) const {
    const Run run = m_runs.value(sourceRow);
    return run.first >= 0 && m_open.contains(run.first);
}

void FoldedEntries::setRunOpen(int sourceRow, bool open) {
    const Run run = m_runs.value(sourceRow);
    if (run.first < 0)
        return;
    if (open == m_open.contains(run.first))
        return;
    if (open)
        m_open.insert(run.first);
    else
        m_open.remove(run.first);
    resync();
}
