#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QSignalSpy>
#include <QTemporaryDir>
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
#include "connections.h"

// The fixtures are real `claude -p --output-format stream-json --verbose
// --include-partial-messages` runs, with personal details scrubbed.
static const QString kHiSession = "fc9084c7-5961-44d3-be91-f1b6dcb9c393";

class JarvisChatTests : public QObject {
    Q_OBJECT

private slots:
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
        QCOMPARE(fresh.at(fresh.indexOf("--permission-mode") + 1), QString("auto"));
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
        backend.setModel("claude-opus-5-5");
        backend.setEffort("high");
        backend.setModel("no-such-model");  // ignored
        QCOMPARE(backend.model(), QString("claude-opus-5-5"));
        QCOMPARE(backend.modelLabel(), QString("Opus 5.5 · high"));
        QVERIFY(backend.send("second"));
        QVERIFY(finished.wait(5000));
        const QString second = backend.currentId();

        QStringList calls = QString::fromUtf8(readFile(argsLog)).trimmed().split('\n');
        QVERIFY(!calls[0].contains("--model"));
        QVERIFY(calls[1].contains("--model claude-opus-5-5"));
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
        QCOMPARE(reopened.model(), QString("claude-opus-5-5"));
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
            QCOMPARE(backend.effortFor("claude-opus-5-5", "medium"), QString("medium"));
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
        for (const auto &name : QDir(":/").entryList({"*.qml"})) {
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

        const QStringList withModel = Backend::terminalCommand("/usr/bin/claude", "abc", "/w", false, {"--model", "claude-opus-5-5"});
        QCOMPARE(withModel.mid(withModel.size() - 2), QStringList({"--model", "claude-opus-5-5"}));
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

private:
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
