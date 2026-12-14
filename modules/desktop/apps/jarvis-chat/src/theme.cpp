// Theme watching follows Omacut (MIT, David Heinemeier Hansson).
#include "theme.h"
#include "platform.h"

#include <QColor>
#include <QDir>
#include <QEvent>
#include <QFontDatabase>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QPalette>
#include <QQuickItem>
#include <QSettings>
#include <QStandardPaths>
#include <QStyleHints>
#include <algorithm>
#include <cmath>

namespace {
double luminance(const QColor &c) {
    auto linear = [](double v) { return v <= .04045 ? v / 12.92 : std::pow((v + .055) / 1.055, 2.4); };
    return .2126 * linear(c.redF()) + .7152 * linear(c.greenF()) + .0722 * linear(c.blueF());
}

// OKLab (Björn Ottosson), so lightness steps look even and hue survives
// toning down.
struct Lab { double L, a, b; };

double toLinear(double v) { return v <= .04045 ? v / 12.92 : std::pow((v + .055) / 1.055, 2.4); }
double toGamma(double v) { return v <= .0031308 ? 12.92 * v : 1.055 * std::pow(v, 1 / 2.4) - .055; }

Lab toLab(const QColor &c) {
    const double r = toLinear(c.redF()), g = toLinear(c.greenF()), b = toLinear(c.blueF());
    const double l = std::cbrt(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    const double m = std::cbrt(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    const double s = std::cbrt(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    return {.2104542553 * l + .7936177850 * m - .0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
            .0259040371 * l + .7827717662 * m - .8086757660 * s};
}

QColor fromLab(const Lab &lab) {
    const double l = std::pow(lab.L + .3963377774 * lab.a + .2158037573 * lab.b, 3);
    const double m = std::pow(lab.L - .1055613458 * lab.a - .0638541728 * lab.b, 3);
    const double s = std::pow(lab.L - .0894841775 * lab.a - 1.2914855480 * lab.b, 3);
    auto channel = [](double v) { return std::clamp(toGamma(std::clamp(v, 0.0, 1.0)), 0.0, 1.0); };
    return QColor::fromRgbF(float(channel(4.0767416621 * l - 3.3077115913 * m + .2309699292 * s)),
                            float(channel(-1.2684380046 * l + 2.6097574011 * m - .3413193965 * s)),
                            float(channel(-.0041960863 * l - .7034186147 * m + 1.7076147010 * s)));
}

// A colour at lightness L and chroma C with the hue of another.
QString lch(double L, double C, double hue) {
    return fromLab({L, C * std::cos(hue), C * std::sin(hue)}).name();
}

double chroma(const Lab &lab) { return std::hypot(lab.a, lab.b); }
double hue(const Lab &lab) { return std::atan2(lab.b, lab.a); }

// A translucent colour, as #AARRGGBB for QML.
QString alpha(const QString &color, double a) {
    QColor c(color);
    c.setAlphaF(float(a));
    return c.name(QColor::HexArgb);
}

// How tight the app is: the one place to tune density (see theme.h).
constexpr double kDensity = 1.0;

// A dark, neutral palette for when Omarchy isn't there.
const QHash<QString, QString> &defaults() {
    static const QHash<QString, QString> colors{
        {"accent", "#FFD60A"},           {"background", "#121214"},       {"dark_background", "#0e0e10"},
        {"lighter_background", "#1c1c20"}, {"foreground", "#d4d4d8"},    {"bright_foreground", "#f4f4f5"},
        {"dark_foreground", "#71717a"},  {"selection", "#2a2a30"},        {"red", "#f87171"},
        {"green", "#4ade80"},            {"yellow", "#facc15"},           {"cyan", "#22d3ee"},
    };
    return colors;
}

// Its light counterpart, for a system in light mode. The accent is darker
// than Jarvis yellow so links and borders read on white.
const QHash<QString, QString> &lightDefaults() {
    static const QHash<QString, QString> colors{
        {"accent", "#B7791F"},           {"background", "#ffffff"},       {"dark_background", "#f4f4f5"},
        {"lighter_background", "#f8f8f9"}, {"foreground", "#3f3f46"},    {"bright_foreground", "#18181b"},
        {"dark_foreground", "#71717a"},  {"selection", "#e4e4e7"},        {"red", "#dc2626"},
        {"green", "#15803d"},            {"yellow", "#a16207"},           {"cyan", "#0e7490"},
    };
    return colors;
}
}

QList<double> Theme::oklch(const QString &color) {
    const Lab lab = toLab(QColor(color));
    return {lab.L, chroma(lab), std::fmod(hue(lab) * 180 / M_PI + 360, 360)};
}

QHash<QString, QString> Theme::derive(const QHash<QString, QString> &raw, bool dark) {
    const auto &fallback = dark ? defaults() : lightDefaults();
    auto color = [&](const QString &key) { return QColor(raw.value(key, fallback.value(key))); };
    const Lab base = toLab(color("background"));
    const double tintHue = hue(base);
    // Surfaces keep a whisper of the theme's tint and none of its loudness.
    const double tint = std::min(chroma(base) * .45, dark ? .009 : .006);
    QHash<QString, QString> t;

    if (dark) {
        // Near-black but not black, close to the theme's own depth.
        const double L = std::clamp(base.L, .19, .235);
        t["sidebar"] = lch(L - .018, tint, tintHue);
        t["background"] = lch(L, tint, tintHue);
        t["surface"] = lch(L + .024, tint, tintHue);
        t["surface2"] = lch(L + .05, tint, tintHue);
        t["surface3"] = lch(L + .08, tint, tintHue);
        t["elevated"] = lch(L + .036, tint, tintHue);
        const QString ink = lch(.97, tint * .6, tintHue);
        t["border"] = alpha(ink, .075);
        t["borderStrong"] = alpha(ink, .13);
        t["hover"] = alpha(ink, .045);
        t["selection"] = alpha(ink, .08);
        t["strong"] = lch(.95, tint * .6, tintHue);
        t["foreground"] = lch(.86, tint * .6, tintHue);
        t["muted"] = lch(.665, tint, tintHue);
        t["subtle"] = lch(.52, tint, tintHue);
        t["shadow"] = alpha("#000000", .42);
    } else {
        // Paper: an off-white canvas, white cards and popups.
        const double L = std::clamp(base.L, .975, .993);
        t["sidebar"] = lch(L - .016, tint, tintHue);
        t["background"] = lch(L, tint, tintHue);
        t["surface"] = lch(std::min(1.0, L + .02), tint * .4, tintHue);
        t["surface2"] = lch(L - .028, tint, tintHue);
        t["surface3"] = lch(L - .055, tint, tintHue);
        t["elevated"] = "#ffffff";
        const QString ink = lch(.2, tint, tintHue);
        t["border"] = alpha(ink, .085);
        t["borderStrong"] = alpha(ink, .15);
        t["hover"] = alpha(ink, .04);
        t["selection"] = alpha(ink, .065);
        t["strong"] = lch(.2, tint, tintHue);
        t["foreground"] = lch(.31, tint, tintHue);
        t["muted"] = lch(.5, tint, tintHue);
        t["subtle"] = lch(.64, tint, tintHue);
        t["shadow"] = alpha("#000000", .1);
    }

    // One accent, the theme's hue at a calmer chroma and a lightness that
    // reads on the canvas.
    const Lab accent = toLab(color("accent"));
    const double accentC = std::min(chroma(accent), dark ? .12 : .15);
    t["accent"] = lch(std::clamp(accent.L, dark ? .7 : .48, dark ? .8 : .58), accentC, hue(accent));
    t["accentSoft"] = alpha(t["accent"], dark ? .14 : .1);
    t["accentBorder"] = alpha(t["accent"], .42);

    // Status: the theme's red, green, yellow and cyan, desaturated.
    auto status = [&](const QString &key) {
        const Lab lab = toLab(color(key));
        return lch(std::clamp(lab.L, dark ? .7 : .48, dark ? .8 : .58),
                   std::min(chroma(lab) * .8, dark ? .11 : .13), hue(lab));
    };
    t["danger"] = status("red");
    t["good"] = status("green");
    t["warn"] = status("yellow");
    t["info"] = status("cyan");
    return t;
}

QHash<QString, QString> Theme::fallbackColors(bool dark) {
    return dark ? defaults() : lightDefaults();
}

#ifdef JARVIS_MAC_NATIVE
// theme_mac.mm: System Settings › Accessibility › Display.
bool jarvisMacReduceMotion();
bool jarvisMacIncreaseContrast();
void jarvisMacWatchAccessibility(QObject *receiver, void (*changed)(QObject *));
#endif

namespace {
QString argb(int r, int g, int b, double a = 1) {
    return QColor(r, g, b, qRound(a * 255)).name(a < 1 ? QColor::HexArgb : QColor::HexRgb).toUpper();
}
QString withAlpha(const QColor &c, double a) {
    QColor out = c;
    out.setAlphaF(a);
    return out.name(QColor::HexArgb).toUpper();
}
double contrast(const QColor &a, const QColor &b) {
    const double la = luminance(a) + .05, lb = luminance(b) + .05;
    return la > lb ? la / lb : lb / la;
}
bool isSystemBlue(const QColor &c) {
    const double hue = c.hslHueF() * 360;
    return c.hslSaturationF() > .6 && hue >= 200 && hue <= 218;
}
bool isGreyAccent(const QColor &c) { return c.hslSaturationF() < .15; }
const QColor kMacBlueLight("#0088FF"), kMacBlueDark("#0091FF");
}

QString Theme::macOnAccent(const QColor &accent, bool dark) {
    const QColor c = accent.isValid() ? accent : (dark ? kMacBlueDark : kMacBlueLight);
    if (isGreyAccent(c))
        return "#FFFFFF";
    const double hue = c.hslHueF() * 360;
    const bool yellow = hue >= 40 && hue < 72;
    const bool green = hue >= 72 && hue < 165;
    return yellow || (green && !dark) ? "#1D1D1F" : "#FFFFFF";
}

QString Theme::macAccentText(const QColor &accent, bool dark) {
    const QColor c = accent.isValid() ? accent : (dark ? kMacBlueDark : kMacBlueLight);
    if (isSystemBlue(c))
        return dark ? "#4BAAFF" : "#0071E3";
    if (isGreyAccent(c))
        return dark ? "#B4B4B8" : "#5E5E62";
    const QColor window = dark ? QColor("#1E1E1E") : QColor("#FFFFFF");
    const double target = dark ? 6.0 : 4.6;
    float h, sat, l, a;
    c.getHslF(&h, &sat, &l, &a);
    QColor out = c;
    for (int i = 0; i < 100 && contrast(out, window) < target; ++i) {
        l = qBound(0.f, l + (dark ? .01f : -.01f), 1.f);
        out = QColor::fromHslF(h, sat, l);
    }
    return out.name().toUpper();
}

QStringList Theme::tokenNames() {
    return {"canvas", "surfaceRaised", "popover", "composerSurface", "text", "text2", "text3", "text4", "separator",
            "border", "borderStrong", "fillHover", "fillPressed", "fillSelected", "fillSubtle", "codeBackground",
            "codeBorder", "accentSubtle", "accentText", "onAccent", "focusRing", "success", "successText", "successBg",
            "warning", "warningText", "warningBg", "onWarning", "dangerText", "dangerBg", "idle", "neutralBg", "note",
            "indigo", "chart1", "chart2", "chart3", "segmentThumb", "switchOff", "synKeyword", "synProperty",
            "synNumber", "synString", "synSelector", "synComment"};
}

// tokens.css, light and dark. Only a Mac uses it (Theme::reload's macOS branch).
QHash<QString, QString> Theme::macColors(bool dark, bool highContrast, const QColor &systemAccent) {
    QColor accent = systemAccent.isValid() ? systemAccent : (dark ? kMacBlueDark : kMacBlueLight);
    if (highContrast && isSystemBlue(accent))
        accent = dark ? QColor("#3A8DFF") : QColor("#1E6EF4");
    QHash<QString, QString> c;
    const int ink = dark ? 255 : 0;   // hairlines and fills: black on light, white on dark
    if (!dark) {
        c = {{"background", "#FFFFFF"}, {"canvas", "#F7F7F8"}, {"sidebar", "#F2F2F4"}, {"surface", "#FFFFFF"},
             {"surfaceRaised", "#FFFFFF"}, {"popover", argb(251, 251, 252, .98)}, {"composerSurface", "#FFFFFF"},
             {"text", "#1D1D1F"}, {"text2", highContrast ? "#48484A" : "#6E6E73"},
             {"text3", highContrast ? "#6E6E73" : "#8E8E93"}, {"codeBackground", "#F6F6F7"},
             {"success", "#34C759"}, {"successText", "#007A2C"}, {"successBg", argb(52, 199, 89, .14)},
             {"warning", "#FF8D28"}, {"warningText", "#AD4A00"}, {"warningBg", argb(255, 141, 40, .15)},
             {"danger", "#FF383C"}, {"dangerText", "#D70015"}, {"dangerBg", argb(255, 56, 60, .12)},
             {"indigo", "#6155F5"}, {"chart1", "#0088FF"}, {"chart2", "#00A0AC"}, {"chart3", "#CB30E0"},
             {"segmentThumb", "#FFFFFF"}, {"selection", "#E5E5E7"},
             {"synKeyword", "#9B2393"}, {"synProperty", "#0B4F79"}, {"synNumber", "#1C00CF"},
             {"synString", "#C41A16"}, {"synSelector", "#326D74"}, {"synComment", "#8A8A8E"}};
    } else {
        c = {{"background", "#1E1E1E"}, {"canvas", "#19191A"}, {"sidebar", "#2A2A2C"}, {"surface", "#262628"},
             {"surfaceRaised", "#2C2C2E"}, {"popover", argb(42, 42, 44, .985)}, {"composerSurface", "#2A2A2C"},
             {"text", "#F5F5F7"}, {"text2", highContrast ? "#C7C7CC" : "#A1A1A6"},
             {"text3", highContrast ? "#A1A1A6" : "#76767B"}, {"codeBackground", "#252527"},
             {"success", "#30D158"}, {"successText", "#30D158"}, {"successBg", argb(48, 209, 88, .18)},
             {"warning", "#FF9230"}, {"warningText", "#FF9F45"}, {"warningBg", argb(255, 146, 48, .20)},
             {"danger", "#FF4245"}, {"dangerText", "#FF6165"}, {"dangerBg", argb(255, 66, 69, .18)},
             {"indigo", "#6D7CFF"}, {"chart1", "#2F8CFF"}, {"chart2", "#0FA3AE"}, {"chart3", "#C85BE0"},
             {"segmentThumb", argb(255, 255, 255, .17)}, {"selection", "#38383A"},
             {"synKeyword", "#FC5FA3"}, {"synProperty", "#6BDFFF"}, {"synNumber", "#D9C97C"},
             {"synString", "#FC6A5D"}, {"synSelector", "#A3E0D8"}, {"synComment", "#7F8C98"}};
    }
    c.insert("text4", argb(ink, ink, ink, .25));
    c.insert("separator", argb(ink, ink, ink, highContrast ? .25 : .09));
    c.insert("border", argb(ink, ink, ink, highContrast ? .25 : dark ? .08 : .09));
    c.insert("borderStrong", argb(ink, ink, ink, highContrast ? .40 : .15));
    c.insert("fillHover", argb(ink, ink, ink, dark ? .05 : .04));
    c.insert("fillPressed", argb(ink, ink, ink, dark ? .10 : .08));
    c.insert("fillSelected", argb(ink, ink, ink, dark ? .10 : .075));
    c.insert("fillSubtle", argb(ink, ink, ink, dark ? .07 : .045));
    c.insert("codeBorder", argb(ink, ink, ink, .06));
    c.insert("neutralBg", argb(ink, ink, ink, dark ? .08 : .055));
    c.insert("switchOff", argb(ink, ink, ink, dark ? .16 : .12));
    c.insert("onWarning", "#1D1D1F");
    c.insert("idle", "#8E8E93");
    c.insert("note", "#8E7CF0");
    c.insert("accent", accent.name().toUpper());
    c.insert("accentSubtle", withAlpha(accent, dark ? .20 : .12));
    c.insert("focusRing", withAlpha(accent, dark ? .50 : .45));
    c.insert("accentText", macAccentText(accent, dark));
    c.insert("onAccent", macOnAccent(accent, dark));
    // The keys the rest of the app reads, so components that don't read the
    // tokens yet take the Mac palette too.
    c.insert("dark_background", c.take("sidebar"));
    c.insert("lighter_background", c.take("surface"));
    c.insert("foreground", c.value("text"));
    c.insert("bright_foreground", c.value("text"));
    c.insert("dark_foreground", c.value("text2"));
    c.insert("red", c.take("danger"));
    // the status hues the derived palette reads (good, warn, info)
    c.insert("green", c.value("success"));
    c.insert("yellow", c.value("warning"));
    c.insert("cyan", c.value("chart2"));
    return c;
}

bool Theme::macLook() {
#if defined(Q_OS_MACOS)
    return true;
#elif defined(Q_OS_WIN)
    // Windows draws the Mac design too; JARVIS_CHAT_LOOK=classic keeps the look it had before (Material).
    return qEnvironmentVariable("JARVIS_CHAT_LOOK") != "classic";
#else
    return false;
#endif
}

QString Theme::monoFamily() const {
#ifdef Q_OS_MACOS
    if (mac())
        return QFontDatabase::hasFamily("SF Mono") ? QStringLiteral("SF Mono") : QStringLiteral("Menlo");
#elif defined(Q_OS_WIN)
    // Windows' own code faces: Cascadia with Windows 11 and Windows Terminal, Consolas everywhere.
    for (const char *family : {"Cascadia Mono", "Cascadia Code", "Consolas"})
        if (QFontDatabase::hasFamily(family))
            return QString::fromLatin1(family);
#endif
    return QFontDatabase::systemFont(QFontDatabase::FixedFont).family();
}

// A token: the Mac palette's own value, or on Linux its Omarchy counterpart.
QString Theme::token(const QString &name) const {
    // The Mac palette (a Mac without Omarchy): its own tokens, and the
    // derived palette's names read from the same palette, untouched.
    if (!m_mac.isEmpty()) {
        if (m_mac.contains(name))
            return m_mac.value(name);
        static const QHash<QString, QString> fromMac{
            {"surface", "lighter_background"}, {"sidebar", "dark_background"}, {"strong", "bright_foreground"},
            {"muted", "text2"}, {"subtle", "text3"}, {"danger", "red"}, {"surface2", "fillSubtle"},
            {"surface3", "fillPressed"}, {"elevated", "popover"}, {"hover", "fillHover"},
            {"accentSoft", "accentSubtle"}, {"accentBorder", "focusRing"}, {"good", "success"},
            {"warn", "warning"}, {"info", "chart2"}};
        if (fromMac.contains(name))
            return m_mac.value(fromMac.value(name));
        if (name == "shadow")
            return m_dark ? "#6B000000" : "#1A000000";
    }
    if (m_tokens.contains(name))
        return m_tokens.value(name);
    // Everywhere else the Mac shell's token names map onto the derived palette,
    // so the Mac look (opt-in on Linux: JARVIS_CHAT_LOOK=mac) follows Omarchy.
    auto tint = [](const QString &color, double a) { return withAlpha(QColor(color), a); };
    auto key = [this](const char *k, const char *fallback) {
        const QString v = m_colors.value(k);
        return v.isEmpty() ? QString(fallback) : v;
    };
    if (name == "canvas")
        return background();
    if (name == "surfaceRaised" || name == "popover")
        return elevated();
    if (name == "composerSurface" || name == "segmentThumb")
        return surface();
    if (name == "codeBackground")
        return surface2();
    if (name == "text")
        return foreground();
    if (name == "text2" || name == "idle")
        return muted();
    if (name == "text3" || name == "text4" || name == "synComment")
        return subtle();
    if (name == "separator" || name == "codeBorder")
        return border();
    if (name == "fillHover" || name == "fillSubtle" || name == "neutralBg")
        return hover();
    if (name == "fillPressed" || name == "fillSelected")
        return selection();
    if (name == "switchOff")
        return borderStrong();
    if (name == "accentSubtle")
        return accentSoft();
    if (name == "accentText" || name == "chart1")
        return accent();
    if (name == "onAccent")
        return accentForeground();
    if (name == "focusRing")
        return tint(accent(), .45);
    if (name == "success" || name == "successText" || name == "synString")
        return good();
    if (name == "successBg")
        return tint(good(), .16);
    if (name == "warning" || name == "warningText" || name == "synNumber")
        return warn();
    if (name == "warningBg")
        return tint(warn(), .16);
    if (name == "onWarning")
        return background();
    if (name == "dangerText")
        return danger();
    if (name == "dangerBg")
        return tint(danger(), .16);
    if (name == "note" || name == "chart3" || name == "synKeyword")
        return key("color5", "#A78BFA");
    if (name == "indigo")
        return key("color4", "#6366F1");
    if (name == "chart2" || name == "synProperty" || name == "synSelector")
        return info();
    return {};
}

Theme::Theme(const QString &directory, QObject *parent, const QString &hyprctl)
    : QObject(parent),
      m_directory(directory.isEmpty() ? QDir::homePath() + "/.local/state/omarchy/current" : directory),
      m_colors(defaults()), m_tokens(derive(defaults(), true)) {
    bool ok = false;
    const double density = qEnvironmentVariable("JARVIS_CHAT_DENSITY").toDouble(&ok);
    m_density = ok && density >= 0.75 && density <= 1.5 ? density : kDensity;
    // No Omarchy on a Mac or on Windows: the system appearance, accent and rounded corners.
    if (macLook())
        m_omarchy = !directory.isEmpty();
    if (!m_omarchy) {
        m_radius = 10;
        m_compact = QSettings().value("density/compact", false).toBool();
        // A new accent colour in System Settings arrives as a palette change.
        if (qApp)
            qApp->installEventFilter(this);
#ifdef JARVIS_MAC_NATIVE
        jarvisMacWatchAccessibility(this, [](QObject *theme) { static_cast<Theme *>(theme)->m_debounce.start(); });
#endif
    }
    // Light or dark mode switched in the system settings.
    connect(QGuiApplication::styleHints(), &QStyleHints::colorSchemeChanged, this, [this] { m_debounce.start(); });
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(80);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_debounce.start(); });
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_debounce.start(); });
    connect(&m_debounce, &QTimer::timeout, this, &Theme::reload);

    // Corners follow Hyprland's effective rounding, which themes and personal
    // overrides can both set, so ask hyprctl rather than reading its config.
    // Without Hyprland the corners stay sharp, like Omarchy's default.
    m_hyprctl = !hyprctl.isEmpty() ? hyprctl
              : directory.isEmpty() && !qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")
                  ? QStandardPaths::findExecutable("hyprctl") : QString();
    m_roundingTimeout.setSingleShot(true);
    m_roundingTimeout.setInterval(500);
    connect(&m_roundingTimeout, &QTimer::timeout, &m_roundingProcess, &QProcess::kill);
    connect(&m_roundingProcess, &QProcess::errorOccurred, this, [this] { m_roundingTimeout.stop(); });
    connect(&m_roundingProcess, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        m_roundingTimeout.stop();
        const auto value = QJsonDocument::fromJson(m_roundingProcess.readAllStandardOutput()).object().value("int");
        if (code != 0 || status != QProcess::NormalExit || !value.isDouble() || value.toInt(-1) < 0)
            return;
        if (value.toInt() != m_radius) {
            m_radius = value.toInt();
            emit changed();
        }
    });
    m_roundingPoll.setInterval(1000);
    connect(&m_roundingPoll, &QTimer::timeout, this, &Theme::refreshRounding);
    if (!m_hyprctl.isEmpty())
        m_roundingPoll.start();
    reload();
}

