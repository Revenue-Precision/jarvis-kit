#include "streamparser.h"

#include <QCoreApplication>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QUrl>

namespace {
QString tr(const char *text) {
    return QCoreApplication::translate("Tools", text);
}

// Tool output comes as a string or as a list of content blocks.
QString contentText(const QJsonValue &content) {
    if (content.isString())
        return content.toString();
    QStringList parts;
    for (const auto &block : content.toArray()) {
        const QJsonObject object = block.toObject();
        if (object.value("type").toString() == "text")
            parts << object.value("text").toString();
        else if (object.value("type").toString() == "image")
            parts << tr("(an image)");
    }
    return parts.join("\n");
}

QString shortPath(const QString &path, const QString &workingFolder) {
    if (path.isEmpty())
        return path;
    const QString folder = QDir::cleanPath(workingFolder);
    if (!folder.isEmpty() && path.startsWith(folder + "/"))
        return path.mid(folder.size() + 1);
    const QString home = QDir::homePath();
    if (path.startsWith(home + "/"))
        return "~" + path.mid(home.size());
    return path;
}

// "search_threads" -> "search threads", "claude_ai_Google_Calendar" -> "Google Calendar".
QString words(QString name) {
    if (name.startsWith("claude_ai_"))
        name = name.mid(10);
    name.replace('_', ' ');
    name.replace('-', ' ');
    return name.simplified();
}
}

QList<ChatEvent> StreamParser::feed(const QByteArray &chunk) {
    m_buffer += chunk;
    QList<ChatEvent> events;
    qsizetype newline;
    while ((newline = m_buffer.indexOf('\n')) >= 0) {
        const QByteArray line = m_buffer.left(newline);
        m_buffer.remove(0, newline + 1);
        events += parseLine(line);
    }
    return events;
}

QList<ChatEvent> StreamParser::finish() {
    const QByteArray rest = m_buffer;
    m_buffer.clear();
    return parseLine(rest);
}

QList<ChatEvent> StreamParser::parseLine(const QByteArray &line) {
    QList<ChatEvent> events;
    const QByteArray trimmed = line.trimmed();
    if (trimmed.isEmpty())
        return events;
    const QJsonObject event = QJsonDocument::fromJson(trimmed).object();
    if (event.isEmpty())
        return events;
    if (m_format == Agy)
        return parseAgy(event);
    if (m_format == Codex)
        return parseCodex(event);
    if (m_format == Gemini)
        return parseGemini(event);

    // A helper agent's own steps carry the id of the call that started it.
    // The window shows that call, not everything inside it.
    if (!event.value("parent_tool_use_id").toString().isEmpty())
        return events;

    const QString type = event.value("type").toString();
    if (type == "system" && event.value("subtype").toString() == "init") {
        m_sessionId = event.value("session_id").toString();
        if (!m_sessionId.isEmpty())
            events.append(ChatEvent::make(ChatEvent::Session, m_sessionId));
    } else if (type == "stream_event") {
        const QJsonObject inner = event.value("event").toObject();
        const QString innerType = inner.value("type").toString();
        if (innerType == "message_start") {
            m_streamingMessage = inner.value("message").toObject().value("id").toString();
        } else if (innerType == "content_block_start"
                   && inner.value("content_block").toObject().value("type").toString() == "text") {
            events.append(ChatEvent::make(ChatEvent::TextStart));
        } else if (innerType == "content_block_delta") {
            const QJsonObject delta = inner.value("delta").toObject();
            if (delta.value("type").toString() == "text_delta") {
                m_streamedMessages.insert(m_streamingMessage);
                events.append(ChatEvent::make(ChatEvent::TextDelta, delta.value("text").toString()));
            }
        }
    } else if (type == "assistant") {
        const QJsonObject message = event.value("message").toObject();
        const bool streamed = m_streamedMessages.contains(message.value("id").toString());
        for (const auto &value : message.value("content").toArray()) {
            const QJsonObject block = value.toObject();
            const QString blockType = block.value("type").toString();
            if (blockType == "tool_use") {
                ChatEvent tool = ChatEvent::make(ChatEvent::ToolStart, {}, block.value("id").toString(), block.value("name").toString());
                tool.input = block.value("input").toObject();
                events.append(tool);
            } else if (blockType == "text" && !streamed && !block.value("text").toString().isEmpty()) {
                events.append(ChatEvent::make(ChatEvent::Text, block.value("text").toString()));
            }
        }
    } else if (type == "user") {
        for (const auto &value : event.value("message").toObject().value("content").toArray()) {
            const QJsonObject block = value.toObject();
            if (block.value("type").toString() != "tool_result")
                continue;
            ChatEvent result = ChatEvent::make(ChatEvent::ToolResult, contentText(block.value("content")),
                                              block.value("tool_use_id").toString());
            result.failed = block.value("is_error").toBool();
            events.append(result);
        }
    } else if (type == "result") {
        m_sawResult = true;
        if (m_sessionId.isEmpty())
            m_sessionId = event.value("session_id").toString();
        ChatEvent result = ChatEvent::make(ChatEvent::Result, event.value("result").toString());
        result.failed = event.value("is_error").toBool() || event.value("subtype").toString() != "success";
        QStringList errors;
        for (const auto &error : event.value("errors").toArray())
            errors << error.toString();
        if (result.failed && !errors.isEmpty())
            result.text = errors.join("\n");
        events.append(result);
    }
    return events;
}

