#pragma once

#include <QImage>
#include <QObject>
#include <QSize>
#include <QStringList>

struct wl_display;
struct wl_registry;
struct wl_shm;
struct hyprland_toplevel_export_manager_v1;

// Grabs one frame of each window through Hyprland's toplevel export protocol,
// which also reaches windows on hidden workspaces and the scratchpad. It runs
// on a worker thread over its own Wayland connection, so a slow or stuck
// capture never holds up the overlay; previews appear as they arrive.
class Capturer : public QObject {
    Q_OBJECT

public:
    explicit Capturer(QObject *parent = nullptr);
    ~Capturer() override;

    // Wayland's wl_shm formats for 32-bit pixels, as Qt image formats.
    static QImage::Format imageFormat(uint32_t shmFormat);

public slots:
    void capture(const QStringList &addresses, int generation);

signals:
    void captured(const QString &address, const QImage &image, int generation);
    void unavailable(const QString &reason);

private:
    bool connectToCompositor();
    void disconnectFromCompositor();

public:
    // Filled in by the registry listener; public only so the C callbacks reach them.
    wl_shm *m_shm = nullptr;
    hyprland_toplevel_export_manager_v1 *m_manager = nullptr;

private:
    wl_display *m_display = nullptr;
    wl_registry *m_registry = nullptr;
    bool m_reportedUnavailable = false;
};
