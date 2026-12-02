QT += core gui qml quick quickcontrols2

CONFIG += c++17 release
TARGET = jarvis-chat
TEMPLATE = app
VERSION = 0.14.0

HEADERS += \
    src/activity.h \
    src/agymodels.h \
    src/agyusage.h \
    src/backend.h \
    src/connections.h \
    src/conversationstore.h \
    src/entrymodel.h \
    src/filepicker.h \
    src/kit.h \
    src/shots.h \
    src/streamparser.h \
    src/theme.h \
    src/translator.h

SOURCES += \
    src/main.cpp \
    src/activity.cpp \
    src/agymodels.cpp \
    src/agyusage.cpp \
    src/backend.cpp \
    src/connections.cpp \
    src/conversationstore.cpp \
    src/entrymodel.cpp \
    src/kit.cpp \
    src/shots.cpp \
    src/streamparser.cpp \
    src/theme.cpp \
    src/translator.cpp

# File dialogs: the native macOS panel through Qt Widgets there, the desktop
# portal over D-Bus on Linux.
macx {
    QT += widgets
    HEADERS += src/dialogfilepicker.h
    SOURCES += src/dialogfilepicker.cpp
    ICON = $$PWD/macos/jarvis-chat.icns
    QMAKE_INFO_PLIST = $$PWD/macos/Info.plist
    QMAKE_TARGET_BUNDLE_PREFIX = com.revenueprecision
    QMAKE_MACOSX_DEPLOYMENT_TARGET = 13.0
} else {
    QT += dbus
    HEADERS += src/portalfilepicker.h
    SOURCES += src/portalfilepicker.cpp
}

RESOURCES += src/resources.qrc
