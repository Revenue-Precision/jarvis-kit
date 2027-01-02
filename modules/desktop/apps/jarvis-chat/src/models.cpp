#include "models.h"

#include "backend.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QTimer>

namespace {
// The kinds of task and the tiers jarvis-models knows (its TYPES and TIERS).
const QStringList kTypes{"chat", "summarise", "write", "code", "research", "ops"};
const QStringList kTiers{"simple", "standard", "complex"};

bool matches(const char *pattern, const QString &text) {
    return QRegularExpression(QString::fromLatin1(pattern)).match(text).hasMatch();
}
}  // namespace

ModelsPaths ModelsPaths::defaults() {
    ModelsPaths paths;
    const QString program = QDir::homePath() + "/.local/bin/jarvis-models";
    paths.program = QFileInfo(program).isExecutable() ? program : QString();
    return paths;
}

Models::Models(const ModelsPaths &paths, QObject *parent) : QObject(parent), m_paths(paths) {}

Models::~Models() {
    for (const auto &process : std::as_const(m_running)) {
        if (process) {
            process->disconnect(this);
            process->kill();
            process->waitForFinished(500);
        }
    }
}

// ---- what is usable ----

bool Models::validName(const QString &name) {
    return matches("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", name);
}

bool Models::validModel(const QString &model) {
    return matches("^[A-Za-z0-9][A-Za-z0-9_.:/@+-]{0,127}$", model);
}

bool Models::validKey(const QString &key) {
    return matches("^[\\x21-\\x7E]{1,512}$", key);
}

bool Models::validUrl(const QString &url) {
    return url.size() <= 200 && matches("^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$", url);
}

QStringList Models::connectArguments(const QString &tool, const QString &model) {
    if (!validName(tool) || (!model.isEmpty() && !validModel(model)))
        return {};
    QStringList args{"connect", tool};
    if (!model.isEmpty())
        args << "--model=" + model;
    return args;
}

QStringList Models::giveArguments(const QString &name, const QStringList &types, const QString &upTo) {
    if (!validName(name) || !kTiers.contains(upTo))
        return {};
    QStringList kinds;
    for (const QString &type : kTypes)   // in the tool's own order, each once
        if (types.contains(type))
            kinds << type;
    for (const QString &type : types)
        if (!kTypes.contains(type))
            return {};
    if (kinds.isEmpty())
        return {"give", name, "nothing"};
    if (kinds.size() == kTypes.size())
        kinds = QStringList{"anything"};
    return QStringList{"give", name} + kinds + QStringList{"--up-to=" + upTo};
}

QStringList Models::localArguments(const QString &name, bool on, const QString &model, const QString &url) {
    if (!validName(name) || (!model.isEmpty() && !validModel(model)) || (!url.isEmpty() && !validUrl(url)))
        return {};
    QStringList args{"local", on ? "on" : "off", "--name=" + name};
    if (!model.isEmpty())
        args << "--model=" + model;
    if (!url.isEmpty())
        args << "--url=" + url;
    return args;
}

QString Models::testDetail(const QString &output) {
    QString last;
    for (const QString &line : output.split('\n', Qt::SkipEmptyParts)) {
        const qsizetype mark = qMax(line.lastIndexOf(QChar(0x2713)), line.lastIndexOf(QChar(0x2717)));
        if (mark >= 0) {
            last = line.mid(mark + 1).trimmed();
            if (last.startsWith("didn't answer:"))
                last = last.mid(14).trimmed();
        }
        else if (last.isEmpty())
            last = line.trimmed();
    }
    return last.left(400);
}

QString Models::firstLine(const QString &out) {
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts))
        if (!line.trimmed().isEmpty())
            return line.trimmed().left(300);
    return {};
}

// ---- running jarvis-models ----

