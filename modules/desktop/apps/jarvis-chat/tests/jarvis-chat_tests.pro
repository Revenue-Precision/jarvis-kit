QT += core gui network quick quickcontrols2 testlib
CONFIG += c++17 testcase
CONFIG -= app_bundle
TARGET = jarvis-chat_tests
TEMPLATE = app

INCLUDEPATH += ../src
DEFINES += FIXTURES=\\\"$$PWD/fixtures\\\"

HEADERS += ../src/agymodels.h ../src/agyusage.h ../src/activity.h ../src/backend.h ../src/connections.h ../src/conversationstore.h ../src/entrymodel.h ../src/filepicker.h ../src/kit.h ../src/models.h \
           ../src/pictures.h ../src/streamparser.h ../src/theme.h ../src/translator.h ../src/viewrequests.h ../src/watchdog.h
SOURCES += jarvis-chat_tests.cpp ../src/agymodels.cpp ../src/agyusage.cpp ../src/activity.cpp ../src/backend.cpp ../src/connections.cpp ../src/conversationstore.cpp ../src/entrymodel.cpp ../src/kit.cpp ../src/models.cpp \
           ../src/pictures.cpp ../src/streamparser.cpp ../src/theme.cpp ../src/translator.cpp ../src/viewrequests.cpp ../src/watchdog.cpp
RESOURCES += ../src/resources.qrc ../src/logos.qrc
