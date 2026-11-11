#pragma once

#include <QHash>
#include <QImage>
#include <QMutex>
#include <QQuickImageProvider>

// Hands the captured previews to QML as image://thumb/<address>/<generation>.
// The generation only busts Qt's cache between openings; the provider keeps
// just the latest capture of each window.
class ThumbnailProvider : public QQuickImageProvider {
public:
    ThumbnailProvider();

    void set(const QString &address, const QImage &image);
    void clear();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    QMutex m_mutex;
    QHash<QString, QImage> m_images;
};
