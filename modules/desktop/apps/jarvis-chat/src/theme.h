#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QProcess>
#include <QColor>
#include <QTimer>

class QQuickItem;

// Follows the Omarchy theme live, but doesn't paint with its raw colours.
// From the theme it takes the background and foreground (for the tint and
// light or dark), the accent, and the status hues; everything the app draws
// with is derived from those in OKLab: a near-neutral ramp of surfaces with
// small lightness steps, translucent hairlines, three text levels, a toned-
// down accent and desaturated status colours. Without an Omarchy theme (a
// Mac, or another Linux desktop) it follows the system's light or dark
// appearance instead; on macOS that is the Mac palette (macColors, below).
//
// The names: background is the canvas, sidebar the chrome around it (rail,
// HUD, chat list), surface/surface2/surface3 raised layers (cards, inputs,
// pressed), elevated floating layers (popups, toasts). border and
// borderStrong are hairlines, hover and selection translucent fills. strong,
// foreground, muted and subtle are the text levels, from headings to hints.
// The Mac shell's tokens (canvas, text2, fillHover, ...) are the Mac palette
// on a Mac and map onto the derived colours everywhere else.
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
    Q_PROPERTY(int textXs READ textXs NOTIFY compactChanged)
    Q_PROPERTY(int textSm READ textSm NOTIFY compactChanged)
    Q_PROPERTY(int textMd READ textMd NOTIFY compactChanged)
    Q_PROPERTY(int textBase READ textBase NOTIFY compactChanged)
    Q_PROPERTY(int textReading READ textReading NOTIFY compactChanged)
    Q_PROPERTY(int textLg READ textLg CONSTANT)
    Q_PROPERTY(int textXl READ textXl CONSTANT)
    Q_PROPERTY(int textDisplay READ textDisplay CONSTANT)

    // The Mac design tokens (SPEC section 2). On a Mac without an Omarchy theme
    // they are the Mac palette for light or dark, the system accent and
    // Increase Contrast; everywhere else each one maps onto the Omarchy colours
    // above (text2 = muted, separator = selection, and so on), so a component
    // that reads them looks on Linux as it does today.
    Q_PROPERTY(QString canvas READ canvas NOTIFY changed)
    Q_PROPERTY(QString surfaceRaised READ surfaceRaised NOTIFY changed)
    Q_PROPERTY(QString popover READ popover NOTIFY changed)
    Q_PROPERTY(QString composerSurface READ composerSurface NOTIFY changed)
    Q_PROPERTY(QString text READ text NOTIFY changed)
    Q_PROPERTY(QString text2 READ text2 NOTIFY changed)
    Q_PROPERTY(QString text3 READ text3 NOTIFY changed)
    Q_PROPERTY(QString text4 READ text4 NOTIFY changed)
    Q_PROPERTY(QString separator READ separator NOTIFY changed)
    Q_PROPERTY(QString fillHover READ fillHover NOTIFY changed)
    Q_PROPERTY(QString fillPressed READ fillPressed NOTIFY changed)
    Q_PROPERTY(QString fillSelected READ fillSelected NOTIFY changed)
    Q_PROPERTY(QString fillSubtle READ fillSubtle NOTIFY changed)
    Q_PROPERTY(QString codeBackground READ codeBackground NOTIFY changed)
    Q_PROPERTY(QString codeBorder READ codeBorder NOTIFY changed)
    Q_PROPERTY(QString accentSubtle READ accentSubtle NOTIFY changed)
    Q_PROPERTY(QString accentText READ accentText NOTIFY changed)
    Q_PROPERTY(QString onAccent READ onAccent NOTIFY changed)
    Q_PROPERTY(QString focusRing READ focusRing NOTIFY changed)
    Q_PROPERTY(QString success READ success NOTIFY changed)
    Q_PROPERTY(QString successText READ successText NOTIFY changed)
    Q_PROPERTY(QString successBg READ successBg NOTIFY changed)
    Q_PROPERTY(QString warning READ warning NOTIFY changed)
    Q_PROPERTY(QString warningText READ warningText NOTIFY changed)
    Q_PROPERTY(QString warningBg READ warningBg NOTIFY changed)
    Q_PROPERTY(QString onWarning READ onWarning NOTIFY changed)
    Q_PROPERTY(QString dangerText READ dangerText NOTIFY changed)
    Q_PROPERTY(QString dangerBg READ dangerBg NOTIFY changed)
    Q_PROPERTY(QString idle READ idle NOTIFY changed)
    Q_PROPERTY(QString neutralBg READ neutralBg NOTIFY changed)
    Q_PROPERTY(QString note READ note NOTIFY changed)
    Q_PROPERTY(QString indigo READ indigo NOTIFY changed)
    Q_PROPERTY(QString chart1 READ chart1 NOTIFY changed)
    Q_PROPERTY(QString chart2 READ chart2 NOTIFY changed)
    Q_PROPERTY(QString chart3 READ chart3 NOTIFY changed)
    Q_PROPERTY(QString segmentThumb READ segmentThumb NOTIFY changed)
    Q_PROPERTY(QString switchOff READ switchOff NOTIFY changed)
    Q_PROPERTY(QString synKeyword READ synKeyword NOTIFY changed)
    Q_PROPERTY(QString synProperty READ synProperty NOTIFY changed)
    Q_PROPERTY(QString synNumber READ synNumber NOTIFY changed)
    Q_PROPERTY(QString synString READ synString NOTIFY changed)
    Q_PROPERTY(QString synSelector READ synSelector NOTIFY changed)
    Q_PROPERTY(QString synComment READ synComment NOTIFY changed)
    // True when the Mac palette is in use (macOS without an Omarchy theme).
    Q_PROPERTY(bool mac READ mac NOTIFY changed)
    // System Settings › Accessibility › Display (Mac; false elsewhere).
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY changed)
    Q_PROPERTY(bool highContrast READ highContrast NOTIFY changed)
    // Code: SF Mono where it is installed, Menlo otherwise (Mac); the system
    // fixed-width font elsewhere.
    Q_PROPERTY(QString monoFamily READ monoFamily CONSTANT)
    // Settings › General › Density: Compact fits more rows in lists and the
    // sidebar, and in the Mac look sets the type a step smaller. Kept in the
    // app's settings. The default is Comfortable on a Mac and Compact on Linux
    // (where only the Mac look reads it).
    Q_PROPERTY(bool compact READ compact WRITE setCompact NOTIFY compactChanged)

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
    // The Mac look in Compact (the Linux default there) sets the shared views a pixel smaller.
    int textXs() const { return shrunk(11); }
    int textSm() const { return shrunk(12); }
    int textMd() const { return shrunk(13); }
    int textBase() const { return shrunk(13); }
    int textReading() const { return shrunk(14); }
    int shrunk(int px) const { return m_macLook && m_compact ? px - 1 : px; }
    // Set once at start-up: the Mac look is on (always on a Mac; JARVIS_CHAT_LOOK=mac on Linux).
    // On Linux the Mac look starts Compact (Settings › General › Density keeps the choice).
    void setMacLook(bool on);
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

    QString canvas() const { return token("canvas"); }
    QString surfaceRaised() const { return token("surfaceRaised"); }
    QString popover() const { return token("popover"); }
    QString composerSurface() const { return token("composerSurface"); }
    QString text() const { return token("text"); }
    QString text2() const { return token("text2"); }
    QString text3() const { return token("text3"); }
    QString text4() const { return token("text4"); }
    QString separator() const { return token("separator"); }
    QString fillHover() const { return token("fillHover"); }
    QString fillPressed() const { return token("fillPressed"); }
    QString fillSelected() const { return token("fillSelected"); }
    QString fillSubtle() const { return token("fillSubtle"); }
    QString codeBackground() const { return token("codeBackground"); }
    QString codeBorder() const { return token("codeBorder"); }
    QString accentSubtle() const { return token("accentSubtle"); }
    QString accentText() const { return token("accentText"); }
    QString onAccent() const { return token("onAccent"); }
    QString focusRing() const { return token("focusRing"); }
    QString success() const { return token("success"); }
    QString successText() const { return token("successText"); }
    QString successBg() const { return token("successBg"); }
    QString warning() const { return token("warning"); }
    QString warningText() const { return token("warningText"); }
    QString warningBg() const { return token("warningBg"); }
    QString onWarning() const { return token("onWarning"); }
    QString dangerText() const { return token("dangerText"); }
    QString dangerBg() const { return token("dangerBg"); }
    QString idle() const { return token("idle"); }
    QString neutralBg() const { return token("neutralBg"); }
    QString note() const { return token("note"); }
    QString indigo() const { return token("indigo"); }
    QString chart1() const { return token("chart1"); }
    QString chart2() const { return token("chart2"); }
    QString chart3() const { return token("chart3"); }
    QString segmentThumb() const { return token("segmentThumb"); }
    QString switchOff() const { return token("switchOff"); }
    QString synKeyword() const { return token("synKeyword"); }
    QString synProperty() const { return token("synProperty"); }
    QString synNumber() const { return token("synNumber"); }
    QString synString() const { return token("synString"); }
    QString synSelector() const { return token("synSelector"); }
    QString synComment() const { return token("synComment"); }
    bool mac() const { return !m_mac.isEmpty(); }
    bool reduceMotion() const { return m_reduceMotion; }
    bool highContrast() const { return m_highContrast; }
    QString monoFamily() const;
    bool compact() const { return m_compact; }
    void setCompact(bool compact);
    // Esc: closes the topmost open pop-up (menu, sheet, palette, dialog) in a
    // window's overlay (`Overlay.overlay` in QML) when Esc may close it
    // (CloseOnEscape), and says whether it closed one. Tooltips and pop-ups
    // already closing don't count.
    Q_INVOKABLE bool closeTopPopup(QQuickItem *overlay) const;
    // Esc: the topmost open pop-up is modal (one Esc may not close, such as the
    // Agents page's own, which that page closes itself): Esc stops there.
    Q_INVOKABLE bool modalPopupOpen(QQuickItem *overlay) const;
    // One token by name; the Linux mapping for a token the palette lacks.
    QString token(const QString &name) const;

    static QString readAccent(const QString &path);
    // Every color the app uses, from colors.toml, with the defaults filled in
    // for keys an older theme doesn't define.
    static QHash<QString, QString> readColors(const QString &path);
    // The palette used when there is no Omarchy theme.
    static QHash<QString, QString> fallbackColors(bool dark);
    // Whether this system draws the Mac design (src/mac and the Mac* views, over the Basic style): a Mac, and
    // Windows unless JARVIS_CHAT_LOOK=classic. Linux keeps Material and its Omarchy theme.
    static bool macLook();
    // The Mac palette (tokens.css): every token above plus the legacy keys
    // (background, dark_background, ...), for light or dark, with Increase
    // Contrast, around the given system accent (macOS blue when invalid).
    static QHash<QString, QString> macColors(bool dark, bool highContrast = false, const QColor &accent = {});
    // Text on the accent as macOS draws it: white on every system accent but
    // yellow, and green in light mode, which take near-black.
    static QString macOnAccent(const QColor &accent, bool dark);
    // The accent darkened (light) or lightened (dark) until it reads as text,
    // for links and quiet accent buttons (4.5:1 against the window).
    static QString macAccentText(const QColor &accent, bool dark);
    // The token names, for tests and tools.
    static QStringList tokenNames();

signals:
    void changed();
    void compactChanged();

private:
    void reload();
    void refreshRounding();
    bool systemPrefersLight() const;
    void watchOmarchy();
    void apply(const QHash<QString, QString> &colors, const QHash<QString, QString> &tokens = {});
    bool eventFilter(QObject *watched, QEvent *event) override;

    QString m_directory;
    // Whether to look for an Omarchy theme at all (not on macOS by default).
    bool m_omarchy = true;

    QHash<QString, QString> m_colors;
    // The derived palette (derive()); on a Mac, the Mac palette's tokens are in m_mac instead.
    QHash<QString, QString> m_tokens;
    double m_density = 1.0;
    // The Mac palette's tokens; empty unless the Mac palette is in use.
    QHash<QString, QString> m_mac;
    bool m_reduceMotion = false;
    bool m_highContrast = false;
    bool m_compact = false;
    bool m_macLook = false;
    bool m_dark = true;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
