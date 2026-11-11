#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>
#include <sys/mman.h>

#include "hyprland.h"
#include "icons.h"
#include "preview.h"
#include "switcher.h"
#include "theme.h"
#include "thumbnails.h"
#include "translator.h"

namespace {

WindowInfo window(const QString &address, const QString &monitor, int order) {
    WindowInfo info;
    info.address = address;
    info.monitor = monitor;
    info.title = address;
    info.appClass = "app";
    info.workspace = "1";
    info.focusOrder = order;
    return info;
}

// Five windows on DP-1 and two on HDMI-A-1, interleaved by recent use.
QList<WindowInfo> sevenWindows() {
    return {window("0xa0", "DP-1", 0),     window("0xa1", "HDMI-A-1", 1), window("0xa2", "DP-1", 2),
            window("0xa3", "DP-1", 3),     window("0xa4", "DP-1", 4),     window("0xa5", "HDMI-A-1", 5),
            window("0xa6", "DP-1", 6)};
}

}

class SwitcherTests : public QObject {
    Q_OBJECT

private slots:
    void parsesWindowsInRecentOrderOnTheirMonitors()
    {
        const QByteArray monitors = R"([{"id":0,"name":"eDP-1","focused":false},{"id":1,"name":"HDMI-A-1","focused":true}])";
        const QByteArray clients = R"([
            {"address":"0x1","title":"Older","class":"foot","monitor":0,"workspace":{"name":"2"},"focusHistoryID":2,"mapped":true,"hidden":false},
            {"address":"0x2","title":"Now","class":"","initialClass":"chromium","monitor":1,"workspace":{"name":"special:scratchpad"},"focusHistoryID":0,"mapped":true,"hidden":false},
            {"address":"0x3","title":"Tab","class":"foot","monitor":0,"workspace":{"name":"2"},"focusHistoryID":1,"mapped":true,"hidden":true},
            {"address":"0x4","title":"Gone","class":"foot","monitor":0,"workspace":{"name":"2"},"focusHistoryID":3,"mapped":false,"hidden":false},
            {"address":"0x5","title":"Never","class":"foot","monitor":0,"workspace":{"name":"3"},"focusHistoryID":-1,"mapped":true,"hidden":false},
            {"address":"bogus","title":"Bad","class":"foot","monitor":0,"workspace":{"name":"3"},"focusHistoryID":4,"mapped":true,"hidden":false}
        ])";
        const auto windows = Hyprland::parseWindows(clients, monitors);
        QCOMPARE(windows.size(), 3);
        QCOMPARE(windows.at(0).address, QString("0x2"));
        QCOMPARE(windows.at(0).appClass, QString("chromium"));
        QCOMPARE(windows.at(0).monitor, QString("HDMI-A-1"));
        QCOMPARE(windows.at(0).workspace, QString("special:scratchpad"));
        QCOMPARE(windows.at(1).address, QString("0x1"));
        QCOMPARE(windows.at(1).monitor, QString("eDP-1"));
        QCOMPARE(windows.at(2).address, QString("0x5"));
        QCOMPARE(Hyprland::focusedMonitor(monitors), QString("HDMI-A-1"));
    }

    void minimisedWindowsComeBackOnTheirOwnScreen()
    {
        const QByteArray monitors = R"([{"id":0,"name":"eDP-1","focused":false,"activeWorkspace":{"id":1}},
                                        {"id":1,"name":"DP-1","focused":true,"activeWorkspace":{"id":21}}])";
        const QByteArray clients = R"([{"address":"0x1","monitor":0,"workspace":{"name":"special:minimized"}},
                                       {"address":"0x4","monitor":1,"workspace":{"name":"special:minimized"}},
                                       {"address":"0x2","monitor":1,"workspace":{"name":"special:scratchpad"}},
                                       {"address":"0x3","monitor":1,"workspace":{"name":"4"}}])";
        QCOMPARE(Hyprland::restoreWorkspace(clients, monitors, "0x1"), 1);
        QCOMPARE(Hyprland::restoreWorkspace(clients, monitors, "0x4"), 21);
        QCOMPARE(Hyprland::restoreWorkspace(clients, monitors, "0x2"), -1);
        QCOMPARE(Hyprland::restoreWorkspace(clients, monitors, "0x3"), -1);
        QCOMPARE(Hyprland::restoreWorkspace(clients, monitors, "0x9"), -1);
    }

    void rejectsAddressesThatArentHex()
    {
        QVERIFY(Hyprland::isValidAddress("0x5641507f5900"));
        QVERIFY(!Hyprland::isValidAddress("0x12\" }) os.execute(\"x\") --"));
        QVERIFY(!Hyprland::isValidAddress(""));
    }

    void opensOnThePreviousWindow()
    {
        Switcher switcher;
        QSignalSpy captures(&switcher, &Switcher::captureRequested);
        switcher.open(sevenWindows(), "DP-1", "next");
        QVERIFY(switcher.isOpen());
        QVERIFY(!switcher.isSticky());
        QCOMPARE(switcher.selected(), QString("0xa1"));
        QCOMPARE(switcher.keyboardScreen(), QString("DP-1"));
        QCOMPARE(captures.size(), 1);
        QCOMPARE(captures.first().first().toStringList().size(), 7);
    }

    void prevOpensOnTheOldestWindowAndShowStaysOpen()
    {
        Switcher switcher;
        switcher.open(sevenWindows(), "DP-1", "prev");
        QCOMPARE(switcher.selected(), QString("0xa6"));

        Switcher sticky;
        sticky.open(sevenWindows(), "DP-1", "show");
        QVERIFY(sticky.isSticky());
        sticky.altReleased();
        QVERIFY(sticky.isOpen());
    }

    void aSingleWindowSelectsItself()
    {
        Switcher switcher;
        switcher.open({window("0xa0", "DP-1", 0)}, "DP-1", "next");
        QCOMPARE(switcher.selected(), QString("0xa0"));
        switcher.next();
        QCOMPARE(switcher.selected(), QString("0xa0"));
    }

    void noWindowsStaysClosed()
    {
        Switcher switcher;
        switcher.open({}, "DP-1", "next");
        QVERIFY(!switcher.isOpen());
    }

    void nextAndPrevWrapAcrossScreens()
    {
        Switcher switcher;
        switcher.open(sevenWindows(), "DP-1", "next");
        switcher.next();
        QCOMPARE(switcher.selected(), QString("0xa2"));
        for (int i = 0; i < 5; ++i)
            switcher.next();
        QCOMPARE(switcher.selected(), QString("0xa0"));
        switcher.prev();
        QCOMPARE(switcher.selected(), QString("0xa6"));
    }

    void rowsMoveWithinTheSelectedScreen()
    {
        Switcher switcher;
        switcher.open(sevenWindows(), "DP-1", "next");
        // DP-1 shows 0xa0 0xa2 0xa3 in its first row and 0xa4 0xa6 below.
        switcher.setColumns("DP-1", 3);
        switcher.select("0xa3");
        switcher.moveRow(1);
        QCOMPARE(switcher.selected(), QString("0xa6"));
        switcher.moveRow(1);
        QCOMPARE(switcher.selected(), QString("0xa6"));
        // Back up goes to the window directly above, not where Down started.
        switcher.moveRow(-1);
        QCOMPARE(switcher.selected(), QString("0xa2"));
        switcher.moveRow(-1);
        QCOMPARE(switcher.selected(), QString("0xa2"));
        switcher.select("0xa0");
        switcher.moveRow(1);
        QCOMPARE(switcher.selected(), QString("0xa4"));
    }

    void commitFocusesTheSelectionAndCloses()
    {
        Switcher switcher;
        QSignalSpy focus(&switcher, &Switcher::focusRequested);
        switcher.open(sevenWindows(), "DP-1", "next");
        switcher.next();
        switcher.altReleased();
        QVERIFY(!switcher.isOpen());
        QCOMPARE(focus.size(), 1);
        QCOMPARE(focus.first().first().toString(), QString("0xa2"));
    }

    void cancelClosesWithoutFocusing()
    {
        Switcher switcher;
        QSignalSpy focus(&switcher, &Switcher::focusRequested);
        switcher.open(sevenWindows(), "DP-1", "next");
        switcher.cancel();
        QVERIFY(!switcher.isOpen());
        QCOMPARE(focus.size(), 0);
    }

    void previewsFromAnEarlierOpeningAreIgnored()
    {
        ThumbnailProvider thumbnails;
        Switcher switcher(&thumbnails);
        switcher.open(sevenWindows(), "DP-1", "next");
        const int stale = switcher.generation();
        switcher.cancel();
        switcher.open(sevenWindows(), "DP-1", "next");

        QImage image(32, 20, QImage::Format_RGB32);
        image.fill(Qt::red);
        switcher.onCaptured("0xa1", image, stale);
        QVERIFY(switcher.captured().isEmpty());
        switcher.onCaptured("0xa1", image, switcher.generation());
        QCOMPARE(switcher.captured(), QStringList{"0xa1"});

        QSize size;
        QCOMPARE(thumbnails.requestImage("0xa1/" + QString::number(switcher.generation()), &size, {}).size(),
                 QSize(32, 20));
        QCOMPARE(size, QSize(32, 20));
    }

    // Small windows aren't scaled, and a shallow copy of the shared-memory
    // frame crashed the render thread once the buffer was unmapped.
    void previewsOutliveTheCaptureBuffer_data()
    {
        QTest::addColumn<QSize>("frameSize");
        QTest::addColumn<bool>("yInvert");
        QTest::addColumn<QSize>("expected");
        QTest::newRow("small") << QSize(400, 300) << false << QSize(400, 300);
        QTest::newRow("small, inverted") << QSize(400, 300) << true << QSize(400, 300);
        QTest::newRow("exactly the limit") << MaximumPreview << false << MaximumPreview;
        QTest::newRow("large") << QSize(1920, 1200) << false << MaximumPreview;
    }

    void previewsOutliveTheCaptureBuffer()
    {
        QFETCH(QSize, frameSize);
        QFETCH(bool, yInvert);
        QFETCH(QSize, expected);

        const int stride = frameSize.width() * 4;
        const size_t size = size_t(stride) * frameSize.height();
        void *data = mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        QVERIFY(data != MAP_FAILED);
        {
            QImage frame(static_cast<uchar *>(data), frameSize.width(), frameSize.height(), stride,
                         QImage::Format_RGB32);
            frame.fill(Qt::red);
            for (int y = 0; y < 64; ++y)
                for (int x = 0; x < 64; ++x)
                    frame.setPixelColor(x, y, Qt::blue);

            const QImage preview = previewImage(frame, yInvert);
            const auto *bits = preview.constBits();
            const auto *begin = static_cast<const uchar *>(data);
            QVERIFY(bits < begin || bits >= begin + size);
            munmap(data, size);

            QCOMPARE(preview.size(), expected);
            const QPoint corner(0, yInvert ? preview.height() - 1 : 0);
            QCOMPARE(preview.pixelColor(corner), QColor(Qt::blue));
        }
    }

    void captureUnavailableIsReported()
    {
        Switcher switcher;
        switcher.onCaptureUnavailable("test");
        QVERIFY(!switcher.problem().isEmpty());
    }

    void iconsResolveByFileClassAndWebAppUrl()
    {
        QTemporaryDir dir;
        write(dir.path() + "/org.example.Notes.desktop", "[Desktop Entry]\nName=Notes\nIcon=notes-icon\n");
        write(dir.path() + "/Term.desktop", "[Desktop Entry]\nName=Term\nIcon=term-icon\nStartupWMClass=fancyterm\n");
        write(dir.path() + "/Discord.desktop",
              "[Desktop Entry]\nName=Discord\nExec=omarchy-launch-webapp https://discord.com/channels/@me\n"
              "Icon=/icons/Discord.png\n[Desktop Action x]\nIcon=wrong\n");
        write(dir.path() + "/HEY.desktop",
              "[Desktop Entry]\nName=HEY\nExec=chromium --app=\"https://app.hey.com\"\nIcon=hey\n");

        IconProvider icons({dir.path()});
        QCOMPARE(icons.iconName("org.example.Notes"), QString("notes-icon"));
        QCOMPARE(icons.iconName("FancyTerm"), QString("term-icon"));
        QCOMPARE(icons.iconName("chrome-app.hey.com__-Default"), QString("hey"));
        QCOMPARE(icons.iconName("unknown"), QString("unknown"));
        QCOMPARE(IconProvider::chromiumAppKey("https://discord.com/channels/@me"), QString("discord.com__channels_@me"));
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
        write(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\n");
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#112233"));
        QCOMPARE(theme.accentForeground(), QString("white"));
    }

    void themeFollowsHyprlandRoundingWhenAsked()
    {
        QTemporaryDir dir;
        const QString response = dir.filePath("response.json"), command = dir.filePath("hyprctl");
        write(command, "#!/bin/sh\ncat '" + response.toUtf8() + "'\n");
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        write(response, "{\"int\":0}");

        Theme theme(dir.path(), nullptr, command);
        QCOMPARE(theme.radius(), 0);
        write(response, "{\"int\":6}");
        QTRY_VERIFY(([&] { theme.refreshRounding(); return theme.radius() == 6; }()));
    }

    void translatorFallsBackToEnglish()
    {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Next window").isNull());
    }

    void translatorFollowsTheLanguageFile()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "pt-BR\n");
        write(dir.path() + "/pt.json", R"({"Next window": "Janela seguinte", "Release Alt": "Largar Alt"})");
        write(dir.path() + "/pt-BR.json", R"({"Next window": "Próxima janela"})");

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Next window"), QString("Próxima janela"));
        QCOMPARE(translator.translate("Main", "Release Alt"), QString("Largar Alt"));
        QVERIFY(translator.translate("Main", "Close without switching").isNull());
    }

    void shippedCatalogsCoverEveryString()
    {
        Translator english(QString(), ":/missing");
        const QStringList catalogs = QDir(SRCDIR "/../src/i18n").entryList({"*.json"});
        QVERIFY(!catalogs.isEmpty());
        QFile reference(SRCDIR "/../src/i18n/da.json");
        QVERIFY(reference.open(QIODevice::ReadOnly));
        const auto keys = QJsonDocument::fromJson(reference.readAll()).object().keys();
        for (const auto &name : catalogs) {
            QFile file(SRCDIR "/../src/i18n/" + name);
            QVERIFY(file.open(QIODevice::ReadOnly));
            QJsonParseError error;
            const auto object = QJsonDocument::fromJson(file.readAll(), &error).object();
            QVERIFY2(error.error == QJsonParseError::NoError, qPrintable(name));
            for (const auto &key : keys)
                QVERIFY2(!object.value(key).toString().isEmpty(), qPrintable(name + ": " + key));
        }
    }

private:
    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(contents);
    }
};

QTEST_MAIN(SwitcherTests)
#include "switcher_tests.moc"