Theme::~Theme() {
    if (m_roundingProcess.state() != QProcess::NotRunning) {
        m_roundingProcess.kill();
        m_roundingProcess.waitForFinished(1000);
    }
}

void Theme::refreshRounding() {
    if (m_hyprctl.isEmpty() || m_roundingProcess.state() != QProcess::NotRunning)
        return;
    m_roundingProcess.start(m_hyprctl, {"-j", "getoption", "decoration:rounding"});
    m_roundingTimeout.start();
}

QString Theme::readAccent(const QString &path) {
    return readColors(path).value("accent");
}

QHash<QString, QString> Theme::readColors(const QString &path) {
    QHash<QString, QString> colors = defaults();
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return colors;
    const QRegularExpression expression(R"re(^\s*([a-z_]+)\s*=\s*["'](#[0-9a-fA-F]{6})["'])re",
                                        QRegularExpression::MultilineOption);
    auto it = expression.globalMatch(QString::fromUtf8(file.readAll()));
    while (it.hasNext()) {
        const auto match = it.next();
        colors.insert(match.captured(1), match.captured(2));
    }
    return colors;
}

// Black or white, whichever reads on the accent (WCAG relative luminance).
// The Mac palette follows macOS instead: white on the system accent.
QString Theme::accentForeground() const {
    if (m_mac.contains("onAccent"))
        return m_mac.value("onAccent");
    return luminance(QColor(accent())) > .179 ? "black" : "white";
}

