#pragma once

#include <QHash>
#include <QQuickImageProvider>

// Finds the icon for a window's class as image://icon/<class>, from the
// installed .desktop files: by file name, by StartupWMClass, and for Omarchy's
// web apps by the Chromium class their --app URL produces.
class IconProvider : public QQuickImageProvider {
public:
    explicit IconProvider(const QStringList &applicationDirectories = {});

    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requestedSize) override;
    QString iconName(const QString &windowClass);

    // Chromium names an --app window chrome-<host>__<path>-<profile>; this is
    // the <host>__<path> part for a URL, lowercased.
    static QString chromiumAppKey(const QString &url);

private:
    void load();

    QStringList m_directories;
    bool m_loaded = false;
    QHash<QString, QString> m_icons;
};
