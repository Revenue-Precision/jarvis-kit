#include "thumbnails.h"

#include <QMutexLocker>

ThumbnailProvider::ThumbnailProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

void ThumbnailProvider::set(const QString &address, const QImage &image) {
    QMutexLocker lock(&m_mutex);
    m_images.insert(address, image);
}

void ThumbnailProvider::clear() {
    QMutexLocker lock(&m_mutex);
    m_images.clear();
}

QImage ThumbnailProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    QImage image;
    {
        QMutexLocker lock(&m_mutex);
        image = m_images.value(id.section('/', 0, 0));
    }
    if (!image.isNull() && requestedSize.isValid() && requestedSize.width() > 0 && requestedSize.height() > 0)
        image = image.scaled(requestedSize, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    if (size)
        *size = image.size();
    return image;
}