void Models::run(const QStringList &args, int timeoutMs, const QByteArray &input, Done done) {
    if (m_paths.program.isEmpty() || args.isEmpty()) {
        done(-1, {});
        return;
    }
    auto *process = new QProcess(this);
    // What it says when something is wrong is on stderr; only stdout is read as an answer.
    process->setProcessChannelMode(QProcess::SeparateChannels);
    process->setProcessEnvironment(Backend::claudeEnvironment(QProcessEnvironment::systemEnvironment()));
    process->setWorkingDirectory(QDir::homePath());
    m_running.append(process);
    auto *timer = new QTimer(process);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, process, [process] { process->kill(); });
    auto finish = [this, process, done](bool started) {
        if (!m_running.contains(process))
            return;
        m_running.removeAll(process);
        const QString out = QString::fromUtf8(process->readAllStandardOutput());
        const QString err = QString::fromUtf8(process->readAllStandardError());
        const int code = started && process->exitStatus() == QProcess::NormalExit ? process->exitCode() : -1;
        process->deleteLater();
        done(code, code == 0 || err.trimmed().isEmpty() ? out : err);
    };
    connect(process, &QProcess::finished, this, [finish] { finish(true); });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    timer->start(timeoutMs);
    process->start(m_paths.program, args);
    if (!input.isEmpty())
        process->write(input);
    process->closeWriteChannel();
}

void Models::refresh() {
    if (m_checking)
        return;
    if (!installed()) {
        m_loaded = true;
        emit changed();
        return;
    }
    m_checking = true;
    emit changed();
    run({"connect", "--json"}, 30000, {}, [this](int code, const QString &out) {
        m_checking = false;
        const QJsonObject data = code == 0 ? QJsonDocument::fromJson(out.toUtf8()).object() : QJsonObject();
        if (!data.contains("tools")) {
            // a kit from before this screen answers "no tool called --json"
            m_error = code == 2 || code == 0
                          ? tr("The Jarvis kit on this computer is older than this screen. Update it (jarvis-kit update in Terminal), then look again.")
                          : tr("jarvis-models didn't answer: %1").arg(firstLine(out));
        } else {
            m_error = data.value("error").toString();
            m_routing = data.value("routing").toString("off");
            m_tools = data.value("tools").toArray().toVariantList();
            m_local = data.value("local").toArray().toVariantList();
            m_claude = data.value("claude").toArray().toVariantList();
            m_ready.clear();
            for (const auto &tool : data.value("ready").toArray())
                m_ready << tool.toString();
        }
        m_loaded = true;
        emit changed();
    });
}

bool Models::begin(const QString &what) {
    if (!installed() || !m_busy.isEmpty())
        return false;
    m_busy = what;
    emit changed();
    return true;
}

void Models::finish() {
    m_busy.clear();
    emit changed();
    refresh();
}

void Models::change(const QString &what, const QStringList &args, const QString &okMessage, int timeoutMs) {
    Q_UNUSED(what)
    run(args, timeoutMs, {}, [this, okMessage](int code, const QString &out) {
        if (code != 0)
            emit problem(tr("That didn't work: %1").arg(firstLine(out)));
        else if (!okMessage.isEmpty())
            emit done(okMessage);
        finish();
    });
}

// ---- the changes ----

bool Models::connectTool(const QString &tool, const QString &model, const QString &key) {
    const QString secret = key.trimmed();
    const QStringList args = connectArguments(tool, model.trimmed());
    if (args.isEmpty() || (!secret.isEmpty() && !validKey(secret))) {
        emit problem(!secret.isEmpty() && !validKey(secret) ? tr("That doesn't look like an API key.")
                                                             : tr("That model's name can't be used. Type its id the way the service writes it, without spaces."));
        return false;
    }
    if (!begin("connect:" + tool))
        return false;
    run(args, 30000, {}, [this, tool, secret](int code, const QString &out) {
        if (code != 0) {
            emit problem(tr("That didn't work: %1").arg(firstLine(out)));
            finish();
            return;
        }
        if (secret.isEmpty()) {
            emit done(tr("Connected."));
            finish();
            return;
        }
        // its key, straight into jarvis-models (which keeps it in a file only you can read)
        run({"key", tool}, 15000, secret.toUtf8() + '\n', [this](int keyCode, const QString &keyOut) {
            if (keyCode == 0)
                emit done(tr("Connected, and its key is kept."));
            else
                emit problem(tr("It is connected, but its key wasn't kept: %1").arg(firstLine(keyOut)));
            finish();
        });
    });
    return true;
}

