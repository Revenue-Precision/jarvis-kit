QT += core gui quick quickcontrols2 testlib
CONFIG += c++17 testcase
TARGET = swipes_tests
TEMPLATE = app

INCLUDEPATH += ../src

HEADERS += ../src/actions.h ../src/backend.h ../src/gestures.h ../src/theme.h ../src/translator.h
SOURCES += swipes_tests.cpp ../src/actions.cpp ../src/backend.cpp ../src/gestures.cpp ../src/theme.cpp ../src/translator.cpp
