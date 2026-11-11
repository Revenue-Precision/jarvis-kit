#include "icons.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

IconProvider::IconProvider(const QStringList &applicationDirectories)
    : QQuickImageProvider(QQuickImageProvider::Pixmap), m_directories(applicationDirectories) {
    if (m_directories.isEmpty())
        m_directories = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
}

QString IconProvider::chromiumAppKey(const QString &url) {
    const QUrl parsed(url);
    if (!parsed.isValid() || parsed.host().isEmpty())
        return {};
    QString path = parsed.path();
    if (path.startsWith('/'))
        path.remove(0, 1);
    return (parsed.host() + "__" + path.replace('/', '_')).toLower();
}

void IconProvider::load() {
    m_loaded = true;
    static const QRegularExpression appUrl(R"(--app=["']?([^"'\s]+))");
    // Directories come most important first, so the first entry for a key wins.
    for (const auto &directory : m_directories) {
        const auto entries = QDir(directory).entryInfoList({"*.desktop"}, QDir::Files);
        for (const auto &entry : entries) {
            QFile file(entry.filePath());
            if (!file.open(QIODevice::ReadOnly))
                continue;
            QString icon, wmClass, exec;
            bool inEntry = false;
            while (!file.atEnd()) {
                const QString line = QString::fromUtf8(file.readLine()).trimmed();
                if (line.startsWith('[')) {
                    if (inEntry)
                        break;
                    inEntry = line == "[Desktop Entry]";
                } else if (inEntry && line.startsWith("Icon=")) {
                    icon = line.mid(5);
                } else if (inEntry && line.startsWith("StartupWMClass=")) {
                    wmClass = line.mid(15);
                } else if (inEntry && line.startsWith("Exec=")) {
                    exec = line.mid(5);
                }
            }
            if (icon.isEmpty())
                continue;
            QStringList keys{entry.completeBaseName().toLower()};
            if (!wmClass.isEmpty())
                keys << wmClass.toLower();
            const auto match = appUrl.match(exec);
            if (match.hasMatch())
                keys << "chrome:" + chromiumAppKey(match.captured(1));
            for (const auto &key : keys)
                if (!m_icons.contains(key))
                    m_icons.insert(key, icon);
        }
    }
}

QString IconProvider::iconName(const QString &windowClass) {
    if (!m_loaded)
        load();
    const QString key = windowClass.toLower();
    if (m_icons.contains(key))
        return m_icons.value(key);
    // chrome-discord.com__channels_@me-Default: drop the prefix and profile.
    if (key.startsWith("chrome-") && key.lastIndexOf('-') > 7) {
        const QString app = key.mid(7, key.lastIndexOf('-') - 7);
        if (m_icons.contains("chrome:" + app))
            return m_icons.value("chrome:" + app);
    }
    // Reverse-DNS classes (org.gnome.Nautilus) often match on the last part.
    const QString last = key.section('.', -1);
    if (m_icons.contains(last))
        return m_icons.value(last);
    return windowClass;
}

QPixmap IconProvider::requestPixmap(const QString &id, QSize *size, const QSize &requestedSize) {
    const QSize wanted = requestedSize.isValid() && !requestedSize.isEmpty() ? requestedSize : QSize(64, 64);
    const QString name = iconName(QUrl::fromPercentEncoding(id.toUtf8()));
    QIcon icon = QFileInfo(name).isAbsolute() ? QIcon(name) : QIcon::fromTheme(name);
    if (icon.isNull())
        icon = QIcon::fromTheme(name.toLower());
    if (icon.isNull())
        icon = QIcon::fromTheme("application-x-executable");
    const QPixmap pixmap = icon.pixmap(wanted);
    if (size)
        *size = pixmap.size();
    return pixmap;
}
