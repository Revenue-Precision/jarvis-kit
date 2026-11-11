#include "switcher.h"

#include <QGuiApplication>
#include <QTimer>
#include <cstdio>

#include "thumbnails.h"

Switcher::Switcher(ThumbnailProvider *thumbnails, QObject *parent) : QObject(parent), m_thumbnails(thumbnails) {
    m_altWatch.setInterval(20);
    connect(&m_altWatch, &QTimer::timeout, this, [this] {
        if (!m_open || m_sticky)
            m_altWatch.stop();
        else if (!(QGuiApplication::queryKeyboardModifiers() & Qt::AltModifier))
            commit();
    });
}

QVariantList Switcher::windows() const {
    QVariantList list;
    for (const auto &window : m_windows)
        list << window.toVariant();
    return list;
}

QString Switcher::selected() const {
    return m_selected >= 0 && m_selected < m_windows.size() ? m_windows.at(m_selected).address : QString();
}

void Switcher::command(const QString &command) {
    if (m_open) {
        // Alt is still held and Tab went down again: Hyprland's binding runs
        // the command once more, and the open switcher just moves along.
        if (command == "prev")
            prev();
        else
            next();
        return;
    }

    const QByteArray clients = Hyprland::request("j/clients");
    const QByteArray monitors = Hyprland::request("j/monitors");
    if (clients.isEmpty() || monitors.isEmpty()) {
        std::fprintf(stderr, "switcher: can't reach Hyprland at %s\n", qPrintable(Hyprland::socketPath()));
        return;
    }
    open(Hyprland::parseWindows(clients, monitors), Hyprland::focusedMonitor(monitors), command);
}

void Switcher::open(const QList<WindowInfo> &windows, const QString &focusedMonitor, const QString &mode) {
    if (windows.isEmpty())
        return;

    m_windows = windows;
    m_keyboardScreen = focusedMonitor;
    ++m_generation;
    m_captured.clear();
    if (m_thumbnails)
        m_thumbnails->clear();
    m_sticky = mode == "show";
    // Like Windows, the first press lands on the window used before this one,
    // so a quick Alt+Tab flips between the last two.
    m_selected = m_windows.size() < 2 ? 0 : mode == "prev" ? int(m_windows.size()) - 1 : 1;

    emit windowsChanged();
    emit capturedChanged();
    emit selectedChanged();
    setOpen(true);

    QStringList addresses;
    for (const auto &window : m_windows)
        addresses << window.address;
    emit captureRequested(addresses, m_generation);
}

void Switcher::next() {
    if (m_open && !m_windows.isEmpty())
        setSelected((m_selected + 1) % int(m_windows.size()));
}

void Switcher::prev() {
    if (m_open && !m_windows.isEmpty())
        setSelected((m_selected - 1 + int(m_windows.size())) % int(m_windows.size()));
}

// Up and Down move within the selected window's screen, by the number of
// columns its overlay laid out. Down from a row above a short last row lands
// on that row's last window rather than going nowhere.
void Switcher::moveRow(int delta) {
    if (!m_open || m_selected < 0 || m_selected >= m_windows.size() || delta == 0)
        return;
    const QString screen = m_windows.at(m_selected).monitor;
    QList<int> onScreen;
    for (int i = 0; i < m_windows.size(); ++i)
        if (m_windows.at(i).monitor == screen)
            onScreen << i;
    const int columns = qMax(1, m_columns.value(screen, 1));
    const int position = int(onScreen.indexOf(m_selected));
    int target = position + delta * columns;
    if (target < 0)
        return;
    if (target >= onScreen.size()) {
        const int lastRow = (int(onScreen.size()) - 1) / columns;
        if (delta < 0 || position / columns >= lastRow)
            return;
        target = int(onScreen.size()) - 1;
    }
    setSelected(onScreen.at(target));
}

void Switcher::select(const QString &address) {
    for (int i = 0; i < m_windows.size(); ++i)
        if (m_windows.at(i).address == address)
            setSelected(i);
}

void Switcher::setColumns(const QString &screen, int columns) {
    m_columns.insert(screen, qMax(1, columns));
}

void Switcher::commit() {
    if (!m_open)
        return;
    const QString address = selected();
    setOpen(false);
    if (!address.isEmpty())
        emit focusRequested(address);
}

void Switcher::cancel() {
    setOpen(false);
}

void Switcher::activated() {
    if (!m_open || m_sticky)
        return;
    // Alt went down before the overlay had the keyboard, so Hyprland never
    // sends the overlay Alt's release as a key event, only the changed
    // modifier state. Watch that while the switcher is up and switch the
    // moment Alt is let go, including when it was already up on arrival.
    m_altWatch.start();
}

void Switcher::altReleased() {
    if (m_open && !m_sticky)
        commit();
}

void Switcher::onCaptured(const QString &address, const QImage &image, int generation) {
    if (generation != m_generation || image.isNull())
        return;
    if (m_thumbnails)
        m_thumbnails->set(address, image);
    m_captured << address;
    emit capturedChanged();
}

void Switcher::onCaptureUnavailable(const QString &reason) {
    std::fprintf(stderr, "switcher: window previews are unavailable: %s\n", qPrintable(reason));
    setProblem(tr("Window previews are unavailable: Hyprland isn't offering window capture."));
}

void Switcher::setSelected(int index) {
    if (index == m_selected)
        return;
    m_selected = index;
    emit selectedChanged();
}

void Switcher::setOpen(bool open) {
    if (open == m_open)
        return;
    m_open = open;
    if (!open)
        m_altWatch.stop();
    emit openChanged();
}

void Switcher::setProblem(const QString &problem) {
    if (problem == m_problem)
        return;
    m_problem = problem;
    emit problemChanged();
}