bool Theme::eventFilter(QObject *watched, QEvent *event) {
    if (watched == qApp && event->type() == QEvent::ApplicationPaletteChange)
        m_debounce.start();
    return QObject::eventFilter(watched, event);
}

bool Theme::systemPrefersLight() const {
    return QGuiApplication::styleHints()->colorScheme() == Qt::ColorScheme::Light;
}

void Theme::reload() {
    refreshRounding();
    const auto paths = m_watcher.files() + m_watcher.directories();
    if (!paths.isEmpty())
        m_watcher.removePaths(paths);

    const QString colorsFile = m_directory + "/theme/colors.toml";
    if (!m_omarchy || !QFileInfo::exists(colorsFile)) {
        // No Omarchy theme: the system's light or dark mode (dark when the
        // platform doesn't say), watching for Omarchy turning up on Linux.
        auto colors = fallbackColors(!systemPrefersLight());
        if (!m_omarchy) {
            // The Mac palette (SPEC section 2) around the system accent, with
            // Reduce Motion and Increase Contrast from the accessibility settings.
            const QColor accent = QGuiApplication::palette().color(QPalette::Accent);
            bool reduceMotion = qEnvironmentVariable("JARVIS_REDUCE_MOTION") == "1";
            bool highContrast = qEnvironmentVariable("JARVIS_INCREASE_CONTRAST") == "1";
#ifdef JARVIS_MAC_NATIVE
            reduceMotion = reduceMotion || jarvisMacReduceMotion();
            highContrast = highContrast || jarvisMacIncreaseContrast();
#elif defined(Q_OS_WIN)
            // Windows: Settings › Accessibility › Visual effects › Animation effects, and Contrast themes.
            reduceMotion = reduceMotion || WinPlatform::reduceMotion();
            highContrast = highContrast || WinPlatform::highContrast();
#endif
            colors = macColors(!systemPrefersLight(), highContrast, accent);
            const bool changedFlags = reduceMotion != m_reduceMotion || highContrast != m_highContrast;
            m_reduceMotion = reduceMotion;
            m_highContrast = highContrast;
            if (changedFlags && colors == m_colors)
                emit changed();
            apply(colors, colors);
            return;
        }
        if (m_omarchy)
            watchOmarchy();
        apply(colors);
        return;
    }
    watchOmarchy();
    apply(readColors(colorsFile));
}