// agy's events: {"event":"init"} with the conversation id, "step_update"s
// for reply text (text_delta), tool calls (ACTIVE, then DONE with output),
// and a final {"event":"result"}.
QList<ChatEvent> StreamParser::parseAgy(const QJsonObject &event) {
    QList<ChatEvent> events;
    const QString kind = event.value("event").toString();
    if (kind == "init") {
        m_sessionId = event.value("conversation_id").toString();
        if (!m_sessionId.isEmpty())
            events.append(ChatEvent::make(ChatEvent::Session, m_sessionId));
    } else if (kind == "step_update") {
        const QJsonObject step = event.value("step_update").toObject();
        const QString type = step.value("step_type").toString();
        const int index = step.value("step_index").toInt(-1);
        const QString state = step.value("state").toString();
        if (type == "agent_response") {
            const QString delta = step.value("text_delta").toString();
            if (delta.isEmpty())
                return events;
            if (index != m_agyTextStep) {
                m_agyTextStep = index;
                m_streamedMessages.insert(QString::number(index));
                events.append(ChatEvent::make(ChatEvent::TextStart));
            }
            events.append(ChatEvent::make(ChatEvent::TextDelta, delta));
        } else if (type == "tool") {
            const QJsonObject info = step.value("tool_info").toObject();
            const QString id = "agy-step-" + QString::number(index);
            QString name = info.value("name").toString();
            if (name.isEmpty())
                name = step.value("tool_name").toString();
            if (state == "ACTIVE") {
                ChatEvent tool = ChatEvent::make(ChatEvent::ToolStart, {}, id, name);
                tool.input = info.value("parameters").toObject();
                events.append(tool);
            } else if (state == "DONE" || state == "ERROR" || state == "FAILED" || state == "CANCELED") {
                // A call that finished between two updates still gets its line.
                if (!m_agyTools.contains(id)) {
                    ChatEvent tool = ChatEvent::make(ChatEvent::ToolStart, {}, id, name);
                    tool.input = info.value("parameters").toObject();
                    events.append(tool);
                }
                ChatEvent result = ChatEvent::make(ChatEvent::ToolResult, info.value("output").toString(), id);
                result.failed = state != "DONE";
                events.append(result);
            }
            if (state == "ACTIVE")
                m_agyTools.insert(id);
        }
    } else if (kind == "result") {
        m_sawResult = true;
        const QJsonObject result = event.value("result").toObject();
        if (m_sessionId.isEmpty())
            m_sessionId = result.value("conversation_id").toString();
        ChatEvent done = ChatEvent::make(ChatEvent::Result, result.value("response").toString());
        const QString status = result.value("status").toString();
        done.failed = status != "SUCCESS";
        if (done.failed) {
            const QString error = result.value("error").toString();
            if (!error.isEmpty())
                done.text = error;
            else if (done.text.trimmed().isEmpty())
                done.text = QCoreApplication::translate("Tools", "Gemini stopped (%1).").arg(status.toLower());
        }
        events.append(done);
    } else if (kind == "error") {
        // Shape not documented; take whatever message there is.
        const QJsonValue error = event.value("error");
        QString text = error.isObject() ? error.toObject().value("message").toString() : error.toString();
        if (text.isEmpty())
            text = event.value("message").toString();
        m_sawResult = true;
        ChatEvent done = ChatEvent::make(ChatEvent::Result, text);
        done.failed = true;
        events.append(done);
    }
    return events;
}

