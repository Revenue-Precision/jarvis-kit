#pragma once

#include <QHash>
#include <QImage>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>

#include "hyprland.h"

class ThumbnailProvider;

// The switcher's state, exposed to QML as `backend`: which windows are up for
// switching, which one is picked, and which previews have arrived. Selection
// walks every window in most-recently-used order, across all screens, while
// each screen's overlay shows only the windows that live on it.
class Switcher : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool open READ isOpen NOTIFY openChanged)
    Q_PROPERTY(bool sticky READ isSticky NOTIFY openChanged)
    Q_PROPERTY(QVariantList windows READ windows NOTIFY windowsChanged)
    Q_PROPERTY(QString keyboardScreen READ keyboardScreen NOTIFY windowsChanged)
    Q_PROPERTY(int generation READ generation NOTIFY windowsChanged)
    Q_PROPERTY(QString selected READ selected NOTIFY selectedChanged)
    Q_PROPERTY(QStringList captured READ captured NOTIFY capturedChanged)
    Q_PROPERTY(QString problem READ problem NOTIFY problemChanged)

public:
    explicit Switcher(ThumbnailProvider *thumbnails = nullptr, QObject *parent = nullptr);

    bool isOpen() const { return m_open; }
    // Opened from the launcher rather than Alt+Tab: there is no Alt to let go
    // of, so it stays up until Enter, a click, or Escape.
    bool isSticky() const { return m_sticky; }
    QVariantList windows() const;
    QList<WindowInfo> windowList() const { return m_windows; }
    QString keyboardScreen() const { return m_keyboardScreen; }
    int generation() const { return m_generation; }
    QString selected() const;
    int selectedIndex() const { return m_selected; }
    QStringList captured() const { return m_captured; }
    QString problem() const { return m_problem; }

    // "next", "prev" or "show", from the command line or the daemon socket.
    void command(const QString &command);
    void open(const QList<WindowInfo> &windows, const QString &focusedMonitor, const QString &mode);

    Q_INVOKABLE void next();
    Q_INVOKABLE void prev();
    Q_INVOKABLE void moveRow(int delta);
    Q_INVOKABLE void select(const QString &address);
    Q_INVOKABLE void setColumns(const QString &screen, int columns);
    Q_INVOKABLE void commit();
    Q_INVOKABLE void cancel();
    // The overlay with the keyboard became active, or Alt went up in it.
    Q_INVOKABLE void activated();
    Q_INVOKABLE void altReleased();

signals:
    void openChanged();
    void windowsChanged();
    void selectedChanged();
    void capturedChanged();
    void problemChanged();
    void captureRequested(const QStringList &addresses, int generation);
    void focusRequested(const QString &address);

public slots:
    void onCaptured(const QString &address, const QImage &image, int generation);
    void onCaptureUnavailable(const QString &reason);

private:
    void setSelected(int index);
    void setOpen(bool open);
    void setProblem(const QString &problem);

    ThumbnailProvider *m_thumbnails;
    QList<WindowInfo> m_windows;
    QString m_keyboardScreen;
    int m_selected = -1;
    int m_generation = 0;
    bool m_open = false;
    bool m_sticky = false;
    QStringList m_captured;
    QString m_problem;
    QHash<QString, int> m_columns;
    QTimer m_altWatch;
};
