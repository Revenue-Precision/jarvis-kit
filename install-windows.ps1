<#
install-windows.ps1 — Jarvis on Windows, from nothing. Run this in PowerShell instead of ./install.sh the first time.

  .\install-windows.ps1                 installs what's missing with winget, then runs install.sh in Git Bash
  .\install-windows.ps1 -Check          only say what's missing (changes nothing)
  .\install-windows.ps1 -DryRun         say what it would install, then run install.sh --dry-run (changes nothing)
  .\install-windows.ps1 -SandboxHome D  install Jarvis's files into folder D instead of your home: files only, no
                                        scheduled tasks, your own ~/.claude untouched (for trying it out, and the tests)
  .\install-windows.ps1 -- <options>    anything after -- goes to install.sh (--yes, --name Sam, --no-claude-hooks ...)

On a PC that already has a Claude Code setup (other tools' hooks in ~/.claude/settings.json, a CLAUDE.md of your own),
install.sh leaves those two files exactly as they are, keeps Jarvis's own Claude runs away from those hooks, switches
on only the talk key, and replaces no file it didn't put there. -DryRun shows what it would change, as a diff. To allow more:
  -AllowClaudeHooks       Jarvis's hooks in settings.json too (--allow-claude-hooks)
  -AllowClaudeMd          the kit-rules line in CLAUDE.md too (--allow-claude-md)
  -AllowBackgroundJobs    the timed jobs too: morning brief, day wrap, meetings (--allow-background-jobs)
  -AllowReplace           replace files Jarvis didn't put there, backed up first (--allow-replace)

It installs, per user and only when missing: Git for Windows (Jarvis's scripts run in its Git Bash), Python 3, jq and the
GitHub CLI. Nothing is removed. No administrator rights are needed. Without winget (Windows Sandbox, some company PCs)
jq is downloaded from its GitHub release instead and checked against its published SHA-256; Git and Python then have
to be there already (tests/windows-sandbox.sh maps them into a Sandbox).
A fresh Windows may not run scripts: start it with  powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
(that allows this one run only; nothing is changed for other scripts). Claude Code itself is installed the way Anthropic
says (irm https://claude.ai/install.ps1 | iex); this script tells you if it's missing.
What a real install changes in your home is listed in docs/WINDOWS.md ("What the installer changes"), and
`jarvis-kit uninstall` takes it all out again.
#>
[CmdletBinding()]
param(
  [switch]$Check,
  [switch]$DryRun,
  [string]$SandboxHome = "",
  [switch]$AllowClaudeHooks,
  [switch]$AllowClaudeMd,
  [switch]$AllowBackgroundJobs,
  [switch]$AllowReplace,
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)
$ErrorActionPreference = 'Stop'
$Kit = Split-Path -Parent $MyInvocation.MyCommand.Path
function Say([string]$m) { Write-Host $m }

if ($PSVersionTable.PSEdition -eq 'Core' -and -not $IsWindows) { Say "install-windows.ps1 is for Windows. On Omarchy or a server, run ./install.sh"; exit 1 }
$build = [Environment]::OSVersion.Version.Build
if ($build -lt 17763) { Say "Jarvis needs Windows 10 (1809) or newer; this is build $build."; exit 1 }

# --- what's here
# This window's PATH is the one it opened with: a tool installed since (by winget, by an earlier run of this script)
# isn't on it yet. Add the folders the registry now lists, and winget's own, keeping what this window already has.
function Update-SessionPath {
  $dirs = @()
  foreach ($scope in 'Machine', 'User') { $dirs += ([Environment]::GetEnvironmentVariable('Path', $scope) -split ';') }
  $wg = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet'
  $dirs += (Join-Path $wg 'Links')
  $dirs += @(Get-ChildItem -Directory -Path (Join-Path $wg 'Packages') -Filter 'jqlang.jq_*' -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName 'jq.exe') } | ForEach-Object { $_.FullName })
  $have = $env:Path -split ';'
  foreach ($d in $dirs) {
    if (-not $d) { continue }
    $d = [Environment]::ExpandEnvironmentVariables($d)
    $there = $false; try { $there = Test-Path -LiteralPath $d } catch { }
    if (($have -notcontains $d) -and $there) { $env:Path = $env:Path.TrimEnd(';') + ';' + $d; $have += $d }
  }
}
function Find-Jq {
  $c = Get-Command jq.exe -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  return $null
}
Update-SessionPath
function Find-Bash {
  foreach ($p in @("$env:ProgramFiles\Git\bin\bash.exe", "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe", "${env:ProgramFiles(x86)}\Git\bin\bash.exe")) {
    if ($p -and (Test-Path $p)) { return $p }
  }
  $g = Get-Command git.exe -ErrorAction SilentlyContinue
  if ($g) { $b = Join-Path (Split-Path (Split-Path $g.Source)) 'bin\bash.exe'; if (Test-Path $b) { return $b } }
  return $null
}
function Find-Python {
  foreach ($c in @(Get-Command python.exe -All -ErrorAction SilentlyContinue)) {
    if ($c.Source -notlike '*\WindowsApps\*') { return $c.Source }   # the WindowsApps one only opens the Store
  }
  $py = Get-Command py.exe -ErrorAction SilentlyContinue
  if ($py) { $p = (& $py.Source -3 -c "import sys; print(sys.executable)" 2>$null); if ($p -and (Test-Path $p)) { return $p } }
  return $null
}
$want = [ordered]@{}
if (-not (Find-Bash)) { $want['Git for Windows (Git Bash)'] = 'Git.Git' }
if (-not (Find-Python)) { $want['Python 3'] = 'Python.Python.3.12' }
if (-not (Find-Jq)) { $want['jq'] = 'jqlang.jq' }
if (-not (Get-Command gh.exe -ErrorAction SilentlyContinue)) { $want['GitHub CLI (optional: agents open pull requests)'] = 'GitHub.cli' }
$haveClaude = [bool](Get-Command claude -ErrorAction SilentlyContinue)
$haveWinget = [bool](Get-Command winget.exe -ErrorAction SilentlyContinue)

if ($want.Count -eq 0) { Say "Git Bash, Python, jq and the GitHub CLI: all there." }
else { Say "To install with winget (for you only, no admin):"; $want.GetEnumerator() | ForEach-Object { Say ("  {0,-48} winget install -e --id {1}" -f $_.Key, $_.Value) } }
if (-not $haveClaude) { Say "Claude Code isn't installed yet: irm https://claude.ai/install.ps1 | iex   (then run claude once and sign in)" }
if ($Check) { exit 0 }

# jq without winget: its own release, pinned to 1.7.1 and checked against the SHA-256 the release publishes
function Install-JqDirect {
  $dir = Join-Path $env:LOCALAPPDATA 'Programs\jq'; New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $exe = Join-Path $dir 'jq.exe'
  Say "Downloading jq 1.7.1 from github.com/jqlang/jq (about 1 MB)"
  Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/jqlang/jq/releases/download/jq-1.7.1/jq-windows-amd64.exe' -OutFile "$exe.part"
  if ((Get-FileHash "$exe.part" -Algorithm SHA256).Hash -ne '7451FBBF37FEFFB9BF262BD97C54F0DA558C63F0748E64152DD87B0A07B6D6AB') {
    Remove-Item -Force "$exe.part"; Say "The jq download doesn't match its published checksum, so it was deleted. Install jq by hand."; exit 1
  }
  Move-Item -Force "$exe.part" $exe
  $u = [Environment]::GetEnvironmentVariable('Path', 'User')
  if (-not (($u -split ';') -contains $dir)) { [Environment]::SetEnvironmentVariable('Path', (($u.TrimEnd(';') + ';' + $dir).TrimStart(';')), 'User') }
  $env:Path += ";$dir"
}

# --- install what's missing
if ($want.Count -gt 0) {
  if ($DryRun) { Say "[dry-run] nothing installed." }
  elseif (-not $haveWinget) {
    if ($want.Contains('jq')) { Install-JqDirect; $want.Remove('jq') }
    $need = @($want.Keys | Where-Object { $_ -notlike 'GitHub CLI*' })
    if ($need.Count -gt 0) {
      Say "winget isn't here (it comes with the App Installer from the Microsoft Store). Install these by hand, then run this again:"
      Say "  Git for Windows: https://git-scm.com/download/win    Python 3: https://www.python.org/downloads/windows/"
      exit 1
    }
  }
  else {
    # winget's "already installed" and "no newer version" codes mean it's there: that's a success here
    function Test-WingetOk([int]$code, [string]$id) {
      if ($code -in 0, -1978335189, -1978335135) { return $true }   # 0x8A15002B no applicable update, 0x8A150061 already installed
      & winget.exe list -e --id $id --accept-source-agreements --disable-interactivity *> $null
      return ($LASTEXITCODE -eq 0)
    }
    foreach ($id in $want.Values) {
      & winget.exe install -e --id $id --scope user --accept-package-agreements --accept-source-agreements --disable-interactivity
      if (-not (Test-WingetOk $LASTEXITCODE $id) -and $id -ne 'GitHub.cli') {
        # some packages have no per-user installer: try the default scope (it may ask for permission once)
        & winget.exe install -e --id $id --accept-package-agreements --accept-source-agreements --disable-interactivity
        if (-not (Test-WingetOk $LASTEXITCODE $id)) { Say "winget couldn't install $id. Fix what it says above, then run this again."; exit 1 }
      }
    }
    # winget's new folders reach PATH only in new windows: add them to this one
    Update-SessionPath
    if ($want.Contains('jq') -and -not (Find-Jq)) {
      Say "winget installed jq, but this window can't find it yet. Open a new PowerShell window and run this again."; exit 1
    }
  }
}

$bash = Find-Bash
if (-not $bash) {
  if ($DryRun) { Say "[dry-run] Git Bash would be installed first; install.sh --dry-run needs it, so stopping here."; exit 0 }
  Say "Git Bash still isn't found. Open a new PowerShell window and run this again."; exit 1
}

# --- hand over to install.sh, in Git Bash
$args2 = @()
if ($DryRun) { $args2 += '--dry-run' }
if ($AllowClaudeHooks) { $args2 += '--allow-claude-hooks' }
if ($AllowClaudeMd) { $args2 += '--allow-claude-md' }
if ($AllowBackgroundJobs) { $args2 += '--allow-background-jobs' }
if ($AllowReplace) { $args2 += '--allow-replace' }
$args2 += $Rest | Where-Object { $_ -ne '--' }
$env:JARVIS_TERMINAL_PATH = $null
$py = Find-Python
if ($py) { $env:JARVIS_PYTHON = (& $bash -lc "cygpath -u '$($py -replace "'", "'\''")'").Trim() }
$kitPosix = (& $bash -lc "cygpath -u '$($Kit -replace "'", "'\''")'").Trim()
if ($SandboxHome) {
  New-Item -ItemType Directory -Force -Path $SandboxHome | Out-Null
  $homePosix = (& $bash -lc "cygpath -u '$((Resolve-Path $SandboxHome).Path -replace "'", "'\''")'").Trim()
  Say "Installing into $SandboxHome (files only: no scheduled tasks, your own ~/.claude is not touched)"
  $env:JARVIS_WIN_TASKS = 'off'
  & $bash -lc "export HOME='$homePosix'; exec bash '$kitPosix/install.sh' `"`$@`"" jarvis @args2
} else {
  & $bash -lc "exec bash '$kitPosix/install.sh' `"`$@`"" jarvis @args2
}
exit $LASTEXITCODE