// ---- codex (`codex exec --json`) ----
// {"type":"thread.started","thread_id"}, then items: each "item.started" and
// "item.completed" ({"item":{"id","type",...}}): agent_message (a whole block of
// reply text), command_execution, file_change, mcp_tool_call, web_search (steps),
// reasoning and todo_list (not shown), error (a warning). "turn.completed" or
// "turn.failed" ends the turn; a top-level "error" is a warning (a retry) unless
// the turn then fails.

namespace {
// codex runs every command through a shell ("bash -lc 'ls -la'"): the command itself.
QString codexCommand(const QString &command) {
    static const QRegularExpression shell(R"(^(?:\S*/)?(?:ba|z)?sh\s+-l?c\s+(['"])([\s\S]*)\1\s*$)");
    const QRegularExpressionMatch match = shell.match(command.trimmed());
    return match.hasMatch() ? match.captured(2) : command;
}

// A codex step as the tool Claude would have used for it, so it reads the same in the chat.
bool codexStep(const QJsonObject &item, QString *name, QJsonObject *input, QString *output, bool *failed) {
    const QString type = item.value("type").toString();
    const QString status = item.value("status").toString();
    *failed = status == "failed" || status == "declined";
    if (type == "command_execution") {
        *name = "Bash";
        *input = {{"command", codexCommand(item.value("command").toString())}};
        *output = item.value("aggregated_output").toString();
        const QJsonValue code = item.value("exit_code");
        *failed = *failed || (code.isDouble() && code.toInt() != 0);
        return true;
    }
    if (type == "file_change") {
        const QJsonArray changes = item.value("changes").toArray();
        const QJsonObject first = changes.isEmpty() ? QJsonObject() : changes.first().toObject();
        *name = first.value("kind").toString() == "add" ? "Write" : "Edit";
        *input = {{"file_path", first.value("path").toString()}};
        QStringList lines;
        for (const auto &change : changes)
            lines << change.toObject().value("kind").toString() + " " + change.toObject().value("path").toString();
        if (changes.size() > 1)
            input->insert("files", lines.join("\n"));
        *output = lines.join("\n");
        return true;
    }
    if (type == "mcp_tool_call") {
        *name = "mcp__" + item.value("server").toString() + "__" + item.value("tool").toString();
        *input = item.value("arguments").toObject();
        QStringList parts;
        for (const auto &part : item.value("result").toObject().value("content").toArray())
            if (part.toObject().value("type").toString() == "text")
                parts << part.toObject().value("text").toString();
        const QString error = item.value("error").toObject().value("message").toString();
        *output = error.isEmpty() ? parts.join("\n") : error;
        *failed = *failed || !error.isEmpty();
        return true;
    }
    if (type == "web_search") {
        *name = "WebSearch";
        *input = {{"query", item.value("query").toString()}};
        output->clear();
        return true;
    }
    return false;
}
}  // namespace

