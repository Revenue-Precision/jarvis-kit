#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QProcess>
#include <QColor>
#include <QTimer>

class QQuickItem;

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
    Q_PROPERTY(QString border READ border NOTIFY changed)
    Q_PROPERTY(QString borderStrong READ borderStrong NOTIFY changed)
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
    // Settings › General › Density on a Mac: Compact fits more rows in lists and
    // the sidebar. Kept in the app's settings on a Mac; false on Linux, where
    // nothing reads it.
    Q_PROPERTY(bool compact READ compact WRITE setCompact NOTIFY compactChanged)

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

    QString canvas() const { return token("canvas"); }
    QString surfaceRaised() const { return token("surfaceRaised"); }
    QString popover() const { return token("popover"); }
    QString composerSurface() const { return token("composerSurface"); }
    QString text() const { return token("text"); }
    QString text2() const { return token("text2"); }
    QString text3() const { return token("text3"); }
    QString text4() const { return token("text4"); }
    QString separator() const { return token("separator"); }
    QString border() const { return token("border"); }
    QString borderStrong() const { return token("borderStrong"); }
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
    bool mac() const { return !m_tokens.isEmpty(); }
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
    // The Mac palette's tokens; empty unless the Mac palette is in use.
    QHash<QString, QString> m_tokens;
    bool m_reduceMotion = false;
    bool m_highContrast = false;
    bool m_compact = false;
    bool m_dark = true;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
