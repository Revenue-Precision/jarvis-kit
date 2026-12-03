# shellcheck shell=bash
# Sourced first thing by install.sh and bin/jarvis-kit. On Windows (Git Bash) it puts the kit's stand-ins for Linux
# commands and a real Python on PATH (modules/windows/.../env.sh): those of this HOME once Jarvis is installed, the
# kit's own before that. Anywhere else it does nothing.
case "${JARVIS_OS_OVERRIDE:-$(uname -s)}" in
  MINGW*|MSYS*|CYGWIN*|Windows*)
    _wb_dir=${KIT_SRC:-}/modules/windows/home/.local/share/jarvis/windows
    if [ -f "$HOME/.local/share/jarvis/windows/env.sh" ]; then _wb_env=$HOME/.local/share/jarvis/windows/env.sh; _wb_shims=$HOME/.local/share/jarvis/windows/shims
    else _wb_env=$_wb_dir/env.sh; _wb_shims=$_wb_dir/shims; fi
    # shellcheck disable=SC1090
    [ -f "$_wb_env" ] && WIN_SHIMS=$_wb_shims . "$_wb_env"
    unset _wb_dir _wb_env _wb_shims ;;
esac
