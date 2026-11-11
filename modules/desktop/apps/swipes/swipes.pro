QT += core gui qml quick quickcontrols2

CONFIG += c++17 release
TARGET = swipes
TEMPLATE = app

HEADERS += \
    src/actions.h \
    src/backend.h \
    src/cli.h \
    src/gestures.h \
    src/theme.h \
    src/translator.h

SOURCES += \
    src/main.cpp \
    src/actions.cpp \
    src/backend.cpp \
    src/cli.cpp \
    src/gestures.cpp \
    src/theme.cpp \
    src/translator.cpp

RESOURCES += src/resources.qrc
