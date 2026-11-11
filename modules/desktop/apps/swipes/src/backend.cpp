#include "backend.h"

#include <QFileInfo>
#include <QStandardPaths>

Backend::Backend(const Gestures::Paths &paths, QObject *parent)
    : QObject(parent), m_paths(paths), m_gestures(Gestures::read(paths.settings)) {
    // `swipes set` and `swipes preset` change the same file, and the require
    // line may be added by hand; follow both so the window never shows stale
    // settings or an outdated "turn on" banner.
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(80);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_debounce.start(); });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_debounce.start(); });
    connect(&m_debounce, &QTimer::timeout, this, &Backend::reloadFromDisk);
    watch();
}

QVariantMap Backend::gestures() const {
    QVariantMap map;
    for (auto it = m_gestures.begin(); it != m_gestures.end(); ++it)
        map.insert(it.key(), it.value());
    return map;
}

bool Backend::hasSwitcher() const { return !QStandardPaths::findExecutable("switcher").isEmpty(); }

void Backend::setAction(const QString &slot, const QString &action) {
    if (!Gestures::actionsFor(slot).contains(action) || m_gestures.value(slot) == action)
        return;
    Gestures::Map next = m_gestures;
    next[slot] = action;
    change(next);
}

void Backend::cycle(const QString &slot, int step) {
    const QStringList actions = Gestures::actionsFor(slot);
    const int index = actions.indexOf(m_gestures.value(slot));
    setAction(slot, actions.at(((index + step) % actions.size() + actions.size()) % actions.size()));
}

void Backend::usePreset(const QString &name) {
    if (Gestures::presetNames().contains(name) && Gestures::preset(name) != m_gestures)
        change(Gestures::preset(name));
}

void Backend::enable() {
    if (Gestures::enable(m_paths, m_gestures, &m_problem))
        m_problem.clear();
    watch();
    emit changed();
}

void Backend::undo() {
    if (m_undo.isEmpty())
        return;
    m_redo << m_gestures;
    m_gestures = m_undo.takeLast();
    apply();
}

void Backend::redo() {
    if (m_redo.isEmpty())
        return;
    m_undo << m_gestures;
    m_gestures = m_redo.takeLast();
    apply();
}

void Backend::change(const Gestures::Map &gestures) {
    m_undo << m_gestures;
    m_redo.clear();
    m_gestures = gestures;
    apply();
}

void Backend::apply() {
    if (Gestures::apply(m_paths, m_gestures, &m_problem))
        m_problem.clear();
    watch();
    emit changed();
}

void Backend::watch() {
    const auto paths = m_watcher.files() + m_watcher.directories();
    if (!paths.isEmpty())
        m_watcher.removePaths(paths);
    // Saving renames a new file over the old one, which ends a file watch, so
    // watch the directories as well and re-arm after every change.
    for (const auto &path : {m_paths.settings, m_paths.hyprland}) {
        const QString directory = QFileInfo(path).absolutePath();
        if (QFileInfo::exists(directory))
            m_watcher.addPath(directory);
        if (QFileInfo::exists(path))
            m_watcher.addPath(path);
    }
}

void Backend::reloadFromDisk() {
    watch();
    const Gestures::Map onDisk = Gestures::read(m_paths.settings);
    // Our own saves land here too; only a change made elsewhere is news.
    if (onDisk != m_gestures && QFileInfo::exists(m_paths.settings))
        m_gestures = onDisk;
    emit changed();
}
