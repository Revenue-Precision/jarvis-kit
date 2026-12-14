#pragma once

// Starting programs, where Windows differs. The Jarvis kit's commands are bash and Python scripts with no
// extension: Windows can't start them itself, and Qt doesn't call them executable there. On Windows these
// calls run them through Git Bash (platform_win.cpp); on Linux and macOS they are the plain Qt calls, so
// the shared code changes by one call at each place it starts something.

#include <QFileInfo>
#include <QProcess>
#include <QProcessEnvironment>
#include <QString>
#include <QStringList>

namespace Platform {
#ifdef Q_OS_WIN
bool isProgram(const QString &path);
void start(QProcess *process, const QString &program, const QStringList &args);
bool startDetached(const QString &program, const QStringList &args, const QString &directory,
                   qint64 *pid = nullptr);
#else
inline bool isProgram(const QString &path) { return QFileInfo(path).isExecutable(); }
inline void start(QProcess *process, const QString &program, const QStringList &args) {
    process->start(program, args);
}
inline bool startDetached(const QString &program, const QStringList &args, const QString &directory,
                          qint64 *pid = nullptr) {
    return QProcess::startDetached(program, args, directory, pid);
}
#endif
}  // namespace Platform

#ifdef Q_OS_WIN
// The rest of what Windows needs, called only from Q_OS_WIN branches.
namespace WinPlatform {
// Git Bash's own bash.exe (usr\bin), in the Windows form, or empty when Git for Windows isn't found.
QString bash();
// C:/Users/me -> /c/Users/me, the form Git Bash takes.
QString posixPath(const QString &path);
// Puts ~/.local/bin (where Anthropic's installer puts claude.exe, and the kit its commands) on PATH.
void adoptPath();
// Whether a process started earlier is still running.
bool processAlive(qint64 pid);
// A Claude Code session in a window of its own: through the kit's jarvis-term (Windows Terminal) when the
// kit is there, else in a new console window. command is the program and its arguments.
bool openTerminal(const QString &title, const QString &folder, const QStringList &command);
// Anthropic's installer for Windows: program, then its arguments.
QStringList installClaudeCommand();
// Settings > Accessibility > Visual effects > Animation effects switched off: moves become short fades.
bool reduceMotion();
// A contrast theme is on (Settings > Accessibility > Contrast themes): stronger borders and text.
bool highContrast();
}  // namespace WinPlatform
#endif
