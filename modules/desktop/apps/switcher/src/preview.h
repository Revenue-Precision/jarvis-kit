#pragma once

#include <QImage>
#include <QSize>

// Previews are scaled down on the capture thread, so the GUI thread only ever
// uploads small textures. 960×600 device pixels covers the largest tile on a
// 2× display.
inline constexpr QSize MaximumPreview(960, 600);

// Turns a captured frame into a preview that owns its pixels. The frame
// usually wraps the compositor's shared-memory buffer, which is unmapped as
// soon as the capture finishes, so the preview must never share it.
QImage previewImage(const QImage &frame, bool yInvert);