QList<ChatEvent> StreamParser::parseCodex(const QJsonObject &event) {
    QList<ChatEvent> events;
    const QString type = event.value("type").toString();
    if (type == "thread.started") {
        m_sessionId = event.value("thread_id").toString();
        if (!m_sessionId.isEmpty())
            events.append(ChatEvent::make(ChatEvent::Session, m_sessionId));
    } else if (type == "item.started" || type == "item.updated" || type == "item.completed") {
        const QJsonObject item = event.value("item").toObject();
        const QString kind = item.value("type").toString();
        const bool done = type == "item.completed";
        if (kind == "agent_message") {
            const QString text = item.value("text").toString();
            if (done && !text.trimmed().isEmpty()) {
                events.append(ChatEvent::make(ChatEvent::Text, text));
                m_reply = text;
            }
        } else if (kind == "error") {
            if (done)
                m_lastError = item.value("message").toString();
        } else {
            QString name, output;
            QJsonObject input;
            bool failed = false;
            if (!codexStep(item, &name, &input, &output, &failed))
                return events;
            const QString id = "codex-" + item.value("id").toString();
            if (!m_startedTools.contains(id)) {
                ChatEvent tool = ChatEvent::make(ChatEvent::ToolStart, {}, id, name);
                tool.input = input;
                events.append(tool);
                m_startedTools.insert(id);
            }
            if (done) {
                ChatEvent result = ChatEvent::make(ChatEvent::ToolResult, output, id);
                result.failed = failed;
                events.append(result);
            }
        }
    } else if (type == "turn.completed") {
        m_sawResult = true;
        events.append(ChatEvent::make(ChatEvent::Result, m_reply));
    } else if (type == "turn.failed") {
        m_sawResult = true;
        QString message = event.value("error").toObject().value("message").toString();
        if (message.trimmed().isEmpty())
            message = m_lastError;
        if (message.trimmed().isEmpty())
            message = QCoreApplication::translate("Tools", "ChatGPT (codex) couldn't finish.");
        ChatEvent done = ChatEvent::make(ChatEvent::Result, message);
        done.failed = true;
        events.append(done);
    } else if (type == "error") {
        m_lastError = event.value("message").toString();
    }
    return events;
}

// ---- the Gemini command line (`gemini --output-format stream-json`) ----
// {"type":"init","session_id"}, "message"s (the user's echoed, the assistant's
// streamed with "delta": true), "tool_use" and "tool_result" by tool_id,
// "error" (a warning, or an error the result then reports) and a final
// {"type":"result","status":"success"|"error","error":{message}}.

namespace {
// A Gemini tool call as the tool Claude would have used for it.
void geminiStep(QString *name, QJsonObject *input) {
    const QJsonObject in = *input;
    const auto pathOf = [&in] {
        for (const char *key : {"file_path", "absolute_path", "path", "dir_path"})
            if (in.contains(key))
                return in.value(key).toString();
        return QString();
    };
    if (*name == "read_file")
        *name = "Read", *input = {{"file_path", pathOf()}};
    else if (*name == "write_file")
        *name = "Write", *input = {{"file_path", pathOf()}};
    else if (*name == "replace" || *name == "edit")
        *name = "Edit", *input = {{"file_path", pathOf()}};
    else if (*name == "run_shell_command")
        *name = "Bash", *input = {{"command", in.value("command").toString()}, {"description", in.value("description").toString()}};
    else if (*name == "glob")
        *name = "Glob", *input = {{"pattern", in.value("pattern").toString()}};
    else if (*name == "search_file_content" || *name == "grep_search" || *name == "grep")
        *name = "Grep", *input = {{"pattern", in.value("pattern").toString()}};
    else if (*name == "google_web_search" || *name == "web_search")
        *name = "WebSearch", *input = {{"query", in.value("query").toString()}};
    else if (*name == "web_fetch") {
        static const QRegularExpression url(R"(https?://\S+)");
        const QString address = in.contains("url") ? in.value("url").toString()
                                                   : url.match(in.value("prompt").toString()).captured(0);
        *name = "WebFetch", *input = {{"url", address}};
    }
}
}  // namespace

