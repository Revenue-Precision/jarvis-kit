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
#include <cmath>

namespace {
double luminance(const QColor &c) {
    auto linear = [](double v) { return v <= .04045 ? v / 12.92 : std::pow((v + .055) / 1.055, 2.4); };
    return .2126 * linear(c.redF()) + .7152 * linear(c.greenF()) + .0722 * linear(c.blueF());
}

// A dark, neutral palette for when Omarchy isn't there.
const QHash<QString, QString> &defaults() {
    static const QHash<QString, QString> colors{
        {"accent", "#FFD60A"},           {"background", "#121214"},       {"dark_background", "#0e0e10"},
        {"lighter_background", "#1c1c20"}, {"foreground", "#d4d4d8"},    {"bright_foreground", "#f4f4f5"},
        {"dark_foreground", "#71717a"},  {"selection", "#2a2a30"},        {"red", "#f87171"},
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
    };
    return colors;
}
}

QHash<QString, QString> Theme::fallbackColors(bool dark) {
    return dark ? defaults() : lightDefaults();
}

Theme::Theme(const QString &directory, QObject *parent, const QString &hyprctl)
    : QObject(parent),
      m_directory(directory.isEmpty() ? QDir::homePath() + "/.local/state/omarchy/current" : directory),
      m_colors(defaults()) {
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
        m_dark = luminance(QColor(background())) < .3;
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
