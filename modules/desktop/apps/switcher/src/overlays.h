#pragma once

#include <QList>
#include <QObject>
#include <QPointer>
#include <QQuickWindow>

class QQmlEngine;
class Switcher;

// One full-screen overlay per screen, each a layer-shell surface above every
// window. They're built once and kept hidden, so Alt+Tab only has to map
// them. Only the overlay on the focused screen takes the keyboard; the others
// just show the windows that live on their screen.
class Overlays : public QObject {
    Q_OBJECT

public:
    Overlays(QQmlEngine *engine, Switcher *switcher, QObject *parent = nullptr);
    ~Overlays() override;

private:
    void rebuild();
    void update();

    QQmlEngine *m_engine;
    Switcher *m_switcher;
    bool m_layerShell;
    QList<QPointer<QQuickWindow>> m_windows;
};