bool Models::connectAll() {
    if (!begin("connect:all"))
        return false;
    change("connect:all", {"connect", "--all"}, tr("Connected what was found."));
    return true;
}

bool Models::remove(const QString &name) {
    if (!validName(name) || !begin("remove:" + name))
        return false;
    m_tests.remove(name);
    change("remove", {"disconnect", name}, tr("Disconnected."));
    return true;
}

bool Models::saveKey(const QString &name, const QString &key) {
    const QString secret = key.trimmed();
    if (!validName(name) || !validKey(secret)) {
        emit problem(tr("That doesn't look like an API key."));
        return false;
    }
    if (!begin("key:" + name))
        return false;
    run({"key", name}, 15000, secret.toUtf8() + '\n', [this](int code, const QString &out) {
        if (code == 0)
            emit done(tr("The key is kept."));
        else
            emit problem(tr("That didn't work: %1").arg(firstLine(out)));
        finish();
    });
    return true;
}

bool Models::test(const QString &name) {
    if (!validName(name) || !begin("test:" + name))
        return false;
    // one small call to the model itself: a tool that has to start up can take a while
    run({"test", name}, 150000, {}, [this, name](int code, const QString &out) {
        m_tests.insert(name, QVariantMap{{"ok", code == 0}, {"detail", testDetail(out)}});
        finish();
    });
    return true;
}

bool Models::give(const QString &name, const QStringList &types, const QString &upTo) {
    const QStringList args = giveArguments(name, types, upTo);
    if (args.isEmpty() || !begin("give:" + name))
        return false;
    change("give", args, {});
    return true;
}

bool Models::setRouting(bool on) {
    if (!begin("routing"))
        return false;
    change("routing", {"set", "routing", on ? "on" : "off"}, {});
    return true;
}

bool Models::setLocal(const QString &name, bool on, const QString &model, const QString &url) {
    const QStringList args = localArguments(name, on, model, url);
    if (args.isEmpty() || !begin("local:" + name))
        return false;
    change("local", args, {});
    return true;
}

bool Models::lookUp(const QString &tool, const QString &key) {
    const QString secret = key.trimmed();
    if (!validName(tool) || (!secret.isEmpty() && !validKey(secret))) {
        emit problem(tr("That doesn't look like an API key."));
        return false;
    }
    if (!begin("lookup:" + tool))
        return false;
    QStringList args{"has", tool, "--json"};
    if (!secret.isEmpty())
        args << "--key-stdin";
    run(args, 25000, secret.isEmpty() ? QByteArray() : secret.toUtf8() + '\n', [this, tool](int code, const QString &out) {
        const QJsonObject data = QJsonDocument::fromJson(out.toUtf8()).object();
        QVariantMap offer{{"ok", false}, {"models", QStringList()}, {"reason", "error"}, {"why", firstLine(out)}};
        if (data.contains("ok")) {
            QStringList names;
            for (const auto &model : data.value("models").toArray())
                if (validModel(model.toString()))
                    names << model.toString();
            offer = {{"ok", data.value("ok").toBool() && code == 0}, {"models", names},
                     {"reason", data.value("reason").toString()}, {"why", data.value("why").toString()}};
            // about a key it refused: the server's own words, and whose key it is when it belongs to another product
            for (const char *more : {"said", "key_for", "key_starts", "key_from"}) {
                const QString text = data.value(QLatin1String(more)).toString().simplified().left(200);
                if (!text.isEmpty())
                    offer.insert(QLatin1String(more), text);
            }
        }
        m_offers.insert(tool, offer);
        m_busy.clear();
        emit changed();
    });
    return true;
}

void Models::forgetOffer(const QString &tool) {
    if (m_offers.remove(tool) > 0)
        emit changed();
}
