#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QProcess>
#include <QTimer>

// Follows the Omarchy theme live, but doesn't paint with its raw colours.
// From the theme it takes the background and foreground (for the tint and
// light or dark), the accent, and the status hues; everything the app draws
// with is derived from those in OKLab: a near-neutral ramp of surfaces with
// small lightness steps, translucent hairlines, three text levels, a toned-
// down accent and desaturated status colours. Without an Omarchy theme (a
// Mac, or another Linux desktop) it follows the system's light or dark
// appearance instead, and on macOS the system accent color.
//
// The names: background is the canvas, sidebar the chrome around it (rail,
// HUD, chat list), surface/surface2/surface3 raised layers (cards, inputs,
// pressed), elevated floating layers (popups, toasts). border and
// borderStrong are hairlines, hover and selection translucent fills. strong,
// foreground, muted and subtle are the text levels, from headings to hints.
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
    Q_PROPERTY(QString surface2 READ surface2 NOTIFY changed)
    Q_PROPERTY(QString surface3 READ surface3 NOTIFY changed)
    Q_PROPERTY(QString elevated READ elevated NOTIFY changed)
    Q_PROPERTY(QString border READ border NOTIFY changed)
    Q_PROPERTY(QString borderStrong READ borderStrong NOTIFY changed)
    Q_PROPERTY(QString hover READ hover NOTIFY changed)
    Q_PROPERTY(QString subtle READ subtle NOTIFY changed)
    Q_PROPERTY(QString accentSoft READ accentSoft NOTIFY changed)
    Q_PROPERTY(QString accentBorder READ accentBorder NOTIFY changed)
    Q_PROPERTY(QString shadow READ shadow NOTIFY changed)
    Q_PROPERTY(QString danger READ danger NOTIFY changed)
    // Status colours from the theme's own palette: done, needs a look, info.
    Q_PROPERTY(QString good READ good NOTIFY changed)
    Q_PROPERTY(QString warn READ warn NOTIFY changed)
    Q_PROPERTY(QString info READ info NOTIFY changed)
    Q_PROPERTY(bool dark READ dark NOTIFY changed)
    // Corner radii for controls: small (chips, keycaps), the default
    // (buttons, inputs, rows), large (cards, popups). The window's own
    // rounding, from Hyprland, is windowRadius.
    Q_PROPERTY(int radiusSm READ radiusSm CONSTANT)
    Q_PROPERTY(int radius READ radius CONSTANT)
    Q_PROPERTY(int radiusLg READ radiusLg CONSTANT)
    // Density: the one knob for how tight the app is. 1 is the compact
    // default (Cursor/Linear-like); 1.15 is roomier, 0.9 tighter. It scales
    // every gap, padding, row and control height (sp() and the sizes below),
    // not the type. Set in theme.cpp (kDensity) or with JARVIS_CHAT_DENSITY.
    Q_PROPERTY(double density READ density CONSTANT)
    // Heights: a list row, a button or input, a small one, the HUD and the
    // rail's entries.
    Q_PROPERTY(int rowHeight READ rowHeight CONSTANT)
    Q_PROPERTY(int controlHeight READ controlHeight CONSTANT)
    Q_PROPERTY(int controlHeightSm READ controlHeightSm CONSTANT)
    Q_PROPERTY(int barHeight READ barHeight CONSTANT)
    Q_PROPERTY(int windowRadius READ windowRadius NOTIFY changed)
    // The type scale in pixels (Inter, bundled): labels and captions,
    // secondary text, UI body, emphasised UI text, chat and markdown reading
    // text, dialog titles, view titles, the welcome headline.
    Q_PROPERTY(int textXs READ textXs CONSTANT)
    Q_PROPERTY(int textSm READ textSm CONSTANT)
    Q_PROPERTY(int textMd READ textMd CONSTANT)
    Q_PROPERTY(int textBase READ textBase CONSTANT)
    Q_PROPERTY(int textReading READ textReading CONSTANT)
    Q_PROPERTY(int textLg READ textLg CONSTANT)
    Q_PROPERTY(int textXl READ textXl CONSTANT)
    Q_PROPERTY(int textDisplay READ textDisplay CONSTANT)

public:
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {});
    ~Theme() override;

    QString accent() const { return token("accent"); }
    QString accentForeground() const;
    QString background() const { return token("background"); }
    QString surface() const { return token("surface"); }
    QString surface2() const { return token("surface2"); }
    QString surface3() const { return token("surface3"); }
    QString elevated() const { return token("elevated"); }
    QString sidebar() const { return token("sidebar"); }
    QString border() const { return token("border"); }
    QString borderStrong() const { return token("borderStrong"); }
    QString hover() const { return token("hover"); }
    QString foreground() const { return token("foreground"); }
    QString strong() const { return token("strong"); }
    QString muted() const { return token("muted"); }
    QString subtle() const { return token("subtle"); }
    QString selection() const { return token("selection"); }
    QString accentSoft() const { return token("accentSoft"); }
    QString accentBorder() const { return token("accentBorder"); }
    QString shadow() const { return token("shadow"); }
    QString danger() const { return token("danger"); }
    QString good() const { return token("good"); }
    QString warn() const { return token("warn"); }
    QString info() const { return token("info"); }
    bool dark() const { return m_dark; }
    int radiusSm() const { return 5; }
    int radius() const { return 8; }
    int radiusLg() const { return 12; }
    int windowRadius() const { return m_radius; }
    int textXs() const { return 11; }
    int textSm() const { return 12; }
    int textMd() const { return 13; }
    int textBase() const { return 13; }
    int textReading() const { return 14; }
    int textLg() const { return 14; }
    int textXl() const { return 16; }
    int textDisplay() const { return 22; }

    double density() const { return m_density; }
    // A spacing or size in px at the current density, for QML: theme.sp(8).
    // Spacing follows a 4/8/12/16/24 scale.
    Q_INVOKABLE int sp(double px) const { return int(px * m_density + 0.5); }
    int rowHeight() const { return sp(30); }
    int controlHeight() const { return sp(28); }
    int controlHeightSm() const { return sp(24); }
    int barHeight() const { return sp(36); }

    // The app's palette, derived from a theme's raw colours (see above).
    static QHash<QString, QString> derive(const QHash<QString, QString> &raw, bool dark);
    // OKLCH lightness, chroma and hue (degrees) of a colour, for tests.
    static QList<double> oklch(const QString &color);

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
    QString token(const QString &name) const { return m_tokens.value(name); }

    QHash<QString, QString> m_colors;
    QHash<QString, QString> m_tokens;
    double m_density = 1.0;
    bool m_dark = true;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
