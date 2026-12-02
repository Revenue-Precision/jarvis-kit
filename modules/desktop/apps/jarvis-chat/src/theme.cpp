// Theme watching follows Omacut (MIT, David Heinemeier Hansson).
#include "theme.h"

#include <QColor>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QPalette>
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

Theme::Theme(const QString &directory, QObject *parent, const QString &hyprctl)
    : QObject(parent),
      m_directory(directory.isEmpty() ? QDir::homePath() + "/.local/state/omarchy/current" : directory),
      m_colors(defaults()), m_tokens(derive(defaults(), true)) {
    bool ok = false;
    const double density = qEnvironmentVariable("JARVIS_CHAT_DENSITY").toDouble(&ok);
    m_density = ok && density >= 0.75 && density <= 1.5 ? density : kDensity;
#ifdef Q_OS_MACOS
    // No Omarchy on a Mac: the system appearance, accent and rounded corners.
    m_omarchy = !directory.isEmpty();
    if (!m_omarchy)
        m_radius = 10;
#endif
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
QString Theme::accentForeground() const {
    return luminance(QColor(accent())) > .179 ? "black" : "white";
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
#ifdef Q_OS_MACOS
        if (!m_omarchy) {
            const QColor accent = QGuiApplication::palette().color(QPalette::Accent);
            if (accent.isValid())
                colors.insert("accent", accent.name());
        }
#endif
        if (m_omarchy)
            watchOmarchy();
        apply(colors);
        return;
    }
    watchOmarchy();
    apply(readColors(colorsFile));
}

void Theme::apply(const QHash<QString, QString> &colors) {
    if (colors != m_colors) {
        m_colors = colors;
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
