QT += core gui network qml quick quickcontrols2

CONFIG += c++17 release
TARGET = jarvis-chat
TEMPLATE = app
VERSION = 0.15.0

HEADERS += \
    src/activity.h \
    src/agymodels.h \
    src/agyusage.h \
    src/backend.h \
    src/connections.h \
    src/models.h \
    src/conversationstore.h \
    src/entrymodel.h \
    src/filepicker.h \
    src/kit.h \
    src/pictures.h \
    src/platform.h \
    src/shots.h \
    src/streamparser.h \
    src/theme.h \
    src/translator.h \
    src/viewrequests.h \
    src/watchdog.h

SOURCES += \
    src/main.cpp \
    src/activity.cpp \
    src/agymodels.cpp \
    src/agyusage.cpp \
    src/backend.cpp \
    src/connections.cpp \
    src/models.cpp \
    src/conversationstore.cpp \
    src/entrymodel.cpp \
    src/kit.cpp \
    src/pictures.cpp \
    src/shots.cpp \
    src/streamparser.cpp \
    src/theme.cpp \
    src/translator.cpp \
    src/viewrequests.cpp \
    src/watchdog.cpp

# File dialogs: the native macOS panel through Qt Widgets there, the desktop
# portal over D-Bus on Linux.
macx {
    QT += widgets
    HEADERS += src/dialogfilepicker.h
    SOURCES += src/dialogfilepicker.cpp
    # Reduce Motion, Increase Contrast and the unified title bar (AppKit).
    OBJECTIVE_SOURCES += src/theme_mac.mm
    LIBS += -framework AppKit
    DEFINES += JARVIS_MAC_NATIVE
    ICON = $$PWD/macos/jarvis-chat.icns
    QMAKE_INFO_PLIST = $$PWD/macos/Info.plist
    QMAKE_TARGET_BUNDLE_PREFIX = com.revenueprecision
    QMAKE_MACOSX_DEPLOYMENT_TARGET = 13.0
} else:win32 {
    # Windows: the file dialog through Qt Widgets (no desktop portal there), the kit's scripts through Git Bash
    # (src/platform_win.cpp), the icon and version in the .exe. bin/build-windows builds and bundles it.
    QT += widgets
    HEADERS += src/dialogfilepicker.h
    SOURCES += src/dialogfilepicker.cpp src/platform_win.cpp
    RC_ICONS = $$PWD/windows/jarvis-chat.ico
    QMAKE_TARGET_PRODUCT = Jarvis Chat
    QMAKE_TARGET_DESCRIPTION = Jarvis Chat
    QMAKE_TARGET_COMPANY = Jarvis
    # One release build, the .exe straight in DESTDIR (bin/build-windows looks for it there).
    CONFIG -= debug_and_release debug_and_release_target
} else {
    QT += dbus
    HEADERS += src/portalfilepicker.h
    SOURCES += src/portalfilepicker.cpp
}

RESOURCES += src/resources.qrc src/logos.qrc
