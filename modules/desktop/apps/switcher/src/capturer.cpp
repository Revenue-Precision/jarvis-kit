#include "capturer.h"
#include "preview.h"

#include <QElapsedTimer>
#include <algorithm>
#include <vector>
#include <QList>
#include <cstring>
#include <memory>
#include <poll.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

#include "hyprland-toplevel-export-v1-client-protocol.h"

// The protocol's second capture request takes a wlr foreign toplevel handle.
// Switcher only uses the first, which takes Hyprland's window address, so an
// empty interface satisfies the generated code without pulling in the wlr
// protocol as well.
extern "C" const struct wl_interface zwlr_foreign_toplevel_handle_v1_interface = {
    "zwlr_foreign_toplevel_handle_v1", 3, 0, nullptr, 0, nullptr};

namespace {

const int CaptureTimeoutMs = 2000;

struct Frame {
    QString address;
    hyprland_toplevel_export_frame_v1 *frame = nullptr;
    uint32_t format = 0, width = 0, height = 0, stride = 0;
    bool haveShmBuffer = false;
    bool yInvert = false;
    enum State { WaitingForBuffer, Copying, Ready, Failed, Delivered } state = WaitingForBuffer;
    wl_buffer *buffer = nullptr;
    void *data = MAP_FAILED;
    size_t size = 0;
    Capturer *capturer = nullptr;

    ~Frame() {
        if (buffer)
            wl_buffer_destroy(buffer);
        if (data != MAP_FAILED)
            munmap(data, size);
        if (frame)
            hyprland_toplevel_export_frame_v1_destroy(frame);
    }

    void allocate() {
        size = size_t(stride) * height;
        const int fd = memfd_create("switcher-frame", MFD_CLOEXEC);
        if (fd < 0 || ftruncate(fd, off_t(size)) != 0) {
            if (fd >= 0)
                close(fd);
            state = Failed;
            return;
        }
        data = mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
        if (data == MAP_FAILED) {
            close(fd);
            state = Failed;
            return;
        }
        wl_shm_pool *pool = wl_shm_create_pool(capturer->m_shm, fd, int32_t(size));
        buffer = wl_shm_pool_create_buffer(pool, 0, int32_t(width), int32_t(height), int32_t(stride), format);
        wl_shm_pool_destroy(pool);
        close(fd);
        hyprland_toplevel_export_frame_v1_copy(frame, buffer, 1);
        state = Copying;
    }
};

void onBuffer(void *data, hyprland_toplevel_export_frame_v1 *, uint32_t format, uint32_t width, uint32_t height,
              uint32_t stride) {
    auto *frame = static_cast<Frame *>(data);
    // Hyprland may offer several shm formats; take the first one Qt can read.
    if (frame->haveShmBuffer || Capturer::imageFormat(format) == QImage::Format_Invalid)
        return;
    frame->haveShmBuffer = true;
    frame->format = format;
    frame->width = width;
    frame->height = height;
    frame->stride = stride;
}
void onDamage(void *, hyprland_toplevel_export_frame_v1 *, uint32_t, uint32_t, uint32_t, uint32_t) {}
void onFlags(void *data, hyprland_toplevel_export_frame_v1 *, uint32_t flags) {
    static_cast<Frame *>(data)->yInvert = flags & HYPRLAND_TOPLEVEL_EXPORT_FRAME_V1_FLAGS_Y_INVERT;
}
void onReady(void *data, hyprland_toplevel_export_frame_v1 *, uint32_t, uint32_t, uint32_t) {
    static_cast<Frame *>(data)->state = Frame::Ready;
}
void onFailed(void *data, hyprland_toplevel_export_frame_v1 *) {
    static_cast<Frame *>(data)->state = Frame::Failed;
}
void onLinuxDmabuf(void *, hyprland_toplevel_export_frame_v1 *, uint32_t, uint32_t, uint32_t) {}
void onBufferDone(void *data, hyprland_toplevel_export_frame_v1 *) {
    auto *frame = static_cast<Frame *>(data);
    if (!frame->haveShmBuffer || frame->width == 0 || frame->height == 0)
        frame->state = Frame::Failed;
    else
        frame->allocate();
}

const hyprland_toplevel_export_frame_v1_listener frameListener = {
    onBuffer, onDamage, onFlags, onReady, onFailed, onLinuxDmabuf, onBufferDone};

void onGlobal(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t) {
    auto *capturer = static_cast<Capturer *>(data);
    if (std::strcmp(interface, wl_shm_interface.name) == 0)
        capturer->m_shm = static_cast<wl_shm *>(wl_registry_bind(registry, name, &wl_shm_interface, 1));
    else if (std::strcmp(interface, hyprland_toplevel_export_manager_v1_interface.name) == 0)
        capturer->m_manager = static_cast<hyprland_toplevel_export_manager_v1 *>(
            wl_registry_bind(registry, name, &hyprland_toplevel_export_manager_v1_interface, 1));
}
void onGlobalRemove(void *, wl_registry *, uint32_t) {}

const wl_registry_listener registryListener = {onGlobal, onGlobalRemove};

}

