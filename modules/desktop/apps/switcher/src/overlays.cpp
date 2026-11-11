#include "overlays.h"

#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QScreen>
#include <algorithm>
#include <cstdio>

#include "switcher.h"

Overlays::Overlays(QQmlEngine *engine, Switcher *switcher, QObject *parent)
    : QObject(parent), m_engine(engine), m_switcher(switcher),
      m_layerShell(QGuiApplication::platformName().startsWith("wayland")) {
    connect(qApp, &QGuiApplication::screenAdded, this, &Overlays::rebuild);
    connect(qApp, &QGuiApplication::screenRemoved, this, &Overlays::rebuild);
    connect(m_switcher, &Switcher::openChanged, this, &Overlays::update);
    connect(m_switcher, &Switcher::windowsChanged, this, &Overlays::update);
    rebuild();
}

Overlays::~Overlays() {
    for (const auto &window : m_windows)
        delete window.data();
}

void Overlays::rebuild() {
    for (const auto &window : m_windows)
        if (window)
            window->deleteLater();
    m_windows.clear();

    QQmlComponent component(m_engine, QUrl("qrc:/Main.qml"));
    const auto screens = QGuiApplication::screens();
    for (QScreen *screen : screens) {
        QObject *object = component.createWithInitialProperties({{"screenName", screen->name()}});
        auto *window = qobject_cast<QQuickWindow *>(object);
        if (!window) {
            std::fprintf(stderr, "switcher: %s\n", qPrintable(component.errorString()));
            delete object;
            continue;
        }
        window->setScreen(screen);
        if (m_layerShell) {
            // Set before the window is first shown, which is when the layer
            // surface is created.
            auto *layer = LayerShellQt::Window::get(window);
            layer->setScope("switcher");
            layer->setLayer(LayerShellQt::Window::LayerOverlay);
            layer->setAnchors({LayerShellQt::Window::AnchorTop, LayerShellQt::Window::AnchorBottom,
                               LayerShellQt::Window::AnchorLeft, LayerShellQt::Window::AnchorRight});
            layer->setExclusiveZone(-1);
            layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
            layer->setScreen(screen);
        }
        m_windows << window;
    }
    update();
}

void Overlays::update() {
    if (!m_switcher->isOpen()) {
        for (const auto &window : m_windows)
            if (window)
                window->hide();
        return;
    }

    const auto windows = m_switcher->windowList();
    // Qt names Wayland screens by connector, as Hyprland does. Should they
    // ever disagree, the keyboard still goes somewhere rather than nowhere.
    QString keyboard = m_switcher->keyboardScreen();
    bool keyboardFound = false;
    for (const auto &window : m_windows)
        if (window && window->property("screenName").toString() == keyboard)
            keyboardFound = true;
    if (!keyboardFound && !m_windows.isEmpty() && m_windows.first())
        keyboard = m_windows.first()->property("screenName").toString();

    for (const auto &window : m_windows) {
        if (!window)
            continue;
        const QString name = window->property("screenName").toString();
        const bool hasKeyboard = name == keyboard;
        const bool hasWindows = std::any_of(windows.begin(), windows.end(),
                                            [&](const WindowInfo &info) { return info.monitor == name; });
        window->setProperty("keyboard", hasKeyboard);
        if (!hasKeyboard && !hasWindows) {
            window->hide();
            continue;
        }
        if (m_layerShell)
            LayerShellQt::Window::get(window)->setKeyboardInteractivity(
                hasKeyboard ? LayerShellQt::Window::KeyboardInteractivityExclusive
                            : LayerShellQt::Window::KeyboardInteractivityNone);
        window->show();
        if (hasKeyboard)
            window->requestActivate();
    }
}
