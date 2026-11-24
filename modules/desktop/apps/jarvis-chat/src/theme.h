#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QProcess>
#include <QTimer>

// Follows the Omarchy theme live: the accent, the window and surface colors,
// the text colors, and Hyprland's window rounding. Without an Omarchy theme
// (a Mac, or another Linux desktop) it follows the system's light or dark
// appearance instead, and on macOS the system accent color and rounding.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString accent READ accent NOTIFY changed)
    Q_PROPERTY(QString accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(QString background READ background NOTIFY changed)
    Q_PROPERTY(QString surface READ surface NOTIFY changed)
    Q_PROPERTY(QString sidebar READ sidebar NOTIFY changed)
    Q_PROPERTY(QString foreground READ foreground NOTIFY changed)
    Q_PROPERTY(QString strong READ strong NOTIFY changed)
    Q_PROPERTY(QString muted READ muted NOTIFY changed)
    Q_PROPERTY(QString selection READ selection NOTIFY changed)
    Q_PROPERTY(QString danger READ danger NOTIFY changed)
    Q_PROPERTY(bool dark READ dark NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)

public:
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {});
    ~Theme() override;

    QString accent() const { return m_colors.value("accent"); }
    QString accentForeground() const;
    QString background() const { return m_colors.value("background"); }
    QString surface() const { return m_colors.value("lighter_background"); }
    QString sidebar() const { return m_colors.value("dark_background"); }
    QString foreground() const { return m_colors.value("foreground"); }
    QString strong() const { return m_colors.value("bright_foreground"); }
    QString muted() const { return m_colors.value("dark_foreground"); }
    QString selection() const { return m_colors.value("selection"); }
    QString danger() const { return m_colors.value("red"); }
    bool dark() const { return m_dark; }
    int radius() const { return m_radius; }

    static QString readAccent(const QString &path);
    // Every color the app uses, from colors.toml, with the defaults filled in
    // for keys an older theme doesn't define.
    static QHash<QString, QString> readColors(const QString &path);
    // The palette used when there is no Omarchy theme.
    static QHash<QString, QString> fallbackColors(bool dark);

signals:
    void changed();

private:
    void reload();
    void refreshRounding();
    bool systemPrefersLight() const;
    void watchOmarchy();
    void apply(const QHash<QString, QString> &colors);

    QString m_directory;
    // Whether to look for an Omarchy theme at all (not on macOS by default).
    bool m_omarchy = true;
    QHash<QString, QString> m_colors;
    bool m_dark = true;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