Capturer::Capturer(QObject *parent) : QObject(parent) {}

Capturer::~Capturer() {
    disconnectFromCompositor();
}

QImage::Format Capturer::imageFormat(uint32_t shmFormat) {
    switch (shmFormat) {
    case WL_SHM_FORMAT_ARGB8888: return QImage::Format_ARGB32_Premultiplied;
    case WL_SHM_FORMAT_XRGB8888: return QImage::Format_RGB32;
    case WL_SHM_FORMAT_ABGR8888: return QImage::Format_RGBA8888_Premultiplied;
    case WL_SHM_FORMAT_XBGR8888: return QImage::Format_RGBX8888;
    default: return QImage::Format_Invalid;
    }
}

bool Capturer::connectToCompositor() {
    if (m_display && wl_display_get_error(m_display) == 0)
        return m_manager && m_shm;
    disconnectFromCompositor();

    m_display = wl_display_connect(nullptr);
    if (!m_display) {
        emit unavailable("no Wayland display");
        return false;
    }
    m_registry = wl_display_get_registry(m_display);
    wl_registry_add_listener(m_registry, &registryListener, this);
    wl_display_roundtrip(m_display);
    if (!m_manager || !m_shm) {
        // Say so once; the overlay keeps showing icons in place of previews.
        if (!m_reportedUnavailable)
            emit unavailable("the compositor doesn't offer hyprland_toplevel_export_manager_v1");
        m_reportedUnavailable = true;
        return false;
    }
    return true;
}

void Capturer::disconnectFromCompositor() {
    if (m_manager)
        hyprland_toplevel_export_manager_v1_destroy(m_manager);
    if (m_shm)
        wl_shm_destroy(m_shm);
    if (m_registry)
        wl_registry_destroy(m_registry);
    if (m_display)
        wl_display_disconnect(m_display);
    m_manager = nullptr;
    m_shm = nullptr;
    m_registry = nullptr;
    m_display = nullptr;
}

void Capturer::capture(const QStringList &addresses, int generation) {
    if (addresses.isEmpty() || !connectToCompositor())
        return;

    // Ask for every window at once and deliver each as it lands, so the
    // previews fill in together rather than one round trip after another.
    std::vector<std::unique_ptr<Frame>> frames;
    for (const auto &address : addresses) {
        bool ok = false;
        const quint64 value = address.toULongLong(&ok, 16);
        if (!ok)
            continue;
        auto frame = std::make_unique<Frame>();
        frame->address = address;
        frame->capturer = this;
        // The protocol's handle is the low 32 bits of the window's address.
        frame->frame = hyprland_toplevel_export_manager_v1_capture_toplevel(m_manager, 0, uint32_t(value));
        hyprland_toplevel_export_frame_v1_add_listener(frame->frame, &frameListener, frame.get());
        frames.push_back(std::move(frame));
    }

    auto pending = [&] {
        return std::any_of(frames.begin(), frames.end(), [](const auto &f) {
            return f->state == Frame::WaitingForBuffer || f->state == Frame::Copying;
        });
    };

    QElapsedTimer timer;
    timer.start();
    while (true) {
        for (auto &frame : frames) {
            if (frame->state != Frame::Ready)
                continue;
            const QImage view(static_cast<const uchar *>(frame->data), int(frame->width), int(frame->height),
                              int(frame->stride), imageFormat(frame->format));
            frame->state = Frame::Delivered;
            emit captured(frame->address, previewImage(view, frame->yInvert), generation);
        }
        if (!pending() || timer.elapsed() > CaptureTimeoutMs)
            break;

        while (wl_display_prepare_read(m_display) != 0)
            wl_display_dispatch_pending(m_display);
        wl_display_flush(m_display);
        pollfd fd{wl_display_get_fd(m_display), POLLIN, 0};
        if (poll(&fd, 1, 50) > 0)
            wl_display_read_events(m_display);
        else
            wl_display_cancel_read(m_display);
        if (wl_display_dispatch_pending(m_display) < 0)
            break;
    }
    frames.clear();
    wl_display_flush(m_display);
}
