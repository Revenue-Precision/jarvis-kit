QT += core gui qml quick quickcontrols2 dbus

CONFIG += c++17 release
TARGET = jarvis-chat
TEMPLATE = app

HEADERS += \
    src/backend.h \
    src/conversationstore.h \
    src/entrymodel.h \
    src/filepicker.h \
    src/portalfilepicker.h \
    src/streamparser.h \
    src/theme.h \
    src/translator.h

SOURCES += \
    src/main.cpp \
    src/backend.cpp \
    src/conversationstore.cpp \
    src/entrymodel.cpp \
    src/portalfilepicker.cpp \
    src/streamparser.cpp \
    src/theme.cpp \
    src/translator.cpp

RESOURCES += src/resources.qrc
