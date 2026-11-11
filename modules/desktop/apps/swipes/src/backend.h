#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantMap>

#include "gestures.h"

// The gesture settings as the window sees them. Every change is applied to
// Hyprland at once, like a settings panel, with undo and redo over it.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap gestures READ gestures NOTIFY changed)
    Q_PROPERTY(QString preset READ preset NOTIFY changed)
    Q_PROPERTY(bool enabled READ enabled NOTIFY changed)
    Q_PROPERTY(QString problem READ problem NOTIFY changed)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY changed)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY changed)
    Q_PROPERTY(bool hasSwitcher READ hasSwitcher CONSTANT)
    Q_PROPERTY(QStringList slotNames READ slotNames CONSTANT)

public:
    explicit Backend(const Gestures::Paths &paths = Gestures::defaultPaths(), QObject *parent = nullptr);

    QVariantMap gestures() const;
    QString preset() const { return Gestures::matchingPreset(m_gestures); }
    bool enabled() const { return Gestures::included(m_paths.hyprland); }
    QString problem() const { return m_problem; }
    bool canUndo() const { return !m_undo.isEmpty(); }
    bool canRedo() const { return !m_redo.isEmpty(); }
    bool hasSwitcher() const;
    QStringList slotNames() const { return Gestures::slotNames(); }

    Q_INVOKABLE QStringList actionsFor(const QString &slot) const { return Gestures::actionsFor(slot); }
    Q_INVOKABLE void setAction(const QString &slot, const QString &action);
    // Steps a slot to the next or previous action, for the arrow keys.
    Q_INVOKABLE void cycle(const QString &slot, int step);
    Q_INVOKABLE void usePreset(const QString &name);
    Q_INVOKABLE void enable();
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();

signals:
    void changed();

private:
    void change(const Gestures::Map &gestures);
    void apply();
    void watch();
    void reloadFromDisk();

    Gestures::Paths m_paths;
    Gestures::Map m_gestures;
    QList<Gestures::Map> m_undo, m_redo;
    QString m_problem;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
};
