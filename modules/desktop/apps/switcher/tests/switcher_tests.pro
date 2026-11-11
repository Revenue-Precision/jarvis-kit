QT += core gui quick quickcontrols2 network testlib
CONFIG += c++17 testcase
TARGET = switcher_tests
TEMPLATE = app

INCLUDEPATH += ../src
DEFINES += SRCDIR=\\\"$$PWD\\\"

HEADERS += ../src/hyprland.h ../src/icons.h ../src/preview.h ../src/switcher.h ../src/theme.h ../src/thumbnails.h ../src/translator.h
SOURCES += switcher_tests.cpp ../src/hyprland.cpp ../src/icons.cpp ../src/preview.cpp ../src/switcher.cpp ../src/theme.cpp \
           ../src/thumbnails.cpp ../src/translator.cpp