void Theme::setMacLook(bool on) {
    m_macLook = on;
    // (the Mac look on Linux starts compact; a Mac and Windows keep the default the constructor read)
#if !defined(Q_OS_MACOS) && !defined(Q_OS_WIN)
    if (on)
        m_compact = QSettings().value("density/compact", true).toBool();
#endif
}

void Theme::setCompact(bool compact) {
    if (compact == m_compact)
        return;
    m_compact = compact;
    // Linux always keeps the choice; a Mac and Windows only when they follow the system (no theme folder given).
#if defined(Q_OS_MACOS) || defined(Q_OS_WIN)
    if (!m_omarchy)
#endif
        QSettings().setValue("density/compact", compact);
    emit compactChanged();
}

// The topmost open pop-up in a window's overlay (Esc's target), or null.
static QObject *topPopup(QQuickItem *overlay) {
    if (!overlay)
        return nullptr;
    // The overlay holds each open pop-up's item (its QObject parent is the
    // Popup); the one drawn on top has the highest z, then comes last.
    QObject *top = nullptr;
    qreal topZ = 0;
    for (QQuickItem *child : overlay->childItems()) {
        QObject *popup = child->parent();
        if (!child->isVisible() || !popup || !popup->inherits("QQuickPopup") || popup->inherits("QQuickToolTip"))
            continue;
        // one that is already closing (its exit transition running) doesn't count
        const QObject *exit = popup->property("exit").value<QObject *>();
        if (exit && exit->property("running").toBool())
            continue;
        if (!top || child->z() >= topZ) {
            top = popup;
            topZ = child->z();
        }
    }
    return top;
}

