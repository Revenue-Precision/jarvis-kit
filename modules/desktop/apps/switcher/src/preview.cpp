#include "preview.h"

QImage previewImage(const QImage &frame, bool yInvert) {
    QImage image = frame.scaled(frame.size().boundedTo(MaximumPreview), Qt::KeepAspectRatio,
                                Qt::SmoothTransformation);
    // scaled() hands back a shallow copy when the size doesn't change, which
    // would keep pointing at the shared-memory buffer after it's unmapped.
    if (image.constBits() == frame.constBits())
        image = frame.copy();
    if (yInvert)
        image = image.flipped(Qt::Vertical);
    return image;
}
