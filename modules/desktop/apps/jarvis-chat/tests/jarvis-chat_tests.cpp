#include <QCryptographicHash>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QImage>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQmlPropertyMap>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include "watchdog.h"
#include <QScopeGuard>
#include <QPointer>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtEndian>
#include <QtTest>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlComponent>
#include <QQuickStyle>
#include <memory>
#include <QQuickWindow>

#include "activity.h"
#include "agymodels.h"
#include "agyusage.h"
#include "backend.h"
#include "conversationstore.h"
#include "kit.h"
#include "streamparser.h"
#include "theme.h"
#include "translator.h"
#include "viewrequests.h"

#include <chrono>
#include <cmath>
#include <ctime>
#include <functional>
#include <memory>
#include <thread>
#include <tuple>
#include <vector>
#include "connections.h"
#include "models.h"
#include "pictures.h"

#ifdef Q_OS_UNIX
#include <sys/stat.h>
#include <unistd.h>
#endif

// The fixtures are real `claude -p --output-format stream-json --verbose
// --include-partial-messages` runs, with personal details scrubbed.
static const QString kHiSession = "fc9084c7-5961-44d3-be91-f1b6dcb9c393";

// The timeline and Antigravity's usage, empty, for a test window that doesn't set its own (the Mac shell's rigs):
// the window's HUD, For you and Timeline read them. They live as long as the context.
static void addActivity(QQmlContext *context) {
    if (context->contextProperty("activity").isValid() && !context->contextProperty("activity").isNull())
        return;
    auto *dir = new QTemporaryDir;
    ActivityPaths paths;
    paths.state = dir->filePath("state");
    paths.share = dir->filePath("share");
    paths.briefs = dir->filePath("briefs");
    paths.conversations = dir->filePath("conversations");
    paths.seenFile = dir->filePath("seen.json");
    auto *activity = new Activity(paths, context);
    auto *agyUsage = new AgyUsage(QString(), context);
    PicturesPaths picPaths;
    picPaths.historyFile = dir->filePath("pictures-history.json");
    picPaths.picturesDir = dir->filePath("pictures");
    auto *pictures = new Pictures(picPaths, nullptr, context);
    QObject::connect(context, &QObject::destroyed, [dir] { delete dir; });
    context->setContextProperty("activity", activity);
    context->setContextProperty("agyUsage", agyUsage);
    context->setContextProperty("pictures", pictures);
}

class JarvisChatTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() {
        qputenv("JARVIS_PERMISSION_MODE", "auto");  // never the kit.env of the computer the tests run on
    }

    // ---- The freeze watchdog ----

    void watchdogIsOnWhereItIsSwitchedOn()
    {
        QVERIFY(HangWatchdog::wanted("", "", true));
        QVERIFY(!HangWatchdog::wanted("", "", false));
        QVERIFY(!HangWatchdog::wanted("off", "", true));
        QVERIFY(HangWatchdog::wanted("", "on", false));
        QVERIFY(HangWatchdog::wanted("1", "off", false));      // the environment comes before kit.env
        QVERIFY(!HangWatchdog::wanted("0", "on", true));
        QVERIFY(HangWatchdog::wanted("maybe", "", true));      // a word it doesn't know changes nothing
        QCOMPARE(HangWatchdog::limitMs("", ""), 60000);
        QCOMPARE(HangWatchdog::limitMs("", "120"), 120000);
        QCOMPARE(HangWatchdog::limitMs("30", "120"), 30000);
        QCOMPARE(HangWatchdog::limitMs("2", ""), 60000);       // too short to tell a freeze from a busy moment
    }

    void watchdogStopsRestartingAWindowThatKeepsFreezing()
    {
        const qint64 minute = 60 * 1000, now = 100 * minute;
        QVERIFY(HangWatchdog::mayRestart({}, now));
        QVERIFY(HangWatchdog::mayRestart({now - 2 * minute, now - minute}, now));
        QVERIFY(!HangWatchdog::mayRestart({now - 3 * minute, now - 2 * minute, now - minute}, now));
        QVERIFY(HangWatchdog::mayRestart({now - 40 * minute, now - 30 * minute, now - 20 * minute}, now));
    }

    void watchdogHandsTheOpenChatToTheNextStart()
    {
        QTemporaryDir dir;
        const QString folder = dir.filePath("freezes");
        QVERIFY(!HangWatchdog::takeRestart(folder).happened);
        HangWatchdog::leaveRestart(folder, "20260101-120000-abcd1234");
        const HangWatchdog::Restart restart = HangWatchdog::takeRestart(folder);
        QVERIFY(restart.happened);
        QCOMPARE(restart.conversation, QString("20260101-120000-abcd1234"));
        QVERIFY(!HangWatchdog::takeRestart(folder).happened);   // said once
        HangWatchdog::leaveRestart(folder, "");                   // a new chat was open
        const HangWatchdog::Restart blank = HangWatchdog::takeRestart(folder);
        QVERIFY(blank.happened);
        QVERIFY(blank.conversation.isEmpty());
    }

    void watchdogOpensTheAppAgainTheWayItWasOpened()
    {
        QVERIFY(HangWatchdog::relaunchCommand("").isEmpty());
#ifdef Q_OS_MACOS
        QCOMPARE(HangWatchdog::relaunchCommand("/Applications/Jarvis Chat.app/Contents/MacOS/jarvis-chat"),
                 QStringList({"/usr/bin/open", "-n", "/Applications/Jarvis Chat.app"}));
#endif
        QCOMPARE(HangWatchdog::relaunchCommand("/usr/bin/jarvis-chat"), QStringList({"/usr/bin/jarvis-chat"}));
    }

    void watchdogReportsAFrozenWindowAndNotABusyOne()
    {
        QTemporaryDir dir;
        HangWatchdog::Options options;
        options.directory = dir.filePath("freezes");
        options.probeMs = 40;
        options.limitMs = 500;
        options.sample = false;
        options.act = false;   // the test must not be closed and opened again
        HangWatchdog watchdog(options);
        watchdog.setConversation("20260101-120000-abcd1234");
        watchdog.start();
        // Answering, with short busy moments: nothing to report.
        for (int i = 0; i < 6; ++i) {
            QTest::qWait(60);
            QThread::msleep(120);
        }
        QCOMPARE(watchdog.freezes(), 0);
        QVERIFY(QDir(options.directory).entryList({"freeze-*.txt"}).isEmpty());
        // Stuck for longer than the limit.
        QThread::msleep(1100);
        QTRY_COMPARE_WITH_TIMEOUT(watchdog.freezes(), 1, 2000);
        const QString report = watchdog.lastReport();
        QVERIFY(QFileInfo::exists(report));
        QFile file(report);
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QString text = QString::fromUtf8(file.readAll());
        QVERIFY(text.contains("stopped answering"));
        QVERIFY(text.contains("20260101-120000-abcd1234"));
        QVERIFY(!QFileInfo::exists(options.directory + "/restarted"));   // nothing was restarted
        // Answering again: no second report.
        QTest::qWait(700);
        QCOMPARE(watchdog.freezes(), 1);
    }

    // ---- Stream parser ----

    void parserStreamsTextAndSession()
    {
        StreamParser parser;
        // Odd chunk sizes split lines mid-way, as pipes do.
        const QByteArray data = fixture("say-hi.ndjson");
        QList<ChatEvent> events;
        for (int i = 0; i < data.size(); i += 37)
            events += parser.feed(data.mid(i, 37));
        events += parser.finish();

        QString text, session;
        int results = 0, wholeTexts = 0;
        for (const auto &e : events) {
            if (e.kind == ChatEvent::Session) session = e.text;
            if (e.kind == ChatEvent::TextDelta) text += e.text;
            if (e.kind == ChatEvent::Text) ++wholeTexts;
            if (e.kind == ChatEvent::Result) {
                ++results;
                QVERIFY(!e.failed);
                QCOMPARE(e.text, QString("Hi! What can I help you with today?"));
            }
        }
        QCOMPARE(session, kHiSession);
        QCOMPARE(parser.sessionId(), kHiSession);
        QCOMPARE(text, QString("Hi! What can I help you with today?"));
        // The full "assistant" copy of streamed text must not show twice.
        QCOMPARE(wholeTexts, 0);
        QCOMPARE(results, 1);
        QVERIFY(parser.sawResult());
    }

    void parserReportsToolCallsAndResults()
    {
        StreamParser parser;
        const auto events = parser.feed(fixture("tool-use.ndjson"));
        QStringList started, finished;
        QString text;
        for (const auto &e : events) {
            if (e.kind == ChatEvent::ToolStart) started << e.name + ":" + e.id;
            if (e.kind == ChatEvent::ToolResult) {
                QVERIFY(!e.failed);
                finished << e.id;
            }
            if (e.kind == ChatEvent::TextDelta) text += e.text;
        }
        QCOMPARE(started, QStringList({"Read:toolu_01BFNAR8XP8fQ8HwnU8BcrV6", "Bash:toolu_01KnxstdpPgJhWid4B3KEcCE"}));
        QCOMPARE(finished, QStringList({"toolu_01BFNAR8XP8fQ8HwnU8BcrV6", "toolu_01KnxstdpPgJhWid4B3KEcCE"}));
        QVERIFY(text.startsWith("The file `a.txt` says \"hello\""));

        const ChatEvent read = events.at(indexOf(events, ChatEvent::ToolStart));
        QCOMPARE(describeTool(read.name, read.input, "/srv/demo/Work/demo"), QString("Reading a.txt"));
    }

    void parserReportsAResumeError()
    {
        StreamParser parser;
        const auto events = parser.feed(fixture("resume-error.ndjson"));
        QCOMPARE(events.size(), 1);
        QCOMPARE(events.first().kind, ChatEvent::Result);
        QVERIFY(events.first().failed);
        QCOMPARE(events.first().text,
                 QString("No conversation found with session ID: 00000000-0000-0000-0000-000000000000"));
    }

    void parserHandlesUnstreamedTextErrorsAndHelpers()
    {
        StreamParser parser;
        const QByteArray lines =
            R"({"type":"system","subtype":"init","session_id":"abc"})" "\n"
            R"({"type":"assistant","message":{"id":"m1","content":[{"type":"text","text":"Plain reply"}]}})" "\n"
            R"({"type":"assistant","parent_tool_use_id":"toolu_x","message":{"id":"m2","content":[{"type":"text","text":"helper chatter"}]}})" "\n"
            R"({"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":[{"type":"text","text":"denied"}]}]}})" "\n"
            "not json at all\n"
            R"({"type":"result","subtype":"error_during_execution","is_error":true,"errors":["Credit balance is too low"]})";
        auto events = parser.feed(lines);
        events += parser.finish();  // the last line has no newline
        QCOMPARE(events.size(), 4);
        QCOMPARE(events[0].kind, ChatEvent::Session);
        QCOMPARE(events[1].kind, ChatEvent::Text);
        QCOMPARE(events[1].text, QString("Plain reply"));
        QCOMPARE(events[2].kind, ChatEvent::ToolResult);
        QVERIFY(events[2].failed);
        QCOMPARE(events[2].text, QString("denied"));
        QCOMPARE(events[3].kind, ChatEvent::Result);
        QVERIFY(events[3].failed);
        QCOMPARE(events[3].text, QString("Credit balance is too low"));
    }

    void toolsAreDescribedInPlainWords()
    {
        const QString folder = "/srv/demo/Work";
        QCOMPARE(describeTool("Edit", {{"file_path", "/srv/demo/Work/ProjectX/notes.md"}}, folder),
                 QString("Editing ProjectX/notes.md"));
        QCOMPARE(describeTool("Bash", {{"command", "ls -la"}}, folder), QString("Running a command…"));
        QCOMPARE(describeTool("Bash", {{"command", "ls"}, {"description", "List files"}}, folder),
                 QString("Running a command: List files"));
        QCOMPARE(describeTool("WebSearch", {}, folder), QString("Searching the web…"));
        QCOMPARE(describeTool("mcp__claude_ai_Gmail__search_threads", {}, folder),
                 QString("Using Gmail (search threads)"));
        QCOMPARE(describeTool("Grep", {{"pattern", "x"}}, folder), QString("Searching files…"));
        QCOMPARE(describeToolInput("Bash", {{"command", "ls -la"}}), QString("ls -la"));
        QVERIFY(!describeToolInput("Read", {{"file_path", "/x"}}).contains('{'));
    }

    // ---- Conversation storage ----

    void storeSavesListsAndLoads()
    {
        QTemporaryDir dir;
        ConversationStore store(dir.path() + "/conversations");
        Conversation older{"20260101-000000-aaaaaaaa", "Older", "s1", "/w", 1, 100, {}};
        Conversation newer{"20260102-000000-bbbbbbbb", "Newer", "s2", "/w", 2, 200,
                           QJsonArray{QJsonObject{{"kind", "user"}, {"text", "about invoices"}}}};
        QVERIFY(store.save(older));
        QVERIFY(store.save(newer));

        const auto list = store.list();
        QCOMPARE(list.size(), 2);
        QCOMPARE(list.first().id, newer.id);

        const Conversation loaded = store.load(newer.id);
        QCOMPARE(loaded.title, QString("Newer"));
        QCOMPARE(loaded.sessionId, QString("s2"));
        QCOMPARE(loaded.entries.size(), 1);

        // Saved atomically: only the finished files are left behind.
        QCOMPARE(QDir(dir.path() + "/conversations").entryList(QDir::Files).size(), 2);

        QCOMPARE(store.search("INVOICES").size(), 1);
        QCOMPARE(store.search("older").size(), 1);
        QCOMPARE(store.search("").size(), 2);
        QCOMPARE(store.search("nothing here").size(), 0);

        QVERIFY(store.remove(older.id));
        QCOMPARE(store.list().size(), 1);
    }

    void storeRejectsUnsafeIds()
    {
        QTemporaryDir dir;
        ConversationStore store(dir.path());
        Conversation bad{"../escape", "x", {}, {}, 0, 0, {}};
        QVERIFY(!store.save(bad));
        QVERIFY(store.load("../escape").id.isEmpty());
        QVERIFY(!QFile::exists(dir.path() + "/../escape.json"));
    }

    void titlesComeFromTheFirstMessage()
    {
        QCOMPARE(ConversationStore::titleFrom("\n  What's on my   calendar today?\nmore"),
                 QString("What's on my calendar today?"));
        const QString longTitle = ConversationStore::titleFrom(QString("word ").repeated(30));
        QVERIFY(longTitle.size() <= 61);
        QVERIFY(longTitle.endsWith("…"));
    }

    void parserReadsAntigravity()
    {
        QFile file(FIXTURES "/agy-tool-use.ndjson");
        QVERIFY(file.open(QIODevice::ReadOnly));
        StreamParser parser(StreamParser::Agy);
        QList<ChatEvent> events = parser.feed(file.readAll());
        events += parser.finish();
        QCOMPARE(parser.sessionId(), QString("5d1f0c2a-7b3e-4c1d-9a8e-2f6b1c3d4e5f"));
        QVERIFY(parser.sawResult());
        QCOMPARE(events.first().kind, ChatEvent::Session);

        QStringList tools, results;
        QString text;
        int starts = 0;
        for (const auto &e : events) {
            if (e.kind == ChatEvent::ToolStart) tools << e.name + ":" + e.id;
            if (e.kind == ChatEvent::ToolResult) results << e.id;
            if (e.kind == ChatEvent::TextDelta) text += e.text;
            if (e.kind == ChatEvent::TextStart) ++starts;
        }
        // The run_command step only arrives as DONE; it still gets its line.
        QCOMPARE(tools, QStringList({"read_file:agy-step-2", "run_command:agy-step-3"}));
        QCOMPARE(results, QStringList({"agy-step-2", "agy-step-3"}));
        QCOMPARE(starts, 1);
        QCOMPARE(text, QString("a.txt says `hello`.\n"));
        QCOMPARE(events.last().kind, ChatEvent::Result);
        QVERIFY(!events.last().failed);

        StreamParser failing(StreamParser::Agy);
        const auto failed = failing.parseLine(R"({"event":"result","result":{"status":"ERROR","response":""}})");
        QCOMPARE(failed.size(), 1);
        QVERIFY(failed.first().failed);
        QVERIFY(!failed.first().text.isEmpty());

        QCOMPARE(describeTool("read_file", {{"Path", "/srv/w/a.txt"}}, "/srv/w"), QString("Reading a.txt"));
        QCOMPARE(describeTool("run_command", {{"CommandLine", "ls"}}, "/srv/w"), QString("Running a command: ls"));
    }

    // ---- Timeline, notifications, palette ----

    void timelineReadsWhatJarvisTold()
    {
        const QByteArray tsv =
            "2026-12-01 13:00\tmerged:acme/consultaelpgou#113\tconsultaelpgou #113 merged: llms.txt follows the real change.\n"
            "2026-12-01 12:56\tagent-done:1201-125558-pgou\tConsulta el PGOU agent finished: PR #116 is live.\n"
            "2026-11-30 12:42\tconflict:acme/emily#542:1de5d8c8\temily #542 has conflicts; the emily agent is fixing them.\n"
            "2026-11-30 08:52\trecheck:https://github.com/o/r/pull/155:7\t7-day check on Paywall started (pdm agent).\n"
            "2026-12-01 08:02\tdisk:high\tDisk was 85% full. I cleared caches (0.4 GB); 8 GB free now.\n"
            "2026-11-23 08:34\tautonomy-fail:2026-11-23\tThe weekly report didn't get written; see /srv/x/report.md for why.\n"
            "garbage line\n";
        const QList<QVariantMap> told = Activity::parseTold(tsv);
        QCOMPARE(told.size(), 6);
        QCOMPARE(told[0].value("kind").toString(), QString("merged"));
        QCOMPARE(told[0].value("group").toString(), QString("prs"));
        QCOMPARE(told[0].value("title").toString(), QString("consultaelpgou #113 merged"));
        QCOMPARE(told[0].value("detail").toString(), QString("llms.txt follows the real change."));
        QCOMPARE(told[0].value("action").toMap().value("target").toString(),
                 QString("https://github.com/acme/consultaelpgou/pull/113"));
        QCOMPARE(told[1].value("kind").toString(), QString("run"));
        QCOMPARE(told[1].value("job").toString(), QString("1201-125558-pgou"));
        QCOMPARE(told[2].value("status").toString(), QString("warn"));
        QCOMPARE(told[2].value("action").toMap().value("target").toString(), QString("https://github.com/acme/emily/pull/542"));
        QCOMPARE(told[3].value("action").toMap().value("target").toString(), QString("https://github.com/o/r/pull/155"));
        QCOMPARE(told[4].value("group").toString(), QString("alerts"));
        QCOMPARE(told[4].value("title").toString(), QString("Disk was 85% full."));
        QCOMPARE(told[5].value("status").toString(), QString("bad"));
        QCOMPARE(told[5].value("action").toMap().value("type").toString(), QString("file"));
        QCOMPARE(told[5].value("action").toMap().value("target").toString(), QString("/srv/x/report.md"));
    }

    void timelineReadsJobs()
    {
        const QJsonObject job{
            {"id", "1201-1"}, {"status", "done"}, {"source", "agent"},
            {"task", "Consulta el PGOU: Your PR https://github.com/o/consultaelpgou/pull/116 (Province pages: searcher title, "
                     "capital first) was merged. Once live, run its steps."},
            {"spoken", "PR #116 is live."}, {"started", "2026-12-01T12:55:58Z"}, {"finished", "2026-12-01T12:56:10Z"}};
        const QVariantMap done = Activity::jobEntry(QJsonDocument(job).toJson(), true);
        QCOMPARE(done.value("status").toString(), QString("good"));
        QCOMPARE(done.value("meta").toString(), QString("Consulta el PGOU"));
        // The whole first sentence, colon in brackets and all, with the PR link shortened.
        QCOMPARE(done.value("title").toString(),
                 QString("Your PR consultaelpgou #116 (Province pages: searcher title, capital first) was merged."));
        QCOMPARE(done.value("detail").toString(), QString("PR #116 is live."));
        QCOMPARE(done.value("time").toLongLong(), QDateTime::fromString("2026-12-01T12:56:10Z", Qt::ISODate).toMSecsSinceEpoch());
        QCOMPARE(done.value("action").toMap().value("type").toString(), QString("job"));

        const QVariantMap running = Activity::jobEntry(R"({"id":"1201-2","status":"running","source":"voice","task":"look into the logs","started":"2026-12-01T13:00:00Z"})", false);
        QCOMPARE(running.value("status").toString(), QString("running"));
        QCOMPARE(running.value("meta").toString(), QString("voice"));
        QVERIFY(!running.value("detail").toString().isEmpty());
        QCOMPARE(Activity::jobEntry(R"({"id":"x","status":"lost"})", false).value("status").toString(), QString("bad"));
        QCOMPARE(Activity::jobEntry(R"({"id":"x","status":"cancelled"})", false).value("status").toString(), QString("info"));
        QVERIFY(Activity::jobEntry("{}", false).isEmpty());
        // Titles drop markdown marks and the launcher's preamble.
        const QVariantMap marked = Activity::jobEntry(
            R"({"id":"1202-1","status":"done","task":"Hub: Backlog item from /srv/a/BACKLOG.md (The Hub), started by Kim with one click: **Fix the `repo_pulls` sync for every org.** Then open a PR."})", false);
        QCOMPARE(marked.value("title").toString(), QString("Fix the repo_pulls sync for every org."));
        QCOMPARE(marked.value("meta").toString(), QString("Hub"));
    }

    void timelineGroupsByDayAndFilters()
    {
        auto at = [](const QString &when) { return QDateTime::fromString(when, "yyyy-MM-dd HH:mm").toMSecsSinceEpoch(); };
        const QList<QVariantMap> entries{
            {{"id", "a"}, {"group", "runs"}, {"time", at("2026-12-01 09:00")}, {"title", "Fix the login"}, {"detail", ""}},
            {{"id", "b"}, {"group", "prs"}, {"time", at("2026-12-01 12:00")}, {"title", "emily #5 merged"}, {"detail", "login page"}},
            {{"id", "c"}, {"group", "alerts"}, {"time", at("2026-11-30 18:00")}, {"title", "Disk full"}, {"detail", ""}},
        };
        const QVariantList all = Activity::grouped(entries, "all", "");
        QStringList ids;
        for (const auto &v : all)
            ids << v.toMap().value("id").toString();
        QCOMPARE(ids, QStringList({"day:2026-12-01", "b", "a", "day:2026-11-30", "c"}));
        QVERIFY(all.first().toMap().value("header").toBool());

        const QVariantList prs = Activity::grouped(entries, "prs", "");
        QCOMPARE(prs.size(), 2);
        QCOMPARE(prs.last().toMap().value("id").toString(), QString("b"));

        // Every word must match, in the title or the detail, any case.
        const QVariantList login = Activity::grouped(entries, "all", "LOGIN");
        QCOMPARE(login.size(), 3);
        QCOMPARE(Activity::grouped(entries, "all", "login page").size(), 2);
        QCOMPARE(Activity::grouped(entries, "runs", "disk").size(), 0);
    }

    void notificationsAreWorthIt()
    {
        QVariantMap run{{"id", "job:1"}, {"kind", "run"}, {"status", "running"}, {"title", "Fix it"}, {"meta", "pdm"}};
        QVariantMap started = Activity::notificationFor(run, {});
        QCOMPARE(started.value("kicker").toString(), QString("Run started"));
        QVERIFY(started.value("quiet").toBool());
        run["status"] = "good";
        QVariantMap complete = Activity::notificationFor(run, "running");
        QCOMPARE(complete.value("kicker").toString(), QString("Run complete"));
        QCOMPARE(complete.value("tone").toString(), QString("good"));
        QCOMPARE(complete.value("title").toString(), QString("pdm · Fix it"));
        QVERIFY(!complete.value("quiet").toBool());
        run["status"] = "bad";
        QCOMPARE(Activity::notificationFor(run, "running").value("tone").toString(), QString("bad"));
        QCOMPARE(Activity::notificationFor({{"kind", "merged"}, {"status", "good"}}, {}).value("kicker").toString(), QString("PR merged"));
        QCOMPARE(Activity::notificationFor({{"kind", "alert"}, {"status", "warn"}}, {}).value("tone").toString(), QString("warn"));
        QVERIFY(Activity::notificationFor({{"kind", "rollup"}, {"status", "info"}}, {}).isEmpty());
        QVERIFY(Activity::notificationFor({{"kind", "chat"}, {"status", "info"}}, {}).isEmpty());
    }

    void activityStopsShowingADeadJobAsRunning()
    {
        // The kit's own jarvis-jobs, on a home of its own: one job whose process is gone, one still at work.
        const QString script = QFileInfo(QStringLiteral(FIXTURES) + "/../../../../../core/home/.local/bin/jarvis-jobs").canonicalFilePath();
        if (script.isEmpty() || QStandardPaths::findExecutable("jq").isEmpty())
            QSKIP("needs the kit's jarvis-jobs and jq");
        QTemporaryDir dir;
        ActivityPaths paths;
        paths.state = dir.filePath("state");
        paths.share = dir.filePath(".local/share/jarvis");
        paths.briefs = dir.filePath("briefs");
        paths.conversations = dir.filePath("conversations");
        paths.seenFile = dir.filePath("seen.json");
        paths.jobs = script;
        QProcess gone;
        gone.start("true", QStringList());
        const qint64 pid = gone.processId();
        QVERIFY(gone.waitForFinished());
        const QString iso = QDateTime::currentDateTimeUtc().addSecs(-60).toString(Qt::ISODate);
        for (const QString &id : {QString("1201-a"), QString("1201-b")})
            QDir().mkpath(paths.share + "/jobs/" + id);
        write(paths.share + "/jobs/1201-a/job.json",
              QString(R"({"id":"1201-a","status":"running","task":"shop: Fix it.","started":"%1","pid":%2})").arg(iso).arg(pid).toUtf8());
        write(paths.share + "/jobs/1201-b/job.json",
              QString(R"({"id":"1201-b","status":"running","task":"shop: Build it.","started":"%1"})").arg(iso).toUtf8());

        const QByteArray home = qgetenv("HOME");
        qputenv("HOME", dir.path().toUtf8());
        Activity activity(paths);
        qputenv("HOME", home);
        QCOMPARE(activity.running(), 2);
        QTRY_VERIFY_WITH_TIMEOUT((activity.poll(), activity.running() == 1), 10000);
        QFile file(paths.share + "/jobs/1201-a/job.json");
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QJsonObject job = QJsonDocument::fromJson(file.readAll()).object();
        QCOMPARE(job.value("status").toString(), QString("lost"));
        QVERIFY(QDateTime::fromString(job.value("finished").toString(), Qt::ISODate).isValid());
        QCOMPARE(Activity::jobEntry(QJsonDocument(job).toJson(), false).value("status").toString(), QString("bad"));
    }

    void activityAnnouncesWhatHappensLive()
    {
        QTemporaryDir dir;
        ActivityPaths paths;
        paths.state = dir.filePath("state");
        paths.share = dir.filePath("share");
        paths.briefs = dir.filePath("briefs");
        paths.conversations = dir.filePath("conversations");
        paths.seenFile = dir.filePath("seen.json");
        QDir().mkpath(paths.state);
        QDir().mkpath(paths.share + "/jobs/1201-a");
        const QString now = QDateTime::currentDateTime().toString("yyyy-MM-dd HH:mm");
        const QString iso = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
        write(paths.state + "/told.tsv", QString("%1\tdisk:high\tDisk was 85%% full.\n").arg(now).toUtf8());
        write(paths.share + "/jobs/1201-a/job.json",
              QString(R"({"id":"1201-a","status":"running","task":"pdm: Fix the login.","started":"%1"})").arg(iso).toUtf8());

        Activity activity(paths);
        QSignalSpy toasts(&activity, &Activity::notify);
        QVERIFY(activity.available());
        QCOMPARE(activity.running(), 1);
        // What was there at start is in the centre, but nothing is toasted and
        // (the first time) nothing is unread.
        QVERIFY(!activity.notifications().isEmpty());
        QCOMPARE(activity.unread(), 0);
        QCOMPARE(toasts.count(), 0);

        // The run finishes and Jarvis tells about a merge.
        QTest::qWait(1100);  // a new mtime for job.json
        write(paths.share + "/jobs/1201-a/job.json",
              QString(R"({"id":"1201-a","status":"done","task":"pdm: Fix the login.","spoken":"Fixed.","started":"%1","finished":"%1"})")
                  .arg(iso).toUtf8());
        write(paths.share + "/jobs/1201-a/result.md", "# Report\n\nAll good.");
        QFile told(paths.state + "/told.tsv");
        QVERIFY(told.open(QIODevice::Append));
        told.write(QString("%1\tmerged:o/r#7\tr #7 merged: the login fix.\n%1\tagent-done:1201-a\tpdm agent finished: Fixed.\n")
                       .arg(now).toUtf8());
        told.close();
        activity.poll();

        QStringList kickers;
        for (const auto &args : toasts)
            kickers << args.first().toMap().value("kicker").toString();
        // The finished run is announced once (from its job, not again from the told line).
        QCOMPARE(kickers, QStringList({"Run complete", "PR merged"}));
        QCOMPARE(activity.unread(), 2);
        QCOMPARE(activity.running(), 0);
        QCOMPARE(activity.doneToday(), 1);
        QCOMPARE(activity.jobReport("1201-a"), QString("# Report\n\nAll good."));
        QVERIFY(activity.jobReport("../escape").isEmpty());
        // The timeline has the run (once), the merge and the disk alert.
        QCOMPARE(activity.counts().value("runs").toInt(), 1);
        QCOMPARE(activity.counts().value("prs").toInt(), 1);
        QCOMPARE(activity.counts().value("alerts").toInt(), 1);
        activity.setFilter("prs");
        QCOMPARE(activity.items().size(), 2);  // a day header and the merge

        // Reading them sticks, across a restart.
        activity.markAllRead();
        QCOMPARE(activity.unread(), 0);
        Activity again(paths);
        QCOMPARE(again.unread(), 0);
        QVERIFY(QFile::exists(paths.seenFile));
    }

    void runTitlesSkipTheLaunchersPreamble()
    {
        QCOMPARE(Activity::cleanTask("Backlog item from /srv/a/Work/BACKLOG.md (Atilia), started by Kim with one click: "
                                     "Give the technology pages a descriptive title. Do it end to end."),
                 QString("Give the technology pages a descriptive title. Do it end to end."));
        QCOMPARE(Activity::cleanTask("Daily SEO review (Wednesday 2 December), started automatically by Jarvis. The goal is traffic."),
                 QString("Daily SEO review (Wednesday 2 December). The goal is traffic."));
        QCOMPARE(Activity::cleanTask("Night item, started automatically at 07:00: check the pages"),
                 QString("Night item. check the pages"));
        QCOMPARE(Activity::cleanTask("Fix the login bug, then open a PR."), QString("Fix the login bug, then open a PR."));
    }

    void recapSaysWhatHappenedWhileAway()
    {
        auto e = [](const QString &id, const QString &kind, const QString &status, qint64 time) {
            return QVariantMap{{"id", id}, {"kind", kind}, {"status", status}, {"time", time}, {"title", id}};
        };
        const qint64 since = 1000000;
        const QList<QVariantMap> entries{
            e("old-run", "run", "good", since - 1),        // before: not news
            e("run-ok", "run", "good", since + 10),
            e("run-bad", "run", "bad", since + 5),
            e("merge", "merged", "good", since + 20),
            e("disk", "alert", "warn", since + 30),
            e("chat", "chat", "info", since + 40),         // chats aren't news
            e("rollup", "rollup", "info", since + 50),     // nor roll-ups
            e("going", "run", "running", since - 500),     // running: listed whenever it started
        };
        const QVariantMap r = Activity::recapFor(entries, since, 3);
        QCOMPARE(r.value("total").toInt(), 4);
        QCOMPARE(r.value("done").toInt(), 1);
        QCOMPARE(r.value("failed").toInt(), 1);
        QCOMPARE(r.value("merged").toInt(), 1);
        QCOMPARE(r.value("attention").toInt(), 1);
        QCOMPARE(r.value("running").toList().size(), 1);
        // Failures and warnings first (newest first among them), then the rest, up to the limit.
        const QVariantList items = r.value("items").toList();
        QCOMPARE(items.size(), 3);
        QCOMPARE(items[0].toMap().value("id").toString(), QString("disk"));
        QCOMPARE(items[1].toMap().value("id").toString(), QString("run-bad"));
        QCOMPARE(items[2].toMap().value("id").toString(), QString("merge"));
    }

    void recapGroupsByProject()
    {
        auto e = [](const QString &id, const QString &meta, const QString &kind, const QString &status, qint64 time) {
            return QVariantMap{{"id", id}, {"meta", meta}, {"kind", kind}, {"status", status}, {"time", time}, {"title", id}};
        };
        const qint64 since = 1000;
        const QList<QVariantMap> entries{
            e("hub-1", "The Hub", "run", "good", since + 1),
            e("hub-2", "The Hub", "run", "good", since + 2),
            e("hub-3", "The Hub", "run", "bad", since + 3),
            e("atilia-1", "Atilia", "run", "good", since + 9),
            e("atilia-go", "Atilia", "run", "running", since - 50),
            e("disk", "", "alert", "warn", since + 4),
            e("seen", "Argus", "run", "bad", since + 8),
        };
        const QVariantMap r = Activity::recapFor(entries, since, 6, {"seen"});
        const QVariantList rows = r.value("rows").toList();
        QCOMPARE(rows.size(), 3);  // The Hub, the disk alert, Atilia; Argus was reviewed
        const QVariantMap hub = rows[0].toMap();
        QCOMPARE(hub.value("project").toString(), QString("The Hub"));
        QCOMPARE(hub.value("count").toInt(), 3);
        QCOMPARE(hub.value("done").toInt(), 2);
        QCOMPARE(hub.value("failed").toInt(), 1);
        QCOMPARE(hub.value("status").toString(), QString("bad"));
        QCOMPARE(hub.value("entry").toMap().value("id").toString(), QString("hub-3"));
        QCOMPARE(rows[1].toMap().value("entry").toMap().value("id").toString(), QString("disk"));
        const QVariantMap atilia = rows[2].toMap();
        QCOMPARE(atilia.value("running").toInt(), 1);
        QCOMPARE(atilia.value("done").toInt(), 1);
        QCOMPARE(atilia.value("status").toString(), QString("running"));
        QCOMPARE(r.value("failed").toInt(), 1);  // the reviewed failure doesn't count
    }

    void reviewedIsRemembered()
    {
        QTemporaryDir dir;
        ActivityPaths paths;
        paths.state = dir.filePath("state");
        paths.share = dir.filePath("share");
        paths.briefs = dir.filePath("briefs");
        paths.conversations = dir.filePath("conversations");
        paths.seenFile = dir.filePath("seen.json");
        QDir().mkpath(paths.share + "/jobs/1202-1");
        QFile job(paths.share + "/jobs/1202-1/job.json");
        QVERIFY(job.open(QIODevice::WriteOnly));
        job.write(QString(R"({"id":"1202-1","status":"failed","task":"Fix the thing properly please.","started":"%1","finished":"%1"})")
                      .arg(QDateTime::currentDateTimeUtc().toString(Qt::ISODate)).toUtf8());
        job.close();
        {
            Activity a(paths);
            a.poll();
            QTRY_COMPARE(a.recap().value("failed").toInt(), 1);
            a.setReviewed("job:1202-1", true);
            QCOMPARE(a.recap().value("failed").toInt(), 0);
            QCOMPARE(a.reviewedList(), QStringList({"job:1202-1"}));
        }
        Activity b(paths);
        b.poll();
        QCOMPARE(b.reviewedList(), QStringList({"job:1202-1"}));
        QCOMPARE(b.recap().value("failed").toInt(), 0);
        b.setReviewed("job:1202-1", false);
        QCOMPARE(b.recap().value("failed").toInt(), 1);
    }

    void betterRecordIsCheckedBeforeItIsShown() {
        QVERIFY(Kit::parseBetter("not json").isEmpty());
        QVERIFY(Kit::parseBetter(R"({"projects":[]})").isEmpty());   // no projects: the timeline has no Progress tab
        const QVariantMap b = Kit::parseBetter(
            R"({"at":"2026-01-06 10:00","today":"2026-01-06","people":["Kim"],"projects":[{"title":"no key"},{"key":"one","title":"One","stuck":2,"waiting":1,"today":null,"pushes":[{"name":"Kim","count":3}],"done":["Faster map"],"number":{"label":"Sales","last":4},"days":[{"date":"2026-01-05","status":"shipped"}]}]})");
        const QVariantList projects = b.value("projects").toList();
        QCOMPARE(projects.size(), 1);
        QCOMPARE(projects[0].toMap().value("stuck").toInt(), 2);
        QCOMPARE(projects[0].toMap().value("days").toList().size(), 1);
        QVERIFY(projects[0].toMap().value("today").toMap().isEmpty());
        QCOMPARE(projects[0].toMap().value("number").toMap().value("last").toInt(), 4);
        QCOMPARE(projects[0].toMap().value("pushes").toList().size(), 1);
        QCOMPARE(projects[0].toMap().value("done").toList().size(), 1);
        QCOMPARE(b.value("people").toList().size(), 1);
        // Behind the Progress tab the feed stays whole, so links into it still work.
        const QVariantMap run{{"id", "a"}, {"group", "runs"}, {"time", 1000}};
        QCOMPARE(Activity::grouped({run}, "progress", "").size(), Activity::grouped({run}, "all", "").size());
    }
    void progressIsOrderedByPinsThenSort()
    {
        const QVariantMap better = Kit::parseBetter(R"({"today":"2026-01-08","projects":[
            {"key":"d","title":"delta","owner":"","stuck":4,"better":0,"days":[{"date":"2026-01-07","status":"none"}]},
            {"key":"b","title":"Bravo","owner":"Kim","better":3,"days":[{"date":"2026-01-08","status":"open"},{"date":"2026-01-06","status":"shipped"},{"date":"2026-01-02","status":"better"}]},
            {"key":"a","title":"alpha","owner":"Ana","better":1,"done":["Faster map"],"days":[{"date":"2026-01-02","status":"better"}]},
            {"key":"c","title":"Charlie","owner":"kim","better":3,"days":[{"date":"2026-01-07","status":"better"}]}]})");
        const auto order = [&better](const QStringList &pins, const QString &sort) {
            QString keys;
            for (const QVariant &p : Kit::orderBetter(better, pins, sort))
                keys += p.toMap().value("key").toString();
            return keys;
        };
        // No pins, the default sort: exactly what jarvis-better gave. An unknown sort is the default.
        QCOMPARE(Kit::orderBetter(better, {}, "attention"), better.value("projects").toList());
        QCOMPARE(order({}, "mystery"), QString("dbac"));
        QCOMPARE(order({}, "name"), QString("abcd"));       // capitals don't matter
        QCOMPARE(order({}, "owner"), QString("abcd"));      // no owner last, equals keep their order
        QCOMPARE(order({}, "better"), QString("bcad"));
        QCOMPARE(order({}, "progress"), QString("acbd"));   // merged today counts, "none" and "open" don't
        // Pinned ones first on any sort, sorted among themselves; a project that is gone is no trouble.
        QCOMPARE(order({"c", "a", "gone"}, "attention"), QString("acdb"));
        QCOMPARE(order({"d", "c"}, "name"), QString("cdab"));
        QCOMPARE(order({"d"}, "progress"), QString("dacb"));
        QVERIFY(Kit::orderBetter({}, {"a"}, "name").isEmpty());
    }

    void progressPinsAndSortAreRemembered()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
        {
            Backend b(paths);
            QVERIFY(b.progressPins().isEmpty());
            QCOMPARE(b.progressSort(), QString("attention"));
            QSignalSpy changed(&b, &Backend::progressChanged);
            b.setProgressPinned("one", true);
            b.setProgressPinned("one", true);
            b.setProgressPinned("two", true);
            b.setProgressPinned("one", false);
            b.setProgressSort("name");
            QCOMPARE(changed.size(), 4);
        }
        Backend again(paths);
        QCOMPARE(again.progressPins(), QStringList({"two"}));
        QCOMPARE(again.progressSort(), QString("name"));
        again.setShowPictures(true);   // another setting saved keeps them
        QCOMPARE(Backend(paths).progressPins(), QStringList({"two"}));
    }

    // The real page: P and the pin move a project to the top, and the selected and
    // the opened project stay the same ones when the order changes.
    void progressPinsByKeyAndByMouse()
    {
        QTemporaryDir dir;
        QQuickStyle::setStyle("JarvisStyle");
        const KitPaths paths = kitPaths(dir);
        script(paths.bin + "/jarvis-better",
               "#!/bin/sh\necho '{\"today\":\"2026-01-08\",\"projects\":[{\"key\":\"c\",\"title\":\"Charlie\",\"days\":[]},"
               "{\"key\":\"a\",\"title\":\"Alpha\",\"days\":[]},{\"key\":\"b\",\"title\":\"Bravo\",\"days\":[]}]}'\n");
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, false, theme, backend, kit, connections, translator);
        QVERIFY(window);
        QTRY_VERIFY(!kit.better().isEmpty() && !kit.betterBusy());
        engine.rootContext()->contextProperty("activity").value<QObject *>()->setProperty("filter", "progress");
        QVERIFY(QMetaObject::invokeMethod(window, "showView", Q_ARG(QVariant, QString("timeline"))));
        QQuickItem *page = nullptr;
        const auto find = [&](const QString &name) {
            std::function<QQuickItem *(QQuickItem *)> walk = [&](QQuickItem *item) -> QQuickItem * {
                if (item->objectName() == name)
                    return item;
                for (QQuickItem *child : item->childItems())
                    if (QQuickItem *found = walk(child))
                        return found;
                return nullptr;
            };
            return walk(window->contentItem());
        };
        QTRY_VERIFY((page = find("progressPage")));
        const auto order = [&] {
            QString keys;
            for (const QVariant &p : page->property("projects").toList())
                keys += p.toMap().value("key").toString();
            return keys;
        };
        const auto click = [&](const QString &name) {
            QTest::qWait(100);
            QQuickItem *item = find(name);
            QVERIFY(item);
            QTest::mouseClick(window, Qt::LeftButton, {}, item->mapToScene({item->width() / 2, item->height() / 2}).toPoint());
        };
        page->forceActiveFocus();
        QCOMPARE(order(), QString("cab"));
        QTest::keyClick(window, Qt::Key_P);                       // nothing selected yet
        QVERIFY(backend.progressPins().isEmpty());
        for (int i = 0; i < 3; ++i)
            QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Return);                  // the third, Bravo, opens
        QCOMPARE(page->property("open").toString(), QString("b"));
        QTest::keyClick(window, Qt::Key_P);
        QCOMPARE(order(), QString("bca"));
        QCOMPARE(page->property("current").toInt(), 0);
        QCOMPARE(page->property("open").toString(), QString("b"));
        QTest::keyClick(window, Qt::Key_Down);                    // on from its new place
        QCOMPARE(page->property("selected").toString(), QString("c"));

        // The mouse: the pin neither opens nor selects the line it is on.
        click("pin-b");
        QCOMPARE(order(), QString("cab"));
        QCOMPARE(page->property("open").toString(), QString("b"));
        QCOMPARE(page->property("selected").toString(), QString("c"));
        click("pin-b");                                           // shown on: the line is open
        QCOMPARE(order(), QString("bca"));

        // The sort keeps them too, and leaves ↑/↓ to the lines once its list closes.
        click("progressSort");
        QTest::qWait(250);
        QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(backend.progressSort(), QString("name"));
        QCOMPARE(order(), QString("bac"));
        QCOMPARE(page->property("current").toInt(), 2);
        QCOMPARE(page->property("open").toString(), QString("b"));
        QTest::qWait(250);
        QTest::keyClick(window, Qt::Key_Up);
        QCOMPARE(page->property("selected").toString(), QString("a"));
        QCOMPARE(backend.progressSort(), QString("name"));

        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            // (the week labels while the page finds its width: the days change before their places do; and an
            // open line on its way out, whose project is already gone, as on every refresh of the list)
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle")
                || p.contains("Unable to assign [undefined] to \"x\"")
                || (p.contains("Cannot read property") && p.contains("of undefined"));
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    void loopStatusIsSummedUp()
    {
        QVERIFY(Kit::parseLoop("not json").isEmpty());
        QVERIFY(Kit::parseLoop("{}").isEmpty());
        // Off with no cards: nothing to show.
        const QVariantMap off = Kit::parseLoop(R"({"lane":"loop:alex","enabled":false,"not_now":"","products":{"pgou":{"stages":{},"active":[]}}})");
        QVERIFY(!off.value("shown").toBool());
        QCOMPARE(off.value("state").toString(), QString("off"));
        const QVariantMap on = Kit::parseLoop(
            R"({"lane":"loop:alex","enabled":true,"not_now":"paused: holiday","at":"2026-12-02 15:10",)"
            R"("budget":{"builds":[3,8],"reviews":[5,16]},"running":[{"card":"T26-1"}],)"
            R"("products":{"pgou":{"active":[{"code":"T26-1","title":"Fix","stage":"Building","blocked":false,"pr":""},)"
            R"({"code":"T26-2","title":"Ask","stage":"Building","blocked":true,"pr":"javascript:void"},)"
            R"({"code":"","stage":"Checking"}]},"pdm":{"error":"unreadable"}}})");
        QVERIFY(on.value("shown").toBool());
        QCOMPARE(on.value("state").toString(), QString("paused"));
        QCOMPARE(on.value("builds").toString(), QString("3/8"));
        QCOMPARE(on.value("reviews").toString(), QString("5/16"));
        QCOMPARE(on.value("running").toInt(), 1);
        QCOMPARE(on.value("waiting").toInt(), 1);
        QCOMPARE(on.value("cards").toList().size(), 2);
        QCOMPARE(on.value("counts").toMap().value("Building").toInt(), 2);
        QVERIFY(on.value("cards").toList().at(1).toMap().value("pr").toString().isEmpty());
        QCOMPARE(on.value("hubError").toString(), QString("pdm: unreadable"));

        // Stale, Hub errors, what it did lately and the per-card details.
        const QDateTime later = QDateTime::fromString("2026-12-02 16:00", "yyyy-MM-dd HH:mm");
        const QVariantMap full = Kit::parseLoop(
            R"({"lane":"loop:alex","enabled":true,"not_now":"","at":"2026-12-02 15:10",)"
            R"("last_tick":{"hub_errors":["pgou: timed out"]},)"
            R"("recent":[{"ts":"2026-12-02T14:00:00","card":"T26-1","event":"build_started"},)"
            R"({"ts":"2026-12-02T14:40:00","card":"T26-1","event":"build_finished","outcome":"pr"},)"
            R"({"ts":"2026-12-02T14:41:00","event":"mystery"},)"
            R"({"ts":"2026-12-02T15:05:00","card":"T26-1","event":"stage","to":"PR review"}],)"
            R"("products":{"pgou":{"active":[{"code":"T26-1","title":"Fix","stage":"PR review","blocked":false,)"
            R"("pr":"https://github.com/o/r/pull/1","preview":"http://evil","waiting_on":"fil@example.com","since":"2026-12-02 15:05",)"
            R"("attempts":1,"mine":true},{"code":"T26-3","title":"Big","stage":"Approved","blocked":true,"why":"size","mine":false}]}}})",
            later);
        QVERIFY(full.value("stale").toBool());
        QCOMPARE(full.value("ago").toInt(), 50);
        QCOMPARE(full.value("hubError").toString(), QString("pgou: timed out"));
        const QVariantList recent = full.value("recent").toList();
        QCOMPARE(recent.size(), 3);   // the unknown event is left out
        QCOMPARE(recent.at(0).toMap().value("text").toString(), QString("moved to PR review"));
        QCOMPARE(recent.at(0).toMap().value("time").toString(), QString("15:05"));
        QCOMPARE(recent.at(1).toMap().value("text").toString(), QString("build finished with a pull request"));
        const QVariantMap first = full.value("cards").toList().at(0).toMap();
        QCOMPARE(first.value("waitingOn").toString(), QString("fil"));
        QVERIFY(first.value("preview").toString().isEmpty());
        QCOMPARE(first.value("pr").toString(), QString("https://github.com/o/r/pull/1"));
        QCOMPARE(first.value("since").toString(), QString("2026-12-02 15:05"));
        const QVariantMap second = full.value("cards").toList().at(1).toMap();
        QCOMPARE(second.value("why").toString(), QString("size"));
        QVERIFY(!second.value("mine").toBool());
        QVERIFY(!Kit::parseLoop(R"({"lane":"x","enabled":false,"at":"2020-01-01 00:00"})", later).value("stale").toBool());
    }

    void forYouStepsAreCheckedAndActedOn()
    {
        // Only well-formed ids reach jarvis-human.
        QVERIFY(Kit::validHumanId("t:12"));
        QVERIFY(Kit::validHumanId("r:1202-100000-shop:0a1b2c3d"));
        QVERIFY(Kit::validHumanId("hub:T26-553"));
        QVERIFY(Kit::validHumanId("hub:T26-553:0a1b2c3d"));   // a step copied from a loop card
        QVERIFY(!Kit::validHumanId("hub:T26-553:../x y"));
        QVERIFY(!Kit::validHumanId("r:../x:0a1b2c3d"));
        QVERIFY(!Kit::validHumanId("t:1; rm -rf ~"));
        QVERIFY(!Kit::validHumanId("--all"));
        const QVariantMap parsed = Kit::parseHuman(
            R"({"me":"Sam","hub":"weird","items":[{"uid":"t:1","text":"Buy an adapter","open":true},)"
            R"({"uid":"bad id","text":"x","open":true},{"uid":"hub:T26-7","text":"Sign it","open":false,"done":"2026-12-02 10:00"}]})");
        QCOMPARE(parsed.value("items").toList().size(), 2);
        QCOMPARE(parsed.value("open").toInt(), 1);
        QCOMPARE(parsed.value("hub").toString(), QString("off"));
        QCOMPARE(parsed.value("me").toString(), QString("Sam"));
        QVERIFY(Kit::parseHuman("not json").isEmpty());

        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("human.log");
        script(paths.bin + "/jarvis-human", QString(
            "#!/bin/sh\nprintf '%s|' \"$@\" >> '%1'\necho >> '%1'\n"
            "[ \"$1\" = list ] && echo '{\"me\":\"Sam\",\"hub\":\"ok\",\"items\":[{\"uid\":\"t:1\",\"text\":\"Buy an adapter\",\"open\":true}]}'\n"
            "exit 0\n").arg(log));
        Kit kit(paths);
        QVERIFY(kit.hasHuman());
        kit.loadHuman(true);
        QTRY_COMPARE(kit.humanOpen(), 1);
        QCOMPARE(kit.humanHub(), QString("ok"));
        QCOMPARE(kit.humanName(), QString("Sam"));
        QVERIFY(kit.humanAction("snooze", "t:1", "7"));
        QVERIFY(!kit.humanAction("snooze", "t:1", "soon"));
        QVERIFY(!kit.humanAction("delete", "t:1"));
        QVERIFY(!kit.humanAction("done", "../etc"));
        // An answer goes with done only for a loop card, as one argument, squeezed and capped.
        QVERIFY(!kit.humanAction("done", "t:1", "an answer"));
        QVERIFY(kit.humanAction("done", "hub:T26-5", "  --all\n  use   the  old one "));
        QTRY_VERIFY(readFile(log).contains("done|hub:T26-5|--all use the old one|"));
        // A step from an agent's report takes an answer too: that agent reads it on its next run.
        QVERIFY(kit.humanAction("done", "r:1201-a:0123abcd", " Yes,  both are\ncompany costs "));
        QTRY_VERIFY(readFile(log).contains("done|r:1201-a:0123abcd|Yes, both are company costs|"));
        QVERIFY(kit.addHuman("  Book   the dentist "));
        QVERIFY(!kit.addHuman("   "));
        QTRY_VERIFY(readFile(log).contains("snooze|t:1|7|"));
        QTRY_VERIFY(readFile(log).contains("add|Book the dentist|"));
        QVERIFY(readFile(log).contains("list|--json|--refresh|"));
        QVERIFY(!readFile(log).contains("soon"));
    }

    void dailyQuestionIsAnsweredSkippedOrPutOff()
    {
        const QString today = QDate::currentDate().toString(Qt::ISODate);
        // Only today's, unfinished set is waiting.
        const QByteArray two = QString(R"({"date":"%1","topic":"hobbies","questions":["What do you build?","Where?"],"i":1,"tries":1})").arg(today).toUtf8();
        QVariantMap q = Kit::parseInterview(two, today);
        QVERIFY(q.value("waiting").toBool());
        QCOMPARE(q.value("text").toString(), QString("Where?"));
        QCOMPARE(q.value("number").toInt(), 2);
        QCOMPARE(q.value("count").toInt(), 2);
        QCOMPARE(q.value("topic").toString(), QString("hobbies"));
        QVERIFY(!Kit::parseInterview(two, "2020-01-01").value("asked").toBool());
        q = Kit::parseInterview(QString(R"({"date":"%1","questions":["A?"],"i":0,"closed":true})").arg(today).toUtf8(), today);
        QVERIFY(q.value("asked").toBool());
        QVERIFY(!q.value("waiting").toBool());
        QVERIFY(!Kit::parseInterview(QString(R"({"date":"%1","questions":["A?"],"i":1})").arg(today).toUtf8(), today).value("waiting").toBool());
        QVERIFY(!Kit::parseInterview("nope", today).value("waiting").toBool());

        // The same first words jarvis-personal takes as skip / not now.
        QCOMPARE(Kit::answerIntent("Later this year, a marathon"), QString("stop"));
        QCOMPARE(Kit::answerIntent("  not now"), QString("stop"));
        QCOMPARE(Kit::answerIntent("Don't know"), QString("skip"));
        QCOMPARE(Kit::answerIntent("Next spring"), QString("skip"));
        QCOMPARE(Kit::answerIntent("Nextcloud, mostly"), QString());
        QCOMPARE(Kit::answerIntent("Woodwork in the garage"), QString());

        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("personal.log");
        script(paths.bin + "/jarvis-personal", QString(
            "#!/bin/sh\nprintf '%s|' \"$@\" >> '%1'\necho >> '%1'\necho 'Noted.'\nexit 0\n").arg(log));
        Kit off(paths);
        QVERIFY(!off.hasInterview());   // installed, but not switched on
        QDir().mkpath(paths.config + "/personal");
        write(paths.config + "/personal/settings.env", "JARVIS_PERSONAL=\"dates interview\"  # on\n");
        QDir().mkpath(paths.personal);
        write(paths.personal + "/interview.json", two);

        Kit kit(paths);
        QVERIFY(kit.hasInterview());
        kit.loadQuestion();
        QVERIFY(kit.question().value("waiting").toBool());
        QVERIFY(!kit.askQuestionNow());                         // already asked today
        QVERIFY(!kit.answerQuestion("   "));
        QVERIFY(!kit.answerQuestion("Later, maybe a shed"));    // would be read as Not now
        QSignalSpy answered(&kit, &Kit::questionAnswered);
        QVERIFY(kit.answerQuestion("  In the   garage "));
        QVERIFY(!kit.skipQuestion());                           // one at a time
        QTRY_COMPARE(answered.size(), 1);
        QCOMPARE(answered.first().first().toString(), QString("Noted."));
        QVERIFY(kit.skipQuestion());
        QTRY_VERIFY(!kit.questionBusy());
        QVERIFY(kit.notNowQuestion());
        QTRY_VERIFY(!kit.questionBusy());
        const QString calls = QString::fromUtf8(readFile(log));
        QVERIFY(calls.contains("answer|In the garage|"));
        QVERIFY(calls.contains("answer|skip|"));
        QVERIFY(calls.contains("answer|not now|"));
        QVERIFY(!calls.contains("Later"));

        // Nothing asked yet: Ask now runs the interview and reads it back.
        QFile::remove(paths.personal + "/interview.json");
        script(paths.bin + "/jarvis-personal", QString(
            "#!/bin/sh\nprintf '%s|' \"$@\" >> '%1'\necho >> '%1'\n"
            "[ \"$1\" = interview ] && printf '{\"date\":\"%2\",\"topic\":\"food\",\"questions\":[\"Favourite soup?\"],\"i\":0}' > '%3'\n"
            "exit 0\n").arg(log, today, paths.personal + "/interview.json"));
        kit.loadQuestion();
        QVERIFY(!kit.question().value("asked").toBool());
        QVERIFY(kit.askQuestionNow());
        QTRY_VERIFY(kit.question().value("waiting").toBool());
        QCOMPARE(kit.question().value("text").toString(), QString("Favourite soup?"));
        QVERIFY(readFile(log).contains("interview|\n"));
    }

    void failedRunsRestartTheWayTheyStarted()
    {
        const QVariantList agents = Kit::parseAgents(R"({"atilia":{"title":"Atilia","repo":"~/Work/atilia","session":"s"}})");
        const QString jobs = "/srv/a/.local/share/jarvis/jobs";
        // An agent's run goes back to the agent, without the "Title: " jarvis-agent added.
        QVariantMap plan = Kit::retryPlan(
            R"({"id":"1202-122518-atilia","status":"failed","source":"agent","cwd":"/srv/a/Work/atilia","task":"Atilia: Give the pages titles."})",
            agents, jobs);
        QCOMPARE(plan.value("program").toString(), QString("jarvis-agent"));
        QCOMPARE(plan.value("args").toStringList(), QStringList({"run", "atilia", "Give the pages titles."}));
        // A code job keeps its folder; a research job that ran in its own job folder doesn't need one.
        plan = Kit::retryPlan(R"({"id":"1202-1-77","status":"done","source":"voice","cwd":"/srv/a/Work/shop","task":"fix it"})", agents, jobs);
        QCOMPARE(plan.value("program").toString(), QString("jarvis-do"));
        QCOMPARE(plan.value("args").toStringList(), QStringList({"--cwd", "/srv/a/Work/shop", "--source", "retry", "fix it"}));
        plan = Kit::retryPlan(QString(R"({"id":"1202-1-78","status":"failed","cwd":"%1/1202-1-78","task":"look it up"})").arg(jobs).toUtf8(), agents, jobs);
        QCOMPARE(plan.value("args").toStringList(), QStringList({"--source", "retry", "look it up"}));
        // Still running, an unknown agent, or nothing to run: no plan.
        QVERIFY(Kit::retryPlan(R"({"id":"1","status":"running","task":"x"})", agents, jobs).isEmpty());
        QVERIFY(Kit::retryPlan(R"({"id":"1202-1-ghost","status":"failed","source":"agent","task":"Ghost: x"})", agents, jobs).isEmpty());
        QVERIFY(Kit::retryPlan("{}", agents, jobs).isEmpty());

        QCOMPARE(Kit::findPrUrl("Opened https://github.com/Org/rp-builder/pull/502 (stacked on #501)."),
                 QString("https://github.com/Org/rp-builder/pull/502"));
        QVERIFY(Kit::findPrUrl("See https://github.com/Org/repo/issues/4").isEmpty());

        // retryJob runs the plan with the real script, once.
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("agent.log");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agent", QString("#!/bin/sh\nprintf '%s|' \"$@\" >> '%1'\necho >> '%1'\n").arg(log));
        QDir().mkpath(paths.config);
        QFile cfg(paths.config + "/agents.json");
        QVERIFY(cfg.open(QIODevice::WriteOnly));
        cfg.write(R"({"atilia":{"title":"Atilia","repo":"~/Work/atilia","session":"s"}})");
        cfg.close();
        QDir().mkpath(paths.share + "/jobs/1202-122518-atilia");
        QFile jobFile(paths.share + "/jobs/1202-122518-atilia/job.json");
        QVERIFY(jobFile.open(QIODevice::WriteOnly));
        jobFile.write("{\"id\":\"1202-122518-atilia\",\"status\":\"failed\",\"source\":\"agent\",\"task\":\"Atilia: Give the pages titles; it's \\\"fine\\\".\"}");
        jobFile.close();
        QFile report(paths.share + "/jobs/1202-122518-atilia/result.md");
        QVERIFY(report.open(QIODevice::WriteOnly));
        report.write("Opened https://github.com/Org/atilia/pull/23 for review.\n");
        report.close();
        Kit kit(paths);
        QCOMPARE(kit.jobPrUrl("1202-122518-atilia"), QString("https://github.com/Org/atilia/pull/23"));
        QVERIFY(kit.jobPrUrl("../etc").isEmpty());
        QVERIFY(kit.retryJob("1202-122518-atilia"));
        QVERIFY(!kit.retryJob("1202-122518-atilia"));  // once per session
        QVERIFY(!kit.retryJob("../x"));
        QCOMPARE(kit.retried(), QStringList({"1202-122518-atilia"}));
        QTRY_COMPARE(QString::fromUtf8(readFile(log)).trimmed(), QString("run|atilia|Give the pages titles; it's \"fine\".|"));
    }

    void recapStartsWhereTheLastVisitEnded()
    {
        QTemporaryDir dir;
        ActivityPaths paths;
        paths.state = dir.filePath("state");
        paths.share = dir.filePath("share");
        paths.briefs = dir.filePath("briefs");
        paths.conversations = dir.filePath("conversations");
        paths.seenFile = dir.filePath("seen.json");
        const qint64 before = QDateTime::currentMSecsSinceEpoch();
        {
            // The first time: the last day.
            Activity first(paths);
            const qint64 since = first.recap().value("since").toLongLong();
            QVERIFY(qAbs(before - 24 * 3600 * 1000LL - since) < 5000);
            first.markVisited();
        }
        // The next start picks up where the last visit ended, and "Got it" resets it.
        Activity second(paths);
        const qint64 since = second.recap().value("since").toLongLong();
        QVERIFY(since >= before);
        QTest::qWait(5);
        second.dismissRecap();
        QVERIFY(second.recap().value("since").toLongLong() > since);
    }

    void paletteMatchesLoosely()
    {
        QVERIFY(Activity::fuzzyScore("tl", "Go to Timeline") >= 0);
        QCOMPARE(Activity::fuzzyScore("xyz", "Go to Timeline"), -1);
        QCOMPARE(Activity::fuzzyScore("", "anything"), 0);
        // Word starts and whole words beat scattered letters.
        QVERIFY(Activity::fuzzyScore("time", "Go to Timeline") > Activity::fuzzyScore("time", "Turn off the wake word"));
        QVERIFY(Activity::fuzzyScore("opus", "Model: Opus 5.5") > Activity::fuzzyScore("opus", "Open agent: Consulta o PDM (via Uber Sync)"));

        Activity activity(ActivityPaths{});
        const QVariantList entries{
            QVariantMap{{"label", "Go to Timeline"}, {"index", 0}},
            QVariantMap{{"label", "Model: Opus 5.5"}, {"index", 1}},
            QVariantMap{{"label", "Settings"}, {"hint", "Ctrl+,"}, {"index", 2}},
        };
        QCOMPARE(activity.rank(entries, "", 10).size(), 3);
        const QVariantList found = activity.rank(entries, "opus", 10);
        QCOMPARE(found.size(), 1);
        QCOMPARE(found.first().toMap().value("index").toInt(), 1);
        QCOMPARE(activity.rank(entries, "set", 10).first().toMap().value("index").toInt(), 2);
    }

    void snippetsArePlainText()
    {
        QCOMPARE(Activity::plainSnippet("# Title\n\n- **Bold** and `code` with [a link](https://x)\n"),
                 QString("Bold and code with a link"));
        const QString longText = Activity::plainSnippet(QString("word ").repeated(100), 40);
        QVERIFY(longText.size() <= 41);
        QVERIFY(longText.endsWith("…"));
    }

    // The whole window, driven from the keyboard alone: views by number, the
    // timeline's Enter, Esc backing out one step at a time, the palette and
    // the notification centre.
    void keyboardFlowWorksWithoutTheMouse()
    {
        QTemporaryDir dir;
        QQuickStyle::setStyle("JarvisStyle");  // the app's: Material plus its own tooltips
        const BackendPaths backendPaths = fakePaths(dir, "#!/bin/sh\ncat > /dev/null\n");
        ActivityPaths activityPaths;
        activityPaths.state = dir.filePath("state");
        activityPaths.share = dir.filePath("share");
        activityPaths.briefs = dir.filePath("briefs");
        activityPaths.conversations = backendPaths.dataDirectory + "/conversations";
        activityPaths.seenFile = dir.filePath("seen.json");
        QDir().mkpath(activityPaths.share + "/jobs/1201-a");
        const QString iso = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
        write(activityPaths.share + "/jobs/1201-a/job.json",
              QString(R"({"id":"1201-a","status":"done","task":"pdm: Fix the login.","spoken":"Fixed.","started":"%1","finished":"%1"})")
                  .arg(iso).toUtf8());
        write(activityPaths.share + "/jobs/1201-a/result.md", "# Report\n\nAll good.");

        Translator translator(dir.filePath("no-language"));
        Theme theme(dir.filePath("no-theme"));
        Backend backend(backendPaths);
        const KitPaths keyboardKit = kitPaths(dir);
        const QString humanLog = dir.filePath("human.log");
        script(keyboardKit.bin + "/jarvis-human", QString(
            "#!/bin/sh\necho \"$*\" >> '%1'\n"
            "[ \"$1\" = list ] && echo '{\"me\":\"Sam\",\"hub\":\"off\",\"open\":1,\"items\":["
            "{\"uid\":\"r:1201-a:0123abcd\",\"text\":\"Merge release PR #46\",\"source\":\"report\",\"kind\":\"step\","
            "\"project\":\"pdm\",\"ref\":\"1201-a\",\"url\":\"\",\"report\":\"\",\"added\":\"2026-12-02 10:00\",\"done\":\"\","
            "\"snooze\":\"\",\"open\":true}]}'\nexit 0\n").arg(humanLog));
        Kit kit(keyboardKit);
        Connections connections(connectionPaths(dir));
        Activity activity(activityPaths);
        AgyUsage agyUsage{QString()};  // no agy: no Usage view without the kit
        QQmlApplicationEngine engine;
        engine.addImportPath("qrc:/");
        auto *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("agyUsage", &agyUsage);
        context->setContextProperty("connections", &connections);
        context->setContextProperty("activity", &activity);
        context->setContextProperty("mod", QStringLiteral("Ctrl+"));
        context->setContextProperty("isMac", false);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        engine.load(QUrl("qrc:/Main.qml"));
        QCOMPARE(engine.rootObjects().size(), 1);
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->show();
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QObject *inspector = window->findChild<QObject *>("inspector");
        QObject *palette = window->findChild<QObject *>("palette");
        QObject *notifications = window->findChild<QObject *>("notifications");
        QVERIFY(inspector && palette && notifications);
        auto view = [&] { return window->property("view").toString(); };
        // Without the kit the rail is: chat, timeline, commands, connections, guide;
        // with jarvis-human, For you comes third, with its open count.
        QCOMPARE(window->property("viewOrder").toStringList(),
                 QStringList({"chat", "timeline", "foryou", "commands", "connections", "guide"}));
        QTRY_COMPARE(kit.humanOpen(), 1);

        // Ctrl+2: the timeline, with the newest entry ready; Enter opens its report
        // in the inspector beside the list.
        QTest::keyClick(window, Qt::Key_2, Qt::ControlModifier);
        QTRY_COMPARE(view(), QString("timeline"));
        QTest::qWait(50);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_VERIFY(inspector->property("opened").toBool());
        QVERIFY(inspector->property("markdown").toString().contains("All good."));
        // Esc closes the inspector, then goes back to the chat.
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!inspector->property("opened").toBool());
        QCOMPARE(view(), QString("timeline"));
        // Not typing: a plain digit switches views too.
        QTest::keyClick(window, Qt::Key_5);
        QTRY_COMPARE(view(), QString("connections"));
        // For you lists the step; done goes to jarvis-human with its id.
        QTest::keyClick(window, Qt::Key_3);
        QTRY_COMPARE(view(), QString("foryou"));
        QVERIFY(kit.humanAction("done", "r:1201-a:0123abcd"));
        QCOMPARE(kit.humanOpen(), 0);  // straight away, before the list is read again
        QTRY_VERIFY(readFile(humanLog).contains("done r:1201-a:0123abcd"));
        QTRY_COMPARE(kit.humanOpen(), 1);  // the fake list still says open: the list read back has the final word
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_COMPARE(view(), QString("chat"));
        // Typing in the message box, a digit is just text.
        QTest::keyClick(window, Qt::Key_3);
        QTest::qWait(50);
        QCOMPARE(view(), QString("chat"));

        // Ctrl+P opens on a start page (grouped, not every command).
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier);
        QTRY_VERIFY(palette->property("opened").toBool());
        QVERIFY(palette->property("browsing").toBool());
        QVERIFY(palette->property("shownCount").toInt() > 3);
        // Text nothing matches still offers rows: ask Jarvis, add it to For you.
        for (const char c : QByteArray("zqxjv"))
            QTest::keyClick(window, c);
        QTRY_COMPARE(palette->property("shownCount").toInt(), 2);  // ask Jarvis, or add it to For you
        QVERIFY(!palette->property("browsing").toBool());
        for (int i = 0; i < 5; ++i)
            QTest::keyClick(window, Qt::Key_Backspace);
        QTRY_VERIFY(palette->property("browsing").toBool());

        // A few letters, Enter.
        for (const char c : QByteArray("guide"))
            QTest::keyClick(window, c);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(view(), QString("guide"));
        QTRY_VERIFY(!palette->property("opened").toBool());

        // Ctrl+J opens the notifications; Esc closes them first, then leaves the view.
        QTest::keyClick(window, Qt::Key_J, Qt::ControlModifier);
        QTRY_VERIFY(notifications->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!notifications->property("opened").toBool());
        QCOMPARE(view(), QString("guide"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_COMPARE(view(), QString("chat"));

        // Tooltips come from the app's style (quiet, elevated), not Material's.
        QQmlComponent tip(&engine);
        tip.setData("import QtQuick.Controls\nToolTip { text: \"Hi\" }", QUrl());
        std::unique_ptr<QObject> tooltip(tip.create(engine.rootContext()));
        QVERIFY2(tooltip, qPrintable(tip.errorString()));
        QCOMPARE(tooltip->property("maxWidth").toReal(), 320.0);

        // The inspector marks a run reviewed, and the recap forgets it.
        QMetaObject::invokeMethod(window, "openEntry", Q_ARG(QVariant, QVariant(activity.entry("job:1201-a"))));
        QTRY_VERIFY(inspector->property("opened").toBool());
        QVERIFY(inspector->property("canReview").toBool());
        QVERIFY(!inspector->property("canRestart").toBool());  // it finished fine
        QMetaObject::invokeMethod(inspector, "toggleReviewed");
        QCOMPARE(activity.reviewedList(), QStringList({"job:1201-a"}));
        QVERIFY(inspector->property("reviewed").toBool());
        QMetaObject::invokeMethod(inspector, "close");

        // A narrow window folds the chat list away (Ctrl+B still shows it)
        // and floats the inspector over the content.
        window->resize(1200, 800);
        QTRY_VERIFY(!window->property("compact").toBool());
        QVERIFY(window->property("sidebarVisible").toBool());
        window->resize(800, 700);
        QTRY_VERIFY(window->property("compact").toBool());
        QVERIFY(!window->property("sidebarVisible").toBool());
        QVERIFY(inspector->property("floating").toBool());
        QTest::keyClick(window, Qt::Key_B, Qt::ControlModifier);
        QTRY_VERIFY(window->property("sidebarVisible").toBool());
    }

    // ---- Session ids ----

    void argumentsResumeTheSession()
    {
        const QStringList fresh = Backend::claudeArguments({});
        QVERIFY(fresh.contains("-p"));
        QVERIFY(fresh.contains("stream-json"));
        QVERIFY(fresh.contains("--verbose"));
        // JARVIS_PERMISSION_MODE picks the mode; anything it doesn't know is auto, as without it.
        const auto mode = [] { const auto a = Backend::claudeArguments("s"); return a.at(a.indexOf("--permission-mode") + 1); };
        qputenv("JARVIS_PERMISSION_MODE", "bypassPermissions");
        QCOMPARE(mode(), QString("bypassPermissions"));
        QVERIFY(Backend::kitTerminalArguments("claude", "s", "/tmp").contains("bypassPermissions"));
        qputenv("JARVIS_PERMISSION_MODE", "nonsense");
        QCOMPARE(mode(), QString("auto"));
        qputenv("JARVIS_PERMISSION_MODE", "auto");
        QVERIFY(!fresh.contains("--resume"));

        const QStringList resumed = Backend::claudeArguments("abc-123");
        QCOMPARE(resumed.at(resumed.indexOf("--resume") + 1), QString("abc-123"));

        QProcessEnvironment base;
        base.insert("CLAUDE_CONFIG_DIR", "/elsewhere");
        base.insert("PATH", "/usr/bin");
        const auto env = Backend::claudeEnvironment(base);
        QVERIFY(!env.contains("CLAUDE_CONFIG_DIR"));
        QVERIFY(env.contains("OMARCHY_AGENT_CLAUDE_HOME"));
        QCOMPARE(env.value("OMARCHY_AGENT_CLAUDE_HOME"), QString());
        QCOMPARE(env.value("PATH"), QString("/usr/bin"));
    }

    void backendStoresAndResumesTheSession()
    {
        QTemporaryDir dir;
        const QString argsLog = dir.filePath("args.log");
        const BackendPaths paths = fakePaths(dir, QString(
            "#!/bin/sh\necho \"$*\" >> '%1'\ncat > '%2'\ncat '%3'\n")
            .arg(argsLog, dir.filePath("stdin.txt"), QString(FIXTURES "/say-hi.ndjson")));

        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("say hi"));
        QVERIFY(backend.busy());
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.first().first().toBool(), true);
        QVERIFY(!backend.busy());

        QCOMPARE(backend.current().sessionId, kHiSession);
        QCOMPARE(backend.currentTitle(), QString("say hi"));
        QCOMPARE(backend.entries()->count(), 2);
        QCOMPARE(backend.entries()->at(0).value("kind").toString(), QString("user"));
        QCOMPARE(backend.entries()->at(1).value("text").toString(), QString("Hi! What can I help you with today?"));
        QCOMPARE(readFile(dir.filePath("stdin.txt")), QByteArray("say hi"));

        QVERIFY(backend.send("again"));
        QVERIFY(finished.wait(5000));
        const QStringList calls = QString::fromUtf8(readFile(argsLog)).trimmed().split('\n');
        QCOMPARE(calls.size(), 2);
        QVERIFY(!calls[0].contains("--resume"));
        QVERIFY(calls[1].contains("--resume " + kHiSession));

        // A fresh window finds the chat and its session on disk.
        Backend reopened(paths);
        QCOMPARE(reopened.conversations().size(), 1);
        reopened.openConversation(reopened.conversations().first().toMap().value("id").toString());
        QCOMPARE(reopened.current().sessionId, kHiSession);
        QCOMPARE(reopened.entries()->count(), 4);

        // jarvis-chat --conversation SESSION: a window that is somewhere else finds the chat by its Claude session.
        Backend elsewhere(paths);
        QVERIFY(elsewhere.current().sessionId.isEmpty());
        QVERIFY(!elsewhere.openSession("00000000-0000-4000-8000-000000000000"));
        QVERIFY(elsewhere.current().sessionId.isEmpty());
        QVERIFY(!elsewhere.openSession(QString()));
        QVERIFY(elsewhere.openSession(kHiSession));
        QCOMPARE(elsewhere.current().sessionId, kHiSession);
        QCOMPARE(elsewhere.entries()->count(), 4);
        QVERIFY(elsewhere.openSession(kHiSession));   // already on it
    }

    void retryAsksTheLastMessageAgain()
    {
        QTemporaryDir dir;
        const QString stdinLog = dir.filePath("stdin.log");
        const BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\ncat >> '%1'\necho >> '%1'\ncat '%2'\n")
                                                     .arg(stdinLog, QString(FIXTURES "/say-hi.ndjson")));
        Backend backend(paths);
        QVERIFY(!backend.retry());  // nothing to retry yet
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("say hi"));
        QVERIFY(finished.wait(5000));
        QVERIFY(backend.retry());
        QVERIFY(!backend.retry());  // busy
        QVERIFY(finished.wait(5000));
        QCOMPARE(backend.entries()->count(), 4);
        QCOMPARE(backend.entries()->at(2).value("kind").toString(), QString("user"));
        QCOMPARE(backend.entries()->at(2).value("text").toString(), QString("say hi"));
        QCOMPARE(QString::fromUtf8(readFile(stdinLog)).trimmed().split('\n'), QStringList({"say hi", "say hi"}));
    }

    void argumentsCarryTheModel()
    {
        const QStringList plain = Backend::claudeArguments({});
        QVERIFY(!plain.contains("--model"));
        QVERIFY(!plain.contains("--effort"));
        const QStringList picked = Backend::claudeArguments("abc", "claude-haiku-5-5", "low");
        QCOMPARE(picked.at(picked.indexOf("--model") + 1), QString("claude-haiku-5-5"));
        QCOMPARE(picked.at(picked.indexOf("--effort") + 1), QString("low"));
        QCOMPARE(picked.at(picked.indexOf("--resume") + 1), QString("abc"));
        // a small local model that only answers: no tools, and a short system prompt of the app's own
        QVERIFY(!picked.contains("--tools"));
        const QStringList lean = Backend::claudeArguments("abc", "small", "low", true);
        QCOMPARE(lean.at(lean.indexOf("--tools") + 1), QString());
        QVERIFY(lean.contains("--strict-mcp-config"));
        QVERIFY(lean.contains("--bare"));
        QVERIFY(!picked.contains("--bare"));
        QVERIFY(lean.contains("--disable-slash-commands"));
        QVERIFY(lean.at(lean.indexOf("--system-prompt") + 1).contains("no tools"));
        QCOMPARE(lean.at(lean.indexOf("--resume") + 1), QString("abc"));
        // a model on a provider's server: what the kit says about how it may act goes last, after the app's own
        // mode, so it is the one Claude Code takes
        const QStringList away = Backend::claudeArguments("abc", "deepseek-v4-pro", "low", false,
                                                          {"--permission-mode", "acceptEdits", "--disallowedTools", "mcp__vault"});
        QCOMPARE(away.mid(away.size() - 4), (QStringList{"--permission-mode", "acceptEdits", "--disallowedTools", "mcp__vault"}));
        QVERIFY(away.indexOf("--permission-mode") < away.size() - 4);
        QCOMPARE(away.at(away.indexOf("--resume") + 1), QString("abc"));

        // ChatGPT (codex) stays in the chat's folder unless kit.env says otherwise
        QCOMPARE(Backend::codexArguments({}, {}).mid(3, 2), QStringList({"--sandbox", "workspace-write"}));
        QVERIFY(!Backend::codexArguments({}, {}, {}, "/rules.md").join(' ').contains("developer_instructions"));
        const QStringList net = Backend::codexArguments({}, {}, "network", "/rules.md");
        QCOMPARE(net.mid(3, 4), QStringList({"--sandbox", "workspace-write", "-c", "sandbox_workspace_write.network_access=true"}));
        QVERIFY(!net.join(' ').contains("developer_instructions"));
        const QStringList whole = Backend::codexArguments("t1", "low", "full", "/rules.md");
        QCOMPARE(whole.mid(3, 2), QStringList({"--sandbox", "danger-full-access"}));
        QVERIFY(whole.at(6).startsWith("developer_instructions=\"") && whole.at(6).contains("read /rules.md") && whole.at(6).endsWith("\""));
        QCOMPARE(whole.mid(whole.size() - 3), QStringList({"resume", "t1", "-"}));
        QTemporaryDir kit;
        const auto access = [&kit](const QByteArray &text) {
            QFile f(kit.filePath("kit.env"));
            f.open(QIODevice::WriteOnly | QIODevice::Truncate);
            f.write(text);
            f.close();
            return Backend::codexAccess(f.fileName());
        };
        qunsetenv("JARVIS_CHAT_CODEX_ACCESS");
        QCOMPARE(Backend::codexAccess(kit.filePath("missing")), QString());
        QCOMPARE(access("JARVIS_NAME=x\n"), QString());
        QCOMPARE(access("# JARVIS_CHAT_CODEX_ACCESS=full\n"), QString());
        QCOMPARE(access("JARVIS_CHAT_CODEX_ACCESS=everything\n"), QString());
        QCOMPARE(access("JARVIS_CHAT_CODEX_ACCESS=\"full\"   # drive the computer\n"), QString("full"));
        QCOMPARE(access("JARVIS_CHAT_CODEX_ACCESS=full\nJARVIS_CHAT_CODEX_ACCESS=network\n"), QString("network"));
        qputenv("JARVIS_CHAT_CODEX_ACCESS", "FULL");
        QCOMPARE(access(""), QString("full"));
        qunsetenv("JARVIS_CHAT_CODEX_ACCESS");

        const QStringList gemini = Backend::agyArguments({}, "gemini-4-neon-high", "-hi");
        QCOMPARE(gemini.at(gemini.indexOf("--model") + 1), QString("gemini-4-neon-high"));
        QCOMPARE(gemini.at(gemini.indexOf("--output-format") + 1), QString("stream-json"));
        QCOMPARE(gemini.last(), QString("--print=-hi"));
        QVERIFY(!gemini.contains("--conversation"));
        const QStringList resumed = Backend::agyArguments("conv-1", "gemini-pro-orchestrator", "hi");
        QCOMPARE(resumed.at(resumed.indexOf("--model") + 1), QString("gemini-pro-orchestrator"));
        QCOMPARE(resumed.at(resumed.indexOf("--conversation") + 1), QString("conv-1"));

        QCOMPARE(Backend::modelChoices({}).size(), 5);
        const QVariantList all = Backend::modelChoices(AgyModels::parse(AgyModels::builtIn()));
        QCOMPARE(all.size(), 5 + 6);
        QCOMPARE(all.at(4).toMap().value("group").toString(), QString("Claude"));
        QCOMPARE(all.at(5).toMap().value("id").toString(), QString("gemini-4-neon"));
        QCOMPARE(all.last().toMap().value("group").toString(), QString("Antigravity"));
        QCOMPARE(all.last().toMap().value("id").toString(), QString("gemini-pro-orchestrator-argon"));
    }

    void backendRemembersTheModelPerChat()
    {
        QTemporaryDir dir;
        const QString argsLog = dir.filePath("args.log");
        const BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\necho \"$*\" >> '%1'\ncat > /dev/null\ncat '%2'\n")
            .arg(argsLog, QString(FIXTURES "/say-hi.ndjson")));

        Backend backend(paths);
        QCOMPARE(backend.model(), QString());  // nothing picked yet: Claude Code's own default
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("first"));
        QVERIFY(finished.wait(5000));
        const QString first = backend.currentId();

        backend.newChat();
        backend.setModel("claude-opus-5-6");
        backend.setEffort("high");
        backend.setModel("no-such-model");  // ignored
        QCOMPARE(backend.model(), QString("claude-opus-5-6"));
        QCOMPARE(backend.modelLabel(), QString("Opus 5.6 · high"));
        QVERIFY(backend.send("second"));
        QVERIFY(finished.wait(5000));
        const QString second = backend.currentId();

        QStringList calls = QString::fromUtf8(readFile(argsLog)).trimmed().split('\n');
        QVERIFY(!calls[0].contains("--model"));
        QVERIFY(calls[1].contains("--model claude-opus-5-6"));
        QVERIFY(calls[1].contains("--effort high"));

        // The first chat keeps its own (the default); the second keeps Opus.
        backend.openConversation(first);
        QCOMPARE(backend.model(), QString());
        backend.setModel("claude-haiku-5-5");
        QVERIFY(backend.send("third"));
        QVERIFY(finished.wait(5000));
        calls = QString::fromUtf8(readFile(argsLog)).trimmed().split('\n');
        QVERIFY(calls[2].contains("--model claude-haiku-5-5"));
        QVERIFY(calls[2].contains("--resume " + kHiSession));  // same session, other model

        // A fresh window: chats keep their picks, a new chat takes the last one.
        Backend reopened(paths);
        QCOMPARE(reopened.model(), QString("claude-haiku-5-5"));
        QCOMPARE(reopened.effort(), QString("high"));
        reopened.openConversation(second);
        QCOMPARE(reopened.model(), QString("claude-opus-5-6"));
        reopened.openConversation(first);
        QCOMPARE(reopened.model(), QString("claude-haiku-5-5"));
    }

    void backendRunsGeminiThroughAntigravity()
    {
        QTemporaryDir dir;
        const QString claudeLog = dir.filePath("claude.log");
        const QString agyLog = dir.filePath("agy.log");
        BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\necho \"$*\" >> '%1'\ncat > /dev/null\ncat '%2'\n")
            .arg(claudeLog, QString(FIXTURES "/say-hi.ndjson")));
        paths.agy = dir.filePath("agy");
        script(paths.agy, QString("#!/bin/sh\n[ \"$1\" = models ] && exec cat '%3'\n"
                                  "for a in \"$@\"; do echo \"$a\"; done >> '%1'\necho --- >> '%1'\ncat '%2'\n")
            .arg(agyLog, QString(FIXTURES "/agy-tool-use.ndjson"), QString(FIXTURES "/agy-models.txt")));

        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("hello claude"));
        QVERIFY(finished.wait(5000));

        backend.setModel("gemini-4-neon");
        QVERIFY(backend.send("hello gemini"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.last().first().toBool(), true);
        QCOMPARE(backend.current().agySessionId, QString("5d1f0c2a-7b3e-4c1d-9a8e-2f6b1c3d4e5f"));
        QCOMPARE(backend.current().sessionId, kHiSession);  // Claude's thread is kept
        QCOMPARE(backend.entries()->lastReply(), QString("a.txt says `hello`.\n"));
        bool sawNotice = false;
        for (int i = 0; i < backend.entries()->count(); ++i)
            sawNotice = sawNotice || backend.entries()->at(i).value("text").toString().startsWith("Gemini starts fresh");
        QVERIFY(sawNotice);

        QVERIFY(backend.send("again"));
        QVERIFY(finished.wait(5000));
        const QStringList runs = QString::fromUtf8(readFile(agyLog)).split("---\n", Qt::SkipEmptyParts);
        QCOMPARE(runs.size(), 2);
        QVERIFY(runs[0].contains("gemini-4-neon-high\n"));
        QVERIFY(runs[0].contains("--print=hello gemini\n"));
        QVERIFY(!runs[0].contains("--conversation"));
        QVERIFY(runs[1].contains("--conversation\n5d1f0c2a-7b3e-4c1d-9a8e-2f6b1c3d4e5f\n"));
        QCOMPARE(QString::fromUtf8(readFile(claudeLog)).trimmed().split('\n').size(), 1);

        // Without agy, Gemini isn't offered and a Gemini chat falls back to the default.
        BackendPaths noAgy = paths;
        noAgy.agy.clear();
        Backend without(noAgy);
        QCOMPARE(without.models().size(), 5);
        without.openConversation(backend.currentId());
        QCOMPARE(without.model(), QString());
    }

    void parsesCodexAndGeminiStreams()
    {
        // Each step reads as the tool Claude would have used for it, so the chat shows it the same way.
        const auto lines = [](const QList<ChatEvent> &events) {
            static const char *kinds[] = {"session", "start", "delta", "text", "tool", "result", "done"};
            QStringList out;
            for (const ChatEvent &e : events) {
                QString line = kinds[e.kind];
                if (e.kind == ChatEvent::ToolStart)
                    line += " " + e.name + " " + QString::fromUtf8(QJsonDocument(e.input).toJson(QJsonDocument::Compact));
                else if (!e.text.trimmed().isEmpty())
                    line += " " + e.text.trimmed();
                out << line + (e.failed ? " (failed)" : "");
            }
            return out;
        };
        StreamParser codex(StreamParser::Codex);
        QCOMPARE(lines(codex.feed(readFile(FIXTURES "/codex-tool-use.ndjson"))),
                 QStringList({"session 0199a213-81c0-7800-8aa1-bbab2a035a53",
                              R"(tool Bash {"command":"cat a.txt"})", "result hello",
                              R"(tool Edit {"file_path":"notes.md"})", "result update notes.md",
                              R"(tool Bash {"command":"ls missing"})", "result ls: missing: No such file or directory (failed)",
                              "text a.txt says `hello`.", "done a.txt says `hello`."}));
        QVERIFY(codex.sawResult());
        StreamParser codexFails(StreamParser::Codex);
        QCOMPARE(lines(codexFails.feed(readFile(FIXTURES "/codex-failed.ndjson"))),
                 QStringList({"session 0199a213-81c0-7800-8aa1-bbab2a035a53",
                              "done You've hit your usage limit. Try again later. (failed)"}));

        StreamParser gemini(StreamParser::Gemini);
        QCOMPARE(lines(gemini.feed(readFile(FIXTURES "/gemini-tool-use.ndjson"))),
                 QStringList({"session 8f14e45f-ceea-467a-9a36-dedd6ad5b7f2",
                              R"(tool Read {"file_path":"a.txt"})", "result hello",
                              R"(tool Bash {"command":"rm -rf build","description":"Remove the build folder"})",
                              R"(result Tool "run_shell_command" not found in registry. (failed))",
                              "start", "delta a.txt says", "delta `hello`.", "done a.txt says `hello`."}));
        StreamParser geminiFails(StreamParser::Gemini);
        QCOMPARE(lines(geminiFails.feed(readFile(FIXTURES "/gemini-failed.ndjson"))),
                 QStringList({"session 8f14e45f-ceea-467a-9a36-dedd6ad5b7f2",
                              "done Quota exceeded for quota metric 'Gemini Pro Requests'. (failed)"}));
    }

    void backendRunsChatGptAndGeminiCommandLines()
    {
        // ChatGPT (through codex) and Gemini (through its own command line) in the chat's model
        // menu: a whole chat runs on either, each on a thread of its own.
        QTemporaryDir dir;
        const QString claudeLog = dir.filePath("claude.log");
        BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\necho \"$*\" >> '%1'\ncat > /dev/null\ncat '%2'\n")
            .arg(claudeLog, QString(FIXTURES "/say-hi.ndjson")));
        paths.codex = dir.filePath("codex");
        paths.gemini = dir.filePath("gemini");
        const QString codexLog = dir.filePath("codex.log"), geminiLog = dir.filePath("gemini.log");
        // each logs its arguments and what came on stdin, then says what <tool>.out names (a fixture by default)
        for (const auto &[program, log, out] : {std::tuple{paths.codex, codexLog, QString(FIXTURES "/codex-tool-use.ndjson")},
                                                std::tuple{paths.gemini, geminiLog, QString(FIXTURES "/gemini-tool-use.ndjson")}})
            script(program, QString("#!/bin/sh\nfor a in \"$@\"; do echo \"$a\"; done >> '%1'\necho \"stdin: $(cat)\" >> '%1'\n"
                                    "echo --- >> '%1'\nF='%2'\n[ -f '%3.out' ] && F=$(cat '%3.out')\ncat \"$F\"\n"
                                    "[ -f '%3.err' ] && { cat '%3.err' >&2; exit 1; }\nexit 0\n").arg(log, out, program));
        const auto runs = [](const QString &log) { return QString::fromUtf8(readFile(log)).split("---\n", Qt::SkipEmptyParts); };

        Backend backend(paths);
        QStringList menu;
        for (const QVariant &m : backend.models())
            menu << m.toMap().value("id").toString() + "=" + m.toMap().value("label").toString() + "/" + m.toMap().value("engine").toString();
        QCOMPARE(menu.mid(5), QStringList({"tool:codex=ChatGPT/codex", "tool:gemini=Gemini/gemini"}));
        QSignalSpy finished(&backend, &Backend::replyFinished);

        // ChatGPT: the message on stdin, the reply and its steps in the chat, its thread kept.
        backend.setModel("tool:codex");
        QVERIFY(backend.send("hello chatgpt"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.last().first().toBool(), true);
        QCOMPARE(backend.entries()->lastReply(), QString("a.txt says `hello`."));
        QCOMPARE(backend.current().codexSessionId, QString("0199a213-81c0-7800-8aa1-bbab2a035a53"));
        QCOMPARE(backend.current().lastEngine, QString("codex"));
        QStringList steps;
        for (int i = 0; i < backend.entries()->count(); ++i)
            if (backend.entries()->at(i).value("kind").toString() == "tool")
                steps << backend.entries()->at(i).value("name").toString() + (backend.entries()->at(i).value("failed").toBool() ? "!" : "");
        QCOMPARE(steps, QStringList({"Bash", "Edit", "Bash!"}));
        // the next message carries on its thread; the effort is codex's own (max: high); a message
        // that starts with "-" is still the message
        backend.setEffort("max");
        QVERIFY(backend.send("-v means verbose?"));
        QVERIFY(finished.wait(5000));
        QStringList codexRuns = runs(codexLog);
        QCOMPARE(codexRuns.size(), 2);
        QCOMPARE(codexRuns[0], QString("exec\n--json\n--skip-git-repo-check\n--sandbox\nworkspace-write\n-\nstdin: hello chatgpt\n"));
        QCOMPARE(codexRuns[1], QString("exec\n--json\n--skip-git-repo-check\n--sandbox\nworkspace-write\n-c\nmodel_reasoning_effort=\"high\"\n"
                                       "resume\n0199a213-81c0-7800-8aa1-bbab2a035a53\n-\nstdin: -v means verbose?\n"));

        // Gemini in the same chat: it starts fresh (and says so), with the message as one argument.
        backend.setModel("tool:gemini");
        backend.setEffort("");
        QVERIFY(backend.send("hello gemini"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.last().first().toBool(), true);
        QCOMPARE(backend.current().geminiSessionId, QString("8f14e45f-ceea-467a-9a36-dedd6ad5b7f2"));
        QCOMPARE(backend.current().codexSessionId, QString("0199a213-81c0-7800-8aa1-bbab2a035a53"));   // ChatGPT's is kept
        QCOMPARE(backend.entries()->lastReply(), QString("a.txt says `hello`."));
        bool fresh = false;
        for (int i = 0; i < backend.entries()->count(); ++i)
            fresh = fresh || backend.entries()->at(i).value("text").toString().startsWith("Gemini starts fresh");
        QVERIFY(fresh);
        // a file sent with a message: Gemini may read the folder it is in
        const QString picture = dir.filePath("pictures/plan.png");
        QDir().mkpath(dir.filePath("pictures"));
        write(picture, "png");
        backend.attachUrls({QUrl::fromLocalFile(picture)});
        QVERIFY(backend.send("what's in it?"));
        QVERIFY(finished.wait(5000));
        const auto lastOf = [&](const QString &kind) {
            for (int i = backend.entries()->count() - 1; i >= 0; --i)
                if (backend.entries()->at(i).value("kind").toString() == kind)
                    return backend.entries()->at(i);
            return QJsonObject();
        };
        const QJsonArray sent = lastOf("user").value("attachments").toArray();
        QVERIFY2(!sent.isEmpty(), "the message kept its file");
        QStringList geminiRuns = runs(geminiLog);
        QCOMPARE(geminiRuns.size(), 2);
        QCOMPARE(geminiRuns[0], QString("--output-format\nstream-json\n--approval-mode\nauto_edit\n--prompt=hello gemini\nstdin: \n"));
        QVERIFY2(geminiRuns[1].startsWith("--output-format\nstream-json\n--approval-mode\nauto_edit\n--resume\n8f14e45f-ceea-467a-9a36-dedd6ad5b7f2\n"
                                          "--include-directories=" + QFileInfo(sent.first().toString()).absolutePath() + "\n--prompt=what's in it?"),
                 qPrintable(geminiRuns[1]));
        QVERIFY(!QFileInfo::exists(claudeLog));   // Claude was never asked

        // A thread the tool no longer has: started again, once, and the chat says so.
        write(paths.gemini + ".err", "Invalid session identifier \"8f14e45f\".\n  Use --list-sessions to see available sessions\n");
        script(paths.gemini, QString("#!/bin/sh\nfor a in \"$@\"; do echo \"$a\"; done >> '%1'\necho --- >> '%1'\n"
                                     "case \"$*\" in *--resume*) cat '%2.err' >&2; exit 42;; esac\ncat '%3'\n")
                                 .arg(geminiLog, paths.gemini, QString(FIXTURES "/gemini-tool-use.ndjson")));
        QVERIFY(backend.send("still there?"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.last().first().toBool(), true);
        geminiRuns = runs(geminiLog);
        QCOMPARE(geminiRuns.size(), 4);
        QVERIFY(geminiRuns[2].contains("--resume\n"));
        QVERIFY(!geminiRuns[3].contains("--resume"));
        QCOMPARE(lastOf("notice").value("text").toString(), QString("The earlier session couldn't be found, so Jarvis is starting fresh."));

        // What the tool says when it can't is the chat's error.
        script(paths.codex, QString("#!/bin/sh\ncat > /dev/null\ncat '%1'\nexit 1\n").arg(QString(FIXTURES "/codex-failed.ndjson")));
        backend.setModel("tool:codex");
        QVERIFY(backend.send("once more"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.last().first().toBool(), false);
        const QJsonObject last = backend.entries()->at(backend.entries()->count() - 1);
        QCOMPARE(last.value("kind").toString(), QString("error"));
        QCOMPARE(last.value("text").toString(), QString("You've hit your usage limit. Try again later."));

        // Without them, they aren't offered, and a chat that was on one goes back to the default.
        BackendPaths neither = paths;
        neither.codex.clear();
        neither.gemini.clear();
        Backend without(neither);
        QCOMPARE(without.models().size(), 5);
        without.openConversation(backend.currentId());
        QCOMPARE(without.model(), QString());

        // Continue in Terminal: that tool, on its thread, in the chat's folder.
        QCOMPARE(Backend::toolTerminalCommand("/usr/local/bin/codex", {"resume", "0199a213"}, "/Users/me/Work", false),
                 QStringList({"xdg-terminal-exec", "--dir=/Users/me/Work", "--", "/usr/local/bin/codex", "resume", "0199a213"}));
        const QStringList mac = Backend::toolTerminalCommand("/usr/local/bin/gemini", {"--resume", "8f14"}, "/Users/me/My Work", true);
        QCOMPARE(mac.first(), QString("/usr/bin/osascript"));
        QCOMPARE(mac.last(), QString("tell application \"Terminal\" to do script \"cd '/Users/me/My Work' && '/usr/local/bin/gemini' '--resume' '8f14'\""));
    }

    void geminiModelsComeFromAgyByFamily()
    {
        QFile file(FIXTURES "/agy-models.txt");  // a real `agy models` listing
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QList<AgyFamily> families = AgyModels::parse(file.readAll());
        QStringList ids, labels;
        for (const auto &f : families) {
            ids << f.id;
            labels << f.label;
        }
        // Claude through agy is left out: Claude has its own entries.
        QCOMPARE(ids, QStringList({"gemini-4-neon", "gemini-4-carbon", "gemini-4-hydrogen", "gemini-pro-orchestrator-neon",
                                   "gemini-pro-orchestrator", "gemini-pro-orchestrator-argon"}));
        QCOMPARE(labels, QStringList({"Gemini 4 Neon", "Gemini 4 Carbon", "Gemini 4 Hydrogen", "Orchestrator (Neon)",
                                      "Orchestrator (Carbon)", "Orchestrator (Argon)"}));
        // Listed high, xhigh, medium, low; kept in order.
        QCOMPARE(families[0].efforts, QStringList({"low", "medium", "high", "xhigh"}));
        QCOMPARE(families[1].efforts, QStringList({"low", "medium", "high"}));
        QVERIFY(families[3].efforts.isEmpty());
        QCOMPARE(families, AgyModels::parse(AgyModels::builtIn()));

        const AgyFamily &neon = families[0], &carbon = families[1], &orchestrator = families[4];
        QCOMPARE(AgyModels::modelFor(neon, ""), QString("gemini-4-neon-high"));
        QCOMPARE(AgyModels::modelFor(neon, "max"), QString("gemini-4-neon-xhigh"));
        QCOMPARE(AgyModels::modelFor(neon, "low"), QString("gemini-4-neon-low"));
        QCOMPARE(AgyModels::modelFor(carbon, "xhigh"), QString("gemini-4-carbon-high"));  // nearest
        QCOMPARE(AgyModels::modelFor(carbon, "max"), QString("gemini-4-carbon-high"));
        QCOMPARE(AgyModels::modelFor(carbon, "medium"), QString("gemini-4-carbon-medium"));
        QCOMPARE(AgyModels::effortFor(orchestrator, "high"), QString());
        QCOMPARE(AgyModels::modelFor(orchestrator, "high"), QString("gemini-pro-orchestrator"));

        // A family with gaps: a tie goes to the higher level.
        const auto gappy = AgyModels::parse("gemini-x-low\tX (Low)\ngemini-x-high\tX (High)\n");
        QCOMPARE(AgyModels::effortFor(gappy.first(), "medium"), QString("high"));
        QVERIFY(AgyModels::parse("Fetching available models...\nnot a listing\n").isEmpty());
    }

    void geminiListIsCachedAndRefreshed()
    {
        QTemporaryDir dir;
        BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
        paths.agy = dir.filePath("agy");
        // A slow agy: the built-in list is there at once, the new one when it answers.
        script(paths.agy, "#!/bin/sh\nsleep 1\nprintf 'gemini-5-zinc-low\\tGemini 5 Zinc (Low)\\ngemini-5-zinc-high\\tGemini 5 Zinc (High)\\n'\n");
        {
            Backend backend(paths);
            QCOMPARE(backend.models().size(), 5 + 6);
            QSignalSpy changed(&backend, &Backend::modelsChanged);
            QVERIFY(changed.wait(5000));
            QCOMPARE(backend.models().size(), 5 + 1);
            QCOMPARE(backend.models().last().toMap().value("label").toString(), QString("Gemini 5 Zinc"));
            QVERIFY(QFile::exists(paths.agyModelsCache));
            backend.setModel("gemini-5-zinc");
            backend.setEffort("medium");
            QCOMPARE(backend.effortFor("gemini-5-zinc", "medium"), QString("high"));
            QCOMPARE(backend.modelLabel(), QString("Gemini 5 Zinc · high"));
            QCOMPARE(backend.effortFor("claude-opus-5-6", "medium"), QString("medium"));
            // The kit's router names a model this account doesn't have: the first it does have, not a refused run.
            QCOMPARE(backend.agyModelFor("gemini-4-neon-high", ""), QString("gemini-5-zinc-high"));
            QCOMPARE(backend.agyModelFor("gemini-4-neon-high", "low"), QString("gemini-5-zinc-low"));
            QCOMPARE(backend.agyModelFor("gemini-5-zinc-low", ""), QString("gemini-5-zinc-low"));  // one it has is kept
        }
        // agy failing now: the cached list stays, so the pick still holds.
        script(paths.agy, "#!/bin/sh\nexit 1\n");
        {
            Backend backend(paths);
            QCOMPARE(backend.models().size(), 5 + 1);
            QCOMPARE(backend.model(), QString("gemini-5-zinc"));
            QTest::qWait(300);
            QCOMPARE(backend.models().size(), 5 + 1);
        }
        // No cache and a failing agy: the built-in list.
        QFile::remove(paths.agyModelsCache);
        Backend fallback(paths);
        QCOMPARE(fallback.models().size(), 5 + 6);
        QCOMPARE(fallback.model(), QString());  // Zinc isn't offered any more
        // The built-in list isn't this account's: a full id is passed on as it is.
        QCOMPARE(fallback.agyModelFor("gemini-5-zinc-high", ""), QString("gemini-5-zinc-high"));
    }

    void eachGeminiFamilyRunsWithItsModelId()
    {
        QTemporaryDir dir;
        const QString agyLog = dir.filePath("agy.log");
        BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
        paths.agy = dir.filePath("agy");
        script(paths.agy, QString("#!/bin/sh\n[ \"$1\" = models ] && exec cat '%3'\n"
                                  "echo \"$2\" >> '%1'\ncat '%2'\n")
            .arg(agyLog, QString(FIXTURES "/agy-tool-use.ndjson"), QString(FIXTURES "/agy-models.txt")));
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        const QList<QPair<QString, QString>> picks{{"gemini-4-neon", "max"},       {"gemini-4-carbon", "xhigh"},
                                                   {"gemini-4-hydrogen", "low"},   {"gemini-pro-orchestrator-neon", "high"},
                                                   {"gemini-pro-orchestrator", ""}, {"gemini-pro-orchestrator-argon", "max"}};
        for (const auto &pick : picks) {
            backend.newChat();
            backend.setModel(pick.first);
            backend.setEffort(pick.second);
            QCOMPARE(backend.model(), pick.first);
            QVERIFY(backend.send("hi"));
            QVERIFY(finished.wait(5000));
        }
        QCOMPARE(QString::fromUtf8(readFile(agyLog)).trimmed().split('\n'),
                 QStringList({"gemini-4-neon-xhigh", "gemini-4-carbon-high", "gemini-4-hydrogen-low",
                              "gemini-pro-orchestrator-neon", "gemini-pro-orchestrator", "gemini-pro-orchestrator-argon"}));
    }

    void backendStartsFreshWhenTheSessionIsGone()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, QString(
            "#!/bin/sh\ncat > /dev/null\ncase \"$*\" in *--resume*) cat '%1'; exit 1;; esac\ncat '%2'\n")
            .arg(QString(FIXTURES "/resume-error.ndjson"), QString(FIXTURES "/say-hi.ndjson")));

        ConversationStore store(paths.dataDirectory + "/conversations");
        QVERIFY(store.save({"20260101-000000-cccccccc", "Old chat", "gone-session", dir.path(), 1, 1, {}}));

        Backend backend(paths);
        backend.openConversation("20260101-000000-cccccccc");
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("hello"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.first().first().toBool(), true);
        QCOMPARE(backend.current().sessionId, kHiSession);
        QCOMPARE(store.load("20260101-000000-cccccccc").sessionId, kHiSession);
    }

    void backendShowsErrorsPlainly()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\necho 'Not logged in. Run claude to sign in.' >&2\nexit 1\n");
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("hi"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(finished.first().first().toBool(), false);
        const QJsonObject last = backend.entries()->at(backend.entries()->count() - 1);
        QCOMPARE(last.value("kind").toString(), QString("error"));
        // Said in words a non-technical person can act on, with a Sign in button.
        QVERIFY(last.value("text").toString().contains("isn't signed in to Claude"));
        QCOMPARE(backend.authState(), QString("signedOut"));
        QVERIFY(!backend.ready());
    }

    void otherErrorsStayAsTheyWere()
    {
        bool signedOut = true;
        QCOMPARE(Backend::friendlyError("Rate limited until 5pm", &signedOut), QString("Rate limited until 5pm"));
        QVERIFY(!signedOut);
        const QString offline = Backend::friendlyError("API Error: getaddrinfo ENOTFOUND api.anthropic.com", &signedOut);
        QVERIFY(offline.contains("internet connection"));
        QVERIFY(offline.contains("ENOTFOUND"));
        QVERIFY(!signedOut);
        Backend::friendlyError("Invalid API key · Please run /login", &signedOut);
        QVERIFY(signedOut);
    }

    void signInStatusIsRead()
    {
        QString account;
        QCOMPARE(Backend::parseAuthStatus(R"({"loggedIn": true, "authMethod": "claude.ai", "email": "someone@example.com"})", &account),
                 QString("signedIn"));
        QCOMPARE(account, QString("someone@example.com"));
        QCOMPARE(Backend::parseAuthStatus(R"({"loggedIn": false, "authMethod": "none"})"), QString("signedOut"));
        // An older Claude Code without `auth status` prints usage, not JSON.
        QCOMPARE(Backend::parseAuthStatus("error: unknown command 'auth'"), QString("unknown"));

        const QString output = "Opening browser to sign in…\nIf the browser didn't open, visit:\n"
                               "\x1b]8;;https://claude.ai/oauth/authorize?code=true&state=abc\x1b\\"
                               "https://claude.ai/oauth/authorize?code=true&state=abc\x1b]8;;\x1b\\\n";
        QCOMPARE(Backend::findSignInUrl(output), QString("https://claude.ai/oauth/authorize?code=true&state=abc"));
    }

    void backendChecksSignIn()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\necho '{\"loggedIn\": false}'\nexit 1\n");
        Backend backend(paths);
        backend.checkSignIn();
        QTRY_COMPARE(backend.authState(), QString("signedOut"));
        QVERIFY(backend.claudeFound());
        QVERIFY(!backend.ready());
    }

    void macVoiceFollowsTheLanguage()
    {
        QCOMPARE(Backend::sayArguments("/usr/bin/say", "Olá", "pt"), QStringList({"-v", "Joana", "Olá"}));
        QCOMPARE(Backend::sayArguments("/usr/bin/say", "Hi", "en"), QStringList({"Hi"}));
        // The kit's own say picks its voice itself.
        QCOMPARE(Backend::sayArguments("/opt/kit/bin/say", "Olá", "pt"), QStringList({"Olá"}));
    }

    void backendStops()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexec sleep 30\n");
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("hi"));
        backend.stop();
        QVERIFY(finished.wait(5000));
        QVERIFY(!backend.busy());
        QCOMPARE(backend.entries()->at(backend.entries()->count() - 1).value("kind").toString(), QString("notice"));
    }

    void promptsListAttachedFiles()
    {
        const QString prompt = Backend::promptFor("What's this?", {"/tmp/a.png", "/tmp/b.pdf"});
        QVERIFY(prompt.startsWith("What's this?"));
        QVERIFY(prompt.contains("\n- /tmp/a.png"));
        QVERIFY(prompt.contains("\n- /tmp/b.pdf"));
        QCOMPARE(Backend::promptFor("plain", {}), QString("plain"));
    }

    // ---- Markdown ----

    void markdownSplitsOutCodeBlocks()
    {
        const auto pieces = Backend::splitMarkdown("Intro **bold**\n\n```bash\nls -la\npwd\n```\nAfter\n```\nopen");
        QCOMPARE(pieces.size(), 4);
        QCOMPARE(pieces[0].toMap().value("code").toBool(), false);
        QCOMPARE(pieces[1].toMap().value("text").toString(), QString("ls -la\npwd"));
        QCOMPARE(pieces[1].toMap().value("language").toString(), QString("bash"));
        QCOMPARE(pieces[2].toMap().value("text").toString(), QString("After"));
        // Still streaming: no closing fence yet.
        QCOMPARE(pieces[3].toMap().value("text").toString(), QString("open"));
        QCOMPARE(pieces[3].toMap().value("code").toBool(), true);
    }

    void markdownGetsThemeColorsAndSpacing()
    {
        Backend backend(BackendPaths{});
        const QString html = backend.markdownHtml("Hello **there**, see [docs](https://example.com) and `ls`.\n\nNext",
                                                  "#7aa2f7", "#24283b");
        QVERIFY(html.contains("#7aa2f7"));
        QVERIFY(html.contains("#24283b"));
        QVERIFY(html.contains("margin-bottom:10px"));
        QVERIFY(html.contains("https://example.com"));
    }

    void markdownHeadingsStayCalm()
    {
        Backend backend(BackendPaths{});
        const QString html = backend.markdownHtml("# Morning brief\n\n## Email\n\nBody", "#7aa2f7", "#24283b");
        // A step above the 14px reading text, not a poster.
        QVERIFY(html.contains("font-size:17px"));
        QVERIFY(html.contains("font-size:15px"));
        QVERIFY(!html.contains("xx-large") && !html.contains("x-large"));
    }

    void portugueseCoversEveryString()
    {
        QFile catalog(":/i18n/pt.json");
        QVERIFY(catalog.open(QIODevice::ReadOnly));
        const QJsonObject pt = QJsonDocument::fromJson(catalog.readAll()).object();
        static const QRegularExpression pattern(QStringLiteral("qsTr\\(\"((?:[^\"\\\\]|\\\\.)*)\""));
        QStringList files = QDir(":/").entryList({"*.qml"});
        for (const auto &name : QDir(":/mac").entryList({"*.qml"}))
            files << "mac/" + name;
        for (const auto &name : QDir(":/chat").entryList({"*.qml"}))
            files << "chat/" + name;
        for (const auto &name : QDir(":/pages").entryList({"*.qml"}))
            files << "pages/" + name;
        for (const auto &name : QDir(":/settings").entryList({"*.qml"}))
            files << "settings/" + name;
        QVERIFY(files.contains("settings/GeneralPane.qml"));
        for (const auto &name : files) {
            QFile file(":/" + name);
            QVERIFY(file.open(QIODevice::ReadOnly));
            auto it = pattern.globalMatch(QString::fromUtf8(file.readAll()));
            while (it.hasNext()) {
                const QString text = it.next().captured(1);
                QVERIFY2(pt.contains(text), qPrintable(name + ": " + text));
            }
        }
    }

    void repliesAreSpokenWithoutMarkup()
    {
        const QString spoken = Backend::speakable("# Today\n- **Standup** at [10:00](https://x)\n```\ncode\n```");
        QVERIFY(!spoken.contains('*'));
        QVERIFY(!spoken.contains('#'));
        QVERIFY(!spoken.contains("https"));
        QVERIFY(spoken.contains("Standup at 10:00"));
        QVERIFY(!spoken.contains("code\n"));
    }

    // ---- Antigravity usage ----

    void agyUsageIsParsed()
    {
        QFile fixture(QStringLiteral(FIXTURES) + "/agy-usage.json");
        QVERIFY(fixture.open(QIODevice::ReadOnly));
        const QVariantList groups = AgyUsage::parse(fixture.readAll());
        QCOMPARE(groups.size(), 2);
        const QVariantMap gemini = groups.at(0).toMap();
        QCOMPARE(gemini.value("name").toString(), QString("Gemini Models"));
        QVERIFY(!gemini.value("models").toString().startsWith("Models within"));
        const QVariantList buckets = gemini.value("buckets").toList();
        QCOMPARE(buckets.size(), 2);
        // The 5-hour window comes first; used is 1 - remaining_fraction.
        QCOMPARE(buckets.at(0).toMap().value("window").toString(), QString("5h"));
        QVERIFY(qAbs(buckets.at(0).toMap().value("used").toDouble() - (1 - 0.9663993716239929)) < 1e-9);
        QCOMPARE(buckets.at(0).toMap().value("reset").toLongLong(),
                 QDateTime::fromString("2026-12-02T18:34:05Z", Qt::ISODate).toMSecsSinceEpoch());
        QCOMPARE(buckets.at(1).toMap().value("window").toString(), QString("weekly"));
        QVERIFY(qAbs(buckets.at(1).toMap().value("used").toDouble() - (1 - 0.9774772524833679)) < 1e-9);
        // Untouched limits report 1970: 0% used, no countdown.
        const QVariantMap other = groups.at(1).toMap();
        QCOMPARE(other.value("name").toString(), QString("Claude and GPT models"));
        for (const auto &b : other.value("buckets").toList()) {
            QCOMPARE(b.toMap().value("used").toDouble(), 0.0);
            QCOMPARE(b.toMap().value("reset").toLongLong(), qint64(0));
        }
        // An unused bucket that still says something was used shows 0% too.
        const QVariantList stale = AgyUsage::parse(R"({"command":{"data":{"groups":[{"name":"G","buckets":[
            {"window":"5h","remaining_fraction":0.5,"reset_time":"1970-01-01T00:00:00Z"}]}]}}})");
        QCOMPARE(stale.value(0).toMap().value("buckets").toList().value(0).toMap().value("used").toDouble(), 0.0);
        QVERIFY(AgyUsage::parse("not json").isEmpty());
        QVERIFY(AgyUsage::parse(R"({"status":"ERROR","response":"Not signed in"})").isEmpty());
        // A line of chatter before the JSON is fine.
        fixture.seek(0);
        QCOMPARE(AgyUsage::parse("Updating...\n" + fixture.readAll()).size(), 2);
    }

    void agyUsageRunsAgyAndSaysWhenItIsOff()
    {
        QTemporaryDir dir;
        AgyUsage missing{QString()};
        QVERIFY(!missing.installed());
        QCOMPARE(missing.state(), QString("off"));
        missing.refresh();
        QCOMPARE(missing.state(), QString("off"));

        const QString args = dir.filePath("args");
        const QString good = dir.filePath("agy");
        script(good, QString("#!/bin/sh\necho \"$*\" > '%1'\ncat '%2'\n").arg(args, QStringLiteral(FIXTURES) + "/agy-usage.json"));
        AgyUsage usage(good);
        QCOMPARE(usage.state(), QString("checking"));
        usage.refresh();
        QTRY_COMPARE(usage.state(), QString("ok"));
        QCOMPARE(QString::fromUtf8(readFile(args)).trimmed(), QString("usage --json"));
        QCOMPARE(usage.groups().size(), 2);
        QCOMPARE(usage.peakGroup(), QString("Gemini Models"));
        QCOMPARE(usage.peakWindow(), QString("5h"));
        QVERIFY(qAbs(usage.peak() - (1 - 0.9663993716239929)) < 1e-9);

        // Signed out: agy fails, and the card goes quiet.
        const QString signedOut = dir.filePath("agy-out");
        script(signedOut, "#!/bin/sh\necho 'Please sign in' >&2\nexit 1\n");
        AgyUsage off(signedOut);
        off.refresh();
        QTRY_COMPARE(off.state(), QString("off"));
        QVERIFY(off.groups().isEmpty());
        QCOMPARE(off.peak(), 0.0);
    }

    // ---- Jarvis kit views ----

    void kitIsHiddenWithoutTheKit()
    {
        QTemporaryDir dir;
        Kit kit(kitPaths(dir));
        QVERIFY(!kit.available());
        QVERIFY(!kit.hasWork());
        QVERIFY(!kit.hasNight());
        kit.refresh();  // nothing to run: no crash, no status
        QVERIFY(kit.status().isEmpty());
    }

    void kitReadsAndFlipsTheSameSwitchesAsThePanel()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("ctl.log");
        script(paths.bin + "/jarvis-ctl", QString(
            "#!/bin/sh\necho \"$*\" >> '%1'\n"
            "[ \"$1\" = status ] && echo '{\"voice\": true, \"wake\": false, \"motion\": \"auto\", \"agents\": 2}'\nexit 0\n").arg(log));
        Kit kit(paths);
        QVERIFY(kit.available());
        QSignalSpy changed(&kit, &Kit::statusChanged);
        kit.refresh();
        QTRY_COMPARE(kit.status().value("agents").toInt(), 2);
        QCOMPARE(kit.status().value("voice").toBool(), true);

        kit.setSwitch("voice", false);
        QCOMPARE(kit.status().value("voice").toBool(), false);  // shown at once
        kit.setMotion("off");
        kit.setSwitch("rm -rf", true);  // not a switch: ignored
        kit.setMotion("fast");
        QTRY_VERIFY(readFile(log).contains("set voice off"));
        QTRY_VERIFY(readFile(log).contains("motion off"));
        QVERIFY(!readFile(log).contains("rm -rf"));
        QVERIFY(!readFile(log).contains("fast"));
    }

    void kitListsWorkLikeThePanel()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("backlog.log");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-backlog", QString(
            "#!/bin/sh\necho \"$*\" >> '%1'\ncase \"$1\" in\n"
            "prs) echo '[{\"repo\":\"app\",\"agent\":\"app\",\"number\":7,\"title\":\"Fix\",\"url\":\"https://example.com/7\",\"checks\":\"passing\"}]';;\n"
            "list) echo '[{\"id\":\"a1\",\"title\":\"Do it\",\"startable\":true},{\"id\":\"b2\",\"title\":\"Yours\",\"startable\":false}]';;\n"
            "esac\n").arg(log));
        Kit kit(paths);
        QVERIFY(kit.hasWork());
        kit.loadWork();
        QTRY_COMPARE(kit.prs().size(), 1);
        QTRY_COMPARE(kit.backlog().size(), 1);
        QCOMPARE(kit.backlog().first().toMap().value("id").toString(), QString("a1"));
        QTRY_VERIFY(!kit.workLoading());
        QVERIFY(readFile(log).contains("list --json --sync"));
        kit.startBacklogItem("a1");
        kit.startBacklogItem("../x");
        QCOMPARE(kit.started(), QStringList({"a1"}));
        QTRY_VERIFY(readFile(log).contains("start a1"));
    }

    void kitReadsAgentsJobsNightAndBriefs()
    {
        QCOMPARE(Kit::parseAgents(R"({"jarvis":{"title":"Jarvis"},"shop":{"title":"Shop","short":"S","repo":"~/Work/shop","session":"x"}})"),
                 QVariantList({QVariantMap{{"name", "shop"}, {"title", "Shop"}, {"label", "S"}, {"repo", "~/Work/shop"}, {"seeded", true}}}));
        const QVariantList night = Kit::parseNight(
            R"({"tasks":[{"id":1,"text":"mine","owner":"me"},{"id":2,"text":"tidy","owner":"claude"},{"id":3,"text":"old","owner":"claude","done":"2026-01-01"}]})");
        QCOMPARE(night.size(), 1);
        QCOMPARE(night.first().toMap().value("text").toString(), QString("tidy"));

        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        for (const QString &id : {"1101-090000-a", "1102-090000-b"}) {
            QDir(paths.share).mkpath("jobs/" + id);
            write(paths.share + "/jobs/" + id + "/job.json",
                  QString(R"({"id":"%1","task":"Task %1","status":"done","spoken":"ok"})").arg(id).toUtf8());
        }
        write(paths.share + "/jobs/1102-090000-b/result.md", "# Report");
        Kit kit(paths);
        kit.loadAgents();
        QCOMPARE(kit.jobs().size(), 2);
        QCOMPARE(kit.jobs().first().toMap().value("id").toString(), QString("1102-090000-b"));  // newest first
        QVERIFY(kit.jobs().first().toMap().value("hasReport").toBool());
        QCOMPARE(kit.jobReport("1102-090000-b"), QString("# Report"));
        QVERIFY(kit.jobReport("../../etc").isEmpty());

        QDir().mkpath(paths.briefs);
        write(paths.briefs + "/2026-11-23.md", "# Monday");
        write(paths.briefs + "/2026-11-24.md", "# Tuesday");
        write(paths.briefs + "/2026-11-24-eod.md", "# Wrap");
        write(paths.briefs + "/notes.md", "not a brief");
        kit.loadBriefs();
        QCOMPARE(kit.briefs().size(), 3);
        QCOMPARE(kit.briefs().first().toMap().value("eod").toBool(), true);
        QCOMPARE(kit.readFile(paths.briefs + "/2026-11-24.md"), QString("# Tuesday"));
        // Only the kit's folders are read.
        write(dir.filePath("secret.md"), "no");
        QVERIFY(kit.readFile(dir.filePath("secret.md")).isEmpty());
    }

    void kitAddsToTheNightList()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("jtask.log");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jtask", QString("#!/bin/sh\nfor a in \"$@\"; do echo \"[$a]\" >> '%1'; done\n"
                                             "echo '{\"tasks\":[{\"id\":1,\"text\":\"tidy\",\"owner\":\"claude\"}]}'\n").arg(log));
        Kit kit(paths);
        QVERIFY(!kit.addToNight("   "));
        QVERIFY(kit.addToNight("Tidy the README; rm -rf ~"));
        QTRY_COMPARE(kit.night().size(), 1);
        // One argument, as typed: no shell in between.
        QTRY_VERIFY(readFile(log).contains("[Tidy the README; rm -rf ~]\n[--for]\n[claude]"));
    }

    // ---- the agents view (jarvis-agents) ----

    void agentsListFollowsTheContract()
    {
        const QVariantMap view = Kit::parseAgentsView(fixture("agents/list.json"));
        QVERIFY(view.value("ok").toBool());
        const QVariantList agents = view.value("agents").toList();
        // An unsafe id and a second "eod" are dropped.
        QCOMPARE(agents.size(), 6);
        QStringList ids;
        for (const auto &a : agents)
            ids << a.toMap().value("id").toString();
        QCOMPARE(ids, QStringList({"meetings-refresh", "afternoon", "eod", "self-report", "kit-update", "garden"}));

        const QVariantMap eod = agents.at(2).toMap();
        QCOMPARE(eod.value("unit").toString(), QString("jarvis-eod"));
        QCOMPARE(eod.value("name").toString(), QString("End-of-day wrap"));
        QCOMPARE(eod.value("group").toString(), QString("day"));
        QCOMPARE(eod.value("state").toString(), QString("ok"));
        QCOMPARE(eod.value("lastMs").toLongLong(), 1796112000000LL);
        QCOMPARE(eod.value("nextMs").toLongLong(), 1796119200000LL);
        QCOMPARE(eod.value("schedule").toString(), QString("Mon..Fri 18:00"));
        QCOMPARE(eod.value("summary").toString(), QString("Quiet Friday, nothing ticked off."));
        QCOMPARE(eod.value("sessionId").toString(), QString("0b7f3c1e-2d4a-4e59-9a61-3f0c8d2e7b15"));
        QCOMPARE(eod.value("jobId").toString(), QString("1201-180000-123"));
        QCOMPARE(eod.value("brief").toString(), QString("/opt/kit/briefs/eod/BRIEF.md"));
        QCOMPARE(eod.value("questions").toInt(), 1);
        QCOMPARE(eod.value("suggestions").toInt(), 2);

        const QVariantMap report = agents.at(3).toMap();
        QCOMPARE(report.value("state").toString(), QString("running"));
        QVERIFY(report.value("running").toBool());
        QCOMPARE(report.value("nextMs").toLongLong(), 0LL);  // null
        const QVariantMap update = agents.at(4).toMap();
        QCOMPARE(update.value("state").toString(), QString("off"));
        QCOMPARE(update.value("lastMs").toLongLong(), 0LL);
        // A block the groups don't have: Other.
        QCOMPARE(agents.at(5).toMap().value("group").toString(), QString("other"));

        const QVariantList groups = view.value("groups").toList();
        QStringList keys;
        for (const auto &g : groups)
            keys << g.toMap().value("key").toString();
        QCOMPARE(keys, QStringList({"day", "reports", "system", "other"}));
        QCOMPARE(groups.at(0).toMap().value("title").toString(), QString("Your day"));
        QCOMPARE(groups.at(0).toMap().value("side").toInt(), 0);
        QCOMPARE(groups.at(1).toMap().value("side").toInt(), 1);
        // Other goes on the side with fewer agents (three on the left, two on the right).
        QCOMPARE(groups.at(3).toMap().value("side").toInt(), 1);

        QCOMPARE(view.value("running").toInt(), 1);
        QCOMPARE(view.value("waiting").toInt(), 1);
        QCOMPARE(view.value("nextReviewMs").toLongLong(), 1796121300000LL);
        QCOMPARE(view.value("you").toString(), QString("Sam"));

        // Contract v2: the longer text, the review in progress, the look.
        QCOMPARE(eod.value("detail").toString(),
                 QString("End-of-day wrap\n\nQuiet Friday, nothing ticked off.\n- The Acme review is still not in the calendar."));
        QCOMPARE(agents.at(1).toMap().value("detail").toString().count('\n'), 2);
        QCOMPARE(report.value("detail").toString().size(), 3000);  // never more than the contract allows
        QVERIFY(update.value("detail").toString().isEmpty());
        QVERIFY(view.value("reviewRunning").toBool());
        QCOMPARE(view.value("theme").toString(), QString("hud"));
        // Purposes: none unless jarvis-agents gives some; sorted by group unless it says purpose.
        QVERIFY(view.value("purposes").toList().isEmpty());
        QCOMPARE(view.value("groupBy").toString(), QString("groups"));
        QCOMPARE(eod.value("purpose").toString(), QString());
        const QVariantMap sorted = Kit::parseAgentsView(R"({"groupBy": "purpose",
            "agents": [{"id": "leads", "group": "day", "purpose": "sales"}, {"id": "eod", "purpose": "gone"}],
            "purposes": [{"key": "sales", "title": " Sales ", "side": 1}, {"key": "marketing", "title": "Marketing"},
                         {"key": "sales", "title": "Twice"}, {"key": "other", "title": "Other"}, {"key": ""}]})");
        QCOMPARE(sorted.value("groupBy").toString(), QString("purpose"));
        const QVariantList purposes = sorted.value("purposes").toList();
        QCOMPARE(purposes.size(), 2);   // a key twice, "other" and no key are dropped; one without agents stays
        QCOMPARE(purposes.at(0).toMap().value("title").toString(), QString("Sales"));
        QCOMPARE(purposes.at(0).toMap().value("side").toInt(), 1);
        QCOMPARE(purposes.at(1).toMap().value("key").toString(), QString("marketing"));
        QCOMPARE(sorted.value("agents").toList().at(0).toMap().value("purpose").toString(), QString("sales"));
        // a purpose that isn't listed is no purpose
        QCOMPARE(sorted.value("agents").toList().at(1).toMap().value("purpose").toString(), QString());

        // Plain whenever jarvis-agents doesn't say HUD; no name means "you".
        const QVariantMap bare = Kit::parseAgentsView("{\"agents\": [], \"theme\": \"neon\", \"you\": \"\"}");
        QCOMPARE(bare.value("theme").toString(), QString("plain"));
        QVERIFY(!bare.value("reviewRunning").toBool());
        QCOMPARE(bare.value("you").toString(), QString());
        QCOMPARE(Kit::parseAgentsView("{\"agents\": []}").value("theme").toString(), QString("plain"));
        // A title of the person's own for the Other block is kept.
        const QVariantMap misc = Kit::parseAgentsView(
            "{\"agents\": [{\"id\": \"a\", \"group\": \"x\"}], \"groups\": [{\"key\": \"other\", \"title\": \"Misc\", \"side\": 1}]}");
        QCOMPARE(misc.value("groups").toList().last().toMap().value("title").toString(), QString("Misc"));

        // What each agent works with: the page shows these services' marks. A thing that is
        // no tool, an id that is no slug and a second "gmail" are dropped; a tool with no
        // name goes by its id, and only `true` means its last run used it.
        const auto toolLine = [](const QVariantMap &agent) {
            QStringList line;
            for (const auto &t : agent.value("tools").toList())
                line << t.toMap().value("id").toString() + "=" + t.toMap().value("name").toString()
                            + (t.toMap().value("used").toBool() ? "*" : "");
            return line.join(", ");
        };
        QCOMPARE(toolLine(agents.at(0).toMap()), QString("calendar=Google Calendar*"));
        QCOMPARE(toolLine(eod), QString("gmail=Gmail*, calendar=Google Calendar, acme-crm=Acme CRM, web=web"));
        QCOMPARE(toolLine(report), QString());
        QVERIFY(report.contains("tools"));
        QVariantList many;
        for (int i = 0; i < 12; ++i)
            many << QVariantMap{{"id", QString("tool-%1").arg(i)}, {"name", QString("Tool %1").arg(i)}};
        const QByteArray crowded = QJsonDocument(QJsonObject{{"agents", QJsonArray{QJsonObject{
            {"id", "a"}, {"tools", QJsonArray::fromVariantList(many)}}}}}).toJson();
        QCOMPARE(Kit::parseAgentsView(crowded).value("agents").toList().first().toMap().value("tools").toList().size(), 8);
        QVERIFY(Kit::parseAgentsView("{\"agents\": [{\"id\": \"a\", \"tools\": \"gmail\"}]}")
                    .value("agents").toList().first().toMap().value("tools").toList().isEmpty());

        QVERIFY(!Kit::parseAgentsView("not json").value("ok").toBool());
        QVERIFY(!Kit::parseAgentsView("[]").value("ok").toBool());
        QVERIFY(!Kit::parseAgentsView("{\"agents\": 3}").value("ok").toBool());
        QVERIFY(Kit::parseAgentsView("{\"agents\": []}").value("ok").toBool());
    }

    void progressFollowsTheContract()
    {
        // jarvis-progress --json: the running agents with a measured estimate, or none
        const QByteArray json = R"({"count": 2, "summary": {"text": "2 running · next ~25 min"}, "running": [
            {"id": "a1", "source": "subagent", "description": "Build the pricing page", "kindLabel": "app build",
             "elapsedMin": 10.2, "toolCalls": 14, "lastAction": "Bash: Run the tests", "state": "running",
             "progress": 0.29, "leftMin": 25.0, "leftLowMin": 8, "history": {"n": 6, "text": "like 6 past app builds, median 35 min"}},
            {"id": "l1", "source": "loop", "description": "Loop job", "kindLabel": "loop job", "elapsedMin": 70,
             "toolCalls": null, "lastAction": "", "state": "long", "progress": 7, "leftMin": null,
             "history": {"text": "like 9 past loop jobs, median 47 min"}}],
            "accuracy": {"days": 14, "n": 120, "withinPct": 78, "missMin": 6.5}})";
        const QVariantMap parsed = Kit::parseProgress(json);
        QVERIFY(parsed.value("ok").toBool());
        QCOMPARE(parsed.value("count").toInt(), 2);
        QCOMPARE(parsed.value("summary").toString(), QString("2 running · next ~25 min"));
        const QVariantMap a = parsed.value("running").toList().at(0).toMap();
        QCOMPARE(a.value("description").toString(), QString("Build the pricing page"));
        QCOMPARE(a.value("toolCalls").toInt(), 14);
        QCOMPARE(a.value("leftMin").toDouble(), 25.0);
        QCOMPARE(a.value("leftLowMin").toDouble(), 8.0);
        QCOMPARE(parsed.value("scored").toInt(), 120);
        QCOMPARE(parsed.value("withinPct").toInt(), 78);
        QCOMPARE(a.value("history").toString(), QString("like 6 past app builds, median 35 min"));
        const QVariantMap l = parsed.value("running").toList().at(1).toMap();
        QCOMPARE(l.value("toolCalls").toInt(), -1);     // a loop job has no tool count
        QCOMPARE(l.value("leftMin").toDouble(), -1.0);  // too few ever ran this long: no time
        QCOMPARE(l.value("leftLowMin").toDouble(), -1.0);
        QCOMPARE(l.value("progress").toDouble(), 1.0);  // kept inside the bar
        QVERIFY(!Kit::parseProgress("not json").value("ok").toBool());
        QCOMPARE(Kit::parseProgress("{}").value("count").toInt(), 0);
        QCOMPARE(Kit::parseProgress("{}").value("scored").toInt(), 0);  // a kit from before the log
    }

    void agentSuggestionsAndChatFollowTheContract()
    {
        const QVariantMap parsed = Kit::parseAgentSuggestions(fixture("agents/suggestions.json"));
        QVERIFY(parsed.value("ok").toBool());
        const QVariantList items = parsed.value("items").toList();
        QCOMPARE(items.size(), 6);  // the id with a space is dropped
        const QVariantMap question = items.at(0).toMap();
        QCOMPARE(question.value("why").toString(), QString("It came up in three wraps this week and isn't in the calendar."));
        QCOMPARE(question.value("change").toString(), QString("Add the Acme review, Wednesday 16:00, to the calendar."));
        QVERIFY(!question.value("confirm").toBool());
        QCOMPARE(question.value("kind").toString(), QString("question"));
        QCOMPARE(question.value("agent").toString(), QString("eod"));
        QCOMPARE(question.value("answers").toStringList(), QStringList({"Yes, book it", "No"}));
        QCOMPARE(question.value("status").toString(), QString("pending"));
        const QVariantMap note = items.at(1).toMap();
        QCOMPARE(note.value("from").toString(), QString("meetings-refresh"));
        QCOMPARE(note.value("to").toString(), QString("eod"));
        // Contract v2: being applied, or failed with a plain reason.
        QCOMPARE(items.at(2).toMap().value("status").toString(), QString("applying"));
        const QVariantMap failed = items.at(3).toMap();
        QCOMPARE(failed.value("status").toString(), QString("failed"));
        QCOMPARE(failed.value("error").toString(),
                 QString("The job stopped before it finished (it ran for more than 30 minutes)."));
        const QVariantMap odd = items.at(4).toMap();
        QCOMPARE(odd.value("kind").toString(), QString("improve"));
        QCOMPARE(odd.value("agent").toString(), QString("garden"));  // from "to" when "agent" is missing
        QCOMPARE(odd.value("status").toString(), QString("pending"));  // an unknown status reads as pending
        QVERIFY(odd.value("error").toString().isEmpty());              // and only a failed one has a reason
        QCOMPARE(odd.value("change").toString(), QString());           // no detail, no change
        const QVariantMap job = items.at(5).toMap();
        QVERIFY(job.value("startsJob").toBool());
        QVERIFY(job.value("confirm").toBool());
        QCOMPARE(job.value("change").toString(),
                 QString("List the reports older than 90 days in ~/Work/reports and move them into ~/Work/reports/archive."));
        QCOMPARE(job.value("said").toString(), QString("tidy up the old reports please"));
        QCOMPARE(parsed.value("settings").toMap().value("notesGoAhead").toBool(), true);
        QCOMPARE(parsed.value("settings").toMap().value("improvementsGoAhead").toBool(), false);
        QVERIFY(!Kit::parseAgentSuggestions("{}").value("ok").toBool());

        const QVariantList chat = Kit::parseAgentChat(fixture("agents/chat-eod.json"));
        QCOMPARE(chat.size(), 2);  // the blank one is dropped
        QCOMPARE(chat.at(0).toMap().value("who").toString(), QString("you"));
        QCOMPARE(chat.at(1).toMap().value("who").toString(), QString("agent"));
        QCOMPARE(chat.at(1).toMap().value("atMs").toLongLong(), 1796112615000LL);

        QVERIFY(Kit::isAgentId("meetings-refresh"));
        QVERIFY(Kit::isAgentId("s-1201-q1"));
        QVERIFY(!Kit::isAgentId("-rf"));
        QVERIFY(!Kit::isAgentId("../x"));
        QVERIFY(!Kit::isAgentId(""));
    }

    void agentsTabFallsBackWithoutJarvisAgents()
    {
        // The kit, but from before jarvis-agents: the Agents tab keeps its list.
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        Kit kit(paths);
        QVERIFY(kit.available());
        QVERIFY(!kit.hasAgentsView());
        QSignalSpy problems(&kit, &Kit::problem);
        kit.loadAgentsView();
        QVERIFY(!kit.agentsViewLoaded());
        QVERIFY(kit.agentsView().isEmpty());
        QVERIFY(!kit.agentAsk("eod", "hello"));
        kit.agentTalk("eod");
        QCOMPARE(problems.size(), 1);
        QVERIFY(problems.first().first().toString().contains("newer kit"));

        // No kit at all: nothing either.
        QTemporaryDir empty;
        Kit none(kitPaths(empty));
        QVERIFY(!none.hasAgentsView());

        // Installed later (a kit update): the next load finds it.
        script(paths.bin + "/jarvis-agents", "#!/bin/sh\n[ \"$1\" = list ] && echo '{\"agents\": [], \"groups\": []}'\nexit 0\n");
        QVERIFY(kit.hasAgentsView());
        kit.loadAgentsView();
        QTRY_VERIFY(kit.agentsViewLoaded());
        QVERIFY(kit.agentsViewError().isEmpty());
    }

    void agentsViewRunsJarvisAgentsWithFixedArguments()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("agents.log");
        const QString report = dir.filePath("result.md");
        write(report, "# End-of-day wrap\n\nQuiet Friday.\n");
        write(dir.filePath("list.json"), fixture("agents/list.json").replace("REPORT_PATH", report.toUtf8())
                                             .replace("\"reviewRunning\": true", "\"reviewRunning\": false"));
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\nline=; for a in \"$@\"; do line=\"$line[$a]\"; done\necho \"$line\" >> '%1'\ncase \"$1\" in\n"
            "list) cat '%2';;\nsuggestions) cat '%3';;\nchat) cat '%4';;\n"
            "ask) echo 'Little was ticked off, so the wrap was short.';;\n"
            "talk) echo \"Opened a terminal for $2.\";;\n"
            "run) echo \"$2 is already running.\" >&2; exit 1;;\n"
            "*) echo ok;;\nesac\n")
            .arg(log, dir.filePath("list.json"), QString(FIXTURES "/agents/suggestions.json"), QString(FIXTURES "/agents/chat-eod.json")));
        Kit kit(paths);
        QVERIFY(kit.hasAgentsView());
        kit.loadAgentsView();
        QTRY_COMPARE(kit.agentsView().value("agents").toList().size(), 6);
        QTRY_COMPARE(kit.agentSuggestions().size(), 6);
        QVERIFY(kit.agentSettings().value("notesGoAhead").toBool());
        QCOMPARE(kit.agentReport("eod"), QString("# End-of-day wrap\n\nQuiet Friday.\n"));
        QVERIFY(kit.agentReport("garden").isEmpty());
        QVERIFY(readFile(log).contains("[list][--json]"));
        QVERIFY(readFile(log).contains("[suggestions][--json]"));

        // Ask: shown at once, the reply follows, then the conversation as kept.
        QVERIFY(kit.agentAsk("eod", "-why so short; rm -rf ~"));
        QVERIFY(kit.agentAsking().contains("eod"));
        QCOMPARE(kit.agentChats().value("eod").toList().size(), 1);
        QVERIFY(!kit.agentAsk("eod", "again"));  // one at a time
        QTRY_VERIFY(kit.agentAsking().isEmpty());
        QTRY_COMPARE(kit.agentChats().value("eod").toList().first().toMap().value("text").toString(),
                     QString("Why was Friday's wrap so short?"));
        // One argument, as typed (a leading dash can't read as an option); no shell.
        QVERIFY(readFile(log).contains("[ask][eod][ -why so short; rm -rf ~]"));
        QVERIFY(readFile(log).contains("[chat][eod][--json]"));

        QSignalSpy done(&kit, &Kit::done);
        QSignalSpy problems(&kit, &Kit::problem);
        kit.agentTalk("eod");
        QTRY_COMPARE(done.size(), 1);
        QCOMPARE(done.first().first().toString(), QString("Opened a terminal for eod."));
        kit.agentRun("eod");
        QTRY_COMPARE(problems.size(), 1);
        QCOMPARE(problems.first().first().toString(), QString("eod is already running."));

        kit.agentTalk("../x");
        kit.suggestionApply("s-1201-i1");
        QVERIFY(kit.agentPending().contains("s-1201-i1"));
        kit.suggestionAnswer("s-1201-q1", "Yes, book it");
        kit.suggestionSkip("s-1201-n1");
        kit.agentsSetting("improvements", true);
        QVERIFY(kit.agentSettings().value("improvementsGoAhead").toBool());  // shown at once
        kit.agentsSetting("everything", true);
        kit.agentsReview("eod");
        QVERIFY(kit.reviewRunning());
        QTRY_VERIFY(!kit.reviewRunning());
        QTRY_VERIFY(kit.agentPending().isEmpty());
        QTRY_VERIFY(readFile(log).contains("[settings][improvements][on]"));
        const QByteArray calls = readFile(log);
        QVERIFY(calls.contains("[apply][s-1201-i1]"));
        QVERIFY(calls.contains("[answer][s-1201-q1][Yes, book it]"));
        QVERIFY(calls.contains("[skip][s-1201-n1]"));
        QVERIFY(calls.contains("[settings][improvements][on]"));
        QVERIFY(calls.contains("[review][eod]"));
        QVERIFY(!calls.contains("../x"));
        QVERIFY(!calls.contains("everything"));
        QVERIFY(!calls.contains("council"));
    }

    void agentsSwitchOnAndOffWithFixedArguments()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("agents.log");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\nline=; for a in \"$@\"; do line=\"$line[$a]\"; done\necho \"$line\" >> '%1'\ncase \"$1\" in\n"
            "list) echo '{\"agents\": []}';;\nsuggestions) echo '{\"items\": []}';;\n"
            "enable) echo 'Switched on End-of-day wrap: next run today at 18:00.';;\n"
            "disable) echo \"Couldn't switch Night shift off: systemctl said Access denied\" >&2; exit 1;;\n"
            "*) echo ok;;\nesac\n").arg(log));
        Kit kit(paths);
        QSignalSpy done(&kit, &Kit::done);
        QSignalSpy problems(&kit, &Kit::problem);

        // Switch On: exactly `enable <id>`, jarvis-agents' line as the toast, then the view again.
        kit.agentEnable("eod");
        QTRY_COMPARE(done.size(), 1);
        QCOMPARE(done.first().first().toString(), QString("Switched on End-of-day wrap: next run today at 18:00."));
        QVERIFY(readFile(log).startsWith("[enable][eod]\n"));
        QTRY_COMPARE(readFile(log).count("[list][--json]"), 1);
        QTRY_COMPARE(readFile(log).count("[suggestions][--json]"), 1);

        // Switch Off refused: its plain reason, and the view is read again all the same.
        const int lists = readFile(log).count("[list][--json]");
        kit.agentDisable("night");
        QTRY_COMPARE(problems.size(), 1);
        QCOMPARE(problems.first().first().toString(), QString("Couldn't switch Night shift off: systemctl said Access denied"));
        QTRY_COMPARE(readFile(log).count("[list][--json]"), lists + 1);
        QVERIFY(readFile(log).contains("[disable][night]"));

        // Anything that isn't an agent's id runs nothing.
        kit.agentEnable("--now");
        kit.agentDisable("../eod");
        kit.agentEnable("");
        QTest::qWait(300);
        QVERIFY(!readFile(log).contains("--now"));
        QVERIFY(!readFile(log).contains("../eod"));
        QCOMPARE(readFile(log).count("[enable]"), 1);
    }

    void agentsThemeSwitchesAtOnceAndIsKept()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("agents.log");
        const QString view = paths.config + "/agents-view.json";
        QDir().mkpath(paths.config);
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        // Like jarvis-agents: the look lives in agents-view.json, and a list
        // takes a moment, so one is still being read when the look changes.
        script(paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\nline=; for a in \"$@\"; do line=\"$line[$a]\"; done\necho \"$line\" >> '%1'\ncase \"$1\" in\n"
            "list) t=$(sed -n 's/.*\"theme\": \"\\([a-z]*\\)\".*/\\1/p' '%2'); sleep 0.4; "
            "echo \"{\\\"agents\\\": [], \\\"theme\\\": \\\"${t:-plain}\\\"}\";;\n"
            "settings) [ \"$2\" = theme ] && printf '{\"theme\": \"%s\"}\\n' \"$3\" > '%2.new' && mv '%2.new' '%2'; "
            "echo \"Agents look: $3.\";;\n"
            "*) echo '{\"items\": []}';;\nesac\n").arg(log, view));
        write(view, "{\"theme\": \"hud\"}\n");
        Kit kit(paths);
        QCOMPARE(kit.agentsTheme(), QString("hud"));  // from the file, before jarvis-agents answers
        kit.loadAgentsView();
        QTest::qWait(700);
        QCOMPARE(kit.agentsTheme(), QString("hud"));

        // Switched while a list is being read: the look changes at once and
        // that list (read before the switch) doesn't change it back.
        kit.loadAgentsView();
        QSignalSpy changed(&kit, &Kit::agentsViewChanged);
        kit.setAgentsTheme("plain");
        QCOMPARE(kit.agentsTheme(), QString("plain"));
        QVERIFY(changed.size() >= 1);
        QTest::qWait(1500);
        QCOMPARE(kit.agentsTheme(), QString("plain"));
        QTRY_VERIFY(readFile(log).contains("[settings][theme][plain]"));
        QTRY_VERIFY(readFile(view).contains("plain"));

        kit.setAgentsTheme("neon");  // not a look: nothing runs
        kit.setAgentsTheme("hud");
        QCOMPARE(kit.agentsTheme(), QString("hud"));
        QTRY_VERIFY(readFile(log).contains("[settings][theme][hud]"));
        QVERIFY(!readFile(log).contains("neon"));
        QTest::qWait(500);
        QCOMPARE(kit.agentsTheme(), QString("hud"));  // kept: the file says so too
    }

    void reviewRunningFollowsTheListAndReloadsAreNotLost()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("agents.log");
        const QString running = dir.filePath("running");
        write(running, "true");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\necho \"$1\" >> '%1'\ncase \"$1\" in\n"
            "list) sleep 0.3; echo \"{\\\"agents\\\": [], \\\"reviewRunning\\\": $(cat '%2')}\";;\n"
            "suggestions) sleep 0.3; echo '{\"items\": []}';;\n"
            "*) echo ok;;\nesac\n").arg(log, running));
        Kit kit(paths);
        // A review someone else started (the timer, a terminal) shows here too,
        // and this window doesn't start a second one.
        kit.loadAgentsView();
        QTRY_VERIFY(kit.reviewRunning());
        kit.agentsReview("");
        QTest::qWait(400);
        QVERIFY(!readFile(log).contains("review"));
        write(running, "false");

        // Asked again while a load runs: it runs again once that one ends, so
        // what happened in between (an approve, a run) shows without waiting.
        const int before = readFile(log).count("list\n");
        kit.loadAgentsView();
        kit.loadAgentsView();
        kit.loadAgentsView();
        QTRY_COMPARE(readFile(log).count("list\n"), before + 2);
        QTRY_COMPARE(readFile(log).count("suggestions\n"), before + 2);
        QTRY_VERIFY(!kit.reviewRunning());
    }

    void viewArgumentsAreRead()
    {
        QString error;
        QCOMPARE(ViewRequests::parse({"jarvis-chat"}, &error), QString());
        QVERIFY(error.isEmpty());
        QCOMPARE(ViewRequests::parse({"jarvis-chat", "--view", "agents"}, &error), QString("agents"));
        QCOMPARE(ViewRequests::parse({"jarvis-chat", "--view=Usage"}, &error), QString("usage"));
        for (const char *view : {"today", "work", "night", "controls", "chat"})
            QCOMPARE(ViewRequests::parse({"jarvis-chat", "--view", view}), QString(view));
        QCOMPARE(ViewRequests::parse({"jarvis-chat", "--view", "robots"}, &error), QString());
        QVERIFY(error.contains("robots") && error.contains("agents"));
        error.clear();
        QCOMPARE(ViewRequests::parse({"jarvis-chat", "--view"}, &error), QString());
        QVERIFY(error.contains("needs the name of a view"));
        // The Mac's `open -a "Jarvis Chat" --args --view agents` adds a -psn argument on older systems.
        QCOMPARE(ViewRequests::parse({"Jarvis Chat", "-psn_0_12345", "--view", "agents"}), QString("agents"));
        QVERIFY(ViewRequests::defaultName().endsWith("/jarvis-chat.sock"));
    }

    void aReportToContinueIsReadAndHandedOver()
    {
        QTemporaryDir dir;
        const QString report = dir.filePath("result.md");
        write(report, "# Offer\n\n1. Answer the open questions\n");
        QString error;
        QCOMPARE(ViewRequests::parseReport({"jarvis-chat"}, &error), QString());
        QVERIFY(error.isEmpty());
        QCOMPARE(ViewRequests::parseReport({"jarvis-chat", "--continue-report", report}, &error), report);
        QCOMPARE(ViewRequests::parseReport({"jarvis-chat", "--continue-report=" + report}, &error), report);
        // only a Markdown or text file that is there
        QCOMPARE(ViewRequests::parseReport({"jarvis-chat", "--continue-report", dir.filePath("gone.md")}, &error), QString());
        QVERIFY(error.contains("--continue-report"));
        write(dir.filePath("app.sh"), "#!/bin/sh\n");
        QCOMPARE(ViewRequests::parseReport({"jarvis-chat", "--continue-report", dir.filePath("app.sh")}), QString());

        // a second launch hands the report to the open window
        const QString name = dir.filePath("report.sock");
        ViewRequests first;
        QCOMPARE(first.start(name), ViewRequests::Listening);
        QSignalSpy asked(&first, &ViewRequests::reportRequested);
        bool handed = false;
        std::thread launch([&] { handed = ViewRequests::forwardReport(report, name, 3000); });
        QTRY_COMPARE(asked.size(), 1);
        launch.join();
        QVERIFY(handed);
        QCOMPARE(asked.first().first().toString(), report);
        QVERIFY(!ViewRequests::forwardReport(dir.filePath("gone.md"), name, 300));
        QCOMPARE(asked.size(), 1);
    }

    void aLaunchCanAskForTheConversationOfASession()
    {
        const QString session = "da373f13-ea2a-40e1-ada9-e1f1b0d02d83";
        QString error;
        QCOMPARE(ViewRequests::parseConversation({"jarvis-chat"}, &error), QString());
        QVERIFY(error.isEmpty());
        QCOMPARE(ViewRequests::parseConversation({"jarvis-chat", "--conversation", session}, &error), session);
        QCOMPARE(ViewRequests::parseConversation({"jarvis-chat", "--conversation=" + session}, &error), session);
        QVERIFY(error.isEmpty());
        // nothing but a plain id gets through
        QCOMPARE(ViewRequests::parseConversation({"jarvis-chat", "--conversation", "../../etc/passwd"}, &error), QString());
        QVERIFY(error.contains("--conversation"));
        QCOMPARE(ViewRequests::parseConversation({"jarvis-chat", "--conversation"}), QString());
        QVERIFY(!ViewRequests::isSession("a b"));
        QVERIFY(!ViewRequests::isSession("short"));

        // a second launch hands the session to the open window
        QTemporaryDir dir;
        const QString name = dir.filePath("conversation.sock");
        ViewRequests first;
        QCOMPARE(first.start(name), ViewRequests::Listening);
        QSignalSpy asked(&first, &ViewRequests::conversationRequested);
        bool handed = false;
        std::thread launch([&] { handed = ViewRequests::forwardConversation(session, name, 3000); });
        QTRY_COMPARE(asked.size(), 1);
        launch.join();
        QVERIFY(handed);
        QCOMPARE(asked.first().first().toString(), session);
        QVERIFY(!ViewRequests::forwardConversation("rm -rf /", name, 300));
        QCOMPARE(asked.size(), 1);
    }

    void theBriefsTasksAreCheckboxes()
    {
        const QVariantMap tasks = Kit::parseTasks(
            R"({"tasks":[{"id":1,"text":"Pay","owner":"me"},{"id":2,"text":"Tidy","owner":"claude"},{"id":5,"text":"Withdraw","owner":"me","done":"2026-12-09 10:00"}]})");
        QCOMPARE(tasks, QVariantMap({{"1", false}, {"5", true}}));   // Claude's night list isn't yours
        const QString md = Kit::briefWithTasks(
            "## Open tasks\n- [ ] #1 Pay the fee\n- [ ] #5 Withdraw the payout\n- [ ] #9 Gone from the list\n- plain line #1\n", tasks);
        QVERIFY(md.contains("- [☐](jtask:1) #1 Pay the fee"));
        QVERIFY(md.contains("- [☑](jtask:5) ~~#5 Withdraw the payout~~"));
        QVERIFY(md.contains("- [ ] #9 Gone from the list"));   // not on the list: left as it was
        QVERIFY(md.contains("- plain line #1"));

        // ticking one runs jtask done <id> (unticking: undo), then reads the list again
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("jtask.log");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jtask", QString("#!/bin/sh\necho \"$*\" >> '%1'\n"
                                             "echo '{\"tasks\":[{\"id\":1,\"text\":\"Pay\",\"owner\":\"me\",\"done\":\"x\"}]}'\n").arg(log));
        Kit kit(paths);
        QSignalSpy changed(&kit, &Kit::tasksChanged);
        kit.setTaskDone(1, true);
        QCOMPARE(kit.tasks().value("1").toBool(), true);   // shown at once
        QTRY_VERIFY(readFile(log).contains("done 1"));
        QTRY_VERIFY(readFile(log).contains("json"));
        kit.setTaskDone(1, false);
        QTRY_VERIFY(readFile(log).contains("undo 1"));
        kit.setTaskDone(-3, true);
        QVERIFY(!readFile(log).contains("-3"));

        // a job's report: its file, and the folder the job worked in
        QDir(paths.share).mkpath("jobs/1209-1");
        write(paths.share + "/jobs/1209-1/result.md", "# Report");
        write(paths.share + "/jobs/1209-1/job.json", QString(R"({"id":"1209-1","cwd":"%1"})").arg(dir.path()).toUtf8());
        QCOMPARE(kit.jobReportPath("1209-1"), paths.share + "/jobs/1209-1/result.md");
        QVERIFY(kit.jobReportPath("../x").isEmpty());
        QCOMPARE(kit.reportFolder(kit.jobReportPath("1209-1")), dir.path());
        QVERIFY(kit.reportFolder(dir.filePath("notes.md")).isEmpty());
    }

    void aSecondLaunchHandsItsViewToTheOpenWindow()
    {
        const QString name = QStringLiteral("jarvis-chat-test-%1").arg(QCoreApplication::applicationPid());
        // Nobody listening: the launch opens a window of its own.
        QVERIFY(!ViewRequests::forward("agents", name, 300));

        ViewRequests first;
        QVERIFY(first.listen(name));
        QSignalSpy asked(&first, &ViewRequests::viewRequested);
        // A second window doesn't take the name over.
        ViewRequests second;
        QVERIFY(!second.listen(name));

        bool handed = false;
        std::thread launch([&] { handed = ViewRequests::forward("agents", name, 3000); });
        QTRY_COMPARE(asked.size(), 1);
        launch.join();
        QVERIFY(handed);
        QCOMPARE(asked.first().first().toString(), QString("agents"));
        // Only real views are handed over.
        QVERIFY(!ViewRequests::forward("rm -rf", name, 300));
        QCOMPARE(asked.size(), 1);
    }

    void aSecondLaunchWhileTheFirstStartsIsHandedOver()
    {
        QTemporaryDir dir;
        const QString name = dir.filePath("view.sock");
        // The first window listens before its slow start, and only answers
        // once it is up (here: two seconds later). A launch in between waits
        // for it instead of opening a second window.
        ViewRequests first;
        QCOMPARE(first.start(name), ViewRequests::Listening);
        QSignalSpy asked(&first, &ViewRequests::viewRequested);
        ViewRequests::Start second = ViewRequests::Alone;
        std::thread launch([&] {
            ViewRequests other("agents");
            second = other.start(name);
        });
        std::this_thread::sleep_for(std::chrono::milliseconds(2000));
        QTRY_COMPARE(asked.size(), 1);
        launch.join();
        QCOMPARE(second, ViewRequests::HandedOver);
        QCOMPARE(asked.first().first().toString(), QString("agents"));

        // A plain launch (no view) while one is open is a second window, as before.
        ViewRequests plain;
        QCOMPARE(plain.start(name), ViewRequests::Alone);
        // No socket to use: nothing is handed over or listened on.
        ViewRequests none("agents");
        QCOMPARE(none.start(QString()), ViewRequests::Alone);
        QVERIFY(!ViewRequests::forward("agents", QString(), 300));
    }

    void theViewSocketIsInAFolderOnlyThisUserCanWriteTo()
    {
#if defined(Q_OS_UNIX) && !defined(Q_OS_MACOS)
        const QByteArray runtime = qgetenv("XDG_RUNTIME_DIR"), tmp = qgetenv("TMPDIR");
        QTemporaryDir dir;
        // XDG_RUNTIME_DIR when it is this user's own and private.
        const QString own = dir.filePath("run");
        QVERIFY(QDir().mkpath(own));
        QFile::setPermissions(own, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        qputenv("XDG_RUNTIME_DIR", own.toUtf8());
        QCOMPARE(ViewRequests::defaultName(), own + "/jarvis-chat.sock");

        // Not private (anyone can write there), or not set: a folder of its
        // own under the temporary folder, mode 700, never a bare name in /tmp.
        const QString shared = dir.filePath("shared"), temp = dir.filePath("tmp");
        QVERIFY(QDir().mkpath(shared));
        QVERIFY(QDir().mkpath(temp));
        QVERIFY(::chmod(QFile::encodeName(shared).constData(), 01777) == 0);
        QVERIFY(::chmod(QFile::encodeName(temp).constData(), 01777) == 0);
        qputenv("TMPDIR", temp.toUtf8());
        const QString mine = temp + QStringLiteral("/jarvis-chat-run-%1").arg(uint(::getuid()));
        for (const QByteArray &value : {shared.toUtf8(), QByteArray()}) {
            if (value.isEmpty())
                qunsetenv("XDG_RUNTIME_DIR");
            else
                qputenv("XDG_RUNTIME_DIR", value);
            QCOMPARE(ViewRequests::defaultName(), mine + "/jarvis-chat.sock");
            struct stat st;
            QVERIFY(::stat(QFile::encodeName(mine).constData(), &st) == 0);
            QCOMPARE(int(st.st_mode & 0777), 0700);
        }
        // It listens and hands over there.
        {
            ViewRequests window;
            QCOMPARE(window.start(), ViewRequests::Listening);
            QSignalSpy asked(&window, &ViewRequests::viewRequested);
            bool handed = false;
            std::thread launch([&] { handed = ViewRequests::forward("usage"); });
            QTRY_COMPARE(asked.size(), 1);
            launch.join();
            QVERIFY(handed);
        }
        // Someone else made that folder first: it isn't used (each launch
        // opens its own window rather than talk to another user's socket).
        QVERIFY(QDir(mine).removeRecursively());
        if (::getuid() == 0) {
            QVERIFY(QDir().mkpath(mine));
            QVERIFY(::chown(QFile::encodeName(mine).constData(), 65534, 65534) == 0);
            QCOMPARE(ViewRequests::defaultName(), QString());
        }
        // A link in its place is not a folder of its own either.
        QDir(mine).removeRecursively();
        QVERIFY(QFile::link(shared, mine));
        QCOMPARE(ViewRequests::defaultName(), QString());
        QFile::remove(mine);

        if (runtime.isNull()) qunsetenv("XDG_RUNTIME_DIR"); else qputenv("XDG_RUNTIME_DIR", runtime);
        if (tmp.isNull()) qunsetenv("TMPDIR"); else qputenv("TMPDIR", tmp);
#else
        QSKIP("Linux only: a Mac's temporary folder is already per user");
#endif
    }

    void aJobToApproveShowsAllOfItsTextFirst()
    {
        const QString job = QStringLiteral(
            "Move the report files older than 90 days in ~/Work/reports into ~/Work/reports/archive, keeping their "
            "names. Then delete the empty folders left behind and list what moved and what was deleted, with sizes. "
            "Don't touch anything else in ~/Work.");
        const QString chatWhy = QStringLiteral("You in a quick chat: tidy up the old reports please");
        // jarvis-agents as it is now: "why", "change" and "startsJob" of their own, next to "detail".
        const QJsonObject proposed{{"id", "s-1201-j2"}, {"agent", "eod"}, {"kind", "question"},
                                   {"title", "Start a job: Move the report files older than 90 days in ~/Work/reports…"},
                                   {"detail", chatWhy + "\n\n" + job}, {"why", chatWhy}, {"change", job},
                                   {"startsJob", true}, {"answers", QJsonArray{"Yes, go ahead", "No"}},
                                   {"from", "eod"}, {"to", "eod"}, {"status", "pending"}};
        // A risky improvement turned into a yes-or-no question. Its why only
        // reads like a chat (a review wrote it): a reason, never words said.
        const QString cleanup = QStringLiteral("In ~/.local/bin/jarvis-watch, delete the cache folder after each run.");
        const QString forged = QStringLiteral("You in a quick chat: delete the cache every time");
        const QJsonObject risky{{"id", "s-1201-q2"}, {"agent", "watch"}, {"kind", "question"},
                                {"title", "Delete the watch cache after each run"},
                                {"detail", forged + "\n\n" + cleanup}, {"why", forged}, {"change", cleanup},
                                {"startsJob", false}, {"answers", QJsonArray{"Yes, go ahead", "No"}},
                                {"from", ""}, {"to", "watch"}, {"status", "pending"}};
        // Not a job, whatever its title says, when jarvis-agents says so.
        QJsonObject titled = risky;
        titled["id"] = "s-1201-q3";
        titled["title"] = "Start a job: delete the watch cache";
        // A question with answers of its own: its text and its reason apart.
        const QJsonObject review{{"id", "s-1201-q1"}, {"kind", "question"}, {"title", "Book the review?"},
                                 {"detail", "It came up three times.\n\nBook it for Wednesday."},
                                 {"why", "It came up three times."}, {"change", "Book it for Wednesday."},
                                 {"startsJob", false}, {"answers", QJsonArray{"Yes, book it", "No"}}, {"to", "eod"}};
        // An older jarvis-agents: only "detail", split as before.
        const QJsonObject older{{"id", "s-1201-j1"}, {"agent", "eod"}, {"kind", "question"},
                                {"title", "Start a job: Move the report files older than 90 days in ~/Work/reports…"},
                                {"detail", chatWhy + "\n\n" + job}, {"answers", QJsonArray{"Yes, go ahead", "No"}},
                                {"from", "eod"}, {"to", "eod"}, {"status", "pending"}};
        QJsonObject olderReview = older;
        olderReview["id"] = "s-1201-q4";
        olderReview["title"] = "Book the review?";
        olderReview["answers"] = QJsonArray{"Yes, book it", "No"};
        olderReview["detail"] = "It came up three times.\n\nBook it for Wednesday.";
        QJsonObject note{{"id", "s-1201-n1"}, {"kind", "note"}, {"title", "Tell the wrap"}, {"startsJob", true},
                         {"why", chatWhy}, {"change", "The 16:00 moved."}, {"from", "eod"}, {"to", "eod"}};
        const QByteArray all = QJsonDocument(QJsonObject{{"items", QJsonArray{proposed, risky, titled, review, older,
                                                                              olderReview, note}}}).toJson();
        const QVariantList items = Kit::parseAgentSuggestions(all).value("items").toList();
        QCOMPARE(items.size(), 7);

        // The job a chat proposed: all of it, and what the person said, apart.
        const QVariantMap first = items.at(0).toMap();
        QVERIFY(first.value("startsJob").toBool());
        QVERIFY(first.value("confirm").toBool());
        QCOMPARE(first.value("change").toString(), job);
        QCOMPARE(first.value("why").toString(), chatWhy);
        QCOMPARE(first.value("said").toString(), QString("tidy up the old reports please"));
        // The risky improvement: its reason and its change apart; nobody "said" it.
        const QVariantMap second = items.at(1).toMap();
        QVERIFY(!second.value("startsJob").toBool());
        QVERIFY(second.value("confirm").toBool());
        QCOMPARE(second.value("change").toString(), cleanup);
        QCOMPARE(second.value("why").toString(), forged);
        QVERIFY(second.value("said").toString().isEmpty());
        const QVariantMap third = items.at(2).toMap();
        QVERIFY(!third.value("startsJob").toBool());
        QVERIFY(third.value("said").toString().isEmpty());
        const QVariantMap fourth = items.at(3).toMap();
        QVERIFY(!fourth.value("confirm").toBool());
        QCOMPARE(fourth.value("change").toString(), QString("Book it for Wednesday."));
        QCOMPARE(fourth.value("why").toString(), QString("It came up three times."));
        // The older jarvis-agents: the job is still found and split, but its
        // chat line is never taken for the person's words.
        const QVariantMap fifth = items.at(4).toMap();
        QVERIFY(fifth.value("startsJob").toBool());
        QCOMPARE(fifth.value("change").toString(), job);
        QCOMPARE(fifth.value("why").toString(), chatWhy);
        QVERIFY(fifth.value("said").toString().isEmpty());
        const QVariantMap sixth = items.at(5).toMap();
        QVERIFY(!sixth.value("confirm").toBool());
        QCOMPARE(sixth.value("change").toString(), QString("It came up three times.\n\nBook it for Wednesday."));
        // Only a question starts a job.
        const QVariantMap seventh = items.at(6).toMap();
        QVERIFY(!seventh.value("startsJob").toBool());
        QVERIFY(seventh.value("said").toString().isEmpty());

        // On screen: the job card shows what was said, then the job's whole
        // text, unclipped, then Yes; the risky card its reason, then the change.
        const QByteArray json = QJsonDocument(QJsonObject{{"items", QJsonArray{proposed, risky}}}).toJson();
        auto rig = agentsTab(json);
        QVERIFY(rig);
        QMetaObject::invokeMethod(rig->tab, "openSuggestions");
        QTRY_VERIFY(rig->eval("suggestions.opened").toBool());
        QTest::qWait(300);
        const QList<QQuickItem *> texts = rig->visibleTexts();
        QList<QQuickItem *> answers;
        QQuickItem *whole = nullptr, *saidLabel = nullptr, *said = nullptr, *reason = nullptr, *change = nullptr;
        int saidLabels = 0;
        for (QQuickItem *text : texts) {
            const QString shown = text->property("text").toString();
            if (shown == job)
                whole = text;
            if (shown == "Yes, go ahead")
                answers << text;
            if (shown.startsWith("You said in a quick chat")) {
                saidLabel = text;
                ++saidLabels;
            }
            if (shown == "“tidy up the old reports please”")
                said = text;
            if (shown == "Why: " + forged)
                reason = text;
            if (shown == cleanup)
                change = text;
            QVERIFY2(!shown.contains("delete the cache every time") || shown == "Why: " + forged, qPrintable(shown));
        }
        QVERIFY2(whole, "the job's text is on the card");
        QVERIFY(!whole->property("truncated").toBool());
        QVERIFY(saidLabel && said && reason && change);
        QCOMPARE(saidLabels, 1);   // only the job a chat proposed
        QCOMPARE(saidLabel->property("text").toString(), QString("You said in a quick chat with End-of-day wrap:"));
        QCOMPARE(answers.size(), 2);
        const auto top = [&](QQuickItem *item) { return item->mapToItem(rig->window->contentItem(), QPointF()).y(); };
        std::sort(answers.begin(), answers.end(), [&](QQuickItem *x, QQuickItem *y) { return top(x) < top(y); });
        QVERIFY(top(saidLabel) < top(said));
        QVERIFY(top(said) < top(whole));
        QVERIFY(top(whole) < top(answers.at(0)));
        QVERIFY(top(answers.at(0)) < top(reason));
        QVERIFY(top(reason) < top(change));
        QVERIFY(top(change) < top(answers.at(1)));
    }

    void aAndXActOnlyOnThePickedSuggestion()
    {
        auto rig = agentsTab(agentsTabSuggestions());
        QVERIFY(rig);
        // Nothing open: A opens the suggestions and approves nothing.
        QMetaObject::invokeMethod(rig->tab, "approveSelected");
        QTRY_VERIFY(rig->eval("suggestions.opened").toBool());
        QVERIFY(rig->eval("selectedSuggestion").toString().isEmpty());
        QMetaObject::invokeMethod(rig->tab, "closeTop");
        QTRY_VERIFY(!rig->eval("suggestions.opened").toBool());

        // The afternoon agent's panel: X with nothing picked only picks its
        // own first one (its question), which shows; it skips nothing.
        QMetaObject::invokeMethod(rig->tab, "openPanel", Q_ARG(QVariant, "afternoon"), Q_ARG(QVariant, false));
        QTRY_VERIFY(rig->eval("panel.opened").toBool());
        QMetaObject::invokeMethod(rig->tab, "skipSelected");
        QCOMPARE(rig->eval("selectedSuggestion").toString(), QString("s-1201-j1"));
        // A on a question answers nothing: a question takes one of its own answers.
        QMetaObject::invokeMethod(rig->tab, "approveSelected");
        // Down: the next one in this panel; A approves exactly that one.
        QMetaObject::invokeMethod(rig->tab, "moveSuggestion", Q_ARG(QVariant, 1));
        QCOMPARE(rig->eval("selectedSuggestion").toString(), QString("s-1201-i1"));
        QMetaObject::invokeMethod(rig->tab, "approveSelected");
        QTRY_VERIFY(readFile(rig->log).contains("[apply][s-1201-i1]"));
        QVERIFY(rig->eval("selectedSuggestion").toString().isEmpty());
        // Another agent's suggestions, which this panel doesn't show, are never picked.
        for (int i = 0; i < 4; ++i)
            QMetaObject::invokeMethod(rig->tab, "moveSuggestion", Q_ARG(QVariant, 1));
        QVERIFY(rig->eval("selectedSuggestion").toString().startsWith("s-1201-"));
        QVERIFY(rig->eval("panel.suggestions.some(function (s) { return s.id === selectedSuggestion })").toBool());
        QMetaObject::invokeMethod(rig->tab, "closeTop");
        QTRY_VERIFY(!rig->eval("panel.opened").toBool());
        QTRY_VERIFY(rig->eval("selectedSuggestion").toString().isEmpty());

        // Closed again: X skips nothing; it opens the suggestions.
        QMetaObject::invokeMethod(rig->tab, "skipSelected");
        QTRY_VERIFY(rig->eval("suggestions.opened").toBool());
        QTest::qWait(300);
        const QByteArray calls = readFile(rig->log);
        QCOMPARE(calls.count("[apply]"), 1);
        QVERIFY(!calls.contains("[skip]"));
        QVERIFY(!calls.contains("[answer]"));
    }

    void theAgentPanelKeepsEveryActionInViewAtTheSmallestSize()
    {
        for (const QSize size : {QSize(640, 460), QSize(1100, 460)}) {
            auto rig = agentsTab(agentsTabSuggestions(), size, "pt");
            QVERIFY(rig);
            QMetaObject::invokeMethod(rig->tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false));
            QTRY_VERIFY(rig->eval("panel.opened").toBool());
            QTest::qWait(400);
            QStringList buttons;
            for (QQuickItem *item : rig->visibleItems("AgentButton")) {
                const QRectF box = item->mapRectToItem(rig->window->contentItem(), QRectF(0, 0, item->width(), item->height()));
                if (!item->property("small").toBool())   // the panel's own actions, not a card's
                    buttons << item->property("text").toString();
                QVERIFY2(box.bottom() <= size.height() && box.right() <= size.width(),
                         qPrintable(QStringLiteral("%1 at %2x%3").arg(item->property("text").toString()).arg(size.width()).arg(size.height())));
            }
            for (const char *action : {"Correr agora", "Falar com o agente (T)", "Desligar"})
                QVERIFY2(buttons.contains(QString::fromUtf8(action)), action);
        }
    }

    void theHeaderAndTheKeysFitAtTheSmallestSize()
    {
        for (const QSize size : {QSize(640, 460), QSize(1100, 760)}) {
            auto rig = agentsTab(agentsTabSuggestions(), size);
            QVERIFY(rig);
            QTest::qWait(300);
            // In a narrow window the header says only what waits for you, uncut.
            bool counts = false;
            for (QQuickItem *text : rig->visibleTexts()) {
                const QString shown = text->property("text").toString();
                if (!shown.contains("waiting") || text->mapToItem(rig->window->contentItem(), QPointF()).y() > 56)
                    continue;   // the header's, not a block's
                counts = true;
                QVERIFY2(!text->property("truncated").toBool(), qPrintable(shown));
                QCOMPARE(shown.contains("running"), size.width() > 680);
            }
            QVERIFY(counts);
            // The keys: titled like the window's own, never taller than the tab (they scroll).
            QMetaObject::invokeMethod(rig->tab, "toggleKeys");
            QTRY_VERIFY(rig->eval("keysVisible").toBool());
            QTest::qWait(400);
            QVERIFY(rig->eval("keys.height").toDouble() <= rig->eval("height").toDouble());
            QCOMPARE(rig->eval("keys.height < keys.implicitHeight").toBool(), size.height() < 600);
            bool titled = false;
            for (QQuickItem *text : rig->visibleTexts())
                titled = titled || text->property("text").toString() == "Keyboard shortcuts";
            QVERIFY(titled);
        }
    }

    void agentsTabCountsAndTitlesAgree()
    {
        auto rig = agentsTab(agentsTabSuggestions(), QSize(1100, 760), "pt");
        QVERIFY(rig);
        // The kit's own block titles in Portuguese; one the person wrote, as written.
        const QStringList titles = rig->eval("map.blocks.map(function (b) { return b.title })").toStringList();
        QVERIFY2(titles.contains(QString::fromUtf8("O seu dia")), qPrintable(titles.join(", ")));
        QVERIFY(titles.contains("My reports"));
        QVERIFY(titles.contains("Sistema"));
        QVERIFY(!titles.contains("Your day"));
        // Waiting means questions for you, in the header, the blocks and the
        // core; the core's other count is the Suggestions button's.
        QCOMPARE(rig->eval("questionsWaiting.length").toInt(), 2);
        QCOMPARE(rig->eval("map.questions").toInt(), 2);
        QCOMPARE(rig->eval("map.waitingCount").toInt(), rig->eval("waitingItems.length").toInt());
        QCOMPARE(rig->eval("waitingItems.length").toInt(), 4);   // not the one being applied
        // A note from the review says so, in the window's language.
        QCOMPARE(rig->eval("nameOf('review')").toString(), QString::fromUtf8("Revisão"));

        // Plain: hovers are tinted with the window's accent (given as text), not black.
        const QColor accent(rig->theme->value("accent").toString());
        const QColor icon = rig->eval("iconHover").value<QColor>();
        QCOMPARE(icon.red(), accent.red());
        QCOMPARE(icon.green(), accent.green());
        QCOMPARE(icon.blue(), accent.blue());
        QVERIFY(qAbs(icon.alphaF() - 0.12) < 0.01);
        const QColor surface(rig->theme->value("surface").toString());
        const QColor plate = rig->eval("plateHover").value<QColor>();
        QVERIFY(plate != surface);
        QVERIFY(plate.lightness() >= surface.lightness() - 2);   // tinted, not darker
    }

    void agentsTabOpensInTheLookAgentsViewJsonNames()
    {
        QTemporaryDir dir;
        KitPaths paths = kitPaths(dir);
        const QString view = paths.config + "/agents-view.json";
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        // A jarvis-agents slow to answer: the look must be right before it does.
        script(paths.bin + "/jarvis-agents", QString("#!/bin/sh\ncase \"$1\" in\nlist) sleep 1; "
                                                     "grep -q hud '%1' 2>/dev/null && t=hud || t=plain; "
                                                     "echo \"{\\\"agents\\\": [], \\\"theme\\\": \\\"$t\\\"}\";;\n"
                                                     "*) echo '{\"items\": []}';;\nesac\n").arg(view));
        {
            Kit kit(paths);
            QCOMPARE(kit.agentsTheme(), QString("plain"));  // no settings at all: Plain
        }
        QDir().mkpath(paths.config);
        write(view, "{\"groups\": []}\n");
        {
            Kit kit(paths);
            QCOMPARE(kit.agentsTheme(), QString("plain"));  // settings that name no look: Plain
        }
        write(view, "{\"theme\": \"hud\", \"groups\": []}\n");
        {
            Kit kit(paths);
            QCOMPARE(kit.agentsTheme(), QString("hud"));  // before the first frame, no flash of Plain
        }
        // A look changed by the voice or in a terminal while the window is
        // open (jarvis-agents replaces the file): shown at once, no list needed.
        Kit kit(paths);
        QSignalSpy changed(&kit, &Kit::agentsViewChanged);
        const auto replace = [&](const QByteArray &text) {
            write(view + ".tmp", text);
            QFile::remove(view);
            QVERIFY(QFile::rename(view + ".tmp", view));
        };
        replace("{\"theme\": \"plain\", \"groups\": []}\n");
        QTRY_COMPARE(kit.agentsTheme(), QString("plain"));
        QVERIFY(changed.size() >= 1);
        replace("{\"theme\": \"hud\", \"groups\": []}\n");  // and again: the new file is watched too
        QTRY_COMPARE(kit.agentsTheme(), QString("hud"));
        replace("{\"theme\": \"neon\"}\n");  // not a look: Plain
        QTRY_COMPARE(kit.agentsTheme(), QString("plain"));
        // Opening the tab reads the file first too, even with no watching.
        write(view, "{\"theme\": \"hud\"}\n");
        kit.loadAgentsView();
        QCOMPARE(kit.agentsTheme(), QString("hud"));
    }

    void slashCommandsAndSkillsAreListed()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        QDir(paths.claudeHome).mkpath("commands/git");
        QDir(paths.claudeHome).mkpath("skills/deploy");
        write(paths.claudeHome + "/commands/standup.md", "---\ndescription: \"Write my standup\"\n---\nDo it");
        write(paths.claudeHome + "/commands/git/tidy.md", "# Tidy branches\nmore");
        write(paths.claudeHome + "/skills/deploy/SKILL.md", "---\nname: ship-it\ndescription: >\n  Deploy the app\n  safely.\n---\n");
        QDir(dir.path()).mkpath("project/.claude/commands");
        write(dir.filePath("project/.claude/commands/standup.md"), "Project standup");

        const QVariantList list = Kit(paths).slashCommands(dir.filePath("project"));
        QStringList names;
        for (const auto &c : list)
            names << c.toMap().value("name").toString() + "=" + c.toMap().value("description").toString();
        // The working folder's own command wins over the personal one with the same name.
        QCOMPARE(names, QStringList({"standup=Project standup", "git:tidy=Tidy branches", "ship-it=Deploy the app safely."}));
    }

    void chatsCarryOnInTheTerminal()
    {
        QVERIFY(Backend::needsPermission("This command requires approval"));
        QVERIFY(Backend::needsPermission("Permission to use Bash has been denied."));
        QVERIFY(!Backend::needsPermission("File not found"));

        const QStringList onLinux = Backend::terminalCommand("/usr/bin/claude", "abc", "/srv/demo/Work", false);
        QCOMPARE(onLinux.first(), QString("xdg-terminal-exec"));
        QVERIFY(onLinux.contains("--dir=/srv/demo/Work"));
        QCOMPARE(onLinux.mid(onLinux.indexOf("--resume"), 4), QStringList({"--resume", "abc", "--permission-mode", "auto"}));
        QCOMPARE(onLinux.at(onLinux.indexOf("-u") + 1), QString("CLAUDE_CONFIG_DIR"));

        const QStringList mac = Backend::terminalCommand("/opt/claude", "abc", "/Users/x/it's", true);
        QCOMPARE(mac.first(), QString("/usr/bin/osascript"));
        QVERIFY(mac.last().contains("--resume 'abc'"));
        QVERIFY(mac.last().contains("it'\\\\''s"));  // the folder stays one quoted word

        // With the kit on a Mac the chat hands over to jarvis-term, which opens the person's own terminal app.
        const QStringList kit = Backend::kitTerminalArguments("/opt/claude", "abc", "/Users/x/Work");
        QCOMPARE(kit.mid(0, 3), QStringList({"run", "Jarvis Chat", "/Users/x/Work"}));
        QCOMPARE(kit.at(kit.indexOf("-u") + 1), QString("CLAUDE_CONFIG_DIR"));
        QCOMPARE(kit.mid(kit.indexOf("/opt/claude"), 5),
                 QStringList({"/opt/claude", "--resume", "abc", "--permission-mode", "auto"}));
        const QStringList withModel = Backend::terminalCommand("/usr/bin/claude", "abc", "/w", false, {"--model", "claude-opus-5-6"});
        QCOMPARE(withModel.mid(withModel.size() - 2), QStringList({"--model", "claude-opus-5-6"}));
        const QStringList gemini = Backend::agyTerminalCommand("/usr/bin/agy", "conv", "/w", false);
        QCOMPARE(gemini.mid(gemini.indexOf("--") + 1), QStringList({"/usr/bin/agy", "--conversation", "conv"}));
        QVERIFY(Backend::agyTerminalCommand("/opt/agy", "conv", "/w", true).last().contains("--conversation 'conv'"));
    }

    // ---- Theme and language ----

    void themeFallsBack()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        // Jarvis yellow, toned down, with dark text on it.
        const auto accent = Theme::oklch(theme.accent());
        QVERIFY(qAbs(accent[2] - Theme::oklch("#FFD60A")[2]) < 3);
        QVERIFY(accent[1] <= .121);
        QCOMPARE(theme.accentForeground(), QString("black"));
        QVERIFY(theme.dark());
    }

    void themeReadsColors()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath("theme");
        write(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\nbackground = \"#fafafa\"\nforeground = '#222222'\n");
        Theme theme(dir.path());
        // The theme's accent hue, lifted to read on a light canvas.
        QVERIFY(qAbs(Theme::oklch(theme.accent())[2] - Theme::oklch("#112233")[2]) < 3);
        QCOMPARE(theme.accentForeground(), QString("white"));
        QVERIFY(qAbs(Theme::oklch(theme.background())[0] - Theme::oklch("#fafafa")[0]) < .01);
        QVERIFY(Theme::oklch(theme.foreground())[0] < .4);
        QVERIFY(!theme.dark());
    }

    void themeDerivesACalmPalette()
    {
        // Tokyo Night and Catppuccin Latte: loud themes, quiet app.
        const QHash<QString, QString> night{{"background", "#1a1b26"}, {"foreground", "#a9b1d6"},
                                            {"accent", "#7aa2f7"}, {"red", "#f7768e"}, {"green", "#9ece6a"}};
        const QHash<QString, QString> latte{{"background", "#eff1f5"}, {"foreground", "#4c4f69"},
                                            {"accent", "#1e66f5"}, {"red", "#d20f39"}, {"green", "#40a02b"}};
        for (const bool dark : {true, false}) {
            const auto t = Theme::derive(dark ? night : latte, dark);
            // Surfaces: near-neutral, in small even steps from the chrome up.
            double previous = -1;
            for (const char *key : {"sidebar", "background", "surface"}) {
                const auto c = Theme::oklch(t.value(key));
                QVERIFY2(c[1] < .01, key);
                QVERIFY2(c[0] > previous && (previous < 0 || c[0] - previous < .03), key);
                previous = c[0];
            }
            // Hairlines and fills are translucent, so they work on any layer.
            for (const char *key : {"border", "borderStrong", "hover", "selection", "accentSoft"})
                QVERIFY2(QColor(t.value(key)).alphaF() < .5, key);
            // Three text levels, each further from the canvas than the next.
            const double canvas = Theme::oklch(t.value("background"))[0];
            const double strong = qAbs(Theme::oklch(t.value("strong"))[0] - canvas);
            const double body = qAbs(Theme::oklch(t.value("foreground"))[0] - canvas);
            const double muted = qAbs(Theme::oklch(t.value("muted"))[0] - canvas);
            const double subtle = qAbs(Theme::oklch(t.value("subtle"))[0] - canvas);
            QVERIFY(strong > body && body > muted && muted > subtle && subtle > .28);
            // One restrained accent and quieter status colours, same hues.
            const auto accent = Theme::oklch(t.value("accent"));
            QVERIFY(accent[1] <= .151);
            QVERIFY(qAbs(accent[2] - Theme::oklch(dark ? "#7aa2f7" : "#1e66f5")[2]) < 3);
            const auto danger = Theme::oklch(t.value("danger")), red = Theme::oklch(dark ? "#f7768e" : "#d20f39");
            QVERIFY(danger[1] < red[1]);
            QVERIFY(qAbs(danger[2] - red[2]) < 3);
        }
    }

    void themeHasStatusColours()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath("theme");
        write(dir.path() + "/theme/colors.toml", "background = \"#1a1b26\"\ngreen = \"#9ece6a\"\nyellow = '#e0af68'\n");
        Theme theme(dir.path());
        // The theme's green and yellow, a little quieter.
        QVERIFY(qAbs(Theme::oklch(theme.good())[2] - Theme::oklch("#9ece6a")[2]) < 3);
        QVERIFY(qAbs(Theme::oklch(theme.warn())[2] - Theme::oklch("#e0af68")[2]) < 3);
        QVERIFY(Theme::oklch(theme.good())[1] < Theme::oklch("#9ece6a")[1]);
        QVERIFY(!theme.info().isEmpty());  // no cyan in the file: the fallback
        QVERIFY(!Theme::fallbackColors(false).value("green").isEmpty());
        QVERIFY(Theme::fallbackColors(false).value("green") != Theme::fallbackColors(true).value("green"));
    }

    void themeFollowsHyprlandRounding()
    {
        QTemporaryDir dir;
        const QString response = dir.filePath("response.json"), command = dir.filePath("hyprctl");
        write(command, "#!/bin/sh\ncat '" + response.toUtf8() + "'\n");
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        write(response, "{\"int\":0}");
        Theme theme(dir.path(), nullptr, command);
        QCOMPARE(theme.windowRadius(), 0);
        write(response, "{\"int\":6}");
        QTRY_COMPARE(theme.windowRadius(), 6);
    }

    void translatorFallsBackToEnglish()
    {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Settings").isNull());
    }

    void translatorUsesTheSystemLanguage()
    {
        QCOMPARE(Translator::systemLanguage({"pt-PT", "en-GB"}), QString("pt"));
        QCOMPARE(Translator::systemLanguage({"pt-BR"}), QString("pt-BR"));
        QCOMPARE(Translator::systemLanguage({"en-US"}), QString("en"));
        QCOMPARE(Translator::systemLanguage({}), QString("en"));
    }

    void themeHasALightFallback()
    {
        const auto light = Theme::fallbackColors(false);
        QCOMPARE(light.value("background"), QString("#ffffff"));
        for (const auto &key : Theme::fallbackColors(true).keys())
            QVERIFY2(light.contains(key), qPrintable(key));
    }

    void translatorFollowsTheLanguageFile()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "pt-BR\n");
        write(dir.path() + "/pt.json", R"({"Settings": "Definições", "New chat": "Nova conversa"})");
        write(dir.path() + "/pt-BR.json", R"({"Settings": "Configurações"})");
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Settings"), QString("Configurações"));
        QCOMPARE(translator.translate("Main", "New chat"), QString("Nova conversa"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    // ---- The Mac look (SPEC sections 2 and 3) ----

    void macPaletteFollowsTheTokens()
    {
        const auto light = Theme::macColors(false);
        const auto dark = Theme::macColors(true);
        for (const auto &name : Theme::tokenNames()) {
            QVERIFY2(!light.value(name).isEmpty(), qPrintable("light " + name));
            QVERIFY2(!dark.value(name).isEmpty(), qPrintable("dark " + name));
        }
        // the keys the rest of the app reads are there too
        for (const auto &key : Theme::fallbackColors(true).keys()) {
            QVERIFY2(light.contains(key), qPrintable(key));
            QVERIFY2(dark.contains(key), qPrintable(key));
        }
        QCOMPARE(light.value("background"), QString("#FFFFFF"));
        QCOMPARE(light.value("canvas"), QString("#F7F7F8"));
        QCOMPARE(light.value("dark_background"), QString("#F2F2F4"));   // the sidebar
        QCOMPARE(light.value("text"), QString("#1D1D1F"));
        QCOMPARE(light.value("text2"), QString("#6E6E73"));
        QCOMPARE(light.value("separator"), QString("#17000000"));        // black at 9%
        QCOMPARE(light.value("warningText"), QString("#AD4A00"));
        QCOMPARE(light.value("onWarning"), QString("#1D1D1F"));
        QCOMPARE(dark.value("background"), QString("#1E1E1E"));
        QCOMPARE(dark.value("dark_background"), QString("#2A2A2C"));
        QCOMPARE(dark.value("lighter_background"), QString("#262628"));  // surface
        QCOMPARE(dark.value("text3"), QString("#76767B"));
        QCOMPARE(dark.value("separator"), QString("#17FFFFFF"));
        QCOMPARE(dark.value("red"), QString("#FF4245"));
        // the system accent when there is one, macOS blue when not
        QCOMPARE(light.value("accent"), QString("#0088FF"));
        QCOMPARE(dark.value("accent"), QString("#0091FF"));
        QCOMPARE(Theme::macColors(false, false, QColor("#FF3B30")).value("accent"), QString("#FF3B30"));
        QCOMPARE(light.value("accentText"), QString("#0071E3"));
        QCOMPARE(dark.value("accentText"), QString("#4BAAFF"));
        // Increase Contrast: stronger lines and secondary text, a deeper blue
        const auto more = Theme::macColors(false, true, QColor("#007AFF"));
        QCOMPARE(more.value("text2"), QString("#48484A"));
        QCOMPARE(more.value("separator"), QString("#40000000"));
        QCOMPARE(more.value("accent"), QString("#1E6EF4"));
        QCOMPARE(Theme::macColors(true, true).value("text2"), QString("#C7C7CC"));
    }

    void macTextOnTheAccentIsWhite()
    {
        // white on every system accent, as macOS draws it...
        for (const char *accent : {"#007AFF", "#0A84FF", "#0088FF", "#A550A7", "#F74F9E", "#FF3B30", "#F7821B", "#8C8C8C"}) {
            QCOMPARE(Theme::macOnAccent(QColor(accent), false), QString("#FFFFFF"));
            QCOMPARE(Theme::macOnAccent(QColor(accent), true), QString("#FFFFFF"));
        }
        // ...but yellow, and green in light mode
        QCOMPARE(Theme::macOnAccent(QColor("#FFC600"), false), QString("#1D1D1F"));
        QCOMPARE(Theme::macOnAccent(QColor("#FFD60A"), true), QString("#1D1D1F"));
        QCOMPARE(Theme::macOnAccent(QColor("#62BA46"), false), QString("#1D1D1F"));
        QCOMPARE(Theme::macOnAccent(QColor("#62BA46"), true), QString("#FFFFFF"));
        const auto mac = Theme::macColors(false, false, QColor("#007AFF"));
        QCOMPARE(mac.value("onAccent"), QString("#FFFFFF"));
        // links on another accent still read on white (4.5:1)
        const QColor yellowText(Theme::macAccentText(QColor("#FFC600"), false));
        auto lum = [](const QColor &c) {
            auto f = [](double v) { return v <= .04045 ? v / 12.92 : std::pow((v + .055) / 1.055, 2.4); };
            return .2126 * f(c.redF()) + .7152 * f(c.greenF()) + .0722 * f(c.blueF());
        };
        QVERIFY(1.05 / (lum(yellowText) + .05) >= 4.5);
        // Linux keeps black or white by luminance (black on Jarvis yellow)
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accentForeground(), QString("black"));
        QCOMPARE(theme.onAccent(), QString("black"));
    }

    void linuxTokensMapOntoTheOmarchyColours()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath("theme");
        write(dir.path() + "/theme/colors.toml",
              "accent = \"#7aa2f7\"\nbackground = \"#1a1b26\"\nforeground = \"#c0caf5\"\n"
              "dark_foreground = \"#9aa5ce\"\nselection = \"#33467c\"\nlighter_background = \"#24283b\"\n");
        Theme theme(dir.path());
        QVERIFY(!theme.mac());
        QVERIFY(!theme.reduceMotion());
        QVERIFY(!theme.highContrast());
        QCOMPARE(theme.accentForeground(), QString("black"));
        // On Linux the Mac shell's tokens are the derived palette's colours (theme.h).
        QCOMPARE(theme.canvas(), theme.background());
        QCOMPARE(theme.text(), theme.foreground());
        QCOMPARE(theme.text2(), theme.muted());
        QCOMPARE(theme.text3(), theme.subtle());
        QCOMPARE(theme.separator(), theme.border());
        QCOMPARE(theme.fillHover(), theme.hover());
        QCOMPARE(theme.fillSelected(), theme.selection());
        QCOMPARE(theme.popover(), theme.elevated());
        QCOMPARE(theme.accentText(), theme.accent());
        QCOMPARE(theme.success(), theme.good());
        QCOMPARE(theme.warning(), theme.warn());
        QCOMPARE(theme.onAccent(), theme.accentForeground());
        for (const auto &name : Theme::tokenNames())
            QVERIFY2(!theme.token(name).isEmpty(), qPrintable(name));
    }

    // The Mac shell's keys, as Main.qml wires them: ⌘K the palette, ⌘, the
    // Settings window, ⌘F the chat filter, ⌘1–5 the views, ⌃⌘S the sidebar.
    void macShortcutsAreWired()
    {
        QFile file(":/Main.qml");
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QString main = QString::fromUtf8(file.readAll());
        auto block = [&](const QString &sequence) {
            const int at = main.indexOf("sequence: \"" + sequence + "\"");
            return at < 0 ? QString() : main.mid(at, 260);
        };
        QVERIFY(block("Ctrl+K").contains("if (isMac) { win.openPalette(); return }"));
        QVERIFY(block("Ctrl+K").contains("sidebar.focusSearch()"));          // Linux: the chat search, as before
        QVERIFY(block("Ctrl+,").contains("win.openSettings()"));
        QVERIFY(block("Ctrl+F").contains("enabled: isMac"));
        QVERIFY(block("Meta+Ctrl+S").contains("enabled: isMac"));
        QVERIFY(block("Ctrl+R").contains("enabled: isMac"));
        for (const char *key : {"\"Ctrl+1\", \"today\"", "\"Ctrl+2\", \"work\"", "\"Ctrl+3\", \"agents\"",
                                "\"Ctrl+4\", \"night\"", "\"Ctrl+5\", \"usage\""})
            QVERIFY2(main.contains(key), key);
        // openSettings: the Settings window on a Mac, the old popup on Linux
        const int settingsAt = main.indexOf("function openSettings(tab)");
        QVERIFY(settingsAt > 0);
        QVERIFY(main.mid(settingsAt, 300).contains("settings.open()"));
        // the Mac shell only on a Mac; the rail, the chat list and the header only elsewhere
        QVERIFY(main.contains("id: macSidebarLoader\n                active: isMac"));
        QVERIFY(main.contains("KitRail {\n                id: rail\n                visible: !isMac"));
        QVERIFY(main.contains("visible: !isMac && win.sidebarVisible && win.view === \"chat\""));
        QVERIFY(main.contains("ChatHeader {\n                                    visible: !isMac"));
        QVERIFY(main.contains("id: paletteLoader\n        active: isMac"));
    }

    // "Delete this chat?" takes Return on both looks: the body's Loader holds
    // the focus, so the Linux Delete button (and the Mac sheet) gets the key.
    void confirmDeleteTakesReturn()
    {
        for (const bool mac : {false, true}) {
            QTemporaryDir dir;
            {
                ConversationStore store(dir.filePath("data") + "/conversations");
                const qint64 now = QDateTime::currentMSecsSinceEpoch();
                QVERIFY(store.save(Conversation{"20260102-000000-bbbbbbbb", "Plan the launch", "s2", dir.path(), now, now, {}}));
            }
            Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
            QCOMPARE(backend.conversations().size(), 1);
            Theme theme(dir.path());
            QQmlApplicationEngine engine;
            QQmlContext *context = engine.rootContext();
            context->setContextProperty("theme", &theme);
            context->setContextProperty("backend", &backend);
            context->setContextProperty("isMac", mac);
            context->setContextProperty("isWindows", false);
            context->setContextProperty("mod", mac ? QStringLiteral("⌘") : QStringLiteral("Ctrl+"));
            engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
ApplicationWindow {
    width: 800; height: 600; visible: true
    ConfirmDelete { objectName: "confirm" }
}
)", QUrl("qrc:/ConfirmDeleteTest.qml"));
            QVERIFY(!engine.rootObjects().isEmpty());
            auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(window);
            window->requestActivate();
            QVERIFY(QTest::qWaitForWindowActive(window));
            QObject *confirm = window->findChild<QObject *>("confirm");
            QVERIFY(confirm);
            QVERIFY(QMetaObject::invokeMethod(confirm, "ask", Q_ARG(QVariant, QString("20260102-000000-bbbbbbbb")),
                                              Q_ARG(QVariant, QString("Plan the launch"))));
            QTRY_VERIFY(confirm->property("opened").toBool());
            QVERIFY2(window->activeFocusItem(), mac ? "mac" : "linux");
            QTest::keyClick(window, Qt::Key_Return);
            QTRY_VERIFY2(backend.conversations().isEmpty(), mac ? "mac" : "linux");
            QTRY_VERIFY(!confirm->property("visible").toBool());
        }
    }

    // The real Main.qml on a Mac. The palette's Show or Hide the Sidebar hides
    // the Mac sidebar; Esc closes the topmost pop-up (a menu, the delete sheet,
    // a sheet, the palette) before the window's own Esc, and in the Settings
    // window closes its menu, then the window (⌘W too); Density shortens the
    // rows; and every control VoiceOver can use has a name.
    void macShellEscClosesPopupsFirst()
    {
        MacKit mk;
        QTemporaryDir dir;
        const QString chatId = "20260102-000000-bbbbbbbb";
        {
            ConversationStore store(dir.filePath("data") + "/conversations");
            const qint64 now = QDateTime::currentMSecsSinceEpoch();
            QVERIFY(store.save(Conversation{chatId, "Plan the launch", "s2", dir.path(), now, now, {}}));
        }
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        // Main.qml as it ships; on a Qt older than 6.5 (this test machine's 6.4) without the
        // Linux settings and reading pop-ups and Material's corner scale, which need 6.5
        QFile mainFile(":/Main.qml");
        QVERIFY(mainFile.open(QIODevice::ReadOnly));
        QString main = QString::fromUtf8(mainFile.readAll());
        if (QLibraryInfo::version() < QVersionNumber(6, 5)) {
            for (const auto &[from, to] : std::vector<std::pair<QString, QString>>{
                     {"    Material.roundedScale: theme.radius\n", ""},
                     {"    SettingsPanel { id: settings;", "    Popup { id: settings;"},
                     {"    ReaderPopup { id: reader;", "    Popup { function show(title, text) { open() } id: reader;"}}) {
                QVERIFY2(main.contains(from), qPrintable(from));
                main.replace(from, to);
            }
        }
        engine.loadData(main.toUtf8(), QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        auto esc = [&](QWindow *target) { QTest::keyClick(target, Qt::Key_Escape); QTest::qWait(250); };

        // with a chat saved, the unsent draft is the selected "New Chat" row
        QObject *sidebar = eval("macSidebarLoader.item").value<QObject *>();
        QVERIFY(sidebar);
        QTRY_VERIFY(!sidebar->property("rows").toList().isEmpty());
        QCOMPARE(sidebar->property("rows").toList().first().toMap().value("kind").toString(), QString("draft"));

        // the palette's Show or Hide the Sidebar: the Mac sidebar
        QObject *palette = eval("paletteLoader.item").value<QObject *>();
        QVERIFY(palette);
        auto runRow = [&](const QString &title) {
            QVERIFY(QMetaObject::invokeMethod(palette, "open"));
            QTRY_VERIFY(palette->property("opened").toBool());
            const QVariantList list = palette->property("rows").toList();
            int at = -1;
            for (int i = 0; i < list.size(); ++i)
                if (list.at(i).toMap().value("title").toString() == title)
                    at = i;
            QVERIFY2(at >= 0, qPrintable(title));
            QVERIFY(QMetaObject::invokeMethod(palette, "activate", Q_ARG(QVariant, at)));
        };
        QVERIFY(window->property("macSidebarOpen").toBool());
        runRow("Show or Hide the Sidebar");
        QTRY_VERIFY(!window->property("macSidebarOpen").toBool());
        runRow("Show or Hide the Sidebar");
        QTRY_VERIFY(window->property("macSidebarOpen").toBool());
        QTRY_VERIFY(!palette->property("visible").toBool());

        // Esc with the palette open closes the palette, nothing else
        eval("win.showView('today')");
        QVERIFY(QMetaObject::invokeMethod(palette, "open"));
        QTRY_VERIFY(palette->property("opened").toBool());
        esc(window);
        QTRY_VERIFY(!palette->property("visible").toBool());
        QCOMPARE(window->property("view").toString(), QString("today"));

        // a menu open over Today: Esc closes the menu and stays on Today; the next Esc goes back to the chat
        QObject *menu = sidebar->findChild<QObject *>("chatMenu");
        QVERIFY(menu);
        QVERIFY(QMetaObject::invokeMethod(menu, "popupAt", Q_ARG(QVariant, QVariant::fromValue(sidebar)),
                                          Q_ARG(QVariant, 20), Q_ARG(QVariant, 200)));
        QTRY_VERIFY(menu->property("opened").toBool());
        esc(window);
        QTRY_VERIFY(!menu->property("visible").toBool());
        QCOMPARE(window->property("view").toString(), QString("today"));
        esc(window);
        QTRY_COMPARE(window->property("view").toString(), QString("chat"));

        // the delete sheet: Esc cancels it, the chat stays
        QObject *confirm = sidebar->findChild<QObject *>("confirmDelete");
        QVERIFY(confirm);
        eval("win.renderConfirmDelete()");
        QTRY_VERIFY(confirm->property("opened").toBool());
        esc(window);
        QTRY_VERIFY(!confirm->property("visible").toBool());
        QCOMPARE(backend.conversations().size(), 1);
        QCOMPARE(window->property("view").toString(), QString("chat"));

        // a MacSheet
        QObject *sheet = eval("Qt.createQmlObject('import QtQuick; import \"qrc:/mac\"; MacSheet { width: 300; "
                              "Item { implicitHeight: 40 } }', win.contentItem, 'sheet')").value<QObject *>();
        QVERIFY(sheet);
        QVERIFY(QMetaObject::invokeMethod(sheet, "open"));
        QTRY_VERIFY(sheet->property("opened").toBool());
        esc(window);
        QTRY_VERIFY(!sheet->property("visible").toBool());

        // the Settings window: Esc closes its pop-up menu first, then the window; ⌘W closes it as well
        eval("win.openSettings('general')");
        QWindow *settings = nullptr;
        for (QWindow *w : QGuiApplication::topLevelWindows())
            if (w->objectName() == "settingsWindow")
                settings = w;
        QVERIFY(settings);
        QTRY_VERIFY(settings->isVisible());
        settings->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(settings));
        QObject *language = nullptr;
        QTRY_VERIFY((language = settings->findChild<QObject *>("languagePopUp")) != nullptr);
        QVERIFY(QMetaObject::invokeMethod(language, "popup"));
        QObject *languageMenu = nullptr;
        for (QObject *child : language->children())
            if (child->inherits("QQuickPopup"))
                languageMenu = child;
        QVERIFY(languageMenu);
        QTRY_VERIFY(languageMenu->property("opened").toBool());
        esc(settings);
        QTRY_VERIFY(!languageMenu->property("visible").toBool());
        QVERIFY(settings->isVisible());
        esc(settings);
        QTRY_VERIFY(!settings->isVisible());
        QCOMPARE(window->property("view").toString(), QString("chat"));
        eval("win.openSettings('general')");
        QTRY_VERIFY(settings->isVisible());
        settings->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(settings));
        QTest::keyClick(settings, Qt::Key_W, Qt::ControlModifier);
        QTRY_VERIFY(!settings->isVisible());

        // Density › Compact: sidebar rows 28 → 24
        auto sidebarRowHeight = [&] {
            return eval("(function f(item) { if (item.toString().indexOf('MacSidebarRow') === 0) return item.height;"
                        " for (let i = 0; i < item.children.length; ++i) { const h = f(item.children[i]); if (h > 0) return h }"
                        " return 0 })(macSidebarLoader.item)").toReal();
        };
        QCOMPARE(sidebarRowHeight(), 28.0);
        theme.setCompact(true);
        QTRY_COMPARE(sidebarRowHeight(), 24.0);
        theme.setCompact(false);
        QTRY_COMPARE(sidebarRowHeight(), 28.0);

        // VoiceOver: every control that can be used has a role and a name, in the
        // window, the palette, the Settings window and the gallery of Mac controls
        eval("Qt.createComponent('qrc:/mac/MacGallery.qml').createObject(win.contentItem, {objectName: 'gallery', visible: true, z: -1})");
        QVERIFY(window->findChild<QObject *>("gallery"));
        QVERIFY(QMetaObject::invokeMethod(palette, "open"));
        QTRY_VERIFY(palette->property("opened").toBool());
        eval("win.openSettings('general')");
        QTRY_VERIFY(settings->isVisible());
        QTRY_VERIFY(settings->findChild<QObject *>("densityControl") != nullptr);
        QList<int> interactive;
        for (const QVariant &role : eval("[Accessible.Button, Accessible.ButtonMenu, Accessible.CheckBox, Accessible.RadioButton, "
                                         "Accessible.ComboBox, Accessible.MenuItem, Accessible.PageTab, Accessible.EditableText, "
                                         "Accessible.ListItem]").toList())
            interactive << role.toInt();
        QCOMPARE(interactive.size(), 9);
        QStringList unnamed, named;
        std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
            if (!item || !item->isVisible())
                return;
            if (QQmlContext *own = qmlContext(item)) {
                QQmlExpression expression(own, item, "[Accessible.role, Accessible.name]");
                const QVariantList pair = expression.evaluate().toList();
                if (!expression.hasError() && pair.size() == 2 && interactive.contains(pair.at(0).toInt())) {
                    const QString what = QString::fromLatin1(item->metaObject()->className()).section("_QML", 0, 0);
                    if (pair.at(1).toString().trimmed().isEmpty())
                        unnamed << what + " " + item->objectName();
                    else
                        named << what + ":" + pair.at(1).toString();
                }
            }
            for (QQuickItem *child : item->childItems())
                walk(child);
        };
        walk(window->contentItem());
        walk(eval("win.Overlay.overlay").value<QQuickItem *>());
        walk(qobject_cast<QQuickWindow *>(settings)->contentItem());
        QVERIFY2(unnamed.isEmpty(), qPrintable(unnamed.join("\n")));
        for (const char *expected : {"MacSidebarRow:Today", "MacSidebarRow:Plan the launch", "MacIconButton:Settings",
                                     "MacIconButton:Hide Sidebar", "MacIconButton:Search or Type a Command",
                                     "MacToolbarButton:Focus", "MacSwitch:Wake word", "MacPopUpButton:English",
                                     "QQuickItem:Cards", "QQuickTextInput:Search or type a command",
                                     "QQuickItem:General", "QQuickItem:Comfortable", "QQuickItem:Today"})
            QVERIFY2(named.contains(expected), qPrintable(QString(expected) + " not in " + named.join("; ").right(1500)));

        eval("win.renderCloseOverlays()");
        qInstallMessageHandler(previous);
        // (Qt 6.4 only: its palette re-reads itself through the Mac palette Bindings, and
        // Material's containerStyle arrives with 6.5)
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Mac, the Agents page: Esc reaches the page's own pop-ups (the keys sheet;
    // in the HUD look the agent panel, Ask first, and the suggestions) and stays
    // on the page; a menu over the page closes before them; and a modal pop-up
    // Esc may not close keeps Esc from the rest of the window.
    void macAgentsEscReachesThePage()
    {
        MacKit mk;
        // its list names the look agents-view.json keeps, as jarvis-agents does
        script(mk.paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\ncase \"$1\" in\n"
            "list) t=$(grep -o hud '%1/agents-view.json' 2>/dev/null || echo plain)\n"
            "  echo '{\"agents\": [{\"id\": \"metrics\", \"name\": \"Metrics review\", \"state\": \"ok\", "
            "\"schedule\": \"Weekdays 07:30\", \"report\": \"r.md\"}, {\"id\": \"eod\", \"name\": \"End-of-day wrap\", "
            "\"state\": \"off\"}], \"theme\": \"'$t'\"}';;\n"
            "suggestions) echo '{\"items\": []}';;\n*) echo ok;;\nesac\n").arg(mk.paths.config));
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        // put back even when a check fails (the next test's warnings would reach a dead list)
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, true, theme, backend, kit, connections, translator);
        QVERIFY(window);
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        auto esc = [&] { QTest::keyClick(window, Qt::Key_Escape); QTest::qWait(250); };
        eval("win.agentsMode = 'cards'; win.showView('agents')");
        QTRY_VERIFY(kit.agentsView().value("agents").toList().size() > 0);
        QObject *tab = nullptr;
        QTRY_VERIFY((tab = eval("viewLoader.item").value<QObject *>()) != nullptr);
        QTRY_VERIFY(tab->property("viewMode").toBool());

        for (const QString look : {"plain", "hud"}) {
            // the look agents-view.json names (the fake jarvis-agents keeps nothing)
            QDir().mkpath(mk.paths.config);
            write(mk.paths.config + "/agents-view.json", "{\"theme\": \"" + look.toUtf8() + "\"}");
            kit.setAgentsTheme(look);
            QTRY_COMPARE(tab->property("macPlain").toBool(), look == "plain");
            QTest::qWait(500);
            QCOMPARE(tab->property("macPlain").toBool(), look == "plain");
            const QByteArray what = look.toUtf8();

            // the "?" keys sheet: Esc closes it, the page stays
            QVERIFY(QMetaObject::invokeMethod(tab, "toggleKeys"));
            QTRY_VERIFY2(tab->property("keysVisible").toBool(), what);
            esc();
            QTRY_VERIFY2(!tab->property("keysVisible").toBool(), what);
            QCOMPARE(window->property("view").toString(), QString("agents"));

            // a menu over the panel (the inspector in Plain) closes first, then the panel
            QObject *menu = eval("Qt.createQmlObject('import QtQuick; import \"qrc:/mac\"; MacMenu { model: [{ text: \"One\" }] }',"
                                 " win.contentItem, 'menu')").value<QObject *>();
            QVERIFY(menu);
            QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
            QTRY_VERIFY(tab->property("panelShown").toBool());
            QVERIFY(QMetaObject::invokeMethod(menu, "popupAt", Q_ARG(QVariant, QVariant::fromValue(window->contentItem())),
                                              Q_ARG(QVariant, 400), Q_ARG(QVariant, 200)));
            QTRY_VERIFY(menu->property("opened").toBool());
            esc();
            QTRY_VERIFY2(!menu->property("visible").toBool(), what);
            QVERIFY2(tab->property("panelShown").toBool(), what);
            esc();
            QTRY_VERIFY2(!tab->property("panelShown").toBool(), what);
            QCOMPARE(window->property("view").toString(), QString("agents"));
            menu->deleteLater();

            // the agent panel (the inspector in Plain): Esc leaves Ask first, then closes it
            QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, true)));
            QTRY_VERIFY2(tab->property("panelShown").toBool(), what);
            if (look == "hud") {
                QObject *panel = nullptr;   // the HUD's AgentPanel (not a Plain page left over)
                for (QObject *o : tab->findChildren<QObject *>("agentPanel"))
                    if (QString::fromLatin1(o->metaObject()->className()).startsWith("AgentPanel"))
                        panel = o;
                QVERIFY(panel);
                QTRY_VERIFY(panel->property("opened").toBool());
                if (!panel->property("askFocused").toBool())
                    QVERIFY(QMetaObject::invokeMethod(panel, "focusAsk"));
                QTRY_VERIFY2(panel->property("askFocused").toBool(),
                             qPrintable(QString("focus on %1").arg(window->activeFocusItem() ? window->activeFocusItem()->metaObject()->className() : "nothing")));
                esc();
                QTRY_VERIFY2(!panel->property("askFocused").toBool(), what);
                QVERIFY2(tab->property("panelShown").toBool(), what);
                // modal and not closed by Esc on its own: the window's Esc stops at the page
                QVERIFY(theme.modalPopupOpen(eval("win.Overlay.overlay").value<QQuickItem *>()));
            } else {
                QObject *page = nullptr;   // the Plain page (pages/MacAgents.qml) with the inspector
                for (QObject *o : tab->findChildren<QObject *>())
                    if (QString::fromLatin1(o->metaObject()->className()).startsWith("MacAgents_"))
                        page = o;
                QVERIFY(page);
                if (!page->property("askFocused").toBool())
                    QVERIFY(QMetaObject::invokeMethod(page, "focusAsk"));
                QTRY_VERIFY2(page->property("askFocused").toBool(),
                             qPrintable(QString("focus on %1").arg(window->activeFocusItem() ? window->activeFocusItem()->metaObject()->className() : "nothing")));
                esc();
                QTRY_VERIFY2(!page->property("askFocused").toBool(), what);
                QVERIFY2(tab->property("panelShown").toBool(), what);
                QCOMPARE(window->property("view").toString(), QString("agents"));
            }
            esc();
            QTRY_VERIFY2(!tab->property("panelShown").toBool(), what);
            QCOMPARE(window->property("view").toString(), QString("agents"));

            // the keys sheet over the panel: the sheet first
            QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
            QTRY_VERIFY(tab->property("panelShown").toBool());
            QVERIFY(QMetaObject::invokeMethod(tab, "toggleKeys"));
            QTRY_VERIFY(tab->property("keysVisible").toBool());
            esc();
            QTRY_VERIFY2(!tab->property("keysVisible").toBool(), what);
            QVERIFY2(tab->property("panelShown").toBool(), what);
            esc();
            QTRY_VERIFY2(!tab->property("panelShown").toBool(), what);

            // the suggestions
            QVERIFY(QMetaObject::invokeMethod(tab, "openSuggestions"));
            QTRY_VERIFY2(tab->property("suggestionsShown").toBool(), what);
            esc();
            QTRY_VERIFY2(!tab->property("suggestionsShown").toBool(), what);
            QCOMPARE(window->property("view").toString(), QString("agents"));
        }

        // a modal pop-up that Esc may not close: nothing else happens (no view change)
        QObject *modal = eval("Qt.createQmlObject('import QtQuick; import QtQuick.Controls; Popup { modal: true;"
                              " closePolicy: Popup.NoAutoClose; width: 100; height: 100 }', win.contentItem, 'modal')").value<QObject *>();
        QVERIFY(modal);
        QVERIFY(QMetaObject::invokeMethod(modal, "open"));
        QTRY_VERIFY(modal->property("opened").toBool());
        esc();
        QVERIFY(modal->property("visible").toBool());
        QCOMPARE(window->property("view").toString(), QString("agents"));
        QVERIFY(QMetaObject::invokeMethod(modal, "close"));
        QTRY_VERIFY(!modal->property("visible").toBool());
        // and with nothing open, Esc goes back to the chat
        esc();
        QTRY_COMPARE(window->property("view").toString(), QString("chat"));

        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Linux keeps e4f88d8's Esc: the window's own steps, in order. An open
    // "Delete this chat?" dialog does not take Esc (it never did; Esc goes back
    // to the chat, then to the composer, and the dialog stays). Loading and using
    // the Linux window logs no QML problem (a Mac-only binding that still runs there
    // would show up here).
    void linuxEscKeepsItsOrder()
    {
        MacKit mk;
        QTemporaryDir dir;
        const QString chatId = "20260102-000000-bbbbbbbb";
        {
            ConversationStore store(dir.filePath("data") + "/conversations");
            const qint64 now = QDateTime::currentMSecsSinceEpoch();
            QVERIFY(store.save(Conversation{chatId, "Plan the launch", "s2", dir.path(), now, now, {}}));
        }
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, false, theme, backend, kit, connections, translator);
        QVERIFY(window);
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        auto esc = [&] { QTest::keyClick(window, Qt::Key_Escape); QTest::qWait(250); };
        QVERIFY(eval("paletteLoader.item").value<QObject *>() == nullptr);
        QObject *confirm = nullptr;
        for (QObject *o : window->findChildren<QObject *>())
            if (QString::fromLatin1(o->metaObject()->className()).startsWith("ConfirmDelete"))
                confirm = o;
        QVERIFY(confirm);
        eval("win.showView('today')");
        QVERIFY(QMetaObject::invokeMethod(confirm, "ask", Q_ARG(QVariant, chatId), Q_ARG(QVariant, QString("Plan the launch"))));
        QTRY_VERIFY(confirm->property("opened").toBool());
        esc();
        QTRY_COMPARE(window->property("view").toString(), QString("chat"));
        QVERIFY(confirm->property("visible").toBool());
        esc();
        QVERIFY(confirm->property("visible").toBool());
        QCOMPARE(backend.conversations().size(), 1);
        QVERIFY(QMetaObject::invokeMethod(confirm, "close"));

        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // On a Mac, Tab (and VoiceOver, which reads the items in the same order)
    // goes sidebar, toolbar, then the chat or the view, on the chat and on a page
    // (as at f70f8e6; the toolbar hangs off a slot just before the content, Main.qml).
    void macTabGoesSidebarToolbarContent()
    {
        MacKit mk;
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, true, theme, backend, kit, connections, translator);
        QVERIFY(window);
        auto item = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            return qvariant_cast<QQuickItem *>(expression.evaluate());
        };
        QQuickItem *sidebar = item("macSidebarLoader");
        QQuickItem *toolbar = item("macToolbarLoader");
        QVERIFY(sidebar && toolbar);
        // the regions the focus chain passes through, each once in a row, from the sidebar on
        auto regions = [&](QQuickItem *content) {
            QStringList seen;
            QQuickItem *start = window->contentItem()->nextItemInFocusChain(true);
            QQuickItem *it = start;
            for (int n = 0; it && n < 500; ++n) {
                const QString region = sidebar->isAncestorOf(it) ? "sidebar"
                                     : toolbar->isAncestorOf(it) ? "toolbar"
                                     : content->isAncestorOf(it) ? "content" : "other";
                if (it->isVisible() && (seen.isEmpty() || seen.last() != region))
                    seen << region;
                it = it->nextItemInFocusChain(true);
                if (it == start)
                    break;
            }
            if (seen.size() > 1 && seen.first() == seen.last())
                seen.removeLast();
            const qsizetype at = seen.indexOf("sidebar");
            return at < 0 ? seen : seen.mid(at) + seen.mid(0, at);
        };
        const QStringList order{"sidebar", "toolbar", "content"};
        QTRY_COMPARE(regions(item("chatArea")), order);
        // a page with controls of its own (Controls' switches)
        QQmlExpression(qmlContext(window), window, "win.showView('controls')").evaluate();
        QTRY_VERIFY(item("viewLoader.item") != nullptr);
        QTRY_COMPARE(regions(item("viewLoader")), order);
        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // On a Mac the toast keeps clear of what you click (Toast.qml, SPEC 4.12). In the empty
    // chat, in the ready and the sign-in step, at the usual, a large and the smallest window,
    // unscrolled, half way and scrolled to the end (and, in the smallest window, at every few
    // points of the scroll), with messages of one to five lines and a longer one (which stops
    // at five lines), it takes the first place that fits: the bottom, when that (and 8 more) covers none of the welcome;
    // else under the toolbar, when it ends 8 above the welcome; else under the toolbar over
    // the mark, the title and the hello only, ending 16 above the first control; else the
    // bottom. It never leaves the window or covers the composer card, covers a control only
    // in that last place, and at the usual sizes covers none of the welcome at all. On the
    // Agents page it stays left of the inspector, whose width the page itself gives.
    void macToastKeepsClearOfControls()
    {
        MacKit mk;
        script(mk.paths.bin + "/jarvis-agents",
               "#!/bin/sh\ncase \"$1\" in\n"
               "list) echo '{\"agents\": [{\"id\": \"metrics\", \"name\": \"Metrics review\", \"state\": \"ok\", "
               "\"schedule\": \"Weekdays 07:30\", \"report\": \"r.md\"}, {\"id\": \"eod\", \"name\": \"End-of-day wrap\", "
               "\"state\": \"off\"}], \"theme\": \"plain\"}';;\n"
               "suggestions) echo '{\"items\": []}';;\n*) echo ok;;\nesac\n");
        QTemporaryDir dir;
        // claude: signed in, or signed out while this file is there
        const QString signedOut = dir.filePath("signed-out");
        Backend backend(fakePaths(dir, QString(
            "#!/bin/sh\nif [ \"$1\" = auth ]; then\n  if [ -f '%1' ]; then echo '{\"loggedIn\": false}'; "
            "else echo '{\"loggedIn\": true, \"authMethod\": \"claude.ai\", \"email\": \"someone@example.com\"}'; fi\nfi\nexit 0\n")
            .arg(signedOut)));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, true, theme, backend, kit, connections, translator);
        QVERIFY(window);
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        auto rect = [&](const QString &code) {
            QQuickItem *it = qvariant_cast<QQuickItem *>(eval(code));
            return it ? it->mapRectToScene(QRectF(0, 0, it->width(), it->height())) : QRectF();
        };
        auto className = [](const QObject *o) { return QString::fromLatin1(o->metaObject()->className()); };
        auto findItem = [&](QQuickItem *root, const QString &prefix) {
            QQuickItem *found = nullptr;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                if (!found && className(it).startsWith(prefix) && it->isVisible())
                    found = it;
                for (QQuickItem *child : it->childItems())
                    walk(child);
            };
            walk(root);
            return found;
        };

        eval("backend.newChat(); win.showView('chat')");
        QQuickItem *welcome = nullptr;
        QTRY_VERIFY((welcome = findItem(window->contentItem(), "MacWelcome")) != nullptr);
        QQuickItem *flick = findItem(welcome, "QQuickFlickable");
        QQuickItem *mark = findItem(welcome, "JarvisMark");
        QVERIFY(flick && mark);
        // the welcome's column: the mark, the title and the hello come first
        QQuickItem *column = mark->parentItem();
        QQuickItem *toastItem = qvariant_cast<QQuickItem *>(eval("toast"));
        QVERIFY(toastItem);

        // the toast's text, as drawn (the Mac look's), and its lines
        auto toastText = [&] {
            QQuickItem *text = nullptr;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                if (className(it).startsWith("QQuickText") && it->isVisible())
                    text = it;
                for (QQuickItem *child : it->childItems())
                    walk(child);
            };
            walk(toastItem);
            return text;
        };
        auto lineCount = [&] {
            QQuickItem *text = toastText();
            return text ? text->property("lineCount").toInt() : 0;
        };
        // one to five lines at this window's width: a sign-in error with a long tail
        // (Connections, "Signing in to %1 didn't finish. %2", the tail being the last line
        // the sign-in printed, which can be any length); with all of it, far more than five
        const QString head = "Signing in to Vercel didn't finish.";
        const QString tailText =
            "Error: the request to the sign-in service failed because the connection was reset before the reply "
            "arrived, so nothing was saved. Check that this Mac is online and that no firewall or proxy blocks the "
            "service, then try signing in again from Connections in Settings. If it keeps failing, sign out of "
            "Vercel, quit Jarvis, open it again and sign in once more from the start.";
        const QStringList tail = QString(tailText + " " + tailText).split(' ');
        auto messageOf = [&](int words) { return words == 0 ? head : head + " " + tail.mid(0, words).join(' '); };
        auto linesOf = [&](int words) {
            eval("toast.show(\"" + messageOf(words) + "\")");
            QTest::qWait(80);
            return lineCount();
        };
        auto messages = [&] {
            QStringList found;
            for (int n = 1; n <= 5; ++n) {
                int lo = 0, hi = int(tail.size());
                while (lo < hi) {   // the fewest words that make n lines
                    const int mid = (lo + hi) / 2;
                    if (linesOf(mid) >= n) hi = mid; else lo = mid + 1;
                }
                found << (linesOf(lo) == n ? messageOf(lo) : QString());
            }
            found << messageOf(int(tail.size()));
            eval("toast.opacity = 0");
            return found;
        };

        // what the welcome shows now, clipped to its scroller, in the window: the mark, the
        // title and the hello; the rest (the Try label and hint, the steps, the quiet lines);
        // and of those the controls (the composer card, the Try rows, the buttons, the link,
        // the code field)
        struct Shown { QList<QRectF> statics, rest, controls; QRectF card; };
        auto shown = [&] {
            Shown s;
            const QRectF view = flick->mapRectToScene(QRectF(0, 0, flick->width(), flick->height()));
            auto add = [&](QList<QRectF> &list, QQuickItem *it) {
                const QRectF r = it->mapRectToScene(QRectF(0, 0, it->width(), it->height())).intersected(view);
                if (r.width() > 0.5 && r.height() > 0.5)
                    list << r;
            };
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                if (!it->isVisible() || it->opacity() <= 0)
                    return;
                const QString n = className(it);
                bool tappable = false;
                for (QObject *child : it->children())
                    tappable = tappable || className(child).contains("TapHandler");
                if (n.startsWith("MacButton") || n.startsWith("MacTextField") || tappable) {
                    add(s.controls, it);
                    add(s.rest, it);
                    return;
                }
                if (n.startsWith("QQuickText") || n.startsWith("MacText") || n.startsWith("IconGlyph")
                    || n.startsWith("QQuickRectangle")) {
                    add(s.rest, it);
                    return;
                }
                for (QQuickItem *child : it->childItems())
                    walk(child);
            };
            const QList<QQuickItem *> parts = column->childItems();
            for (int i = 0; i < parts.size(); ++i) {
                if (i == 0 || i == 2 || i == 4) {
                    if (parts[i]->isVisible())
                        add(s.statics, parts[i]);
                } else if (i > 4) {
                    walk(parts[i]);
                }
            }
            if (QQuickItem *composer = findItem(window->contentItem(), "MacComposer"))
                for (QQuickItem *child : composer->childItems())
                    if (child->isVisible() && child->width() > 100 && child->property("radius").toReal() > 0)
                        s.card = child->mapRectToScene(QRectF(0, 0, child->width(), child->height()));
            if (!s.card.isEmpty()) {
                s.controls << s.card;
                s.rest << s.card;
            }
            return s;
        };
        auto overlapsY = [](const QRectF &a, const QList<QRectF> &list) {
            for (const QRectF &b : list)
                if (a.top() < b.bottom() - 0.5 && b.top() < a.bottom() - 0.5)
                    return true;
            return false;
        };
        auto covers = [](const QRectF &a, const QList<QRectF> &list) {
            for (const QRectF &b : list)
                if (a.intersected(b).width() > 0.5 && a.intersected(b).height() > 0.5)
                    return true;
            return false;
        };

        // the toast, shown now and settled in its place, against what the welcome shows
        auto checkPlace = [&](const QString &where, int width, int height, bool signedIn, bool scrolled, int lines) {
            if (QTest::currentTestFailed())
                return;
            const QRectF toast = rect("toast");
            const qreal toolbar = rect("macToolbarLoader").bottom();
            const Shown s = shown();
            QVERIFY2(!s.statics.isEmpty() || scrolled, qPrintable(where));
            QVERIFY2(signedIn == !s.card.isEmpty(), qPrintable(where + ": the composer card"));
            // what the welcome tells the toast (ChatLayout) is where its first control is drawn: the
            // composer card, or the Install / Sign In button (the top of the sign-in group), at most
            // up to the toolbar's bottom once scrolled under it
            QQuickItem *firstButton = signedIn ? nullptr : findItem(column, "MacButton");
            QVERIFY2(signedIn || firstButton, qPrintable(where + ": the Sign In button"));
            const qreal actionTop = signedIn ? s.card.top()
                : std::max(toolbar, firstButton->mapRectToScene(QRectF(0, 0, firstButton->width(), firstButton->height())).top());
            QVERIFY2(qAbs(eval("ChatLayout.welcomeActionTop").toReal() - actionTop) < 0.5,
                     qPrintable(QString("%1: ChatLayout.welcomeActionTop %2, the first control at %3")
                                    .arg(where).arg(eval("ChatLayout.welcomeActionTop").toReal()).arg(actionTop)));
            QCOMPARE(eval("ChatLayout.welcomeCardShown").toBool(), signedIn);
            if (signedIn) {
                QVERIFY2(qAbs(eval("ChatLayout.welcomeCardTop").toReal() - s.card.top()) < 0.5, qPrintable(where + ": the card's top"));
                QVERIFY2(qAbs(eval("ChatLayout.welcomeCardBottom").toReal() - s.card.bottom()) < 0.5, qPrintable(where + ": the card's bottom"));
            }
            QVERIFY2(lineCount() == lines, qPrintable(QString("%1: drawn in %2 lines").arg(where).arg(lineCount())));
            const QList<QRectF> all = s.statics + s.rest;
            // its places: 16 under the toolbar, and 32 above the window's bottom
            const QRectF top(toast.left(), toolbar + 16, toast.width(), toast.height());
            const QRectF bottom(toast.left(), std::max(top.top(), height - 32 - toast.height()), toast.width(), toast.height());
            qreal firstControl = height;
            for (const QRectF &c : s.controls)
                firstControl = std::min(firstControl, c.top());
            const bool place1 = !overlapsY(bottom.adjusted(0, -8, 0, 0), all);
            const bool place2 = !overlapsY(top.adjusted(0, 0, 0, 8), all);
            const bool place3 = !overlapsY(top, s.rest) && top.bottom() + 16 <= firstControl;
            const QRectF expected = place1 ? bottom : place2 || place3 ? top : bottom;
            const QString detail = QString("%1: toast %2..%3 (expected at %4; free: bottom %5, under the toolbar %6, "
                                           "over the title %7; first control %8; card %9..%10)")
                .arg(where).arg(toast.top()).arg(toast.bottom()).arg(expected.top())
                .arg(place1).arg(place2).arg(place3).arg(firstControl).arg(s.card.top()).arg(s.card.bottom());
            QVERIFY2(QRectF(0, 0, width, height).contains(toast), qPrintable(detail));
            QVERIFY2(qAbs(toast.top() - expected.top()) < 0.5, qPrintable(detail));
            QVERIFY2(!covers(toast, {s.card}), qPrintable(detail + ": on the composer card"));
            if (place1 || place2 || place3)
                QVERIFY2(!covers(toast, s.controls), qPrintable(detail + ": on a control"));
            if (width >= 1120)
                QVERIFY2(!covers(toast, all), qPrintable(detail + ": on the welcome"));
            if (covers(toast, s.statics))
                QVERIFY2(!place1 && !place2, qPrintable(detail + ": on the title or hello with room elsewhere"));
        };
        // shows it (again: that keeps it up) and waits for it to settle
        auto showSettled = [&](const QString &message) {
            eval("toast.show(\"" + message + "\")");
            QTRY_COMPARE(eval("toast.opacity").toReal(), 1.0);
            // (a move between places fades it out and back in)
            QTRY_VERIFY(eval("toast.placeFade === 1 && !toast.placeHeld").toBool());
            QTest::qWait(30);
        };

        struct Size { int width, height; };
        for (const Size size : {Size{1120, 760}, Size{1280, 800}, Size{720, 480}}) {
            window->resize(size.width, size.height);
            QTRY_COMPARE(window->width(), size.width);
            QTRY_COMPARE(window->height(), size.height);
            QTest::qWait(150);
            const QStringList message = messages();
            for (int n = 1; n <= 5; ++n)
                QVERIFY2(!message[n - 1].isEmpty(), qPrintable(QString("no %1-line message at %2").arg(n).arg(size.width)));
            QTRY_VERIFY(!eval("toast.visible").toBool());
            for (const bool signedIn : {true, false}) {
                if (signedIn)
                    QFile::remove(signedOut);
                else
                    write(signedOut, "1");
                eval("backend.checkSignIn()");
                QTRY_COMPARE(welcome->property("step").toString(), QString(signedIn ? "ready" : "signin"));
                QTest::qWait(150);
                const qreal end = flick->property("contentHeight").toReal() - flick->height();
                for (const qreal scroll : {0.0, 0.5, 1.0}) {
                    if (scroll > 0 && end < 1)
                        continue;   // nothing to scroll
                    flick->setProperty("contentY", std::round(scroll * end));
                    QTest::qWait(50);
                    for (int n = 1; n <= 6; ++n) {
                        showSettled(message[n - 1]);
                        const QString where = QString("%1x%2, %3, %4, %5")
                            .arg(size.width).arg(size.height).arg(signedIn ? "ready" : "signed out")
                            .arg(scroll == 0 ? "unscrolled" : scroll == 1 ? "scrolled to the end" : "scrolled half way")
                            .arg(n <= 5 ? QString("%1 lines").arg(n) : QString("a long message"));
                        checkPlace(where, size.width, size.height, signedIn, scroll > 0, std::min(n, 5));
                        if (QTest::currentTestFailed())
                            return;
                        if (n == 6)   // the long one stops at five lines, with an ellipsis
                            QVERIFY2(toastText()->property("truncated").toBool(), qPrintable(where));
                        eval("toast.opacity = 0");
                        QTRY_VERIFY(!eval("toast.visible").toBool());
                    }
                }
                // in the smallest window, the longest toasts at every few points of the scroll,
                // kept up while the welcome scrolls under them
                if (size.width == 720 && end >= 1) {
                    for (const int n : {4, 5, 6}) {
                        for (qreal y = 0; y <= end + 0.5; y += 2) {
                            flick->setProperty("contentY", std::min(y, end));
                            showSettled(message[n - 1]);
                            checkPlace(QString("720x480, %1, scrolled to %2, %3")
                                           .arg(signedIn ? "ready" : "signed out").arg(std::min(y, end))
                                           .arg(n <= 5 ? QString("%1 lines").arg(n) : QString("a long message")),
                                       size.width, size.height, signedIn, y > 0, std::min(n, 5));
                            if (QTest::currentTestFailed())
                                return;
                        }
                        eval("toast.opacity = 0");
                        QTRY_VERIFY(!eval("toast.visible").toBool());
                    }
                }
                flick->setProperty("contentY", 0.0);
            }
        }
        window->resize(1120, 760);
        QTRY_COMPARE(window->width(), 1120);

        // the Agents page with the inspector open: the toast stays left of it
        const QString message = "Couldn't reach Claude. Check the internet connection and try again.";
        eval("win.agentsMode = 'cards'; win.showView('agents')");
        QTRY_VERIFY(kit.agentsView().value("agents").toList().size() > 0);
        QObject *tab = nullptr;
        QTRY_VERIFY((tab = eval("viewLoader.item").value<QObject *>()) != nullptr);
        QTRY_VERIFY(tab->property("macPlain").toBool());
        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QObject *page = nullptr;
        for (QObject *o : tab->findChildren<QObject *>())
            if (QString::fromLatin1(o->metaObject()->className()).startsWith("MacAgents_"))
                page = o;
        QVERIFY(page);
        const qreal inspector = page->property("inspectorWidth").toReal();
        QVERIFY(inspector >= 300);
        QTRY_COMPARE(eval("win.macInspectorWidth").toReal(), inspector);
        eval("toast.show(\"" + message + "\")");
        QTRY_COMPARE(eval("toast.opacity").toReal(), 1.0);
        const QRectF toast = rect("toast");
        QVERIFY2(toast.right() <= window->width() - inspector,
                 qPrintable(QString("toast right %1 inspector left %2").arg(toast.right()).arg(window->width() - inspector)));
        eval("toast.opacity = 0");

        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // On a Mac, in the empty chat's smallest windows with a tall draft in the composer card
    // (10 to 15 lines) and the welcome scrolled part way, a long toast fits none of the empty
    // chat's first three places and the bottom place reaches the card. The toast then goes
    // 8 under the card, or 8 above it, or, cut to the lines that fit (at least 2), to the side
    // with more room; it never covers the card while 2 lines fit beside it. Only attached
    // files can make the card so tall that not even 2 lines fit: then it shows 2 lines off the
    // card's bottom row (Send, the model) and the caret's line. Typing, scrolling and resizing
    // never leave it moving back and forth, and a move between places fades (Toast.qml).
    void macToastKeepsOffATallDraft()
    {
        MacKit mk;
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, true, theme, backend, kit, connections, translator);
        QVERIFY(window);
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        auto className = [](const QObject *o) { return QString::fromLatin1(o->metaObject()->className()); };
        auto findItem = [&](QQuickItem *root, const QString &prefix) {
            QQuickItem *found = nullptr;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                if (!found && className(it).startsWith(prefix) && it->isVisible())
                    found = it;
                for (QQuickItem *child : it->childItems())
                    walk(child);
            };
            walk(root);
            return found;
        };
        auto sceneRect = [](QQuickItem *it) { return it->mapRectToScene(QRectF(0, 0, it->width(), it->height())); };

        window->resize(720, 480);
        QTRY_COMPARE(window->height(), 480);
        eval("backend.newChat(); win.showView('chat')");
        QQuickItem *welcome = nullptr;
        QTRY_VERIFY((welcome = findItem(window->contentItem(), "MacWelcome")) != nullptr);
        QTRY_COMPARE(welcome->property("step").toString(), QString("ready"));
        QQuickItem *flick = findItem(welcome, "QQuickFlickable");
        QQuickItem *composer = findItem(window->contentItem(), "MacComposer");
        QQuickItem *toastItem = qvariant_cast<QQuickItem *>(eval("toast"));
        QVERIFY(flick && composer && toastItem);
        QTest::qWait(150);
        // the composer card (MacComposer's rounded child as wide as the column), its message
        // field's caret, and the toast's drawn text
        auto card = [&] {
            QRectF r;
            for (QQuickItem *child : composer->childItems())
                if (child->isVisible() && child->width() > 100 && child->property("radius").toReal() > 0)
                    r = sceneRect(child);
            return r;
        };
        auto caret = [&] {
            QQuickItem *input = nullptr;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                if (!input && className(it).contains("TextArea") && it->isVisible())
                    input = it;
                for (QQuickItem *child : it->childItems())
                    walk(child);
            };
            walk(composer);
            const QRectF c = input ? input->property("cursorRectangle").toRectF() : QRectF();
            QQuickItem *field = input ? input->parentItem() : nullptr;
            while (field && !className(field).contains("ScrollView"))
                field = field->parentItem();
            if (!input || !field || c.height() <= 0)
                qWarning() << "qrc:/ test: no caret in the composer";
            const QRectF clip = field ? sceneRect(field) : QRectF();
            const QRectF r = input ? input->mapRectToScene(c) : QRectF();
            return QRectF(r.left(), std::clamp(r.top(), clip.top(), clip.bottom()), r.width(),
                          std::clamp(r.bottom(), clip.top(), clip.bottom()) - std::clamp(r.top(), clip.top(), clip.bottom()));
        };
        auto toastText = [&] {
            QQuickItem *text = nullptr;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                if (className(it).startsWith("QQuickText") && it->isVisible())
                    text = it;
                for (QQuickItem *child : it->childItems())
                    walk(child);
            };
            walk(toastItem);
            return text;
        };
        auto lineCount = [&] { QQuickItem *t = toastText(); return t ? t->property("lineCount").toInt() : 0; };
        auto setDraft = [&](int lines) {
            QStringList draft;
            for (int i = 1; i <= lines; ++i)
                draft << QString("Draft line %1 of the message").arg(i);
            QVERIFY(QMetaObject::invokeMethod(composer, "setText", Q_ARG(QVariant, draft.join('\n'))));
        };

        // 1 to 5 lines at 720 wide (no draft: the toast keeps all five lines there), the very long
        // one, and how tall the toast is at 1 to 5 lines
        const QString head = "Signing in to Vercel didn't finish.";
        const QString tailText =
            "Error: the request to the sign-in service failed because the connection was reset before the reply "
            "arrived, so nothing was saved. Check that this Mac is online and that no firewall or proxy blocks the "
            "service, then try signing in again from Connections in Settings. If it keeps failing, sign out of "
            "Vercel, quit Jarvis, open it again and sign in once more from the start.";
        const QStringList tail = QString(tailText + " " + tailText).split(' ');
        auto messageOf = [&](int words) { return words == 0 ? head : head + " " + tail.mid(0, words).join(' '); };
        auto linesOf = [&](int words) {
            eval("toast.show(\"" + messageOf(words) + "\")");
            QTest::qWait(80);
            return lineCount();
        };
        QStringList message;
        QList<qreal> heightOf{0};
        for (int n = 1; n <= 5; ++n) {
            int lo = 0, hi = int(tail.size());
            while (lo < hi) {
                const int mid = (lo + hi) / 2;
                if (linesOf(mid) >= n) hi = mid; else lo = mid + 1;
            }
            QCOMPARE(linesOf(lo), n);
            message << messageOf(lo);
            heightOf << toastItem->height();
        }
        message << messageOf(int(tail.size()));
        eval("toast.opacity = 0");
        QTRY_VERIFY(!eval("toast.visible").toBool());

        // shows it (again: that keeps it up) and waits for it to settle (a new text is laid out, and
        // a move between places starts, only at the next frame)
        auto showSettled = [&](const QString &text) {
            eval("toast.show(\"" + text + "\")");
            QTRY_COMPARE(eval("toast.opacity").toReal(), 1.0);
            QTest::qWait(60);
            QTRY_VERIFY(eval("toast.placeFade === undefined || (toast.placeFade === 1 && !toast.placeHeld)").toBool());
            QTest::qWait(30);
        };
        // where it must be, worked out from what is drawn: places 1-3 (the welcome's parts as
        // ChatLayout has them, checked against the drawn rectangles by macToastKeepsClearOfControls),
        // then beside the drawn card; and that it is there, in that many lines, off the card while
        // two lines fit beside it
        int beside = 0, cut = 0, offRow = 0, below = 0, above = 0;
        auto check = [&](const QString &where, int n, int height) {
            if (QTest::currentTestFailed())
                return;
            const QRectF toast = sceneRect(toastItem);
            const QRectF c = card();
            QVERIFY2(!c.isEmpty(), qPrintable(where));
            const qreal toolbar = sceneRect(qvariant_cast<QQuickItem *>(eval("macToolbarLoader"))).bottom();
            const qreal full = heightOf[std::min(n, 5)];
            const qreal top = toolbar + 16;
            const qreal bottom = std::max(top, height - 32 - full);
            const bool place1 = bottom - 8 >= eval("ChatLayout.welcomeContentBottom").toReal();
            const bool place23 = top + full + 8 <= eval("ChatLayout.welcomeContentTop").toReal()
                                 || top + full + 16 <= eval("ChatLayout.welcomeActionTop").toReal();
            const qreal roomBelow = height - 8 - (c.bottom() + 8);
            const qreal roomAbove = (c.top() - 8) - (toolbar + 8);
            const bool twoFit = std::max(roomBelow, roomAbove) >= heightOf[2];
            qreal y = bottom;
            int lines = std::min(n, 5);
            QString rule = place1 ? "1" : place23 ? "2/3" : "a";
            if (place23)
                y = top;
            else if (!place1 && bottom < c.bottom() && bottom + full > c.top()) {
                if (full <= roomBelow) {
                    rule = "b"; y = c.bottom() + 8;
                } else if (full <= roomAbove) {
                    rule = "c"; y = c.top() - 8 - full;
                } else if (twoFit) {
                    const qreal room = std::max(roomBelow, roomAbove);
                    int k = 4;
                    while (k > 2 && heightOf[k] > room)
                        --k;
                    lines = std::min(lines, k);
                    rule = "d";
                    y = roomBelow >= roomAbove ? c.bottom() + 8 : c.top() - 8 - heightOf[lines];
                } else {
                    // not even two lines fit beside the card: two lines, off its bottom row and the
                    // caret's line where the window allows
                    rule = "e";
                    lines = std::min(lines, 2);
                    const qreal h2 = heightOf[lines];
                    const QRectF row(c.left(), c.bottom() - 40, c.width(), 40);
                    const QRectF line = caret();
                    auto fits = [&](qreal at) {
                        const QRectF r(toast.left(), at, toast.width(), h2);
                        return at >= toolbar + 8 && at + h2 <= height - 8 && !r.intersects(row)
                               && (line.height() <= 0 || at >= line.bottom() || at + h2 <= line.top());
                    };
                    y = std::max(top, height - 32 - h2);
                    bool found = false;
                    for (const qreal at : {y, row.top() - 8 - h2, line.bottom() + 8, line.top() - 8 - h2})
                        if (!found && fits(at)) { y = at; found = true; }
                }
            }
            const QString detail = QString("%1: rule %2, toast %3..%4 in %5 lines (expected at %6 in %7); card %8..%9; "
                                           "room below %10, above %11")
                .arg(where, rule).arg(toast.top()).arg(toast.bottom()).arg(lineCount()).arg(y).arg(lines)
                .arg(c.top()).arg(c.bottom()).arg(roomBelow).arg(roomAbove);
            QVERIFY2(QRectF(0, 0, window->width(), height).contains(toast), qPrintable(detail + ": out of the window"));
            if (twoFit)
                QVERIFY2(!toast.intersects(c), qPrintable(detail + ": on the composer card"));
            QVERIFY2(qAbs(toast.top() - y) < 0.5, qPrintable(detail));
            QVERIFY2(lineCount() == lines, qPrintable(detail + ": the line count"));
            // (the cap it chose, as Toast.qml says it: what the drawn text above follows)
            const QVariant cap = eval("toast.lineCap");
            if (cap.isValid())
                QCOMPARE(cap.toInt(), rule == "d" || rule == "e" ? lines : 5);
            if (n >= 5 && lines == 5)
                QVERIFY2(toastText()->property("truncated").toBool() == (n == 6), qPrintable(detail + ": the ellipsis"));
            if (lines < std::min(n, 5))
                QVERIFY2(toastText()->property("truncated").toBool(), qPrintable(detail + ": cut without an ellipsis"));
            // VoiceOver reads all of it, however few lines show
            QQuickItem *look = nullptr;
            for (QQuickItem *child : toastItem->childItems())
                if (className(child).startsWith("QQuickLoader"))
                    look = qvariant_cast<QQuickItem *>(child->property("item"));
            QVERIFY2(look, qPrintable(where));
            QQmlExpression spoken(qmlContext(look), look, "Accessible.name");
            QCOMPARE(spoken.evaluate().toString(), message[n - 1]);
            QVERIFY2(qAbs(toast.height() - heightOf[lines]) < 0.5, qPrintable(detail + QString(": %1 tall").arg(toast.height())));
            beside += rule == "b" || rule == "c" || rule == "d";
            below += rule == "b" || (rule == "d" && roomBelow >= roomAbove);
            above += rule == "c" || (rule == "d" && roomBelow < roomAbove);
            cut += rule == "d" && lines < std::min(n, 5);
            offRow += rule == "e";
        };

        // each frame while it shows: where it is drawn, how strongly, in how many lines and how tall
        struct Frame { qreal y, opacity; int lines; qreal height; qint64 ms; };
        QList<Frame> frames;
        QElapsedTimer clock;
        clock.start();
        const auto sample = [&] {
            frames << Frame{toastItem->mapToScene(QPointF(0, 0)).y(),
                            toastItem->opacity() * toastItem->property("placeFade").toReal(), lineCount(),
                            toastItem->height(), clock.elapsed()};
        };
        const QMetaObject::Connection connection = connect(window, &QQuickWindow::afterAnimating, window, sample);
        // a move of more than 24 pt from one drawn frame to the next happens out of sight, and so
        // does any change of its line count or height (a new line cap: Toast.qml fades for it and
        // holds the old cap while it fades out)
        int rewraps = 0;
        auto checkFades = [&](const QString &where) {
            for (int i = 1; i < frames.size(); ++i) {
                const Frame &a = frames[i - 1], &b = frames[i];
                if (qAbs(b.y - a.y) > 24 && b.ms - a.ms <= 80 && a.opacity > 0 && b.opacity > 0)
                    QVERIFY2(std::max(a.opacity, b.opacity) <= 0.25,
                             qPrintable(QString("%1: jumped %2 -> %3 at opacity %4 -> %5").arg(where).arg(a.y).arg(b.y)
                                            .arg(a.opacity).arg(b.opacity)));
                const bool rewrapped = b.lines != a.lines || qAbs(b.height - a.height) > 0.5;
                rewraps += rewrapped;
                if (rewrapped && a.opacity > 0 && b.opacity > 0)
                    QVERIFY2(std::max(a.opacity, b.opacity) <= 0.25,
                             qPrintable(QString("%1: from %2 lines (%3 tall) to %4 lines (%5 tall) at opacity %6 -> %7, at %8")
                                            .arg(where).arg(a.lines).arg(a.height).arg(b.lines).arg(b.height)
                                            .arg(a.opacity).arg(b.opacity).arg(b.y)));
            }
            frames.clear();
        };
        // settled: no change of place, height or lines over the next frames
        auto checkSettled = [&](const QString &where) {
            QTest::qWait(450);   // a fade out and back in takes 364 ms
            checkFades(where);
            const QString before = eval("toast.y + ' ' + toast.height + ' ' + toast.lineCap + ' ' + toast.welcomePlace").toString();
            QTest::qWait(250);
            for (const Frame &f : frames)
                QVERIFY2(qAbs(f.y - frames.first().y) < 0.01 && f.lines == frames.first().lines && f.opacity == 1,
                         qPrintable(QString("%1: still moving (%2 at %3 in %4 lines, opacity %5)").arg(where).arg(f.ms)
                                        .arg(f.y).arg(f.lines).arg(f.opacity)));
            QCOMPARE(eval("toast.y + ' ' + toast.height + ' ' + toast.lineCap + ' ' + toast.welcomePlace").toString(), before);
        };

        struct Size { int width, height; };
        for (const Size size : {Size{720, 480}, Size{720, 540}}) {
            window->resize(size.width, size.height);
            QTRY_COMPARE(window->height(), size.height);
            for (const int draft : {10, 12, 15}) {
                setDraft(draft);
                QTest::qWait(100);
                const qreal end = flick->property("contentHeight").toReal() - flick->height();
                QVERIFY(end > 100);
                for (const qreal scroll : {0.4, 0.45, 0.5}) {
                    flick->setProperty("contentY", std::round(scroll * end));
                    QTest::qWait(50);
                    for (const int n : {3, 4, 5, 6}) {
                        showSettled(message[n - 1]);
                        check(QString("%1x%2, a %3-line draft, scrolled %4, %5").arg(size.width).arg(size.height).arg(draft)
                                  .arg(scroll).arg(n <= 5 ? QString("%1 lines").arg(n) : QString("the long one")),
                              n, size.height);
                        if (QTest::currentTestFailed())
                            return;
                    }
                }
                // every 2 pt of the scroll, the toast kept up while the welcome scrolls under it
                if (draft == 15 || (draft == 12 && size.height == 540)) {
                    for (const int n : {3, 5, 6}) {
                        showSettled(message[n - 1]);
                        frames.clear();
                        for (qreal y = 0; y <= end + 0.5; y += 2) {
                            flick->setProperty("contentY", std::min(y, end));
                            // (shown again, which keeps it up) a frame drawn (which lays the row out
                            // anew), then any move between places done
                            eval("toast.show(\"" + message[n - 1] + "\")");
                            const qsizetype drawn = frames.size();
                            QVERIFY(QTest::qWaitFor([&] { return frames.size() > drawn; }, 5000));
                            QVERIFY(QTest::qWaitFor([&] {
                                return eval("toast.placeFade === 1 && !toast.placeHeld && toast.opacity === 1").toBool();
                            }, 5000));
                            check(QString("%1x%2, a %3-line draft, scrolled to %4, %5").arg(size.width).arg(size.height)
                                      .arg(draft).arg(std::min(y, end)).arg(n <= 5 ? QString("%1 lines").arg(n) : QString("the long one")),
                                  n, size.height);
                            if (QTest::currentTestFailed())
                                return;
                        }
                        checkFades(QString("%1x%2, scrolling a %3-line draft").arg(size.width).arg(size.height).arg(draft));
                        if (QTest::currentTestFailed())
                            return;
                    }
                }
            }
            flick->setProperty("contentY", 0.0);
        }
        QVERIFY2(below > 0 && above > 0 && cut > 0,
                 qPrintable(QString("beside the card %1 times (below %2, above %3), cut %4 times").arg(beside).arg(below).arg(above).arg(cut)));

        // a new message while one shows beside the card takes its own place and lines at once: no
        // frame draws it in the old message's lines at the old place (out of the window, or on the card)
        window->resize(720, 480);
        QTRY_COMPARE(window->height(), 480);
        setDraft(15);
        QTest::qWait(100);
        flick->setProperty("contentY", std::round(0.45 * (flick->property("contentHeight").toReal() - flick->height())));
        QTest::qWait(50);
        for (const int from : {3, 6, 3}) {
            const int to = from == 3 ? 6 : 3;
            showSettled(message[from - 1]);
            const QString where = QString("720x480, a 15-line draft, %1 lines, then %2 lines").arg(from).arg(to);
            check(where + " (before)", from, 480);
            if (QTest::currentTestFailed())
                return;
            frames.clear();
            eval("toast.show(\"" + message[to - 1] + "\")");
            QTest::qWait(500);
            const QRectF c = card();
            for (const Frame &f : frames)
                if (f.opacity > 0)
                    QVERIFY2(f.y + f.height <= 480 && f.y >= 0 && (f.y >= c.bottom() || f.y + f.height <= c.top()),
                             qPrintable(QString("%1: drawn at %2..%3 (opacity %4, %5 lines), card %6..%7").arg(where).arg(f.y)
                                            .arg(f.y + f.height).arg(f.opacity).arg(f.lines).arg(c.top()).arg(c.bottom())));
            frames.clear();
            check(where, to, 480);
            if (QTest::currentTestFailed())
                return;
        }

        // typing a draft line by line, scrolling and resizing with the long toast up: it settles
        // after each step, and every move between places fades
        setDraft(0);
        QTest::qWait(100);
        flick->setProperty("contentY", std::round(0.45 * (flick->property("contentHeight").toReal() - flick->height())));
        showSettled(message[5]);
        frames.clear();
        for (int lines = 1; lines <= 15; ++lines) {
            setDraft(lines);
            eval("toast.show(\"" + message[5] + "\")");
            checkSettled(QString("typing, %1 lines").arg(lines));
            check(QString("typing, %1 lines").arg(lines), 6, 480);
            if (QTest::currentTestFailed())
                return;
        }
        for (const qreal scroll : {0.0, 0.2, 0.4, 0.45, 0.5, 0.7, 1.0, 0.45}) {
            flick->setProperty("contentY", std::round(scroll * (flick->property("contentHeight").toReal() - flick->height())));
            eval("toast.show(\"" + message[5] + "\")");
            checkSettled(QString("scrolled %1").arg(scroll));
            check(QString("a 15-line draft, scrolled %1").arg(scroll), 6, 480);
            if (QTest::currentTestFailed())
                return;
        }
        for (const Size size : {Size{1280, 800}, Size{720, 480}, Size{1280, 800}, Size{720, 480}}) {
            window->resize(size.width, size.height);
            QTRY_COMPARE(window->height(), size.height);
            eval("toast.show(\"" + message[5] + "\")");
            checkSettled(QString("resized to %1x%2").arg(size.width).arg(size.height));
            if (QTest::currentTestFailed())
                return;
        }
        checkFades("typing, scrolling and resizing");
        if (QTest::currentTestFailed())
            return;
        QVERIFY2(rewraps > 0, "the line count never changed while it showed");

        // files attached: the card grows until not even two lines fit beside it
        QStringList files;
        for (int i = 0; i < 24; ++i) {
            files << dir.filePath(QString("Quarterly report part %1.pdf").arg(i + 1));
            write(files.last(), "%PDF");
        }
        flick->setProperty("contentY", 0.0);
        for (int count = 0; count <= files.size(); count += 4) {
            QVariantList urls;
            for (int i = 0; i < count; ++i)
                urls << QUrl::fromLocalFile(files[i]);
            QVERIFY(QMetaObject::invokeMethod(&backend, "attachUrls", Q_ARG(QVariantList, urls)));
            QTest::qWait(100);
            const qreal end = flick->property("contentHeight").toReal() - flick->height();
            for (const qreal scroll : {0.45, 1.0}) {
                flick->setProperty("contentY", std::round(scroll * std::max(0.0, end)));
                showSettled(message[5]);
                check(QString("720x480, a 15-line draft, %1 files, scrolled %2").arg(count).arg(scroll), 6, 480);
                if (QTest::currentTestFailed())
                    return;
            }
        }
        QVERIFY2(offRow > 0, "never too tall for two lines");
        disconnect(connection);

        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // On a Mac a toast that shows when the first message goes out doesn't jump from its
    // place in the empty chat to its place over the composer: from one drawn frame to the
    // next it moves at most 24 pt, or it is faded out while it moves (Toast.qml).
    void macToastFadesToItsNewPlace()
    {
        MacKit mk;
        QTemporaryDir dir;
        // claude answers after a moment
        Backend backend(fakePaths(dir, QString("#!/bin/sh\n[ \"$1\" = auth ] && exit 0\ncat > /dev/null\nsleep 1\ncat '%1'\n")
                                           .arg(QString(FIXTURES "/say-hi.ndjson"))));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, true, theme, backend, kit, connections, translator);
        QVERIFY(window);
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        // the smallest window: the toast starts under the toolbar and ends over the composer
        window->resize(720, 480);
        QTRY_COMPARE(window->height(), 480);
        eval("backend.newChat(); win.showView('chat')");
        QTRY_VERIFY(eval("ChatLayout.welcomeShown").toBool());
        QTest::qWait(200);
        eval("toast.show(\"Couldn't reach Claude. Check the internet connection and try again.\")");
        QTRY_COMPARE(eval("toast.opacity").toReal(), 1.0);
        QQuickItem *toast = qvariant_cast<QQuickItem *>(eval("toast"));
        QVERIFY(toast);
        const qreal before = toast->mapToScene(QPointF(0, 0)).y();

        // each frame: where the toast is drawn and how strongly
        struct Frame { qreal y, opacity; qint64 ms; };
        QList<Frame> frames;
        QElapsedTimer clock;
        clock.start();
        const auto sample = [&] {
            const QVariant fade = toast->property("placeFade");
            frames << Frame{toast->mapToScene(QPointF(0, 0)).y(), toast->opacity() * (fade.isValid() ? fade.toReal() : 1.0),
                            clock.elapsed()};
        };
        sample();
        const QMetaObject::Connection connection = connect(window, &QQuickWindow::afterAnimating, window, sample);
        QVERIFY(eval("backend.send('Hello there')").toBool());
        QTest::qWait(700);
        disconnect(connection);
        sample();
        const qreal after = frames.last().y;
        QVERIFY2(after - before > 100, qPrintable(QString("the toast stayed at %1 (from %2)").arg(after).arg(before)));
        for (int i = 1; i < frames.size(); ++i) {
            const Frame &a = frames[i - 1], &b = frames[i];
            if (qAbs(b.y - a.y) <= 24)
                continue;
            if (b.ms - a.ms > 80)
                QSKIP("the frames came too far apart to judge the move");
            QVERIFY2(std::max(a.opacity, b.opacity) <= 0.25,
                     qPrintable(QString("jumped %1 -> %2 at opacity %3 -> %4").arg(a.y).arg(b.y).arg(a.opacity).arg(b.opacity)));
        }

        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Mac, Agents, Cards at 720x480 with the sidebar open: the floating inspector on
    // "afternoon" moves the page sideways, and the strip at the page's left edge covers the
    // cut-off card under it. A click there selects nothing and leaves the page where it is,
    // nor does that card light up under the pointer; a wheel there still scrolls the page.
    void macSidewaysStripTakesClicks()
    {
        MacKit mk;
        const QString list = mk.dir.filePath("list-strip.json");
        write(list, fixture("agents/list.json").replace("REPORT_PATH", "").replace("\"theme\": \"hud\"", "\"theme\": \"plain\"")
                       .replace("\"reviewRunning\": true", "\"reviewRunning\": false"));
        script(mk.paths.bin + "/jarvis-agents", QString(
               "#!/bin/sh\ncase \"$1\" in\nlist) cat '%1';;\n"
               "suggestions) echo '{\"items\": []}';;\n*) echo ok;;\nesac\n").arg(list));
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QQmlApplicationEngine engine;
        QQuickWindow *window = loadRealMain(engine, true, theme, backend, kit, connections, translator);
        QVERIFY(window);
        window->resize(720, 480);
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };
        QTRY_COMPARE(window->width(), 720);
        QVERIFY(eval("win.macSidebarOpen").toBool());
        eval("win.agentsMode = 'cards'; win.showView('agents')");
        QTRY_VERIFY(kit.agentsView().value("agents").toList().size() > 3);
        // (the Plain look: the HUD page would replace the page under the test)
        QTRY_COMPARE(kit.agentsView().value("theme").toString(), QString("plain"));
        QObject *tab = nullptr;
        QTRY_VERIFY((tab = eval("viewLoader.item").value<QObject *>()) != nullptr);
        QTRY_VERIFY(tab->property("macPlain").toBool());
        QTest::qWait(300);
        auto findChild = [](QObject *root, const char *prefix) {
            QObject *found = nullptr;
            for (QObject *o : root->findChildren<QObject *>())
                if (QString::fromLatin1(o->metaObject()->className()).startsWith(prefix))
                    found = o;
            return found;
        };
        QObject *page = nullptr, *cards = nullptr;
        QTRY_VERIFY((page = findChild(tab, "MacAgents_")) != nullptr);
        QTRY_VERIFY((cards = findChild(page, "MacAgentCards_")) != nullptr);
        QQuickItem *flick = nullptr;
        for (QQuickItem *it : page->findChildren<QQuickItem *>())
            if (it->property("sideways").isValid())
                flick = it;
        QVERIFY(flick);
        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "afternoon"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QVERIFY(page->property("inspectorFloats").toBool());
        QVERIFY(!page->property("cardsBeside").toBool());
        QTRY_VERIFY(flick->property("sideways").toReal() > 0);
        QTest::qWait(300);
        const qreal sideways = flick->property("sideways").toReal();
        const qreal inset = page->property("inset").toReal();
        auto rowTop = [&](const QString &id) {
            QVariant r;
            QMetaObject::invokeMethod(cards, "rowTop", Q_RETURN_ARG(QVariant, r), Q_ARG(QVariant, id));
            if (r.userType() == qMetaTypeId<QJSValue>())
                r = r.value<QJSValue>().toVariant();
            return r.toMap();
        };
        const QVariantMap hidden = rowTop("meetings-refresh"), afternoon = rowTop("afternoon");
        QVERIFY(!hidden.isEmpty() && !afternoon.isEmpty());
        auto *cardsItem = qobject_cast<QQuickItem *>(cards);
        // over the cut-off card itself (the strip also spans the gap between cards)
        const QPointF hiddenRight = cardsItem->mapToScene(QPointF(hidden.value("x").toReal() + hidden.value("w").toReal(),
                                                                  hidden.value("y").toReal() + hidden.value("h").toReal() / 2));
        const qreal stripLeft = flick->mapToScene(QPointF(0, 0)).x();
        const qreal stripRight = flick->mapToScene(QPointF(inset - 8, 0)).x();   // (Mac.space.s short of the inset)
        const QPointF afternoonLeft = cardsItem->mapToScene(QPointF(afternoon.value("x").toReal(), 0));
        QVERIFY2(hiddenRight.x() > stripLeft + 4, qPrintable(QString("card %1 strip %2").arg(hiddenRight.x()).arg(stripLeft)));
        const QPoint strip(int(std::min(hiddenRight.x(), stripRight) - 4), int(hiddenRight.y()));
        QVERIFY(strip.x() > stripLeft && strip.x() < stripRight);
        auto hoveredCards = [&] {
            QStringList ids;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *it) {
                for (QObject *h : it->children())
                    if (QString::fromLatin1(h->metaObject()->className()).contains("HoverHandler") && h->property("hovered").toBool()) {
                        const QVariant agent = it->property("agent");
                        const QVariantMap a = agent.userType() == qMetaTypeId<QJSValue>() ? agent.value<QJSValue>().toVariant().toMap()
                                                                                         : agent.toMap();
                        ids << (a.isEmpty() ? QString("?") : a.value("id").toString());
                    }
                for (QQuickItem *c : it->childItems())
                    walk(c);
            };
            walk(cardsItem);
            return ids;
        };
        const QPoint onAfternoon(int(afternoonLeft.x() + 60), strip.y());
        QTest::mouseMove(window, onAfternoon);
        QTest::qWait(150);
        QVERIFY2(hoveredCards().contains("afternoon"), qPrintable(hoveredCards().join(",")));
        QTest::mouseMove(window, strip);
        QTest::qWait(150);
        QVERIFY2(hoveredCards().isEmpty(), qPrintable(hoveredCards().join(",")));
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, strip);
        QTest::qWait(400);
        QCOMPARE(tab->property("currentId").toString(), QString("afternoon"));
        QCOMPARE(flick->property("sideways").toReal(), sideways);
        // a wheel over the strip scrolls the page, as over the cards
        QVERIFY(flick->property("contentHeight").toReal() > flick->height() + 1);
        quint64 when = 1000;
        auto wheelScrolls = [&](const QPoint &p) {
            flick->setProperty("contentY", 0);
            QTest::qWait(50);
            QWheelEvent wheel(QPointF(p), window->mapToGlobal(QPointF(p)), QPoint(), QPoint(0, -120), Qt::NoButton,
                              Qt::NoModifier, Qt::NoScrollPhase, false, Qt::MouseEventNotSynthesized);
            wheel.setTimestamp(when += 1000);
            QGuiApplication::sendEvent(window, &wheel);
            QTest::qWait(600);
            return flick->property("contentY").toReal() > 0;
        };
        wheelScrolls(onAfternoon);   // (Qt 6.4's Flickable lets the first wheel event pass)
        QVERIFY(wheelScrolls(onAfternoon));
        QVERIFY(wheelScrolls(strip));
    }

    // Mac, Agents › Map (Plain) with 22 agents in five groups (agents-view.json puts Sales 2,
    // Your day 5 and Other 11 on the left; Reports 1 and System 3 on the right). The Map keeps
    // its picture (the Jarvis core, the groups around it, a line from the core's ring to every
    // group) and shows every agent without scrolling. On a page of 1260 x 1040 (a 1500 x 1100
    // window beside the sidebar) that is at three lines a row, in three columns: the core in
    // the middle one with a group above it and one below. So it is with the inspector open.
    // A shorter page takes lines off the rows (three, two, one), only when the roomier rows
    // can't fit, and moves as few groups from their side as it takes. Columns further out
    // come only when one line a row isn't enough, on a page wide enough for them. The arrow
    // keys walk the agents in the order they read, a click still opens the agent, and at every
    // density a row keeps its status dot, its question badge, its selected state and its
    // accessible name.
    void macAgentsMapFitsThePage()
    {
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        auto rig = macAgentsRig(agentsListNow("agents/list-many.json"), QSize(1260, 1040));
        QVERIFY(rig);
        QQuickItem *tab = rig->tab;
        QCOMPARE(rig->kit->agentsView().value("agents").toList().size(), 22);
        QCOMPARE(tab->property("mode").toString(), QString("map"));
        const auto typed = [&](QQuickItem *in, const char *type) { return rig->typed(type, in); };
        const auto accessibleName = [](QQuickItem *item) {
            for (QObject *child : item->children())
                if (QByteArray(child->metaObject()->className()).startsWith("QQuickAccessibleAttached"))
                    return child->property("name").toString();
            return QString();
        };
        // what a row keeps at every density ("eod" has a question waiting)
        const auto rowIsWhole = [&](const char *where) {
            QQuickItem *eod = rig->row("eod");
            QVERIFY2(eod, where);
            QVERIFY2(typed(eod, "MacStatusDot_"), where);
            QVERIFY2(typed(eod, "MacBadge_"), where);
            QVERIFY2(accessibleName(eod).startsWith("End-of-day wrap, "), qPrintable(accessibleName(eod)));
        };
        // where the core's middle is, across the page
        const auto coreMiddle = [&] {
            return rig->body()->mapToScene(QPointF(rig->body()->property("cx").toReal(), 0)).x();
        };
        // the page's height that leaves the Map this much to fit in
        const int chrome = 1040 - int(rig->body()->property("fitHeight").toReal());
        QVERIFY2(chrome > 0 && chrome < 300, qPrintable(QString::number(chrome)));

        AgentsLook look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY2(!look.scrolls, qPrintable(QString("content %1 in %2").arg(rig->flick()->property("contentHeight").toReal()).arg(look.viewHeight)));
        QCOMPARE(look.density, 0);   // three lines: nothing was taken off the rows
        QVERIFY(look.core);
        QCOMPARE(look.links, 5);     // a line to every group
        rowIsWhole("three lines");

        // 816 to fit in (a 1444 x 950 window): still three lines a row, which two columns
        // can't hold. The core takes the middle column of three, with Sales above it and
        // Your day below; Other keeps the left, Reports and System the right.
        QVERIFY(rig->resize(QSize(1260, chrome + 816)));
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(look.core && !look.scrolls);
        QCOMPARE(look.links, 5);
        QCOMPARE(look.density, 0);
        QCOMPARE(look.arrangement, QString("hub"));
        QCOMPARE(look.columns, 3);
        {
            QQuickItem *map = rig->body();
            const QRectF core = map->mapRectToScene(QRectF(map->property("cx").toReal() - 88, map->property("cy").toReal() - 88, 176, 176));
            const QRectF leads = MacAgentsRig::inScene(rig->row("leads")), eod = MacAgentsRig::inScene(rig->row("eod"));
            QVERIFY(leads.bottom() < core.top() && leads.left() < core.left() && leads.right() > core.right());
            QVERIFY(eod.top() > core.bottom() && eod.left() < core.left() && eod.right() > core.right());
            QVERIFY(MacAgentsRig::inScene(rig->row("journal")).right() < core.left());
            for (const char *id : {"self-report", "mac-doctor"})
                QVERIFY2(MacAgentsRig::inScene(rig->row(id)).left() > core.right(), id);
        }

        // The arrow keys go through the agents as they read: down a column, then the next one.
        QPointF before(-1, -1);
        QStringList walked;
        for (int i = 0; i < 22; ++i) {
            QVERIFY(QMetaObject::invokeMethod(tab, "move", Q_ARG(QVariant, 1)));
            const QString id = tab->property("currentId").toString();
            QVERIFY2(!walked.contains(id), qPrintable(id));
            walked << id;
            QQuickItem *row = rig->row(id);
            QVERIFY2(row, qPrintable(id));
            const QPointF at = MacAgentsRig::inScene(row).topLeft();
            QVERIFY2(at.x() > before.x() || (at.x() == before.x() && at.y() >= before.y()),
                     qPrintable(QString("%1 at %2,%3 after %4,%5").arg(id).arg(at.x()).arg(at.y()).arg(before.x()).arg(before.y())));
            before = at;
        }
        QVERIFY(QMetaObject::invokeMethod(tab, "move", Q_ARG(QVariant, 1)));
        QCOMPARE(tab->property("currentId").toString(), walked.last());   // the last one: the keys stop there
        QCOMPARE(walked, agentsMapOrder(rig->body()));

        // The inspector open on an agent: the page is narrower, and still shows everyone.
        QVERIFY(rig->resize(QSize(1260, 1040)));
        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QQuickItem *page = rig->typed("MacAgents_");
        QVERIFY(page);
        QVERIFY(!page->property("inspectorFloats").toBool());
        QTest::qWait(200);
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(!look.scrolls);
        QCOMPARE(look.density, 0);
        QVERIFY(look.core);
        QCOMPARE(look.links, 5);
        QVERIFY(MacAgentsRig::inScene(rig->flick()).right() <= 1260 - page->property("inspectorWidth").toReal() + 0.5);
        QVERIFY(rig->row("eod")->property("selected").toBool());
        QVERIFY(!rig->row("leads")->property("selected").toBool());
        QVERIFY(QMetaObject::invokeMethod(tab, "closeTop"));
        QTRY_VERIFY(!tab->property("panelShown").toBool());

        // Shorter pages, with and without the inspector: lines come off the rows as the page
        // gets shorter, never the other way; while the page doesn't scroll every agent is in
        // view; it scrolls only at one line a row; and the core and its lines are always there.
        for (const bool inspector : {false, true}) {
            if (inspector) {
                QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
                QTRY_VERIFY(tab->property("panelShown").toBool());
            }
            // the tallest group (Other, 11 agents) at each density, as it was drawn
            qreal tallest[3] = {0, 0, 0};
            int density = 0;
            QList<int> seen;
            for (int height = 1040; height >= 300; height -= 20) {
                QVERIFY(rig->resize(QSize(1260, height)));
                look = lookAt(*rig, 22);
                const QByteArray where = QString("1260 x %1%2").arg(height).arg(inspector ? " with the inspector" : "").toUtf8();
                QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
                QVERIFY2(look.core && look.links == 5, where);
                QVERIFY2(look.density >= density && look.density <= 2, where);
                density = look.density;
                if (!seen.contains(density))
                    seen << density;
                tallest[density] = look.tallestGroup;
                if (look.scrolls)
                    QVERIFY2(look.density == 2 && !look.legend, where);
                // a line came off only because the roomier rows couldn't fit: the tallest group
                // alone, drawn that way, would reach the page's bottom margin
                if (density > 0) {
                    QVERIFY2(tallest[density - 1] > 0, where);
                    QVERIFY2(tallest[density - 1] + 40 > look.viewHeight,
                             qPrintable(where + QString(": %1 would fit in %2").arg(tallest[density - 1]).arg(look.viewHeight)));
                }
                rowIsWhole(where.constData());
                if (inspector)
                    QVERIFY2(rig->row("eod")->property("selected").toBool(), where);
            }
            QCOMPARE(seen, (QList<int>{0, 1, 2}));   // this range of heights passes through all three
            QVERIFY(look.scrolls);                    // 1260 x 300 can't hold 22 agents
            if (inspector) {
                QVERIFY(QMetaObject::invokeMethod(tab, "closeTop"));
                QTRY_VERIFY(!tab->property("panelShown").toBool());
            }
        }

        // 746 to fit in (a 1444 x 880 window): two lines a row, on the two sides of the core.
        // Other, too tall beside its neighbours, crosses to the right, where only Reports fits
        // with it, so System comes over: Sales and Your day stay where agents-view.json has
        // them (the same columns the other way round would move three groups, not two).
        QVERIFY(rig->resize(QSize(1260, chrome + 746)));
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(look.core && !look.scrolls);
        QCOMPARE(look.links, 5);
        QCOMPARE(look.density, 1);
        QCOMPARE(look.arrangement, QString("sides"));
        QCOMPARE(look.columns, 2);
        for (const char *id : {"leads", "eod", "mac-doctor"})
            QVERIFY2(MacAgentsRig::inScene(rig->row(id)).right() < coreMiddle(), id);
        for (const char *id : {"journal", "self-report"})
            QVERIFY2(MacAgentsRig::inScene(rig->row(id)).left() > coreMiddle(), id);

        // 386 to fit in: one line a row, and three columns can't hold it. A wide page gets
        // a fourth column, its lines from the core passing behind the column between; a
        // page with no room for a fourth scrolls, the core still there.
        QVERIFY(rig->resize(QSize(1800, chrome + 386)));
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(look.core && !look.scrolls);
        QCOMPARE(look.links, 5);
        QCOMPARE(look.density, 2);
        QCOMPARE(look.columns, 4);
        QVERIFY(rig->resize(QSize(1100, chrome + 386)));
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(look.core && look.scrolls && !look.legend);
        QCOMPARE(look.links, 5);
        QCOMPARE(look.density, 2);
        QVERIFY(look.columns <= 3);

        // One line a row (1260 x 560 holds everyone that way): a click on a row opens its agent.
        QVERIFY(rig->resize(QSize(1260, 560)));
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QCOMPARE(look.density, 2);
        QVERIFY(!look.scrolls);
        QQuickItem *journal = rig->row("journal");
        QVERIFY(journal);
        QVERIFY(journal->height() >= 28);
        QTest::mouseClick(rig->window, Qt::LeftButton, Qt::NoModifier, MacAgentsRig::inScene(journal).center().toPoint());
        QTRY_COMPARE(tab->property("currentId").toString(), QString("journal"));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QTest::qWait(200);
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(!look.scrolls);
        QVERIFY(rig->row("journal")->property("selected").toBool());
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Mac, Agents › Map (Plain) with the few agents of a new kit (six, in four groups): there is
    // room for the Map as it was drawn before, so nothing changes: two columns (Your day on the
    // left, the rest on the right) around the Jarvis core, three lines a row, the legend under
    // them. A shorter page gives up the legend when there is no room left under the columns
    // (it can come back with shorter rows or with the groups put another way), and never the
    // core or its lines.
    void macAgentsMapKeepsItsCore()
    {
        auto rig = macAgentsRig(agentsListNow("agents/list.json"), QSize(1260, 1040));
        QVERIFY(rig);
        const int agents = rig->kit->agentsView().value("agents").toList().size();
        const int groups = 4;
        for (const QSize size : {QSize(1260, 1040), QSize(1120, 708), QSize(900, 600)}) {
            QVERIFY(rig->resize(size));
            const AgentsLook look = lookAt(*rig, agents);
            const QByteArray where = QString("%1 x %2").arg(size.width()).arg(size.height()).toUtf8();
            QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
            QVERIFY2(look.core && look.legend && !look.scrolls, where);
            QCOMPARE(look.links, groups);
            QCOMPARE(look.density, 0);
            QCOMPARE(look.columns, 2);
            QCOMPARE(look.arrangement, QString("sides"));
            // the sides agents-view.json gives: Your day left of the core, Reports right of it
            QQuickItem *core = MacAgentsRig::shown(rig->body(), [](QQuickItem *item) {
                return item->inherits("QQuickText") && item->property("text").toString() == "Jarvis"; }).first();
            const qreal middle = MacAgentsRig::inScene(core).center().x();
            QVERIFY2(MacAgentsRig::inScene(rig->row("eod")).right() < middle, where);
            QVERIFY2(MacAgentsRig::inScene(rig->row("self-report")).left() > middle, where);
        }
        // shorter and shorter: the core stays; the legend goes only when there is no room
        // for it, and doesn't come back while the rows and the groups stay as they are
        bool legend = true;
        int density = 0;
        QString places;
        QSet<QString> arrangements;
        for (int height = 600; height >= 300; height -= 10) {
            QVERIFY(rig->resize(QSize(900, height)));
            const AgentsLook look = lookAt(*rig, agents);
            const QByteArray where = QString("900 x %1").arg(height).toUtf8();
            QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
            QVERIFY2(look.core, where);
            QVERIFY2(look.links == groups, where);
            QVERIFY2(look.density >= density, where);
            if (look.density == density && look.places == places)
                QVERIFY2(legend || !look.legend, where);
            if (look.scrolls)
                QVERIFY2(look.density == 2 && !look.legend, where);
            else if (!look.legend)   // (24 over the legend and its line of 16)
                QVERIFY2(rig->body()->height() + 40 > rig->body()->property("fitHeight").toReal(), where);
            legend = look.legend;
            density = look.density;
            places = look.places;
            arrangements << look.arrangement;
        }
        QVERIFY(!legend);   // 900 x 300 has no room for it
        // on the way the groups went from their two sides to three columns, the core in the middle one
        QVERIFY(arrangements.contains("sides") && arrangements.contains("hub"));
    }

    // Mac, Agents › Map (Plain) in the smallest window (720 x 480, with the sidebar open and
    // closed) with 22 agents: they can't all be in view, so the page scrolls, at one line a row.
    // With the sidebar closed there is no room for a group each side of the core, so the core
    // sits on top, its lines running down between two columns; with it open there is room for
    // one column only, and the groups stack without the core. No row lies over another or is
    // cut off at the side, and the arrow keys bring each agent into view.
    void macAgentsMapScrollsWhenNothingFits()
    {
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        auto rig = macAgentsRig(agentsListNow("agents/list-many.json"), QSize(480, 428));
        QVERIFY(rig);
        QQuickItem *tab = rig->tab;
        for (const QSize size : {QSize(480, 428), QSize(720, 428)}) {
            QVERIFY(rig->resize(size));
            const AgentsLook look = lookAt(*rig, 22);
            const QByteArray where = QString("%1 x %2").arg(size.width()).arg(size.height()).toUtf8();
            QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
            QVERIFY2(look.scrolls, where);
            QCOMPARE(look.density, 2);
            QVERIFY2(!look.legend, where);
            const bool wide = size.width() == 720;
            QCOMPARE(look.core, wide);
            QCOMPARE(look.links, wide ? 5 : 0);
            QCOMPARE(look.arrangement, QString(wide ? "tree" : "stack"));
            QQuickItem *flick = rig->flick();
            const QRectF view = MacAgentsRig::inScene(flick);
            tab->setProperty("currentId", "");
            flick->setProperty("contentY", 0);
            QStringList walked;
            for (int i = 0; i < 22; ++i) {
                QVERIFY(QMetaObject::invokeMethod(tab, "move", Q_ARG(QVariant, 1)));
                const QString id = tab->property("currentId").toString();
                walked << id;
                QQuickItem *row = rig->row(id);
                QVERIFY2(row, qPrintable(id));
                const QRectF r = MacAgentsRig::inScene(row);
                QVERIFY2(r.top() >= view.top() - 0.5 && r.bottom() <= view.bottom() + 0.5,
                         qPrintable(where + QString(": %1 at %2 to %3, the view %4 to %5").arg(id).arg(r.top()).arg(r.bottom())
                                                .arg(view.top()).arg(view.bottom())));
            }
            QCOMPARE(QSet<QString>(walked.begin(), walked.end()).size(), 22);
            QCOMPARE(walked, agentsMapOrder(rig->body()));
            QVERIFY(flick->property("contentY").toReal() > 0);
            QCOMPARE(look.columns, wide ? 2 : 1);
        }

        // Still 720 x 428, in two columns. The inspector floats over a window this narrow; open
        // on an agent in the second column, the page moves sideways: that column comes to the
        // page's inset, the agent whole and left of the inspector, the first column out of sight.
        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "journal"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QQuickItem *page = rig->typed("MacAgents_"), *flick = rig->flick();
        QVERIFY(page && flick);
        QVERIFY(page->property("inspectorFloats").toBool());
        QTRY_VERIFY(flick->property("sideways").toReal() > 0);
        QTest::qWait(200);
        const qreal inset = page->property("inset").toReal();
        const qreal inspectorLeft = 720 - page->property("inspectorWidth").toReal();
        const QRectF view = MacAgentsRig::inScene(flick);
        const QRectF journal = MacAgentsRig::inScene(rig->row("journal"));
        QVERIFY2(journal.left() >= inset && journal.right() <= inspectorLeft,
                 qPrintable(QString("%1 to %2, the inspector from %3").arg(journal.left()).arg(journal.right()).arg(inspectorLeft)));
        QVERIFY(journal.top() >= view.top() - 0.5 && journal.bottom() <= view.bottom() + 0.5);
        QVERIFY(rig->row("journal")->property("selected").toBool());
        QVERIFY2(MacAgentsRig::inScene(rig->row("leads")).right() <= inset - 8,   // under the strip at the page's edge
                 qPrintable(QString::number(MacAgentsRig::inScene(rig->row("leads")).right())));
        QVERIFY(QMetaObject::invokeMethod(tab, "closeTop"));
        QTRY_VERIFY(!tab->property("panelShown").toBool());
        QTRY_COMPARE(flick->property("sideways").toReal(), 0.0);
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Mac, Agents › Map (Plain) on a page too narrow for a group on each side of the core
    // (the Map needs 720 for that; this page gives it 596), with 22 agents. The core goes on
    // top of two columns, its lines running between them: over both columns while that fits,
    // and when it doesn't, over the second one, the first starting beside the core. Each is
    // tried with the roomier rows first, so lines come off the rows only as the page gets
    // shorter. When neither fits at one line a row the page scrolls, the core over both.
    void macAgentsMapPutsItsCoreOnTopOfANarrowPage()
    {
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        auto rig = macAgentsRig(agentsListNow("agents/list-many.json"), QSize(660, 1040));
        QVERIFY(rig);
        QQuickItem *tab = rig->tab;
        QCOMPARE(rig->body()->width(), 596.0);
        const int chrome = 1040 - int(rig->body()->property("fitHeight").toReal());
        // (the room each takes with these agents: over both columns 1144, 928 and 664 at three,
        // two and one line a row; over the second 1014, 816 and 574)
        struct Case { int room; const char *arrangement; int density; bool scrolls; };
        for (const Case &c : {Case{1150, "tree", 0, false}, Case{1020, "corner", 0, false}, Case{930, "tree", 1, false},
                              Case{820, "corner", 1, false}, Case{670, "tree", 2, false}, Case{580, "corner", 2, false},
                              Case{560, "tree", 2, true}}) {
            QVERIFY(rig->resize(QSize(660, chrome + c.room)));
            const AgentsLook look = lookAt(*rig, 22);
            const QByteArray where = QString("%1 to fit in").arg(c.room).toUtf8();
            QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
            QVERIFY2(look.core, where);
            QVERIFY2(look.links == 5, where);
            QVERIFY2(look.columns == 2, where);
            QVERIFY2(look.arrangement == c.arrangement, qPrintable(where + ": " + look.arrangement));
            QVERIFY2(look.density == c.density, qPrintable(where + ": " + QString::number(look.density)));
            QVERIFY2(look.scrolls == c.scrolls, where);
            // where the core is: nothing beside it when it is over both columns; over the
            // second, the first column's agents begin beside it and nothing is to its right
            QQuickItem *map = rig->body();
            const QRectF core = map->mapRectToScene(QRectF(map->property("cx").toReal() - 88, map->property("cy").toReal() - 88, 176, 176));
            int beside = 0;
            for (QQuickItem *row : rig->rows()) {
                const QRectF r = MacAgentsRig::inScene(row);
                if (r.top() >= core.bottom())
                    continue;
                ++beside;
                QVERIFY2(r.right() < core.left(), qPrintable(where + ": " + MacAgentsRig::idOf(row)));
            }
            QVERIFY2(look.arrangement == "tree" ? beside == 0 : beside > 0, qPrintable(where + ": " + QString::number(beside)));
            // the arrow keys: down the first column, then the second
            tab->setProperty("currentId", "");
            QPointF before(-1, -1);
            QStringList walked;
            for (int i = 0; i < 22; ++i) {
                QVERIFY(QMetaObject::invokeMethod(tab, "move", Q_ARG(QVariant, 1)));
                const QString id = tab->property("currentId").toString();
                walked << id;
                QQuickItem *row = rig->row(id);
                QVERIFY2(row, qPrintable(where + ": " + id));
                const QRectF r = MacAgentsRig::inScene(row);
                const QPointF at(r.left(), r.top() + rig->flick()->property("contentY").toReal());
                QVERIFY2(at.x() > before.x() || (at.x() == before.x() && at.y() > before.y()), qPrintable(where + ": " + id));
                before = at;
            }
            QCOMPARE(walked, agentsMapOrder(map));
            rig->flick()->setProperty("contentY", 0);
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Mac, Agents › Map in the window as it ships (the real Main.qml) with those 22 agents, at
    // the sizes the window was kept at when the Map last didn't fit: 1145 x 880, 1444 x 950,
    // 1444 x 880 and 1200 x 760, each with the sidebar open and closed. At every one the Map
    // is its picture (the Jarvis core, inside the page, with a line to every group), every
    // agent is in view without scrolling, nothing lies over anything else, and the arrow keys
    // walk the agents as they read: down each column, the columns from the left. All of it
    // holds with an agent's panel open beside the page.
    void macAgentsMapKeepsItsPictureInTheRealWindow()
    {
        MacShell shell;
        QDir root(shell.mk.dir.path());
        write(root.filePath("list.json"), agentsListNow("agents/list-many.json"));
        write(root.filePath("suggestions.json"), agentsTabSuggestions());
        script(shell.mk.paths.bin + "/jarvis-agents", QString("#!/bin/sh\ncase \"$1\" in\nlist) cat '%1';;\nsuggestions) cat '%2';;\n"
                                                              "chat) echo '{\"messages\": []}';;\n*) echo ok;;\nesac\n")
                                                          .arg(root.filePath("list.json"), root.filePath("suggestions.json")));
        QVERIFY(shell.open("#!/bin/sh\nexit 0\n", QSize(1444, 950)));
        shell.eval("win.agentsMode = 'map'; win.showView('agents')");
        Kit *kit = shell.kit.get();
        QVERIFY(QTest::qWaitFor([kit] { return kit->agentsView().value("agents").toList().size() == 22; }, 5000));
        QQuickItem *content = shell.window->contentItem();
        const auto one = [&](const std::function<bool(QQuickItem *)> &fits) {
            const QList<QQuickItem *> found = MacAgentsRig::shown(content, fits);
            return found.isEmpty() ? nullptr : found.first();
        };
        const auto typed = [&](const char *type) {
            return one([type](QQuickItem *item) { return QString::fromLatin1(item->metaObject()->className()).startsWith(QLatin1String(type)); });
        };
        QTRY_VERIFY(typed("MacAgentsMap_"));
        QQuickItem *tab = typed("AgentsView_");
        QVERIFY(tab);
        QVERIFY(tab->property("macPlain").toBool());
        QCOMPARE(tab->property("mode").toString(), QString("map"));

        for (const QSize size : {QSize(1145, 880), QSize(1444, 950), QSize(1444, 880), QSize(1200, 760)}) {
            for (const bool open : {true, false}) {
                const QByteArray where = QString("%1 x %2, the sidebar %3").arg(size.width()).arg(size.height())
                                             .arg(open ? "open" : "closed").toUtf8();
                shell.window->resize(size);
                shell.eval(QString("win.macSidebarOpen = %1").arg(open ? "true" : "false"));
                QTRY_COMPARE(shell.window->size(), size);
                QTRY_COMPARE(tab->width(), qreal(size.width() - (open ? shell.sidebar()->width() : 0)));
                QTest::qWait(150);
                QQuickItem *map = typed("MacAgentsMap_");
                QQuickItem *flick = one([](QQuickItem *item) { return item->property("sideways").isValid(); });
                QVERIFY2(map && flick, where);
                // the page ends inside the window, so what is in view on it is on the screen
                const QRectF view = MacAgentsRig::inScene(flick);
                QVERIFY2(view.left() >= (open ? shell.sidebar()->width() : 0) && view.right() <= size.width() + 0.5
                         && view.bottom() <= size.height() + 0.5, where);
                const AgentsLook look = lookAt(map, flick, 22);
                QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
                QVERIFY2(look.core, where);
                QVERIFY2(look.links == 5, qPrintable(where + ": " + QString::number(look.links)));
                QVERIFY2(!look.scrolls && flick->property("contentHeight").toReal() <= flick->height() + 0.5,
                         qPrintable(where + QString(": %1 in %2").arg(flick->property("contentHeight").toReal()).arg(flick->height())));
                QVERIFY2(look.density >= 0 && look.density <= 2, where);
                // 1444 x 950 has the room for three lines a row; none of these needs one line
                QVERIFY2(look.density <= 1, where);
                if (size == QSize(1444, 950))
                    QVERIFY2(look.density == 0, where);

                // the arrow keys, from the first agent to the last
                tab->setProperty("currentId", "");
                tab->forceActiveFocus();
                QPointF before(-1, -1);
                QStringList walked;
                for (int i = 0; i < 22; ++i) {
                    QTest::keyClick(shell.window, Qt::Key_Down);
                    const QString id = tab->property("currentId").toString();
                    QVERIFY2(!id.isEmpty() && !walked.contains(id), qPrintable(where + ": " + id));
                    walked << id;
                    QQuickItem *row = nullptr;
                    for (QQuickItem *item : MacAgentsRig::shown(map, [](QQuickItem *item) {
                             return item->property("agent").isValid() && item->property("selected").isValid(); }))
                        if (MacAgentsRig::idOf(item) == id)
                            row = item;
                    QVERIFY2(row, qPrintable(where + ": " + id));
                    QVERIFY2(row->property("selected").toBool(), qPrintable(where + ": " + id));
                    const QPointF at = MacAgentsRig::inScene(row).topLeft();
                    QVERIFY2(at.x() > before.x() || (at.x() == before.x() && at.y() > before.y()),
                             qPrintable(where + QString(": %1 at %2,%3 after %4,%5").arg(id).arg(at.x()).arg(at.y()).arg(before.x()).arg(before.y())));
                    before = at;
                }
                QCOMPARE(walked, agentsMapOrder(map));
                QCOMPARE(flick->property("contentY").toReal(), 0.0);   // nothing had to scroll into view

                // an agent's panel open beside the page: narrower, and still the whole picture
                QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
                QTRY_VERIFY2(tab->property("panelShown").toBool(), where);
                QQuickItem *page = typed("MacAgents_");
                QVERIFY2(page && !page->property("inspectorFloats").toBool(), where);
                QTRY_VERIFY2(MacAgentsRig::inScene(flick).right() <= size.width() - page->property("inspectorWidth").toReal() + 0.5, where);
                QTest::qWait(200);
                const AgentsLook beside = lookAt(map, flick, 22);
                QVERIFY2(beside.problems.isEmpty(), qPrintable(where + ", a panel open: " + beside.problems.join("\n")));
                QVERIFY2(beside.core && beside.links == 5, where);
                QVERIFY2(!beside.scrolls, qPrintable(where + QString(", a panel open: %1 in %2 (%3, %4 lines off)")
                                                                 .arg(flick->property("contentHeight").toReal()).arg(flick->height())
                                                                 .arg(beside.arrangement).arg(beside.density)));
                QVERIFY2(QMetaObject::invokeMethod(tab, "closeTop"), where);
                QTRY_VERIFY2(!tab->property("panelShown").toBool(), where);
            }
        }
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    // Mac, Agents › Cards (Plain) with 22 agents: on a page of 1260 x 1040 every card is in
    // view without scrolling, with the inspector open too; the cards get more columns, then
    // shorter, only as far as that takes. In the smallest window they scroll, none over another.
    void macAgentCardsFitThePage()
    {
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        auto rig = macAgentsRig(agentsListNow("agents/list-many.json"), QSize(1260, 1040));
        QVERIFY(rig);
        QQuickItem *tab = rig->tab;
        tab->setProperty("mode", "cards");
        QTRY_VERIFY(rig->typed("MacAgentCards_"));
        QTest::qWait(200);
        AgentsLook look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY2(!look.scrolls, qPrintable(QString("content %1 in %2").arg(rig->flick()->property("contentHeight").toReal()).arg(look.viewHeight)));
        QVERIFY(look.columns >= 3);
        QCOMPARE(tab->property("cardColumns").toInt(), look.columns);   // up and down move by a row of cards

        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QTest::qWait(200);
        look = lookAt(*rig, 22);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(!look.scrolls);
        QVERIFY(rig->row("eod")->property("selected").toBool());
        QVERIFY(rig->typed("MacBadge_", rig->row("eod")));
        QVERIFY(rig->typed("MacStatusDot_", rig->row("eod")));
        QVERIFY(QMetaObject::invokeMethod(tab, "closeTop"));
        QTRY_VERIFY(!tab->property("panelShown").toBool());

        // shorter pages: the cards only get shorter, and scroll only at their shortest
        int density = 0;
        qreal cardHeight = 1e9;
        for (int height = 1040; height >= 300; height -= 20) {
            QVERIFY(rig->resize(QSize(1260, height)));
            look = lookAt(*rig, 22);
            const QByteArray where = QString("1260 x %1").arg(height).toUtf8();
            QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
            QVERIFY2(look.density >= density, where);
            const qreal h = rig->row("eod")->height();
            QVERIFY2(h <= cardHeight, where);
            if (look.scrolls)
                QVERIFY2(rig->body()->property("densest").toBool(), where);
            density = look.density;
            cardHeight = h;
        }
        QVERIFY(look.scrolls);

        // the smallest window, with the sidebar open and closed
        for (const QSize size : {QSize(480, 428), QSize(720, 428)}) {
            QVERIFY(rig->resize(size));
            look = lookAt(*rig, 22);
            const QByteArray where = QString("%1 x %2").arg(size.width()).arg(size.height()).toUtf8();
            QVERIFY2(look.problems.isEmpty(), qPrintable(where + ": " + look.problems.join("\n")));
            QVERIFY2(look.scrolls, where);
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Mac, Agents › Cards (Plain) with a few agents: the cards as they were, three columns of
    // cards 106 tall with two lines of what the agent did.
    void macAgentCardsStayRoomyWhenThereIsRoom()
    {
        auto rig = macAgentsRig(agentsListNow("agents/list.json"), QSize(1260, 1040));
        QVERIFY(rig);
        const int agents = rig->kit->agentsView().value("agents").toList().size();
        rig->tab->setProperty("mode", "cards");
        QTRY_VERIFY(rig->typed("MacAgentCards_"));
        for (const QSize size : {QSize(1260, 1040), QSize(1120, 708)}) {
            QVERIFY(rig->resize(size));
            const AgentsLook look = lookAt(*rig, agents);
            QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
            QVERIFY(!look.scrolls);
            QCOMPARE(look.density, 0);
            QCOMPARE(look.columns, 3);
            QCOMPARE(rig->row("eod")->height(), 106.0);
        }
    }

    // Every key is in the Portuguese catalog once: the JSON reader keeps only
    // one of two equal keys, so a second (merged) translation would be lost.
    void portugueseHasEachKeyOnce()
    {
        QFile catalog(":/i18n/pt.json");
        QVERIFY(catalog.open(QIODevice::ReadOnly));
        const QString text = QString::fromUtf8(catalog.readAll());
        QVERIFY(!QJsonDocument::fromJson(text.toUtf8()).object().isEmpty());
        // one "key": "value" pair per line, as the file is written
        // (plural forms nest one level deeper: "one", "other")
        static const QRegularExpression pair(QStringLiteral("^  \"((?:[^\"\\\\]|\\\\.)*)\"\\s*:"),
                                             QRegularExpression::MultilineOption);
        QSet<QString> seen;
        QStringList twice;
        auto it = pair.globalMatch(text);
        while (it.hasNext()) {
            const QString key = it.next().captured(1);
            if (seen.contains(key))
                twice << key;
            seen.insert(key);
        }
        QVERIFY(seen.size() > 500);
        QVERIFY2(twice.isEmpty(), qPrintable("twice in pt.json: " + twice.join(", ")));
    }

    // Omarchy's shell is the one it had: the rail, the chat list and the chat
    // header are untouched (the Linux pictures are compared pixel for pixel
    // as well; re-render with ISMAC=0 before changing these).
    void linuxShellIsUnchanged()
    {
        const QHash<QString, QByteArray> expected{
            {"KitRail.qml", "0011d1082521d1405d0fb9e89ab4c22fa2bbe87e27b4e07bd26ebf57c44fcbf2"},
            {"ConversationSidebar.qml", "37dd85306a810b76785a2ed29a2434b9cfc409f2e91c8877b3a22db818a1f331"},
            {"ChatHeader.qml", "0674c9a7889e1ad89289f0b15adad53095f34a48dee26f7f45466e6ee890f648"},
        };
        for (auto it = expected.cbegin(); it != expected.cend(); ++it) {
            QFile file(":/" + it.key());
            QVERIFY(file.open(QIODevice::ReadOnly));
            QCOMPARE(QCryptographicHash::hash(file.readAll(), QCryptographicHash::Sha256).toHex(), it.value());
        }
    }

    // The Mac sidebar, the palette and every Mac component load, and the
    // palette reaches the views that left the sidebar (Connections, Commands,
    // Controls, the Guide) and the Settings window.
    void macShellLoadsAndThePaletteReachesEverything()
    {
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(kitPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");

        static QStringList problems;
        problems.clear();
        static QtMessageHandler previous = nullptr;
        previous = qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &context, const QString &message) {
            // QtQuick.Effects (the shadows) arrives with Qt 6.5; a Qt without it only drops the shadow.
            // Material's roundedScale (6.5) is likewise only skipped.
            if (type != QtDebugMsg && type != QtInfoMsg && !message.contains("MacShadowEffect")
                && !message.contains("QtQuick.Effects") && !message.contains("roundedScale")
                && message.contains("qrc:/"))
                problems << message;
            if (previous)
                previous(type, context, message);
        });
        // a failing check returns early: the handler goes back all the same
        const auto restoreHandler = qScopeGuard([] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
import "qrc:/mac"
ApplicationWindow {
    id: shell
    width: 1100; height: 760; visible: true
    property string view: "chat"
    property var calls: []
    function note(what) { calls = calls.concat([what]) }
    function showView(v) { note("view:" + v); view = v }
    function openChat(id) { note("chat:" + id) }
    function startNewChat() { note("new") }
    function openSettings(tab) { note("settings:" + tab) }
    function usePrompt(text) { note("prompt:" + text) }
    function toggleSidebar() { note("sidebar") }
    function showShortcuts() { note("shortcuts") }
    MacSidebar { objectName: "sidebar"; width: 240; height: parent.height; current: shell.view
                 onViewChosen: (v) => shell.showView(v); onSettingsRequested: shell.openSettings("general") }
    MacCommandPalette { objectName: "palette"; shell: shell }
    Loader { objectName: "gallery"; x: 240; width: 860; height: 760; source: "qrc:/mac/MacGallery.qml" }
    MacToolbar { objectName: "toolbar"; x: 240; width: 860; title: "Title"; trailing: Component { MacChatToolbar {} } }
    MacSheet { objectName: "sheet"; width: 300; Item { implicitHeight: 40 } }
    HelpOverlay { objectName: "help"; anchors.fill: parent; visible: false }
    Toast { objectName: "toast" }
}
)", QUrl("qrc:/MacShellTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QObject *palette = window->findChild<QObject *>("palette");
        QObject *sidebar = window->findChild<QObject *>("sidebar");
        QObject *gallery = window->findChild<QObject *>("gallery");
        QVERIFY(palette && sidebar && gallery);
        QTRY_VERIFY(gallery->property("item").value<QObject *>() != nullptr);

        // no chats yet: no draft "New Chat" row above "Your chats show up here."
        // (macShellEscClosesPopupsFirst sees it once there is a chat)
        QVERIFY(sidebar->property("rows").toList().isEmpty());

        QVERIFY(QMetaObject::invokeMethod(palette, "open"));
        QTRY_VERIFY(palette->property("opened").toBool());
        auto runRow = [&](const QString &title) {
            const QVariantList list = palette->property("rows").toList();
            for (int i = 0; i < list.size(); ++i)
                if (list.at(i).toMap().value("title").toString() == title) {
                    QMetaObject::invokeMethod(palette, "activate", Q_ARG(QVariant, i));
                    return true;
                }
            return false;
        };
        QVERIFY(runRow("Jarvis Guide"));
        QVERIFY(QMetaObject::invokeMethod(palette, "search", Q_ARG(QVariant, QString("connections"))));
        QVERIFY(runRow("Connections Settings"));
        QVERIFY(QMetaObject::invokeMethod(palette, "search", Q_ARG(QVariant, QString("commands"))));
        QVERIFY(runRow("Shortcuts Settings"));   // the slash commands and things to ask live there
        QVERIFY(QMetaObject::invokeMethod(palette, "search", Q_ARG(QVariant, QString("voice"))));
        QVERIFY(runRow("Voice Settings"));       // the Controls page's switches
        QVERIFY(QMetaObject::invokeMethod(palette, "search", Q_ARG(QVariant, QString())));
        QVERIFY(runRow("Settings"));
        QVERIFY(runRow("Keyboard Shortcuts"));
        QVERIFY(runRow("New Chat"));
        const QStringList calls = window->property("calls").toStringList();
        QCOMPARE(calls, QStringList({"view:guide", "settings:connections", "settings:shortcuts", "settings:voice",
                                     "settings:general", "shortcuts", "new"}));

        // a view picked in the sidebar
        QVERIFY(QMetaObject::invokeMethod(sidebar, "viewChosen", Q_ARG(QString, "work")));
        QCOMPARE(window->property("view").toString(), QString("work"));

        qInstallMessageHandler(previous);
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // The chat on a Mac (chat/*.qml): the composer floats over the list (no
    // height of its own, the list's bottom padding makes room), a finished
    // turn's tool steps fold into "N steps" and open on request, the empty chat
    // takes the composer into its slot, and the text helpers do their job.
    // With isMac false the same files keep the Linux layout.
    void macChatFoldsStepsAndFloatsTheComposer()
    {
        for (const bool mac : {true, false}) {
            QTemporaryDir dir;
            const BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
            ConversationStore store(paths.dataDirectory + "/conversations");
            const QJsonArray entries = QJsonDocument::fromJson(fixture("mac-chat-entries.json")).array();
            QVERIFY(store.save({"20260101-000000-dddddddd", "Table", "", dir.path(), 1, 2, entries}));
            Backend backend(paths);
            backend.openConversation("20260101-000000-dddddddd");
            QCOMPARE(backend.entries()->count(), 6);
            Kit kit(kitPaths(dir));
            Theme theme(dir.path());
            Translator translator(dir.path() + "/language", ":/i18n");

            static QStringList problems;
            problems.clear();
            static QtMessageHandler previous = nullptr;
            previous = qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &context, const QString &message) {
                if (type != QtDebugMsg && type != QtInfoMsg && !message.contains("MacShadowEffect")
                    && !message.contains("QtQuick.Effects") && !message.contains("roundedScale")
                    && !message.contains("containerStyle")
                    && message.contains("qrc:/"))
                    problems << message;
                if (previous)
                    previous(type, context, message);
            });
            // a failing check returns early: the handler goes back all the same
            const auto restoreHandler = qScopeGuard([] { qInstallMessageHandler(previous); });

            QQmlApplicationEngine engine;
            QQmlContext *context = engine.rootContext();
            context->setContextProperty("translator", &translator);
            context->setContextProperty("theme", &theme);
            context->setContextProperty("backend", &backend);
            context->setContextProperty("kit", &kit);
            context->setContextProperty("mod", mac ? QStringLiteral("⌘") : QStringLiteral("Ctrl+"));
            context->setContextProperty("isMac", mac);
            context->setContextProperty("isWindows", false);
            context->setContextProperty("macUnifiedTitleBar", mac);
            context->setContextProperty("monoFont", QStringLiteral("monospace"));
            addActivity(context);
            engine.loadData(fixture("mac-chat.qml"), QUrl("qrc:/ChatTest.qml"));
            QVERIFY(!engine.rootObjects().isEmpty());
            auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(window);
            QObject *composer = window->findChild<QObject *>("composer");
            QObject *messages = window->findChild<QObject *>("messages");
            QVERIFY(composer && messages);
            auto call = [&](const char *method, const QVariant &arg) {
                QVariant out;
                QMetaObject::invokeMethod(window, method, Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, arg));
                return out;
            };

            if (!mac) {
                // Linux: the composer box takes its own height, the rows their own layout
                QVERIFY(composer->property("implicitHeight").toReal() > 40);
                QCOMPARE(messages->property("bottomMargin").toReal(), 12.0);
                QTRY_VERIFY(call("rowHeight", 2).toReal() > 0);
                // every entry is a row; opening steps is a Mac thing
                QCOMPARE(messages->property("count").toInt(), 6);
                QVERIFY(QMetaObject::invokeMethod(messages, "setStepsOpen", Q_ARG(QVariant, 1), Q_ARG(QVariant, true)));
                QVERIFY(!backend.foldedEntries()->runOpen(1));
                qInstallMessageHandler(previous);
                QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
                continue;
            }

            // the composer floats: no height in the layout, the list makes room under it
            QCOMPARE(composer->property("implicitHeight").toReal(), 0.0);
            QTRY_VERIFY(window->property("composerHeight").toReal() >= 75);
            QCOMPARE(messages->property("bottomMargin").toReal(), window->property("composerHeight").toReal() + 32);

            // the finished turn's two steps fold under "2 steps": one row for the
            // run (the second step isn't in the list); opening shows both
            QTRY_VERIFY(call("rowHeight", 1).toReal() >= 26);
            const qreal folded = call("rowHeight", 1).toReal();   // "2 steps" under the gap above it
            QCOMPARE(messages->property("count").toInt(), 5);
            QCOMPARE(call("rowHeight", 2).toReal(), -1.0);
            QVERIFY(QMetaObject::invokeMethod(messages, "setStepsOpen", Q_ARG(QVariant, 1), Q_ARG(QVariant, true)));
            QCOMPARE(messages->property("count").toInt(), 6);
            QTRY_COMPARE(call("rowHeight", 2).toReal(), 26.0);
            QTRY_COMPARE(call("rowHeight", 1).toReal(), folded + 26);   // "2 steps" and the first step
            QVERIFY(QMetaObject::invokeMethod(messages, "setStepsOpen", Q_ARG(QVariant, 2), Q_ARG(QVariant, false)));
            QCOMPARE(messages->property("count").toInt(), 5);
            QTRY_COMPARE(call("rowHeight", 2).toReal(), -1.0);
            QTRY_COMPARE(call("rowHeight", 1).toReal(), folded);

            // the text helpers
            const QStringList helpers = window->property("helpers").toStringList();
            QCOMPARE(helpers.value(0), QString("CSS"));
            QCOMPARE(helpers.value(1), QString("Python"));
            QCOMPARE(helpers.value(2), QString("Code"));
            QCOMPARE(helpers.value(3), QString("Reading|src/Pricing.css"));
            QCOMPARE(helpers.value(4), QString("Searching files…|"));
            QCOMPARE(helpers.value(5), QString("Searching the web for|“grid”"));
            QVERIFY(helpers.value(6).contains("<span style=\"color:#e\">.plans</span>"));
            QVERIFY(helpers.value(6).contains("<span style=\"color:#p\">gap</span>"));
            QVERIFY(helpers.value(6).contains("<span style=\"color:#n\">16px</span>"));
            QCOMPARE(helpers.value(7), QString("p:Hi,li:a,li:b,li:c"));
            QVERIFY(helpers.value(8).contains("font-weight:600\">b</span>"));
            QVERIFY(helpers.value(8).contains("font-family:'M'"));
            QVERIFY(helpers.value(8).contains("href=\"example.com/a\""));

            // an empty chat: the welcome shows and takes the composer into its slot
            backend.newChat();
            QTRY_VERIFY(window->property("welcomeShown").toBool());
            QTRY_VERIFY(window->property("composerHeight").toReal() >= 92);

            qInstallMessageHandler(previous);
            QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
        }
    }

    // A step's symbol comes from its tool and its object from Backend, so both
    // work in Portuguese too (the labels are translated in streamparser.cpp).
    void macStepsUseTheToolAndTheTranslatedObject()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "pt\n");
        Translator translator(dir.path() + "/language", ":/i18n");
        QCOMPARE(translator.language(), QString("pt"));
        QCoreApplication::installTranslator(&translator);
        struct Uninstall { Translator *t; ~Uninstall() { QCoreApplication::removeTranslator(t); } } uninstall{&translator};

        const QString folder = "/srv/demo/Work/site";
        QString object;
        QCOMPARE(describeTool("Read", {{"file_path", folder + "/src/x.css"}}, folder, &object), QString("A ler src/x.css"));
        QCOMPARE(object, QString("src/x.css"));
        QCOMPARE(describeTool("WebSearch", {{"query", "grid"}}, folder, &object), QString("A pesquisar na web por “grid”"));
        QCOMPARE(object, QString("“grid”"));
        QCOMPARE(describeTool("Bash", {{"description", "List files"}}, folder, &object), QString("A executar um comando: List files"));
        QCOMPARE(object, QString("List files"));
        QCOMPARE(describeTool("mcp__claude_ai_Gmail__search_threads", {}, folder, &object), QString("A usar Gmail (search threads)"));
        QCOMPARE(object, QString("Gmail (search threads)"));
        QCOMPARE(describeTool("Grep", {}, folder, &object), QString("A procurar ficheiros…"));
        QCOMPARE(object, QString());

        // A real run keeps the tool and the object with each step
        const BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\ncat > /dev/null\ncat '%1'\n")
            .arg(QString(FIXTURES "/tool-use.ndjson")));
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("what's here?"));
        QVERIFY(finished.wait(5000));
        EntryModel *entries = backend.entries();
        int read = -1, bash = -1;
        for (int r = 0; r < entries->count(); ++r) {
            const QString tool = entries->data(entries->index(r), EntryModel::ToolNameRole).toString();
            if (tool == "Read") read = r;
            if (tool == "Bash") bash = r;
        }
        QVERIFY(read >= 0 && bash >= 0);
        const QString readLabel = entries->data(entries->index(read), EntryModel::LabelRole).toString();
        const QString readObject = entries->data(entries->index(read), EntryModel::StepObjectRole).toString();
        QVERIFY2(readLabel.startsWith("A ler ") && readLabel.endsWith(readObject) && readObject.endsWith("a.txt"),
                 qPrintable(readLabel + " | " + readObject));
        QCOMPARE(entries->data(entries->index(bash), EntryModel::StepObjectRole).toString(),
                 QString("Print working directory"));
        QCoreApplication::removeTranslator(&translator);

        // A step saved before steps had an object reads as undefined (the English words decide)
        EntryModel old;
        old.append({{"kind", "tool"}, {"label", "Reading a.txt"}});
        QVERIFY(!old.data(old.index(0), EntryModel::StepObjectRole).isValid());
        QCOMPARE(old.data(old.index(0), EntryModel::ToolNameRole).toString(), QString());

        // In English the object is the same
        QCOMPARE(describeTool("Read", {{"file_path", folder + "/src/x.css"}}, folder, &object), QString("Reading src/x.css"));
        QCOMPARE(object, QString("src/x.css"));

        // ChatText: the icon from the tool, the emphasis from the object
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData(R"(
            import QtQuick
            import "qrc:/chat/ChatText.js" as T
            QtObject {
                property var out: [
                    T.splitStep("A ler src/x.css", "src/x.css").join("|"),
                    T.splitStep("A pesquisar na web por “grid”", "“grid”").join("|"),
                    T.splitStep("A procurar ficheiros…", "").join("|"),
                    T.splitStep("Reading src/x.css", undefined).join("|"),
                    T.stepIcon("A ler src/x.css", "Read"),
                    T.stepIcon("A procurar ficheiros…", "Grep"),
                    T.stepIcon("A pesquisar na web por “grid”", "WebSearch"),
                    T.stepIcon("A executar um comando: x", "Bash"),
                    T.stepIcon("A usar Gmail", "mcp__claude_ai_Gmail__search"),
                    T.stepIcon("Reading src/x.css", ""),
                    T.stepIcon("A ler src/x.css", "")
                ]
            })", QUrl("qrc:/StepTest.qml"));
        QScopedPointer<QObject> object2(component.create());
        QVERIFY2(object2, qPrintable(component.errorString()));
        const QStringList out = object2->property("out").toStringList();
        QCOMPARE(out, QStringList({"A ler|src/x.css", "A pesquisar na web por|“grid”", "A procurar ficheiros…|",
                                   "Reading|src/x.css", "doc", "search", "globe", "terminal", "bolt", "doc", "bolt"}));
    }

    // Read Aloud under a reply and "Sign in from Terminal instead" (Mac)
    void readAloudAndTerminalSignIn()
    {
        QTemporaryDir dir;
        BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
        const QString sayLog = dir.filePath("say.log");
        paths.say = dir.filePath("say");
        write(paths.say, QString("#!/bin/sh\necho \"$*\" >> '%1'\n").arg(sayLog).toUtf8());
        QFile::setPermissions(paths.say, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        Backend backend(paths);
        QVERIFY(backend.canReadAloud());
        QVERIFY(QMetaObject::invokeMethod(&backend, "speak", Q_ARG(QString, "**Done**: see [the PR](https://x)")));
        QTRY_VERIFY(QFile::exists(sayLog));
        QTRY_COMPARE(QString::fromUtf8(readFile(sayLog)).trimmed(), QString("Done: see the PR"));

        // claude /login in a terminal, quoted for Terminal.app on a Mac
        QCOMPARE(Backend::loginTerminalCommand("/usr/bin/claude", "/home/x", false),
                 QStringList({"xdg-terminal-exec", "--dir=/home/x", "--", "env", "-u", "CLAUDE_CONFIG_DIR",
                              "OMARCHY_AGENT_CLAUDE_HOME=", "/usr/bin/claude", "/login"}));
        const QStringList mac = Backend::loginTerminalCommand("/opt/claude", "/Users/x/it's", true);
        QCOMPARE(mac.value(0), QString("/usr/bin/osascript"));
        QCOMPARE(mac.last(), QString("tell application \"Terminal\" to do script "
                                     "\"cd '/Users/x/it'\\\\''s' && env -u CLAUDE_CONFIG_DIR '/opt/claude' /login\""));
        QVERIFY(backend.metaObject()->indexOfMethod("signInInTerminal()") >= 0);
    }

    // Stop while Jarvis is in the middle of a long run of steps: the window keeps
    // answering, and so does opening that chat again. (With every step of a
    // folded run as an empty row, a run of 150 hung the list for a minute.)
    void macAStoppedChatStaysResponsive()
    {
        QTemporaryDir dir;
        const int steps = 180;
        const BackendPaths paths = fakePaths(dir, QString(
            "#!/bin/sh\ncat > /dev/null\ni=0\nwhile [ $i -lt %1 ]; do\n"
            "printf '{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\","
            "\"id\":\"toolu_%s\",\"name\":\"Read\",\"input\":{\"file_path\":\"/srv/demo/a%s.txt\"}}]}}\\n' $i $i\n"
            "printf '{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{\"tool_use_id\":\"toolu_%s\","
            "\"type\":\"tool_result\",\"content\":\"ok\"}]}}\\n' $i\n"
            "i=$((i+1))\ndone\nexec sleep 30\n").arg(steps));
        // a long chat already: many turns of text and steps, taller than the window
        QJsonArray earlier;
        for (int turn = 0; turn < 40; ++turn) {
            earlier.append(QJsonObject{{"kind", "user"}, {"text", QString("Question %1 about the events table").arg(turn)}});
            earlier.append(QJsonObject{{"kind", "text"}, {"text", "Looking at it now.\n\n- one thing\n- another `thing`"}});
            for (int step = 0; step < 3; ++step)
                earlier.append(QJsonObject{{"kind", "tool"}, {"name", "mcp__supabase__execute_sql"},
                                           {"label", "Using Supabase (execute sql)"}, {"object", "Supabase (execute sql)"},
                                           {"detail", "select 1"}, {"result", QString(600, 'x')}});
            earlier.append(QJsonObject{{"kind", "text"},
                                       {"text", "Here is what I found:\n\n```sql\nselect pid from pg_stat_activity;\n```\n\nThat shows it."}});
        }
        ConversationStore store(paths.dataDirectory + "/conversations");
        QVERIFY(store.save({"20260101-000000-eeeeeeee", "Events", "", dir.path(), 1, 2, earlier}));
        Backend backend(paths);
        backend.openConversation("20260101-000000-eeeeeeee");
        const int before = backend.entries()->count();
        Kit kit(kitPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData(fixture("mac-chat.qml"), QUrl("qrc:/ChatTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QObject *messages = window->findChild<QObject *>("messages");
        QVERIFY(messages);
        auto rowsMade = [&] {
            QVariant out;
            QMetaObject::invokeMethod(window, "rowCount", Q_RETURN_ARG(QVariant, out));
            return out.toInt();
        };
        // each earlier turn is four rows: the question, a line, "3 steps", the answer
        QTRY_COMPARE(messages->property("count").toInt(), 40 * 4);

        QSignalSpy finished(&backend, &Backend::replyFinished);
        QVERIFY(backend.send("what's here?"));
        // while the turn is under way its steps show one per line
        QTRY_VERIFY_WITH_TIMEOUT(backend.entries()->count() >= before + 1 + steps, 20000);
        QTRY_COMPARE(messages->property("count").toInt(), 40 * 4 + 1 + steps);
        QTest::qWait(200);
        QElapsedTimer clock;
        clock.start();
        backend.stop();
        QVERIFY(finished.wait(5000));
        QVERIFY(!backend.busy());
        // the run folds into one row, and the list only made the rows it shows
        QCOMPARE(messages->property("count").toInt(), 40 * 4 + 3);
        QTest::qWait(1000);
        QVERIFY2(clock.elapsed() < 5000, qPrintable(QString::number(clock.elapsed())));
        QVERIFY2(rowsMade() < 120, qPrintable(QString::number(rowsMade())));

        // and the same chat, opened again
        const QString id = backend.currentId();
        backend.newChat();
        QTest::qWait(200);
        clock.restart();
        backend.openConversation(id);
        QCOMPARE(messages->property("count").toInt(), 40 * 4 + 3);
        QTest::qWait(1000);
        QVERIFY2(clock.elapsed() < 4000, qPrintable(QString::number(clock.elapsed())));
        QVERIFY2(rowsMade() < 120, qPrintable(QString::number(rowsMade())));
        QCOMPARE(backend.entries()->at(backend.entries()->count() - 1).value("kind").toString(), QString("notice"));
        // opening the long run shows its steps; the list still makes only what fits
        backend.foldedEntries()->setRunOpen(before + 1, true);
        QCOMPARE(messages->property("count").toInt(), 40 * 4 + 2 + steps);
        QTest::qWait(300);
        QVERIFY2(rowsMade() < 250, qPrintable(QString::number(rowsMade())));
    }

    // Messages written while Jarvis answers wait in the chat's queue and go out
    // one by one once the reply is in, in the background too; one can be taken
    // back out to edit, files and all.
    void messagesQueueWhileAnswering()
    {
        QTemporaryDir dir;
        const QString gate = dir.filePath("go");
        const QString prompts = dir.filePath("prompts");
        // "slow" messages wait for a file; every prompt is noted
        const BackendPaths paths = fakePaths(dir, QString(
            "#!/bin/sh\nprompt=$(cat)\necho \"$prompt\" >> '%3'\n"
            "case \"$prompt\" in *slow*) while [ ! -e '%1' ]; do sleep 0.05; done;; esac\n"
            "cat '%2'\n").arg(gate, QString(FIXTURES "/say-hi.ndjson"), prompts));
        auto read = [](const QString &path) {
            QFile f(path);
            return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
        };
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QSignalSpy queuedChanged(&backend, &Backend::queuedChanged);

        QVERIFY(backend.send("a slow one"));
        QVERIFY(backend.busy());
        QVERIFY(!backend.send("   "));   // nothing to queue
        QVERIFY(backend.send("second"));
        QVERIFY(backend.send("third"));
        QCOMPARE(backend.queued().size(), 2);
        QCOMPARE(backend.queued().at(0).toMap().value("text").toString(), QString("second"));
        QVERIFY(queuedChanged.count() >= 2);
        QCOMPARE(backend.entries()->count(), 1);   // not in the chat until sent

        // one taken back out to edit: its text, and its files back as attachments
        const QString file = dir.filePath("notes.txt");
        write(file, "x");
        backend.attachUrls({QUrl::fromLocalFile(file)});
        const QStringList attached = backend.attachments();
        QCOMPARE(attached.size(), 1);
        QVERIFY(backend.send("with a file"));
        QVERIFY(backend.attachments().isEmpty());
        QCOMPARE(backend.queued().size(), 3);
        QCOMPARE(backend.takeQueued(2), QString("with a file"));
        QCOMPARE(backend.attachments(), attached);
        QCOMPARE(backend.queued().size(), 2);

        // the reply comes in, then the queued ones go out in order
        write(gate, "go");
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 3, 10000);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.busy(), 5000);
        QCOMPARE(backend.queued().size(), 0);
        QCOMPARE(backend.entries()->count(), 6);
        const QString said = read(prompts);
        QVERIFY2(said.indexOf("a slow one") < said.indexOf("second"), qPrintable(said));
        QVERIFY(said.indexOf("second") < said.indexOf("third"));
        QVERIFY(!said.contains("with a file"));

        // in the background: the queued message still goes out, then the toast
        QFile::remove(gate);
        QSignalSpy elsewhere(&backend, &Backend::finishedElsewhere);
        QVERIFY(backend.send("slow again"));
        const QString first = backend.currentId();
        QVERIFY(backend.send("after the slow one"));
        backend.newChat();
        QCOMPARE(backend.queued().size(), 0);   // the new chat has its own (empty) queue
        write(gate, "go");
        QVERIFY(elsewhere.wait(10000));
        QCOMPARE(elsewhere.count(), 1);
        QVERIFY(read(prompts).contains("after the slow one"));
        backend.openConversation(first);
        QCOMPARE(backend.entries()->count(), 10);
    }

    // ---- More than one chat at a time ----

    // A chat that is answering keeps going while another is opened and written
    // to; when it finishes in the background it says so and is marked in the list.
    void chatsAnswerSideBySide()
    {
        QTemporaryDir dir;
        const QString gate = dir.filePath("go");
        // "slow" messages wait for a file; anything else answers at once
        const BackendPaths paths = fakePaths(dir, QString(
            "#!/bin/sh\nprompt=$(cat)\ncase \"$prompt\" in *slow*) while [ ! -e '%1' ]; do sleep 0.05; done;; esac\n"
            "cat '%2'\n").arg(gate, QString(FIXTURES "/say-hi.ndjson")));
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QSignalSpy elsewhere(&backend, &Backend::finishedElsewhere);
        auto row = [&](const QString &id) {
            for (const auto &c : backend.conversations())
                if (c.toMap().value("id").toString() == id)
                    return c.toMap();
            return QVariantMap();
        };

        QVERIFY(backend.send("a slow one"));
        const QString first = backend.currentId();
        QVERIFY(backend.busy());
        EntryModel *firstEntries = backend.entries();

        // a new chat while the first answers
        backend.newChat();
        QVERIFY(!backend.busy());
        QCOMPARE(backend.currentId(), QString());
        QCOMPARE(backend.entries()->count(), 0);
        QVERIFY(backend.entries() != firstEntries);
        QCOMPARE(backend.runningCount(), 1);
        QVERIFY(backend.isRunning(first));
        QVERIFY(backend.send("a quick one"));
        const QString second = backend.currentId();
        QVERIFY(second != first);
        QCOMPARE(backend.runningCount(), 2);
        QVERIFY(finished.wait(5000));
        QVERIFY(!backend.busy());
        QCOMPARE(backend.entries()->lastReply(), QString("Hi! What can I help you with today?"));
        QCOMPARE(backend.runningCount(), 1);
        QCOMPARE(elsewhere.count(), 0);
        QCOMPARE(row(first).value("running").toBool(), true);
        QCOMPARE(row(second).value("running").toBool(), false);

        // back to the first: still answering, its question there; and away again
        backend.openConversation(first);
        QVERIFY(backend.busy());
        QCOMPARE(backend.entries(), firstEntries);
        QCOMPARE(backend.entries()->count(), 1);
        // a message written now waits for the reply (taken back out here)
        QVERIFY(backend.send("after it answers"));
        QCOMPARE(backend.queued().size(), 1);
        QCOMPARE(backend.entries()->count(), 1);
        backend.removeQueued(0);
        QCOMPARE(backend.queued().size(), 0);
        backend.openConversation(second);
        QVERIFY(!backend.busy());
        QCOMPARE(backend.entries()->count(), 2);

        // it finishes in the background
        write(gate, "go");
        QVERIFY(elsewhere.wait(5000));
        QCOMPARE(elsewhere.first().at(0).toString(), first);
        QCOMPARE(elsewhere.first().at(1).toString(), QString("a slow one"));
        QCOMPARE(elsewhere.first().at(2).toBool(), true);
        QCOMPARE(backend.runningCount(), 0);
        QCOMPARE(backend.currentId(), second);
        QCOMPARE(row(first).value("unread").toBool(), true);
        QCOMPARE(row(first).value("running").toBool(), false);
        QCOMPARE(row(second).value("unread").toBool(), false);
        // opening it shows the answer and clears the mark
        backend.openConversation(first);
        QCOMPARE(backend.entries()->count(), 2);
        QCOMPARE(backend.entries()->lastReply(), QString("Hi! What can I help you with today?"));
        QCOMPARE(backend.current().sessionId, kHiSession);
        QCOMPARE(row(first).value("unread").toBool(), false);
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
    }

    void aChatInTheBackgroundCanBeStoppedOrDeleted()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\ncat > /dev/null\nexec sleep 30\n");
        ConversationStore store(paths.dataDirectory + "/conversations");
        Backend backend(paths);
        QSignalSpy elsewhere(&backend, &Backend::finishedElsewhere);
        QVERIFY(backend.send("first"));
        const QString first = backend.currentId();
        backend.newChat();
        QVERIFY(backend.send("second"));
        const QString second = backend.currentId();
        backend.newChat();
        QCOMPARE(backend.runningCount(), 2);

        backend.stopConversation(first);
        QVERIFY(elsewhere.wait(5000));
        QCOMPARE(elsewhere.first().at(0).toString(), first);
        QCOMPARE(elsewhere.first().at(2).toBool(), false);
        QCOMPARE(backend.runningCount(), 1);
        const QJsonArray saved = store.load(first).entries;
        QCOMPARE(saved.last().toObject().value("text").toString(), QString("Stopped."));

        // deleting one that is answering stops it, and nothing writes it back
        backend.deleteConversation(second);
        QCOMPARE(backend.runningCount(), 0);
        QVERIFY(store.load(second).id.isEmpty());
        QTest::qWait(300);
        QVERIFY(store.load(second).id.isEmpty());
        QCOMPARE(elsewhere.count(), 1);

        // the one on screen, deleted while it answers: a new chat takes its place
        QVERIFY(backend.send("third"));
        const QString third = backend.currentId();
        QVERIFY(backend.busy());
        backend.deleteConversation(third);
        QVERIFY(!backend.busy());
        QCOMPARE(backend.currentId(), QString());
        QVERIFY(store.load(third).id.isEmpty());
        QCOMPARE(backend.conversations().size(), 1);
    }

    // On a Mac the list's own menu stops a chat that is answering, without opening it.
    void macSidebarStopsAChatFromItsMenu()
    {
        MacKit mk;
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\ncat > /dev/null\nexec sleep 30\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        QFile mainFile(":/Main.qml");
        QVERIFY(mainFile.open(QIODevice::ReadOnly));
        QString main = QString::fromUtf8(mainFile.readAll());
        if (QLibraryInfo::version() < QVersionNumber(6, 5)) {   // as in macShellEscClosesPopupsFirst
            for (const auto &[from, to] : std::vector<std::pair<QString, QString>>{
                     {"    Material.roundedScale: theme.radius\n", ""},
                     {"    SettingsPanel { id: settings;", "    Popup { id: settings;"},
                     {"    ReaderPopup { id: reader;", "    Popup { function show(title, text) { open() } id: reader;"}}) {
                QVERIFY2(main.contains(from), qPrintable(from));
                main.replace(from, to);
            }
        }
        engine.loadData(main.toUtf8(), QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };

        // one chat answering in the background, a new one on screen
        QVERIFY(backend.send("a long job"));
        const QString answering = backend.currentId();
        backend.newChat();
        QVERIFY(backend.isRunning(answering));
        auto *sidebar = eval("macSidebarLoader.item").value<QQuickItem *>();
        QVERIFY(sidebar);

        // its row in the list shows it is answering; the row of a quiet chat would not
        const auto rowOf = [sidebar](const QString &title) {
            QQuickItem *found = nullptr;
            QList<QQuickItem *> todo{sidebar};
            while (!todo.isEmpty() && !found) {
                QQuickItem *item = todo.takeFirst();
                if (item->property("unread").isValid() && item->property("running").isValid()
                    && item->property("text").toString() == title)
                    found = item;
                todo += item->childItems();
            }
            return found;
        };
        QQuickItem *row = nullptr;
        QTRY_VERIFY((row = rowOf("a long job")));
        QCOMPARE(row->property("running").toBool(), true);

        const auto texts = [](QObject *menu) {
            QStringList found;
            for (const QVariant &item : menu->property("model").toList())
                if (!item.toMap().value("separator").toBool())
                    found << item.toMap().value("text").toString();
            return found;
        };
        QObject *menu = sidebar->findChild<QObject *>("chatMenu");
        QVERIFY(menu);
        QVERIFY(QMetaObject::invokeMethod(row, "contextMenu", Q_ARG(double, 10), Q_ARG(double, 10)));
        QTRY_VERIFY(menu->property("opened").toBool());
        QCOMPARE(texts(menu), (QStringList{"Open", "Stop Answering", "Delete…"}));

        // Stop Answering stops that chat; the one on screen is left alone
        QSignalSpy elsewhere(&backend, &Backend::finishedElsewhere);
        QVERIFY(QMetaObject::invokeMethod(menu, "activate", Q_ARG(QVariant, 1)));
        QVERIFY(elsewhere.wait(5000));
        QCOMPARE(elsewhere.first().at(0).toString(), answering);
        QVERIFY(!backend.isRunning(answering));
        QCOMPARE(backend.currentId(), QString());
        QTRY_VERIFY(!menu->property("visible").toBool());

        // once it has stopped the menu has no Stop, and its Delete still asks first
        QTRY_VERIFY((row = rowOf("a long job")) && !row->property("running").toBool());
        QVERIFY(QMetaObject::invokeMethod(row, "contextMenu", Q_ARG(double, 10), Q_ARG(double, 10)));
        QTRY_VERIFY(menu->property("opened").toBool());
        QCOMPARE(texts(menu), (QStringList{"Open", "Delete…"}));
        QVERIFY(QMetaObject::invokeMethod(menu, "activate", Q_ARG(QVariant, 2)));
        QObject *confirm = sidebar->findChild<QObject *>("confirmDelete");
        QVERIFY(confirm);
        QTRY_VERIFY(confirm->property("opened").toBool());
        QCOMPARE(backend.conversations().size(), 1);
        // (this test machine's older Qt says these two about Main.qml; the shell's other tests leave them out too)
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // New Chat is on every page of the Mac window: it always shows the new chat, from the
    // Agents page too, and while another chat is still answering.
    void macNewChatShowsTheChatFromAnyPage()
    {
        MacShell shell;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        QVERIFY(shell.chat("20260102-000000-aaaaaaaa", "Plan the launch", now - 2000));
        QVERIFY(shell.open());
        Backend &backend = *shell.backend;

        // on the Agents page, the sidebar's New Chat row, with the mouse
        shell.eval("win.showView('agents')");
        QCOMPARE(shell.view(), QString("agents"));
        QQuickItem *newChat = nullptr;
        QTRY_VERIFY((newChat = shell.row("New Chat")));
        shell.click(newChat);
        QCOMPARE(shell.view(), QString("chat"));
        QCOMPARE(backend.currentId(), QString());

        // with a saved chat open on another page: New Chat leaves it for a new one, on screen
        shell.eval("win.openChat('20260102-000000-aaaaaaaa')");
        QCOMPARE(backend.currentId(), QString("20260102-000000-aaaaaaaa"));
        shell.eval("win.showView('usage')");
        QTRY_VERIFY((newChat = shell.row("New Chat")));
        shell.click(newChat);
        QCOMPARE(shell.view(), QString("chat"));
        QCOMPARE(backend.currentId(), QString());

        // while a chat answers: ⌘N from the Agents page (the palette's New Chat is the same call)
        QVERIFY(backend.send("a long job"));
        const QString answering = backend.currentId();
        shell.eval("win.showView('agents')");
        shell.eval("win.startNewChat()");
        QCOMPARE(shell.view(), QString("chat"));
        QCOMPARE(backend.currentId(), QString());
        QVERIFY(backend.isRunning(answering));
        QVERIFY(!backend.busy());   // the chat on screen is free to type in

        // and an old chat opens from any page, while that one is still answering
        shell.eval("win.showView('agents')");
        QQuickItem *old = nullptr;
        QTRY_VERIFY((old = shell.row("Plan the launch")));
        shell.click(old);
        QCOMPARE(shell.view(), QString("chat"));
        QCOMPARE(backend.currentId(), QString("20260102-000000-aaaaaaaa"));
        QVERIFY(backend.isRunning(answering));
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    // The chat list changes one row at a time. Opening a chat, starting a new one, or another
    // chat stopping or answering leaves the other rows as they are: a row that is being clicked
    // is still there when the button comes up, so the click isn't lost.
    void macSidebarKeepsItsRowsWhileTheListChanges()
    {
        MacShell shell;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        QVERIFY(shell.chat("20260102-000000-aaaaaaaa", "Plan the launch", now - 3000));
        QVERIFY(shell.chat("20260102-000000-bbbbbbbb", "Invoices for March", now - 2000));
        QVERIFY(shell.chat("20260102-000000-cccccccc", "Reply to the landlord", now - 1000));
        QVERIFY(shell.open());
        Backend &backend = *shell.backend;
        QQuickItem *launch = nullptr, *invoices = nullptr, *landlord = nullptr;
        QTRY_VERIFY((launch = shell.row("Plan the launch")) && (invoices = shell.row("Invoices for March"))
                    && (landlord = shell.row("Reply to the landlord")));
        const QPointer<QQuickItem> keptLaunch(launch), keptInvoices(invoices), keptLandlord(landlord);

        // opening one chat, then another, then a new one: every row is the row it was
        shell.click(invoices);
        QCOMPARE(backend.currentId(), QString("20260102-000000-bbbbbbbb"));
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        QVERIFY(keptLaunch && keptInvoices && keptLandlord);
        shell.click(landlord);
        QCOMPARE(backend.currentId(), QString("20260102-000000-cccccccc"));
        shell.eval("win.startNewChat()");
        QTRY_VERIFY(shell.row("New Chat") != nullptr);
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        QVERIFY(keptLaunch && keptInvoices && keptLandlord);
        QCOMPARE(shell.row("Plan the launch"), launch);
        QCOMPARE(shell.row("Invoices for March"), invoices);
        QCOMPARE(shell.row("Reply to the landlord"), landlord);
        // each chat once, in the store's order, under the unsent one
        const QVariantList rows = shell.sidebar()->property("rows").toList();
        QStringList titles;
        for (const QVariant &row : rows)
            titles << row.toMap().value("kind").toString() + ":" + row.toMap().value("title").toString();
        QCOMPARE(titles, (QStringList{"draft:", "chat:Reply to the landlord", "chat:Invoices for March", "chat:Plan the launch"}));

        // a chat answering in the background gets its spinner, and loses it when it stops:
        // the rows of the other chats are still the rows they were
        QVERIFY(backend.send("a long job"));
        const QString answering = backend.currentId();
        backend.newChat();
        QQuickItem *job = nullptr;
        QTRY_VERIFY((job = shell.row("a long job")) && job->property("running").toBool());
        QSignalSpy elsewhere(&backend, &Backend::finishedElsewhere);
        backend.stopConversation(answering);
        QVERIFY(elsewhere.count() > 0 || elsewhere.wait(5000));
        QTRY_VERIFY(!job->property("running").toBool());
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        QVERIFY(keptLaunch && keptInvoices && keptLandlord);
        QCOMPARE(shell.row("a long job"), job);

        // the button goes down on a chat's row, the list changes (a chat further down is
        // deleted), the button comes up: the chat opens
        QTRY_COMPARE(shell.row("Reply to the landlord"), landlord);
        const QPoint at = shell.middleOf(landlord);
        QTest::mousePress(shell.window, Qt::LeftButton, Qt::NoModifier, at);
        backend.deleteConversation("20260102-000000-aaaaaaaa");
        QTRY_VERIFY(shell.row("Plan the launch") == nullptr);
        QTest::mouseRelease(shell.window, Qt::LeftButton, Qt::NoModifier, at);
        QCOMPARE(backend.currentId(), QString("20260102-000000-cccccccc"));
        QCOMPARE(shell.view(), QString("chat"));
        QVERIFY(keptInvoices && keptLandlord);

        // the chats that are left, each once
        QCOMPARE(shell.row("Invoices for March"), invoices);
        QCOMPARE(shell.sidebar()->property("rows").toList().size(), 3);   // the stopped job, the landlord, the invoices
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    // The app icon (icon/make-icon.js makes it): the .icns holds every size a Mac asks for, each a
    // PNG of that size, and the Linux icon is the same drawing.
    void appIconHasEverySize()
    {
        const QString app = QString(FIXTURES) + "/../..";
        QFile file(app + "/macos/jarvis-chat.icns");
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QByteArray icns = file.readAll();
        auto number = [&](qsizetype at) { return qFromBigEndian<quint32>(icns.constData() + at); };
        QCOMPARE(icns.left(4), QByteArray("icns"));
        QCOMPARE(qsizetype(number(4)), icns.size());
        QMap<QString, int> found;
        for (qsizetype at = 8; at + 8 <= icns.size();) {
            const qsizetype length = number(at + 4);
            QVERIFY(length > 8 && at + length <= icns.size());
            QImage picture;
            QVERIFY(picture.loadFromData(icns.mid(at + 8, length - 8), "PNG"));
            QCOMPARE(picture.width(), picture.height());
            QVERIFY(picture.hasAlphaChannel());
            // room around the icon, and something drawn in the middle of it
            QCOMPARE(qAlpha(picture.pixel(0, 0)), 0);
            QCOMPARE(qAlpha(picture.pixel(picture.width() / 2, picture.height() / 2)), 255);
            found.insert(QString::fromLatin1(icns.mid(at, 4)), picture.width());
            at += length;
        }
        const QMap<QString, int> wanted{{"icp4", 16}, {"icp5", 32}, {"icp6", 64}, {"ic07", 128}, {"ic08", 256}, {"ic09", 512},
                                        {"ic10", 1024}, {"ic11", 32}, {"ic12", 64}, {"ic13", 256}, {"ic14", 512}};
        QCOMPARE(found, wanted);
        // the core of the big one is the lit green of the drawing
        QImage big;
        const qsizetype last = icns.indexOf("ic10");
        QVERIFY(last > 0 && big.loadFromData(icns.mid(last + 8, number(last + 4) - 8), "PNG"));
        const QColor core = big.pixelColor(512, 512);
        QVERIFY2(core.green() > 200 && core.green() > core.red() + 40 && core.green() > core.blue() + 40, qPrintable(core.name()));

        const QString scalable = QString::fromUtf8(readFile(app + "/pkgbuild/jarvis-chat.svg"));
        QVERIFY(scalable.startsWith("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 100\""));
        QVERIFY(scalable.contains("id=\"jm-core\"") && scalable.contains("#22D98F"));
        QCOMPARE(QString::fromUtf8(readFile(app + "/icon/jarvis-chat.svg")).section("role=", 1), scalable.section("role=", 1));
        // the Mac build takes the .icns, the Linux package the .svg
        QVERIFY(QString::fromUtf8(readFile(app + "/jarvis-chat.pro")).contains("ICON = $$PWD/macos/jarvis-chat.icns"));
        QVERIFY(QString::fromUtf8(readFile(app + "/pkgbuild/PKGBUILD")).contains("jarvis-chat.svg"));
    }

    // A chat with an agent isn't among your own chats: it is under the Agents row, behind a
    // chevron that is closed until you click it or open one of those chats.
    void macSidebarKeepsAgentChatsUnderAgents()
    {
        MacShell shell;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        auto agentChat = [&](const QString &id, const QString &title, qint64 updated) {
            ConversationStore store(shell.chatsFolder());
            Conversation c{id, title, "", shell.dir.path(), updated, updated, {}};
            c.agentKey = "agents:" + id + ":talk";
            c.agentName = title;
            return store.save(c);
        };
        QVERIFY(shell.chat("20260102-000000-aaaaaaaa", "Plan the launch", now - 3000));
        QVERIFY(agentChat("20260102-000000-bbbbbbbb", "Outbound & meetings agent", now - 2000));
        QVERIFY(agentChat("20260102-000000-cccccccc", "End-of-day wrap agent", now - 1000));
        QVERIFY(shell.open());
        Backend &backend = *shell.backend;
        QQuickItem *sidebar = shell.sidebar();
        QQuickItem *agents = nullptr, *launch = nullptr;
        QTRY_VERIFY((agents = shell.row("Agents")) && (launch = shell.row("Plan the launch")));
        auto titles = [&] {
            QStringList out;
            for (const QVariant &row : sidebar->property("rows").toList())
                out << row.toMap().value("kind").toString() + ":" + row.toMap().value("title").toString();
            return out;
        };
        auto chevron = [&] {   // the far end of the Agents row
            const QPoint at = agents->mapToScene(QPointF(agents->width() - 16, agents->height() / 2)).toPoint();
            QTest::mouseClick(shell.window, Qt::LeftButton, Qt::NoModifier, at);
        };

        // closed to begin with: your own chat is in Chats, the agents' are nowhere yet
        QVERIFY(agents->property("expandable").toBool());
        QVERIFY(!agents->property("expanded").toBool());
        QCOMPARE(titles(), (QStringList{"draft:", "chat:Plan the launch"}));
        QVERIFY(!shell.row("Outbound & meetings agent"));
        QVERIFY(!shell.row("End-of-day wrap agent"));
        QVERIFY(!agents->property("running").toBool() && !agents->property("unread").toBool());

        // the chevron opens them, under Agents and above the next view, their titles under the word
        // "Agents"; it doesn't open the Agents page
        chevron();
        QQuickItem *outbound = nullptr, *wrap = nullptr;
        QTRY_VERIFY((outbound = shell.row("Outbound & meetings agent")) && (wrap = shell.row("End-of-day wrap agent")));
        QVERIFY(agents->property("expanded").toBool());
        QCOMPARE(shell.view(), QString("chat"));
        QCOMPARE(titles(), (QStringList{"draft:", "chat:Plan the launch"}));
        auto top = [&](QQuickItem *item) { return item->mapToItem(sidebar, QPointF(0, 0)).y(); };
        QVERIFY(top(wrap) > top(agents) && top(outbound) > top(wrap) && top(launch) > top(outbound));   // newest first
        QQuickItem *next = shell.row("Usage");
        QVERIFY(next && top(next) > top(outbound));
        QCOMPARE(outbound->property("indent").toInt(), 24);
        QCOMPARE(outbound->property("icon").toString(), QString());

        // one of them opens like any chat, and its row is the selected one; the rows stay the rows they were
        const QPointer<QQuickItem> keptOutbound(outbound), keptWrap(wrap);
        shell.click(outbound);
        shot(shell.window, "sidebar-agent-chats");
        QCOMPARE(backend.currentId(), QString("20260102-000000-bbbbbbbb"));
        QCOMPARE(shell.view(), QString("chat"));
        QTRY_VERIFY(outbound->property("selected").toBool());
        QVERIFY(!launch->property("selected").toBool());

        // answering, with the rows folded away again: the Agents row says so; open, its own row does
        QVERIFY(backend.send("what did you do today?"));
        QTRY_VERIFY(outbound->property("running").toBool());
        QVERIFY(!agents->property("running").toBool());
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        QVERIFY(keptOutbound && keptWrap);
        QCOMPARE(shell.row("End-of-day wrap agent"), wrap);
        chevron();
        QTRY_VERIFY(!shell.row("Outbound & meetings agent"));
        QVERIFY(!agents->property("expanded").toBool());
        QTRY_VERIFY(agents->property("running").toBool());
        QCOMPARE(backend.currentId(), QString("20260102-000000-bbbbbbbb"));   // still the chat on screen
        QSignalSpy stopped(&backend, &Backend::busyChanged);
        backend.stop();
        QTRY_VERIFY(!agents->property("running").toBool());

        // the row itself still opens the Agents page
        shell.click(shell.row("Agents"));
        QCOMPARE(shell.view(), QString("agents"));
        QVERIFY(!agents->property("expanded").toBool());

        // opening a chat with an agent from anywhere shows where it is
        shell.eval("win.openChat('20260102-000000-cccccccc')");
        QTRY_VERIFY(agents->property("expanded").toBool());
        QTRY_VERIFY((wrap = shell.row("End-of-day wrap agent")) && wrap->property("selected").toBool());

        // searching looks through every chat: an agent's is in the one list, with the Agents symbol
        QVERIFY(QMetaObject::invokeMethod(sidebar, "showFilter"));
        backend.setSearchQuery("agent");
        // (the one that was just asked something is the newest)
        QTRY_COMPARE(titles(), (QStringList{"chat:Outbound & meetings agent", "chat:End-of-day wrap agent"}));
        QTRY_VERIFY((wrap = shell.row("End-of-day wrap agent")) && wrap->property("icon").toString() == "agents");
        QVERIFY(!agents->property("expandable").toBool());
        QVERIFY(QMetaObject::invokeMethod(sidebar, "hideFilter"));
        QTRY_COMPARE(titles(), (QStringList{"chat:Plan the launch"}));
        QTRY_VERIFY(agents->property("expandable").toBool());

        // more than a few: the newest six, and a row for the rest
        for (int i = 0; i < 6; ++i)
            QVERIFY(agentChat(QString("20260103-00000%1-dddddddd").arg(i), QString("Agent number %1").arg(i), now + 1000 + i));
        backend.setSearchQuery("x");   // the list is read again
        backend.setSearchQuery("");
        QQuickItem *more = nullptr;
        QTRY_VERIFY((more = sidebar->findChild<QQuickItem *>("agentChatsMore")) && more->isVisible());
        QCOMPARE(more->property("text").toString(), QString("Show All (8)"));
        QTRY_VERIFY(shell.row("Agent number 5") && shell.row("Agent number 0"));
        QTRY_VERIFY(!shell.row("End-of-day wrap agent"));   // the oldest two are behind Show All
        QVERIFY(!shell.row("Outbound & meetings agent"));
        shell.click(more);
        QTRY_VERIFY(shell.row("End-of-day wrap agent") && shell.row("Outbound & meetings agent"));
        QCOMPARE(more->property("text").toString(), QString("Show Fewer"));

        // with no agent chat left there is nothing to open: no chevron
        for (const QVariant &c : backend.conversations())
            if (c.toMap().value("agent").toBool())
                backend.deleteConversation(c.toMap().value("id").toString());
        QTRY_VERIFY(!agents->property("expandable").toBool());
        QVERIFY(!more->isVisible());
        QVERIFY(shell.row("Plan the launch"));
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    // The Mac window's palette takes the theme's colours (the Basic controls draw with it) and
    // follows a change of theme. Each colour is set once: bound to `win.palette` itself they
    // set one another off ("Binding loop detected"), walking every item in the window each
    // round, which took seconds at start-up with a few hundred chats in the sidebar.
    void macWindowPaletteFollowsTheTheme()
    {
        MacShell shell;
        QDir(shell.dir.path()).mkpath("theme");
        write(shell.dir.path() + "/theme/colors.toml", "accent = \"#112233\"\nbackground = \"#fafafa\"\nforeground = '#222222'\n");
        QVERIFY(shell.open());
        const QString follows = "Qt.colorEqual(win.palette.window, theme.background) && Qt.colorEqual(win.palette.windowText, theme.text)"
                                " && Qt.colorEqual(win.palette.base, theme.surface) && Qt.colorEqual(win.palette.text, theme.text)"
                                " && Qt.colorEqual(win.palette.highlight, theme.accent) && Qt.colorEqual(win.palette.highlightedText, theme.onAccent)"
                                " && Qt.colorEqual(win.palette.buttonText, theme.text) && Qt.colorEqual(win.palette.placeholderText, theme.text3)";
        QTRY_VERIFY(shell.eval(follows).toBool());
        // (the theme derives its colours from Omarchy's: a light canvas from #fafafa)
        QVERIFY(!shell.theme->dark());
        const QString lightWindow = shell.theme->background();

        // another theme: the palette follows
        write(shell.dir.path() + "/theme/colors.toml", "accent = \"#445566\"\nbackground = \"#101010\"\nforeground = '#eeeeee'\n");
        QTRY_VERIFY_WITH_TIMEOUT(shell.theme->dark(), 10000);
        QVERIFY(shell.theme->background() != lightWindow);
        QTRY_VERIFY(shell.eval(follows).toBool());

        QVERIFY2(!shell.problems.join("\n").contains("Binding loop"), qPrintable(shell.problems.join("\n")));
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    // Switching chats must not freeze the window, however many chats there are. QML reads a
    // list property afresh at every list[i]; the sidebar reads several things per row. The
    // backend therefore keeps the list until it changes: opening a chat or starting a new one
    // builds nothing, and a change builds it once, not once per row read.
    // The command palette's chat search is its own: a chat is found by what was said in it,
    // no chat the words aren't in is shown as a match, and the sidebar keeps its own filter
    // and its list (the search used to borrow the sidebar's filter, and what it got back
    // was the sidebar's list again: every chat, three of them marked as mentioning the words).
    void macPaletteFindsChatsByWhatWasSaid()
    {
        MacShell shell;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        QVERIFY(shell.chat("20260102-000000-00000001", "Plan the launch", now - 1000,
                           QJsonArray{QJsonObject{{"kind", "user"}, {"text", "when do the quarterly numbers come out"}}}));
        QVERIFY(shell.chat("20260102-000000-00000002", "Invoices for March", now - 2000));
        QVERIFY(shell.chat("20260102-000000-00000003", "Standup notes", now - 3000));
        QVERIFY(shell.chat("20260102-000000-00000004", "Holiday rota", now - 4000));
        QVERIFY(shell.open());
        Backend &backend = *shell.backend;
        QTRY_VERIFY(shell.row("Standup notes") != nullptr);
        backend.setSearchQuery("standup");
        QTRY_VERIFY(shell.row("Plan the launch") == nullptr);
        QVERIFY(shell.row("Standup notes") != nullptr);
        QCoreApplication::processEvents();
        const int builds = backend.listBuilds();

        shell.eval("win.openPalette()");
        QObject *palette = shell.window->findChild<QObject *>("palette");
        QVERIFY(palette);
        QTRY_VERIFY(palette->property("opened").toBool());
        // the rows under "Chats": "title" or "title (subtitle)"
        auto chats = [&]() {
            QStringList out;
            bool inChats = false;
            for (const QVariant &r : palette->property("rows").toList()) {
                const QVariantMap row = r.toMap();
                if (row.contains("header")) {
                    inChats = row.value("header").toString() == "Chats";
                    continue;
                }
                if (inChats)
                    out << row.value("title").toString()
                               + (row.value("subtitle").toString().isEmpty() ? QString() : " (" + row.value("subtitle").toString() + ")");
            }
            return out;
        };
        auto search = [&](const QString &text) { QMetaObject::invokeMethod(palette, "search", Q_ARG(QVariant, text)); };
        // nothing typed: the newest chats, whatever the sidebar is filtered by
        QTRY_COMPARE(chats(), QStringList({"Plan the launch", "Invoices for March", "Standup notes", "Holiday rota"}));
        search("quarterly");
        QTRY_COMPARE(chats(), QStringList({"Plan the launch (Mentioned in the chat)"}));
        search("invoices");
        QTRY_COMPARE(chats(), QStringList({"Invoices for March"}));
        search("zebra crossing");
        QTRY_COMPARE(chats(), QStringList());

        // the sidebar: its words, its rows, and its list not built again for any of that
        QCOMPARE(backend.searchQuery(), QString("standup"));
        QCoreApplication::processEvents();
        QCOMPARE(backend.listBuilds(), builds);
        QVERIFY(shell.row("Standup notes") != nullptr);
        QVERIFY(shell.row("Plan the launch") == nullptr);
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    void switchingChatsDoesNotRebuildTheChatList()
    {
        MacShell shell;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        for (int i = 0; i < 40; ++i)
            QVERIFY(shell.chat(QString("20260102-000000-%1").arg(i, 8, 16, QLatin1Char('0')), QString("Chat %1").arg(i), now - 1000 * (i + 1)));
        QVERIFY(shell.open());
        Backend &backend = *shell.backend;
        QTRY_VERIFY(shell.row("Chat 0") != nullptr);
        QCOMPARE(backend.conversations().size(), 40);
        QCOMPARE(shell.sidebar()->property("rows").toList().size(), 41);   // and the unsent one, at the top

        // opening chats, and a new one: the list is as it was
        int builds = backend.listBuilds();
        for (const int i : {3, 17, 39, 3}) {
            shell.eval(QString("win.openChat('20260102-000000-%1')").arg(i, 8, 16, QLatin1Char('0')));
            QCOMPARE(backend.currentId(), QString("20260102-000000-%1").arg(i, 8, 16, QLatin1Char('0')));
        }
        shell.eval("win.startNewChat()");
        QCoreApplication::processEvents();
        QCOMPARE(backend.listBuilds(), builds);

        // QML reading every row of it, twice over
        QCOMPARE(shell.eval("(function () { const list = backend.conversations; let n = 0;"
                            " for (let pass = 0; pass < 2; ++pass) for (let i = 0; i < list.length; ++i)"
                            " if (list[i].id.length > 0 && list[i].title.length > 0 && !list[i].running) ++n; return n })()").toInt(), 80);
        QCOMPARE(backend.listBuilds(), builds);

        // a change is seen, and costs one build each time the list changes, not one per row:
        // sending makes the chat (saved, then answering); deleting one takes it away
        QVERIFY(backend.send("a new question"));
        QTRY_VERIFY(shell.row("a new question") != nullptr);
        QCoreApplication::processEvents();
        QCOMPARE(backend.conversations().size(), 41);
        QVERIFY2(backend.listBuilds() - builds <= 3, qPrintable(QString::number(backend.listBuilds() - builds)));
        builds = backend.listBuilds();
        QVERIFY(shell.row("Chat 5") != nullptr);
        backend.deleteConversation("20260102-000000-00000005");
        QTRY_VERIFY(shell.row("Chat 5") == nullptr);
        QCOMPARE(backend.conversations().size(), 40);
        QCOMPARE(backend.listBuilds() - builds, 1);

        // a chat another program put in the folder shows up the next time the list is asked for
        builds = backend.listBuilds();
        QTest::qWait(20);   // (the folder's time of change moves on)
        QVERIFY(shell.chat("20260102-000000-eeeeeeee", "From elsewhere", now + 5000));
        QCOMPARE(backend.conversations().size(), 41);
        QCOMPARE(backend.listBuilds() - builds, 1);
        QVERIFY2(shell.said().isEmpty(), qPrintable(shell.said()));
    }

    // A reply comes in hundreds of small pieces. Each is in the entry at once (nothing is
    // lost, and a save or a copy has all of it), but the views hear of them a few at a
    // time: one that heard of every piece laid the whole reply out again each time, and on
    // a long reply the window fell behind and stopped responding.
    void streamedTextIsToldAFewPiecesAtATime()
    {
        EntryModel entries;
        entries.append({{"kind", "user"}, {"text", "hello"}});
        entries.appendText("One", false);   // the reply's row begins
        QCOMPARE(entries.count(), 2);
        QSignalSpy told(&entries, &QAbstractItemModel::dataChanged);
        QString all = "One";
        for (int i = 0; i < 400; ++i) {
            const QString piece = QString(" w%1").arg(i);
            entries.appendText(piece, false);
            all += piece;
        }
        QCOMPARE(entries.at(1).value("text").toString(), all);   // there already
        QCOMPARE(entries.data(entries.index(1), EntryModel::TextRole).toString(), all);
        QCOMPARE(told.size(), 0);                                // and not 400 tellings
        QTRY_COMPARE(told.size(), 1);                            // one, a moment later, for all of it
        QCOMPARE(told.first().at(0).toModelIndex().row(), 1);
        QVERIFY(told.first().at(2).value<QList<int>>().contains(EntryModel::TextRole));
        QTest::qWait(EntryModel::kTextNoticeMs * 3);
        QCOMPARE(told.size(), 1);                                // nothing new: nothing told

        // what comes next is never told ahead of the text before it: a step added, or a row
        // changed, tells the waiting text first
        entries.appendText(" more", false);
        QCOMPARE(told.size(), 1);
        QSignalSpy added(&entries, &QAbstractItemModel::rowsInserted);
        int toldBeforeTheStep = -1;
        const auto watching = QObject::connect(&entries, &QAbstractItemModel::rowsAboutToBeInserted, &entries,
                                               [&] { toldBeforeTheStep = told.size(); });
        entries.append({{"kind", "tool"}, {"label", "Reading a file"}, {"running", true}});
        QObject::disconnect(watching);
        QCOMPARE(added.size(), 1);
        QCOMPARE(toldBeforeTheStep, 2);
        QCOMPARE(told.size(), 2);
        QCOMPARE(entries.at(1).value("text").toString(), all + " more");

        // a chat shown in its place (reset) drops the telling that was waiting for the old one
        entries.appendText("A second reply", false);
        entries.appendText(", going on", false);
        const int before = told.size();
        entries.reset(QJsonArray{QJsonObject{{"kind", "user"}, {"text", "another chat"}}});
        QTest::qWait(EntryModel::kTextNoticeMs * 3);
        QCOMPARE(told.size(), before);
        QCOMPARE(entries.count(), 1);
    }

    // A reply being written keeps the paragraphs it has: only the last one changes, or a new
    // one comes. (Every word used to build every paragraph, list item and coloured code
    // block of the reply again, so a long reply cost more with each word.)
    void macReplyKeepsItsPiecesWhileItGrows()
    {
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        QQmlComponent component(&engine);
        component.setData("import QtQuick\nimport \"qrc:/chat\"\nMacReply { width: 600 }\n", QUrl("qrc:/ReplyGrowsTest.qml"));
        QScopedPointer<QObject> object(component.create());
        QVERIFY2(object, qPrintable(component.errorString()));
        QQuickItem *reply = qobject_cast<QQuickItem *>(object.data());
        QVERIFY(reply);
        // the pieces on screen, top to bottom (the reply's own children that have a piece's fields)
        auto pieces = [&]() {
            QList<QQuickItem *> out;
            for (QQuickItem *child : reply->childItems())
                if (child->property("modelData").isValid())
                    out << child;
            return out;
        };
        auto shows = [&](QQuickItem *piece, const QString &words) {
            QList<QQuickItem *> todo{piece};
            while (!todo.isEmpty()) {
                QQuickItem *item = todo.takeFirst();
                if (item->property("text").toString().contains(words) || item->property("code").toString().contains(words))
                    return true;
                todo += item->childItems();
            }
            return false;
        };
        const QString first = "The first paragraph, which is done.", list = "\n\n- one thing\n- another thing";
        reply->setProperty("markdown", first + list);
        QTRY_COMPARE(pieces().size(), 3);
        const QList<QPointer<QQuickItem>> kept{pieces().at(0), pieces().at(1), pieces().at(2)};
        QVERIFY(shows(kept.at(0), "first paragraph"));
        QVERIFY(shows(kept.at(2), "another thing"));
        const qreal firstHeight = kept.at(0)->height();
        QVERIFY(firstHeight > 0);

        // the last item grows a word at a time; then a paragraph and a code block follow
        QString text = first + list;
        for (const QString &more : {QString(" that"), QString(" grows"), QString(" as it is written"),
                                    QString("\n\nThen a closing"), QString(" paragraph."),
                                    QString("\n\n```js\nconst a = 1\n"), QString("const b = 2\n```\n")}) {
            text += more;
            reply->setProperty("markdown", text);
            QCoreApplication::processEvents();
            for (const QPointer<QQuickItem> &piece : kept)
                QVERIFY2(!piece.isNull(), qPrintable("rebuilt after: " + more));
        }
        const QList<QQuickItem *> now = pieces();
        QCOMPARE(now.size(), 5);
        for (int i = 0; i < 3; ++i)
            QCOMPARE(now.at(i), kept.at(i).data());
        QVERIFY(shows(now.at(2), "another thing that grows as it is written"));
        QVERIFY(shows(now.at(3), "Then a closing paragraph."));
        QVERIFY(shows(now.at(4), "const a = 1\nconst b = 2"));
        QCOMPARE(kept.at(0)->height(), firstHeight);

        // a reply swapped for a shorter one (the row reused for another message) loses the rest
        reply->setProperty("markdown", "Just this.");
        QTRY_COMPARE(pieces().size(), 1);
        QVERIFY(shows(pieces().first(), "Just this."));
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // The kit is asked how things stand every few seconds, and the agents every half
    // minute. The same answer is not news: telling it had the sidebar's counts, the command
    // palette's rows and the whole Agents map worked out and drawn again each time.
    void kitTellsOnlyWhatChanged()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        const QString status = dir.filePath("status.json"), list = dir.filePath("list.json"),
                      suggestions = dir.filePath("suggestions.json"), log = dir.filePath("asked.log");
        write(status, "{\"voice\": true, \"agents\": 2}\n");
        write(list, agentsListNow("agents/list-many.json"));
        write(suggestions, "{\"items\": [], \"settings\": {\"review\": \"weekly\"}}\n");
        script(paths.bin + "/jarvis-ctl", QString("#!/bin/sh\necho \"ctl $1\" >> '%2'\n[ \"$1\" = status ] && cat '%1'\nexit 0\n").arg(status, log));
        script(paths.bin + "/jarvis-agents", QString("#!/bin/sh\necho \"agents $1\" >> '%3'\ncase \"$1\" in\nlist) cat '%1';;\n"
                                                     "suggestions) cat '%2';;\n*) echo ok;;\nesac\n").arg(list, suggestions, log));
        Kit kit(paths);
        QVERIFY(kit.available());
        QVERIFY(kit.hasAgentsView());
        auto asked = [&](const char *what) { return readFile(log).count(what); };

        QSignalSpy statusTold(&kit, &Kit::statusChanged);
        kit.refresh();
        QTRY_COMPARE(kit.status().value("agents").toInt(), 2);
        QCOMPARE(statusTold.size(), 1);
        for (int round = 2; round <= 3; ++round) {   // asked again, same answer
            kit.refresh();
            QTRY_COMPARE(asked("ctl status"), round);
            QTest::qWait(300);
            QCOMPARE(statusTold.size(), 1);
        }
        write(status, "{\"voice\": true, \"agents\": 3}\n");
        kit.refresh();
        QTRY_COMPARE(kit.status().value("agents").toInt(), 3);
        QCOMPARE(statusTold.size(), 2);
        // a switch shows at once, and an answer that says otherwise puts it back
        kit.setSwitch("voice", false);
        QCOMPARE(statusTold.size(), 3);
        QCOMPARE(kit.status().value("voice").toBool(), false);
        QTRY_COMPARE(kit.status().value("voice").toBool(), true);
        QVERIFY(statusTold.size() >= 4);

        kit.loadAgentsView();
        QTRY_VERIFY(kit.agentsViewLoaded());
        QTRY_COMPARE(asked("agents suggestions"), 1);
        QTest::qWait(300);
        const int agents = kit.agentsView().value("agents").toList().size();
        QVERIFY(agents > 10);
        QSignalSpy agentsTold(&kit, &Kit::agentsViewChanged);
        for (int round = 2; round <= 3; ++round) {
            kit.loadAgentsView();
            QTRY_COMPARE(asked("agents list"), round);
            QTRY_COMPARE(asked("agents suggestions"), round);
            QTest::qWait(300);
            QCOMPARE(agentsTold.size(), 0);
        }
        // one agent starts running: told once for the list
        QJsonObject all = QJsonDocument::fromJson(readFile(list)).object();
        QJsonArray changed = all.value("agents").toArray();
        QJsonObject first = changed.at(0).toObject();
        first["running"] = !first.value("running").toBool();
        changed[0] = first;
        all["agents"] = changed;
        write(list, QJsonDocument(all).toJson());
        kit.loadAgentsView();
        QTRY_COMPARE(agentsTold.size(), 1);
        QCOMPARE(kit.agentsView().value("agents").toList().size(), agents);
        // and a list that can't be read is told (once), then one that can be again
        write(list, "not a list\n");
        kit.loadAgentsView();
        QTRY_VERIFY(!kit.agentsViewError().isEmpty());
        QCOMPARE(agentsTold.size(), 2);
        kit.loadAgentsView();
        QTRY_COMPARE(asked("agents list"), 6);
        QTest::qWait(300);
        QCOMPARE(agentsTold.size(), 2);
        write(list, QJsonDocument(all).toJson());
        kit.loadAgentsView();
        QTRY_VERIFY(kit.agentsViewError().isEmpty());
        QCOMPARE(agentsTold.size(), 3);
    }

    // Finding a chat by what was said in it doesn't open every chat's file for every
    // letter typed: the words are kept from the one read, and a chat that changes is
    // read again.
    void chatSearchReadsNoFileTwice()
    {
        QTemporaryDir dir;
        const QString folder = dir.filePath("conversations");
        ConversationStore store(folder);
        auto said = [](const QString &text) { return QJsonArray{QJsonObject{{"kind", "user"}, {"text", text}}}; };
        QVERIFY(store.save({"20260101-000000-aaaaaaaa", "Trip", "", dir.path(), 1, 10, said("the Lisbon flights are booked")}));
        QVERIFY(store.save({"20260101-000000-bbbbbbbb", "Budget", "", dir.path(), 1, 20, said("numbers for the quarter")}));
        ConversationStore reader(folder);   // as the app after a restart: nothing kept yet
        QCOMPARE(reader.search("lisbon").size(), 1);
        QCOMPARE(reader.search("LISBON").first().title, QString("Trip"));
        QCOMPARE(reader.search("budget").size(), 1);       // by title too
        QCOMPARE(reader.search("nothing here").size(), 0);
        QVERIFY(reader.search("lisbon").first().entries.isEmpty());   // rows for a list: no entries

        // the files made unreadable (no words in them any more): what was read is still what
        // is searched, since nothing says they changed (same size, same time)
        for (const QString &name : {QString("20260101-000000-aaaaaaaa.json"), QString("20260101-000000-bbbbbbbb.json")}) {
            const QString path = folder + "/" + name;
            const QFileInfo info(path);
            const QDateTime modified = info.lastModified();
            const qint64 size = info.size();
            QFile file(path);
            QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
            QCOMPARE(file.write(QByteArray(int(size), ' ')), size);
            file.close();
            QVERIFY(file.open(QIODevice::ReadWrite));
            QVERIFY(file.setFileTime(modified, QFileDevice::FileModificationTime));
            file.close();
        }
        QCOMPARE(reader.search("lisbon").size(), 1);
        QCOMPARE(reader.search("quarter").size(), 1);
        QCOMPARE(reader.summaries().size(), 2);

        // a chat saved with other words is found by them at once, and no longer by the old ones
        QVERIFY(reader.save({"20260101-000000-aaaaaaaa", "Trip", "", dir.path(), 1, 30, said("Porto instead, by train")}));
        QCOMPARE(reader.search("lisbon").size(), 0);
        QCOMPARE(reader.search("porto").size(), 1);
        QCOMPARE(reader.summaries().first().title, QString("Trip"));
        // one changed by something else (another window, the kit) is read again
        QVERIFY(store.save({"20260101-000000-bbbbbbbb", "Budget, second draft", "", dir.path(), 1, 40, said("totals for the whole year")}));
        QCOMPARE(reader.search("whole year").size(), 1);
        QCOMPARE(reader.search("second draft").size(), 1);
        QCOMPARE(reader.search("quarter").size(), 0);
        QVERIFY(store.remove("20260101-000000-aaaaaaaa"));
        QCOMPARE(reader.search("porto").size(), 0);
    }

    // The sidebar's list doesn't read every chat file again each time it is asked.
    void theChatListReadsEachFileOnce()
    {
        QTemporaryDir dir;
        ConversationStore store(dir.filePath("conversations"));
        const QJsonArray entries{QJsonObject{{"kind", "user"}, {"text", "hello"}}};
        QVERIFY(store.save({"20260101-000000-aaaaaaaa", "Older", "", dir.path(), 1, 10, entries}));
        QVERIFY(store.save({"20260101-000000-bbbbbbbb", "Newer", "", dir.path(), 1, 20, entries}));
        QList<Conversation> list = store.summaries();
        QCOMPARE(list.size(), 2);
        QCOMPARE(list.first().title, QString("Newer"));
        QVERIFY(list.first().entries.isEmpty());   // titles only
        // a file that changed is read again; one that went is dropped
        Conversation older = store.load("20260101-000000-aaaaaaaa");
        older.title = "Renamed and longer than it was";
        older.updated = 30;
        QVERIFY(store.save(older));
        QVERIFY(store.remove("20260101-000000-bbbbbbbb"));
        list = store.summaries();
        QCOMPARE(list.size(), 1);
        QCOMPARE(list.first().title, QString("Renamed and longer than it was"));
        QCOMPARE(store.load("20260101-000000-aaaaaaaa").entries.size(), 1);
    }

    // ---- The steps of a turn, folded (the Mac chat's list) ----

    void foldedEntriesLeaveClosedRunsOut()
    {
        EntryModel entries;
        FoldedEntries folded(&entries);
        auto tool = [](const QString &label) { return QJsonObject{{"kind", "tool"}, {"label", label}}; };
        // user, 3 steps, text, 1 step, text
        entries.reset({QJsonObject{{"kind", "user"}, {"text", "q"}}, tool("a"), tool("b"), tool("c"),
                       QJsonObject{{"kind", "text"}, {"text", "one"}}, tool("d"),
                       QJsonObject{{"kind", "text"}, {"text", "two"}}});
        const QHash<int, QByteArray> names = folded.roleNames();
        auto value = [&](int row, const char *role) { return folded.data(folded.index(row, 0), names.key(role)); };
        // the run of three is one row; a single step is never folded
        QCOMPARE(folded.count(), 5);
        QCOMPARE(value(1, "sourceRow").toInt(), 1);
        QCOMPARE(value(1, "runLength").toInt(), 3);
        QCOMPARE(value(1, "runHeader").toBool(), true);
        QCOMPARE(value(1, "runFolds").toBool(), true);
        QCOMPARE(value(1, "runOpen").toBool(), false);
        QCOMPARE(value(1, "label").toString(), QString("a"));
        QCOMPARE(value(2, "kind").toString(), QString("text"));
        QCOMPARE(value(2, "sourceRow").toInt(), 4);
        QCOMPARE(value(2, "prevKind").toString(), QString("tool"));
        QCOMPARE(value(3, "runFolds").toBool(), false);
        QCOMPARE(value(4, "nextKind").toString(), QString());
        QCOMPARE(value(0, "prevKind").toString(), QString());
        QCOMPARE(folded.rowOf(2), -1);
        QCOMPARE(folded.rowOf(4), 2);

        // opened (by any of its steps), its rows come in; closed, they go
        QSignalSpy inserted(&folded, &QAbstractItemModel::rowsInserted);
        QSignalSpy removed(&folded, &QAbstractItemModel::rowsRemoved);
        folded.setRunOpen(2, true);
        QCOMPARE(folded.count(), 7);
        QCOMPARE(inserted.count(), 1);
        QCOMPARE(inserted.first().at(1).toInt(), 2);
        QCOMPARE(inserted.first().at(2).toInt(), 3);
        QCOMPARE(value(1, "runOpen").toBool(), true);
        QCOMPARE(value(3, "label").toString(), QString("c"));
        QCOMPARE(value(3, "runHeader").toBool(), false);
        QVERIFY(folded.runOpen(3));
        folded.setRunOpen(1, false);
        QCOMPARE(folded.count(), 5);
        QCOMPARE(removed.count(), 1);

        // while the turn is under way its steps stay one per line; when it ends they fold
        folded.setLive(true);
        entries.append(QJsonObject{{"kind", "user"}, {"text", "again"}});
        for (int i = 0; i < 200; ++i)
            entries.append(tool(QString("step %1").arg(i)));
        QCOMPARE(folded.count(), 5 + 1 + 200);
        folded.setLive(false);
        QCOMPARE(folded.count(), 5 + 1 + 1);
        QCOMPARE(value(6, "runLength").toInt(), 200);
        entries.append(QJsonObject{{"kind", "notice"}, {"text", "Stopped."}});
        QCOMPARE(folded.count(), 8);
        QCOMPARE(value(7, "prevKind").toString(), QString("tool"));

        // what Copy and Ask Again read
        QCOMPARE(entries.turnText(6), QString("one\n\ntwo"));
        QCOMPARE(entries.questionBefore(6), QString("q"));
        QCOMPARE(entries.questionBefore(300), QString("again"));

        // another chat loaded: nothing stays open
        folded.setRunOpen(8, true);
        QCOMPARE(folded.count(), 8 + 199);
        entries.reset({QJsonObject{{"kind", "user"}, {"text", "q"}}, tool("a"), tool("b")});
        QCOMPARE(folded.count(), 2);
        QVERIFY(!folded.runOpen(1));
    }

    // ---- Files sent in a chat open again ----

    void sentFilesOpenAgain()
    {
        class Opening : public Backend {
        public:
            using Backend::Backend;
            QStringList opened;
        private:
            void openLocalFile(const QString &path) override { opened << path; }
        };
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
        Opening backend(paths);
        QVERIFY(backend.isImage("/x/Shot.PNG"));
        QVERIFY(backend.isImage("photo.jpeg"));
        QVERIFY(!backend.isImage("/x/notes.pdf"));
        QVERIFY(Backend::isTemporaryPath("/var/folders/ab/c/T/TemporaryItems/NSIRD_screencaptureui_x/Screenshot.png"));
        QVERIFY(Backend::isTemporaryPath("/private/var/folders/ab/c/T/x.png"));
        QVERIFY(Backend::isTemporaryPath("/tmp/x.png"));
        QVERIFY(!Backend::isTemporaryPath("/Users/x/Documents/plan.pdf"));
        QVERIFY(!Backend::isTemporaryPath("/srv/demo/Work/a.txt"));

        // a screenshot dragged from its thumbnail lives in a temporary folder that macOS
        // empties: it is copied, so the chat can still open it
        const QString shot = dir.filePath("Screenshot 1.png");
        QImage image(64, 32, QImage::Format_RGB32);
        image.fill(Qt::darkGreen);
        QVERIFY(image.save(shot, "PNG"));
        backend.attachUrls({QUrl::fromLocalFile(shot)});
        QCOMPARE(backend.attachments().size(), 1);
        const QString kept = backend.attachments().first();
        QVERIFY2(kept.startsWith(paths.dataDirectory + "/attachments/Screenshot 1-"), qPrintable(kept));
        QVERIFY(kept.endsWith(".png"));
        QVERIFY(QFile::remove(shot));
        QVERIFY(backend.fileExists(kept));
        QCOMPARE(backend.fileUrl(kept), QUrl::fromLocalFile(kept).toString());

        // the chip of a sent picture shows it and opens it; a plain file opens too
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        const QString notes = paths.dataDirectory + "/attachments/notes.txt";
        write(notes, "hello");
        for (const bool mac : {true, false}) {
            QQmlEngine engine;
            engine.rootContext()->setContextProperty("theme", &theme);
            engine.rootContext()->setContextProperty("translator", &translator);
            engine.rootContext()->setContextProperty("backend", &backend);
            engine.rootContext()->setContextProperty("isMac", mac);
            engine.rootContext()->setContextProperty("isWindows", false);
            QQmlComponent component(&engine);
            component.setData(QString("import QtQuick\nimport \"qrc:/\"\nItem {\n"
                                      "    AttachmentChip { objectName: \"picture\"; path: \"%1\"; sent: true }\n"
                                      "    AttachmentChip { objectName: \"file\"; path: \"%2\"; sent: true }\n"
                                      "    AttachmentChip { objectName: \"gone\"; path: \"%3\"; sent: true }\n"
                                      "    AttachmentChip { objectName: \"draft\"; path: \"%1\"; removable: true }\n}\n")
                                  .arg(kept, notes, dir.filePath("gone.png")).toUtf8(), QUrl("qrc:/ChipTest.qml"));
            QScopedPointer<QObject> root(component.create());
            QVERIFY2(root, qPrintable(component.errorString()));
            QObject *picture = root->findChild<QObject *>("picture");
            QObject *file = root->findChild<QObject *>("file");
            QObject *gone = root->findChild<QObject *>("gone");
            QObject *draft = root->findChild<QObject *>("draft");
            QVERIFY(picture && file && gone && draft);
            QVERIFY(picture->property("picture").toBool());
            QTRY_COMPARE(picture->property("implicitWidth").toReal(), 64.0);   // the picture, not its name
            QCOMPARE(picture->property("implicitHeight").toReal(), 32.0);
            QVERIFY(!file->property("picture").toBool());
            QCOMPARE(file->property("implicitHeight").toReal(), mac ? 28.0 : qreal(theme.controlHeightSm()));
            QVERIFY(!gone->property("there").toBool());
            QVERIFY(!gone->property("picture").toBool());
            QVERIFY(!draft->property("picture").toBool());   // in the message box it is still a name
            backend.opened.clear();
            QVERIFY(QMetaObject::invokeMethod(picture, "open"));
            QVERIFY(QMetaObject::invokeMethod(file, "open"));
            QVERIFY(QMetaObject::invokeMethod(draft, "open"));
            QCOMPARE(backend.opened, QStringList({kept, notes}));
        }

        // one that has since been deleted says so instead of doing nothing
        QSignalSpy problems(&backend, &Backend::problem);
        backend.opened.clear();
        QVERIFY(QFile::remove(kept));
        backend.openFile(kept);
        QVERIFY(backend.opened.isEmpty());
        QCOMPARE(problems.count(), 1);
        QVERIFY(problems.first().first().toString().contains("moved or deleted"));
    }

    // ---- The kit's agents open as chats, not terminals ----

    void agentsOpenAsChats()
    {
        QTemporaryDir dir;
        const QString argsLog = dir.filePath("args.log");
        const QString stdinLog = dir.filePath("stdin.txt");
        const BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\necho \"$PWD $*\" >> '%1'\ncat > '%2'\ncat '%3'\n")
            .arg(argsLog, stdinLog, QString(FIXTURES "/say-hi.ndjson")));
        const QString repo = dir.filePath("billing-api");
        QVERIFY(QDir().mkpath(repo));
        Backend backend(paths);
        QSignalSpy finished(&backend, &Backend::replyFinished);
        QSignalSpy problems(&backend, &Backend::problem);

        // what isn't an agent is refused
        QVERIFY(!backend.startAgentChat({{"mode", "talk"}, {"key", "agents:eod:talk"}, {"title", "End-of-day wrap agent"}}));
        QVERIFY(!backend.startAgentChat({{"mode", "resume"}, {"key", "agents:eod:run"}, {"title", "x"},
                                         {"sessionId", "abc; rm -rf ~"}}));
        QVERIFY(!backend.startAgentChat({{"mode", "shell"}, {"key", "k"}, {"title", "x"}, {"prompt", "hi"}}));
        QCOMPARE(problems.count(), 3);
        QCOMPARE(backend.currentId(), QString());

        // Talk: a new session that is first told about the agent. The chat shows a line
        // saying so and the reply, never the long briefing.
        const QString briefing = "I want to talk about my scheduled Jarvis agent \"End-of-day wrap\" and maybe improve it.";
        const QVariantMap talk{{"mode", "talk"}, {"key", "agents:eod:talk"}, {"id", "eod"}, {"name", "End-of-day wrap"},
                               {"title", "End-of-day wrap agent"}, {"cwd", dir.path()}, {"prompt", briefing}};
        QVERIFY(backend.startAgentChat(talk));
        QVERIFY(backend.busy());
        QCOMPARE(backend.currentTitle(), QString("End-of-day wrap agent"));
        QVERIFY(finished.wait(5000));
        QCOMPARE(QString::fromUtf8(readFile(stdinLog)), briefing);
        QVERIFY(!readFile(argsLog).contains("--resume"));
        QVERIFY(readFile(argsLog).contains("--permission-mode auto"));
        QCOMPARE(backend.entries()->count(), 2);
        QCOMPARE(backend.entries()->at(0).value("kind").toString(), QString("notice"));
        QVERIFY(backend.entries()->at(0).value("text").toString().contains("End-of-day wrap"));
        QCOMPARE(backend.entries()->at(1).value("kind").toString(), QString("text"));
        const QString talkId = backend.currentId();
        QCOMPARE(backend.conversations().first().toMap().value("agent").toBool(), true);
        // the next message carries the same session on
        QVERIFY(backend.send("make it shorter"));
        QVERIFY(finished.wait(5000));
        QVERIFY(readFile(argsLog).trimmed().endsWith("--resume " + kHiSession.toUtf8()));

        // Talk again the same day: that chat comes back, nothing is run
        backend.newChat();
        const int runs = readFile(argsLog).count('\n');
        QVERIFY(backend.startAgentChat(talk));
        QCOMPARE(backend.currentId(), talkId);
        QVERIFY(!backend.busy());
        QCOMPARE(readFile(argsLog).count('\n'), runs);

        // Resume: the session of the agent's last run, in the folder it ran in; nothing is
        // sent until the person writes
        const QString lastRun = "0ae0f000-1111-2222-3333-444455556666";
        const QVariantMap resume{{"mode", "resume"}, {"key", "agents:eod:run"}, {"id", "eod"},
                                 {"name", "End-of-day wrap"}, {"title", "End-of-day wrap: last run"},
                                 {"cwd", repo}, {"sessionId", lastRun}};
        QVERIFY(backend.startAgentChat(resume));
        QVERIFY(!backend.busy());
        QVERIFY(backend.currentId() != talkId);
        QCOMPARE(backend.entries()->count(), 1);
        QCOMPARE(backend.currentFolder(), repo);
        const QString resumeId = backend.currentId();
        QVERIFY(backend.send("what did you do?"));
        QVERIFY(finished.wait(5000));
        const QByteArray last = readFile(argsLog).trimmed().split('\n').last();
        QVERIFY2(last.startsWith(QFileInfo(repo).canonicalFilePath().toUtf8() + " "), last.constData());
        QVERIFY2(last.endsWith("--resume " + lastRun.toUtf8()), last.constData());
        // Resume again: the same chat, even though Claude gave the session a new number
        backend.newChat();
        QVERIFY(backend.startAgentChat(resume));
        QCOMPARE(backend.currentId(), resumeId);
        // a later run of the agent is another chat
        QVariantMap next = resume;
        next.insert("sessionId", "1be1f111-1111-2222-3333-444455556666");
        QVERIFY(backend.startAgentChat(next));
        QVERIFY(backend.currentId() != resumeId);

        // a product agent's own session; a folder that is gone falls back to home
        QVERIFY(backend.startAgentChat({{"mode", "session"}, {"key", "agent:billing"}, {"id", "billing"},
                                        {"name", "Billing"}, {"title", "Billing agent"}, {"cwd", dir.filePath("gone")},
                                        {"sessionId", ""}}));
        QCOMPARE(backend.currentFolder(), QDir::homePath());
        QCOMPARE(backend.currentTitle(), QString("Billing agent"));

        // an agent chat can start while another chat is answering
        QVERIFY(backend.model().isEmpty());

        // Continue in Chat: a new chat in the job's folder, sent from there; the folder new chats start in stays
        backend.newChat();
        const QString startsIn = backend.currentFolder();
        backend.newChatIn(repo);
        QCOMPARE(backend.currentFolder(), repo);
        QVERIFY(backend.send("about the report"));
        QVERIFY(finished.wait(5000));
        const QByteArray cont = readFile(argsLog).trimmed().split('\n').last();
        QVERIFY2(cont.startsWith(QFileInfo(repo).canonicalFilePath().toUtf8() + " "), cont.constData());
        backend.newChat();
        QCOMPARE(backend.currentFolder(), startsIn);
        // picking a folder for such a new chat still works
        backend.newChatIn(repo);
        backend.setWorkingFolder(dir.path());
        QCOMPARE(backend.currentFolder(), dir.path());
    }

    void agentChatsAreAskedForOnTheCommandLineAndFromTheKit()
    {
        QString error;
        QCOMPARE(ViewRequests::parseAgent({"jarvis-chat"}, &error), QString());
        QVERIFY(error.isEmpty());
        QCOMPARE(ViewRequests::parseAgent({"jarvis-chat", "--agent-chat", "talk:eod"}, &error), QString("talk:eod"));
        QCOMPARE(ViewRequests::parseAgent({"jarvis-chat", "--agent-chat=resume:leads-acme"}), QString("resume:leads-acme"));
        QCOMPARE(ViewRequests::parseAgent({"jarvis-chat", "--agent-chat", "session:billing"}), QString("session:billing"));
        QCOMPARE(ViewRequests::parseAgent({"jarvis-chat", "--agent-chat", "run:eod"}, &error), QString());
        QVERIFY(error.contains("talk:<agent>"));
        QVERIFY(!ViewRequests::isAgentRequest("talk:../x"));
        QVERIFY(!ViewRequests::isAgentRequest("talk:eod; rm -rf ~"));
        QVERIFY(!ViewRequests::isAgentRequest("talk:"));

        // a second launch hands the agent to the window that is open
        QTemporaryDir dir;
        const QString name = dir.filePath("chat.sock");
        ViewRequests first;
        QCOMPARE(first.start(name), ViewRequests::Listening);
        QSignalSpy asked(&first, &ViewRequests::agentRequested);
        QSignalSpy views(&first, &ViewRequests::viewRequested);
        ViewRequests::Start second = ViewRequests::Alone;
        std::thread launch([&] {
            ViewRequests other;
            other.setInitialAgent("talk:eod");
            second = other.start(name);
        });
        QTRY_COMPARE_WITH_TIMEOUT(asked.count(), 1, 5000);
        launch.join();
        QCOMPARE(second, ViewRequests::HandedOver);
        QCOMPARE(asked.first().at(0).toString(), QString("talk"));
        QCOMPARE(asked.first().at(1).toString(), QString("eod"));
        QCOMPARE(views.count(), 0);
        QVERIFY(!ViewRequests::forwardAgent("talk:../x", name, 300));

        // the kit says what the agent is; an older kit just opens its terminal
        const KitPaths paths = kitPaths(dir);
        const QString log = dir.filePath("kit.log");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\necho \"agents $*\" >> '%1'\ncase \"$1 $2\" in\n"
            "'talk eod') echo '{\"mode\":\"talk\",\"key\":\"agents:eod:talk\",\"id\":\"eod\",\"name\":\"End-of-day wrap\","
            "\"title\":\"End-of-day wrap agent\",\"cwd\":\"/tmp\",\"prompt\":\"I want to talk\"}';;\n"
            "'talk old') echo 'Opened a Claude session about Old.';;\n"
            "*) echo \"There is no agent called $2.\" >&2; exit 1;;\nesac\n").arg(log));
        script(paths.bin + "/jarvis-agent", QString(
            "#!/bin/sh\necho \"agent $*\" >> '%1'\n[ \"$3\" = --json ] || exit 0\n"
            "[ \"$2\" = busy ] && live=true || live=false\n"
            "echo \"{\\\"mode\\\":\\\"session\\\",\\\"key\\\":\\\"agent:$2\\\",\\\"id\\\":\\\"$2\\\",\\\"name\\\":\\\"Billing\\\","
            "\\\"title\\\":\\\"Billing agent\\\",\\\"cwd\\\":\\\"/tmp\\\",\\\"sessionId\\\":\\\"\\\",\\\"live\\\":$live}\"\n").arg(log));
        Kit kit(paths);
        QSignalSpy ready(&kit, &Kit::agentChatReady);
        QSignalSpy done(&kit, &Kit::done);
        QSignalSpy problems(&kit, &Kit::problem);
        kit.agentChat("talk", "eod");
        QTRY_COMPARE(ready.count(), 1);
        QCOMPARE(ready.first().first().toMap().value("title").toString(), QString("End-of-day wrap agent"));
        QCOMPARE(ready.first().first().toMap().value("prompt").toString(), QString("I want to talk"));
        QVERIFY(readFile(log).contains("agents talk eod --json"));
        kit.agentChat("talk", "old");
        QTRY_COMPARE(done.count(), 1);
        QCOMPARE(done.first().first().toString(), QString("Opened a Claude session about Old."));
        kit.agentChat("resume", "nobody");
        QTRY_COMPARE(problems.count(), 1);
        QCOMPARE(problems.first().first().toString(), QString("There is no agent called nobody."));
        kit.agentChat("session", "billing");
        QTRY_COMPARE(ready.count(), 2);
        QCOMPARE(ready.last().first().toMap().value("mode").toString(), QString("session"));
        // one whose terminal is open right now: that comes forward instead
        kit.agentChat("session", "busy");
        QTRY_VERIFY(readFile(log).contains("agent open busy --terminal"));
        QCOMPARE(ready.count(), 2);
        // nothing that isn't an agent's name reaches the kit
        kit.agentChat("talk", "../x");
        kit.agentChat("shell", "eod");
        QTest::qWait(100);
        QVERIFY(!readFile(log).contains("../x"));
        QCOMPARE(ready.count(), 2);
    }

    // ---- Auto and the model on this computer: the kit's jarvis-models picks ----

    void theKitPicksTheModelForAnAutoChat()
    {
        // JSON written with ' for ", to keep it readable here.
        const auto json = [](const char *text) { return QByteArray(text).replace('\'', '"'); };
        // What the chat reads from `jarvis-models list --json`, and what it asks `route` for.
        const QVariantList choices = Backend::kitModelChoices(
            json("{'models': [{'name': 'fast', 'engine': 'claude', 'label': 'Fast'}, "
            "{'name': 'local', 'engine': 'local', 'label': 'Local (qwen3-coder)', 'enabled': true, "
            "'available': false}, "
            "{'name': 'spare', 'engine': 'local', 'label': 'Spare', 'enabled': false}, "
            "{'name': 'codex', 'engine': 'codex', 'label': 'ChatGPT (Codex)', 'enabled': true}, "
            "{'name': 'ollama', 'engine': 'api', 'label': 'gemma (on this computer)', 'enabled': true}]}"));
        // Claude's are in the list already; one that is switched off isn't offered, and neither are the kit's
        // other tools, which answer one prompt at a time and can't keep a chat's thread
        QCOMPARE(choices.size(), 2);
        QCOMPARE(choices[0].toMap().value("id").toString(), QString("auto"));
        QCOMPARE(choices[1].toMap().value("id").toString(), QString("kit:local"));
        QCOMPARE(choices[1].toMap().value("available").toBool(), false);
        QVERIFY(Backend::kitModelChoices("not json").isEmpty());
        QCOMPARE(Backend::routeArguments("auto", ""),
                 (QStringList{"route", "--feature", "chat", "--tools", "some", "--json"}));
        QCOMPARE(Backend::routeArguments("auto", "claude").mid(5), (QStringList{"--json", "--engine", "claude"}));
        qputenv("JARVIS_PERMISSION_MODE", "auto");
        QCOMPARE(Backend::routeArguments("kit:local", "claude").mid(6),
                 (QStringList{"--asked", "local", "--permission-mode", "auto"}));
        qputenv("JARVIS_PERMISSION_MODE", "acceptEdits");   // the kit is told the mode, and adds nothing to it
        QCOMPARE(Backend::routeArguments("kit:deepseek", "").mid(8), (QStringList{"--permission-mode", "acceptEdits"}));
        qputenv("JARVIS_PERMISSION_MODE", "auto");
        QVERIFY(Backend::isRoutedModel("auto") && Backend::isRoutedModel("kit:local") && !Backend::isRoutedModel(""));

        QTemporaryDir dir;
        const QString claudeLog = dir.filePath("claude.log");
        const QString routeLog = dir.filePath("route.log");
        BackendPaths paths = fakePaths(dir, QString("#!/bin/sh\necho \"url=$ANTHROPIC_BASE_URL $*\" >> '%1'\ncat > /dev/null\ncat '%2'\n")
            .arg(claudeLog, QString(FIXTURES "/say-hi.ndjson")));
        const auto pick = [&dir](const QString &name, const QByteArray &text) {
            write(dir.filePath(name), text);
            return dir.filePath(name);
        };
        const QString list = pick("list.json", json("{'routing': 'off', 'models': [ "
            "{'name': 'fast', 'label': 'Fast (Claude Haiku)', 'engine': 'claude', 'model': 'claude-haiku-5-5', 'enabled': true, 'available': true}, "
            "{'name': 'deep', 'label': 'Deep (Claude Opus)', 'engine': 'claude', 'model': 'claude-opus-5-6', 'enabled': true, 'available': true}, "
            "{'name': 'local', 'label': 'Local (qwen3-coder, on this computer)', 'engine': 'local', 'model': 'qwen3-coder', 'enabled': true, 'available': true}]}"));
        const QString fast = pick("fast.json", json("{'name': 'fast', 'label': 'Fast (Claude Haiku)', 'engine': 'claude', "
            "'model': 'claude-haiku-5-5', 'env': {}, 'why': 'a short prompt', 'changed': true}"));
        const QString deep = pick("deep.json", json("{'name': 'deep', 'label': 'Deep (Claude Opus)', 'engine': 'claude', "
            "'model': 'claude-opus-5-6', 'env': {}, 'why': 'heavy work (refactor)', 'changed': true}"));
        const QString local = pick("local.json", json("{'name': 'local', 'label': 'Local (qwen3-coder, on this computer)', "
            "'engine': 'local', 'model': 'qwen3-coder', 'why': 'the model asked for', 'asked': 'local', 'changed': true, "
            "'env': {'ANTHROPIC_BASE_URL': 'http://localhost:11434', 'ANTHROPIC_AUTH_TOKEN': 'local', 'ANTHROPIC_MODEL': 'qwen3-coder'}}"));
        paths.models = dir.filePath("jarvis-models");
        script(paths.models, QString(
            "#!/bin/sh\n"
            "if [ \"$1\" = list ]; then cat '%1'; exit 0; fi\n"
            "echo \"$*\" >> '%2'\n"
            "prompt=$(cat)\n"
            "case \"$*\" in *'--asked local'*) cat '%5'; exit 0;; esac\n"
            "case \"$prompt\" in\n"
            "  *boom*) echo 'the file is broken' >&2; exit 1;;\n"
            "  *'nothing to pick'*) echo '{\"name\": \"\", \"label\": \"\", \"engine\": \"claude\", \"model\": \"\", \"env\": {}}';;\n"
            "  *refactor*) cat '%4';;\n"
            "  *) cat '%3';;\n"
            "esac\n").arg(list, routeLog, fast, deep, local));

        Backend backend(paths);
        QSignalSpy models(&backend, &Backend::modelsChanged);
        QVERIFY(models.wait(5000));
        QStringList ids;
        for (const auto &choice : backend.models())
            ids << choice.toMap().value("id").toString();
        QVERIFY(ids.contains("auto") && ids.contains("kit:local"));
        QVERIFY(!ids.contains("kit:fast"));

        const auto notices = [&backend] {
            QStringList found;
            for (int i = 0; i < backend.entries()->count(); ++i)
                if (backend.entries()->at(i).value("kind").toString() == "notice")
                    found << backend.entries()->at(i).value("text").toString();
            return found;
        };
        const auto claudeRuns = [&claudeLog] { return QString::fromUtf8(readFile(claudeLog)).trimmed().split('\n'); };
        const auto routeRuns = [&routeLog] { return QString::fromUtf8(readFile(routeLog)).trimmed().split('\n'); };
        // Claude's own server: whatever this machine has set, which is usually nothing.
        const QString ownServer = "url=" + qEnvironmentVariable("ANTHROPIC_BASE_URL") + " ";
        QVERIFY(ownServer != "url=http://localhost:11434 ");
        QSignalSpy finished(&backend, &Backend::replyFinished);
        const auto say = [&](const QString &text) {
            if (!backend.send(text))
                return false;
            return finished.wait(5000) && finished.last().first().toBool();
        };

        // A short question goes to the quick model; the chat says which, and why.
        backend.setModel("auto");
        QCOMPARE(backend.model(), QString("auto"));
        QVERIFY(say("hi"));
        QVERIFY2(claudeRuns().last().startsWith(ownServer), qPrintable(claudeRuns().last()));
        QVERIFY(claudeRuns().last().contains("--model claude-haiku-5-5"));
        QVERIFY(!claudeRuns().last().contains("--resume"));
        QCOMPARE(routeRuns().last(), QString("route --feature chat --tools some --json"));
        QCOMPARE(notices(), QStringList{"Auto: Fast (Claude Haiku) (a short prompt)"});

        // Heavy work moves to the strong one, inside the same engine so the thread is kept.
        QVERIFY(say("refactor the billing module"));
        QVERIFY(claudeRuns().last().contains("--model claude-opus-5-6"));
        QVERIFY(claudeRuns().last().contains("--resume " + kHiSession));
        QCOMPARE(routeRuns().last(), QString("route --feature chat --tools some --json --engine claude"));
        QCOMPARE(notices().size(), 2);
        QCOMPARE(notices().last(), QString("Auto: Deep (Claude Opus) (heavy work (refactor))"));

        // The same pick twice in a row is said once.
        QVERIFY(say("refactor the other one too"));
        QCOMPARE(notices().size(), 2);

        // The model on this computer: Claude Code pointed at it, with a thread of its own.
        backend.setModel("kit:local");
        QVERIFY(say("hello local"));
        QVERIFY2(claudeRuns().last().startsWith("url=http://localhost:11434 "), qPrintable(claudeRuns().last()));
        QVERIFY(claudeRuns().last().contains("--model qwen3-coder"));
        QVERIFY(!claudeRuns().last().contains("--resume"));
        // the model by name, and the mode this chat runs in (what a model on a provider's server is ruled by)
        QVERIFY(routeRuns().last().endsWith("--asked local --permission-mode auto"));
        QCOMPARE(backend.current().localSessionId, kHiSession);
        QCOMPARE(backend.current().sessionId, kHiSession);   // Claude's own thread is still there
        QCOMPARE(notices().size(), 3);                       // no "answered by another model": it is the one asked for
        QVERIFY2(notices().last().startsWith("The local model starts fresh here"), qPrintable(notices().last()));
        QVERIFY(say("and again"));
        QVERIFY(claudeRuns().last().contains("--resume " + kHiSession));
        QCOMPARE(notices().size(), 3);

        // Back on Auto the message stays out of the local server's way and Claude is told what it missed.
        backend.setModel("auto");
        QVERIFY(say("hi again"));
        QVERIFY(claudeRuns().last().startsWith(ownServer));
        QVERIFY(claudeRuns().last().contains("--model claude-haiku-5-5"));
        QVERIFY(routeRuns().last().endsWith("--engine local"));   // the kit is told where the chat was; it decides
        QVERIFY(notices().join('\n').contains("Claude hasn't seen what the other model wrote"));

        // jarvis-models failing never loses the message: it goes to Claude's own default.
        QVERIFY(say("boom"));
        QVERIFY(!claudeRuns().last().contains("--model"));
        QVERIFY(notices().last().startsWith("The kit couldn't pick a model"));
        // ...said once while it lasts, and the same when the answer names no model (a models file it can't read)
        const int soFar = notices().size();
        QVERIFY(say("boom again"));
        QVERIFY(say("nothing to pick from"));
        QVERIFY(!claudeRuns().last().contains("--model"));
        QCOMPARE(notices().size(), soFar);
        QVERIFY(say("hi once more"));
        QCOMPARE(notices().last(), QString("Auto: Fast (Claude Haiku) (a short prompt)"));

        // The chat remembers it is on Auto.
        Backend again(paths);
        QSignalSpy againModels(&again, &Backend::modelsChanged);
        QVERIFY(againModels.wait(5000));
        again.openConversation(backend.currentId());
        QCOMPARE(again.model(), QString("auto"));

        // Without the kit's jarvis-models neither is offered, and such a chat answers on the default.
        BackendPaths bare = paths;
        bare.models.clear();
        Backend without(bare);
        QTest::qWait(100);
        for (const auto &choice : without.models())
            QVERIFY(!Backend::isRoutedModel(choice.toMap().value("id").toString()));
        without.openConversation(backend.currentId());
        QCOMPARE(without.model(), QString());
    }

    // ---- The kit pages on a Mac (src/pages): Today, Work, Night, Usage and Agents ----

    void macKitPagesLoadAndKeepEveryAction()
    {
        auto rig = kitPagesRig();
        Backend backend(fakePaths(rig->dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(rig->paths);
        Theme theme(rig->dir.path());
        Translator translator(rig->dir.path() + "/language", ":/i18n");

        static QStringList problems;
        problems.clear();
        static QtMessageHandler previous = nullptr;
        previous = qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &context, const QString &message) {
            // QtQuick.Effects (the shadows) arrives with Qt 6.5; a Qt without it only drops the shadow.
            if (type != QtDebugMsg && type != QtInfoMsg && !message.contains("MacShadowEffect")
                && !message.contains("QtQuick.Effects") && !message.contains("roundedScale")
                && message.contains("qrc:/"))
                problems << message;
            if (previous)
                previous(type, context, message);
        });
        // a failing check returns early: the handler goes back all the same
        const auto restoreHandler = qScopeGuard([] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        // The window stands in for Main.qml: a page per view, and its toolbar items under MacToolbar.
        engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
ApplicationWindow {
    id: win
    width: 1120; height: 760; visible: true
    property string view: "today"
    property var calls: []
    property bool readerShown: false
    function showView(v) { calls = calls.concat(["view:" + v]) }
    function usePrompt(text) { calls = calls.concat(["prompt:" + text]) }
    Loader {
        id: pages
        objectName: "pages"
        y: 52; width: parent.width; height: parent.height - 52
        sourceComponent: win.view === "today" ? todayPage : win.view === "work" ? workPage : win.view === "night" ? nightPage
                       : win.view === "usage" ? usagePage : agentsPage
    }
    MacToolbar { objectName: "toolbar"; width: parent.width; trailing: pages.item ? pages.item.macToolbar : null }
    Component { id: todayPage; TodayView {} }
    Component { id: workPage; WorkView {} }
    Component { id: nightPage; NightView { onReadRequested: win.readerShown = true } }
    Component { id: usagePage; UsageView {} }
    Component { id: agentsPage; AgentsView { appTheme: theme } }
}
)", QUrl("qrc:/MacPagesTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QObject *pages = window->findChild<QObject *>("pages");
        QVERIFY(pages);
        const auto page = [&] { return pages->property("item").value<QQuickItem *>(); };
        // Texts on screen (visible, not clipped away by a hidden parent).
        const auto shown = [&](const QString &text) {
            std::function<bool(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (!item->isVisible() || item->opacity() <= 0)
                    return false;
                if (item->inherits("QQuickText") && item->property("text").toString().contains(text))
                    return true;
                for (QQuickItem *child : item->childItems())
                    if (walk(child))
                        return true;
                return false;
            };
            return walk(window->contentItem());
        };
        const auto items = [&](const QString &type) {
            QList<QQuickItem *> found;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (!item->isVisible())
                    return;
                if (QString::fromLatin1(item->metaObject()->className()).startsWith(type))
                    found << item;
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(window->contentItem());
            return found;
        };
        // An expression in AgentsView.qml's own scope (its ids: panel, suggestions), as the rig reads it.
        const auto eval = [&](QObject *scope, const QString &expression) {
            QQmlExpression e(qmlContext(scope->findChild<QObject *>("agentPanel")), scope, expression);
            const QVariant value = e.evaluate();
            if (e.hasError())
                qWarning("%s: %s", qPrintable(expression), qPrintable(e.error().toString()));
            return value;
        };

        // ---- Today: the tiles, the decision first, the brief's calendar as the schedule ----
        QTRY_VERIFY(page() && page()->property("macLayout").toBool());
        QTRY_VERIFY(shown("Questions from 2 agents") || shown("From "));
        QTRY_VERIFY(shown("1 failing"));
        QVERIFY(shown("Needs you"));
        QVERIFY(shown("Morning brief"));
        QVERIFY(shown("Good morning"));
        QVERIFY(shown("Late call"));                  // the calendar, in the Schedule card
        QVERIFY(shown("Moved from 22:00"));
        QVERIFY(!shown("**Calendar**") && !shown("Calendar"));  // and not again in the brief
        QVERIFY(shown("Where Was I?"));               // Focus, Where Was I? and Look in the toolbar
        QVERIFY(shown("Focus"));
        // Each tile opens its view.
        for (QQuickItem *tile : items("StatTile"))
            if (tile->property("label").toString() == "To review")
                QMetaObject::invokeMethod(tile, "clicked");
        QVERIFY(window->property("calls").toStringList().contains("view:work"));

        // ---- Work: to review and ready to start, the toolbar filter ----
        window->setProperty("view", "work");
        QTRY_VERIFY(page() && page()->property("macLayout").toBool());
        QTRY_VERIFY(shown("Fix the header"));
        QVERIFY(shown("Checks failing"));
        QVERIFY(shown("site #7 · fix/header · site agent"));
        QTRY_VERIFY(shown("Add a FAQ"));
        QVERIFY(shown("Ready to start"));
        page()->setProperty("macFilter", "review");
        QTRY_VERIFY(!shown("Add a FAQ"));
        QVERIFY(shown("Fix the header"));

        // ---- Night: the field, the list, the report ----
        window->setProperty("view", "night");
        QTRY_VERIFY(page() && page()->property("macLayout").toBool());
        QTRY_VERIFY(shown("Tidy the README"));
        QCOMPARE(page()->property("title").toString(), QString("Night"));

        // ---- Usage: the tiles and the charts; Unclear reads Misheard ----
        window->setProperty("view", "usage");
        QTRY_VERIFY(page() && page()->property("macLayout").toBool());
        QTRY_VERIFY(shown("How you asked"));
        QVERIFY(shown("Misheard"));
        QVERIFY(shown("1.84"));
        QVERIFY(shown("3 answered instantly"));

        // ---- Agents (Plain): the head, the map, the inspector instead of the pop-up ----
        window->setProperty("view", "agents");
        QTRY_VERIFY(page() && kit.agentsView().value("agents").toList().size() > 0);
        QQuickItem *tab = page();
        QVERIFY(tab->property("macPlain").toBool());
        QTRY_VERIFY(shown("2 need you"));
        QVERIFY(shown("Improvement"));                 // the map's legend
        QVERIFY(shown("Suggestions"));                 // the toolbar
        QVERIFY(!shown("? for keys"));                 // the old header stands aside
        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QCOMPARE(tab->property("macInspector").toString(), QString("agent"));
        QVERIFY(tab->property("panelShown").toBool());
        QTRY_VERIFY(shown("Talk to Agent"));
        QVERIFY(shown("Weekdays at 18:00"));           // the schedule in words
        QVERIFY(shown("Run Now"));
        QVERIFY(!eval(tab, "panel.opened").toBool());  // no pop-up on a Mac
        // Esc closes the inspector; the toolbar's Suggestions opens the suggestions in it.
        QVERIFY(eval(tab, "closeTop()").toBool());
        QCOMPARE(tab->property("macInspector").toString(), QString(""));
        QVERIFY(QMetaObject::invokeMethod(tab, "toggleSuggestions"));
        QTRY_VERIFY(shown("Get Suggestions"));
        QVERIFY(shown("Notes go ahead"));
        QVERIFY(!eval(tab, "suggestions.opened").toBool());
        // X picks a suggestion in the inspector, then skips it.
        QVERIFY(QMetaObject::invokeMethod(tab, "skipSelected"));
        QVERIFY(!tab->property("selectedSuggestion").toString().isEmpty());
        // Cards, and New Agent asks Jarvis in the chat.
        tab->setProperty("mode", "cards");
        QTest::qWait(300);
        QVERIFY(shown("Your day"));
        QVERIFY(QMetaObject::invokeMethod(tab, "newAgent"));
        QVERIFY(window->property("calls").toStringList().join("\n").contains("prompt:Make me a new scheduled agent"));
        // The HUD look stays as it is on a Mac: the old header, no Mac page, no toolbar items.
        QDir().mkpath(rig->paths.config);
        write(rig->paths.config + "/agents-view.json", "{\"theme\": \"hud\"}\n");
        kit.loadAgentsView();
        QTRY_COMPARE(kit.agentsTheme(), QString("hud"));
        QVERIFY(!tab->property("macPlain").toBool());
        QCOMPARE(tab->property("macInspector").toString(), QString(""));
        QVERIFY(eval(tab, "macToolbar === null").toBool());
        QTRY_VERIFY(shown("? for keys"));

        qInstallMessageHandler(previous);
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Settings › Agents and the agent's inspector say a timer spec in words (pages/AgentText.js).
    void macAgentScheduleInWords()
    {
        QQmlApplicationEngine engine;
        engine.loadData(R"(
import QtQml
import "qrc:/pages/AgentText.js" as AgentText
QtObject { function words(spec) { return AgentText.scheduleWords(spec, "en") } }
)", QUrl("qrc:/ScheduleWordsTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        QObject *object = engine.rootObjects().first();
        const auto words = [&](const QString &spec) {
            QVariant result;
            QMetaObject::invokeMethod(object, "words", Q_RETURN_ARG(QVariant, result), Q_ARG(QVariant, spec));
            return result.toString();
        };
        QCOMPARE(words("*-*-* 07..19:00/30"), QString("Every 30 min, 07:00–19:00"));
        QCOMPARE(words("Mon..Fri 15:00"), QString("Weekdays at 15:00"));
        QCOMPARE(words("*-*-* 02:00"), QString("Every day at 02:00"));
        QCOMPARE(words("Mon..Fri *-*-* 18:00:00"), QString("Weekdays at 18:00"));
        QCOMPARE(words("Sat,Sun 09:30"), QString("Weekends at 09:30"));
        QCOMPARE(words("Sat..Sun 9:30"), QString("Weekends at 09:30"));
        QCOMPARE(words("Mon 08:00"), QString("Every Monday at 08:00"));
        QCOMPARE(words("Mon,Wed,Fri 07:15"), QString("Mon, Wed, Fri at 07:15"));
        QCOMPARE(words("Mon..Fri 08..18:00/20"), QString("Weekdays, every 20 min, 08:00–18:00"));
        QCOMPARE(words("hourly"), QString("Every hour"));
        QCOMPARE(words("daily"), QString("Every day"));
        QCOMPARE(words("*-*-* *:00:00"), QString("Every hour"));
        QCOMPARE(words("*:0/15"), QString("Every 15 min"));
        // Anything it doesn't know stays as it is.
        QCOMPARE(words("2026-12-24 09:00"), QString("2026-12-24 09:00"));
        QCOMPARE(words("every full moon"), QString("every full moon"));
        QCOMPARE(words("Mon..Fri 9h"), QString("Mon..Fri 9h"));
        QCOMPARE(words(""), QString());
        // Its words are in the Portuguese catalogue too (the catalogue test reads only .qml files).
        QFile catalog(":/i18n/pt.json");
        QVERIFY(catalog.open(QIODevice::ReadOnly));
        const QJsonObject pt = QJsonDocument::fromJson(catalog.readAll()).object();
        QFile js(":/pages/AgentText.js");
        QVERIFY(js.open(QIODevice::ReadOnly));
        static const QRegularExpression pattern(QStringLiteral("qsTr\\(\"((?:[^\"\\\\]|\\\\.)*)\""));
        int strings = 0;
        auto it = pattern.globalMatch(QString::fromUtf8(js.readAll()));
        while (it.hasNext()) {
            const QString text = it.next().captured(1);
            QVERIFY2(pt.contains(text), qPrintable("AgentText.js: " + text));
            ++strings;
        }
        QVERIFY(strings >= 10);
    }

    // Make It Now on Today's empty brief: morning-brief runs detached, brief-watch's stamp is
    // written so the next unlock doesn't make a second one, and the briefs reload once
    // today's is there. One that ends without a brief says so.
    void macMakeBriefRunsTheMorningBrief()
    {
        QTemporaryDir dir;
        KitPaths paths = kitPaths(dir);
        paths.state = dir.filePath("state");
        const QString today = QDate::currentDate().toString(Qt::ISODate);
        {
            Kit kit(paths);
            QVERIFY(!kit.canMakeBrief());
            QSignalSpy problems(&kit, &Kit::problem);
            kit.makeBrief();
            QCOMPARE(problems.count(), 1);
            QVERIFY(!kit.makingBrief());
        }
        script(paths.bin + "/morning-brief", QString("#!/bin/sh\nsleep 1\nmkdir -p '%1'\nprintf '# Morning brief\\n' > '%1/%2.md'\nsleep 30\n")
                                                 .arg(paths.briefs, today));
        Kit kit(paths);
        QVERIFY(kit.canMakeBrief());
        QSignalSpy problems(&kit, &Kit::problem);
        QVERIFY(kit.briefs().isEmpty());
        kit.makeBrief();
        QVERIFY(kit.makingBrief());
        kit.makeBrief();   // once at a time
        QCOMPARE(QString::fromUtf8(readFile(paths.state + "/brief/done")).trimmed(), today);
        // Done as soon as the brief is written (morning-brief is still saying it).
        QTRY_VERIFY_WITH_TIMEOUT(!kit.makingBrief(), 10000);
        QCOMPARE(kit.briefs().size(), 1);
        QCOMPARE(kit.briefs().first().toMap().value("date").toString(), today);
        QCOMPARE(problems.count(), 0);

        // morning-brief failing (no brief written): a problem, and Make It Now is back.
        QFile::remove(paths.briefs + "/" + today + ".md");
        script(paths.bin + "/morning-brief", "#!/bin/sh\nexit 1\n");
        kit.makeBrief();
        QVERIFY(kit.makingBrief());
        QTRY_VERIFY_WITH_TIMEOUT(!kit.makingBrief(), 10000);
        QCOMPARE(problems.count(), 1);
        QVERIFY(problems.first().first().toString().contains("last.log"));
    }

    // Make It Now never starts a second morning-brief: while brief-watch's (or another
    // window's) run is going it shows the busy state and picks up that run's brief.
    void macMakeBriefWaitsForARunningBrief()
    {
#ifdef Q_OS_UNIX
        QTemporaryDir dir;
        KitPaths paths = kitPaths(dir);
        paths.state = dir.filePath("state");
        const QString today = QDate::currentDate().toString(Qt::ISODate);
        const QString brief = paths.briefs + "/" + today + ".md";
        const QString starts = dir.filePath("starts.log"), finish = dir.filePath("finish"), writeIt = dir.filePath("write");
        // A morning-brief that runs until told to finish, writing the brief if told to.
        script(paths.bin + "/morning-brief",
               QString("#!/bin/sh\necho \"start $$\" >> '%1'\nwhile [ ! -f '%2' ]; do sleep 0.2; done\n"
                       "if [ -f '%3' ]; then mkdir -p '%4'; printf '# Morning brief\\n' > '%5'; fi\nexit 0\n")
                   .arg(starts, finish, writeIt, paths.briefs, brief));
        auto startCount = [&] { return QString::fromUtf8(readFile(starts)).count("start"); };
        auto runOutside = [&](const QStringList &args) {
            const int before = startCount();
            QFile::remove(finish);
            QVERIFY(QProcess::startDetached(paths.bin + "/morning-brief", args, dir.path()));
            QTRY_COMPARE(startCount(), before + 1);
        };
        // brief-watch's run: its stamp (written a minute ago) and morning-brief still going.
        const QString stamp = paths.state + "/brief/done";
        QDir().mkpath(paths.state + "/brief");
        write(stamp, today.toUtf8() + "\n");
        auto ageStamp = [&] {
            QFile file(stamp);
            QVERIFY(file.open(QIODevice::ReadWrite));
            QVERIFY(file.setFileTime(QDateTime::currentDateTime().addSecs(-60), QFileDevice::FileModificationTime));
        };
        ageStamp();
        runOutside({});

        {
            Kit kit(paths);
            QSignalSpy problems(&kit, &Kit::problem);
            QVERIFY(kit.canMakeBrief());
            QVERIFY(!kit.makingBrief());
            kit.makeBrief();
            QVERIFY(kit.makingBrief());   // busy: waiting for that run, not starting one
            QTest::qWait(2500);
            QVERIFY(kit.makingBrief());
            QCOMPARE(startCount(), 1);
            // The stamp it wrote before asking is aged: other windows don't wait on it.
            QVERIFY(QFileInfo(stamp).lastModified().msecsTo(QDateTime::currentDateTime()) > 30000);
            // It writes the brief and ends: picked up, nothing else started, no problem.
            write(writeIt, "1");
            write(finish, "1");
            QTRY_VERIFY_WITH_TIMEOUT(!kit.makingBrief(), 10000);
            QCOMPARE(kit.briefs().size(), 1);
            QCOMPARE(problems.count(), 0);
            // Today's brief is there: Make It Now only shows it.
            Kit other(paths);
            other.makeBrief();
            QVERIFY(!other.makingBrief());
            QCOMPARE(other.briefs().size(), 1);
            QCOMPARE(startCount(), 1);
        }

        // Today's page looks on its own (lookForBrief): a run shows as being made without a click.
        QFile::remove(brief);
        QFile::remove(writeIt);
        runOutside({});
        {
            Kit kit(paths);
            QSignalSpy problems(&kit, &Kit::problem);
            kit.lookForBrief();   // asks pgrep in the background
            QTRY_VERIFY(kit.makingBrief());
            QCOMPARE(startCount(), 2);
            // It ends without a brief: Make It Now is back; morning-brief reports its own failure.
            write(finish, "1");
            QTRY_VERIFY_WITH_TIMEOUT(!kit.makingBrief(), 10000);
            QCOMPARE(problems.count(), 0);
            QVERIFY(kit.briefs().isEmpty());
        }

        // A dry run builds nothing for today: it doesn't count.
        runOutside({"--dry-run"});
        {
            Kit kit(paths);
            kit.lookForBrief();
            QVERIFY(kit.lookingForBrief());
            QTRY_VERIFY(!kit.lookingForBrief());
            QVERIFY(!kit.makingBrief());
        }
        write(finish, "1");

        // brief-watch has only just written its stamp (morning-brief starts 3 s later): wait too.
        write(stamp, today.toUtf8() + "\n");
        {
            Kit kit(paths);
            const int before = startCount();
            kit.makeBrief();
            QVERIFY(kit.makingBrief());
            QTest::qWait(500);
            QCOMPARE(startCount(), before);
        }
#endif
    }

    // Looking for a running morning-brief never holds up the window: pgrep is asked in
    // the background (here a slow one), Make It Now is busy at once, and starts the
    // brief only once pgrep has said none is running.
    void macBriefNeverWaitsForPgrep()
    {
#ifdef Q_OS_UNIX
        QTemporaryDir dir;
        KitPaths paths = kitPaths(dir);
        paths.state = dir.filePath("state");
        const QString starts = dir.filePath("starts.log"), asked = dir.filePath("asked.log");
        script(paths.bin + "/morning-brief", QString("#!/bin/sh\necho start >> '%1'\nsleep 30\n").arg(starts));
        const QString fakeBin = dir.filePath("fakebin");
        QDir().mkpath(fakeBin);
        script(fakeBin + "/pgrep", QString("#!/bin/sh\necho asked >> '%1'\nsleep 1.5\nexit 1\n").arg(asked));
        const QByteArray path = qgetenv("PATH");
        qputenv("PATH", fakeBin.toUtf8() + ":" + path);
        {
            Kit kit(paths);
            int ticks = 0;
            QTimer beat;
            connect(&beat, &QTimer::timeout, [&] { ++ticks; });
            beat.start(50);
            QElapsedTimer clock;
            clock.start();
            kit.lookForBrief();
            kit.lookForBrief();   // one question at a time
            QVERIFY(clock.elapsed() < 500);
            QVERIFY(kit.lookingForBrief());
            QTRY_VERIFY_WITH_TIMEOUT(!kit.lookingForBrief(), 5000);
            QVERIFY(!kit.makingBrief());
            QCOMPARE(QString::fromUtf8(readFile(asked)).count("asked"), 1);
            QVERIFY2(ticks >= 15, qPrintable(QString::number(ticks)));   // the window kept running

            clock.restart();
            kit.makeBrief();
            QVERIFY(clock.elapsed() < 500);
            QVERIFY(kit.makingBrief());   // busy at once
            QVERIFY(!QFile::exists(starts));   // nothing started before pgrep answers
            QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(starts), 5000);
            QVERIFY(kit.makingBrief());
            QCOMPARE(QString::fromUtf8(readFile(starts)).count("start"), 1);
            QCOMPARE(QString::fromUtf8(readFile(asked)).count("asked"), 2);
        }
        qputenv("PATH", path);
        QProcess::execute("pkill", {"-f", paths.bin + "/morning-brief"});
#endif
    }

    // After "Sign in from Terminal instead" the poll checks quietly: the sign-in screen
    // (authState signedOut, ready false) stays while `claude auth status` runs, an
    // unclear answer changes nothing, and signing in changes the state once.
    void macTerminalSignInPollsQuietly()
    {
        QTemporaryDir dir;
        const QString signedIn = dir.filePath("signed-in"), junk = dir.filePath("junk"), calls = dir.filePath("calls.log");
        const BackendPaths paths = fakePaths(
            dir, QString("#!/bin/sh\n[ \"$1\" = auth ] || exit 0\necho x >> '%1'\nsleep 0.8\n"
                         "if [ -f '%2' ]; then echo '{\"loggedIn\": true, \"email\": \"someone@example.com\"}'\n"
                         "elif [ -f '%3' ]; then echo \"error: unknown command 'auth'\"\n"
                         "else echo '{\"loggedIn\": false}'; fi\n")
                     .arg(calls, signedIn, junk));
        auto callCount = [&] { return QString::fromUtf8(readFile(calls)).count('x'); };
        Backend backend(paths);
        backend.checkSignIn();
        QTRY_COMPARE(backend.authState(), QString("signedOut"));
        QVERIFY(!backend.ready());
        QSignalSpy changes(&backend, &Backend::setupChanged);
        auto staysSignedOut = [&](int ms) {
            bool steady = true;
            QElapsedTimer clock;
            clock.start();
            while (clock.elapsed() < ms) {
                QTest::qWait(50);
                steady = steady && backend.authState() == "signedOut" && !backend.ready();
            }
            return steady;
        };
        backend.pollSignIn();
        QVERIFY(staysSignedOut(1300));
        write(junk, "1");
        backend.pollSignIn();
        QVERIFY(staysSignedOut(1300));
        QFile::remove(junk);
        QCOMPARE(callCount(), 3);   // the first check and the two quiet ones
        QCOMPARE(changes.count(), 0);

#ifndef Q_OS_MACOS
        // The poll itself, through signInInTerminal (a stand-in terminal on PATH).
        const QString bin = dir.filePath("bin");
        QDir().mkpath(bin);
        script(bin + "/xdg-terminal-exec", "#!/bin/sh\nexit 0\n");
        const QByteArray path = qgetenv("PATH");
        qputenv("PATH", bin.toUtf8() + ":" + path);
        const bool canOpen = backend.canOpenTerminal();
        if (canOpen)
            backend.signInInTerminal();
        qputenv("PATH", path);
        QVERIFY(canOpen);
        QVERIFY(staysSignedOut(7000));   // two checks, at 3 s and 6 s
        QVERIFY(callCount() >= 4);
        QCOMPARE(changes.count(), 0);
        write(signedIn, "1");
        QTRY_COMPARE_WITH_TIMEOUT(backend.authState(), QString("signedIn"), 6000);
        QCOMPARE(changes.count(), 1);
        QVERIFY(backend.ready());
        // Signed in: the poll has stopped.
        const int done = callCount();
        QTest::qWait(3500);
        QCOMPARE(callCount(), done);
#endif
    }

    // VoiceOver in every view: the real Main.qml on a Mac, walked in each view (Today,
    // Work, Night, Usage, the Guide, the chat, Commands, Controls, Connections; Agents in Map, Cards and List, with the
    // inspector and with the suggestions open, and in the HUD look) and in each Settings
    // tab. Every control that can be used and is on screen has a name.
    void macEveryViewNamesItsControls()
    {
        auto rig = kitPagesRig();
        {
            ConversationStore store(rig->dir.filePath("data") + "/conversations");
            const qint64 now = QDateTime::currentMSecsSinceEpoch();
            QVERIFY(store.save(Conversation{"20260102-000000-cccccccc", "Plan the launch", "s3", rig->dir.path(), now, now, {}}));
        }
        Backend backend(fakePaths(rig->dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(rig->paths);
        Connections connections(connectionPaths(rig->dir));
        const ModelsKit modelsStandIn = modelsKit(rig->dir, modelsState({"codex", "xai"}));
        Models models(modelsStandIn.paths);
        Theme theme(rig->dir.path());
        Translator translator(rig->dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("models", &models);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        // Main.qml as it ships; on a Qt older than 6.5 without what needs 6.5 (as macShellEscClosesPopupsFirst)
        QFile mainFile(":/Main.qml");
        QVERIFY(mainFile.open(QIODevice::ReadOnly));
        QString main = QString::fromUtf8(mainFile.readAll());
        if (QLibraryInfo::version() < QVersionNumber(6, 5)) {
            for (const auto &[from, to] : std::vector<std::pair<QString, QString>>{
                     {"    Material.roundedScale: theme.radius\n", ""},
                     {"    SettingsPanel { id: settings;", "    Popup { id: settings;"},
                     {"    ReaderPopup { id: reader;", "    Popup { function show(title, text) { open() } id: reader;"}}) {
                QVERIFY2(main.contains(from), qPrintable(from));
                main.replace(from, to);
            }
        }
        engine.loadData(main.toUtf8(), QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        auto eval = [&](const QString &code) {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        };

        QList<int> interactive;
        for (const QVariant &role : eval("[Accessible.Button, Accessible.ButtonMenu, Accessible.CheckBox, Accessible.RadioButton, "
                                         "Accessible.ComboBox, Accessible.MenuItem, Accessible.PageTab, Accessible.EditableText, "
                                         "Accessible.Slider, Accessible.ListItem]").toList())
            interactive << role.toInt();
        QCOMPARE(interactive.size(), 10);
        // "Class (file)" of each unnamed control, once each, with the places it was seen.
        QMap<QString, QStringList> unnamed;
        QMap<QString, int> seen;   // controls found in each place
        QString where;
        std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
            if (!item || !item->isVisible())
                return;
            if (QQmlContext *own = qmlContext(item)) {
                QQmlExpression expression(own, item, "[Accessible.role, Accessible.name, Accessible.ignored]");
                const QVariantList list = expression.evaluate().toList();
                if (!expression.hasError() && list.size() == 3 && interactive.contains(list.at(0).toInt())
                    && !list.at(2).toBool()) {
                    ++seen[where];
                    if (list.at(1).toString().trimmed().isEmpty()) {
                        const QString what = QString::fromLatin1(item->metaObject()->className()).section("_QML", 0, 0)
                                             + " (" + own->baseUrl().fileName() + ")";
                        if (!unnamed[what].contains(where))
                            unnamed[what] << where;
                    }
                }
            }
            for (QQuickItem *child : item->childItems())
                walk(child);
        };
        auto sweep = [&](const QString &place, QQuickWindow *in) {
            where = place;
            seen[place] = 0;
            walk(in->contentItem());   // its pop-ups too: the window's overlay is a child of contentItem
        };

        for (const char *view : {"chat", "today", "work", "night", "usage", "guide", "commands", "controls", "connections"}) {
            eval(QString("win.showView('%1')").arg(view));
            QTRY_COMPARE(window->property("view").toString(), QString(view));
            QTest::qWait(600);   // the kit pages read their commands
            sweep(view, window);
        }
        eval("win.showView('agents')");
        QTRY_VERIFY(kit.agentsView().value("agents").toList().size() > 0 && kit.agentSuggestions().size() > 0);
        QQuickItem *tab = nullptr;
        QTRY_VERIFY((tab = eval("viewLoader.item").value<QQuickItem *>()) != nullptr);
        QVERIFY(tab->property("macPlain").toBool());
        for (const char *mode : {"map", "cards", "list"}) {
            tab->setProperty("mode", mode);
            QTest::qWait(400);
            sweep(QString("agents %1").arg(mode), window);
            QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
            QTRY_VERIFY(tab->property("panelShown").toBool());
            QTest::qWait(400);
            sweep(QString("agents %1 + inspector").arg(mode), window);
            QVERIFY(QMetaObject::invokeMethod(tab, "toggleSuggestions"));
            QTRY_VERIFY(tab->property("suggestionsShown").toBool());
            QTest::qWait(400);
            sweep(QString("agents %1 + suggestions").arg(mode), window);
            QVERIFY(QMetaObject::invokeMethod(tab, "toggleSuggestions"));
            QTRY_VERIFY(!tab->property("suggestionsShown").toBool());
        }
        tab->setProperty("mode", "map");
        // The HUD look, with its agent panel and its suggestions
        QDir().mkpath(rig->paths.config);
        write(rig->paths.config + "/agents-view.json", "{\"theme\": \"hud\"}\n");
        kit.loadAgentsView();
        QTRY_COMPARE(kit.agentsTheme(), QString("hud"));
        QTRY_VERIFY(!tab->property("macPlain").toBool());
        QTest::qWait(400);
        sweep("agents HUD", window);
        QVERIFY(QMetaObject::invokeMethod(tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(tab->property("panelShown").toBool());
        QTest::qWait(400);
        sweep("agents HUD + panel", window);
        QVERIFY(QMetaObject::invokeMethod(tab, "closeTop"));
        QVERIFY(QMetaObject::invokeMethod(tab, "toggleSuggestions"));
        QTRY_VERIFY(tab->property("suggestionsShown").toBool());
        QTest::qWait(400);
        sweep("agents HUD + suggestions", window);
        QVERIFY(QMetaObject::invokeMethod(tab, "toggleSuggestions"));
        write(rig->paths.config + "/agents-view.json", "{\"theme\": \"plain\"}\n");
        kit.loadAgentsView();
        QTRY_COMPARE(kit.agentsTheme(), QString("plain"));

        // Every Settings tab
        QQuickWindow *settings = nullptr;
        eval("win.openSettings('general')");
        for (QWindow *w : QGuiApplication::topLevelWindows())
            if (w->objectName() == "settingsWindow")
                settings = qobject_cast<QQuickWindow *>(w);
        QVERIFY(settings);
        QTRY_VERIFY(settings->isVisible());
        QStringList tabIds;
        {
            QQmlExpression expression(qmlContext(settings), settings, "tabs.map(function (t) { return t.id })");
            tabIds = expression.evaluate().toStringList();
        }
        QCOMPARE(tabIds.size(), 8);
        for (const QString &tabId : tabIds) {
            eval(QString("win.openSettings('%1')").arg(tabId));
            QTRY_COMPARE(settings->property("tab").toString(), tabId);
            QTest::qWait(400);
            sweep("Settings › " + tabId, settings);
        }
        settings->close();

        // Controls in files outside this change's brief, named by the shell's owner after the merge
        // (each line: "Class (file)"). Remove an entry once that control has its name.
        const QStringList allowed = {
        };
        QStringList report;
        for (auto it = unnamed.cbegin(); it != unnamed.cend(); ++it)
            if (!allowed.contains(it.key()))
                report << it.key() + " in " + it.value().join(", ");
        QCOMPARE(seen.size(), 9 + 9 + 3 + 8);
        for (auto it = seen.cbegin(); it != seen.cend(); ++it)
            QVERIFY2(it.value() >= 3, qPrintable(it.key() + ": " + QString::number(it.value())));
        QVERIFY2(report.isEmpty(), qPrintable("unnamed: " + report.join("\n")));
        for (const QString &entry : allowed)
            QVERIFY2(unnamed.contains(entry), qPrintable(entry + " is named now: take it off the list"));

        eval("win.renderCloseOverlays()");
        qInstallMessageHandler(previous);
        problems.removeIf([](const QString &p) {
            return p.contains("Binding loop detected for property \"target\"") || p.contains("containerStyle");
        });
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // Work › Approved: what you approved and the PRs merged for you, newest first, from the audit log;
    // everything else in the log (notifications, asks, failures) left out, and a broken line skipped.
    void workApprovedHistoryFromTheAuditLog()
    {
        const QByteArray log =
            R"({"ts":"2026-12-08T13:31:08Z","event":"approve-asked","detail":"Send the invoice?"})" "\n"
            R"({"ts":"2026-12-08T13:31:13Z","event":"approve-yes","detail":"Schedule this LinkedIn post for Tue 15 Dec 12:30?"})" "\n"
            "not json\n"
            R"({"ts":"2026-12-08T13:40:00Z","event":"notify","detail":"approve-yes in a message"})" "\n"
            R"({"ts":"2026-12-08T13:47:15Z","event":"release-merge","detail":"Example-Org/site#514 merged into master as a merge commit 2d8a by sam, dev"})" "\n"
            R"({"ts":"2026-12-08T13:50:00Z","event":"approve-no","detail":"Delete the folder?"})" "\n";
        const QVariantList rows = Kit::parseApproved(log);
        QCOMPARE(rows.size(), 2);
        const QVariantMap merged = rows[0].toMap(), approved = rows[1].toMap();
        QCOMPARE(merged["kind"].toString(), QString("merged"));
        QCOMPARE(merged["title"].toString(), QString("site #514 merged into master"));
        QCOMPARE(merged["url"].toString(), QString("https://github.com/Example-Org/site/pull/514"));
        QCOMPARE(approved["kind"].toString(), QString("approved"));
        QCOMPARE(approved["title"].toString(), QString("Schedule this LinkedIn post for Tue 15 Dec 12:30?"));
        QCOMPARE(approved["ts"].toString(), QString("2026-12-08T13:31:13Z"));
        QCOMPARE(Kit::parseApproved(log, 1).size(), 1);
    }

    // A Markdown table in a reply on a Mac is a table: its header, alignments and rows,
    // a pipe inside code or escaped stays in its cell, and the rows don't run into one paragraph.
    void macReplyTablesAreTables()
    {
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData(R"(
            import QtQuick
            import "qrc:/chat/ChatText.js" as T
            QtObject {
                readonly property var b: T.blocks("How it works:\n\n| | Jessica | Filipe |\n|---|:---:|---:|\n| **Topics** | New `a|b` | Same " + String.fromCharCode(92) + "| now |\n| Voice | x\n\nAfter.")
                property var types: b.map(x => x.type)
                property string json: b[1].text
                property string html: T.tableHtml(b[1].text, { mono: "Menlo", codeSize: 12, codeBackground: "silver", link: "blue", line: "gray", headFill: "white" })
                property var notTable: T.blocks("a | b\nc | d").map(x => x.type)
            })", QUrl("qrc:/TableTest.qml"));
        QScopedPointer<QObject> object(component.create());
        QVERIFY2(object, qPrintable(component.errorString()));
        QCOMPARE(object->property("types").toStringList(), QStringList({"p", "table", "p"}));
        const QJsonObject t = QJsonDocument::fromJson(object->property("json").toString().toUtf8()).object();
        QCOMPARE(t["head"].toVariant().toStringList(), QStringList({"", "Jessica", "Filipe"}));
        QCOMPARE(t["align"].toVariant().toStringList(), QStringList({"left", "center", "right"}));
        QCOMPARE(t["rows"].toArray().size(), 2);
        QCOMPARE(t["rows"][0].toVariant().toStringList(), QStringList({"**Topics**", "New `a|b`", "Same | now"}));
        QCOMPARE(t["rows"][1].toVariant().toStringList(), QStringList({"Voice", "x", ""}));
        const QString html = object->property("html").toString();
        QVERIFY(html.startsWith("<table") && html.count("<tr>") == 3 && html.contains("font-weight:600\">Topics"));
        QCOMPARE(object->property("notTable").toStringList(), QStringList({"p"}));
    }

    // A step saved before steps had their object (older chats): an English label still
    // splits into verb and object; one in another language stays whole and plain.
    void macOlderStepsSplitOnlyInEnglish()
    {
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData(R"(
            import QtQuick
            import "qrc:/chat/ChatText.js" as T
            QtObject {
                property var out: [
                    T.splitStep("A ler src/x.css", undefined).join("|"),
                    T.splitStep("A pesquisar na web por “grid”", undefined).join("|"),
                    T.splitStep("A executar um comando: npm test", undefined).join("|"),
                    T.splitStep("Reading src/x.css", undefined).join("|"),
                    T.splitStep("Searching the web for “plans”", undefined).join("|"),
                    T.splitStep("Running a command: npm test", undefined).join("|"),
                    T.splitStep("Searching files…", undefined).join("|"),
                    T.splitStep("A ler src/x.css", "src/x.css").join("|"),
                    T.splitStep("Reading src/x.css", "src/x.css").join("|")
                ]
            })", QUrl("qrc:/OlderStepTest.qml"));
        QScopedPointer<QObject> object(component.create());
        QVERIFY2(object, qPrintable(component.errorString()));
        QCOMPARE(object->property("out").toStringList(),
                 QStringList({"A ler src/x.css|", "A pesquisar na web por “grid”|", "A executar um comando: npm test|",
                              "Reading|src/x.css", "Searching the web for|“plans”", "Running a command:|npm test",
                              "Searching files…|", "A ler|src/x.css", "Reading|src/x.css"}));
    }

    // Agents › List on a Mac: sessions and jobs as list rows (no old intro, no cards),
    // every action the old list had, a list page's background; the HUD keeps the old list.
    void macAgentsListIsAListPage()
    {
        auto rig = kitPagesRig();
        const KitPaths &paths = rig->paths;
        QDir().mkpath(paths.config);
        write(paths.config + "/agents.json",
              R"({"jarvis": {"title": "Jarvis"}, "site": {"title": "Website", "repo": "~/Work/site", "session": "abc"},)"
              R"( "docs": {"title": "Docs", "repo": "~/Work/docs"}})");
        QDir(paths.share).mkpath("jobs/1202-070000-a");
        write(paths.share + "/jobs/1202-070000-a/job.json",
              R"({"id": "1202-070000-a", "task": "Compare three desk lamps", "status": "done", "spoken": "The second one wins.",)"
              R"( "started": "2026-12-02T06:50:00", "finished": "2026-12-02T07:10:00"})");
        write(paths.share + "/jobs/1202-070000-a/result.md", "# Lamps\n\nThe second one.\n");
        const QString log = rig->dir.filePath("launched.log");
        for (const char *name : {"jarvis-agent", "jarvis-session"})
            script(paths.bin + "/" + name, QString("#!/bin/sh\necho \"%1 $*\" >> '%2'\n").arg(QString::fromLatin1(name), log));

        Backend backend(fakePaths(rig->dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(rig->paths);
        Theme theme(rig->dir.path());
        Translator translator(rig->dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
ApplicationWindow {
    width: 1120; height: 760; visible: true
    property var read: []
    AgentsView {
        objectName: "agents"
        anchors.fill: parent
        appTheme: theme
        onReadRequested: (title, markdown) => read = read.concat([title])
    }
}
)", QUrl("qrc:/MacAgentsListTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QObject *agents = window->findChild<QObject *>("agents");
        QVERIFY(agents);
        const auto texts = [&](QQuickItem *from) {
            QStringList found;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (!item->isVisible())
                    return;
                if (item->inherits("QQuickText"))
                    found << item->property("text").toString();
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(from);
            return found;
        };
        // What VoiceOver reads: an item's Accessible attached object (a child of the item) with
        // a name that starts so; pressing it is its pressAction.
        const auto attachedOf = [](QQuickItem *item) -> QObject * {
            for (QObject *child : item->children())
                if (QByteArray(child->metaObject()->className()).startsWith("QQuickAccessibleAttached"))
                    return child;
            return nullptr;
        };
        const auto accessible = [&](const QString &name) -> QObject * {
            std::function<QObject *(QQuickItem *)> walk = [&](QQuickItem *item) -> QObject * {
                if (!item->isVisible())
                    return nullptr;
                QObject *attached = attachedOf(item);
                if (attached && attached->property("name").toString().startsWith(name))
                    return attached;
                for (QQuickItem *child : item->childItems())
                    if (QObject *hit = walk(child))
                        return hit;
                return nullptr;
            };
            return walk(window->contentItem());
        };
        const auto press = [](QObject *attached) { QMetaObject::invokeMethod(attached, "pressAction"); };

        QTRY_VERIFY(kit.agentsViewLoaded());
        agents->setProperty("mode", "list");
        QTRY_VERIFY(texts(window->contentItem()).contains("Sessions"));
        const QStringList shown = texts(window->contentItem());
        QVERIFY(shown.contains("Jobs"));
        QVERIFY(shown.contains("Website"));
        QVERIFY(shown.contains("~/Work/docs · no session yet"));
        QVERIFY(shown.contains("Compare three desk lamps"));
        QVERIFY(shown.contains("Done Wed 2 Dec, 07:10 · The second one wins."));
        QVERIFY(!shown.join("\n").contains("Each agent is a Claude Code session"));   // the old intro
        QCOMPARE(agents->property("macBackground").value<QColor>(), QColor(theme.property("background").toString()));

        // Every action the old list had: open Jarvis, open an agent, read a job's report.
        QObject *jarvis = accessible("Jarvis, The main session");
        QVERIFY(jarvis);
        press(jarvis);
        QObject *site = accessible("Website, ~/Work/site");
        QVERIFY(site);
        press(site);
        QTRY_VERIFY(QString::fromUtf8(readFile(log)).contains("jarvis-session"));
        QTRY_VERIFY(QString::fromUtf8(readFile(log)).contains("jarvis-agent open site"));
        QObject *job = accessible("Compare three desk lamps");
        QVERIFY(job);
        press(job);
        QCOMPARE(window->property("read").toStringList(), QStringList({"Compare three desk lamps"}));

        // Map and Cards stay on the canvas; switched-off agents go to the end of their group.
        agents->setProperty("mode", "cards");
        QTRY_COMPARE(agents->property("macBackground").value<QColor>(), QColor(theme.property("canvas").toString()));
        QStringList order;
        for (const QVariant &a : agents->property("ordered").toList())
            order << a.toMap().value("state").toString();
        const int firstOff = order.indexOf("off");
        QVERIFY(firstOff >= 0);
        const QVariantList ordered = agents->property("ordered").toList();
        for (int i = firstOff + 1; i < ordered.size(); ++i)
            if (ordered.at(i).toMap().value("group") == ordered.at(firstOff).toMap().value("group"))
                QCOMPARE(ordered.at(i).toMap().value("state").toString(), QString("off"));

        qInstallMessageHandler(previous);
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // On Linux (isMac false) the kit pages keep their own look: no Mac page, no Mac toolbar items,
    // and the agent's panel is the pop-up. (The renders prove it pixel for pixel.)
    void linuxKitPagesKeepTheirLook()
    {
        auto rig = kitPagesRig();
        Backend backend(fakePaths(rig->dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(rig->paths);
        Theme theme(rig->dir.path());
        Translator translator(rig->dir.path() + "/language", ":/i18n");
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("mod", QStringLiteral("Ctrl+"));
        context->setContextProperty("isMac", false);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
ApplicationWindow {
    width: 1100; height: 760; visible: true
    TodayView { objectName: "today"; anchors.fill: parent; visible: false }
    WorkView { objectName: "work"; anchors.fill: parent; visible: false }
    NightView { objectName: "night"; anchors.fill: parent; visible: false }
    UsageView { objectName: "usage"; anchors.fill: parent; visible: false }
    AgentsView { objectName: "agents"; anchors.fill: parent; appTheme: theme }
}
)", QUrl("qrc:/LinuxPagesTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        for (const char *name : {"today", "work", "night", "usage"}) {
            QObject *page = window->findChild<QObject *>(name);
            QVERIFY2(page, name);
            QVERIFY2(!page->property("macLayout").toBool(), name);
            QVERIFY2(page->property("macContent").value<QObject *>() == nullptr, name);
            QVERIFY2(!page->property("macBackground").isValid(), name);
        }
        QCOMPARE(window->findChild<QObject *>("night")->property("title").toString(), QString("Night list"));
        QObject *agents = window->findChild<QObject *>("agents");
        QTRY_VERIFY(kit.agentsView().value("agents").toList().size() > 0);
        QVERIFY(!agents->property("macPlain").toBool());
        QVERIFY(agents->property("macToolbar").value<QObject *>() == nullptr);
        QVERIFY(QMetaObject::invokeMethod(agents, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(agents->findChild<QObject *>("agentPanel")->property("opened").toBool());
        QCOMPARE(agents->property("macInspector").toString(), QString(""));
    }


    void macSettingsWindowHoldsEveryControl()
    {
        MacKit mk;
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        const ModelsKit modelsStandIn = modelsKit(dir, modelsState({"codex"}));
        Models models(modelsStandIn.paths);
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("models", &models);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        QObject *window = loadMacSettingsShell(engine);
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(qobject_cast<QWindow *>(window)));
        QObject *settings = window->findChild<QObject *>("settingsWindow");
        QVERIFY(settings);
        auto open = [&](const QString &tab) { return QMetaObject::invokeMethod(settings, "open", Q_ARG(QVariant, tab)); };
        auto pane = [&]() -> QObject * {
            QObject *loader = settings->findChild<QObject *>("settingsPane");
            return loader ? loader->property("item").value<QObject *>() : nullptr;
        };

        // the eight tabs, in order
        QStringList tabs;
        for (const QVariant &t : settings->property("tabs").toList())
            tabs << t.toMap().value("id").toString();
        QCOMPARE(tabs, QStringList({"general", "voice", "island", "connections", "models", "agents", "shortcuts", "advanced"}));
        {
            // all of them fit across the window, at its narrowest too
            auto *settingsWindow = qobject_cast<QQuickWindow *>(settings);
            QVERIFY(settingsWindow);
            QQuickItem *row = settings->findChild<QQuickItem *>("settingsTabs");
            QVERIFY(row);
            QVERIFY(open("general"));
            QTRY_VERIFY(row->width() > 0 && row->width() <= settingsWindow->width() - 16);
            const int wide = settingsWindow->width();
            settingsWindow->setWidth(settingsWindow->minimumWidth());
            QTRY_VERIFY(row->width() <= settingsWindow->minimumWidth() - 16);
            QVERIFY(row->mapToScene(QPointF(0, 0)).x() >= 8);
            settingsWindow->setWidth(wide);
        }

        // every tab loads; the old names still reach their new homes
        for (const QString &tab : tabs) {
            QVERIFY(open(tab));
            QCOMPARE(settings->property("tab").toString(), tab);
            QTRY_VERIFY(pane() != nullptr);
            QCOMPARE(settings->property("title").toString().isEmpty(), false);
        }
        QVERIFY(open("controls"));
        QCOMPARE(settings->property("tab").toString(), QString("voice"));
        QVERIFY(open("routing"));
        QCOMPARE(settings->property("tab").toString(), QString("models"));
        QVERIFY(open("commands"));
        QCOMPARE(settings->property("tab").toString(), QString("shortcuts"));
        QVERIFY(open("guide"));
        QCOMPARE(window->property("calls").toStringList().last(), QString("view:guide"));

        // General: the old panel's controls (folder, language, reading aloud, the status rows)
        QVERIFY(open("general"));
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Working folder"));
        QVERIFY(itemTitled(pane(), "title", "Language"));
        QVERIFY(itemTitled(pane(), "title", "Read replies aloud"));
        QVERIFY(itemTitled(pane(), "title", "Claude Code"));
        QVERIFY(itemTitled(pane(), "title", "Chats are kept in"));

        // Voice: the Controls switches run jarvis-ctl as the menu bar does
        QVERIFY(open("voice"));
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Wake word"));
        QTRY_VERIFY(kit.status().value("voice").toBool());
        QVERIFY(QMetaObject::invokeMethod(itemTitled(pane(), "title", "Wake word"), "toggled", Q_ARG(bool, true)));
        QTRY_VERIFY(readFile(mk.log).contains("ctl set wake on"));
        QVERIFY(itemTitled(pane(), "title", "Voice replies"));
        QVERIFY(itemTitled(pane(), "title", "Task nudges"));
        QVERIFY(open("island"));
#ifdef Q_OS_MACOS
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Rings behind the windows"));
#else
        // the Mac look on Linux: the HUD's live background, and the kit's animation setting
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Theme mode"));
        QVERIFY(pane()->findChild<QObject *>("motionControl"));
#endif
        QVERIFY(open("advanced"));
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Hand gestures"));
        QVERIFY(QMetaObject::invokeMethod(itemTitled(pane(), "title", "Battery saver"), "toggled", Q_ARG(bool, false)));
        QTRY_VERIFY(readFile(mk.log).contains("ctl set saver off"));
        QVERIFY(QMetaObject::invokeMethod(itemTitled(pane(), "text", "Open Guide"), "clicked"));
        QCOMPARE(window->property("calls").toStringList().last(), QString("view:guide"));

        // Agents: the drawer's switches and each agent's on/off
        QVERIFY(open("agents"));
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Metrics review"));
        QVERIFY(QMetaObject::invokeMethod(itemTitled(pane(), "title", "End-of-day wrap"), "toggled", Q_ARG(bool, true)));
        QTRY_VERIFY(readFile(mk.log).contains("agents enable eod"));
        QVERIFY(QMetaObject::invokeMethod(itemTitled(pane(), "title", "Improvements go ahead"), "toggled", Q_ARG(bool, true)));
        QTRY_VERIFY(readFile(mk.log).contains("agents settings improvements on"));

        // Shortcuts: the keys, then the commands: one puts itself in the message box
        QVERIFY(open("shortcuts"));
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "/review-pr"));
        QVERIFY(itemTitled(pane(), "title", "Search or Run a Command"));
        QVERIFY(QMetaObject::invokeMethod(itemTitled(pane(), "title", "/review-pr"), "clicked"));
        QCOMPARE(window->property("calls").toStringList().last(), QString("prompt:/review-pr "));

        // Connections: Claude, the services and Add Server…
        QVERIFY(open("connections"));
        QTRY_VERIFY(pane() && itemTitled(pane(), "title", "Claude"));
        QVERIFY(itemTitled(pane(), "text", "Add Server…"));

        qInstallMessageHandler(previous);
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    void macPaletteRunsAgentsCommandsAndSettings()
    {
        MacKit mk;
        QTemporaryDir dir;
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Kit kit(mk.paths);
        Connections connections(connectionPaths(dir));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });

        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        QObject *window = loadMacSettingsShell(engine);
        QVERIFY(window);
        QObject *palette = window->findChild<QObject *>("palette");
        QVERIFY(palette);

        // the sidebar's own filter is put back: the palette never leaves its words there
        backend.setSearchQuery("standup");
        QVERIFY(QMetaObject::invokeMethod(palette, "open"));
        QTRY_VERIFY(palette->property("opened").toBool());
        QTRY_VERIFY(kit.agentsViewLoaded());
        auto search = [&](const QString &text) { QMetaObject::invokeMethod(palette, "search", Q_ARG(QVariant, text)); };
        auto rowIndex = [&](const QString &title) {
            const QVariantList list = palette->property("rows").toList();
            for (int i = 0; i < list.size(); ++i)
                if (list.at(i).toMap().value("title").toString() == title)
                    return i;
            return -1;
        };
        auto headers = [&]() {
            QStringList out;
            for (const QVariant &r : palette->property("rows").toList())
                if (r.toMap().contains("header"))
                    out << r.toMap().value("header").toString();
            return out;
        };
        QCOMPARE(backend.searchQuery(), QString("standup"));

        // nothing typed: views, window commands, chats and Settings; no agents or slash commands yet
        QVERIFY(headers().contains("Go to"));
        QVERIFY(headers().contains("Commands"));
        QVERIFY(!headers().contains("Agents"));
        QVERIFY(rowIndex("/review-pr") < 0);

        // an agent by name: Run Now (↩ and ⌘↩), its other actions only when asked for
        search("metrics");
        QVERIFY(rowIndex("Run Metrics review Now") >= 0);
        QVERIFY(rowIndex("Talk to Metrics review") < 0);
        search("metrics talk");
        const int talk = rowIndex("Talk to Metrics review");
        QVERIFY(talk >= 0);
        QVERIFY(QMetaObject::invokeMethod(palette, "activateAlternate", Q_ARG(QVariant, talk)));
        QTRY_VERIFY(readFile(mk.log).contains("agents run metrics"));
        QVERIFY(!readFile(mk.log).contains("agents talk"));
        QCOMPARE(backend.searchQuery(), QString("standup"));   // closed: given back
        search("end of day");
        QVERIFY(rowIndex("Switch End-of-day wrap On") < 0);    // the words are only its name
        search("end of day on");
        QVERIFY(rowIndex("Switch End-of-day wrap On") >= 0);
        search("suggestions");
        QVERIFY(rowIndex("Get Suggestions") >= 0);

        // the match is in Semibold
        search("review");
        QVariant marked;
        QMetaObject::invokeMethod(palette, "highlighted", Q_RETURN_ARG(QVariant, marked), Q_ARG(QVariant, QString("A <review>")));
        QCOMPARE(marked.toString(), QString("A &lt;<b>review</b>&gt;"));

        // slash commands and skills, in the message box
        search("/rev");
        const int command = rowIndex("/review-pr");
        QVERIFY(command >= 0);
        QVERIFY(QMetaObject::invokeMethod(palette, "activate", Q_ARG(QVariant, command)));
        QCOMPARE(window->property("calls").toStringList().last(), QString("prompt:/review-pr "));

        // every Settings tab by name
        for (const auto &[words, title, call] : std::vector<std::tuple<QString, QString, QString>>{
#ifdef Q_OS_MACOS
                 {"island", "Island Settings", "settings:island"},
#else
                 {"hud", "HUD and Animation Settings", "settings:island"},   // the Mac look on Linux: no island
#endif
                 {"agents settings", "Agents Settings", "settings:agents"},
                 {"grok", "Models Settings", "settings:models"}, {"ollama", "Models Settings", "settings:models"},
                 {"advanced", "Advanced Settings", "settings:advanced"}, {"language", "General Settings", "settings:general"}}) {
            search(words);
            const int i = rowIndex(title);
            QVERIFY2(i >= 0, qPrintable(title));
            QVERIFY(QMetaObject::invokeMethod(palette, "activate", Q_ARG(QVariant, i)));
            QCOMPARE(window->property("calls").toStringList().last(), call);
        }

        // nothing matches: only the last rows, the words as a question for Jarvis (as in the default look)
        search("zzqx nothing");
        QCOMPARE(headers(), QStringList({"Ask"}));
        QVERIFY(rowIndex("Ask Jarvis: “zzqx nothing”") >= 0);

        qInstallMessageHandler(previous);
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    // ---- Connections ----

    void mcpListIsRead()
    {
        const QVariantList list = Connections::parseMcpList(QString::fromUtf8(
            "Checking MCP server health…\n\n"
            "claude.ai Gmail: https://gmailmcp.googleapis.com/mcp/v1 - ✔ Connected\n"
            "claude.ai Notion: https://mcp.notion.com/mcp - ! Needs authentication\n"
            "hub: https://hub.example.com/api/mcp (HTTP) - ✔ Connected\n"
            "files: npx -y @scope/files-server - with - dashes - ✗ Failed to connect\n"));
        QCOMPARE(list.size(), 4);
        QCOMPARE(list[0].toMap().value("name").toString(), QString("claude.ai Gmail"));
        QCOMPARE(list[0].toMap().value("status").toString(), QString("ok"));
        QCOMPARE(list[1].toMap().value("status").toString(), QString("auth"));
        QCOMPARE(list[2].toMap().value("target").toString(), QString("https://hub.example.com/api/mcp"));
        QCOMPARE(list[3].toMap().value("status").toString(), QString("failed"));
        QCOMPARE(list[3].toMap().value("target").toString(), QString("npx -y @scope/files-server - with - dashes"));
    }

    void signInsAreReadFromTheTools()
    {
        QCOMPARE(Connections::parseGhAccount("github.com\n  ✓ Logged in to github.com account octo-cat (keyring)\n"),
                 QString("octo-cat"));
        QCOMPARE(Connections::findCode("! One-time code (F91F-CC28) copied to clipboard\n"), QString("F91F-CC28"));
        const QString vercel = "\x1b[90m>\x1b[39m \r\n  Visit \x1b[1mhttps://vercel.com/oauth/device?user_code=GZXG-FRFZ\x1b[22m\r\n";
        QCOMPARE(Connections::findUrl(vercel), QString("https://vercel.com/oauth/device?user_code=GZXG-FRFZ"));
        QCOMPARE(Connections::findCode(vercel), QString("GZXG-FRFZ"));
    }

    void mcpServersAreAddedWithFixedArguments()
    {
        QCOMPARE(Connections::addArguments("docs", "https://example.com/mcp", "user"),
                 QStringList({"mcp", "add", "--scope", "user", "--transport", "http", "docs", "https://example.com/mcp"}));
        QCOMPARE(Connections::addArguments("old", "https://example.com/sse", "local").at(5), QString("sse"));
        QCOMPARE(Connections::addArguments("files", "npx -y \"@scope/files server\" ~/Docs; rm -rf ~", "user"),
                 QStringList({"mcp", "add", "--scope", "user", "files", "--", "npx", "-y", "@scope/files server",
                              "~/Docs;", "rm", "-rf", "~"}));  // one argument each, no shell
        QVERIFY(Connections::addArguments("bad name", "https://example.com", "user").isEmpty());
        QVERIFY(Connections::addArguments("-x", "https://example.com", "user").isEmpty());
        QVERIFY(Connections::addArguments("hub", "https://example.com", "user").isEmpty());
        QVERIFY(Connections::addArguments("docs", "   ", "user").isEmpty());
        QVERIFY(Connections::addArguments("docs", "https://example.com", "project").isEmpty());
    }

    void secretsAreKeptTheKitsWay()
    {
        const QString before = "# comment\nJARVIS_VERCEL_TOKEN=abc\nexport JARVIS_HUB_TOKEN=old\nJARVIS_HUB_TOKEN=older\n";
        const QString after = Connections::upsertSecrets(before, {{"JARVIS_HUB_TOKEN", "new"}, {"JARVIS_HUB_MCP_URL", "https://h/mcp"}});
        QCOMPARE(after, QString("# comment\nJARVIS_VERCEL_TOKEN=abc\nJARVIS_HUB_TOKEN=new\n#JARVIS_HUB_TOKEN=older\n"
                                "JARVIS_HUB_MCP_URL=https://h/mcp\n"));
        QCOMPARE(Connections::upsertSecrets("", {{"A", "1"}}), QString("A=1\n"));
    }

    void mcpScopesComeFromClaudesConfig()
    {
        const QByteArray json = R"({"mcpServers":{"hub":{},"docs":{}},"projects":{"/w/app":{"mcpServers":{"docs":{},"db":{}}}}})";
        const auto where = Connections::scopes(json, "/w/app/", R"({"mcpServers":{"shared":{}}})");
        QCOMPARE(where.value("hub"), QString("user"));
        QCOMPARE(where.value("docs"), QString("local"));
        QCOMPARE(where.value("db"), QString("local"));
        QCOMPARE(where.value("shared"), QString("project"));
        QVERIFY(Connections::scopes(json, "/elsewhere", {}).value("db").isEmpty());
    }

    void connectionsShowWhatWorks()
    {
        QTemporaryDir dir;
        ConnectionPaths paths = connectionPaths(dir);
        script(paths.claude, QString::fromUtf8(
            "#!/bin/sh\necho \"$*\" >> '%1'\n"
            "[ \"$2\" = list ] && printf 'Checking MCP server health…\\n\\n"
            "claude.ai Gmail: https://g/mcp - ✔ Connected\\n"
            "claude.ai Google Calendar: https://c/mcp - ! Needs authentication\\n"
            "files: npx files - ✔ Connected\\n'\nexit 0\n").arg(dir.filePath("claude.log")));
        script(paths.gh, "#!/bin/sh\necho '  ✓ Logged in to github.com account octo (keyring)'\n");
        script(paths.vercel, "#!/bin/sh\necho 'Error: not logged in' >&2\nexit 1\n");
        write(paths.claudeJson, R"({"mcpServers":{"files":{"command":"npx"}}})");
        Connections c(paths);
        c.refresh();
        QTRY_VERIFY(!c.checking());
        QHash<QString, QVariantMap> byId;
        for (const auto &s : c.services())
            byId.insert(s.toMap().value("id").toString(), s.toMap());
        QCOMPARE(byId.value("gmail").value("state").toString(), QString("ok"));
        QCOMPARE(byId.value("calendar").value("state").toString(), QString("attention"));
        QCOMPARE(byId.value("github").value("detail").toString(), QString("Signed in as octo"));
        QCOMPARE(byId.value("vercel").value("state").toString(), QString("off"));
        QCOMPARE(byId.value("hub").value("state").toString(), QString("off"));
        QVERIFY(!byId.contains("discord"));  // no unit installed
        QVERIFY(!byId.contains("supabase"));
        QCOMPARE(c.servers().size(), 1);
        QCOMPARE(c.servers().first().toMap().value("scope").toString(), QString("user"));

        c.removeServer("files", "user");
        QTRY_VERIFY(readFile(dir.filePath("claude.log")).contains("mcp remove files --scope user"));
        QTRY_VERIFY(!c.working());
        QVERIFY(c.addServer("docs", "https://example.com/mcp", false));
        QTRY_VERIFY(readFile(dir.filePath("claude.log")).contains("mcp add --scope user --transport http docs https://example.com/mcp"));
        QTRY_VERIFY(!c.working());
        QVERIFY(!c.addServer("no good", "x", false));
    }

    void theHubTokenIsKeptPrivately()
    {
        QTemporaryDir dir;
        ConnectionPaths paths = connectionPaths(dir);
        script(paths.claude, QString("#!/bin/sh\nfor a in \"$@\"; do echo \"[$a]\" >> '%1'; done\n").arg(dir.filePath("claude.log")));
        write(paths.claudeJson, "{}");
        Connections c(paths);
        c.refresh();
        QVERIFY(!c.hasHubToken());
        QVERIFY(!c.connectHub("ftp://nope", "t", ""));
        QVERIFY(!c.connectHub("https://hub.example.com/api/mcp", "has space", ""));
        QVERIFY(c.connectHub("https://hub.example.com/api/mcp", "s3cret-token", "sam@example.com"));
        QTRY_VERIFY(readFile(dir.filePath("claude.log")).contains("[--header]\n[Authorization: Bearer s3cret-token]"));
        QVERIFY(readFile(dir.filePath("claude.log")).contains("[hub]\n[https://hub.example.com/api/mcp]"));
        QVERIFY(readFile(dir.filePath("claude.log")).contains("[x-emily-user-email: sam@example.com]"));
        QVERIFY(readFile(paths.secretsFile).contains("JARVIS_HUB_TOKEN=s3cret-token\n"));
        QCOMPARE(QFileInfo(paths.secretsFile).permissions() & (QFile::ReadGroup | QFile::ReadOther | QFile::WriteGroup
                                                               | QFile::WriteOther), QFileDevice::Permissions());
        QTRY_VERIFY(!c.working());
        QVERIFY(c.hasHubToken());
        // Nothing the window reads carries the token.
        const QString shown = QJsonDocument::fromVariant(QVariantList{c.services(), c.servers(), c.hubUrl(), c.hubEmail()}).toJson();
        QVERIFY(!shown.contains("s3cret"));
        // Empty keeps the kept token.
        QFile::remove(dir.filePath("claude.log"));
        QVERIFY(c.connectHub("https://hub.example.com/api/mcp", "", ""));
        QTRY_VERIFY(readFile(dir.filePath("claude.log")).contains("[Authorization: Bearer s3cret-token]"));
    }

    // ---- Agent templates: New Agent offers the kit's ready-made agents (jarvis-routine templates) ----

    void agentTemplatesComeFromJarvisRoutine()
    {
        QTemporaryDir dir;
        const KitPaths paths = kitPaths(dir);
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agents", QString("#!/bin/sh\necho \"[$1]\" >> '%1'\n"
                                                     "[ \"$1\" = list ] && echo '{\"agents\": [], \"groups\": []}'\nexit 0\n")
                                                 .arg(dir.filePath("agents.log")));
        Kit kit(paths);
        QSignalSpy switched(&kit, &Kit::agentTemplateSwitched);
        // Without jarvis-routine (Omarchy without Jarvis for Mac, or an older kit): no templates, nothing asked.
        QVERIFY(!kit.hasAgentTemplates());
        kit.loadAgentTemplates();
        kit.agentTemplateOn("slack-to-tasks", "", "");
        QTest::qWait(100);
        QVERIFY(!kit.agentTemplatesLoaded());
        QVERIFY(kit.agentTemplates().isEmpty());
        QCOMPARE(kit.agentTemplateBusy(), QString());
        QCOMPARE(switched.count(), 0);

        // With it: what `jarvis-routine templates --json` lists, in its order.
        const QString log = templatesKit(dir, paths);
        QVERIFY(kit.hasAgentTemplates());
        kit.loadAgentTemplates();
        QTRY_VERIFY(kit.agentTemplatesLoaded());
        QVERIFY(kit.agentTemplatesError().isEmpty());
        QCOMPARE(kit.agentTemplates().size(), 4);
        QCOMPARE(kit.agentTemplateCategories().size(), 3);
        QCOMPARE(kit.agentTemplates().first().toMap().value("name").toString(), QString("Slack to tasks"));
        QCOMPARE(kit.agentTemplates().at(1).toMap().value("state").toString(), QString("on"));
        QCOMPARE(readFile(log), QByteArray("[templates][--json]\n"));
        // In Portuguese where the window is.
        kit.loadAgentTemplates("pt");
        QTRY_VERIFY(readFile(log).contains("[templates][--json][--lang][pt]\n"));

        // Switching one on: one fixed command, with the time asked for. Then what is on is read
        // again, the Agents page reads its agents again, and one line says what is on and when.
        QSignalSpy said(&kit, &Kit::done);
        QSignalSpy problems(&kit, &Kit::problem);
        QFile::remove(log);
        kit.agentTemplateOn("inbox-digest", " 16:45 ", "");
        QCOMPARE(kit.agentTemplateBusy(), QString("inbox-digest"));
        kit.agentTemplateOn("slack-to-tasks", "", "");   // one at a time: this one isn't run
        QTRY_COMPARE(switched.count(), 1);
        QCOMPARE(kit.agentTemplateBusy(), QString());
        QCOMPARE(switched.first().at(0).toString(), QString("inbox-digest"));
        QCOMPARE(switched.first().at(1).toBool(), true);
        QCOMPARE(said.count(), 1);
        QCOMPARE(said.first().first().toString(), QString::fromUtf8("Inbox digest is on · Weekdays at 16:45"));
        QCOMPARE(QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts),
                 (QStringList{"[add][--template][inbox-digest][--no-check][--at][16:45]", "[templates][--json]"}));
        QCOMPARE(kit.agentTemplates().at(2).toMap().value("key").toString(), QString("inbox-digest"));
        QCOMPARE(kit.agentTemplates().at(2).toMap().value("state").toString(), QString("on"));
        QTRY_VERIFY(readFile(dir.filePath("agents.log")).contains("[list]"));

        // A folder goes as --watch. What jarvis-routine says when it won't is passed on as it is,
        // and nothing is announced.
        QFile::remove(log);
        kit.agentTemplateOn("folder-summary", "", " /srv/demo/nowhere ");
        QTRY_COMPARE(switched.count(), 2);
        QCOMPARE(switched.last().at(0).toString(), QString("folder-summary"));
        QCOMPARE(switched.last().at(1).toBool(), false);
        QCOMPARE(switched.last().at(2).toString(),
                 QString("I can't find that folder (/srv/demo/nowhere). Give the full path, like ~/Documents/Contracts."));
        QCOMPARE(readFile(log), QByteArray("[add][--template][folder-summary][--no-check][--watch][/srv/demo/nowhere]\n"));
        QCOMPARE(kit.agentTemplateBusy(), QString());
        QCOMPARE(said.count(), 1);
        QCOMPARE(problems.count(), 0);

        // Only a template's key reaches the command line.
        QFile::remove(log);
        for (const QString &bad : {QString("../x"), QString("Slack To Tasks"), QString("--help"), QString("-x"), QString()})
            kit.agentTemplateOn(bad, "09:00", "");
        QTest::qWait(150);
        QVERIFY(!QFile::exists(log));
        QCOMPARE(switched.count(), 2);

        // Portuguese: its name and its "when" are kept in Portuguese.
        kit.agentTemplateOn("slack-to-tasks", "", "", "pt");
        QTRY_COMPARE(switched.count(), 3);
        QVERIFY(readFile(log).startsWith("[add][--template][slack-to-tasks][--no-check][--lang][pt]\n"));
        QVERIFY(readFile(log).contains("[templates][--json][--lang][pt]\n"));

        // Made theirs: a name, notes for its job, weekends. Each is one argument, as typed but
        // for the spaces around it; notes may run over lines.
        QFile::remove(log);
        kit.agentTemplateSet("email-replier", {{"at", "07:30"}, {"weekends", true}, {"name", "  Morning   replies "},
                                               {"note", " Only clients.\nLead with money. "}}, "");
        QTRY_COMPARE(switched.count(), 4);
        QCOMPARE(readFile(log), QByteArray("[add][--template][email-replier][--no-check][--at][07:30][--weekends][--name][Morning replies]"
                                           "[--note][Only clients.\nLead with money.]\n[templates][--json]\n"));
        // Notes given and empty take the notes away; with no "note" nothing is said of them.
        QFile::remove(log);
        kit.agentTemplateSet("email-replier", {{"note", ""}}, "");
        QTRY_COMPARE(switched.count(), 5);
        QVERIFY(readFile(log).startsWith("[add][--template][email-replier][--no-check][--note][]\n"));
        // As long as the kit keeps: a name of 60 characters, notes of 600. Words that look like
        // options are still the name and the notes.
        QFile::remove(log);
        kit.agentTemplateSet("email-replier", {{"name", QString("--weekends ") + QString(80, 'n')}, {"note", QString("--at 03:00 ") + QString(700, 'x')}}, "");
        QTRY_COMPARE(switched.count(), 6);
        QVERIFY(readFile(log).startsWith(QByteArray("[add][--template][email-replier][--no-check][--name][--weekends ") + QByteArray(49, 'n')
                                         + "][--note][--at 03:00 " + QByteArray(589, 'x') + "]\n"));

        // A jarvis-routine from before templates prints its help: said so, in words to act on.
        script(paths.bin + "/jarvis-routine", "#!/bin/sh\necho 'usage: jarvis-routine add|list|run|rm'\nexit 1\n");
        kit.loadAgentTemplates();
        QTRY_VERIFY(!kit.agentTemplatesError().isEmpty());
        QVERIFY(kit.agentTemplatesError().contains("update it"));
        QVERIFY(kit.agentTemplates().isEmpty());
        QVERIFY(kit.agentTemplateCategories().isEmpty());
    }

    void newAgentOffersTheKitsTemplates()
    {
        auto rig = agentsTab(agentsTabSuggestions());
        QVERIFY(rig);
        const TemplatesShell shell = templatesShell(rig->engine.get(), rig->dir);
        QVERIFY(shell.win && shell.connections);
        QQuickWindow *window = rig->window;
        QObject *picker = rig->tab->findChild<QObject *>("agentTemplates");
        QVERIFY(picker);
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        const auto calls = [&] { return shell.win->property("calls").toStringList(); };
        const auto row = [&](const char *key) { return itemsNamed(window, QString("template-") + key).value(0); };
        const auto textOf = [&](const char *name, QQuickItem *under) {
            const auto found = itemsNamed(window, name, under);
            return found.isEmpty() ? QString() : found.first()->property("text").toString();
        };
        const auto shownTexts = [&] {
            QStringList all;
            for (QQuickItem *text : rig->visibleTexts())
                all << text->property("text").toString();
            return all;
        };

        // Without jarvis-routine (Omarchy without Jarvis for Mac): New Agent asks in the chat, as before.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QCOMPARE(calls(), QStringList{"prompt:Make me a new scheduled agent that "});
        QVERIFY(!picker->property("opened").toBool());

        // With it: the kit's templates, by category, each with its line, when it runs and what it needs.
        const QString log = templatesKit(rig->dir, kitPaths(rig->dir));
        write(rig->dir.filePath("after-inbox-digest.json"),
              agentTemplatesJson({{"slack-to-tasks", {"Weekdays at 09:00, 13:00 and 17:00", {"09:00", "13:00", "17:00"}}},
                                  {"inbox-digest", {"Weekdays at 16:45", {"16:45"}}}}));
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QTRY_VERIFY(row("slack-to-tasks"));
        QTest::qWait(250);   // the pop-up has faded in
        QCOMPARE(calls().size(), 1);   // nothing more went to the chat
        QCOMPARE(readFile(log), QByteArray("[templates][--json]\n"));
        const QStringList texts = shownTexts();
        for (const char *expected : {"New Agent", "Tasks", "Email", "Files and code", "Slack to tasks",
                                     "Turns what people ask of you in Slack into tasks.", "Email replier", "Inbox digest",
                                     "Folder summary", "Describe Your Own…", "Done"})
            QVERIFY2(texts.contains(QString::fromUtf8(expected)), expected);
        QVERIFY(row("email-replier") && row("inbox-digest") && row("folder-summary"));
        const auto top = [&](const char *key) { return row(key)->mapToScene(QPointF(0, 0)).y(); };
        QVERIFY(top("slack-to-tasks") < top("email-replier"));
        QVERIFY(top("email-replier") < top("inbox-digest"));
        QVERIFY(top("inbox-digest") < top("folder-summary"));
        // What is on says On and has no button; what is off has the one button.
        QCOMPARE(itemsNamed(window, "templateOn", row("email-replier")).size(), 1);
        QVERIFY(itemsNamed(window, "templateSwitchOn", row("email-replier")).isEmpty());
        QVERIFY(itemsNamed(window, "templateOn", row("slack-to-tasks")).isEmpty());
        QCOMPARE(itemsNamed(window, "templateSwitchOn", row("slack-to-tasks")).size(), 1);
        // Slack isn't connected: the template says so, with the way to Connections. Gmail is: no note.
        QTRY_COMPARE(textOf("templateNeeds", row("slack-to-tasks")), QString("Needs Slack: connect it in Connections"));
        QCOMPARE(itemsNamed(window, "templateConnect", row("slack-to-tasks")).size(), 1);
        QCOMPARE(textOf("templateWhen", row("slack-to-tasks")), QString("Weekdays at 09:00, 13:00 and 17:00"));
        QVERIFY(itemsNamed(window, "templateNeeds", row("email-replier")).isEmpty());
        QCOMPARE(textOf("templateWhen", row("email-replier")), QString::fromUtf8("Weekdays at 08:00 and 14:00 · Needs Gmail"));
        QVERIFY(itemsNamed(window, "templateNeeds", row("folder-summary")).isEmpty());

        // A click in the picker stays in the picker: nothing on the page under it is picked or
        // opened, and the keys still go to the picker afterwards.
        const QRectF sheet = bodyOf(window)->mapRectToScene(QRectF(0, 0, bodyOf(window)->width(), bodyOf(window)->height()));
        for (qreal y = sheet.top() + 6; y < sheet.bottom() - 6; y += 28) {
            QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, QPointF(sheet.center().x(), y).toPoint());
            QTest::qWait(20);
        }
        QVERIFY(picker->property("opened").toBool());
        QCOMPARE(rig->tab->property("currentId").toString(), QString());
        QVERIFY(!rig->eval("panel.opened").toBool());
        QCOMPARE(calls().size(), 1);
        QCOMPARE(readFile(log), QByteArray("[templates][--json]\n"));
        picker->setProperty("openKey", "");
        picker->setProperty("currentKey", "");

        // The keys: Down picks the first template, Return switches it on, at its own times.
        QSignalSpy said(rig->kit.get(), &Kit::done);
        const int listsBefore = readFile(rig->log).count("[list]");
        QFile::remove(log);
        QTest::keyClick(window, Qt::Key_Down);
        QCOMPARE(picker->property("currentKey").toString(), QString("slack-to-tasks"));
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(said.count(), 1);
        QCOMPARE(said.first().first().toString(), QString::fromUtf8("Slack to tasks is on · Weekdays at 09:00, 13:00 and 17:00"));
        QCOMPARE(QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts),
                 (QStringList{"[add][--template][slack-to-tasks][--no-check]", "[templates][--json]"}));
        // It shows as on, the picker stays for the next one, and the Agents page reads its agents again.
        QTRY_COMPARE(itemsNamed(window, "templateOn", row("slack-to-tasks")).size(), 1);
        QVERIFY(itemsNamed(window, "templateSwitchOn", row("slack-to-tasks")).isEmpty());
        QVERIFY(picker->property("opened").toBool());
        QTRY_VERIFY(readFile(rig->log).count("[list]") > listsBefore);

        // The time first: a click on a template shows its details, with its time to change.
        QFile::remove(log);
        clickOn(window, itemsNamed(window, "templateWhen", row("inbox-digest")).value(0));
        QTRY_COMPARE(itemsNamed(window, "templateTime", row("inbox-digest")).size(), 1);
        QQuickItem *time = itemsNamed(window, "templateTime", row("inbox-digest")).first();
        QCOMPARE(time->property("text").toString(), QString("17:00"));
        QVERIFY(shownTexts().contains("What Inbox digest does, in a few lines."));
        QVERIFY(shownTexts().contains("Inbox digest never sends, posts, pays or deletes without asking."));
        time->setProperty("text", "16:45");
        clickOn(window, itemsNamed(window, "templateSwitchOn", row("inbox-digest")).value(0));
        QTRY_COMPARE(said.count(), 2);
        QCOMPARE(said.last().first().toString(), QString::fromUtf8("Inbox digest is on · Weekdays at 16:45"));
        QCOMPARE(QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts).value(0),
                 QString("[add][--template][inbox-digest][--no-check][--at][16:45]"));
        QTRY_COMPARE(itemsNamed(window, "templateOn", row("inbox-digest")).size(), 1);
        QCOMPARE(textOf("templateWhen", row("inbox-digest")), QString::fromUtf8("Weekdays at 16:45 · Needs Gmail"));

        // One that watches a folder asks for the folder before anything runs. What jarvis-routine
        // says when it won't is shown on the template, and nothing is announced.
        QFile::remove(log);
        clickOn(window, itemsNamed(window, "templateSwitchOn", row("folder-summary")).value(0));
        QTRY_COMPARE(textOf("templateFailure", row("folder-summary")), QString("Say which folder it watches first."));
        QVERIFY(!QFile::exists(log));
        QTRY_COMPARE(itemsNamed(window, "templateFolder", row("folder-summary")).size(), 1);
        itemsNamed(window, "templateFolder", row("folder-summary")).first()->setProperty("text", "/srv/demo/nowhere");
        clickOn(window, itemsNamed(window, "templateSwitchOn", row("folder-summary")).value(0));
        QTRY_COMPARE(textOf("templateFailure", row("folder-summary")),
                     QString("I can't find that folder (/srv/demo/nowhere). Give the full path, like ~/Documents/Contracts."));
        QCOMPARE(readFile(log), QByteArray("[add][--template][folder-summary][--no-check][--watch][/srv/demo/nowhere]\n"));
        QCOMPARE(said.count(), 2);
        QCOMPARE(itemsNamed(window, "templateSwitchOn", row("folder-summary")).size(), 1);   // still off

        // Esc closes it. The way to Connections closes it and opens that view.
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!picker->property("opened").toBool());
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        // (the email replier and the two just switched on are on; the folder one is not)
        QTRY_VERIFY(row("slack-to-tasks") && itemsNamed(window, "templateOn").size() == 3);
        QTest::qWait(250);
        clickOn(window, itemsNamed(window, "templateConnect", row("slack-to-tasks")).value(0));
        QTRY_VERIFY(!picker->property("opened").toBool());
        QCOMPARE(calls().last(), QString("view:connections"));
        // The agents view's own Esc (Main.qml's shortcut) closes it too.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QVariant closed;
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "closeTop", Q_RETURN_ARG(QVariant, closed)));
        QVERIFY(closed.toBool());
        QTRY_VERIFY(!picker->property("opened").toBool());

        // Describe Your Own…: the chat prompt New Agent always opened.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QTRY_VERIFY(!itemsNamed(window, "templatesDescribe").isEmpty());
        QTest::qWait(250);
        const int before = calls().size();
        clickOn(window, itemsNamed(window, "templatesDescribe").value(0));
        QTRY_VERIFY(!picker->property("opened").toBool());
        QCOMPARE(calls().size(), before + 1);
        QCOMPARE(calls().last(), QString("prompt:Make me a new scheduled agent that "));

        // A kit whose jarvis-routine can't list them: said in the picker, with Describe Your Own… still there.
        script(kitPaths(rig->dir).bin + "/jarvis-routine", "#!/bin/sh\necho 'usage: jarvis-routine add|list|run|rm'\nexit 1\n");
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QTRY_VERIFY(textOf("templatesError", nullptr).contains("Couldn't read the agent templates"));
        QVERIFY(!row("slack-to-tasks"));
        QCOMPARE(itemsNamed(window, "templatesDescribe").size(), 1);
    }

    void newAgentTemplatesInPortuguese()
    {
        auto rig = agentsTab(agentsTabSuggestions(), QSize(1100, 760), "pt");
        QVERIFY(rig);
        const TemplatesShell shell = templatesShell(rig->engine.get(), rig->dir);
        QVERIFY(shell.win && shell.connections);
        const QString log = templatesKit(rig->dir, kitPaths(rig->dir));
        QObject *picker = rig->tab->findChild<QObject *>("agentTemplates");
        QVERIFY(picker);
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        // The kit is asked for its Portuguese, and the picker's own words are Portuguese.
        QTRY_COMPARE(readFile(log), QByteArray("[templates][--json][--lang][pt]\n"));
        QTRY_VERIFY(!itemsNamed(rig->window, "template-slack-to-tasks").isEmpty());
        QQuickItem *slack = itemsNamed(rig->window, "template-slack-to-tasks").first();
        QTRY_COMPARE(itemsNamed(rig->window, "templateNeeds", slack).size(), 1);
        QCOMPARE(itemsNamed(rig->window, "templateNeeds", slack).first()->property("text").toString(),
                 QString::fromUtf8("Precisa de Slack: ligue-o em Ligações"));
        QStringList texts;
        for (QQuickItem *text : rig->visibleTexts())
            texts << text->property("text").toString();
        for (const char *expected : {"Novo Agente", "Ligar", "Ligado", "Descrever o Seu…", "Concluído"})
            QVERIFY2(texts.contains(QString::fromUtf8(expected)), expected);
        // Switched on from here, the agent's name and "when" stay Portuguese.
        QFile::remove(log);
        QVERIFY(QMetaObject::invokeMethod(picker, "switchOn", Q_ARG(QVariant, QString("slack-to-tasks"))));
        QTRY_VERIFY(readFile(log).startsWith("[add][--template][slack-to-tasks][--no-check][--lang][pt]\n"));
    }

    // ---- the marks of what agents and connections are (BrandTile, Brands.js, src/logos) ----

    // The marks under `under` (BrandTile.qml), in the order they are drawn.
    static QList<QQuickItem *> marksUnder(QQuickItem *under)
    {
        return MacAgentsRig::shown(under, [](QQuickItem *item) {
            return QString::fromLatin1(item->metaObject()->className()).startsWith("BrandTile_"); });
    }
    // What a mark shows: "gmail" for a brand's drawing (which must have loaded), "(globe)" for
    // a line icon, "[A]" for a letter; a faded one ends in "~", a ringed one in "!".
    static QString markOf(QQuickItem *tile)
    {
        QString shows;
        if (tile->property("known").toBool()) {
            shows = tile->property("brandId").toString();
            const auto drawings = MacAgentsRig::shown(tile, [](QQuickItem *item) { return item->inherits("QQuickImage"); });
            if (drawings.size() != 1 || drawings.first()->property("status").toInt() != 1
                || drawings.first()->property("source").toUrl() != QUrl("qrc:/logos/" + shows + ".png"))
                shows += "(not drawn)";
        } else if (!tile->property("kindGlyph").toString().isEmpty()) {
            shows = "(" + tile->property("kindGlyph").toString() + ")";
        } else {
            shows = "[" + tile->property("letter").toString() + "]";
        }
        return shows + (tile->property("dimmed").toBool() ? "~" : "") + (tile->property("ring").toBool() ? "!" : "");
    }
    static QString marksOf(QQuickItem *under)
    {
        QStringList all;
        for (QQuickItem *tile : marksUnder(under))
            all << markOf(tile);
        return all.join(" ");
    }

    // A picture of the window as drawn, for a person to look at: saved only when
    // JARVIS_CHAT_SHOTS names a folder (QT_QUICK_BACKEND=software draws it without a GPU).
    static void shot(QQuickWindow *window, const QString &name)
    {
        const QString folder = qEnvironmentVariable("JARVIS_CHAT_SHOTS");
        if (folder.isEmpty() || !window)
            return;
        QTest::qWait(150);
        window->grabWindow().save(QDir(folder).filePath(name + ".png"));
    }

    void everyBrandHasItsMark()
    {
        // logos/brands.json is the list; make-logos.js makes Brands.js and one drawing each from it.
        QFile table(":/Brands.js");
        QVERIFY(table.open(QIODevice::ReadOnly));
        const QString js = QString::fromUtf8(table.readAll());
        QRegularExpressionMatchIterator rows = QRegularExpression("^    \\[\"([a-z0-9]+)\",\"([^\"]+)\"", QRegularExpression::MultilineOption).globalMatch(js);
        QStringList ids;
        while (rows.hasNext()) {
            const QString id = rows.next().captured(1);
            ids << id;
            QImage drawing(":/logos/" + id + ".png");
            QVERIFY2(!drawing.isNull(), qPrintable(id + " has no drawing"));
            QCOMPARE(drawing.size(), QSize(96, 96));
            QVERIFY2(drawing.hasAlphaChannel(), qPrintable(id + " isn't on a clear ground"));
        }
        QVERIFY(ids.size() >= 80);
        for (const char *id : {"gmail", "calendar", "drive", "slack", "github", "vercel", "supabase", "notion", "hubspot",
                               "stripe", "linear", "discord", "claude", "openai", "gemini", "ollama",
                               "apolloio", "instantly", "heyreach", "clay", "grok", "groq"})
            QVERIFY2(ids.contains(id), id);
        // A mark that is a whole app icon fills its tile: its picture reaches the square's
        // sides, and its corners are clear (the tile's own rounding). Any other has clear sides.
        for (const char *id : {"apolloio", "heyreach"}) {
            const QImage whole(QString(":/logos/%1.png").arg(id));
            QVERIFY2(qAlpha(whole.pixel(48, 1)) == 255 && qAlpha(whole.pixel(1, 48)) == 255 && qAlpha(whole.pixel(94, 48)) == 255, id);
            QVERIFY2(qAlpha(whole.pixel(1, 1)) == 0 && qAlpha(whole.pixel(94, 94)) == 0, id);
        }
        for (const char *id : {"instantly", "clay", "gmail"})
            QVERIFY2(qAlpha(QImage(QString(":/logos/%1.png").arg(id)).pixel(1, 1)) == 0, id);
        // and no drawing that the list doesn't have
        QCOMPARE(QDir(":/logos").entryList({"*.png"}).size(), ids.size());

        // Which brand a thing is, by whatever names it.
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData("import QtQml\nimport \"qrc:/Brands.js\" as Brands\nQtObject {\n"
                          " function find(t) { return Brands.find(t) }\n function server(n, t) { return Brands.server(n, t) }\n"
                          " function name(i) { return Brands.name(i) }\n function fills(i) { return Brands.fills(i) }\n}\n",
                          QUrl("qrc:/BrandsTest.qml"));
        std::unique_ptr<QObject> brands(component.create());
        QVERIFY2(brands, qPrintable(component.errorString()));
        const auto find = [&](const QString &text) {
            QVariant out;
            QMetaObject::invokeMethod(brands.get(), "find", Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, text));
            return out.toString();
        };
        const auto server = [&](const QString &name, const QString &target) {
            QVariant out;
            QMetaObject::invokeMethod(brands.get(), "server", Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, name), Q_ARG(QVariant, target));
            return out.toString();
        };
        QCOMPARE(find("gmail"), QString("gmail"));
        QCOMPARE(find("Google Calendar"), QString("calendar"));
        QCOMPARE(find("claude.ai Google Drive"), QString("drive"));
        QCOMPARE(find("vercel-mcp"), QString("vercel"));
        QCOMPARE(find("meetings"), QString("claude"));       // Claude's own meeting notes
        QCOMPARE(find("codex"), QString("openai"));
        QCOMPARE(find("Google Tasks"), QString("google"));   // a Google product with no mark of its own
        QCOMPARE(find("Lemlist"), QString());                // a service with no mark
        QCOMPARE(find(""), QString());
        // The sales tools neither icon set has, by the names Claude's connectors and their
        // tools give them. "Apollo.io" is not Apollo GraphQL: plain "apollo" is nobody's here.
        QCOMPARE(find("claude.ai Apollo.io"), QString("apolloio"));
        QCOMPARE(find("apollo-io"), QString("apolloio"));    // the id the kit and Connections make of it
        QCOMPARE(find("Apollo io"), QString("apolloio"));    // the name a tool gives it
        QCOMPARE(find("Instantly"), QString("instantly"));
        QCOMPARE(find("claude.ai HeyReach"), QString("heyreach"));
        QCOMPARE(find("Clay"), QString("clay"));
        QCOMPARE(find("apollo"), QString());
        QCOMPARE(find("apollo-mcp-server"), QString());
        const auto fills = [&](const QString &id) {
            QVariant out;
            QMetaObject::invokeMethod(brands.get(), "fills", Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, id));
            return out.toBool();
        };
        QVERIFY(fills("apolloio") && fills("heyreach"));
        QVERIFY(!fills("instantly") && !fills("clay") && !fills("gmail") && !fills("nothing"));
        // An MCP server: by its name, else by what it runs or where it is; never by a file's
        // path, and a server somebody called "calendar" isn't Google's.
        QCOMPARE(server("docs", "https://mcp.notion.com/mcp"), QString("notion"));
        QCOMPARE(server("tickets", "npx -y mcp-remote https://mcp.linear.app/sse"), QString("linear"));
        QCOMPARE(server("pw", "npx @playwright/mcp@latest"), QString("playwright"));
        QCOMPARE(server("github", "/opt/mcp/server"), QString("github"));
        QCOMPARE(server("mine", "/Users/sam/.claude/plugins/notion/server.js"), QString());
        QCOMPARE(server("mine", "https://example.com/slack/mcp"), QString());
        QCOMPARE(server("calendar", "node cal.js"), QString());
        QCOMPARE(server("files", "npx -y @scope/files-server"), QString());
        QCOMPARE(server("leads", "https://mcp.apollo.io/mcp"), QString("apolloio"));
        QCOMPARE(server("apollo", "node graph.js"), QString());
        QCOMPARE(server("outreach", "https://mcp.instantly.ai/mcp"), QString("instantly"));
        QCOMPARE(server("graph", "npx -y apollo-mcp-server"), QString());
    }

    void macAgentsShowWhatTheyWorkWith()
    {
        // jarvis-agents says what each agent works with; the page shows those services' marks:
        // on the agent's row, on its card, in its panel, and all of them in the head.
        auto rig = macAgentsRig(agentsListNow("agents/list.json"), QSize(1260, 1040));
        QVERIFY(rig);
        QQuickWindow *window = rig->window;
        const auto named = [&](const QString &name) { return itemsNamed(window, name).value(0); };
        QQuickItem *page = nullptr;
        for (QQuickItem *item : MacAgentsRig::shown(rig->tab, [](QQuickItem *i) { return i->property("pickedTool").isValid(); }))
            page = item;
        QVERIFY(page);

        // The Map: each agent's marks at the right of its name, what its last run used first.
        QTRY_VERIFY(named("tools-afternoon"));
        QCOMPARE(marksOf(named("tools-afternoon")), QString("gmail calendar slack"));
        QCOMPARE(marksOf(named("tools-meetings-refresh")), QString("calendar"));
        // Four fit a row; a service with no mark is a letter, the web a globe.
        QCOMPARE(marksOf(named("tools-eod")), QString("gmail calendar [A] (globe)"));
        QCOMPARE(marksOf(named("tools-kit-update")), QString("github"));
        QVERIFY(!named("tools-self-report"));   // it works with nothing: no marks, no gap
        QQuickItem *afternoon = named("tools-afternoon");
        QQuickItem *row = afternoon->parentItem();
        while (row && !row->property("agent").isValid())
            row = row->parentItem();
        QVERIFY(row);
        QVERIFY(MacAgentsRig::inScene(row).contains(MacAgentsRig::inScene(afternoon)));
        const QString tip = marksUnder(afternoon).value(0)->property("toolTip").toString();
        QCOMPARE(tip, QString::fromUtf8("Gmail · used in its last run"));
        QCOMPARE(marksUnder(afternoon).value(2)->property("toolTip").toString(), QString("Slack"));

        const auto words = [&](QQuickItem *under) {
            QStringList all;
            for (QQuickItem *text : MacAgentsRig::shown(under, [](QQuickItem *i) { return i->inherits("QQuickText") && !i->property("text").toString().isEmpty(); }))
                all << text->property("text").toString();
            return all.join(" | ");
        };
        const auto click = [&](QQuickItem *item) {
            QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint());
        };

        // This page has room left under the Map: the overview shows there, and its "Works
        // with" card stands in for the head's strip of marks. Every service the agents work
        // with is in it by name, the one most agents use first, with how many use it.
        QTRY_VERIFY(page->property("overviewShown").toBool() && named("overviewSources"));
        QVERIFY(!named("toolsRail"));
        QQuickItem *sources = named("overviewSources");
        QCOMPARE(marksOf(sources), QString("calendar gmail [A] github slack (globe)"));
        QCOMPARE(words(named("overviewSource-calendar")), QString("Google Calendar | 3 agents"));
        QCOMPARE(words(named("overviewSource-github")), QString("GitHub | 1 agent"));
        QCOMPARE(words(named("overviewSource-acme-crm")), QString("A | Acme CRM | 1 agent"));
        QVERIFY(!named("overviewSourcesMore"));
        // It takes no room from the Map: the page is laid out as it was without it, and
        // nothing scrolls. The three cards sit under the Map, side by side, in view.
        const AgentsLook look = lookAt(*rig, 6);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QCOMPARE(look.density, 0);
        QVERIFY(look.core && look.legend && !look.scrolls);
        {
            const QRectF map = MacAgentsRig::inScene(rig->body());
            QRectF before;
            for (const char *name : {"overviewNeeds", "overviewNext", "overviewSources"}) {
                QVERIFY2(named(name), name);
                const QRectF card = MacAgentsRig::inScene(named(name));
                QVERIFY2(card.top() >= map.bottom() + 16 && card.bottom() <= window->height() - 16, name);
                QVERIFY2(card.left() >= map.left() - 0.5 && card.right() <= map.left() + 1040.5, name);
                QVERIFY2(card.left() >= before.right() + 8 && card.width() >= 200, name);
                QVERIFY2(before.isNull() || (card.top() == before.top() && card.height() == before.height()), name);
                before = card;
            }
        }
        // Needs you: the questions waiting, each with who asks. A row opens its question in
        // the suggestions pane, and so does its Answer… button.
        QCOMPARE(words(named("overviewNeeds")).section(" | ", 0, 2), QString("Needs you | 2 | Show All"));
        QCOMPARE(words(named("overviewAsk-s-1201-q1")), QString::fromUtf8("Book the review on Wednesday? | End-of-day wrap | Answer…"));
        QCOMPARE(words(named("overviewAsk-s-1201-j1")), QString::fromUtf8("Start a job: Archive last month's notes | Afternoon task nudge | Answer…"));
        QCOMPARE(named("overviewAsk-s-1201-q1")->property("says").toString(),
                 QString("End-of-day wrap asks: Book the review on Wednesday?"));
        QCOMPARE(marksOf(named("overviewAsk-s-1201-q1")), QString("gmail"));   // the first service its agent works with
        QVERIFY(!named("overviewNeedsNone"));
        // Coming up: the one running now first, then the next to run, the soonest first.
        {
            QStringList ids;
            QList<QQuickItem *> next = MacAgentsRig::shown(named("overviewNext"), [](QQuickItem *i) { return i->objectName().startsWith("overviewNext-"); });
            std::sort(next.begin(), next.end(), [](QQuickItem *a, QQuickItem *b) { return a->y() < b->y(); });
            for (QQuickItem *item : next)
                ids << item->objectName().mid(13);
            QCOMPARE(ids, QStringList({"self-report", "meetings-refresh", "eod"}));
            QVERIFY2(words(named("overviewNext-self-report")).startsWith("Now | Running | Weekly self report"),
                     qPrintable(words(named("overviewNext-self-report"))));
            QVERIFY2(QRegularExpression("^\\d\\d:\\d\\d \\| [^|]+ \\| End-of-day wrap \\| ").match(words(named("overviewNext-eod"))).hasMatch(),
                     qPrintable(words(named("overviewNext-eod"))));
            QCOMPARE(marksOf(named("overviewNext-meetings-refresh")), QString("calendar"));
            QVERIFY(!named("overviewNext-kit-update"));   // (switched off: nothing is coming up)
        }
        shot(window, "agents-map");
        // Pointing at a service picks out the agents that work with it, and its own row.
        QVERIFY(page->setProperty("pickedTool", "slack"));
        QTRY_COMPARE(marksOf(named("tools-afternoon")), QString("gmail calendar slack!"));
        QVERIFY(row->property("pointedAt").toBool());
        QVERIFY(named("overviewSource-slack")->property("lit").toBool() && !named("overviewSource-gmail")->property("lit").toBool());
        QVERIFY(page->setProperty("pickedTool", ""));
        QTRY_VERIFY(!row->property("pointedAt").toBool());
        {
            QQuickItem *slack = named("overviewSource-slack");
            QTest::mouseMove(window, slack->mapToScene(QPointF(slack->width() / 2, slack->height() / 2)).toPoint());
            QTRY_COMPARE(page->property("pickedTool").toString(), QString("slack"));
            QTRY_VERIFY(row->property("pointedAt").toBool());
            QTest::mouseMove(window, QPoint(5, 5));
            QTRY_COMPARE(page->property("pickedTool").toString(), QString());
        }
        // Answer… opens the suggestions pane with that question picked out. The overview stays
        // beside the pane, its cards narrower: the questions keep the room (no button), and a
        // question's row opens it just the same.
        click(named("overviewAnswer-s-1201-q1"));
        QTRY_COMPARE(rig->tab->property("macInspector").toString(), QString("suggestions"));
        QTRY_COMPARE(rig->tab->property("selectedSuggestion").toString(), QString("s-1201-q1"));
        QTRY_VERIFY(page->property("overviewShown").toBool() && !named("overviewAnswer-s-1201-q1"));
        QCOMPARE(words(named("overviewAsk-s-1201-j1")), QString("Start a job: Archive last month's notes | Afternoon task nudge"));
        // (fewer services fit a narrower card: the rest are one row that names them)
        QTRY_VERIFY(named("overviewSourcesMore"));
        QCOMPARE(marksOf(named("overviewSources")), QString("calendar gmail"));
        QCOMPARE(words(named("overviewSourcesMore")), QString("+4 | 4 more | Acme CRM, GitHub, Slack, web"));
        click(named("overviewAsk-s-1201-j1"));
        QTRY_COMPARE(rig->tab->property("selectedSuggestion").toString(), QString("s-1201-j1"));
        QVERIFY(rig->tab->setProperty("macInspector", ""));
        QTRY_VERIFY(named("overviewAnswer-s-1201-q1") && !named("overviewSourcesMore"));
        // Show All opens the pane with nothing picked; a run that is coming up opens its agent.
        {
            const auto showAll = MacAgentsRig::shown(named("overviewNeeds"), [](QQuickItem *i) { return i->property("kind").toString() == "link"; });
            QCOMPARE(showAll.size(), 1);
            click(showAll.first());
            QTRY_COMPARE(rig->tab->property("macInspector").toString(), QString("suggestions"));
            QCOMPARE(rig->tab->property("selectedSuggestion").toString(), QString());
            click(named("overviewNext-eod"));
            QTRY_COMPARE(rig->tab->property("macInspector").toString(), QString("agent"));
            QCOMPARE(rig->tab->property("currentId").toString(), QString("eod"));
            QVERIFY(rig->tab->setProperty("macInspector", ""));
        }

        // With less room under the Map the cards take two rows instead of three, and say what
        // they leave out: the third run isn't there, the services past three are one row.
        // (what the page takes around the Map, and the Map's own height: the room under it follows)
        const int chrome = 1040 - int(rig->body()->property("fitHeight").toReal());
        const int mapHeight = int(rig->body()->height());
        {
            const qreal tall = named("overviewNeeds")->height();
            QVERIFY(rig->resize(QSize(1260, chrome + mapHeight + 180)));
            QTRY_VERIFY(named("overviewNeeds") && named("overviewNeeds")->height() < tall);
            QVERIFY(page->property("overviewShown").toBool() && !named("toolsRail"));
            QVERIFY(named("overviewNext-meetings-refresh") && !named("overviewNext-eod"));
            QVERIFY(named("overviewAsk-s-1201-q1") && named("overviewAsk-s-1201-j1"));
            QCOMPARE(marksOf(named("overviewSources")), QString("calendar gmail [A]"));
            QCOMPARE(words(named("overviewSourcesMore")), QString("+3 | 3 more | GitHub, Slack, web"));
            const AgentsLook less = lookAt(*rig, 6);
            QVERIFY2(less.problems.isEmpty(), qPrintable(less.problems.join("\n")));
            QVERIFY(less.density == 0 && less.core && less.legend && !less.scrolls);
            QVERIFY(MacAgentsRig::inScene(named("overviewNeeds")).bottom() <= window->height() - 16);
        }
        // A page with no room for it under the Map keeps the Map as it is, and the services'
        // marks go to the head: every one the agents work with, the one most agents use first.
        QVERIFY(rig->resize(QSize(1260, chrome + mapHeight + 150)));
        QTRY_VERIFY(!page->property("overviewShown").toBool() && named("toolsRail"));
        QVERIFY(!named("overviewSources") && !named("overviewNeeds"));
        QQuickItem *rail = named("toolsRail");
        QVERIFY(rail);
        QCOMPARE(marksOf(rail), QString("calendar gmail [A] github slack (globe)"));
        QCOMPARE(named("railTool-calendar")->property("toolTip").toString(), QString::fromUtf8("Google Calendar · 3 agents"));
        const QRectF head = MacAgentsRig::inScene(rail);
        QVERIFY(head.right() <= window->width() && head.top() >= 0);
        {
            const AgentsLook shorter = lookAt(*rig, 6);
            QVERIFY2(shorter.problems.isEmpty(), qPrintable(shorter.problems.join("\n")));
            QCOMPARE(shorter.density, 0);
            QVERIFY(shorter.core && !shorter.scrolls);
        }
        // Pointing at a service in the head picks out the agents that work with it.
        QVERIFY(page->setProperty("pickedTool", "slack"));
        QTRY_COMPARE(marksOf(named("tools-afternoon")), QString("gmail calendar slack!"));
        QVERIFY(row->property("pointedAt").toBool());
        QCOMPARE(marksOf(rail), QString("calendar gmail [A] github slack! (globe)"));
        QVERIFY(page->setProperty("pickedTool", ""));
        QTRY_VERIFY(!row->property("pointedAt").toBool());

        // Which connections work: Settings › Connections knows. Gmail is connected; Slack needs
        // signing in again, Calendar isn't connected and gh isn't signed in: those are faded, and say so.
        const TemplatesShell shell = templatesShell(rig->engine.get(), rig->dir);
        QVERIFY(shell.win && shell.connections);
        shell.connections->refresh();
        QTRY_VERIFY(!shell.connections->checking());
        QTRY_COMPARE(marksOf(named("tools-afternoon")), QString("gmail calendar~ slack~"));
        QCOMPARE(marksUnder(named("tools-afternoon")).value(2)->property("toolTip").toString(), QString::fromUtf8("Slack · not connected"));
        QCOMPARE(marksOf(named("tools-kit-update")), QString("github~"));
        QCOMPARE(marksOf(rail), QString("calendar~ gmail [A] github~ slack~ (globe)"));
        // A click on a mark in the head opens Settings › Connections.
        click(named("railTool-slack"));
        QTRY_COMPARE(shell.win->property("calls").toStringList(), QStringList({"settings:connections"}));
        // Back on the taller page, the overview says the same by name: the ones that aren't
        // connected say so and are faded, the rest keep their count. A row, and the card's
        // Connections… link, open Settings › Connections too.
        QVERIFY(rig->resize(QSize(1260, 1040)));
        QTRY_VERIFY(page->property("overviewShown").toBool() && named("overviewSource-slack") && !named("toolsRail"));
        QCOMPARE(marksOf(named("overviewSources")), QString("calendar~ gmail [A] github~ slack~ (globe)"));
        QCOMPARE(words(named("overviewSource-slack")), QString("Slack | Not connected"));
        QCOMPARE(words(named("overviewSource-calendar")), QString("Google Calendar | Not connected"));
        QCOMPARE(words(named("overviewSource-gmail")), QString("Gmail | 2 agents"));
        QCOMPARE(words(named("overviewSource-web")), QString("web | 1 agent"));   // (the fixture gives it no name: its id)
        click(named("overviewSource-slack"));
        QTRY_COMPARE(shell.win->property("calls").toStringList(), QStringList({"settings:connections", "settings:connections"}));
        {
            const auto link = MacAgentsRig::shown(named("overviewSources"), [](QQuickItem *i) { return i->property("kind").toString() == "link"; });
            QCOMPARE(link.size(), 1);
            QCOMPARE(link.first()->property("text").toString(), QString::fromUtf8("Connections…"));
            click(link.first());
            QTRY_COMPARE(shell.win->property("calls").toStringList().size(), 3);
        }
        QTest::mouseMove(window, QPoint(5, 5));
        QTRY_COMPARE(page->property("pickedTool").toString(), QString());

        // The agent's panel: each service by name, and whether the last run used it.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "openPanel", Q_ARG(QVariant, "eod"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(named("worksWith"));
        QCOMPARE(marksOf(named("worksWith")), QString("gmail calendar~ [A] (globe)"));
        QCOMPARE(words(named("worksWith-gmail")), QString("Gmail | Used in the last run"));
        QCOMPARE(words(named("worksWith-calendar")), QString("Google Calendar | Not connected"));
        QCOMPARE(words(named("worksWith-acme-crm")), QString("A | Acme CRM | May use it"));   // its letter, then its name
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "openPanel", Q_ARG(QVariant, "afternoon"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(named("worksWith-slack"));
        QCOMPARE(words(named("worksWith-slack")), QString("Slack | Not connected"));
        shot(window, "agents-panel");
        QQuickItem *chip = named("worksWith-slack");
        // (once the chips are laid out: no two in the same place)
        QTRY_VERIFY(!MacAgentsRig::inScene(chip).intersects(MacAgentsRig::inScene(named("worksWith-calendar")))
                    && !MacAgentsRig::inScene(chip).intersects(MacAgentsRig::inScene(named("worksWith-gmail"))));
        click(chip);
        QTRY_COMPARE(shell.win->property("calls").toStringList().size(), 4);
        QCOMPARE(shell.win->property("calls").toStringList().last(), QString("settings:connections"));
        // An agent that works with nothing has no such section.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "openPanel", Q_ARG(QVariant, "self-report"), Q_ARG(QVariant, false)));
        QTRY_VERIFY(!named("worksWith"));
        QVERIFY(rig->tab->setProperty("macInspector", ""));

        // The Cards show the same marks, and keep the head's strip (the overview is the Map's);
        // the List has neither.
        QVERIFY(rig->tab->setProperty("mode", "cards"));
        QTRY_VERIFY(named("tools-afternoon") && rig->body() && rig->body()->property("cardHeights").isValid());
        QCOMPARE(marksOf(named("tools-afternoon")), QString("gmail calendar~ slack~"));
        QCOMPARE(marksOf(named("tools-eod")), QString("gmail calendar~ [A] (globe)"));
        QTRY_VERIFY(named("toolsRail"));
        QVERIFY(!page->property("overviewShown").toBool() && !named("overviewSources"));
        shot(window, "agents-cards");
        QVERIFY(rig->tab->setProperty("mode", "list"));
        QTRY_VERIFY(!named("toolsRail"));
        QVERIFY(!named("overviewSources"));
        QVERIFY(rig->tab->setProperty("mode", "map"));
        QTRY_VERIFY(page->property("overviewShown").toBool() && named("overviewSources"));

        // A page too narrow for three cards has no overview, however tall: the marks are in
        // the head again. Fewer of them there, then "+2"; none when there is no room.
        QVERIFY(rig->resize(QSize(600, 1040)));
        QTRY_VERIFY(!page->property("overviewShown").toBool() && named("toolsRail"));
        QVERIFY(rig->resize(QSize(440, 800)));
        QTRY_VERIFY(named("toolsRail"));
        QVERIFY(marksUnder(named("toolsRail")).size() < 6);
        QVERIFY(!MacAgentsRig::shown(named("toolsRail"), [](QQuickItem *i) { return i->property("text").toString().startsWith("+"); }).isEmpty());
        QVERIFY(MacAgentsRig::inScene(named("toolsRail")).left() >= 0);
        QVERIFY(rig->resize(QSize(330, 800)));
        QTRY_VERIFY(!named("toolsRail"));
    }

    void macAgentsOverviewSaysWhenThereIsNothing()
    {
        // The overview under the Map with nothing to list: no question waiting, nothing
        // scheduled, no service in use. Each card says so in a line; none is left blank.
        auto rig = macAgentsRig(agentsListNow("agents/list.json"), QSize(1260, 1040));
        QVERIFY(rig);
        QQuickWindow *window = rig->window;
        const auto named = [&](const QString &name) { return itemsNamed(window, name).value(0); };
        const auto words = [&](QQuickItem *under) {
            QStringList all;
            for (QQuickItem *text : MacAgentsRig::shown(under, [](QQuickItem *i) { return i->inherits("QQuickText") && !i->property("text").toString().isEmpty(); }))
                all << text->property("text").toString();
            return all.join(" | ");
        };
        QTRY_VERIFY(named("overviewNeeds") && named("overviewAsk-s-1201-q1"));
        QVERIFY(!named("overviewNeedsNone") && !named("overviewNextNone") && !named("overviewSourcesNone"));

        // No question any more, but an improvement to look at; no agent has a next run or a service.
        QJsonObject all = QJsonDocument::fromJson(agentsListNow("agents/list.json")).object();
        QJsonArray agents;
        for (const auto &value : all.value("agents").toArray()) {
            QJsonObject a = value.toObject();
            a.remove("tools");
            a["nextRun"] = 0;
            a["running"] = false;
            if (a.value("state").toString() == "running")
                a["state"] = "ok";
            agents.append(a);
        }
        all["agents"] = agents;
        all["running"] = 0;
        QDir root(rig->dir.path());
        write(root.filePath("list.json"), QJsonDocument(all).toJson());
        write(root.filePath("suggestions.json"), QJsonDocument(QJsonObject{{"settings", QJsonObject{}}, {"items", QJsonArray{
            QJsonObject{{"id", "s-1201-i1"}, {"kind", "improve"}, {"title", "Skip the nudge when no task is open"},
                        {"detail", "Exit early instead of failing."}, {"to", "afternoon"}, {"status", "pending"}}}}}).toJson());
        rig->kit->loadAgentsView();
        QTRY_VERIFY(named("overviewNeedsNone") && named("overviewNextNone") && named("overviewSourcesNone"));
        QVERIFY(!named("overviewAsk-s-1201-q1") && !named("overviewSourcesMore") && !named("toolsRail"));
        QCOMPARE(words(named("overviewNeeds")),
                 QString("Needs you | Show All | Nothing needs you | There are suggestions to look at in Show All."));
        QCOMPARE(words(named("overviewNext")), QString("Coming up | Nothing is scheduled."));
        QCOMPARE(words(named("overviewSources")),
                 QString::fromUtf8("Works with | Connections… | Your agents work on their own for now: none uses a service."));
        // (the cards keep two rows of room for their lines, each inside its card)
        for (const char *name : {"overviewNeedsNone", "overviewNextNone", "overviewSourcesNone"}) {
            QQuickItem *line = named(name);
            QQuickItem *card = line->parentItem();
            while (card && !card->objectName().startsWith("overview"))
                card = card->parentItem();
            QVERIFY2(card && MacAgentsRig::inScene(card).contains(MacAgentsRig::inScene(line)), name);
        }
        const AgentsLook look = lookAt(*rig, 6);
        QVERIFY2(look.problems.isEmpty(), qPrintable(look.problems.join("\n")));
        QVERIFY(look.core && !look.scrolls);
        shot(window, "agents-map-quiet");

        // Nothing waiting at all: the card says what it is for, and has no Show All.
        write(root.filePath("suggestions.json"), QJsonDocument(QJsonObject{{"settings", QJsonObject{}}, {"items", QJsonArray{}}}).toJson());
        rig->kit->loadAgentsView();
        QTRY_COMPARE(words(named("overviewNeeds")),
                     QString("Needs you | Nothing needs you | Your agents ask here when a decision is yours."));
    }

    void modelsAskJarvisModelsInFixedWords()
    {
        // Settings › Models changes things only by running the kit's jarvis-models, with
        // argument lists made here: a name that could be read as an option is refused.
        QCOMPARE(Models::connectArguments("codex", ""), QStringList({"connect", "codex"}));
        QCOMPARE(Models::connectArguments("xai", "grok-4"), QStringList({"connect", "xai", "--model=grok-4"}));
        QCOMPARE(Models::connectArguments("ollama", "qwen3-coder:latest"), QStringList({"connect", "ollama", "--model=qwen3-coder:latest"}));
        QCOMPARE(Models::connectArguments("google", "models/gemini-2.5-flash"), QStringList({"connect", "google", "--model=models/gemini-2.5-flash"}));
        QCOMPARE(Models::connectArguments("--all", ""), QStringList());
        QCOMPARE(Models::connectArguments("", ""), QStringList());
        QCOMPARE(Models::connectArguments("xai", "--url=http://elsewhere"), QStringList());
        QCOMPARE(Models::connectArguments("xai", "grok 4"), QStringList());
        QCOMPARE(Models::connectArguments("xai", "grok;4"), QStringList());

        QCOMPARE(Models::giveArguments("xai", {"code", "chat"}, "standard"), QStringList({"give", "xai", "chat", "code", "--up-to=standard"}));
        QCOMPARE(Models::giveArguments("xai", {"chat", "chat"}, "simple"), QStringList({"give", "xai", "chat", "--up-to=simple"}));
        QCOMPARE(Models::giveArguments("xai", {}, "simple"), QStringList({"give", "xai", "nothing"}));
        QCOMPARE(Models::giveArguments("xai", {"ops", "research", "code", "write", "summarise", "chat"}, "complex"),
                 QStringList({"give", "xai", "anything", "--up-to=complex"}));
        QCOMPARE(Models::giveArguments("xai", {"chat", "everything"}, "simple"), QStringList());
        QCOMPARE(Models::giveArguments("xai", {"chat"}, "any"), QStringList());
        QCOMPARE(Models::giveArguments("-x", {"chat"}, "simple"), QStringList());

        QCOMPARE(Models::localArguments("local", true, "gemma3:4b", "http://localhost:1234"),
                 QStringList({"local", "on", "--name=local", "--model=gemma3:4b", "--url=http://localhost:1234"}));
        QCOMPARE(Models::localArguments("local", false, "", ""), QStringList({"local", "off", "--name=local"}));
        QCOMPARE(Models::localArguments("local", true, "", "file:///etc/hosts"), QStringList());
        QCOMPARE(Models::localArguments("local", true, "a b", ""), QStringList());

        QVERIFY(Models::validKey("sk-abc_123.DEF+/="));
        QVERIFY(!Models::validKey(""));
        QVERIFY(!Models::validKey("two words"));
        QVERIFY(!Models::validKey("one\ntwo"));
        QVERIFY(!Models::validKey(QString::fromUtf8("chave-ç")));
        QVERIFY(!Models::validKey(QString(513, 'a')));
        QVERIFY(Models::validUrl("http://localhost:11434"));
        QVERIFY(Models::validUrl("https://api.x.ai/v1"));
        QVERIFY(!Models::validUrl("ftp://localhost"));
        QVERIFY(!Models::validUrl("http://local host"));

        // what a test said: after its mark, on its last line
        QCOMPARE(Models::testDetail(QString::fromUtf8("codex: default (codex) ✓ answered: \"ok\"\n")), QString("answered: \"ok\""));
        QCOMPARE(Models::testDetail(QString::fromUtf8("xai: grok-4 (api) ✗ it refused the key (401). Give it a new one\n")),
                 QString("it refused the key (401). Give it a new one"));
        QCOMPARE(Models::testDetail(QString::fromUtf8("deep: claude-opus ✗ didn't answer: timed out\n")), QString("timed out"));
        QCOMPARE(Models::testDetail("There's no model called nope.\n"), QString("There's no model called nope."));
        QCOMPARE(Models::testDetail(""), QString());
    }

    void modelsReadWhatTheKitHas()
    {
        QTemporaryDir dir;
        const ModelsKit mk = modelsKit(dir, modelsState({}));
        Models models(mk.paths);
        QVERIFY(models.installed());
        QVERIFY(!models.loaded());
        models.refresh();
        QVERIFY(models.checking());
        QTRY_VERIFY(models.loaded() && !models.checking());
        QCOMPARE(models.error(), QString());
        QCOMPARE(models.routing(), QString("off"));
        QCOMPARE(models.ready(), QStringList({"codex", "gemini", "ollama"}));
        QStringList tools;
        for (const QVariant &t : models.tools())
            tools << t.toMap().value("tool").toString() + ":" + t.toMap().value("group").toString();
        QCOMPARE(tools.join(" "), QString("codex:plan gemini:plan agy:plan ollama:here lmstudio:here openai:key google:key mistral:key "
                                            "groq:key deepseek:key openrouter:key xai:key api:other"));
        QCOMPARE(models.local().size(), 1);
        QCOMPARE(models.local().first().toMap().value("name").toString(), QString("local"));
        QCOMPARE(models.claude().size(), 3);
        QCOMPARE(mk.calls(true), QStringList({"run [connect] [--json]"}));

        // Without the kit: nothing to show, and nothing is run.
        Models none{ModelsPaths{}};
        QVERIFY(!none.installed());
        none.refresh();
        QVERIFY(none.loaded() && !none.checking());
        QVERIFY(!none.connectTool("codex"));
        QVERIFY(!none.setRouting(true));

        // A kit from before this screen doesn't know `connect --json`: it says so, in words.
        ModelsPaths old;
        old.program = dir.filePath("old-models");
        script(old.program, "#!/bin/sh\necho \"jarvis-models: there's no tool called --json\" >&2\nexit 2\n");
        Models older(old);
        older.refresh();
        QTRY_VERIFY(older.loaded() && !older.checking());
        QVERIFY2(older.error().contains("older than this screen"), qPrintable(older.error()));
        QVERIFY(older.tools().isEmpty());
        // one that fell over says what it said
        script(old.program, "#!/bin/sh\necho 'Traceback (most recent call last):' >&2\nexit 1\n");
        older.refresh();
        QTRY_VERIFY(!older.checking());
        QCOMPARE(older.error(), QString("jarvis-models didn't answer: Traceback (most recent call last):"));
        // and a models.json it can't read is the kit's own words
        QJsonObject broken = QJsonDocument::fromJson(modelsState({})).object();
        broken.insert("error", "~/.config/jarvis/models.json isn't valid JSON (line 3)");
        write(mk.state, QJsonDocument(broken).toJson());
        models.refresh();
        QTRY_VERIFY(!models.checking() && !models.error().isEmpty());
        QCOMPARE(models.error(), QString("~/.config/jarvis/models.json isn't valid JSON (line 3)"));
    }

    void modelsChangeThingsThroughTheKit()
    {
        QTemporaryDir dir;
        const ModelsKit mk = modelsKit(dir, modelsState({}));
        Models models(mk.paths);
        QSignalSpy done(&models, &Models::done);
        QSignalSpy problem(&models, &Models::problem);
        models.refresh();
        QTRY_VERIFY(models.loaded() && !models.checking());
        const auto settled = [&] { return !models.working() && !models.checking(); };
        const auto modelsOf = [&](const QString &tool) {
            QStringList names;
            for (const QVariant &t : models.tools())
                if (t.toMap().value("tool").toString() == tool)
                    for (const QVariant &m : t.toMap().value("models").toList())
                        names << m.toMap().value("name").toString();
            return names.join(" ");
        };
        mk.clear();

        // A tool you are signed in to: one command, one change at a time, and a look afterwards.
        write(mk.next, modelsState({"codex"}));
        QVERIFY(models.connectTool("codex"));
        QCOMPARE(models.busy(), QString("connect:codex"));
        QVERIFY(!models.connectTool("gemini"));
        QTRY_VERIFY(settled());
        QCOMPARE(mk.calls(true), QStringList({"run [connect] [codex]", "run [connect] [--json]"}));
        QCOMPARE(done.last().first().toString(), QString("Connected."));
        QCOMPARE(modelsOf("codex"), QString("codex"));
        QCOMPARE(models.ready(), QStringList({"gemini", "ollama"}));
        mk.clear();

        // A service with a key: the key is written to `key`'s standard input and is in no argument.
        write(mk.next, modelsState({"codex", "xai"}));
        QVERIFY(models.connectTool("xai", "grok-4", "  sk-secret-123 \n"));
        QTRY_VERIFY(settled());
        QCOMPARE(mk.calls(), QStringList({"run [connect] [xai] [--model=grok-4]", "run [key] [xai]", "stdin [sk-secret-123]"}));
        for (const QString &line : mk.calls())
            QVERIFY2(!line.startsWith("run") || !line.contains("sk-secret"), qPrintable(line));
        QCOMPARE(done.last().first().toString(), QString("Connected, and its key is kept."));
        QCOMPARE(modelsOf("xai"), QString("xai"));
        mk.clear();
        // nothing that isn't a key gets that far
        QVERIFY(!models.connectTool("xai", "grok-4", "two words"));
        QCOMPARE(problem.last().first().toString(), QString("That doesn't look like an API key."));
        QVERIFY(!models.saveKey("xai", "one\ntwo"));
        QVERIFY(!models.connectTool("xai", "--model", ""));
        QCOMPARE(problem.last().first().toString(),
                 QString("That model's name can't be used. Type its id the way the service writes it, without spaces."));
        // nor a model's display name in place of its id
        QVERIFY(!models.connectTool("xai", "Grok Test 1", ""));
        QCOMPARE(problem.last().first().toString(),
                 QString("That model's name can't be used. Type its id the way the service writes it, without spaces."));
        QVERIFY(mk.calls().isEmpty());
        QVERIFY(models.saveKey("xai", "sk-new-456"));
        QTRY_VERIFY(settled());
        QCOMPARE(mk.calls(), QStringList({"run [key] [xai]", "stdin [sk-new-456]"}));
        QCOMPARE(done.last().first().toString(), QString("The key is kept."));
        mk.clear();

        // what it takes, the switch, the chat's local model, and letting one go
        QVERIFY(models.give("xai", {"write", "chat"}, "standard"));
        QTRY_VERIFY(settled());
        QVERIFY(models.give("xai", {}, "simple"));
        QTRY_VERIFY(settled());
        QVERIFY(!models.give("xai", {"anything"}, "simple"));
        QVERIFY(models.setRouting(true));
        QTRY_VERIFY(settled());
        QVERIFY(models.setRouting(false));
        QTRY_VERIFY(settled());
        QVERIFY(models.setLocal("local", true, "gemma3:4b"));
        QTRY_VERIFY(settled());
        QVERIFY(models.setLocal("local", false));
        QTRY_VERIFY(settled());
        QVERIFY(models.connectAll());
        QTRY_VERIFY(settled());
        QVERIFY(models.remove("xai"));
        QTRY_VERIFY(settled());
        QCOMPARE(mk.calls(), QStringList({"run [give] [xai] [chat] [write] [--up-to=standard]", "run [give] [xai] [nothing]",
                                          "run [set] [routing] [on]", "run [set] [routing] [off]",
                                          "run [local] [on] [--name=local] [--model=gemma3:4b]", "run [local] [off] [--name=local]",
                                          "run [connect] [--all]", "run [disconnect] [xai]"}));
        mk.clear();

        // Test: one real call, and what it said is kept for the row.
        write(mk.dir + "/test.out", QString::fromUtf8("codex: default (codex) ✗ codex said nothing. Run codex once in a terminal and sign in\n").toUtf8());
        write(mk.dir + "/test.code", "1");
        QVERIFY(models.test("codex"));
        QCOMPARE(models.busy(), QString("test:codex"));
        QTRY_VERIFY(settled());
        QCOMPARE(models.tests().value("codex").toMap().value("ok").toBool(), false);
        QCOMPARE(models.tests().value("codex").toMap().value("detail").toString(), QString("codex said nothing. Run codex once in a terminal and sign in"));
        write(mk.dir + "/test.out", QString::fromUtf8("codex: default (codex) ✓ answered: \"ok\"\n").toUtf8());
        write(mk.dir + "/test.code", "0");
        QVERIFY(models.test("codex"));
        QTRY_VERIFY(settled());
        QCOMPARE(models.tests().value("codex").toMap().value("ok").toBool(), true);
        QCOMPARE(mk.calls(), QStringList({"run [test] [codex]", "run [test] [codex]"}));
        mk.clear();

        // Which models a service has: asked with the key on standard input, kept nowhere.
        write(mk.dir + "/has.json", R"({"ok": true, "models": ["grok-4", "grok-3-mini", "not a name", "--flag"]})");
        QVERIFY(models.lookUp("xai", "sk-secret-123"));
        QCOMPARE(models.busy(), QString("lookup:xai"));
        QTRY_VERIFY(settled());
        QCOMPARE(mk.calls(), QStringList({"run [has] [xai] [--json] [--key-stdin]", "stdin [sk-secret-123]"}));
        QCOMPARE(models.offers().value("xai").toMap().value("ok").toBool(), true);
        QCOMPARE(models.offers().value("xai").toMap().value("models").toStringList(), QStringList({"grok-4", "grok-3-mini"}));
        mk.clear();
        write(mk.dir + "/has.json", R"j({"ok": false, "models": [], "reason": "key", "why": "it refused the key (401)"})j");
        write(mk.dir + "/has.code", "1");
        QVERIFY(models.lookUp("xai"));   // with the key it has
        QTRY_VERIFY(settled());
        QCOMPARE(mk.calls(), QStringList({"run [has] [xai] [--json]", "stdin []"}));
        QCOMPARE(models.offers().value("xai").toMap().value("ok").toBool(), false);
        QCOMPARE(models.offers().value("xai").toMap().value("reason").toString(), QString("key"));
        models.forgetOffer("xai");
        QVERIFY(models.offers().isEmpty());
        mk.clear();

        // What the kit refuses is said in its words.
        write(mk.dir + "/fail", "jarvis-models: There's no model called nope (jarvis-models list shows yours).\n");
        problem.clear();
        QVERIFY(models.remove("nope"));
        QTRY_VERIFY(settled());
        QCOMPARE(problem.size(), 1);
        QCOMPARE(problem.last().first().toString(),
                 QString("That didn't work: jarvis-models: There's no model called nope (jarvis-models list shows yours)."));
    }

    void modelSwitcherOpensSettingsModels()
    {
        // One model feature on both looks: the Linux model menu ends with "Connect other
        // models…", which opens the same Settings › Models screen the Mac has.
        QTemporaryDir dir;
        const ModelsKit mk = modelsKit(dir, modelsState({}));
        Models models(mk.paths);
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("models", &models);
        context->setContextProperty("mod", QStringLiteral("Ctrl+"));
        context->setContextProperty("isMac", false);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData("import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\n"
                        "ApplicationWindow {\n width: 600; height: 700; visible: true\n property string asked: \"\"\n"
                        " function openSettings(tab) { asked = tab }\n"
                        " ModelSwitcher { objectName: \"switcher\"; x: 400; y: 600 }\n}\n", QUrl("qrc:/SwitcherTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        clickOn(window, itemsNamed(window, "switcher").value(0));
        QTRY_VERIFY(itemsNamed(window, "connectModels").value(0) && itemsNamed(window, "connectModels").value(0)->isVisible());
        QTRY_VERIFY(itemsNamed(window, "connectModels").value(0)->height() > 0);
        QTest::qWait(150);
        QQuickItem *link = itemsNamed(window, "connectModels").value(0);
        clickOn(window, link);
        QTRY_COMPARE(window->property("asked").toString(), QString("models"));
    }

    void modelsPaneWorksInTheLinuxLook()
    {
        // Settings › Models opens on Linux too (from the model menu and the palette):
        // the same pane, drawn with the Linux tokens, without a QML problem.
        QTemporaryDir dir;
        const ModelsKit mk = modelsKit(dir, modelsState({}));
        Models models(mk.paths);
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("models", &models);
        context->setContextProperty("mod", QStringLiteral("Ctrl+"));
        context->setContextProperty("isMac", false);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData("import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\nimport \"qrc:/settings\"\n"
                        "ApplicationWindow {\n width: 700; height: 1400; visible: true; color: theme.canvas\n"
                        " ModelsPane { objectName: \"pane\"; x: 40; y: 20; width: 620 }\n}\n", QUrl("qrc:/LinuxModelsTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        QTRY_VERIFY(models.loaded() && !models.working() && !models.checking());
        QTest::qWait(200);
        if (!qEnvironmentVariableIsEmpty("JARVIS_TEST_SHOT"))
            window->grabWindow().save(qEnvironmentVariable("JARVIS_TEST_SHOT"));
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    void macModelsPaneConnectsEachKind()
    {
        // Settings › Models: a tool you are signed in to connects in one click, a model on
        // this computer by picking which, a service with a key by pasting it; a connected
        // model says how it is and, behind its chevron, what it takes.
        QTemporaryDir dir;
        const ModelsKit mk = modelsKit(dir, modelsState({}));
        Models models(mk.paths);
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("models", &models);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData("import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\nimport \"qrc:/settings\"\n"
                        "ApplicationWindow {\n width: 700; height: 1700; visible: true; color: theme.canvas\n"
                        " ModelsPane { objectName: \"pane\"; x: 40; y: 20; width: 620 }\n}\n", QUrl("qrc:/MacModelsTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        const auto settled = [&] { return models.loaded() && !models.working() && !models.checking(); };
        const auto item = [&](const QString &name) { return itemsNamed(window, name).value(0); };
        const auto press = [&](const QString &name) {
            QQuickItem *target = item(name);
            if (!target)
                QFAIL(qPrintable(name + " isn't shown"));
            clickOn(window, target);
        };
        const auto mark = [&](const QString &row) {
            const auto tiles = item(row) ? marksUnder(item(row)) : QList<QQuickItem *>();
            return tiles.size() == 1 ? markOf(tiles.first()) : QString("(%1 marks)").arg(tiles.size());
        };
        const auto says = [&](const QString &name, const char *property = "text") {
            return item(name) ? item(name)->property(property).toString() : QString("(%1 isn't shown)").arg(name);
        };
        const auto top = [&](const QString &name) { return item(name) ? item(name)->mapToScene(QPointF(0, 0)).y() : -1.0; };
        const auto why = [&] {
            QStringList names;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *i) {
                if (!i->objectName().isEmpty())
                    names << i->objectName() + (i->isVisible() ? "" : "(hidden)");
                for (QQuickItem *c : i->childItems())
                    walk(c);
            };
            walk(window->contentItem());
            return QString("loaded %1 working %2 checking %3 error [%4] tools %5\n%6\n%7").arg(models.loaded()).arg(models.working())
                .arg(models.checking()).arg(models.error()).arg(models.tools().size()).arg(problems.join("\n"), names.join(" "));
        };
        QTRY_VERIFY2(settled() && item("tool-codex"), qPrintable(why()));
        mk.clear();

        // Nothing connected yet: every tool with its mark faded, and what each needs.
        QCOMPARE(mark("claudeRow"), QString("claude"));
        QCOMPARE(mark("tool-codex"), QString("openai~"));
        QCOMPARE(mark("tool-gemini"), QString("gemini~"));
        QCOMPARE(mark("tool-agy"), QString("antigravity~"));
        QCOMPARE(mark("tool-ollama"), QString("ollama~"));
        QCOMPARE(mark("tool-lmstudio"), QString("lmstudio~"));
        QCOMPARE(mark("tool-xai"), QString("grok~"));
        QCOMPARE(mark("tool-groq"), QString("groq~"));
        QCOMPARE(mark("tool-google"), QString("gemini~"));
        QCOMPARE(says("tool-codex", "title"), QString("ChatGPT"));
        QCOMPARE(says("tool-xai", "title"), QString("Grok (xAI)"));
        QCOMPARE(says("tool-agy", "description"), QString("Needs the agy command line, installed and signed in"));
        QCOMPARE(says("missing-agy"), QString("Not installed"));
        QVERIFY(!item("connect-agy"));
        QCOMPARE(says("missing-lmstudio"), QString("Not running"));
        QVERIFY(!item("connect-lmstudio"));
        QCOMPARE(says("tool-ollama", "description"), QString("Running. Which of its models?"));
        QVERIFY(item("pick-ollama") && item("connect-ollama"));
        QVERIFY(top("tool-openai") < top("tool-xai"));
        QVERIFY(item("connectFound"));
        QCOMPARE(says("routingSwitch", "description"), QString("Off. Every task uses the model it asks for."));
        QVERIFY(says("claudeRow", "description").contains("Fast (Claude Haiku), Balanced (Claude Sonnet), Deep (Claude Opus)"));
        QVERIFY(!item("modelsError"));
        shot(window, "models-fresh");

        // Looking again changes nothing, so no row is made again (a form being typed in would lose its words).
        const QPointer<QQuickItem> openaiRow = item("tool-openai");
        const QPointer<QQuickItem> codexRow = item("tool-codex");
        press("checkAgain");
        QTRY_COMPARE(mk.calls(true), QStringList({"run [connect] [--json]"}));
        QTRY_VERIFY(settled());
        QCOMPARE(item("tool-openai"), openaiRow.data());
        QCOMPARE(item("tool-codex"), codexRow.data());
        mk.clear();

        // ChatGPT, through codex: one click.
        write(mk.next, modelsState({"codex"}));
        press("connect-codex");
        QTRY_VERIFY(settled() && item("model-codex"));
        QCOMPARE(mk.calls(), QStringList({"run [connect] [codex]"}));
        QVERIFY(!item("tool-codex"));
        QCOMPARE(mark("model-codex"), QString("openai"));
        QCOMPARE(says("model-codex", "title"), QString("ChatGPT (Codex)"));
        QCOMPARE(says("model-codex", "description"), QString("Takes code, up to standard · on a plan you already pay"));
        QCOMPARE(says("state-codex"), QString("Ready"));
        QCOMPARE(item("tool-openai"), openaiRow.data());
        mk.clear();

        // A model on this computer: the second of the two Ollama has.
        QVERIFY(QMetaObject::invokeMethod(item("pick-ollama"), "activated", Q_ARG(int, 1)));
        write(mk.next, modelsState({"codex", "ollama"}));
        press("connect-ollama");
        QTRY_VERIFY(settled() && item("model-ollama"));
        QCOMPARE(mk.calls(), QStringList({"run [connect] [ollama] [--model=qwen3-coder:latest]"}));
        QCOMPARE(says("model-ollama", "title"), QString("Ollama"));
        QCOMPARE(says("model-ollama", "description"), QString("gemma3:4b · Takes anything, up to simple · on this computer"));
        QVERIFY(!item("connectFound"));   // only Gemini is left to find
        mk.clear();

        // Grok: its key, then which of xAI's models.
        QVERIFY(!item("key-xai"));
        press("connect-xai");
        QTRY_VERIFY(item("key-xai") && item("go-xai"));
        QVERIFY(!item("connect-xai"));
        QCOMPARE(item("find-xai")->isEnabled(), false);   // nothing to ask with yet
        QCOMPARE(item("go-xai")->isEnabled(), false);
        QVERIFY(item("key-xai")->setProperty("text", "sk-secret-123"));
        QCOMPARE(item("find-xai")->isEnabled(), true);
        QCOMPARE(item("go-xai")->isEnabled(), false);     // no model named yet
        // a key the service refuses
        write(mk.dir + "/has.json", R"j({"ok": false, "models": [], "reason": "key", "why": "it refused the key (401)"})j");
        write(mk.dir + "/has.code", "1");
        press("find-xai");
        QTRY_COMPARE(says("offer-xai", "description"), QString("It refused that key."));
        QVERIFY(!item("offered-xai"));
        // ...in the service's own words when it gave some (xAI answers 400, and only its words say it is the key)
        write(mk.dir + "/has.json", R"j({"ok": false, "models": [], "reason": "key", "why": "xAI's API refused that key: Incorrect API key provided.",
                                        "said": "Incorrect API key provided.\nGet one at console.example."})j");
        press("find-xai");
        QTRY_COMPARE(says("offer-xai", "description"), QString("It refused that key: Incorrect API key provided. Get one at console.example."));
        // ...and a key that belongs to another product says whose it is and where the right one comes from
        write(mk.dir + "/has.json", R"j({"ok": false, "models": [], "reason": "key", "why": "That key is for Grok Build, not for xAI's API.",
                                        "said": "Incorrect API key provided.", "key_for": "Grok Build", "key_starts": "xai-", "key_from": "console.x.ai"})j");
        press("find-xai");
        QTRY_COMPARE(says("offer-xai", "description"),
                     QString("That key is for Grok Build. This service needs a key of its own: they start with xai- and come from console.x.ai."));
        QVERIFY(!item("offered-xai"));
        shot(window, "models-key-refused");
        // and one it takes: its models to choose from
        write(mk.dir + "/has.json", R"({"ok": true, "models": ["grok-4", "grok-3-mini"]})");
        write(mk.dir + "/has.code", "0");
        mk.clear();
        press("find-xai");
        QTRY_VERIFY(settled() && item("offered-xai"));
        QCOMPARE(mk.calls(), QStringList({"run [has] [xai] [--json] [--key-stdin]", "stdin [sk-secret-123]"}));
        QVERIFY(!item("typed-xai") && !item("find-xai"));
        QCOMPARE(item("key-xai")->property("text").toString(), QString("sk-secret-123"));   // the look left the form alone
        QCOMPARE(item("go-xai")->isEnabled(), true);
        QVERIFY(QMetaObject::invokeMethod(item("offered-xai"), "activated", Q_ARG(int, 1)));
        shot(window, "models-key");
        write(mk.next, modelsState({"codex", "ollama", "xai"}));
        mk.clear();
        press("go-xai");
        QTRY_VERIFY(settled() && item("model-xai"));
        QCOMPARE(mk.calls(), QStringList({"run [connect] [xai] [--model=grok-3-mini]", "run [key] [xai]", "stdin [sk-secret-123]"}));
        QVERIFY(!item("key-xai") && !item("tool-xai"));
        QCOMPARE(mark("model-xai"), QString("grok"));
        QCOMPARE(says("model-xai", "title"), QString("Grok (xAI)"));
        QCOMPARE(says("model-xai", "description"), QString("grok-4 · Given nothing by itself · paid per use"));
        QCOMPARE(says("state-xai"), QString("Ready"));
        QVERIFY(top("model-xai") < top("tool-openai"));   // what is connected comes first
        // its options are open, for what it takes: nothing until you say
        QVERIFY(item("takes-xai") && item("kind-xai-chat"));
        QCOMPARE(item("kind-xai-chat")->property("on").toBool(), false);
        QVERIFY(!item("upTo-xai"));
        QVERIFY(models.offers().isEmpty());
        mk.clear();
        press("kind-xai-chat");
        QTRY_VERIFY(settled() && !mk.calls().isEmpty());
        QCOMPARE(mk.calls(), QStringList({"run [give] [xai] [chat] [--up-to=simple]"}));
        // a new key for it, from its options
        QVERIFY(item("newKey-xai")->setProperty("text", "sk-new-456"));
        mk.clear();
        press("saveKey-xai");
        QTRY_VERIFY(settled() && !mk.calls().isEmpty());
        QCOMPARE(mk.calls(), QStringList({"run [key] [xai]", "stdin [sk-new-456]"}));
        QCOMPARE(item("newKey-xai")->property("text").toString(), QString());
        mk.clear();

        // One model's options at a time. ChatGPT takes code up to standard: harder too, then nothing.
        press("options-codex");
        QTRY_VERIFY(item("takes-codex"));
        QVERIFY(!item("takes-xai"));
        QCOMPARE(item("kind-codex-code")->property("on").toBool(), true);
        QCOMPARE(item("kind-codex-chat")->property("on").toBool(), false);
        QCOMPARE(item("upTo-codex")->property("currentIndex").toInt(), 1);
        QVERIFY(!item("newKey-codex"));   // it has no key: codex signs in by itself
        QVERIFY(QMetaObject::invokeMethod(item("upTo-codex"), "activated", Q_ARG(int, 2)));
        QTRY_VERIFY(settled() && !mk.calls().isEmpty());
        press("kind-codex-code");
        QTRY_VERIFY(settled() && mk.calls().size() == 2);
        QCOMPARE(mk.calls(), QStringList({"run [give] [codex] [code] [--up-to=complex]", "run [give] [codex] [nothing]"}));
        mk.clear();

        // Test makes one real call and says what came back.
        write(mk.dir + "/test.out", QString::fromUtf8("codex: default (codex) ✗ codex said nothing. Run codex once in a terminal and sign in\n").toUtf8());
        write(mk.dir + "/test.code", "1");
        QVERIFY(!item("tested-codex"));
        press("test-codex");
        QTRY_VERIFY(settled() && item("tested-codex"));
        QCOMPARE(says("tested-codex"), QString("It didn't answer: codex said nothing. Run codex once in a terminal and sign in"));
        QCOMPARE(mk.calls(), QStringList({"run [test] [codex]"}));
        mk.clear();

        // Disconnect asks first.
        press("disconnect-codex");
        QTRY_VERIFY(item("confirmDisconnect-codex"));
        QVERIFY(!item("disconnect-codex") && !item("test-codex"));
        QVERIFY(mk.calls().isEmpty());
        write(mk.next, modelsState({"ollama", "xai"}));
        press("confirmDisconnect-codex");
        QTRY_VERIFY(settled() && item("tool-codex"));
        QCOMPARE(mk.calls(), QStringList({"run [disconnect] [codex]"}));
        QVERIFY(!item("model-codex"));
        mk.clear();

        // The switch that lets Jarvis choose.
        QCOMPARE(says("routingSwitch", "description"), QString("Off. What is connected below takes work once this is on."));
        write(mk.next, modelsState({"ollama", "xai"}, "on"));
        QVERIFY(QMetaObject::invokeMethod(item("routingSwitch"), "toggled", Q_ARG(bool, true)));
        QTRY_VERIFY(settled() && item("routingSwitch")->property("value").toBool());
        QCOMPARE(mk.calls(), QStringList({"run [set] [routing] [on]"}));
        mk.clear();

        // The model a whole chat can run on: switched on with what Ollama has, and changed to another.
        QCOMPARE(item("local-local")->property("value").toBool(), false);
        QVERIFY(says("local-local", "description").startsWith("qwen3-coder through Ollama"));
        QVERIFY(!item("localModel-local"));
        write(mk.next, modelsState({"ollama", "xai"}, "on", true));
        QVERIFY(QMetaObject::invokeMethod(item("local-local"), "toggled", Q_ARG(bool, true)));
        QTRY_VERIFY(settled() && item("local-local")->property("value").toBool());
        QCOMPARE(mk.calls(), QStringList({"run [local] [on] [--name=local]"}));
        QVERIFY(says("local-local", "description").startsWith("gemma3:4b through Ollama"));
        QTRY_VERIFY(item("localModel-local"));
        QCOMPARE(item("localModel-local")->property("currentIndex").toInt(), 0);
        mk.clear();
        QVERIFY(QMetaObject::invokeMethod(item("localModel-local"), "activated", Q_ARG(int, 1)));
        QTRY_VERIFY(settled() && !mk.calls().isEmpty());
        QCOMPARE(mk.calls(), QStringList({"run [local] [on] [--name=local] [--model=qwen3-coder:latest]"}));
        shot(window, "models");

        // A kit that can't say: its words, and no switch to flip.
        QJsonObject broken = QJsonDocument::fromJson(modelsState({})).object();
        broken.insert("error", "~/.config/jarvis/models.json isn't valid JSON (line 3)");
        write(mk.state, QJsonDocument(broken).toJson());
        press("checkAgain");
        QTRY_VERIFY(settled() && item("modelsError"));
        QCOMPARE(says("modelsError", "description"), QString("~/.config/jarvis/models.json isn't valid JSON (line 3)"));
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    void macModelsPaneWithoutTheKit()
    {
        // No kit on this computer: the pane says so and offers nothing to click.
        QTemporaryDir dir;
        Models models{ModelsPaths{}};
        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("models", &models);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData("import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\nimport \"qrc:/settings\"\n"
                        "ApplicationWindow {\n width: 700; height: 500; visible: true; color: theme.canvas\n"
                        " ModelsPane { objectName: \"pane\"; x: 40; y: 20; width: 620 }\n}\n", QUrl("qrc:/MacModelsTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        QTRY_VERIFY(models.loaded());
        for (const char *name : {"routingSwitch", "claudeRow", "planGroup", "hereGroup", "keyGroup", "checkAgain", "connectFound"})
            QVERIFY2(itemsNamed(window, name).isEmpty(), name);
        QVERIFY(itemTitled(window->contentItem(), "what", "These settings"));
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    void macConnectionsShowEachServicesMark()
    {
        // Settings › Connections: every service, connector and MCP server has its own mark
        // (a letter when it has none), faded while it isn't connected; and every connector the
        // Claude account has is listed, not only Gmail, Calendar and Slack.
        QTemporaryDir dir;
        ConnectionPaths paths = connectionPaths(dir);
        script(paths.claude, QString::fromUtf8(
            "#!/bin/sh\n[ \"$2\" = list ] && printf 'claude.ai Gmail: https://g/mcp - ✔ Connected\\n"
            "claude.ai Google Drive: https://d/mcp - ✔ Connected\\n"
            "claude.ai Notion: https://mcp.notion.com/mcp - ! Needs authentication\\n"
            "claude.ai HeyReach: https://h/mcp - ✔ Connected\\n"
            "claude.ai Apollo.io: https://a/mcp - ✔ Connected\\n"
            "claude.ai Instantly: https://i/mcp - ✔ Connected\\n"
            "claude.ai Clay: https://c/mcp - ! Needs authentication\\n"
            "claude.ai Lemlist: https://l/mcp - ✔ Connected\\n"
            "claude.ai Vercel: https://v/mcp - ✔ Connected\\n"
            "claude.ai Hub: https://x/mcp - ✔ Connected\\n"
            "notes: npx -y @notionhq/notion-mcp-server - ✔ Connected\\n"
            "calendar: node /srv/cal.js - ✗ Failed to connect\\n'\nexit 0\n"));
        script(paths.gh, "#!/bin/sh\necho '  ✓ Logged in to github.com account octo (keyring)'\n");
        script(paths.vercel, "#!/bin/sh\nexit 1\n");
        write(paths.claudeJson, R"({"mcpServers":{"notes":{"command":"npx"},"calendar":{"command":"node"}}})");
        Connections connections(paths);
        connections.refresh();
        QTRY_VERIFY(!connections.checking());
        QStringList connectors;
        QHash<QString, QVariantMap> byId;
        for (const auto &s : connections.services()) {
            byId.insert(s.toMap().value("id").toString(), s.toMap());
            if (s.toMap().value("kind").toString() == "connector")
                connectors << s.toMap().value("id").toString() + "=" + s.toMap().value("state").toString();
        }
        // The ids are the ones jarvis-agents gives the same services as an agent's tools. A
        // connector called "Hub" doesn't take the Hub's place.
        QCOMPARE(connectors.join(" "), QString("gmail=ok calendar=off slack=off vercel-mcp=ok drive=ok notion=attention heyreach=ok "
                                                 "apollo-io=ok instantly=ok clay=attention lemlist=ok"));
        QCOMPARE(byId.value("drive").value("name").toString(), QString("Google Drive"));
        QCOMPARE(byId.value("drive").value("what").toString(), QString("Your files: agents search and read them"));
        QCOMPARE(byId.value("heyreach").value("what").toString(), QString("A connector from your Claude account"));
        QCOMPARE(byId.value("notion").value("action").toString(), QString("Sign in"));
        QCOMPARE(byId.value("hub").value("kind").toString(), QString("hub"));
        QCOMPARE(Connections::connectorId("Google Calendar"), QString("calendar"));
        QCOMPARE(Connections::connectorId("  Acme CRM (EU) "), QString("acme-crm-eu"));
        QCOMPARE(Connections::connectorId("—"), QString());

        Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
        Theme theme(dir.path());
        Translator translator(dir.path() + "/language", ":/i18n");
        QStringList problems;
        QtMessageHandler previous = installQmlProblemCatcher(&problems);
        const auto restoreHandler = qScopeGuard([previous] { qInstallMessageHandler(previous); });
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        engine.loadData("import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\nimport \"qrc:/settings\"\n"
                        "ApplicationWindow {\n width: 700; height: 1300; visible: true; color: theme.canvas\n"
                        " ConnectionsPane { objectName: \"pane\"; x: 40; y: 20; width: 620 }\n}\n", QUrl("qrc:/MacConnectionsTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        QTRY_VERIFY(!connections.checking());
        const auto mark = [&](const QString &row) {
            QQuickItem *item = itemsNamed(window, row).value(0);
            const auto tiles = item ? marksUnder(item) : QList<QQuickItem *>();
            return tiles.size() == 1 ? markOf(tiles.first()) : QString("(%1 marks)").arg(tiles.size());
        };
        QTRY_COMPARE(mark("service-drive"), QString("drive"));
        QCOMPARE(mark("service-claude"), QString("claude"));
        QCOMPARE(mark("service-gmail"), QString("gmail"));
        QCOMPARE(mark("service-calendar"), QString("calendar~"));   // not connected: faded
        QCOMPARE(mark("service-slack"), QString("slack~"));
        QCOMPARE(mark("service-github"), QString("github"));
        QCOMPARE(mark("service-vercel"), QString("vercel~"));
        QCOMPARE(mark("service-vercel-mcp"), QString("vercel"));
        QCOMPARE(mark("service-notion"), QString("notion"));        // needs a sign-in: its own row says so
        // The sales tools have their own marks too; a service nobody has a mark for is its letter.
        QCOMPARE(mark("service-heyreach"), QString("heyreach"));
        QCOMPARE(mark("service-apollo-io"), QString("apolloio"));
        QCOMPARE(mark("service-instantly"), QString("instantly"));
        QCOMPARE(mark("service-clay"), QString("clay"));
        QCOMPARE(mark("service-lemlist"), QString("[L]"));
        {
            // A mark that is a whole app icon (HeyReach, Apollo.io) fills its tile; any other sits on it.
            const auto drawn = [&](const QString &row) {
                QQuickItem *tile = marksUnder(itemsNamed(window, row).value(0)).value(0);
                const auto pictures = MacAgentsRig::shown(tile, [](QQuickItem *i) { return i->inherits("QQuickImage"); });
                return pictures.size() == 1 ? QSizeF(pictures.first()->width(), tile->width()) : QSizeF();
            };
            QCOMPARE(drawn("service-heyreach"), QSizeF(28, 28));
            QCOMPARE(drawn("service-apollo-io"), QSizeF(28, 28));
            QCOMPARE(drawn("service-instantly"), QSizeF(18, 28));
            QCOMPARE(drawn("service-gmail"), QSizeF(18, 28));
        }
        QCOMPARE(mark("service-hub"), QString("(plug)~"));
        // The person's own MCP servers: by what they run; "calendar" here is their own script.
        QCOMPARE(mark("server-notes"), QString("notion"));
        QCOMPARE(mark("server-calendar"), QString("[C]~"));
        // The mark sits where the tile was: 28 pt, 12 from the row's edge, the words 52 in.
        QQuickItem *gmail = itemsNamed(window, "service-gmail").value(0);
        QQuickItem *tile = marksUnder(gmail).value(0);
        QCOMPARE(tile->size(), QSizeF(28, 28));
        QCOMPARE(tile->x(), 12.0);
        QCOMPARE(qRound(tile->y() + tile->height() / 2), qRound(gmail->height() / 2));
        shot(window, "connections");
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
    }

    void macNewAgentIsASheetOfTemplates()
    {
        auto rig = macAgentsRig(agentsListNow("agents/list.json"), QSize(1100, 760));
        QVERIFY(rig);
        const TemplatesShell shell = templatesShell(rig->engine.get(), rig->dir);
        QVERIFY(shell.win && shell.connections);
        const QString log = templatesKit(rig->dir, rig->paths);
        QQuickWindow *window = rig->window;
        QObject *picker = rig->tab->findChild<QObject *>("agentTemplates");
        QVERIFY(picker);
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        const auto calls = [&] { return shell.win->property("calls").toStringList(); };
        const auto row = [&](const char *key) { return itemsNamed(window, QString("template-") + key).value(0); };
        const auto textOf = [&](const char *name, QQuickItem *under) {
            const auto found = itemsNamed(window, name, under);
            return found.isEmpty() ? QString() : found.first()->property("text").toString();
        };

        // New Agent (the toolbar's button and the empty page's call the same): a sheet under the toolbar.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QTRY_VERIFY(row("slack-to-tasks") && row("email-replier") && row("inbox-digest") && row("folder-summary"));
        QTest::qWait(350);   // the sheet has faded in
        QVERIFY(calls().isEmpty());
        QCOMPARE(picker->property("y").toInt(), 52);
        QVERIFY(picker->property("height").toReal() <= window->height() - 52 - 24);
        QVERIFY(picker->property("modal").toBool());
        // The Mac controls: a tag for what is on, Mac buttons for the rest, and Mac title case.
        const auto typeOf = [](QQuickItem *item) { return QString::fromLatin1(item->metaObject()->className()); };
        QCOMPARE(itemsNamed(window, "templateOn").size(), 1);
        QVERIFY(typeOf(itemsNamed(window, "templateOn", row("email-replier")).value(0)).startsWith("MacTag_"));
        QQuickItem *switchOn = itemsNamed(window, "templateSwitchOn", row("inbox-digest")).value(0);
        QVERIFY(switchOn);
        QVERIFY(typeOf(switchOn).startsWith("MacButton_"));
        QCOMPARE(switchOn->property("text").toString(), QString("Switch On"));
        QCOMPARE(switchOn->property("kind").toString(), QString("secondary"));
        QCOMPARE(itemsNamed(window, "templatesDescribe").value(0)->property("text").toString(), QString::fromUtf8("Describe Your Own…"));
        // VoiceOver: a template is a button named by what it is, when it runs and what it lacks.
        QTRY_COMPARE(textOf("templateNeeds", row("slack-to-tasks")),
                     QString::fromUtf8("Needs Slack: connect it in Settings › Connections"));
        const auto spoken = [](QQuickItem *item) { return QQmlExpression(qmlContext(item), item, "Accessible.name").evaluate().toString(); };
        QCOMPARE(spoken(row("slack-to-tasks")),
                 QString::fromUtf8("Slack to tasks, Turns what people ask of you in Slack into tasks., Weekdays at 09:00, 13:00 and 17:00, "
                                   "Needs Slack: connect it in Settings › Connections"));
        QCOMPARE(spoken(row("email-replier")),
                 QString::fromUtf8("Email replier, Drafts replies to the email that needs one., Weekdays at 08:00 and 14:00 · Needs Gmail, On"));

        // A click in the sheet stays in the sheet: no agent on the page under it is picked or opened,
        // and the keys still go to the sheet afterwards.
        const QString pickedBefore = rig->tab->property("currentId").toString();
        const QRectF sheet = bodyOf(window)->mapRectToScene(QRectF(0, 0, bodyOf(window)->width(), bodyOf(window)->height()));
        for (qreal y = sheet.top() + 6; y < sheet.bottom() - 6; y += 28) {
            QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, QPointF(sheet.center().x(), y).toPoint());
            QTest::qWait(20);
        }
        QVERIFY(picker->property("opened").toBool());
        QCOMPARE(rig->tab->property("currentId").toString(), pickedBefore);
        QCOMPARE(rig->tab->property("macInspector").toString(), QString());
        QVERIFY(calls().isEmpty());
        QCOMPARE(readFile(log), QByteArray("[templates][--json]\n"));
        picker->setProperty("openKey", "");
        picker->setProperty("currentKey", "");

        // The arrow keys move through them; the one they are on has the filled button; Return switches it on.
        QSignalSpy said(rig->kit.get(), &Kit::done);
        QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Down);
        QCOMPARE(picker->property("currentKey").toString(), QString("inbox-digest"));
        QTRY_COMPARE(itemsNamed(window, "templateSwitchOn", row("inbox-digest")).value(0)->property("kind").toString(), QString("primary"));
        QTest::keyClick(window, Qt::Key_Up);
        QCOMPARE(picker->property("currentKey").toString(), QString("email-replier"));
        QTest::keyClick(window, Qt::Key_Down);
        QFile::remove(log);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(said.count(), 1);
        QCOMPARE(said.first().first().toString(), QString::fromUtf8("Inbox digest is on · Weekdays at 16:45"));
        QCOMPARE(QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts).value(0),
                 QString("[add][--template][inbox-digest][--no-check]"));
        QTRY_COMPARE(itemsNamed(window, "templateOn").size(), 2);

        // A click on Switch On, with the time changed first.
        QFile::remove(log);
        clickOn(window, itemsNamed(window, "templateWhen", row("slack-to-tasks")).value(0));
        QTRY_COMPARE(itemsNamed(window, "templateTime", row("slack-to-tasks")).size(), 1);
        QQuickItem *time = itemsNamed(window, "templateTime", row("slack-to-tasks")).first();
        QVERIFY(typeOf(time).startsWith("MacTextField_"));
        QCOMPARE(time->property("text").toString(), QString("09:00, 13:00, 17:00"));
        time->setProperty("text", "08:15, 12:00");
        clickOn(window, itemsNamed(window, "templateSwitchOn", row("slack-to-tasks")).value(0));
        QTRY_COMPARE(said.count(), 2);
        QCOMPARE(QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts).value(0),
                 QString("[add][--template][slack-to-tasks][--no-check][--at][08:15, 12:00]"));

        // What jarvis-routine says when it won't shows on the template.
        clickOn(window, itemsNamed(window, "templateSwitchOn", row("folder-summary")).value(0));
        QTRY_COMPARE(textOf("templateFailure", row("folder-summary")), QString("Say which folder it watches first."));
        QTRY_COMPARE(itemsNamed(window, "templateFolder", row("folder-summary")).size(), 1);
        itemsNamed(window, "templateFolder", row("folder-summary")).first()->setProperty("text", "/srv/demo/nowhere");
        clickOn(window, itemsNamed(window, "templateSwitchOn", row("folder-summary")).value(0));
        QTRY_COMPARE(textOf("templateFailure", row("folder-summary")),
                     QString("I can't find that folder (/srv/demo/nowhere). Give the full path, like ~/Documents/Contracts."));
        QCOMPARE(said.count(), 2);

        // On a Mac, Connections is a pane of Settings: the note's button opens it there. Esc closes the sheet.
        clickOn(window, itemsNamed(window, "templateConnect", row("slack-to-tasks")).value(0));
        QTRY_VERIFY(!picker->property("opened").toBool());
        QCOMPARE(calls(), QStringList{"settings:connections"});
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QTest::qWait(350);
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!picker->property("opened").toBool());
        // Describe Your Own… is the chat prompt.
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_VERIFY(picker->property("opened").toBool());
        QTRY_VERIFY(!itemsNamed(window, "templatesDescribe").isEmpty());
        QTest::qWait(350);
        clickOn(window, itemsNamed(window, "templatesDescribe").value(0));
        QTRY_VERIFY(!picker->property("opened").toBool());
        QCOMPARE(calls().last(), QString("prompt:Make me a new scheduled agent that "));
    }

    // ---- Agents › Templates on a Mac: the ready-made agents as a page, and making one yours ----

    // A templates listing with fields of one template changed (what the kit says after a change).
    static QByteArray templatesWith(const QByteArray &json, const QString &key, const QJsonObject &fields)
    {
        QJsonObject all = QJsonDocument::fromJson(json).object();
        QJsonArray rows;
        for (const auto &value : all.value("templates").toArray()) {
            QJsonObject row = value.toObject();
            if (row.value("key").toString() == key)
                for (auto it = fields.begin(); it != fields.end(); ++it)
                    row[it.key()] = it.value();
            rows.append(row);
        }
        all["templates"] = rows;
        return QJsonDocument(all).toJson();
    }

    void macAgentsHaveATemplatesPage()
    {
        auto rig = macAgentsRig(agentsListNow("agents/list.json"), QSize(1100, 800));
        QVERIFY(rig);
        const TemplatesShell shell = templatesShell(rig->engine.get(), rig->dir);
        QVERIFY(shell.win && shell.connections);
        QString log = templatesKit(rig->dir, rig->paths);
        QQuickWindow *window = rig->window;
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        const auto calls = [&] { return shell.win->property("calls").toStringList(); };
        const auto named = [&](const QString &name, QQuickItem *in = nullptr) { return itemsNamed(window, name, in).value(0); };
        const auto card = [&](const char *key) { return named(QString("galleryCard-") + key); };
        const auto textOf = [&](const char *name, QQuickItem *in = nullptr) {
            QQuickItem *item = named(name, in);
            return item ? item->property("text").toString() : QString("(not there)");
        };
        const auto words = [&](QQuickItem *in) {
            QStringList all;
            if (in)
                for (QQuickItem *text : MacAgentsRig::shown(in, [](QQuickItem *i) { return i->inherits("QQuickText") && !i->property("text").toString().isEmpty(); }))
                    all << text->property("text").toString();
            return all.join(" | ");
        };
        const auto shownCards = [&] {
            QStringList keys;
            for (const char *key : {"slack-to-tasks", "email-replier", "inbox-digest", "folder-summary"})
                if (card(key))
                    keys << key;
            return keys.join(" ");
        };
        const auto logged = [&] { return QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts); };
        QObject *sheet = nullptr;
        const auto sheetOpen = [&] { return sheet && sheet->property("opened").toBool(); };
        // (shut is gone from the screen: while it fades out it still takes the clicks)
        const auto sheetShut = [&] { return sheet && !sheet->property("visible").toBool(); };

        // The toolbar: Templates is the fourth of Map | Cards | List, where the kit has templates.
        QObject *tools = QQmlExpression(qmlContext(rig->tab), rig->tab, "macToolbar.createObject(parent)").evaluate().value<QObject *>();
        QVERIFY(tools);
        QObject *modes = tools->findChild<QObject *>("agentsModes");
        QVERIFY(modes);
        QCOMPARE(modes->property("model").toStringList(), (QStringList{"Map", "Cards", "List", "Templates"}));
        QVERIFY(rig->body());
        QVERIFY(QMetaObject::invokeMethod(modes, "activated", Q_ARG(int, 3)));
        QCOMPARE(rig->tab->property("mode").toString(), QString("templates"));
        QCOMPARE(modes->property("currentIndex").toInt(), 3);
        delete tools;

        // The page: the kit's templates as cards under their categories, in place of the Map.
        QTRY_COMPARE(shownCards(), QString("slack-to-tasks email-replier inbox-digest folder-summary"));
        sheet = window->findChild<QObject *>("templateSheet");
        QVERIFY(sheet);
        QVERIFY(!rig->body());
        QVERIFY(!named("toolsRail"));
        QVERIFY(logged().contains("[templates][--json]"));
        const QString page = words(rig->tab);
        for (const char *expected : {"Agent Templates", "Ready-made agents. Switch one on as it is, or make it yours first.",
                                     "Tasks", "Email", "Files and code", "All", "On · 1", "Slack to tasks", "Inbox digest",
                                     "One short list of what came in today.", "Describe Your Own…"})
            QVERIFY2(page.contains(QString::fromUtf8(expected)), expected);
        // Each card: the marks of what it works with (what it needs first; one not connected is
        // faded), when it runs, or what it still needs; and whether it is on.
        QTRY_COMPARE(marksOf(card("slack-to-tasks")), QString("slack~ (check)"));
        QCOMPARE(marksOf(card("email-replier")), QString("gmail"));
        QCOMPARE(marksOf(card("inbox-digest")), QString("gmail (globe)"));
        QCOMPARE(marksOf(card("folder-summary")), QString("(folder)"));
        QCOMPARE(textOf("cardWhen", card("slack-to-tasks")), QString("Needs Slack"));
        QCOMPARE(textOf("cardWhen", card("email-replier")), QString("Weekdays at 08:00 and 14:00"));   // Gmail is connected, whatever the kit thought
        QCOMPARE(textOf("cardWhen", card("folder-summary")), QString("When a file lands in the folder"));
        QCOMPARE(textOf("cardState", card("email-replier")), QString("On"));
        QVERIFY(!named("cardState", card("inbox-digest")));
        QVERIFY(!named("cardSwitchOn", card("email-replier")));   // it is on already
        QCOMPARE(textOf("cardSwitchOn", card("inbox-digest")), QString("Switch On"));
        QCOMPARE(textOf("cardCustomise", card("inbox-digest")), QString::fromUtf8("Customise…"));
        const auto spoken = [](QQuickItem *item) { return QQmlExpression(qmlContext(item), item, "Accessible.name").evaluate().toString(); };
        QCOMPARE(spoken(card("slack-to-tasks")),
                 QString("Slack to tasks, Turns what people ask of you in Slack into tasks., Weekdays at 09:00, 13:00 and 17:00, Needs Slack"));
        QCOMPARE(spoken(card("email-replier")), QString("Email replier, Drafts replies to the email that needs one., Weekdays at 08:00 and 14:00, On"));
        // Side by side where there is room, and nothing past the page's edge.
        QCOMPARE(card("email-replier")->mapToScene(QPointF()).y(), card("inbox-digest")->mapToScene(QPointF()).y());
        QVERIFY(card("email-replier")->mapToScene(QPointF()).x() < card("inbox-digest")->mapToScene(QPointF()).x());
        shot(window, "templates-page");

        // The chips narrow it to a category, or to what is on; the search to what the words name
        // (a service's name too).
        clickOn(window, named("galleryChip-email"));
        QTRY_COMPARE(shownCards(), QString("email-replier inbox-digest"));
        clickOn(window, named("galleryChip-on"));
        QTRY_COMPARE(shownCards(), QString("email-replier"));
        clickOn(window, named("galleryChip-all"));
        QTRY_COMPARE(shownCards(), QString("slack-to-tasks email-replier inbox-digest folder-summary"));
        QQuickItem *search = named("gallerySearch");
        QVERIFY(search);
        search->setProperty("text", "gmail today");
        QTRY_COMPARE(shownCards(), QString("inbox-digest"));
        search->setProperty("text", "slack");
        QTRY_COMPARE(shownCards(), QString("slack-to-tasks"));
        search->setProperty("text", "payroll");
        QTRY_COMPARE(shownCards(), QString());
        QVERIFY(named("galleryNone"));
        QVERIFY(words(rig->tab).contains("No template matches"));
        QVERIFY(!named("galleryDescribe"));
        search->setProperty("text", "");
        QTRY_COMPARE(shownCards(), QString("slack-to-tasks email-replier inbox-digest folder-summary"));
        QVERIFY(calls().isEmpty());

        // When the kit says no to a card's Switch On, its words are where they can be read: the sheet.
        script(rig->paths.bin + "/jarvis-routine", QString(
            "#!/bin/sh\n[ \"$1\" = templates ] && cat '%1/templates.json' && exit 0\n"
            "echo 'Gmail is not connected yet. Connect it in Settings, then try again.'\nexit 1\n").arg(rig->dir.path()));
        clickOn(window, named("cardSwitchOn", card("inbox-digest")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);   // the sheet has faded in
        QCOMPARE(textOf("sheetTitle"), QString("Inbox digest"));
        QCOMPARE(textOf("sheetFailure"), QString("Gmail is not connected yet. Connect it in Settings, then try again."));
        QCOMPARE(sheet->property("y").toInt(), 52);
        QVERIFY(sheet->property("modal").toBool());
        QVERIFY(sheet->property("height").toReal() <= window->height() - 52 - 24);
        clickOn(window, named("sheetCancel"));
        QTRY_VERIFY(sheetShut());
        log = templatesKit(rig->dir, rig->paths);

        // Switch On, on a card: the template as it is, in one fixed command.
        QSignalSpy said(rig->kit.get(), &Kit::done);
        QFile::remove(log);
        clickOn(window, named("cardSwitchOn", card("inbox-digest")));
        QTRY_COMPARE(said.count(), 1);
        QCOMPARE(said.first().first().toString(), QString::fromUtf8("Inbox digest is on · Weekdays at 16:45"));
        QCOMPARE(logged().value(0), QString("[add][--template][inbox-digest][--no-check]"));
        QTRY_COMPARE(textOf("cardState", card("inbox-digest")), QString("On"));
        QCOMPARE(textOf("cardWhen", card("inbox-digest")), QString("Weekdays at 16:45"));
        QVERIFY(words(rig->tab).contains(QString::fromUtf8("On · 2")));
        QVERIFY(sheetShut());   // the button's click was the button's: the card under it didn't open the sheet
        // A click on the card itself, anywhere but its buttons, opens the sheet for it.
        clickOn(window, named("cardWhen", card("email-replier")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        QCOMPARE(textOf("sheetTitle"), QString("Email replier"));
        QCOMPARE(textOf("sheetApply"), QString("Save"));
        clickOn(window, named("sheetCancel"));
        QTRY_VERIFY(sheetShut());

        // Customise…: what it does and never does, what it works with, and what can be made theirs.
        clickOn(window, named("cardCustomise", card("slack-to-tasks")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        QCOMPARE(textOf("sheetTitle"), QString("Slack to tasks"));
        QCOMPARE(textOf("sheetNever"), QString("Slack to tasks never sends, posts, pays or deletes without asking."));
        QQuickItem *body = named("sheetTitle")->parentItem()->parentItem();
        QVERIFY(words(body).contains("What Slack to tasks does, in a few lines."));
        QCOMPARE(words(named("sheetMark-slack")), QString::fromUtf8("Slack | Not connected | Connect…"));
        QCOMPARE(words(named("sheetMark-tasks")), QString("Your task list"));
        QCOMPARE(marksOf(named("sheetWorksWith")), QString("slack~ (check)"));
        QCOMPARE(textOf("sheetName"), QString());
        QCOMPARE(named("sheetName")->property("placeholderText").toString(), QString("Slack to tasks"));
        QCOMPARE(textOf("sheetAt"), QString("09:00, 13:00, 17:00"));
        QVERIFY(named("sheetWeekends"));
        QCOMPARE(named("sheetWeekends")->property("checked").toBool(), false);
        QVERIFY(!named("sheetFolder"));
        QVERIFY(!named("sheetFailure"));
        QCOMPARE(textOf("sheetApply"), QString("Switch On"));
        shot(window, "templates-sheet");
        // The sheet is the only thing that listens: a click on the dimmed page beside it, where a
        // card's button is, switches nothing on and opens nothing else.
        QFile::remove(log);
        const QPointF outside = card("folder-summary")->mapToScene(QPointF(30, 150));   // its Customise… button
        QVERIFY(!QRectF(sheet->property("x").toReal(), sheet->property("y").toReal(), sheet->property("width").toReal(),
                        sheet->property("height").toReal()).contains(outside));
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, outside.toPoint());
        QTest::qWait(150);
        QVERIFY(sheetOpen());
        QCOMPARE(textOf("sheetTitle"), QString("Slack to tasks"));
        QVERIFY(!QFile::exists(log));
        // A name, other times, weekends, notes: each goes to the kit as its own argument.
        named("sheetName")->setProperty("text", "Asks from Slack");
        named("sheetAt")->setProperty("text", "08:15, 12:00");
        clickOn(window, named("sheetWeekends"));
        QTRY_COMPARE(named("sheetWeekends")->property("checked").toBool(), true);
        named("sheetNotes")->setProperty("text", "Only the #clients channel.");
        const QJsonObject made{{"state", "on"}, {"routine", "slack-to-tasks"}, {"called", "Asks from Slack"},
                               {"note", "Only the #clients channel."}, {"weekends", true}, {"when", "Every day at 08:15 and 12:00"},
                               {"at", QJsonArray{"08:15", "12:00"}}};
        write(rig->dir.filePath("after-slack-to-tasks.json"), templatesWith(readFile(rig->dir.filePath("templates.json")), "slack-to-tasks", made));
        QFile::remove(log);
        clickOn(window, named("sheetApply"));
        QTRY_COMPARE(said.count(), 2);
        QCOMPARE(said.last().first().toString(), QString::fromUtf8("Asks from Slack is on · Every day at 08:15 and 12:00"));
        QCOMPARE(logged().value(0), QString("[add][--template][slack-to-tasks][--no-check][--at][08:15, 12:00][--weekends]"
                                            "[--name][Asks from Slack][--note][Only the #clients channel.]"));
        QTRY_VERIFY(sheetShut());
        // The card goes by their name for it now (the search finds it by either).
        QTRY_VERIFY(words(card("slack-to-tasks")).contains("Asks from Slack"));
        QVERIFY(!words(card("slack-to-tasks")).contains("Slack to tasks"));
        search->setProperty("text", "slack to tasks");
        QTRY_COMPARE(shownCards(), QString("slack-to-tasks"));
        search->setProperty("text", "");

        // One that is on: the sheet shows what it was made, and Save sends only what changed.
        QTRY_VERIFY(card("slack-to-tasks"));
        clickOn(window, named("cardCustomise", card("slack-to-tasks")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        QCOMPARE(textOf("sheetTitle"), QString("Asks from Slack"));
        QCOMPARE(textOf("sheetName"), QString("Asks from Slack"));
        QCOMPARE(textOf("sheetAt"), QString("08:15, 12:00"));
        QCOMPARE(named("sheetWeekends")->property("checked").toBool(), true);
        QCOMPARE(textOf("sheetNotes"), QString("Only the #clients channel."));
        QCOMPARE(textOf("sheetApply"), QString("Save"));
        // (nothing changed: nothing is asked of the kit)
        QFile::remove(log);
        clickOn(window, named("sheetApply"));
        QTRY_VERIFY(sheetShut());
        QTest::qWait(150);
        QVERIFY(!QFile::exists(log));
        QCOMPARE(said.count(), 2);
        // (other notes: the notes alone)
        clickOn(window, named("cardCustomise", card("slack-to-tasks")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        named("sheetNotes")->setProperty("text", "Lead with what is urgent.");
        clickOn(window, named("sheetApply"));
        QTRY_COMPARE(said.count(), 3);
        QCOMPARE(logged().value(0), QString("[add][--template][slack-to-tasks][--no-check][--note][Lead with what is urgent.]"));
        QTRY_VERIFY(sheetShut());
        // (the name and the notes taken away, and weekdays only again: the template's own name
        // goes back, the notes go empty, and the times go with the days)
        clickOn(window, named("cardCustomise", card("slack-to-tasks")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        named("sheetName")->setProperty("text", "");
        named("sheetNotes")->setProperty("text", "");
        clickOn(window, named("sheetWeekends"));
        QTRY_COMPARE(named("sheetWeekends")->property("checked").toBool(), false);
        QFile::remove(log);
        clickOn(window, named("sheetApply"));
        QTRY_COMPARE(said.count(), 4);
        QCOMPARE(logged().value(0), QString("[add][--template][slack-to-tasks][--no-check][--at][08:15, 12:00][--name][Slack to tasks][--note][]"));
        QTRY_VERIFY(sheetShut());
        // Notes stop at what the kit keeps.
        clickOn(window, named("cardCustomise", card("inbox-digest")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        named("sheetNotes")->setProperty("text", QString(700, 'x'));
        QCOMPARE(textOf("sheetNotes").size(), 600);
        // Esc closes the sheet, and nothing was asked.
        QFile::remove(log);
        QVERIFY(sheet->property("activeFocus").toBool());   // the keys are the sheet's, though a click on the page opened it
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(sheetShut());
        QVERIFY(!QFile::exists(log));

        // One that watches a folder asks for the folder first; what the kit says when it won't stays in the sheet.
        clickOn(window, named("cardSwitchOn", card("folder-summary")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        QCOMPARE(textOf("sheetTitle"), QString("Folder summary"));
        QVERIFY(named("sheetFolder"));
        QVERIFY(!named("sheetAt"));
        QVERIFY(!named("sheetWeekends"));
        QVERIFY(!QFile::exists(log));
        clickOn(window, named("sheetApply"));
        QTRY_COMPARE(textOf("sheetFailure"), QString("Choose the folder it should watch, like ~/Downloads."));
        QVERIFY(!QFile::exists(log));
        named("sheetFolder")->setProperty("text", "/srv/demo/nowhere");
        clickOn(window, named("sheetApply"));
        QTRY_COMPARE(textOf("sheetFailure"), QString("I can't find that folder (/srv/demo/nowhere). Give the full path, like ~/Documents/Contracts."));
        QCOMPARE(logged().value(0), QString("[add][--template][folder-summary][--no-check][--watch][/srv/demo/nowhere]"));
        QVERIFY(sheetOpen());
        QCOMPARE(said.count(), 4);
        QVERIFY(calls().isEmpty());
        // Make Your Own Version…: the chat, starting from this one.
        clickOn(window, named("sheetOwnVersion"));
        QTRY_VERIFY(sheetShut());
        QCOMPARE(calls(), QStringList{QString::fromUtf8("prompt:Make me a new scheduled agent like the “Folder summary” template "
                                                         "(Summarises what lands in a folder.) but ")});

        // A connection it lacks: Connect… goes to Settings › Connections.
        clickOn(window, named("cardCustomise", card("slack-to-tasks")));
        QTRY_VERIFY(sheetOpen());
        QTest::qWait(350);
        QQuickItem *connect = nullptr;
        for (QQuickItem *item : MacAgentsRig::shown(named("sheetMark-slack"), [](QQuickItem *i) { return i->property("kind").toString() == "link"; }))
            connect = item;
        clickOn(window, connect);
        QTRY_VERIFY(sheetShut());
        QCOMPARE(calls().last(), QString("settings:connections"));

        // Describe Your Own…, and New Agent while the templates are in front of the person: the chat.
        // (it is the last thing on the page: the page scrolls to it)
        QQuickItem *describe = named("galleryDescribe");
        QVERIFY(describe);
        QQuickItem *gallery = describe->parentItem();
        while (gallery && !gallery->inherits("QQuickFlickable"))
            gallery = gallery->parentItem();
        QVERIFY(gallery);
        QVERIFY(gallery->property("contentHeight").toReal() > gallery->height());
        gallery->setProperty("contentY", gallery->property("contentHeight").toReal() - gallery->height());
        QTRY_VERIFY(MacAgentsRig::inScene(describe).bottom() <= window->height());
        clickOn(window, describe);
        QTRY_COMPARE(calls().last(), QString("prompt:Make me a new scheduled agent that "));
        gallery->setProperty("contentY", 0);
        const int before = calls().size();
        QVERIFY(QMetaObject::invokeMethod(rig->tab, "newAgent"));
        QTRY_COMPARE(calls().size(), before + 1);
        QVERIFY(!rig->tab->findChild<QObject *>("agentTemplates")->property("opened").toBool());

        // A narrow window: one column, each card whole and inside the page.
        QVERIFY(rig->resize(QSize(520, 700)));
        QTRY_VERIFY(card("email-replier") && card("inbox-digest"));
        QTRY_VERIFY(card("email-replier")->mapToScene(QPointF()).y() < card("inbox-digest")->mapToScene(QPointF()).y());
        for (const char *key : {"slack-to-tasks", "email-replier", "inbox-digest", "folder-summary"}) {
            const QRectF at = MacAgentsRig::inScene(card(key));
            QVERIFY2(at.left() >= 0 && at.right() <= 520, key);
            for (const char *part : {"cardCustomise", "cardWhen"})
                QVERIFY2(at.contains(MacAgentsRig::inScene(named(part, card(key)))), key);
        }
        shot(window, "templates-narrow");

        // Back to the Map: the agents again, with the ones just switched on read from the kit.
        rig->tab->setProperty("mode", "map");
        QTRY_VERIFY(rig->body());
        QVERIFY(!card("email-replier"));
    }

    void slackIsAConnection()
    {
        // Slack is a claude.ai connector, listed with Gmail and Calendar: connected, needing a
        // sign-in, or not there yet, each with what to do about it.
        const auto slackWith = [](const char *line) {
            QTemporaryDir dir;
            ConnectionPaths paths = connectionPaths(dir);
            script(paths.claude, QString::fromUtf8("#!/bin/sh\n[ \"$2\" = list ] && printf 'claude.ai Gmail: https://g/mcp - ✔ Connected\\n%1'\nexit 0\n")
                                     .arg(QString::fromUtf8(line)));
            script(paths.gh, "#!/bin/sh\nexit 1\n");
            script(paths.vercel, "#!/bin/sh\nexit 1\n");
            write(paths.claudeJson, "{}");
            Connections c(paths);
            c.refresh();
            if (!QTest::qWaitFor([&c] { return !c.checking(); }, 5000))
                return QVariantMap();
            QStringList order;
            QVariantMap slack;
            for (const auto &s : c.services()) {
                order << s.toMap().value("id").toString();
                if (order.last() == "slack")
                    slack = s.toMap();
            }
            slack.insert("after", order.value(order.indexOf("slack") - 1));
            return slack;
        };
        QVariantMap slack = slackWith("claude.ai Slack: https://s/mcp - ✔ Connected\\n");
        QCOMPARE(slack.value("name").toString(), QString("Slack"));
        QCOMPARE(slack.value("kind").toString(), QString("connector"));
        QCOMPARE(slack.value("after").toString(), QString("calendar"));
        QCOMPARE(slack.value("state").toString(), QString("ok"));
        QCOMPARE(slack.value("detail").toString(), QString("Connected"));
        QVERIFY(!slack.contains("action"));
        slack = slackWith("claude.ai Slack: https://s/mcp - ! Needs authentication\\n");
        QCOMPARE(slack.value("state").toString(), QString("attention"));
        QCOMPARE(slack.value("action").toString(), QString("Sign in"));
        slack = slackWith("");
        QCOMPARE(slack.value("state").toString(), QString("off"));
        QCOMPARE(slack.value("detail").toString(), QString("Not connected. Connect it on claude.ai, then come back."));
        QCOMPARE(slack.value("action").toString(), QString("Connect"));
    }

    // Windows draws the Mac design (main.cpp: isMac and isWindows both true). What a Mac writes as glyphs
    // Windows writes out, the sidebar's key is Ctrl+B there, "this Mac" reads "this PC", and the shortcut
    // sheet, the palette and the Shortcuts pane load without a complaint. A Mac keeps its glyphs.
    void windowsDrawsTheMacDesignWithItsOwnKeys()
    {
        for (const bool windows : {true, false}) {
            QTemporaryDir dir;
            Backend backend(fakePaths(dir, "#!/bin/sh\nexit 0\n"));
            Kit kit(kitPaths(dir));
            Theme theme(dir.path());
            Translator translator(dir.path() + "/language", ":/i18n");

            static QStringList problems;
            problems.clear();
            static QtMessageHandler previous = nullptr;
            previous = qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &context, const QString &message) {
                if (type != QtDebugMsg && type != QtInfoMsg && !message.contains("MacShadowEffect")
                    && !message.contains("QtQuick.Effects") && !message.contains("roundedScale")
                    && message.contains("qrc:/"))
                    problems << message;
                if (previous)
                    previous(type, context, message);
            });
            const auto restoreHandler = qScopeGuard([] { qInstallMessageHandler(previous); });

            QQmlApplicationEngine engine;
            QQmlContext *context = engine.rootContext();
            context->setContextProperty("translator", &translator);
            context->setContextProperty("theme", &theme);
            context->setContextProperty("backend", &backend);
            context->setContextProperty("kit", &kit);
            context->setContextProperty("mod", windows ? QStringLiteral("Ctrl+") : QStringLiteral("⌘"));
            context->setContextProperty("isMac", true);
            context->setContextProperty("isWindows", windows);
            context->setContextProperty("macUnifiedTitleBar", !windows);
            addActivity(context);
            context->setContextProperty("monoFont", QStringLiteral("monospace"));
            engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
import "qrc:/mac"
import "qrc:/settings"
ApplicationWindow {
    id: shell
    width: 1100; height: 760; visible: true
    property string view: "chat"
    function showView(v) { view = v }
    function openChat(id) {}
    function startNewChat() {}
    function openSettings(tab) {}
    function usePrompt(text) {}
    function toggleSidebar() {}
    function showShortcuts() {}
    readonly property string newChat: Mac.keys("⌘N")
    readonly property string sidebar: Mac.keys("⌃⌘S")
    readonly property string talk: Mac.keys("⌃⌥V")
    readonly property string sentence: Mac.keys("↩ sends, ⇧↩ starts a new line, esc stops Jarvis. ⌘, Settings.")
    readonly property var sidebarCaps: Mac.keycaps(["⌃", "⌘", "S"])
    readonly property string here: Mac.pc("Off on this Mac")
    MacCommandPalette { objectName: "palette"; shell: shell }
    HelpOverlay { objectName: "help"; anchors.fill: parent; visible: true }
    ShortcutsPane { objectName: "shortcuts"; width: 560 }
    MacKeycap { objectName: "cap"; text: "⌘" }
}
)", QUrl("qrc:/WindowsLookTest.qml"));
            QVERIFY(!engine.rootObjects().isEmpty());
            QObject *window = engine.rootObjects().first();
            QObject *palette = window->findChild<QObject *>("palette");
            QObject *cap = window->findChild<QObject *>("cap");
            QObject *shortcuts = window->findChild<QObject *>("shortcuts");
            QVERIFY(palette && cap && shortcuts);
            QVERIFY(QMetaObject::invokeMethod(palette, "open"));
            QTRY_VERIFY(palette->property("opened").toBool());

            if (windows) {
                QCOMPARE(window->property("newChat").toString(), QString("Ctrl+N"));
                QCOMPARE(window->property("sidebar").toString(), QString("Ctrl+B"));   // Win+Ctrl+S is Windows' own
                QCOMPARE(window->property("talk").toString(), QString("Win+Alt+V"));
                QCOMPARE(window->property("sentence").toString(),
                         QString("Enter sends, Shift+Enter starts a new line, Esc stops Jarvis. Ctrl+, Settings."));
                QCOMPARE(window->property("sidebarCaps").toStringList(), QStringList({"Ctrl", "B"}));
                QCOMPARE(window->property("here").toString(), QString("Off on this PC"));
                QCOMPARE(shortcuts->property("macKeys").toList().first().toList().value(1).toString(), QString("Win+Alt+V"));
            } else {
                QCOMPARE(window->property("newChat").toString(), QString("⌘N"));
                QCOMPARE(window->property("sidebar").toString(), QString("⌃⌘S"));
                QCOMPARE(window->property("talk").toString(), QString("⌃⌥V"));
                QCOMPARE(window->property("sidebarCaps").toStringList(), QStringList({"⌃", "⌘", "S"}));
                QCOMPARE(window->property("here").toString(), QString("Off on this Mac"));
                QCOMPARE(shortcuts->property("macKeys").toList().first().toList().value(1).toString(), QString("⌃⌥V"));
            }
            // the keycap's own label
            QString capText;
            for (QObject *child : cap->children())
                if (child->property("text").isValid())
                    capText = child->property("text").toString();
#ifdef Q_OS_MACOS
            QCOMPARE(capText, windows ? QString("Ctrl") : QString("⌘"));
#else
            QCOMPARE(capText, QString("Ctrl"));   // Keys.js goes by the computer: Linux has no ⌘
#endif
            QVERIFY2(problems.isEmpty(), qPrintable(problems.join("\n")));
        }
    }

    void macModelSwitcherRespectsEffortLevels()
    {
        QTemporaryDir dir;
        BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");
        paths.agy = dir.filePath("agy");
        script(paths.agy, QString("#!/bin/sh\n[ \"$1\" = models ] && exec cat '%1'\nexit 0\n")
                              .arg(QString(FIXTURES "/agy-models.txt")));
        Backend backend(paths);
        Theme theme(dir.path());
        theme.setMacLook(true);
        Translator translator(dir.path() + "/language", ":/i18n");
        QQmlApplicationEngine engine;
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        engine.loadData("import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\nimport \"qrc:/chat\"\n"
                        "ApplicationWindow {\n width: 600; height: 700; visible: true\n"
                        " MacModelSwitcher { id: sw; objectName: \"switcher\"; x: 100; y: 500 }\n"
                        " property alias items: sw.items\n"
                        " property alias buttonText: sw.text\n"
                        "}\n",
                        QUrl("qrc:/MacSwitcherTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        QObject *window = engine.rootObjects().first();

        // A model with no effort levels omits the effort suffix and disables the effort list.
        backend.setEffort("high");
        backend.setModel("gemini-pro-orchestrator");
        QCOMPARE(window->property("buttonText").toString(), QString("Orchestrator (Carbon)"));
        const QVariantList noEffortItems = window->property("items").toList();
        bool foundDisabled = false;
        for (const QVariant &entry : noEffortItems) {
            const QVariantMap map = entry.toMap();
            if (map.value("text").toString() == "No effort levels for this model" && !map.value("enabled", true).toBool())
                foundDisabled = true;
        }
        QVERIFY(foundDisabled);

        // A model with partial effort levels shows where unsupported levels fall back.
        backend.setModel("gemini-4-carbon");
        const QVariantList partialItems = window->property("items").toList();
        bool foundFallback = false;
        for (const QVariant &entry : partialItems) {
            const QVariantMap map = entry.toMap();
            if (map.value("effort").toString() == "max" && map.value("text").toString() == "Max (runs at high)")
                foundFallback = true;
        }
        QVERIFY(foundFallback);
    }

    void readReportPreservesPath()
    {
        for (const bool mac : {true, false}) {
            auto rig = kitPagesRig();
            Backend backend(fakePaths(rig->dir, "#!/bin/sh\nexit 0\n"));
            Kit kit(rig->paths);
            Connections connections(connectionPaths(rig->dir));
            const ModelsKit modelsStandIn = modelsKit(rig->dir, modelsState({}));
            Models models(modelsStandIn.paths);
            Theme theme(rig->dir.path());
            theme.setMacLook(mac);
            Translator translator(rig->dir.path() + "/language", ":/i18n");

            QQmlApplicationEngine engine;
            QQmlContext *context = engine.rootContext();
            context->setContextProperty("translator", &translator);
            context->setContextProperty("theme", &theme);
            context->setContextProperty("backend", &backend);
            context->setContextProperty("kit", &kit);
            context->setContextProperty("connections", &connections);
            addActivity(context);
            context->setContextProperty("models", &models);
            context->setContextProperty("mod", mac ? QStringLiteral("⌘") : QStringLiteral("Ctrl+"));
            context->setContextProperty("isMac", mac);
            context->setContextProperty("isWindows", false);
            context->setContextProperty("macUnifiedTitleBar", mac);
            context->setContextProperty("monoFont", QStringLiteral("monospace"));
            engine.load(QUrl("qrc:/Main.qml"));
            QVERIFY(!engine.rootObjects().isEmpty());
            QObject *window = engine.rootObjects().first();
            const QString reportPath = rig->dir.filePath("night.md");
            QVERIFY(QMetaObject::invokeMethod(window, "readReport",
                                              Q_ARG(QVariant, QString("Night shift")),
                                              Q_ARG(QVariant, QString("# Done")),
                                              Q_ARG(QVariant, reportPath)));
            if (mac) {
                QObject *reader = window->findChild<QObject *>("reader");
                QVERIFY(reader);
                QCOMPARE(reader->property("path").toString(), reportPath);
            } else {
                QObject *inspector = window->findChild<QObject *>("inspector");
                QVERIFY(inspector);
                QCOMPARE(inspector->property("filePath").toString(), reportPath);
            }
        }
    }

    void shippedCatalogsAreValid()
    {
        for (const auto &name : QDir(":/i18n").entryList({"*.json"})) {
            QFile file(":/i18n/" + name);
            QVERIFY(file.open(QIODevice::ReadOnly));
            QJsonParseError error;
            QJsonDocument::fromJson(file.readAll(), &error);
            QVERIFY2(error.error == QJsonParseError::NoError, qPrintable(name));
        }
    }

    // ---- Pictures view model logic ----

    void picturesPricingTotalsAndWarning()
    {
        QTemporaryDir dir;
        PicturesPaths paths;
        paths.historyFile = dir.filePath("history.json");
        Pictures pics(paths);

        const QVariantList models{
            QVariantMap{
                {"id", "gemini-nano-banana-3"},
                {"label", "Nano Banana 3"},
                {"sizes", QVariantList{"1K", "2K", "4K", "8K"}},
                {"defaultSize", "1K"},
                {"prices", QVariantMap{{"1K", 0.0336}, {"2K", 0.0504}, {"4K", 0.113}, {"8K", 0.3402}}},
                {"price", 0.0336},
            },
            QVariantMap{
                {"id", "gemini-3-pro-image"},
                {"label", "Nano Banana Pro"},
                {"sizes", QVariantList{"1K", "2K", "4K"}},
                {"defaultSize", "1K"},
                {"prices", QVariantMap{{"1K", 0.134}, {"2K", 0.134}, {"4K", 0.24}}},
                {"price", 0.134},
            },
            QVariantMap{
                {"id", "gemini-3.1-flash-lite-image"},
                {"label", "Nano Banana 2 Lite"},
                {"sizes", QVariantList{}},
                {"prices", QVariantMap{{"1K", 0.0336}}},
                {"price", 0.0336},
            },
        };
        pics.setModelsForTest(models, "gemini-nano-banana-3");

        QCOMPARE(pics.selectedSize(), QString("1K"));
        QCOMPARE(pics.variations(), 1);
        QVERIFY(qFuzzyCompare(pics.unitPrice(), 0.0336));
        QVERIFY(!pics.expensive());

        // 4 variations at 1K -> $0.1344 formatted as "$0.13"
        pics.setVariations(4);
        QVERIFY(qFuzzyCompare(pics.totalPrice(), 0.0336 * 4));
        QCOMPARE(pics.formatUsd(pics.totalPrice()), QString("$0.13"));
        QVERIFY(!pics.expensive());

        // Variations clamp to [1, 4]
        pics.setVariations(99);
        QCOMPARE(pics.variations(), 4);
        pics.setVariations(0);
        QCOMPARE(pics.variations(), 1);

        // 8K exceeds $0.20 per picture -> expensive warning
        pics.setSelectedSize("8K");
        QVERIFY(qFuzzyCompare(pics.unitPrice(), 0.3402));
        QVERIFY(pics.expensive());
        QCOMPARE(pics.formatUsd(pics.totalPrice()), QString("$0.34"));

        // Switching to Pro normalizes unavailable 8K back to default 1K
        pics.setSelectedModel("gemini-3-pro-image");
        QCOMPARE(pics.selectedSize(), QString("1K"));
        QVERIFY(!pics.expensive());
        pics.setSelectedSize("4K");
        QVERIFY(pics.expensive());
        QCOMPARE(pics.formatUsd(pics.totalPrice()), QString("$0.24"));

        // Fixed-size model clears size and stays affordable
        pics.setSelectedModel("gemini-3.1-flash-lite-image");
        QVERIFY(pics.availableSizes().isEmpty());
        QVERIFY(pics.selectedSize().isEmpty());
        QVERIFY(!pics.expensive());
        QCOMPARE(pics.formatUsd(pics.unitPrice(), true), QString("$0.034"));
    }

    void picturesPromptHistoryLast30AndPersistence()
    {
        QTemporaryDir dir;
        PicturesPaths paths;
        paths.historyFile = dir.filePath("pictures-history.json");

        {
            Pictures pics(paths);
            pics.recordPrompt("   ");
            QVERIFY(pics.history().isEmpty());

            for (int i = 1; i <= 35; ++i)
                pics.recordPrompt(QString("Prompt %1").arg(i));

            // Trimmed to last 30, newest first
            QCOMPARE(pics.history().size(), 30);
            QCOMPARE(pics.history().first(), QString("Prompt 35"));
            QCOMPARE(pics.history().last(), QString("Prompt 6"));

            // Re-recording an older prompt promotes it to index 0 without duplicating
            pics.recordPrompt("Prompt 10");
            QCOMPARE(pics.history().size(), 30);
            QCOMPARE(pics.history().first(), QString("Prompt 10"));
            QCOMPARE(pics.history().count("Prompt 10"), 1);
        }

        // Reload from disk preserves exact order and limit
        Pictures reloaded(paths);
        QCOMPARE(reloaded.history().size(), 30);
        QCOMPARE(reloaded.history().first(), QString("Prompt 10"));
        QCOMPARE(reloaded.history().at(1), QString("Prompt 35"));
    }

    void picturesVersionChainEditOf()
    {
        const QVariantList gallery{
            QVariantMap{{"filename", "v2.png"}, {"editOf", "v1.png"}, {"createdAt", "2026-12-15T10:02:00Z"}},
            QVariantMap{{"filename", "v1.png"}, {"editOf", "orig.png"}, {"createdAt", "2026-12-15T10:01:00Z"}},
            QVariantMap{{"filename", "orig.png"}, {"createdAt", "2026-12-15T10:00:00Z"}},
            QVariantMap{{"filename", "other.png"}, {"createdAt", "2026-12-15T09:00:00Z"}},
        };
        // Starting from any node yields Original -> Edit 1 -> Edit 2
        for (const QString &name : {"orig.png", "v1.png", "v2.png"}) {
            const QVariantList chain = Pictures::buildVersionChain(gallery, name);
            QCOMPARE(chain.size(), 3);
            QCOMPARE(chain.at(0).toMap().value("filename").toString(), QString("orig.png"));
            QCOMPARE(chain.at(1).toMap().value("filename").toString(), QString("v1.png"));
            QCOMPARE(chain.at(2).toMap().value("filename").toString(), QString("v2.png"));
        }
        QCOMPARE(Pictures::buildVersionChain(gallery, "other.png").size(), 1);
    }

    void picturesHiddenByDefaultAndPersistsInSettings()
    {
        QTemporaryDir dir;
        const BackendPaths paths = fakePaths(dir, "#!/bin/sh\nexit 0\n");

        // Hidden by default
        {
            Backend b(paths);
            QVERIFY(!b.showPictures());
            QSignalSpy spy(&b, &Backend::settingsChanged);
            b.setShowPictures(true);
            QVERIFY(b.showPictures());
            QCOMPARE(spy.count(), 1);
        }

        // Persisted in settings.json across restarts
        {
            Backend b(paths);
            QVERIFY(b.showPictures());
            b.setShowPictures(false);
            QVERIFY(!b.showPictures());
        }
        {
            Backend b(paths);
            QVERIFY(!b.showPictures());
        }

        // CLI --view pictures is accepted
        QVERIFY(ViewRequests::views().contains("pictures"));
    }

private:
    // ---- The Agents tab on screen: AgentsView.qml in an offscreen window,
    // with a real Kit over a fake jarvis-agents that logs every call ----
    struct AgentsTabRig {
        QTemporaryDir dir;
        QString log;
        std::unique_ptr<Translator> translator;
        std::unique_ptr<QQmlPropertyMap> theme;
        std::unique_ptr<Kit> kit;
        std::unique_ptr<QQmlApplicationEngine> engine;
        QQuickWindow *window = nullptr;
        QQuickItem *tab = nullptr;

        ~AgentsTabRig()
        {
            engine.reset();
            if (translator)
                QCoreApplication::removeTranslator(translator.get());
        }
        // An expression in AgentsView.qml's own scope: its properties, and the
        // ids inside it (panel, suggestions, map), as the panel's context sees them.
        QVariant eval(const QString &expression) const
        {
            QObject *inside = tab->findChild<QObject *>("agentPanel");
            QQmlExpression e(qmlContext(inside), tab, expression);
            const QVariant value = e.evaluate();
            if (e.hasError())
                qWarning("%s: %s", qPrintable(expression), qPrintable(e.error().toString()));
            return value;
        }
        // Items on screen whose QML type starts with `type` (QQuickText, AgentButton).
        QList<QQuickItem *> visibleItems(const QString &type) const
        {
            QList<QQuickItem *> found;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (!item->isVisible() || item->opacity() <= 0)
                    return;
                if (QString::fromLatin1(item->metaObject()->className()).startsWith(type))
                    found << item;
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(window->contentItem());
            return found;
        }
        QList<QQuickItem *> visibleTexts() const { return visibleItems("QQuickText"); }
    };

    static QByteArray agentsTabSuggestions()
    {
        const QJsonArray items{
            QJsonObject{{"id", "s-1201-q1"}, {"kind", "question"}, {"title", "Book the review on Wednesday?"},
                        {"detail", "It came up in three wraps."}, {"answers", QJsonArray{"Yes, book it", "No"}},
                        {"from", "eod"}, {"to", "eod"}, {"status", "pending"}},
            QJsonObject{{"id", "s-1201-n1"}, {"kind", "note"}, {"title", "Tell the wrap the 16:00 moved"},
                        {"detail", "The calendar refresh saw it move."}, {"from", "review"}, {"to", "eod"},
                        {"status", "pending"}},
            QJsonObject{{"id", "s-1201-j1"}, {"kind", "question"}, {"title", "Start a job: Archive last month's notes"},
                        {"detail", "You in a quick chat: tidy up\n\nArchive last month's notes into notes/archive."},
                        {"answers", QJsonArray{"Yes, go ahead", "No"}}, {"from", "afternoon"}, {"to", "afternoon"},
                        {"status", "pending"}},
            QJsonObject{{"id", "s-1201-i1"}, {"kind", "improve"}, {"title", "Skip the nudge when no task is open"},
                        {"detail", "Exit early instead of failing."}, {"to", "afternoon"}, {"status", "pending"}},
            QJsonObject{{"id", "s-1201-i2"}, {"kind", "improve"}, {"title", "Water less after rain"},
                        {"detail", "Read the forecast first."}, {"to", "garden"}, {"status", "applying"}},
        };
        return QJsonDocument(QJsonObject{{"items", items}, {"settings", QJsonObject{}}}).toJson();
    }

    // A kit in a temp directory with every command the pages read, as fake scripts.
    struct KitPagesRig {
        QTemporaryDir dir;
        KitPaths paths;
    };
    std::unique_ptr<KitPagesRig> kitPagesRig()
    {
        auto rig = std::make_unique<KitPagesRig>();
        QDir root(rig->dir.path());
        rig->paths = kitPaths(rig->dir);
        const KitPaths &paths = rig->paths;
        const QString today = QDate::currentDate().toString("yyyy-MM-dd");
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{\"voice\": true, \"wake\": true, \"agents\": 1, \"focus\": \"\"}'\n");
        write(root.filePath("prs.json"),
              "[{\"repo\": \"site\", \"agent\": \"site\", \"number\": 7, \"title\": \"Fix the header\", \"url\": \"https://example.com/7\","
              " \"branch\": \"fix/header\", \"created\": \"" + today.toUtf8() + "\", \"checks\": \"failing\"}]");
        write(root.filePath("backlog.json"),
              "[{\"id\": \"b1\", \"section\": \"Website\", \"agent\": \"site\", \"owner\": \"Jarvis\", \"title\": \"Add a FAQ\", \"startable\": true}]");
        script(paths.bin + "/jarvis-backlog", QString("#!/bin/sh\ncase \"$1\" in\nprs) cat '%1';;\nlist) cat '%2';;\n*) echo ok;;\nesac\n")
                                                  .arg(root.filePath("prs.json"), root.filePath("backlog.json")));
        script(paths.bin + "/jtask", "#!/bin/sh\necho '{\"tasks\": [{\"id\": 1, \"text\": \"Tidy the README\", \"owner\": \"claude\", \"project\": \"site\"}]}'\n");
        script(paths.bin + "/jarvis-stats", "#!/bin/sh\necho '{\"asks\": 12, \"tokens\": 1840000, \"cost\": 0.5, \"instant\": 3,"
                                            " \"byVia\": {\"wake\": 4, \"typed\": 8}, \"features\": [{\"name\": \"Voice\", \"calls\": 4, \"tokens\": 1000, \"cost\": 0.1}]}'\n");
        script(paths.bin + "/jarvis-insights", "#!/bin/sh\necho '{\"asks\": 12, \"intents\": [{\"name\": \"Unclear\", \"count\": 2}], \"tips\": [\"Say brief me.\"]}'\n");
        write(root.filePath("list.json"), fixture("agents/list.json").replace("REPORT_PATH", "").replace("\"reviewRunning\": true", "\"reviewRunning\": false")
                                              .replace("\"theme\": \"hud\"", "\"theme\": \"plain\""));
        write(root.filePath("suggestions.json"), agentsTabSuggestions());
        script(paths.bin + "/jarvis-agents", QString("#!/bin/sh\ncase \"$1\" in\nlist) cat '%1';;\nsuggestions) cat '%2';;\n"
                                                     "chat) echo '{\"messages\": []}';;\n*) echo ok;;\nesac\n")
                                                 .arg(root.filePath("list.json"), root.filePath("suggestions.json")));
        QDir().mkpath(paths.briefs);
        write(paths.briefs + "/" + today + ".md",
              "## Good morning\n\nOne thing today.\n\n**Calendar**\n- 23:58 Late call (moved from 22:00)\n\n**Overnight**\n- A README was tidied.\n");
        return rig;
    }

    std::unique_ptr<AgentsTabRig> agentsTab(const QByteArray &suggestions, QSize size = {1100, 760},
                                            const QString &language = "en")
    {
        auto rig = std::make_unique<AgentsTabRig>();
        QDir root(rig->dir.path());
        rig->log = root.filePath("agents.log");
        write(root.filePath("list.json"), fixture("agents/list.json")
                                              .replace("REPORT_PATH", "")
                                              .replace("\"reviewRunning\": true", "\"reviewRunning\": false")
                                              .replace("\"theme\": \"hud\"", "\"theme\": \"plain\"")
                                              .replace("\"title\": \"Reports\"", "\"title\": \"My reports\""));
        write(root.filePath("suggestions.json"), suggestions);
        const KitPaths paths = kitPaths(rig->dir);
        script(paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(paths.bin + "/jarvis-agents", QString(
            "#!/bin/sh\nline=; for a in \"$@\"; do line=\"$line[$a]\"; done\necho \"$line\" >> '%1'\ncase \"$1\" in\n"
            "list) cat '%2';;\nsuggestions) cat '%3';;\nchat) echo '{\"messages\": []}';;\n*) echo ok;;\nesac\n")
            .arg(rig->log, root.filePath("list.json"), root.filePath("suggestions.json")));
        write(root.filePath("language"), language.toUtf8() + "\n");
        rig->translator = std::make_unique<Translator>(root.filePath("language"), ":/i18n");
        QCoreApplication::installTranslator(rig->translator.get());
        // The window's own theme gives its colours as text, as Theme does.
        rig->theme = std::make_unique<QQmlPropertyMap>();
        const QVariantMap colours{{"accent", "#7aa2f7"}, {"accentForeground", "#000000"}, {"background", "#1a1b26"},
                                  {"surface", "#24283b"}, {"sidebar", "#16161e"}, {"foreground", "#c0caf5"},
                                  {"strong", "#ffffff"}, {"muted", "#9aa5ce"}, {"selection", "#33467c"},
                                  {"danger", "#f7768e"}};
        for (auto it = colours.cbegin(); it != colours.cend(); ++it)
            rig->theme->insert(it.key(), it.value());
        rig->theme->insert("dark", true);
        rig->theme->insert("radius", 6);
        rig->kit = std::make_unique<Kit>(paths);
        static const bool styled = [] { QQuickStyle::setStyle("Material"); return true; }();
        Q_UNUSED(styled);
        rig->engine = std::make_unique<QQmlApplicationEngine>();
        QQmlContext *context = rig->engine->rootContext();
        context->setContextProperty("translator", rig->translator.get());
        context->setContextProperty("theme", rig->theme.get());
        context->setContextProperty("kit", rig->kit.get());
        context->setContextProperty("mod", QStringLiteral("Ctrl+"));
        context->setContextProperty("isMac", false);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        rig->engine->loadData(QStringLiteral(
            "import QtQuick\nimport QtQuick.Controls\nimport QtQuick.Controls.Material\nimport \"qrc:/\"\n"
            "ApplicationWindow {\n width: %1; height: %2; visible: true; color: theme.background\n"
            " Material.theme: Material.Dark\n"
            " Row { anchors.fill: parent\n  Item { width: 69; height: parent.height }\n"
            "  AgentsView { objectName: \"agentsTab\"; width: parent.width - 69; height: parent.height; appTheme: theme }\n"
            " }\n}\n").arg(size.width()).arg(size.height()).toUtf8(), QUrl("qrc:/AgentsTabTest.qml"));
        if (rig->engine->rootObjects().isEmpty())
            return nullptr;
        rig->window = qobject_cast<QQuickWindow *>(rig->engine->rootObjects().first());
        rig->tab = rig->window ? rig->window->findChild<QQuickItem *>("agentsTab") : nullptr;
        Kit *kit = rig->kit.get();
        if (!rig->tab || !QTest::qWaitFor([kit] { return kit->agentsView().value("agents").toList().size() > 0
                                                         && kit->agentSuggestions().size() > 0; }, 5000))
            return nullptr;
        QTest::qWait(200);
        return rig;
    }

    // The Agents tab alone in a window, as a Mac shows it in the Plain look: the window is the
    // page (pages/MacAgents.qml), so the window's size is the page's. The agents come from a
    // fake jarvis-agents that prints this list.
    struct MacAgentsRig {
        QTemporaryDir dir;
        KitPaths paths;
        std::unique_ptr<Backend> backend;
        std::unique_ptr<Kit> kit;
        std::unique_ptr<Theme> theme;
        std::unique_ptr<Translator> translator;
        std::unique_ptr<QQmlApplicationEngine> engine;
        QQuickWindow *window = nullptr;
        QQuickItem *tab = nullptr;

        static QRectF inScene(const QQuickItem *item) { return item->mapRectToScene(QRectF(0, 0, item->width(), item->height())); }
        static QString idOf(const QQuickItem *row)
        {
            const QVariant agent = row->property("agent");
            return (agent.userType() == qMetaTypeId<QJSValue>() ? agent.value<QJSValue>().toVariant() : agent).toMap().value("id").toString();
        }
        // Items on screen under `from` that `fits` picks.
        static QList<QQuickItem *> shown(QQuickItem *from, const std::function<bool(QQuickItem *)> &fits)
        {
            QList<QQuickItem *> found;
            std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
                if (!item->isVisible() || item->opacity() <= 0)
                    return;
                if (fits(item))
                    found << item;
                for (QQuickItem *child : item->childItems())
                    walk(child);
            };
            walk(from);
            return found;
        }
        // The item on screen whose QML type starts so ("MacAgentsMap_"), under `from` or the tab.
        QQuickItem *typed(const char *type, QQuickItem *from = nullptr) const
        {
            const auto found = shown(from ? from : tab, [type](QQuickItem *item) {
                return QString::fromLatin1(item->metaObject()->className()).startsWith(QLatin1String(type));
            });
            return found.isEmpty() ? nullptr : found.first();
        }
        // The Map or the Cards, whichever shows, and the Flickable around it.
        QQuickItem *body() const
        {
            QQuickItem *map = typed("MacAgentsMap_");
            return map ? map : typed("MacAgentCards_");
        }
        QQuickItem *flick() const
        {
            const auto found = shown(tab, [](QQuickItem *item) { return item->property("sideways").isValid(); });
            return found.isEmpty() ? nullptr : found.first();
        }
        // The agents on screen: the Map's rows or the Cards' cards.
        QList<QQuickItem *> rows() const
        {
            QQuickItem *in = body();
            return in ? shown(in, [](QQuickItem *item) { return item->property("agent").isValid() && item->property("selected").isValid(); })
                      : QList<QQuickItem *>();
        }
        QQuickItem *row(const QString &id) const
        {
            for (QQuickItem *item : rows())
                if (idOf(item) == id)
                    return item;
            return nullptr;
        }
        bool resize(QSize page)
        {
            window->resize(page);
            const bool done = QTest::qWaitFor([&] { return tab->width() == page.width() && tab->height() == page.height(); }, 3000);
            QTest::qWait(120);   // the page keeps the selected agent beside the inspector a moment later
            return done;
        }
    };
    // An agents list fixture with its times moved to now (the fixtures' clock stands at
    // 1796110200), in the Plain look and with no review running: "Ran 1 h ago", not days ago.
    static QByteArray agentsListNow(const QString &name)
    {
        QJsonObject all = QJsonDocument::fromJson(fixture(name).replace("REPORT_PATH", "")).object();
        const qint64 ahead = QDateTime::currentSecsSinceEpoch() - 1796110200;
        QJsonArray agents;
        for (const auto &value : all.value("agents").toArray()) {
            QJsonObject a = value.toObject();
            for (const char *key : {"lastRun", "nextRun"})
                if (a.value(key).isDouble())
                    a[key] = a.value(key).toDouble() + ahead;
            agents.append(a);
        }
        all["agents"] = agents;
        all["nextReview"] = all.value("nextReview").toDouble() + ahead;
        all["reviewRunning"] = false;
        all["theme"] = "plain";
        return QJsonDocument(all).toJson();
    }
    std::unique_ptr<MacAgentsRig> macAgentsRig(const QByteArray &list, QSize page)
    {
        auto rig = std::make_unique<MacAgentsRig>();
        QDir root(rig->dir.path());
        rig->paths = kitPaths(rig->dir);
        write(root.filePath("list.json"), list);
        write(root.filePath("suggestions.json"), agentsTabSuggestions());
        script(rig->paths.bin + "/jarvis-ctl", "#!/bin/sh\necho '{}'\n");
        script(rig->paths.bin + "/jarvis-agents", QString("#!/bin/sh\ncase \"$1\" in\nlist) cat '%1';;\nsuggestions) cat '%2';;\n"
                                                          "chat) echo '{\"messages\": []}';;\n*) echo ok;;\nesac\n")
                                                      .arg(root.filePath("list.json"), root.filePath("suggestions.json")));
        rig->backend = std::make_unique<Backend>(fakePaths(rig->dir, "#!/bin/sh\nexit 0\n"));
        rig->kit = std::make_unique<Kit>(rig->paths);
        rig->theme = std::make_unique<Theme>(rig->dir.path());
        rig->translator = std::make_unique<Translator>(rig->dir.path() + "/language", ":/i18n");
        rig->engine = std::make_unique<QQmlApplicationEngine>();
        QQmlContext *context = rig->engine->rootContext();
        context->setContextProperty("translator", rig->translator.get());
        context->setContextProperty("theme", rig->theme.get());
        context->setContextProperty("backend", rig->backend.get());
        context->setContextProperty("kit", rig->kit.get());
        context->setContextProperty("mod", QStringLiteral("⌘"));
        context->setContextProperty("isMac", true);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", true);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        addActivity(context);
        rig->engine->loadData(QStringLiteral(
            "import QtQuick\nimport QtQuick.Controls\nimport \"qrc:/\"\n"
            "ApplicationWindow {\n width: %1; height: %2; visible: true; color: theme.canvas\n"
            " AgentsView { objectName: \"agents\"; anchors.fill: parent; appTheme: theme }\n}\n")
            .arg(page.width()).arg(page.height()).toUtf8(), QUrl("qrc:/MacAgentsFitTest.qml"));
        if (rig->engine->rootObjects().isEmpty())
            return nullptr;
        rig->window = qobject_cast<QQuickWindow *>(rig->engine->rootObjects().first());
        rig->tab = rig->window ? rig->window->findChild<QQuickItem *>("agents") : nullptr;
        Kit *kit = rig->kit.get();
        if (!rig->tab || !QTest::qWaitFor([kit] { return kit->agentsView().value("agents").toList().size() > 0
                                                         && kit->agentSuggestions().size() > 0; }, 5000))
            return nullptr;
        if (!rig->tab->property("macPlain").toBool() || !QTest::qWaitFor([&] { return rig->body() && rig->flick(); }, 3000))
            return nullptr;
        return rig->resize(page) ? std::move(rig) : nullptr;
    }

    // How the Agents page (Mac, Plain) has laid out its Map or its Cards, and anything wrong
    // with where the agents are: one missing, two overlapping, one too short to click, one out
    // of view on a page that doesn't scroll, or one that rowTop() (which the arrow keys use to
    // keep an agent in view) places somewhere else. For the Map, anything wrong with its
    // picture too (see lookAtPicture).
    struct AgentsLook {
        int density = -1, columns = 0, links = 0;
        QString arrangement;   // the Map's: sides, hub, tree, corner or stack
        QString places;        // the Map's: where each group is
        bool core = false, legend = false, scrolls = false;
        qreal viewHeight = 0, tallestGroup = 0;
        QStringList problems;
    };
    static AgentsLook lookAt(const MacAgentsRig &rig, int agents) { return lookAt(rig.body(), rig.flick(), agents); }
    // `body` is the Map or the Cards, `flick` the Flickable around it.
    static AgentsLook lookAt(QQuickItem *body, QQuickItem *flick, int agents)
    {
        AgentsLook look;
        if (!body || !flick) {
            look.problems << "no map or cards on the page";
            return look;
        }
        look.density = body->property("density").toInt();
        look.columns = body->property("columns").toInt();
        look.arrangement = body->property("arrangement").toString();
        const auto text = [&](const QString &words) {
            return !MacAgentsRig::shown(body, [&](QQuickItem *item) {
                return item->inherits("QQuickText") && item->property("text").toString() == words; }).isEmpty();
        };
        look.core = text("Jarvis");
        look.legend = text("Improvement");
        for (QQuickItem *card : MacAgentsRig::shown(body, [](QQuickItem *item) {
                 return QString::fromLatin1(item->metaObject()->className()).startsWith("MacCard_"); }))
            look.tallestGroup = std::max(look.tallestGroup, card->height());
        const QRectF view = MacAgentsRig::inScene(flick).adjusted(-0.5, -0.5, 0.5, 0.5);
        look.viewHeight = flick->height();
        look.scrolls = flick->property("contentHeight").toReal() > flick->height() + 0.5;
        const QList<QQuickItem *> rows = MacAgentsRig::shown(body, [](QQuickItem *item) {
            return item->property("agent").isValid() && item->property("selected").isValid(); });
        if (rows.size() != agents)
            look.problems << QString("%1 agents on the page, not %2").arg(rows.size()).arg(agents);
        for (int i = 0; i < rows.size(); ++i) {
            const QString id = MacAgentsRig::idOf(rows[i]);
            const QRectF r = MacAgentsRig::inScene(rows[i]);
            if (r.height() < 28 || r.width() < 120)
                look.problems << QString("%1 is %2 x %3").arg(id).arg(r.width()).arg(r.height());
            if (!look.scrolls && !view.contains(r))
                look.problems << QString("%1 is out of view (%2 to %3 of %4)").arg(id).arg(r.top()).arg(r.bottom()).arg(view.bottom());
            if (r.left() < view.left() || r.right() > view.right())
                look.problems << QString("%1 is cut off at the side (%2 to %3 of %4)").arg(id).arg(r.left()).arg(r.right()).arg(view.right());
            for (int j = 0; j < i; ++j)
                if (r.intersects(MacAgentsRig::inScene(rows[j])))
                    look.problems << QString("%1 overlaps %2").arg(id, MacAgentsRig::idOf(rows[j]));
            QVariant top;
            QMetaObject::invokeMethod(body, "rowTop", Q_RETURN_ARG(QVariant, top), Q_ARG(QVariant, id));
            const QVariantMap t = plain(top).toMap();
            const QRectF told(t.value("x").toReal(), t.value("y").toReal(), t.value("w").toReal(), t.value("h").toReal());
            const QRectF in = rows[i]->mapRectToItem(body, QRectF(0, 0, rows[i]->width(), rows[i]->height()));
            if (qAbs(told.y() - in.y()) > 0.5 || qAbs(told.height() - in.height()) > 0.5
                || !told.adjusted(-0.5, 0, 0.5, 0).contains(QRectF(in.x(), told.y(), in.width(), told.height())))
                look.problems << QString("rowTop puts %1 at %2,%3 (%4 x %5), it is at %6,%7 (%8 x %9)").arg(id)
                                     .arg(told.x()).arg(told.y()).arg(told.width()).arg(told.height())
                                     .arg(in.x()).arg(in.y()).arg(in.width()).arg(in.height());
        }
        if (!look.arrangement.isEmpty())
            lookAtPicture(body, view, look);
        return look;
    }
    // A value QML handed over, as plain lists and maps.
    static QVariant plain(const QVariant &value)
    {
        return value.userType() == qMetaTypeId<QJSValue>() ? value.value<QJSValue>().toVariant() : value;
    }
    // The Map's picture, and anything wrong with it: a group over another, over the core or
    // off the Map's side; the core out of view on a page that doesn't scroll; a group with no
    // line from the core, or a line that doesn't start on the core's ring and end at its group.
    static void lookAtPicture(QQuickItem *map, const QRectF &view, AgentsLook &look)
    {
        const qreal cardWidth = map->property("cardWidth").toReal(), ring = map->property("ring").toReal();
        const QPointF centre(map->property("cx").toReal(), map->property("cy").toReal());
        const QRectF core(centre.x() - 88, centre.y() - 88, 176, 176);
        QMap<QString, QRectF> groups;
        for (const QVariant &one : plain(map->property("placed")).toList()) {
            const QVariantMap p = one.toMap();
            const QString key = p.value("block").toMap().value("key").toString();
            const QRectF r(p.value("x").toReal(), p.value("y").toReal(), cardWidth, p.value("h").toReal());
            if (r.left() < -0.5 || r.right() > map->width() + 0.5)
                look.problems << QString("the group %1 is off the map (%2 to %3 of %4)").arg(key).arg(r.left()).arg(r.right()).arg(map->width());
            if (look.core && r.intersects(core))
                look.problems << QString("the group %1 lies over the core").arg(key);
            for (auto other = groups.cbegin(); other != groups.cend(); ++other)
                if (r.intersects(other.value()))
                    look.problems << QString("the group %1 lies over %2").arg(key, other.key());
            groups.insert(key, r);
        }
        for (auto group = groups.cbegin(); group != groups.cend(); ++group)
            look.places += QString("%1 %2,%3 ").arg(group.key()).arg(group.value().x()).arg(group.value().y());
        const QList<QQuickItem *> links = MacAgentsRig::shown(map, [](QQuickItem *item) {
            return item->property("path").isValid() && item->property("links").isValid(); });
        look.links = links.size();
        if (!look.core) {
            if (!links.isEmpty())
                look.problems << QString("%1 lines and no core").arg(links.size());
            return;
        }
        if (!look.scrolls && !view.contains(map->mapRectToScene(core)))
            look.problems << "the core is out of view";
        static const QRegularExpression number("-?\\d+(?:\\.\\d+)?");
        QSet<QString> linked;
        for (QQuickItem *link : links) {
            const QString key = link->property("key").toString();
            QList<qreal> n;
            for (auto found = number.globalMatch(link->property("path").toString()); found.hasNext();)
                n << found.next().captured().toDouble();
            if (n.size() < 4 || !groups.contains(key)) {
                look.problems << QString("a line to %1: %2").arg(key, link->property("path").toString());
                continue;
            }
            const QPointF from(n[0], n[1]), to(n[n.size() - 2], n[n.size() - 1]);
            if (qAbs(QLineF(centre, from).length() - ring) > 1)
                look.problems << QString("the line to %1 starts off the core's ring, at %2,%3").arg(key).arg(from.x()).arg(from.y());
            if (!groups.value(key).adjusted(-0.5, -0.5, 0.5, 0.5).contains(to))
                look.problems << QString("the line to %1 ends off it, at %2,%3").arg(key).arg(to.x()).arg(to.y());
            linked << key;
        }
        for (auto group = groups.cbegin(); group != groups.cend(); ++group)
            if (!linked.contains(group.key()))
                look.problems << QString("no line to the group %1").arg(group.key());
    }
    // The agents' ids in the order the Map says they read (the arrow keys' order).
    static QStringList agentsMapOrder(QQuickItem *map)
    {
        QStringList ids;
        for (const QVariant &agent : plain(map->property("order")).toList())
            ids << agent.toMap().value("id").toString();
        return ids;
    }

    static QByteArray fixture(const QString &name)
    {
        return readFile(QString(FIXTURES) + "/" + name);
    }

    static QByteArray readFile(const QString &path)
    {
        QFile file(path);
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    }

    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(contents);
    }

    static int indexOf(const QList<ChatEvent> &events, ChatEvent::Kind kind)
    {
        for (int i = 0; i < events.size(); ++i)
            if (events[i].kind == kind)
                return i;
        return -1;
    }

    static void script(const QString &path, const QString &body)
    {
        QDir().mkpath(QFileInfo(path).absolutePath());
        write(path, body.toUtf8());
        QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }

    // A stand-in for the kit's jarvis-models. `connect --json` gives state.json; anything else
    // is written to a log (its arguments, and for has and key what came on standard input),
    // and a change puts next.json in state.json's place when there is one.
    struct ModelsKit {
        QString dir, log, state, next;
        ModelsPaths paths;
        // What was asked, in order; without the looks (`connect --json`) unless looks is true.
        QStringList calls(bool looks = false) const
        {
            QStringList lines;
            for (const QString &line : QString::fromUtf8(readFile(log)).split('\n', Qt::SkipEmptyParts))
                if (looks || line != "run [connect] [--json]")
                    lines << line;
            return lines;
        }
        void clear() const { QFile::remove(log); }
    };
    static ModelsKit modelsKit(const QTemporaryDir &dir, const QByteArray &state)
    {
        ModelsKit mk;
        mk.dir = dir.filePath("models-kit");
        QDir().mkpath(mk.dir);
        mk.log = mk.dir + "/log";
        mk.state = mk.dir + "/state.json";
        mk.next = mk.dir + "/next.json";
        mk.paths.program = mk.dir + "/jarvis-models";
        write(mk.state, state);
        write(mk.dir + "/has.json", R"({"ok": true, "models": []})");
        write(mk.dir + "/has.code", "0");
        write(mk.dir + "/test.out", "");
        write(mk.dir + "/test.code", "0");
        script(mk.paths.program, "#!/bin/sh\nD='" + mk.dir + "'\n"
               "{ printf 'run'; for a in \"$@\"; do printf ' [%s]' \"$a\"; done; echo; } >> \"$D/log\"\n"
               "if [ \"$1 $2\" = 'connect --json' ]; then cat \"$D/state.json\"; exit 0; fi\n"
               "case \"$1\" in has|key) printf 'stdin [%s]\\n' \"$(cat)\" >> \"$D/log\";; esac\n"
               "if [ \"$1\" = has ]; then cat \"$D/has.json\"; exit \"$(cat \"$D/has.code\")\"; fi\n"
               "if [ -f \"$D/fail\" ]; then cat \"$D/fail\" >&2; exit 1; fi\n"
               "if [ \"$1\" = test ]; then cat \"$D/test.out\"; exit \"$(cat \"$D/test.code\")\"; fi\n"
               "if [ -f \"$D/next.json\" ]; then mv \"$D/next.json\" \"$D/state.json\"; fi\n"
               "exit 0\n");
        return mk;
    }
    // What `jarvis-models connect --json` says (tests/fixtures/models, both taken from the kit's
    // own command): nothing connected, but for the named tools, which are as they are once connected.
    static QByteArray modelsState(const QStringList &connected, const QString &routing = "off", bool localOn = false)
    {
        QJsonObject state = QJsonDocument::fromJson(readFile(QString(FIXTURES) + "/models/fresh.json")).object();
        const QJsonObject all = QJsonDocument::fromJson(readFile(QString(FIXTURES) + "/models/connected.json")).object();
        QJsonArray tools = state.value("tools").toArray();
        QJsonArray ready;
        for (int i = 0; i < tools.size(); ++i) {
            const QString id = tools.at(i).toObject().value("tool").toString();
            if (connected.contains(id))
                tools[i] = all.value("tools").toArray().at(i);
            else if (state.value("ready").toArray().contains(id))
                ready << id;
        }
        state.insert("tools", tools);
        state.insert("ready", ready);
        state.insert("routing", routing);
        if (localOn)
            state.insert("local", all.value("local"));
        return QJsonDocument(state).toJson();
    }

    static ConnectionPaths connectionPaths(const QTemporaryDir &dir)
    {
        ConnectionPaths paths;
        paths.claude = dir.filePath("bin/claude");
        paths.gh = dir.filePath("bin/gh");
        paths.vercel = dir.filePath("bin/vercel");
        paths.secretsFile = dir.filePath("config/jarvis/secrets.env");
        paths.claudeJson = dir.filePath("claude.json");
        paths.discordUnit = dir.filePath("units/jarvis-discord.service");
        paths.agentsProgram = dir.filePath("bin/jarvis-agent");
        return paths;
    }

    // ---- Agent templates: a fake jarvis-routine, and what stands in for the window and Connections ----

    // What `jarvis-routine templates --json` prints: four templates in three categories, the email
    // replier on. `on` names more that are on, each with when it now runs and at what times.
    static QByteArray agentTemplatesJson(const QMap<QString, QPair<QString, QStringList>> &on)
    {
        const auto row = [&on](const char *key, const char *category, const char *name, const char *summary, const char *type,
                               const char *when, const QStringList &at, const char *needId, const char *needName,
                               bool alreadyOn = false) {
            const bool isOn = alreadyOn || on.contains(key);
            return QJsonObject{{"key", key}, {"category", category}, {"name", name}, {"summary", summary},
                               {"what", QString("What %1 does, in a few lines.").arg(name)},
                               {"never", QString("%1 never sends, posts, pays or deletes without asking.").arg(name)},
                               {"type", type}, {"when", on.contains(key) ? on.value(key).first : QString(when)},
                               {"at", QJsonArray::fromStringList(on.contains(key) ? on.value(key).second : at)}, {"folder", ""},
                               // (the kit wasn't asked what is connected; for the one that is on it gives an
                               // answer of its own, a wrong one, which what Connections sees now overrides)
                               {"needs", QJsonArray{QJsonObject{{"id", needId}, {"name", needName},
                                                                {"connected", alreadyOn ? QJsonValue(false) : QJsonValue()}}}},
                               {"uses", QJsonArray{}}, {"state", isOn ? "on" : "off"}, {"routine", isOn ? key : ""},
                               {"unit", ""}, {"mine", false},
                               // made theirs (a name, notes, weekends), and the tools its job may use
                               {"called", ""}, {"note", ""}, {"weekends", false}, {"allWeek", false},
                               {"weekdays", QString(type) == "calendar"},
                               {"tools", QJsonArray::fromStringList(
                                    QString(key) == "slack-to-tasks" ? QStringList{"mcp__claude_ai_Slack__slack_search_public", "Bash(jtask add:*)"}
                                    : QString(key) == "email-replier" ? QStringList{"mcp__claude_ai_Gmail__create_draft"}
                                    : QString(key) == "inbox-digest" ? QStringList{"mcp__claude_ai_Gmail__search_threads", "WebSearch"}
                                    : QStringList{"Read", "Glob"})}};
        };
        const QJsonArray templates{
            row("slack-to-tasks", "tasks", "Slack to tasks", "Turns what people ask of you in Slack into tasks.", "calendar",
                "Weekdays at 09:00, 13:00 and 17:00", {"09:00", "13:00", "17:00"}, "slack", "Slack"),
            row("email-replier", "email", "Email replier", "Drafts replies to the email that needs one.", "calendar",
                "Weekdays at 08:00 and 14:00", {"08:00", "14:00"}, "gmail", "Gmail", true),
            row("inbox-digest", "email", "Inbox digest", "One short list of what came in today.", "calendar",
                "Weekdays at 17:00", {"17:00"}, "gmail", "Gmail"),
            row("folder-summary", "files", "Folder summary", "Summarises what lands in a folder.", "watch",
                "When a file lands in the folder", {}, "folder", "a folder"),
        };
        const QJsonArray categories{QJsonObject{{"key", "tasks"}, {"name", "Tasks"}}, QJsonObject{{"key", "email"}, {"name", "Email"}},
                                    QJsonObject{{"key", "files"}, {"name", "Files and code"}}};
        return QJsonDocument(QJsonObject{{"lang", "en"}, {"checked", false}, {"categories", categories}, {"templates", templates}})
            .toJson();
    }

    // A fake jarvis-routine in the kit's bin. `templates` prints templates.json. `add --template KEY`
    // switches KEY on (templates.json becomes after-KEY.json), or for the folder one refuses in the
    // kit's words. Every call is logged, a line each, an argument per [ ]. → the log.
    static QString templatesKit(const QTemporaryDir &dir, const KitPaths &paths)
    {
        const QString log = dir.filePath("routine.log");
        write(dir.filePath("templates.json"), agentTemplatesJson({}));
        write(dir.filePath("after-slack-to-tasks.json"),
              agentTemplatesJson({{"slack-to-tasks", {"Weekdays at 09:00, 13:00 and 17:00", {"09:00", "13:00", "17:00"}}}}));
        write(dir.filePath("after-inbox-digest.json"), agentTemplatesJson({{"inbox-digest", {"Weekdays at 16:45", {"16:45"}}}}));
        script(paths.bin + "/jarvis-routine", QString(
            "#!/bin/sh\nline=; for a in \"$@\"; do line=\"$line[$a]\"; done\necho \"$line\" >> '%1'\ncase \"$1\" in\n"
            "templates) cat '%2/templates.json';;\n"
            "add) if [ \"$3\" = folder-summary ]; then\n"
            "    echo \"I can't find that folder ($6). Give the full path, like ~/Documents/Contracts.\"; exit 1; fi\n"
            "  [ -f \"%2/after-$3.json\" ] && cp \"%2/after-$3.json\" '%2/templates.json'\n"
            "  echo \"Agent switched on: $3.\";;\n"
            "*) echo ok;;\nesac\n").arg(log, dir.path()));
        return log;
    }

    // The window (Main.qml) and Connections for a rig that has neither: what the Agents tab asks of
    // the window is kept in its `calls`; Connections asks a fake claude, where Gmail is connected
    // and Slack still needs its sign-in. Both live as long as the engine.
    struct TemplatesShell {
        QObject *win = nullptr;
        Connections *connections = nullptr;
    };
    static TemplatesShell templatesShell(QQmlApplicationEngine *engine, const QTemporaryDir &dir)
    {
        TemplatesShell shell;
        QQmlComponent window(engine);
        window.setData("import QtQml\nQtObject {\n property var calls: []\n"
                       " function usePrompt(text) { calls = calls.concat(['prompt:' + text]) }\n"
                       " function showView(name) { calls = calls.concat(['view:' + name]) }\n"
                       " function openSettings(pane) { calls = calls.concat(['settings:' + pane]) }\n}\n",
                       QUrl("qrc:/TemplatesShellTest.qml"));
        shell.win = window.create();
        if (!shell.win) {
            qWarning("%s", qPrintable(window.errorString()));
            return shell;
        }
        shell.win->setParent(engine);
        ConnectionPaths paths = connectionPaths(dir);
        script(paths.claude, QString::fromUtf8("#!/bin/sh\n[ \"$2\" = list ] && printf 'claude.ai Gmail: https://g/mcp - ✔ Connected\\n"
                                               "claude.ai Slack: https://s/mcp - ! Needs authentication\\n'\nexit 0\n"));
        script(paths.gh, "#!/bin/sh\nexit 1\n");
        script(paths.vercel, "#!/bin/sh\nexit 1\n");
        write(paths.claudeJson, "{}");
        shell.connections = new Connections(paths, engine);
        engine->rootContext()->setContextProperty("win", shell.win);
        engine->rootContext()->setContextProperty("connections", shell.connections);
        addActivity(engine->rootContext());
        return shell;
    }

    // The items on screen with this objectName, in the window and its pop-ups (under `under` when given).
    static QList<QQuickItem *> itemsNamed(QQuickWindow *window, const QString &name, QQuickItem *under = nullptr)
    {
        QList<QQuickItem *> found;
        std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
            if (!item->isVisible() || item->opacity() <= 0)
                return;
            if (item->objectName() == name)
                found << item;
            for (QQuickItem *child : item->childItems())
                walk(child);
        };
        walk(under ? under : window->contentItem());
        return found;
    }
    // The picker's body (AgentTemplates.qml): the item that holds everything in the pop-up.
    static QQuickItem *bodyOf(QQuickWindow *window)
    {
        QQuickItem *row = itemsNamed(window, "templatesDescribe").value(0);
        while (row && !row->property("sourceComponent").isValid())   // up to the Loader that is the pop-up's content
            row = row->parentItem();
        return row;
    }
    // A click in the middle of an item.
    static void clickOn(QQuickWindow *window, QQuickItem *item)
    {
        QVERIFY(item);
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier,
                          item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint());
    }

    // A kit with one agent, one slash command and switches, for the Settings
    // window and the palette (jarvis-ctl and jarvis-agents log what they're asked).
    struct MacKit {
        QTemporaryDir dir;
        KitPaths paths;
        QString log;
        MacKit()
        {
            paths = kitPaths(dir);
            log = dir.filePath("kit.log");
            script(paths.bin + "/jarvis-ctl", QString(
                "#!/bin/sh\necho \"ctl $*\" >> '%1'\n"
                "[ \"$1\" = status ] && echo '{\"voice\": true, \"wake\": false, \"gestures\": false, \"saver\": true, "
                "\"theme\": true, \"nudges\": true, \"motion\": \"auto\"}'\nexit 0\n").arg(log));
            script(paths.bin + "/jarvis-agents", QString(
                "#!/bin/sh\necho \"agents $*\" >> '%1'\ncase \"$1\" in\n"
                "list) echo '{\"agents\": [{\"id\": \"metrics\", \"name\": \"Metrics review\", \"state\": \"ok\", "
                "\"schedule\": \"Weekdays 07:30\", \"report\": \"r.md\"}, {\"id\": \"eod\", \"name\": \"End-of-day wrap\", "
                "\"state\": \"off\"}], \"settings\": {\"notesGoAhead\": true}}';;\n"
                "suggestions) echo '{\"items\": []}';;\n*) echo ok;;\nesac\n").arg(log));
            QDir().mkpath(paths.claudeHome + "/commands");
            write(paths.claudeHome + "/commands/review-pr.md", "---\ndescription: Review a pull request and list what to change\n---\nReview it.\n");
        }
    };

    // The window as it ships on a Mac (the real Main.qml), with a fake kit and a fake claude.
    // On a Qt older than 6.5 (this test machine's 6.4) without the Linux settings and reading
    // pop-ups and Material's corner scale, which need 6.5 (as in macShellEscClosesPopupsFirst).
    struct MacShell {
        QTemporaryDir dir;
        MacKit mk;   // the kit's programs (a test may write another over one before open())
        std::unique_ptr<Backend> backend;
        std::unique_ptr<Kit> kit;
        std::unique_ptr<Connections> connections;
        std::unique_ptr<Theme> theme;
        std::unique_ptr<Translator> translator;
        QStringList problems;
        QtMessageHandler previous = nullptr;
        std::unique_ptr<QQmlApplicationEngine> engine;
        QQuickWindow *window = nullptr;

        ~MacShell()
        {
            engine.reset();
            if (previous)
                qInstallMessageHandler(previous);
        }
        QString chatsFolder() const { return dir.filePath("data") + "/conversations"; }
        // A saved chat, before the window opens (newer ones come first in the list).
        bool chat(const QString &id, const QString &title, qint64 updated, const QJsonArray &entries = {})
        {
            ConversationStore store(chatsFolder());
            return store.save(Conversation{id, title, "", dir.path(), updated, updated, entries});
        }
        bool open(const QString &claudeScript = "#!/bin/sh\ncat > /dev/null\nexec sleep 30\n", const QSize &size = QSize())
        {
            backend = std::make_unique<Backend>(fakePaths(dir, claudeScript));
            kit = std::make_unique<Kit>(mk.paths);
            connections = std::make_unique<Connections>(connectionPaths(dir));
            theme = std::make_unique<Theme>(dir.path());
            translator = std::make_unique<Translator>(dir.path() + "/language", ":/i18n");
            previous = installQmlProblemCatcher(&problems);
            engine = std::make_unique<QQmlApplicationEngine>();
            QQmlContext *context = engine->rootContext();
            context->setContextProperty("translator", translator.get());
            context->setContextProperty("theme", theme.get());
            context->setContextProperty("backend", backend.get());
            context->setContextProperty("kit", kit.get());
            context->setContextProperty("connections", connections.get());
            addActivity(context);
            context->setContextProperty("mod", QStringLiteral("⌘"));
            context->setContextProperty("isMac", true);
            context->setContextProperty("isWindows", false);
            context->setContextProperty("macUnifiedTitleBar", true);
            context->setContextProperty("monoFont", QStringLiteral("monospace"));
            QFile mainFile(":/Main.qml");
            if (!mainFile.open(QIODevice::ReadOnly))
                return false;
            QString main = QString::fromUtf8(mainFile.readAll());
            if (QLibraryInfo::version() < QVersionNumber(6, 5)) {
                for (const auto &[from, to] : std::vector<std::pair<QString, QString>>{
                         {"    Material.roundedScale: theme.radius\n", ""},
                         {"    SettingsPanel { id: settings;", "    Popup { id: settings;"},
                         {"    ReaderPopup { id: reader;", "    Popup { function show(title, text) { open() } id: reader;"}}) {
                    if (!main.contains(from))
                        return false;
                    main.replace(from, to);
                }
            }
            engine->loadData(main.toUtf8(), QUrl("qrc:/Main.qml"));
            if (engine->rootObjects().isEmpty())
                return false;
            window = qobject_cast<QQuickWindow *>(engine->rootObjects().first());
            if (!window)
                return false;
            if (size.isValid())
                window->resize(size);
            return QTest::qWaitForWindowExposed(window);
        }
        QVariant eval(const QString &code)
        {
            QQmlExpression expression(qmlContext(window), window, code);
            const QVariant value = expression.evaluate();
            if (expression.hasError())
                qWarning() << "qrc:/ test expression:" << expression.error().toString();
            return value;
        }
        QString view() { return eval("win.view").toString(); }
        QQuickItem *sidebar() { return eval("macSidebarLoader.item").value<QQuickItem *>(); }
        // The sidebar's row with this title (a chat's, or New Chat's own row at the top).
        QQuickItem *row(const QString &title)
        {
            QList<QQuickItem *> todo{sidebar()};
            while (!todo.isEmpty()) {
                QQuickItem *item = todo.takeFirst();
                if (!item)
                    continue;
                if (item->property("unread").isValid() && item->property("running").isValid() && item->isVisible()
                    && item->property("text").toString() == title)
                    return item;
                todo += item->childItems();
            }
            return nullptr;
        }
        QPoint middleOf(QQuickItem *item) const { return item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint(); }
        void click(QQuickItem *item) { QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, middleOf(item)); }
        // What QML said that it shouldn't have. (This test machine's older Qt says this one
        // about Main.qml; the shell's other tests leave it out too.)
        QString said()
        {
            problems.removeIf([](const QString &p) { return p.contains("containerStyle"); });
            return problems.join("\n");
        }
    };

    // Loads a Mac shell stub with the Settings window and the palette on Qt 6.4.
    static QObject *loadMacSettingsShell(QQmlApplicationEngine &engine)
    {
        engine.loadData(R"(
import QtQuick
import QtQuick.Controls
import "qrc:/"
ApplicationWindow {
    id: shell
    width: 1100; height: 760; visible: true
    property string view: "chat"
    property var calls: []
    function note(what) { calls = calls.concat([what]) }
    function showView(v) { note("view:" + v); view = v }
    function openChat(id) { note("chat:" + id) }
    function startNewChat() { note("new") }
    function openSettings(tab) { note("settings:" + tab) }
    function usePrompt(text) { note("prompt:" + text) }
    function toggleSidebar() { note("sidebar") }
    function showShortcuts() { note("shortcuts") }
    MacCommandPalette { objectName: "palette"; shell: shell }
    SettingsWindow { objectName: "settingsWindow"; shell: shell }
}
)", QUrl("qrc:/MacSettingsTest.qml"));
        return engine.rootObjects().isEmpty() ? nullptr : engine.rootObjects().first();
    }

    // The real Main.qml, as it ships (on Qt 6.4 without the pop-ups and corner
    // scale that need 6.5), with the Mac or the Linux context.
    static QQuickWindow *loadRealMain(QQmlApplicationEngine &engine, bool mac, Theme &theme, Backend &backend,
                                      Kit &kit, Connections &connections, Translator &translator)
    {
        QQmlContext *context = engine.rootContext();
        context->setContextProperty("translator", &translator);
        context->setContextProperty("theme", &theme);
        context->setContextProperty("backend", &backend);
        context->setContextProperty("kit", &kit);
        context->setContextProperty("connections", &connections);
        addActivity(context);
        context->setContextProperty("mod", mac ? QStringLiteral("⌘") : QStringLiteral("Ctrl+"));
        context->setContextProperty("isMac", mac);
        context->setContextProperty("isWindows", false);
        context->setContextProperty("macUnifiedTitleBar", mac);
        context->setContextProperty("monoFont", QStringLiteral("monospace"));
        QFile mainFile(":/Main.qml");
        if (!mainFile.open(QIODevice::ReadOnly))
            return nullptr;
        QString main = QString::fromUtf8(mainFile.readAll());
        if (QLibraryInfo::version() < QVersionNumber(6, 5)) {
            main.replace("    Material.roundedScale: theme.radius\n", "");
            main.replace("    SettingsPanel { id: settings;", "    Popup { id: settings;");
            main.replace("    ReaderPopup { id: reader;", "    Popup { function show(title, text) { open() } id: reader;");
        }
        engine.loadData(main.toUtf8(), QUrl("qrc:/Main.qml"));
        if (engine.rootObjects().isEmpty())
            return nullptr;
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        window->requestActivate();
        return QTest::qWaitForWindowActive(window) ? window : nullptr;
    }

    static QtMessageHandler installQmlProblemCatcher(QStringList *problems)
    {
        static QStringList *sink = nullptr;
        static QtMessageHandler previous = nullptr;
        sink = problems;
        previous = qInstallMessageHandler([](QtMsgType type, const QMessageLogContext &context, const QString &message) {
            if (type != QtDebugMsg && type != QtInfoMsg && !message.contains("MacShadowEffect")
                && !message.contains("QtQuick.Effects") && !message.contains("roundedScale")
                && !message.contains("QtCore") && message.contains("qrc:/"))
                *sink << message;
            if (previous)
                previous(type, context, message);
        });
        return previous;
    }

    // Finds a visible item with this title (a settings row, a button) under root.
    // (the visual tree: a Repeater's rows hang there, not under the Repeater's QObject parent)
    static QQuickItem *itemTitled(QObject *root, const char *property, const QString &title)
    {
        auto *item = qobject_cast<QQuickItem *>(root);
        if (!item)
            return nullptr;
        if (item->property(property).toString() == title && item->isVisible())
            return item;
        for (QQuickItem *child : item->childItems())
            if (QQuickItem *found = itemTitled(child, property, title))
                return found;
        return nullptr;
    }

    static KitPaths kitPaths(const QTemporaryDir &dir)
    {
        KitPaths paths;
        paths.bin = dir.filePath("bin");
        paths.config = dir.filePath("config");
        paths.share = dir.filePath("share");
        paths.briefs = dir.filePath("briefs");
        paths.claudeHome = dir.filePath("claude-home");
        paths.personal = dir.filePath("personal-state");
        QDir().mkpath(paths.share);
        return paths;
    }

    // Everything in a temp directory, with `claude` replaced by a script.
    static BackendPaths fakePaths(const QTemporaryDir &dir, const QString &script)
    {
        BackendPaths paths;
        paths.dataDirectory = dir.filePath("data");
        paths.settingsFile = dir.filePath("settings.json");
        paths.claude = dir.filePath("claude");
        paths.defaultFolder = dir.path();
        paths.agyModelsCache = dir.filePath("cache/agy-models.tsv");
        write(paths.claude, script.toUtf8());
        QFile::setPermissions(paths.claude, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        return paths;
    }
};

QTEST_MAIN(JarvisChatTests)
#include "jarvis-chat_tests.moc"