bool Theme::closeTopPopup(QQuickItem *overlay) const {
    QObject *top = topPopup(overlay);
    // Popup.CloseOnEscape is 0x10.
    if (top && (top->property("closePolicy").toInt() & 0x10))
        return QMetaObject::invokeMethod(top, "close");
    return false;
}

bool Theme::modalPopupOpen(QQuickItem *overlay) const {
    QObject *top = topPopup(overlay);
    return top && top->property("modal").toBool();
}

void Theme::apply(const QHash<QString, QString> &colors, const QHash<QString, QString> &tokens) {
    if (colors != m_colors || tokens != m_mac) {
        m_colors = colors;
        m_mac = tokens;
        m_dark = luminance(QColor(m_colors.value("background"))) < .3;
        m_tokens = derive(m_colors, m_dark);
        emit changed();
    }
}

void Theme::watchOmarchy() {
    // A theme switch replaces symlinks and files, so watch the parents too and
    // re-arm after every change. Watching the nearest existing ancestor means
    // installing Omarchy later works without restarting the app.
    QString ancestor = m_directory;
    while (!QFileInfo::exists(ancestor) && ancestor != "/")
        ancestor = QFileInfo(ancestor).absolutePath();
    QStringList candidates{ancestor, QFileInfo(ancestor).absolutePath(), m_directory,
                           m_directory + "/theme", m_directory + "/theme/colors.toml"};
    candidates.removeDuplicates();
    for (const auto &path : candidates)
        if (QFileInfo::exists(path))
            m_watcher.addPath(path);
}
