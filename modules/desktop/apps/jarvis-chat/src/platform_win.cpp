// Windows: starting the Jarvis kit's commands, Claude Code's installer and terminal windows (see platform.h).

#include "platform.h"

#include <QDir>
#include <QRegularExpression>
#include <QStandardPaths>

#include <string>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

namespace {

// What Windows starts by itself; anything else (the kit's bash and Python scripts) goes through Git Bash.
bool runsItself(const QString &path) {
    const QString suffix = QFileInfo(path).suffix().toLower();
    return suffix == "exe" || suffix == "com" || suffix == "bat" || suffix == "cmd";
}

// The arguments go to bash in the environment, one variable each, never on the command line: Git Bash reads a
// Windows command line its own way (a ' outside double quotes starts a quote, * and ? are expanded), and Qt
// quotes an argument only when it has a space, so "don't" or "*.md" would arrive changed. A variable arrives
// exactly. The fixed script below puts them back in order and runs the first one, so exec honours its first
// line: the kit's installer points that at its jrun (or jrun-py) launcher on Windows, which gives the script
// the kit's PATH and Python. /usr/bin goes first because a bash started by a Windows program has only the
// Windows PATH, without Git's own tools.
const char *const kRunArguments =
    "PATH=\"/usr/bin:$PATH\"; set --; i=0; "
    "while [ \"$i\" -lt \"${JARVIS_CHAT_ARGC:-0}\" ]; do v=JARVIS_CHAT_ARG$i; set -- \"$@\" \"${!v}\"; unset \"$v\"; "
    "i=$((i + 1)); done; unset JARVIS_CHAT_ARGC v i; exec \"$@\"";

struct Command {
    QString program;
    QStringList args;
    QProcessEnvironment environment;
};

Command command(const QString &program, const QStringList &args, const QProcessEnvironment &base) {
    if (runsItself(program))
        return {program, args, base};
    QProcessEnvironment environment = base.isEmpty() ? QProcessEnvironment::systemEnvironment() : base;
    const QStringList all = QStringList{WinPlatform::posixPath(program)} + args;
    environment.insert("JARVIS_CHAT_ARGC", QString::number(all.size()));
    for (int i = 0; i < all.size(); ++i)
        environment.insert(QStringLiteral("JARVIS_CHAT_ARG%1").arg(i), all.at(i));
    return {WinPlatform::bash(), {"-c", QString::fromLatin1(kRunArguments)}, environment};
}

// A program started in the background gets no console window of its own (none flashes up).
void hideConsole(QProcess &process) {
    process.setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments *a) {
        a->flags &= ~DWORD(CREATE_NEW_CONSOLE | DETACHED_PROCESS);
        a->flags |= CREATE_NO_WINDOW;
    });
}

bool isFile(const QString &path) { return !path.isEmpty() && QFileInfo(path).isFile(); }

}  // namespace

// ---- Platform ----

bool Platform::isProgram(const QString &path) {
    if (!isFile(path))
        return false;
    return runsItself(path) || !WinPlatform::bash().isEmpty();
}

void Platform::start(QProcess *process, const QString &program, const QStringList &args) {
    const Command c = command(program, args, process->processEnvironment());
    if (!c.environment.isEmpty())
        process->setProcessEnvironment(c.environment);
    hideConsole(*process);
    process->start(c.program, c.args);
}

bool Platform::startDetached(const QString &program, const QStringList &args, const QString &directory,
                             qint64 *pid) {
    const Command c = command(program, args, QProcessEnvironment());
    if (c.program.isEmpty())
        return false;
    QProcess process;
    process.setProgram(c.program);
    process.setArguments(c.args);
    process.setWorkingDirectory(directory);
    if (!c.environment.isEmpty())
        process.setProcessEnvironment(c.environment);
    hideConsole(process);
    return process.startDetached(pid);
}

// ---- WinPlatform ----