QList<ChatEvent> StreamParser::parseGemini(const QJsonObject &event) {
    QList<ChatEvent> events;
    const QString type = event.value("type").toString();
    if (type == "init") {
        m_sessionId = event.value("session_id").toString();
        if (!m_sessionId.isEmpty())
            events.append(ChatEvent::make(ChatEvent::Session, m_sessionId));
    } else if (type == "message") {
        const QString text = event.value("content").toString();
        if (event.value("role").toString() != "assistant" || text.isEmpty())
            return events;
        if (event.value("delta").toBool()) {
            if (!m_inText) {
                events.append(ChatEvent::make(ChatEvent::TextStart));
                m_inText = true;
                m_reply.clear();
            }
            events.append(ChatEvent::make(ChatEvent::TextDelta, text));
            m_reply += text;
        } else {
            events.append(ChatEvent::make(ChatEvent::Text, text));
            m_inText = false;
            m_reply = text;
        }
    } else if (type == "tool_use") {
        m_inText = false;
        const QString id = "gemini-" + event.value("tool_id").toString();
        QString name = event.value("tool_name").toString();
        QJsonObject input = event.value("parameters").toObject();
        geminiStep(&name, &input);
        ChatEvent tool = ChatEvent::make(ChatEvent::ToolStart, {}, id, name);
        tool.input = input;
        events.append(tool);
        m_startedTools.insert(id);
    } else if (type == "tool_result") {
        const QString id = "gemini-" + event.value("tool_id").toString();
        const bool failed = event.value("status").toString() != "success";
        QString output = event.value("output").toString();
        if (failed && output.isEmpty())
            output = event.value("error").toObject().value("message").toString();
        ChatEvent result = ChatEvent::make(ChatEvent::ToolResult, output, id);
        result.failed = failed;
        events.append(result);
    } else if (type == "error") {
        if (event.value("severity").toString() != "warning")
            m_lastError = event.value("message").toString();
    } else if (type == "result") {
        m_sawResult = true;
        m_inText = false;
        ChatEvent done = ChatEvent::make(ChatEvent::Result, m_reply);
        done.failed = event.value("status").toString() != "success";
        if (done.failed) {
            done.text = event.value("error").toObject().value("message").toString();
            if (done.text.trimmed().isEmpty())
                done.text = m_lastError;
            if (done.text.trimmed().isEmpty())
                done.text = QCoreApplication::translate("Tools", "Gemini couldn't finish.");
        }
        events.append(done);
    }
    return events;
}

