<#
install-windows.ps1 — Jarvis on Windows, from nothing. Run this in PowerShell instead of ./install.sh the first time.

  .\install-windows.ps1                 installs what's missing with winget, then runs install.sh in Git Bash
  .\install-windows.ps1 -Check          only say what's missing (changes nothing)
  .\install-windows.ps1 -DryRun         say what it would install, then run install.sh --dry-run (changes nothing)
  .\install-windows.ps1 -SandboxHome D  install Jarvis's files into folder D instead of your home: files only, no
                                        scheduled tasks, your own ~/.claude untouched (for trying it out, and the tests)
  .\install-windows.ps1 -- <options>    anything after -- goes to install.sh (--yes, --name Sam, --no-claude-hooks ...)

It installs, per user and only when missing: Git for Windows (Jarvis's scripts run in its Git Bash), Python 3, jq and the
GitHub CLI. Nothing is removed. No administrator rights are needed. Claude Code itself is installed the way Anthropic
says (irm https://claude.ai/install.ps1 | iex); this script tells you if it's missing.
What a real install changes in your home is listed in docs/WINDOWS.md ("What the installer changes"), and
`jarvis-kit uninstall` takes it all out again.
#>
[CmdletBinding()]
param(
  [switch]$Check,
  [switch]$DryRun,
  [string]$SandboxHome = "",
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)
$ErrorActionPreference = 'Stop'
$Kit = Split-Path -Parent $MyInvocation.MyCommand.Path
function Say([string]$m) { Write-Host $m }

if ($PSVersionTable.PSEdition -eq 'Core' -and -not $IsWindows) { Say "install-windows.ps1 is for Windows. On Omarchy or a server, run ./install.sh"; exit 1 }
$build = [Environment]::OSVersion.Version.Build
if ($build -lt 17763) { Say "Jarvis needs Windows 10 (1809) or newer; this is build $build."; exit 1 }

# --- what's here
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
if (-not (Get-Command jq.exe -ErrorAction SilentlyContinue)) { $want['jq'] = 'jqlang.jq' }
if (-not (Get-Command gh.exe -ErrorAction SilentlyContinue)) { $want['GitHub CLI (optional: agents open pull requests)'] = 'GitHub.cli' }
$haveClaude = [bool](Get-Command claude -ErrorAction SilentlyContinue)
$haveWinget = [bool](Get-Command winget.exe -ErrorAction SilentlyContinue)

if ($want.Count -eq 0) { Say "Git Bash, Python, jq and the GitHub CLI: all there." }
else { Say "To install with winget (for you only, no admin):"; $want.GetEnumerator() | ForEach-Object { Say ("  {0,-48} winget install -e --id {1}" -f $_.Key, $_.Value) } }
if (-not $haveClaude) { Say "Claude Code isn't installed yet: irm https://claude.ai/install.ps1 | iex   (then run claude once and sign in)" }
if ($Check) { exit 0 }

# --- install what's missing
if ($want.Count -gt 0) {
  if ($DryRun) { Say "[dry-run] nothing installed." }
  elseif (-not $haveWinget) { Say "winget isn't here (it comes with the App Installer from the Microsoft Store). Install the list above by hand, then run this again."; exit 1 }
  else {
    foreach ($id in $want.Values) {
      & winget.exe install -e --id $id --scope user --accept-package-agreements --accept-source-agreements --disable-interactivity
      if ($LASTEXITCODE -ne 0 -and $id -ne 'GitHub.cli') {
        # some packages have no per-user installer: try the default scope (it may ask for permission once)
        & winget.exe install -e --id $id --accept-package-agreements --accept-source-agreements --disable-interactivity
        if ($LASTEXITCODE -ne 0) { Say "winget couldn't install $id. Fix what it says above, then run this again."; exit 1 }
      }
    }
    # winget's new folders reach PATH only in new windows: add them to this one
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + [Environment]::GetEnvironmentVariable('Path', 'Machine')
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
