QT += core gui qml quick quickcontrols2 network

CONFIG += c++17 release link_pkgconfig
PKGCONFIG += wayland-client
LIBS += -lLayerShellQtInterface
TARGET = switcher
TEMPLATE = app

HEADERS += \
    src/capturer.h \
    src/hyprland.h \
    src/icons.h \
    src/overlays.h \
    src/preview.h \
    src/switcher.h \
    src/theme.h \
    src/thumbnails.h \
    src/translator.h

SOURCES += \
    src/main.cpp \
    src/capturer.cpp \
    src/hyprland.cpp \
    src/icons.cpp \
    src/overlays.cpp \
    src/preview.cpp \
    src/switcher.cpp \
    src/theme.cpp \
    src/thumbnails.cpp \
    src/translator.cpp

RESOURCES += src/resources.qrc

# Window previews come from Hyprland's toplevel export protocol. The XML is
# vendored in protocols/ (BSD-3-Clause, Vaxry) and turned into C bindings at
# build time, so building doesn't need the hyprland-protocols package.
WAYLAND_PROTOCOLS = protocols/hyprland-toplevel-export-v1.xml

wayland_header.input = WAYLAND_PROTOCOLS
wayland_header.output = ${QMAKE_FILE_BASE}-client-protocol.h
wayland_header.commands = wayland-scanner client-header ${QMAKE_FILE_IN} ${QMAKE_FILE_OUT}
wayland_header.variable_out = GENERATED_FILES
wayland_header.CONFIG += target_predeps no_link

wayland_code.input = WAYLAND_PROTOCOLS
wayland_code.output = ${QMAKE_FILE_BASE}-protocol.c
wayland_code.commands = wayland-scanner private-code ${QMAKE_FILE_IN} ${QMAKE_FILE_OUT}
wayland_code.variable_out = SOURCES
wayland_code.depends = ${QMAKE_FILE_BASE}-client-protocol.h

QMAKE_EXTRA_COMPILERS += wayland_header wayland_code
INCLUDEPATH += $$OUT_PWD