QString describeTool(const QString &name, const QJsonObject &input, const QString &workingFolder, QString *object) {
    if (object)
        object->clear();
    // tr(text).arg(...), noting where the first placeholder went: everything
    // from there on is the step's object ("src/x.css", "“plans”"), whatever
    // the language puts in front of it.
    const auto fill = [object](const char *text, const QString &a, const QString &b = QString()) {
        const QString pattern = tr(text);
        int at = -1;
        for (const char *mark : {"%1", "%2"}) {
            const int i = pattern.indexOf(QLatin1String(mark));
            if (i >= 0 && (at < 0 || i < at))
                at = i;
        }
        const QString label = b.isNull() ? pattern.arg(a) : pattern.arg(a, b);
        if (object && at >= 0) {
            // an opening quote belongs to the object
            if (at > 0 && QStringLiteral("“\"«'‘").contains(pattern.at(at - 1)))
                --at;
            *object = label.mid(at).trimmed();
        }
        return label;
    };
    const auto path = [&](const char *key) { return shortPath(input.value(key).toString(), workingFolder); };
    if (name == "Read")
        return fill("Reading %1", path("file_path"));
    if (name == "Write")
        return fill("Writing %1", path("file_path"));
    if (name == "Edit" || name == "MultiEdit")
        return fill("Editing %1", path("file_path"));
    if (name == "NotebookEdit")
        return fill("Editing %1", path("notebook_path"));
    if (name == "Bash") {
        const QString description = input.value("description").toString().trimmed();
        return description.isEmpty() ? tr("Running a command…") : fill("Running a command: %1", description);
    }
    if (name == "Glob" || name == "Grep")
        return tr("Searching files…");
    if (name == "WebSearch") {
        const QString query = input.value("query").toString();
        return query.isEmpty() ? tr("Searching the web…") : fill("Searching the web for “%1”", query);
    }
    if (name == "WebFetch") {
        const QString host = QUrl(input.value("url").toString()).host();
        return host.isEmpty() ? tr("Reading a web page…") : fill("Reading a web page on %1", host);
    }
    if (name == "Task" || name == "Agent") {
        const QString description = input.value("description").toString().trimmed();
        return description.isEmpty() ? tr("Asking a helper…") : fill("Asking a helper: %1", description);
    }
    if (name == "TodoWrite")
        return tr("Updating the plan…");
    if (name == "Skill")
        return fill("Using the %1 skill", input.value("skill").toString());
    if (name == "ToolSearch")
        return tr("Looking for the right tool…");
    // The Antigravity CLI's tools (Gemini chats).
    if (name == "read_file" || name == "view_file")
        return fill("Reading %1", path(input.contains("Path") ? "Path" : "AbsolutePath"));
    if (name == "write_to_file")
        return fill("Writing %1", path(input.contains("TargetFile") ? "TargetFile" : "Path"));
    if (name == "replace_file_content" || name == "multi_replace_file_content" || name == "sed_file")
        return fill("Editing %1", path(input.contains("TargetFile") ? "TargetFile" : "Path"));
    if (name == "run_command") {
        const QString command = input.value("CommandLine").toString().simplified();
        return command.isEmpty() ? tr("Running a command…")
                                 : fill("Running a command: %1", command.size() > 60 ? command.left(60) + "…" : command);
    }
    if (name == "grep_search" || name == "find_by_name" || name == "list_dir")
        return tr("Searching files…");
    if (name == "search_web") {
        const QString query = input.value("query").toString();
        return query.isEmpty() ? tr("Searching the web…") : fill("Searching the web for “%1”", query);
    }
    if (name == "read_url_content")
        return tr("Reading a web page…");
    if (name.startsWith("mcp__")) {
        const QStringList parts = name.mid(5).split("__");
        const QString service = words(parts.value(0));
        const QString action = words(parts.mid(1).join(" "));
        return action.isEmpty() ? fill("Using %1", service) : fill("Using %1 (%2)", service, action);
    }
    return fill("Using %1…", words(name));
}

QString describeToolInput(const QString &name, const QJsonObject &input) {
    if (name == "Bash")
        return input.value("command").toString();
    QStringList lines;
    for (auto it = input.begin(); it != input.end(); ++it) {
        QString value;
        if (it.value().isString())
            value = it.value().toString();
        else if (it.value().isBool())
            value = it.value().toBool() ? "yes" : "no";
        else if (it.value().isDouble())
            value = QString::number(it.value().toDouble());
        else if (it.value().isArray())
            value = QString::number(it.value().toArray().size()) + " items";
        else if (it.value().isObject())
            value = QString::fromUtf8(QJsonDocument(it.value().toObject()).toJson(QJsonDocument::Compact));
        if (value.size() > 600)
            value = value.left(600) + "…";
        lines << QString("%1: %2").arg(words(it.key()), value);
    }
    return lines.join("\n");
}
