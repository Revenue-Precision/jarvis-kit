#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QtTest>

#include "actions.h"
#include "backend.h"
#include "gestures.h"
#include "theme.h"
#include "translator.h"

class SwipesTests : public QObject {
    Q_OBJECT

private slots:
    void presetsCoverEverySlot()
    {
        for (const auto &name : Gestures::presetNames()) {
            const auto gestures = Gestures::preset(name);
            QCOMPARE(gestures.size(), Gestures::slotNames().size());
            QCOMPARE(Gestures::matchingPreset(gestures), name);
        }
        QCOMPARE(Gestures::preset("windows").value("3-horizontal"), QString("apps"));
        QCOMPARE(Gestures::preset("mac").value("3-horizontal"), QString("desktops"));
    }

    void readDropsUnknownActions()
    {
        QTemporaryDir dir;
        write(dir.filePath("gestures.json"), R"({"3-up": "windows", "3-down": "desktops", "5-up": "menu"})");
        const auto gestures = Gestures::read(dir.filePath("gestures.json"));
        QCOMPARE(gestures.value("3-up"), QString("windows"));
        QCOMPARE(gestures.value("3-down"), QString("none"));  // desktops is horizontal only
        QVERIFY(!gestures.contains("5-up"));
    }

    void luaUsesHyprlandsWorkspaceSwipe()
    {
        auto gestures = Gestures::preset("off");
        gestures["4-horizontal"] = "desktops";
        gestures["3-horizontal"] = "apps";
        gestures["3-up"] = "windows";
        const QString lua = Gestures::lua(gestures);
        QVERIFY(lua.contains(R"(hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" }))"));
        QVERIFY(lua.contains(R"(direction = "left", action = function() hl.exec_cmd("swipes do recent-app") end)"));
        QVERIFY(lua.contains(R"(direction = "right", action = function() hl.exec_cmd("swipes do recent-app") end)"));
        QVERIFY(lua.contains(R"(fingers = 3, direction = "up", action = function() hl.exec_cmd("switcher show") end)"));
        QVERIFY(!lua.contains("\"down\""));
    }

    void enableAddsTheRequireOnce()
    {
        QTemporaryDir dir;
        const auto paths = pathsIn(dir);
        QDir(dir.path()).mkpath("hypr");
        write(paths.hyprland, "require(\"hypr.input\")");
        QVERIFY(!Gestures::included(paths.hyprland));

        QString error;
        QVERIFY2(Gestures::enable(paths, Gestures::preset("mac"), &error), qPrintable(error));
        QVERIFY(Gestures::included(paths.hyprland));
        QVERIFY(QFile::exists(paths.lua));
        QVERIFY(Gestures::enable(paths, Gestures::preset("mac"), &error));
        QCOMPARE(read(paths.hyprland).count("require(\"hypr.swipes\")"), 1);
        QVERIFY(read(paths.hyprland).startsWith("require(\"hypr.input\")\n"));
        QCOMPARE(Gestures::read(paths.settings), Gestures::preset("mac"));
    }

    void backendUndoesAndRedoes()
    {
        QTemporaryDir dir;
        const auto paths = pathsIn(dir);
        Backend backend(paths);
        QCOMPARE(backend.preset(), QString("off"));
        backend.usePreset("windows");
        backend.setAction("3-up", "menu");
        QCOMPARE(backend.preset(), QString());
        QCOMPARE(Gestures::read(paths.settings).value("3-up"), QString("menu"));

        backend.undo();
        QCOMPARE(backend.preset(), QString("windows"));
        backend.undo();
        QCOMPARE(backend.preset(), QString("off"));
        QVERIFY(!backend.canUndo());
        backend.redo();
        QCOMPARE(Gestures::read(paths.settings), Gestures::preset("windows"));

        backend.cycle("3-horizontal", 1);   // apps wraps around to none
        QCOMPARE(backend.gestures().value("3-horizontal").toString(), QString("none"));
        backend.cycle("3-horizontal", -1);
        QCOMPARE(backend.gestures().value("3-horizontal").toString(), QString("apps"));
    }

    void recentAppFocusesThePreviousWindow()
    {
        QTemporaryDir dir;
        const Hyprctl hyprctl = fakeHyprctl(dir, R"([
            {"address": "0xa", "focusHistoryID": 0, "mapped": true, "workspace": {"id": 1, "name": "1"}, "tags": []},
            {"address": "0xb", "focusHistoryID": 1, "mapped": true, "workspace": {"id": 2, "name": "2"}, "tags": []}
        ])");
        QString error;
        QVERIFY2(Actions::recentApp(hyprctl, &error), qPrintable(error));
        const QString log = read(dir.filePath("eval.log"));
        QVERIFY(log.contains(R"(hl.dsp.focus({ window = "address:0xb" }))"));
        QVERIFY(!log.contains("0xa"));
    }

    void showDesktopHidesThenRestores()
    {
        QTemporaryDir dir;
        const Hyprctl hyprctl = fakeHyprctl(dir, R"([
            {"address": "0xa", "focusHistoryID": 0, "mapped": true, "workspace": {"id": 1, "name": "1"}, "tags": []},
            {"address": "0xb", "focusHistoryID": 1, "mapped": true, "workspace": {"id": 1, "name": "1"}, "tags": []},
            {"address": "0xc", "focusHistoryID": 2, "mapped": true, "workspace": {"id": 2, "name": "2"}, "tags": []}
        ])");
        QString error;
        QVERIFY2(Actions::showDesktop(hyprctl, &error), qPrintable(error));
        QString log = read(dir.filePath("eval.log"));
        QVERIFY(log.contains(R"(tag = "+omarchy-minimized-from-1", window = "address:0xa")"));
        QVERIFY(log.contains(R"(workspace = "special:minimized", follow = false, window = "address:0xb")"));
        QVERIFY(!log.contains("0xc"));

        // Nothing left showing: the swipe brings back what it hid, and only that.
        QFile::remove(dir.filePath("eval.log"));
        write(dir.filePath("clients.json"), R"([
            {"address": "0xa", "focusHistoryID": 0, "mapped": true, "workspace": {"id": -98, "name": "special:minimized"}, "tags": ["swipes-desktop*", "omarchy-minimized-from-1*"]},
            {"address": "0xb", "focusHistoryID": 1, "mapped": true, "workspace": {"id": -98, "name": "special:minimized"}, "tags": ["swipes-desktop*", "omarchy-minimized-from-1*"]},
            {"address": "0xd", "focusHistoryID": 3, "mapped": true, "workspace": {"id": -98, "name": "special:minimized"}, "tags": ["omarchy-minimized-from-1*"]}
        ])");
        QVERIFY2(Actions::showDesktop(hyprctl, &error), qPrintable(error));
        log = read(dir.filePath("eval.log"));
        QVERIFY(log.contains(R"(workspace = "1", follow = false, window = "address:0xa")"));
        QVERIFY(log.contains(R"(tag = "-swipes-desktop", window = "address:0xb")"));
        QVERIFY(!log.contains("0xd"));
        // The window that was in front comes back last, and gets the focus.
        QVERIFY(log.indexOf("0xb") < log.indexOf("0xa"));
        QVERIFY(log.trimmed().endsWith(R"(hl.dispatch(hl.dsp.focus({ window = "address:0xa" })))"));
    }

    void themeFallsBack()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QString("black"));
    }

    void themeReadsAccent()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath("theme");
        QFile colors(dir.path() + "/theme/colors.toml");
        QVERIFY(colors.open(QIODevice::WriteOnly));
        colors.write("accent = \"#112233\"\n");
        colors.close();

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#112233"));
        QCOMPARE(theme.accentForeground(), QString("white"));
    }

    void themeFollowsHyprlandRounding()
    {
        QTemporaryDir dir;
        const QString response = dir.filePath("response.json"), command = dir.filePath("hyprctl");
        auto write = [](const QString &path, const QByteArray &data) {
            QFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write(data) == data.size();
        };
        QVERIFY(write(command, "#!/bin/sh\ncat '" + response.toUtf8() + "'\n"));
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        QVERIFY(write(response, "{\"int\":0}"));

        Theme theme(dir.path(), nullptr, command);
        QCOMPARE(theme.radius(), 0);
        QVERIFY(write(response, "{\"int\":6}"));
        QTRY_COMPARE(theme.radius(), 6);
    }

    void translatorFallsBackToEnglish()
    {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "pt-BR\n");
        write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})");
        write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})");

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorPicksPluralForms()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "ru\n");
        write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"}})");
        write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})");

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        QCOMPARE(Translator::pluralCategory("ar", 11), QString("many"));
        QCOMPARE(Translator::pluralCategory("ja", 1), QString("other"));
    }

private:
    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(contents);
    }

    static QString read(const QString &path)
    {
        QFile file(path);
        return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
    }

    static Gestures::Paths pathsIn(const QTemporaryDir &dir)
    {
        return {dir.filePath("swipes/gestures.json"), dir.filePath("hypr/swipes.lua"),
                dir.filePath("hypr/hyprland.lua"), QString()};
    }

    // Answers queries from files in the directory and logs every eval.
    static Hyprctl fakeHyprctl(const QTemporaryDir &dir, const QByteArray &clients)
    {
        write(dir.filePath("clients.json"), clients);
        write(dir.filePath("activeworkspace.json"), R"({"id": 1, "name": "1"})");
        const QString command = dir.filePath("hyprctl");
        write(command, "#!/bin/sh\ncd '" + dir.path().toUtf8() + "'\n"
                       "if [ \"$1\" = -j ]; then cat \"$2.json\"; else printf '%s\\n' \"$2\" >> eval.log; fi\n");
        QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        return Hyprctl(command);
    }
};

QTEST_MAIN(SwipesTests)
#include "swipes_tests.moc"