QString WinPlatform::bash() {
    // Git doesn't move while the window is open: looked for once. Never bash.exe from PATH, which can be WSL's.
    static const QString found = [] {
        QStringList candidates{qEnvironmentVariable("JARVIS_BASH_W")};
        // Next to the git that's on PATH: <Git>\cmd\git.exe, <Git>\bin\git.exe or <Git>\mingw64\bin\git.exe.
        const QString git = QStandardPaths::findExecutable("git");
        if (!git.isEmpty()) {
            const QDir dir = QFileInfo(git).absoluteDir();
            candidates << QDir::cleanPath(dir.absoluteFilePath("../usr/bin/bash.exe"))
                       << QDir::cleanPath(dir.absoluteFilePath("../../usr/bin/bash.exe"));
        }
        for (const char *root : {"ProgramW6432", "ProgramFiles"})
            if (qEnvironmentVariableIsSet(root))
                candidates << qEnvironmentVariable(root) + "/Git/usr/bin/bash.exe";
        candidates << qEnvironmentVariable("LOCALAPPDATA") + "/Programs/Git/usr/bin/bash.exe";
        for (const QString &candidate : std::as_const(candidates))
            if (isFile(candidate))
                return QDir::toNativeSeparators(QFileInfo(candidate).absoluteFilePath());
        return QString();
    }();
    return found;
}

QString WinPlatform::posixPath(const QString &path) {
    static const QRegularExpression drive("^([A-Za-z]):(?=/|$)");
    QString p = QDir::fromNativeSeparators(path);
    const QRegularExpressionMatch m = drive.match(p);
    if (m.hasMatch())
        p = "/" + m.captured(1).toLower() + p.mid(2);
    return p;
}

void WinPlatform::adoptPath() {
    const QString bin = QDir::toNativeSeparators(QDir::homePath() + "/.local/bin");
    QStringList parts = qEnvironmentVariable("PATH").split(';', Qt::SkipEmptyParts);
    for (const QString &part : std::as_const(parts))
        if (QDir::toNativeSeparators(QDir::cleanPath(part)).compare(bin, Qt::CaseInsensitive) == 0)
            return;
    parts.prepend(bin);
    qputenv("PATH", parts.join(';').toLocal8Bit());
}

bool WinPlatform::processAlive(qint64 pid) {
    if (pid <= 0)
        return false;
    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, DWORD(pid));
    if (!process)
        return false;
    DWORD code = 0;
    const bool alive = GetExitCodeProcess(process, &code) && code == STILL_ACTIVE;
    CloseHandle(process);
    return alive;
}

bool WinPlatform::openTerminal(const QString &title, const QString &folder, const QStringList &command) {
    if (command.isEmpty())
        return false;
    // With the kit: the same terminal as the agents and the main Jarvis session (jarvis-term run <title> <folder> ...).
    const QString kitTerminal = QDir::homePath() + "/.local/bin/jarvis-term";
    if (Platform::isProgram(kitTerminal)) {
        // MSYS2_ARG_CONV_EXCL: Git Bash would otherwise turn an argument like "/login" into C:/Program Files/Git/login
        // on its way to claude.exe.
        QStringList args{"run", title, posixPath(folder), "env", "-u", "CLAUDE_CONFIG_DIR", "MSYS2_ARG_CONV_EXCL=*",
                         posixPath(command.first())};
        args << command.mid(1);
        if (Platform::startDetached(kitTerminal, args, folder))
            return true;
    }
    // Without it: a console window of its own, titled, running the command in the folder.
    QProcess process;
    process.setProgram(command.first());
    process.setArguments(command.mid(1));
    process.setWorkingDirectory(folder);
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.remove("CLAUDE_CONFIG_DIR");
    process.setProcessEnvironment(environment);
    std::wstring windowTitle = title.toStdWString();
    process.setCreateProcessArgumentsModifier([&windowTitle](QProcess::CreateProcessArguments *a) {
        a->flags &= ~DWORD(CREATE_NO_WINDOW | DETACHED_PROCESS);
        a->flags |= CREATE_NEW_CONSOLE;
        a->startupInfo->lpTitle = windowTitle.data();
    });
    return process.startDetached();
}

QStringList WinPlatform::installClaudeCommand() {
    // Anthropic's installer for Windows (claude.ai/install.ps1): claude.exe goes to ~/.local/bin.
    return {"powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command",
            "irm https://claude.ai/install.ps1 | iex"};
}

bool WinPlatform::reduceMotion() {
    BOOL animations = TRUE;
    return SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &animations, 0) && !animations;
}

bool WinPlatform::highContrast() {
    HIGHCONTRASTW contrast = {};
    contrast.cbSize = sizeof(contrast);
    return SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(contrast), &contrast, 0)
           && (contrast.dwFlags & HCF_HIGHCONTRASTON) != 0;
}
