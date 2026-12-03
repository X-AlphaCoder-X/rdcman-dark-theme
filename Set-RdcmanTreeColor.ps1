<#
  Set-RdcmanTreeColor.ps1  (full-window version)

  Recolors ALL of RDCMan: server tree, menu bar and its dropdowns, right-click
  menus, title bar, borders, status/side panels, scrollbars, dialogs, and the
  empty area around a session that is smaller than the window (e.g. 800x600).
  The RDP session itself (the remote screen) is never touched.

  HOW IT WORKS
  Colors of the menu bar and panels are drawn inside RDCMan, so they cannot be
  changed from outside. This script therefore STARTS RDCMan itself (inside this
  PowerShell window) and recolors it from the inside, skipping every RDP control.
  -> Close RDCMan first; open it through this script from now on.
  -> Keep this window open: closing it closes RDCMan too.
  -> The script restarts itself as Administrator automatically (UAC prompt).

  RDCMan LOCATION
  Default is C:\Tools\RDCMan (change $DefaultRdcmanPath below), or use menu
  option P to set another folder/exe; your choice is remembered. If RDCMan
  cannot be found, the script asks for it.

  Examples:
    .\Set-RdcmanTreeColor.ps1                      (menu)
    .\Set-RdcmanTreeColor.ps1 -Choice 2
    .\Set-RdcmanTreeColor.ps1 -BackColor '#3B3F46'
    .\Set-RdcmanTreeColor.ps1 -RdcmanPath 'C:\Tools\RDCMan'

  Shortcut that hides this window (closing RDCMan ends it):
    powershell.exe -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\path\Set-RdcmanTreeColor.ps1" -Choice 2

  IF THE SERVER LIST STILL BLINKS WHEN FOCUS MOVES BETWEEN IT AND A SESSION
    1. Start with  -Trace  (or press T in the menu). Click the session, the server
       list, the session again a few times, then close RDCMan.
    2. The recording is %TEMP%\rdcman-color-trace.txt - send that file.
    Optional switches live in  %APPDATA%\rdcman-color-options.txt  (words separated by
    spaces or new lines; the file does not exist until you create it):
      stopanim      cut off the theme's selection/hover animation on the server list
      nodouble      turn off double buffering on the server list
      keeptreefill  go back to the old behavior (guard fills the list background itself)
      keephot       leave hot-tracking alone      keepfade   leave expander fading alone
      selectcolors  swap the system selected-row colors for theme colors (no visible effect on the
                    tested machine: the tree draws its selection through the dark theme)
      darktree      give the server list the animated dark theme back (dark scrollbar, but the selected
                    row fades between its two greys on every focus change = the blink). By default the
                    list is handled like stock RDCMan and only its colors are ours.
      notheme       server list rows are drawn the classic way (default); its scrollbar still gets the
                    dark theme unless lightscroll is also given
      lightscroll   leave the server list scrollbar light (no theme on the list at all)
      lightheader   leave the column header bar of the "connect servers" popup alone (white)
      darklist      give the popup's list the animated dark theme again instead of classic rows
      handsoff      do not turn on double buffering for the server list
      freezefocus   while the server list handles gaining/losing focus its painting is paused, so
                    RDCMan's own color calls (UpdateColors) cannot trigger repaints; only the selected
                    row is repainted afterwards. Switch it in the menu with F (on by default); the menu
                    setting wins over this file.
      nocolorskip   pass every tree color message on (the old behavior) instead of ignoring ones that change nothing
      sessionguard  also paint the area behind each RDP session in the theme color (this was always on
                    before; off now because it paints at the very moment focus moves into a session)
      trace         same as -Trace
#>

# ===================== safety wrapper (runs first, do not edit) ===============
# Runs the main script (inside the comment block below) and catches EVERY error -
# a wrong parameter, a broken line, anything - shows it, saves it, and waits for
# Enter. The window can never close on an error.
$ErrorActionPreference = 'Stop'
$RdcScriptFile = $PSCommandPath
if (-not $RdcScriptFile) { $RdcScriptFile = $MyInvocation.MyCommand.Path }
$RdcErrorLog = Join-Path $env:TEMP 'rdcman-color-error.txt'
$global:RdcIsChild = $false
$RdcFailed = $false
try {
    $RdcText  = [IO.File]::ReadAllText($RdcScriptFile)
    $RdcStart = $RdcText.IndexOf("`n<#" + '__RDC_MAIN_START__')
    $RdcEnd   = $RdcText.LastIndexOf("`n" + '__RDC_MAIN_END__' + '#>')
    if ($RdcStart -lt 0 -or $RdcEnd -lt $RdcStart) { throw 'The main part of the script is missing or damaged.' }
    $RdcStart = $RdcText.IndexOf("`n", $RdcStart + 1) + 1
    $RdcMain  = [ScriptBlock]::Create($RdcText.Substring($RdcStart, $RdcEnd - $RdcStart))
    & $RdcMain @args
}
catch {
    $RdcFailed = $true
    $RdcErr = $_
    $RdcMsg = ($RdcErr | Out-String)
    if ($RdcErr.ScriptStackTrace) { $RdcMsg += "`r`nAt: " + $RdcErr.ScriptStackTrace }
    if ($RdcErr.Exception -and $RdcErr.Exception.InnerException) { $RdcMsg += "`r`nInner: " + $RdcErr.Exception.InnerException.ToString() }
    Write-Host ''
    Write-Host 'ERROR:' -ForegroundColor Red
    Write-Host $RdcMsg -ForegroundColor Red
    $RdcLogMsg = $RdcMsg
    # %TEMP% first: it is often the short form (C:\Users\JOHNSM~1\...), which the profile path does not match.
    foreach ($RdcPair in @(@($env:TEMP, '%TEMP%'), @($env:TMP, '%TEMP%'), @($env:USERPROFILE, '%USERPROFILE%'), @($env:USERNAME, '<user>'), @($env:COMPUTERNAME, '<computer>'), @($env:USERDOMAIN, '<domain>'))) {
        if ($RdcPair[0] -and $RdcPair[0].Length -ge 3) { $RdcLogMsg = $RdcLogMsg -replace [regex]::Escape($RdcPair[0]), $RdcPair[1] }
    }
    try { Add-Content -LiteralPath $RdcErrorLog -Value ("[{0}] {1}`r`n" -f (Get-Date), $RdcLogMsg) } catch { }   # the log itself failed: nowhere left to report it
    Write-Host "Saved to $RdcErrorLog" -ForegroundColor Yellow
}
finally {
    if ($RdcFailed) {
        if ($global:RdcIsChild) { exit 1 }          # helper process: the main window shows it
        try { [void](Read-Host 'Press Enter to close') } catch { Start-Sleep -Seconds 3600 }
    }
}
return

<#__RDC_MAIN_START__  (main script - read and run by the wrapper above)
[CmdletBinding()]
param(
    [int]$Choice = 0,
    [string]$BackColor,
    [string]$TextColor,
    [string]$LineColor,
    [string]$RdcmanPath,
    [int]$PollMs = 500,
    [string]$SessionBackground = '',   # color the empty area around a small session (On/Off); remembered
    [switch]$NoElevate,
    [switch]$Trace,         # record what the window does on a focus change (%TEMP%\rdcman-color-trace.txt)
    [switch]$HostChild      # internal: the child process that actually runs RDCMan
)

$ErrorActionPreference = 'Stop'

# Errors are caught and shown by the safety wrapper at the top of the file.
$logFile = Join-Path $env:TEMP 'rdcman-color-error.txt'

# Errors the launcher caught and stepped past go to $logFile: once per place, at most 40 a run, as the error
# type and message with the user's profile path, user name and computer name taken out. Never writes output.
$script:loggedPlaces = @{}
# Takes the user's profile path, user name and computer name out of text written to a log file. %TEMP% goes
# first: it is often the short form (C:\Users\JOHNSM~1\...), which the profile path does not match.
function Hide-Private([string]$Text) {
    if (-not $Text) { return $Text }
    foreach ($pair in @(@($env:TEMP, '%TEMP%'), @($env:TMP, '%TEMP%'), @($env:USERPROFILE, '%USERPROFILE%'), @($env:USERNAME, '<user>'), @($env:COMPUTERNAME, '<computer>'), @($env:USERDOMAIN, '<domain>'))) {
        if ($pair[0] -and $pair[0].Length -ge 3) { $Text = $Text -replace [regex]::Escape($pair[0]), $pair[1] }
    }
    return $Text
}
function Write-CaughtError([string]$Where, $Err) {
    try {
        if ($script:loggedPlaces.ContainsKey($Where) -or $script:loggedPlaces.Count -ge 40) { return }
        $script:loggedPlaces[$Where] = $true
        $ex = if ($Err -is [System.Management.Automation.ErrorRecord]) { $Err.Exception } else { $Err }
        $msg = ("{0}: {1}" -f $ex.GetType().Name, $ex.Message) -replace '[\r\n]+', ' '
        if ($msg.Length -gt 200) { $msg = $msg.Substring(0, 200) + '...' }
        Add-Content -LiteralPath $logFile -Value ("[{0}] caught error in {1}: {2}" -f (Get-Date), $Where, (Hide-Private $msg))
    }
    catch { }   # logging must never stop the launcher
}
$global:RdcIsChild = [bool]$HostChild

# Default RDCMan location - change this line if you move RDCMan (folder or full .exe path).
$DefaultRdcmanPath = 'C:\Tools\RDCMan'

# ------------------------------------------ restart as Administrator + STA ---
# The system folder comes from Windows itself, not from %WINDIR%: a user variable can change %WINDIR%, and this
# path is started as Administrator.
$psExe = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
$scriptPath = $RdcScriptFile
$scriptDir  = Split-Path -LiteralPath $scriptPath
$bound = @{}
foreach ($k in $PSBoundParameters.Keys) { $bound[$k] = $PSBoundParameters[$k] }
if ($bound.ContainsKey('RdcmanPath') -and (Test-Path -LiteralPath $RdcmanPath)) {
    $bound['RdcmanPath'] = (Resolve-Path -LiteralPath $RdcmanPath).Path
}

# Every restart of this script goes through -EncodedCommand, so spaces, quotes,
# & or brackets in the script path, the RDCMan path or any value can never break it.
# PowerShell also ends a '...' string at the curly quotes (U+2018 to U+201B, as in "Bob's folder" typed in
# Word), so all of them are doubled, not just the plain one.
function ConvertTo-PsLiteral([string]$Value) {
    return "'" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($Value) + "'"
}

function Get-RelaunchArgs([hashtable]$Params, [switch]$NoExit, [switch]$PassExitCode) {
    $cmd = 'Set-Location -LiteralPath ' + (ConvertTo-PsLiteral $scriptDir) + '; & ' + (ConvertTo-PsLiteral $scriptPath)
    foreach ($k in $Params.Keys) {
        $v = $Params[$k]
        if ($v -is [System.Management.Automation.SwitchParameter] -or $v -is [bool]) { if ($v) { $cmd += " -$k" } }
        else { $cmd += " -$k " + (ConvertTo-PsLiteral "$v") }
    }
    if ($PassExitCode) { $cmd += '; exit $LASTEXITCODE' }
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
    $list = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass')
    if ($NoExit) { $list += '-NoExit' }
    $list += @('-EncodedCommand', $enc)
    return ,$list
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin) -and -not $NoElevate) {
    # -NoExit: the admin window stays open no matter what happens inside it.
    $relaunch = Get-RelaunchArgs $bound -NoExit
    try {
        Start-Process -FilePath $psExe -ArgumentList ($relaunch -join ' ') -Verb RunAs
        Write-Host 'Opened the Administrator window - continue there.' -ForegroundColor Green
        [void](Read-Host 'Press Enter to close this one')
        return
    }
    catch {
        Write-CaughtError 'start as Administrator' $_
        Write-Host 'Administrator rights were declined; continuing without them.' -ForegroundColor Yellow
    }
}

# Needs Windows PowerShell 5.1 in STA mode (RDCMan is a .NET Framework app).
if ($PSVersionTable.PSEdition -eq 'Core' -or
    [Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    $p2 = @{} + $bound
    $p2['NoElevate'] = $true
    $relaunch = Get-RelaunchArgs $p2
    & $psExe @relaunch
    if (-not $HostChild) { [void](Read-Host 'Press Enter to close') }
    return
}

# ------------------------------------------------------------ color helpers ---
function Test-Hex([string]$Hex) { return ($Hex -match '^#?[0-9A-Fa-f]{6}$') }

function Get-Rgb([string]$Hex) {
    if (-not (Test-Hex $Hex)) { throw "Bad color '$Hex'. Use the form #RRGGBB, for example #3B3F46." }
    $h = $Hex.TrimStart('#')
    return ,@([Convert]::ToInt32($h.Substring(0, 2), 16),
              [Convert]::ToInt32($h.Substring(2, 2), 16),
              [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function Format-RdcHex([string]$Hex) {
    $c = Get-Rgb $Hex
    return ('#{0:X2}{1:X2}{2:X2}' -f $c[0], $c[1], $c[2])
}

function Get-AutoText([string]$BackHex) {
    $c = Get-Rgb $BackHex
    $lum = 0.299 * $c[0] + 0.587 * $c[1] + 0.114 * $c[2]
    if ($lum -gt 140) { return '#111111' } else { return '#F0F0F0' }
}

function Get-Blend([string]$A, [string]$B) {
    $x = Get-Rgb $A; $y = Get-Rgb $B
    return ('#{0:X2}{1:X2}{2:X2}' -f [int](($x[0] + $y[0]) / 2), [int](($x[1] + $y[1]) / 2), [int](($x[2] + $y[2]) / 2))
}

function New-Theme([string]$Name, [string]$Back, [string]$Text, [string]$Line) {
    $b = Format-RdcHex $Back
    $t = if ($Text) { Format-RdcHex $Text } else { Get-AutoText $b }
    $l = if ($Line) { Format-RdcHex $Line } else { Get-Blend $b $t }
    return [pscustomobject]@{ Name = $Name; Back = $b; Text = $t; Line = $l }
}

# --------------------------------------------------- find RDCMan.exe ---
$savedPathFile = Join-Path $env:APPDATA 'rdcman-color-path.txt'

# ---- optional recorder for the focus-change blink (default OFF, this run only) ----
$script:traceOn = [bool]$Trace
$traceLog = Join-Path $env:TEMP 'rdcman-color-trace.txt'

# What the color code reports from inside RDCMan (hooks installed, caught errors). Emptied at each start.
$hookLog = Join-Path $env:TEMP 'rdcman-color-hook.txt'

# Every run starts with no logs, so they never pile up: the error log, the hook log, the crash note and the
# blink trace of the last run are deleted. Only the main window does this; the helper process that hosts
# RDCMan writes to them.
if (-not $HostChild) {
    $crashLog = Join-Path ([IO.Path]::GetTempPath()) 'rdcman-color-crash.txt'
    foreach ($oldLog in @($logFile, $hookLog, $traceLog, $crashLog)) {
        try { if (Test-Path -LiteralPath $oldLog) { Remove-Item -LiteralPath $oldLog -Force -ErrorAction Stop } }
        catch { Write-CaughtError 'clear old logs' $_ }
    }
}

# ---- remembered option: color the empty area around a small session (default OFF) ----
$sessionBgFile = Join-Path $env:APPDATA 'rdcman-color-sessionbg.txt'
$script:sessionBg = $false
try { if ((Get-Content -LiteralPath $sessionBgFile -ErrorAction Stop | Select-Object -First 1) -eq 'On') { $script:sessionBg = $true } } catch { if (Test-Path -LiteralPath $sessionBgFile) { Write-CaughtError 'read session background setting' $_ } }
if ($SessionBackground -and $SessionBackground -notmatch '^(On|Off)$') {
    Write-Host "Ignoring -SessionBackground '$SessionBackground' (use On or Off)." -ForegroundColor Yellow
}
if ($SessionBackground -eq 'On')  { $script:sessionBg = $true }
if ($SessionBackground -eq 'Off') { $script:sessionBg = $false }

function Save-SessionBg {
    $v = if ($script:sessionBg) { 'On' } else { 'Off' }
    try { Set-Content -LiteralPath $sessionBgFile -Value $v -Encoding UTF8 } catch { Write-CaughtError 'save session background setting' $_ }
}
function Get-SessionBgText { if ($script:sessionBg) { 'ON' } else { 'OFF' } }

# ---- remembered option: freeze focus (default ON) - menu key F ----
# The C# part reads the same file when RDCMan starts, so a change applies the next time RDCMan is started.
$freezeFile = Join-Path $env:APPDATA 'rdcman-color-freezefocus.txt'
$script:freezeFocus = $true
try { if ((Get-Content -LiteralPath $freezeFile -ErrorAction Stop | Select-Object -First 1) -eq 'Off') { $script:freezeFocus = $false } } catch { if (Test-Path -LiteralPath $freezeFile) { Write-CaughtError 'read freeze focus setting' $_ } }
function Save-FreezeFocus {
    $v = if ($script:freezeFocus) { 'On' } else { 'Off' }
    try { Set-Content -LiteralPath $freezeFile -Value $v -Encoding UTF8 } catch { Write-CaughtError 'save freeze focus setting' $_ }
}
function Get-FreezeFocusText { if ($script:freezeFocus) { 'ON' } else { 'OFF' } }

# Accepts a folder (adds RDCMan.exe) or a full .exe path; returns the exe or $null.
function Resolve-RdcmanExe([string]$PathIn) {
    if (-not $PathIn) { return $null }
    $p = $PathIn.Trim().Trim('"').TrimEnd('\')
    if (-not $p) { return $null }
    if (Test-Path -LiteralPath $p -PathType Container) { $p = Join-Path $p 'RDCMan.exe' }
    if ((Test-Path -LiteralPath $p -PathType Leaf) -and $p -like '*.exe') {
        return (Resolve-Path -LiteralPath $p).Path
    }
    return $null
}

# The RDCMan copies running in this Windows session. On a shared server other users' RDCMan runs in their own
# sessions, and the script never looks at, waits for or closes those.
function Get-RdcmanHere {
    $here = [Diagnostics.Process]::GetCurrentProcess().SessionId
    return @(Get-Process -Name RDCMan -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $here })
}

# Looks everywhere without asking: -RdcmanPath, saved choice, default, running RDCMan, common places.
function Find-Rdcman {
    $e = Resolve-RdcmanExe $RdcmanPath
    if ($e) { return $e }
    if (Test-Path -LiteralPath $savedPathFile) {
        $e = Resolve-RdcmanExe (Get-Content -LiteralPath $savedPathFile -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($e) { return $e }
    }
    $e = Resolve-RdcmanExe $DefaultRdcmanPath
    if ($e) { return $e }
    $p = Get-RdcmanHere | Where-Object { $_.Path } | Select-Object -First 1
    if ($p) { return $p.Path }
    $candidates = @(
        $scriptDir,
        "$env:USERPROFILE\Downloads",
        "$env:USERPROFILE\Desktop",
        "$env:ProgramFiles\Microsoft\Remote Desktop Connection Manager",
        "${env:ProgramFiles(x86)}\Microsoft\Remote Desktop Connection Manager"
    )
    foreach ($c in $candidates) { $e = Resolve-RdcmanExe $c; if ($e) { return $e } }
    return $null
}

# Asks for the folder or exe; blank keeps the current one (if any).
function Read-RdcmanPath([string]$Current) {
    while ($true) {
        $hint = if ($Current) { 'blank = keep current' } else { 'e.g. C:\Tools\RDCMan' }
        $in = (Read-Host "RDCMan folder or full path to RDCMan.exe ($hint)").Trim()
        if (-not $in -and $Current) { return $Current }
        $e = Resolve-RdcmanExe $in
        if ($e) {
            try { Set-Content -LiteralPath $savedPathFile -Value $e -Encoding UTF8 } catch { Write-CaughtError 'save RDCMan location (menu)' $_ }
            Write-Host "RDCMan location set: $e" -ForegroundColor Green
            return $e
        }
        Write-Host 'RDCMan.exe not found there, try again.' -ForegroundColor Yellow
    }
}

$script:exe = Find-Rdcman

# ------------------------------------------------------------------- menu ---
$themes = @(
    (New-Theme 'Grey'         '#4A4A4A' '#F0F0F0' '#8A8A8A'),
    (New-Theme 'Dark'         '#1E1E1E' '#DCDCDC' '#6E6E6E'),
    (New-Theme 'Light grey'   '#C8C8C8' '#111111' '#7F7F7F'),
    (New-Theme 'Slate'        '#3B4252' '#ECEFF4' '#6C7A96'),
    (New-Theme 'Midnight'     '#14213D' '#E5E5E5' '#5C6F9C'),
    (New-Theme 'Forest'       '#1F2A22' '#DDEBDD' '#5E7A62')
)

function Read-CustomTheme {
    while ($true) {
        $b = (Read-Host 'Background color as #RRGGBB (blank = back to menu)').Trim()
        if (-not $b) { return $null }
        if (-not (Test-Hex $b)) { Write-Host 'That is not a valid #RRGGBB color.' -ForegroundColor Yellow; continue }
        $t = (Read-Host 'Text color as #RRGGBB (blank = automatic)').Trim()
        if ($t -and -not (Test-Hex $t)) { Write-Host 'That is not a valid #RRGGBB color.' -ForegroundColor Yellow; continue }
        return (New-Theme 'Custom' $b $t $null)
    }
}

function Select-Theme {
    while ($true) {
        Write-Host ''
        Write-Host '  RDCMan window color' -ForegroundColor Cyan
        Write-Host '  -------------------'
        $loc = if ($script:exe) { $script:exe } else { 'NOT FOUND - choose P to set it' }
        $locColor = if ($script:exe) { 'Gray' } else { 'Yellow' }
        Write-Host "  RDCMan: $loc" -ForegroundColor $locColor
        $adminText = if (Test-Admin) { 'yes' } else { 'no' }
        Write-Host "  Administrator: $adminText" -ForegroundColor Gray
        Write-Host ''
        for ($i = 0; $i -lt $themes.Count; $i++) {
            Write-Host ('  {0}  {1,-11} back {2}   text {3}' -f ($i + 1), $themes[$i].Name, $themes[$i].Back, $themes[$i].Text)
        }
        Write-Host ('  {0}  Custom      (type your own hex colors)' -f ($themes.Count + 1))
        Write-Host '  P  Change RDCMan location'
        Write-Host ('  B  Background around a small session: {0}  (press B to switch)' -f (Get-SessionBgText))
        Write-Host ('  F  Freeze focus: {0}  (press F to switch)' -f (Get-FreezeFocusText))
        $trText = if ($script:traceOn) { 'ON' } else { 'OFF' }
        Write-Host ('  T  Record a blink trace (this run only): {0}  (press T to switch)' -f $trText)
        Write-Host '  Q  Quit'
        Write-Host ''
        Write-Host '  Note - Freeze focus: while the server list gains or loses focus, its repainting is paused so' -ForegroundColor DarkGray
        Write-Host '  RDCMan''s own color resets cannot flicker it; the selected row is then repainted once.' -ForegroundColor DarkGray
        Write-Host '  OFF = RDCMan repaints as it normally does. A change applies the next time RDCMan is started.' -ForegroundColor DarkGray
        Write-Host ''
        $in = (Read-Host ('Choose 1-{0}' -f ($themes.Count + 1))).Trim()
        if ($in -match '^[Qq]$') { return $null }
        if ($in -match '^[Pp]$') { $script:exe = Read-RdcmanPath $script:exe; continue }
        if ($in -match '^[Bb]$') {
            $script:sessionBg = -not $script:sessionBg
            Save-SessionBg
            Write-Host ('Background around a small session is now {0}.' -f (Get-SessionBgText)) -ForegroundColor Green
            continue
        }
        if ($in -match '^[Ff]$') {
            $script:freezeFocus = -not $script:freezeFocus
            Save-FreezeFocus
            Write-Host ('Freeze focus is now {0}. It applies the next time RDCMan is started.' -f (Get-FreezeFocusText)) -ForegroundColor Green
            continue
        }
        if ($in -match '^[Tt]$') {
            $script:traceOn = -not $script:traceOn
            $trNow = if ($script:traceOn) { 'ON' } else { 'OFF' }
            Write-Host ('Blink trace is now {0} for this run.' -f $trNow) -ForegroundColor Green
            continue
        }
        $n = 0
        if ([int]::TryParse($in, [ref]$n)) {
            if ($n -ge 1 -and $n -le $themes.Count) { return $themes[$n - 1] }
            if ($n -eq $themes.Count + 1) { $c = Read-CustomTheme; if ($c) { return $c }; continue }
        }
        Write-Host 'Not a valid choice, try again.' -ForegroundColor Yellow
    }
}

# --------------------------------------------- recolor code (runs inside RDCMan) ---
$source = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

public static class RdcPaint
{
    static Color CBack, CText, CLine, CAccent;
    static bool Dark;
    static System.Threading.Timer timer;
    static int busy;
    static bool started;
    static ToolStripRenderer renderer;
    static readonly HashSet<IntPtr> themed = new HashSet<IntPtr>();
    static readonly Dictionary<IntPtr, string> captioned = new Dictionary<IntPtr, string>();

    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);

    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
    static extern int SetWindowTheme(IntPtr h, string app, string id);

    [DllImport("user32.dll", EntryPoint = "DefWindowProcW")]
    static extern IntPtr DefWindowProc(IntPtr h, int msg, IntPtr w, IntPtr l);

    [DllImport("user32.dll")]
    static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);

    [DllImport("user32.dll")]
    static extern bool RedrawWindow(IntPtr h, IntPtr rect, IntPtr rgn, uint flags);

    [DllImport("user32.dll")]
    static extern int GetWindowLong(IntPtr h, int index);

    const int GWL_STYLE = -16;
    const int WS_SCROLLBARS = 0x00100000 | 0x00200000;   // WS_HSCROLL | WS_VSCROLL
    static readonly Dictionary<IntPtr, int> scrollState = new Dictionary<IntPtr, int>();

    // ---- background around a small session (inside the RDP control) ----
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int MapWindowPoints(IntPtr from, IntPtr to, ref RECT r, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] static extern int FillRect(IntPtr hdc, ref RECT r, IntPtr brush);
    [DllImport("user32.dll")] static extern bool InvalidateRect(IntPtr h, IntPtr rect, bool erase);
    [DllImport("gdi32.dll")] static extern int ExcludeClipRect(IntPtr hdc, int l, int t, int r, int b);
    [DllImport("gdi32.dll")] static extern int SaveDC(IntPtr hdc);
    [DllImport("gdi32.dll")] static extern bool RestoreDC(IntPtr hdc, int n);
    [DllImport("gdi32.dll")] static extern IntPtr CreateSolidBrush(int color);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr hdc);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("uxtheme.dll")] static extern int BufferedPaintStopAllAnimations(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetUpdateRect(IntPtr h, out RECT r, bool erase);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongW")] static extern int SetWindowLong(IntPtr h, int index, int value);
    [DllImport("gdi32.dll")] static extern int GetClipBox(IntPtr hdc, out RECT r);
    [DllImport("gdi32.dll")] static extern int GetPixel(IntPtr hdc, int x, int y);

    // ---- react the moment RDCMan creates or shows a window (no waiting for the timer) ----
    delegate void WinEventProc(IntPtr hook, uint ev, IntPtr hwnd, int idObject, int idChild, uint thread, uint time);
    [DllImport("user32.dll")]
    static extern IntPtr SetWinEventHook(uint evMin, uint evMax, IntPtr mod, WinEventProc proc, uint pid, uint tid, uint flags);
    [DllImport("kernel32.dll")] static extern uint GetCurrentProcessId();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr pid);
    const uint EVENT_OBJECT_CREATE = 0x8000, EVENT_OBJECT_DESTROY = 0x8001, EVENT_OBJECT_SHOW = 0x8002, WINEVENT_OUTOFCONTEXT = 0;
    static WinEventProc winEventProc;      // kept alive for the lifetime of RDCMan
    static readonly Dictionary<uint, IntPtr> winEventHooks = new Dictionary<uint, IntPtr>();   // thread id -> hook

    static readonly HashSet<Control> watched = new HashSet<Control>();
    static readonly HashSet<IntPtr> smoothTrees = new HashSet<IntPtr>();
    const int TVM_SETEXTENDEDSTYLE = 0x112C, TVS_EX_DOUBLEBUFFER = 0x0004;

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }

    const uint GW_HWNDNEXT = 2, GW_CHILD = 5;
    const int WM_ERASEBKGND = 0x0014;
    const int WM_PAINT = 0x000F;
    const int WM_NCACTIVATE = 0x0086;

    // The session picture and keyboard/mouse windows: never hooked, never sent anything.
    static readonly string[] SessionClasses = { "OPWindowClass", "IHWindowClass" };
    // Container windows of the RDP control that only paint the empty background around the session.
    static readonly string[] BackgroundClasses = { "UIMainClass", "UIContainerClass", "OPContainerClass" };

    static readonly Dictionary<IntPtr, EraseHook> bgHooks = new Dictionary<IntPtr, EraseHook>();
    static readonly HashSet<IntPtr> bgLogged = new HashSet<IntPtr>();
    static IntPtr bgBrush;
    public static string LogPath;

    // SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED
    const uint SWP_REFRESH_FRAME = 0x0001 | 0x0002 | 0x0004 | 0x0010 | 0x0020;
    // RDW_INVALIDATE | RDW_FRAME | RDW_UPDATENOW | RDW_ALLCHILDREN is not used: only this control's own frame.
    const uint RDW_FRAME_NOW = 0x0001 | 0x0400 | 0x0100;

    static void Log(string msg)
    {
        if (string.IsNullOrEmpty(LogPath)) return;
        try { System.IO.File.AppendAllText(LogPath, DateTime.Now.ToString("s") + " " + Scrub(msg) + Environment.NewLine); } catch { }   // the log itself failed: nowhere to report it
    }

    // ---- errors the script caught and stepped past ----------------------------------------------------
    // Each place is logged once per error type, at most 60 lines a run, so a repeating error cannot flood
    // the log. Only the error type and its message go in, cleaned by Scrub. Window titles and server names
    // are never logged.
    const int FailLinesMax = 60;
    static readonly HashSet<string> failSeen = new HashSet<string>();
    static int failLines;

    static void Fail(string where, Exception ex)
    {
        try
        {
            if (ex == null) return;
            int number;
            lock (failSeen)
            {
                if (failLines >= FailLinesMax || !failSeen.Add(where + "|" + ex.GetType().FullName)) return;
                number = ++failLines;
            }
            Note("caught " + where + ": " + ex.GetType().Name);
            string msg = (ex.Message ?? "").Replace("\r", " ").Replace("\n", " ");
            if (msg.Length > 200) msg = msg.Substring(0, 200) + "...";
            Log("caught error in " + where + ": " + ex.GetType().Name + ": " + msg
                + (number == FailLinesMax ? " (no more caught errors are logged this run)" : ""));
        }
        catch { }                                       // logging must never fail the code that called it
    }

    // Takes the user's profile path, user name and computer name out of anything written to a log file. The
    // temp folder goes first: it is often the short form (C:\Users\JOHNSM~1\...), which the profile path does
    // not match.
    static string[] scrubFrom;
    internal static string Scrub(string s)
    {
        if (string.IsNullOrEmpty(s)) return s;
        try
        {
            if (scrubFrom == null)
            {
                scrubFrom = new string[]
                {
                    (Environment.GetEnvironmentVariable("TEMP") ?? "").TrimEnd('\\'), "%TEMP%",
                    (Environment.GetEnvironmentVariable("TMP") ?? "").TrimEnd('\\'), "%TEMP%",
                    System.IO.Path.GetTempPath().TrimEnd('\\'), "%TEMP%",
                    Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "%USERPROFILE%",
                    Environment.UserName, "<user>",
                    Environment.MachineName, "<computer>",
                    Environment.UserDomainName, "<domain>"
                };
            }
            for (int i = 0; i < scrubFrom.Length; i += 2)
            {
                string from = scrubFrom[i];
                if (string.IsNullOrEmpty(from) || from.Length < 3) continue;     // too short to replace safely
                s = System.Text.RegularExpressions.Regex.Replace(s, System.Text.RegularExpressions.Regex.Escape(from),
                                                                 scrubFrom[i + 1], System.Text.RegularExpressions.RegexOptions.IgnoreCase);
            }
        }
        catch { }                                       // a failed clean-up leaves the text as it was (it runs while logging)
        return s;
    }

    static string ClassOf(IntPtr h) { StringBuilder sb = new StringBuilder(256); GetClassName(h, sb, sb.Capacity); return sb.ToString(); }

    static bool InList(string cls, string[] list)
    {
        foreach (string x in list) if (string.Equals(cls, x, StringComparison.OrdinalIgnoreCase)) return true;
        return false;
    }

    // Subclass that answers only WM_ERASEBKGND: fills the empty area with the theme color,
    // with every child window (the session picture) cut out. Everything else passes through.
    class EraseHook : NativeWindow
    {
        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WM_ERASEBKGND)
            {
                bool done = false;
                try { done = FillBackground(m.HWnd, m.WParam); } catch (Exception x_1) { Fail("WndProc", x_1); }
                if (done) { m.Result = (IntPtr)1; return; }
            }
            base.WndProc(ref m);
            if (m.Msg == WM_PAINT)
            {
                // The RDP window paints its grey here; paint the empty area again in our
                // color afterwards. Child windows (the session) are cut out, never covered.
                try
                {
                    IntPtr hdc = GetDC(m.HWnd);
                    if (hdc != IntPtr.Zero)
                    {
                        try { FillBackground(m.HWnd, hdc); }
                        finally { ReleaseDC(m.HWnd, hdc); }
                    }
                }
                catch (Exception x_2) { Fail("WndProc#2", x_2); }
            }
        }
    }

    // ---- sticky guard (no polling, no delay) ----------------------------------------
    // Sits on the window itself, in front of RDCMan's own window procedure. Whatever RDCMan or
    // WinForms tries (reset BackColor, TVM_SETBKCOLOR, plain erase), the background is painted in
    // the theme color and the tree color messages are rewritten to the theme colors before they
    // are processed - so there is no frame in which the window can be white.
    // To switch it off: create an empty file  %APPDATA%\rdcman-color-noguard.txt
    const int TVM_SETBKCOLOR = 0x111D, TVM_SETTEXTCOLOR = 0x111E, TVM_SETLINECOLOR = 0x1128;
    const int TVM_GETBKCOLOR = 0x111F, TVM_GETTEXTCOLOR = 0x1120, TVM_GETLINECOLOR = 0x1129, TVM_GETEXTENDEDSTYLE = 0x112D;
    const int TVS_EX_FADEINOUTEXPANDOS = 0x0040, TVS_TRACKSELECT = 0x0200;
    const int WM_SETFOCUS = 0x0007, WM_KILLFOCUS = 0x0008, WM_REFLECT_NOTIFY = 0x204E;
    static bool GuardOn = true;
    static bool animStopBroken;
    static readonly Dictionary<IntPtr, Guard> guards = new Dictionary<IntPtr, Guard>();
    static readonly HashSet<IntPtr> hardenedTrees = new HashSet<IntPtr>();
    static int fixCount, fixWindowStart;

    // ---- optional switches: %APPDATA%\rdcman-color-options.txt (words; see the top of the script) ----
    static readonly HashSet<string> opts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

    static void LoadOptions()
    {
        try
        {
            string p = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "rdcman-color-options.txt");
            string[] words = new string[0];
            if (System.IO.File.Exists(p)) words = System.IO.File.ReadAllText(p).Split(new char[] { ' ', '\t', '\r', '\n', ',', ';' }, StringSplitOptions.RemoveEmptyEntries);
            foreach (string w in words) opts.Add(w.Trim());
            // Default: the server list is handled like stock RDCMan. The dark theme fades the selected row
            // between its focused and unfocused greys, and the middle of that fade is the list background -
            // the highlight seems to vanish for a moment (the blink). Add "darktree" to get the themed list back.
            if (!opts.Contains("darktree"))
            {
                string[] preset = new string[] { "notheme", "selectcolors", "keephot", "keepfade", "freezefocus" };
                foreach (string w in preset) opts.Add(w);
            }
            // Freeze focus: the menu key F decides (remembered in rdcman-color-freezefocus.txt, default On).
            string ff = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "rdcman-color-freezefocus.txt");
            if (System.IO.File.Exists(ff))
            {
                string v = System.IO.File.ReadAllText(ff).Trim();
                if (v.Equals("Off", StringComparison.OrdinalIgnoreCase)) opts.Remove("freezefocus");
                else if (v.Equals("On", StringComparison.OrdinalIgnoreCase)) opts.Add("freezefocus");
            }
        }
        catch (Exception x_3) { Fail("LoadOptions", x_3); }
    }

    static bool Opt(string name) { return opts.Contains(name); }

    // ---- selected-row colors ---------------------------------------------------------------------
    // What the recording showed: the tree paints its selected row with SYSTEM colors - white text on the
    // bright system blue while the tree has focus, black text on near-white (#F0F0F0) the instant it loses
    // focus. Every move between the server list and a session flips the row between those two, and that
    // flip is the blink. Here exactly those two system colors are swapped for theme colors inside the
    // custom-draw notification, before the row is painted. Switch ON with the word  selectcolors  in
    // %APPDATA%\rdcman-color-options.txt.
    [DllImport("user32.dll")] static extern uint GetSysColor(int index);
    const int COLOR_HIGHLIGHT = 13, COLOR_BTNFACE = 15;
    static bool rowFixLogged;

    static void TweakRow(ref Message m)
    {
        IntPtr lp = m.LParam;
        if (lp == IntPtr.Zero) return;
        int p = IntPtr.Size;
        if (Marshal.ReadInt32(lp, p * 2) != -12) return;                 // NM_CUSTOMDRAW
        int stage = Marshal.ReadInt32(lp, (p == 8) ? 24 : 12);
        if (stage != 0x10001) return;                                    // CDDS_ITEMPREPAINT (one row)
        int clrOff = (p == 8) ? 80 : 48;                                 // NMTVCUSTOMDRAW.clrText / clrTextBk
        int bk = Marshal.ReadInt32(lp, clrOff + 4) & 0xFFFFFF;
        int hi = (int)(GetSysColor(COLOR_HIGHLIGHT) & 0xFFFFFF);
        int face = (int)(GetSysColor(COLOR_BTNFACE) & 0xFFFFFF);
        int state = Marshal.ReadInt32(lp, 6 * p + 16);                   // CDIS_* flags of this row
        int newBk;
        if ((state & 0x1) != 0)                                          // CDIS_SELECTED
        {
            // Decide by what the row IS. While focus moves, the control briefly hands over the selected
            // row with the list's own background color (an invisible highlight = the blink), so the colors
            // passed in cannot be trusted for selected rows.
            bool focused = (state & 0x10) != 0 || GetFocus() == m.HWnd;
            newBk = focused ? Ref(Mix(CBack, CText, 0.40)) : Ref(CAccent);
        }
        else if (bk == hi) newBk = Ref(Mix(CBack, CText, 0.40));         // row the control highlights as focused
        else if (bk == face) newBk = Ref(CAccent);
        else return;
        Marshal.WriteInt32(lp, clrOff, Ref(CText));
        Marshal.WriteInt32(lp, clrOff + 4, newBk);
        m.Result = (IntPtr)(m.Result.ToInt64() | 0x2);                   // CDRF_NEWFONT: use these colors
        if (!rowFixLogged) { rowFixLogged = true; Log("server tree: selected-row colors replaced by theme colors"); }
    }

    [DllImport("user32.dll", EntryPoint = "InvalidateRect")] static extern bool InvalidateRectR(IntPtr h, ref RECT r, bool erase);
    const int WM_SETREDRAW = 0x000B;

    // Text rectangle of the tree's selected row in client coordinates; false when nothing is selected or the
    // row is scrolled out of view.
    static bool SelectedRowRect(IntPtr h, out RECT r)
    {
        r = new RECT();
        IntPtr item = SendMessage(h, 0x110A, (IntPtr)9, IntPtr.Zero);          // TVM_GETNEXTITEM, TVGN_CARET
        if (item == IntPtr.Zero) return false;
        IntPtr buf = Marshal.AllocHGlobal(32);
        try
        {
            Marshal.WriteIntPtr(buf, 0, item);                                  // in: the item handle
            if (SendMessage(h, 0x1104, (IntPtr)1, buf) == IntPtr.Zero) return false;   // TVM_GETITEMRECT, text only
            r.L = Marshal.ReadInt32(buf, 0); r.T = Marshal.ReadInt32(buf, 4);
            r.R = Marshal.ReadInt32(buf, 8); r.B = Marshal.ReadInt32(buf, 12);
            return true;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }

    // Repaints just the selected row (full width) - the only thing a focus change really alters.
    static void InvalidateSelectedRow(IntPtr h)
    {
        RECT sr, cr;
        if (!SelectedRowRect(h, out sr) || !GetClientRect(h, out cr)) return;
        sr.L = 0; sr.R = cr.R; sr.T -= 1; sr.B += 1;
        InvalidateRectR(h, ref sr, false);
    }

    // Trace only: writes the managed call chain that led here, so the recording names the RDCMan / WinForms
    // method that changes the tree's colors (the first 24 times). Method names only - no data.
    static int whoCount;
    static void TraceWho(string what, string value)
    {
        if (!TraceOn || whoCount >= 24) return;
        whoCount++;
        try
        {
            System.Diagnostics.StackTrace st = new System.Diagnostics.StackTrace(2, false);
            StringBuilder sb = new StringBuilder();
            int n = 0;
            foreach (System.Diagnostics.StackFrame f in st.GetFrames())
            {
                System.Reflection.MethodBase mb = f.GetMethod();
                if (mb == null || mb.DeclaringType == null) continue;
                sb.Append("\r\n            at ").Append(mb.DeclaringType.FullName).Append('.').Append(mb.Name);
                if (++n >= 16) break;
            }
            Trace("WHO  " + what + "  " + value + sb.ToString());
        }
        catch (Exception x_4) { Fail("TraceWho", x_4); }
    }

    class Guard : NativeWindow
    {
        public IntPtr Owner;
        public bool IsTree;
        public bool IsList;             // detail-view list (the "connect servers" popup): rows + header bar
        public IntPtr HeaderWnd;        // that list's column header window
        public bool Passive;            // recorder only: changes nothing
        public string Label = "";

        protected override void WndProc(ref Message m)
        {
            int msg = m.Msg;
            bool rec = false;
            RECT upd = new RECT();
            if (TraceOn && TraceWanted(msg))
            {
                if (msg == WM_SETFOCUS || msg == WM_KILLFOCUS)
                {
                    Arm();
                    rec = true;
                    if (IsTree) DumpInventory("focus change on the server tree");
                }
                else rec = Armed();
                if (rec && msg == WM_PAINT) { try { GetUpdateRect(m.HWnd, out upd, false); } catch (Exception x_5) { Fail("WndProc#3", x_5); } }
            }

            string note = "";
            if (!Passive)
            {
                if (msg == 0x031A && (IsTree || IsList) && classicItemTrees.Contains(m.HWnd))
                {
                    // Windows itself still gets the notice, so the scrollbars pick up the dark theme even
                    // when the list was already on screen (the theme is applied after the window is built).
                    m.Result = DefWindowProc(m.HWnd, msg, m.WParam, m.LParam);
                    if (rec) TraceAfter(this, ref m, upd, "kept away from the list so its rows stay classic");
                    return;
                }
                if (IsList)
                {
                    // Lists are never filled by the guard; only their header bar is drawn here.
                    if (msg == 0x004E && HeaderWnd != IntPtr.Zero && !Opt("lightheader"))
                    {
                        bool done2 = false;
                        try { done2 = HeaderNotify(this, ref m); } catch (Exception x_6) { Fail("WndProc#4", x_6); }
                        if (done2) return;
                    }
                }
                else if (msg == WM_ERASEBKGND)
                {
                    // A tree that already holds our background color paints that color itself, double
                    // buffered. Filling the SCREEN here first clears the rows for a moment before the
                    // buffered paint lands - that is a visible blink on every focus change. So the tree
                    // is only filled while it still has some other color (e.g. right after creation).
                    bool leave = IsTree && !Opt("keeptreefill") && TreeBackIsOurs(m.HWnd);
                    bool done = false;
                    if (!leave) { try { done = FillBackground(m.HWnd, m.WParam); } catch (Exception x_7) { Fail("WndProc#5", x_7); } }
                    if (done)
                    {
                        m.Result = (IntPtr)1;
                        if (rec) TraceAfter(this, ref m, upd, "guard filled the screen");
                        return;
                    }
                    if (leave) note = "left to the tree";
                }
                else if (IsTree)
                {
                    if (msg == TVM_SETBKCOLOR || msg == TVM_SETTEXTCOLOR || msg == TVM_SETLINECOLOR)
                    {
                        int want = (msg == TVM_SETBKCOLOR) ? Ref(CBack) : (msg == TVM_SETTEXTCOLOR) ? Ref(CText) : Ref(CLine);
                        int raw = (int)(m.LParam.ToInt64() & 0xFFFFFF);
                        if (TraceOn && raw != (want & 0xFFFFFF))
                            TraceWho(MsgName(msg) + " asked for", "0x" + raw.ToString("X6") + "  (ours is 0x" + (want & 0xFFFFFF).ToString("X6") + ")");
                        int getMsg = (msg == TVM_SETBKCOLOR) ? TVM_GETBKCOLOR : (msg == TVM_SETTEXTCOLOR) ? TVM_GETTEXTCOLOR : TVM_GETLINECOLOR;
                        int cur = (int)(SendMessage(m.HWnd, getMsg, IntPtr.Zero, IntPtr.Zero).ToInt64() & 0xFFFFFF);
                        if (cur == (want & 0xFFFFFF) && !Opt("nocolorskip"))
                        {
                            // The tree already has exactly our color: whatever was asked for, there is nothing
                            // to change, so the message is not passed on and the tree is not told to repaint.
                            m.Result = (IntPtr)cur;
                            if (rec) Trace(Label + "  " + MsgName(msg) + " ignored (tree already has our color)");
                            return;
                        }
                        m.LParam = (IntPtr)want;
                    }
                    else if (msg == WM_PAINT && Opt("stopanim") && !animStopBroken)
                    {
                        // Opt-in: a theme animation that started on the previous paint ends here and the
                        // final look is drawn directly.
                        try { BufferedPaintStopAllAnimations(m.HWnd); }
                        catch (Exception x_8) { Fail("WndProc#6", x_8); animStopBroken = true; }
                    }
                }
            }
            if (IsTree && !Passive && (msg == WM_SETFOCUS || msg == WM_KILLFOCUS) && Opt("freezefocus"))
            {
                // Experiment. While the tree processes the focus change (this is where RDCMan runs
                // UpdateColors), painting is paused: repaint requests made meanwhile are dropped. Afterwards
                // painting resumes and only the selected row is repainted.
                SendMessage(m.HWnd, WM_SETREDRAW, IntPtr.Zero, IntPtr.Zero);
                try { base.WndProc(ref m); }
                finally
                {
                    SendMessage(m.HWnd, WM_SETREDRAW, (IntPtr)1, IntPtr.Zero);
                    try { InvalidateSelectedRow(m.HWnd); } catch (Exception x_9) { Fail("WndProc#7", x_9); }
                }
                if (rec) TraceAfter(this, ref m, upd, "focus handled with painting paused");
                return;
            }
            base.WndProc(ref m);
            if ((IsTree || IsList) && !Passive && msg == WM_REFLECT_NOTIFY && Opt("selectcolors")) { try { TweakRow(ref m); } catch (Exception x_10) { Fail("WndProc#8", x_10); } }
            if (rec) TraceAfter(this, ref m, upd, note);
        }

        protected override void OnHandleChange()
        {
            try { if (Handle == IntPtr.Zero && Owner != IntPtr.Zero) { guards.Remove(Owner); Owner = IntPtr.Zero; } }
            catch (Exception ex) { Fail("Guard.OnHandleChange", ex); }
        }
    }

    static string LabelOf(Control c)
    {
        return c.GetType().Name + "@" + c.Handle.ToInt64().ToString("X");
    }

    static void Protect(Control c, bool tree)
    {
        if (!GuardOn || c.IsDisposed || !c.IsHandleCreated) return;
        IntPtr h = c.Handle;
        FixClass(h);
        if (guards.ContainsKey(h)) return;
        Guard g = new Guard();
        g.Owner = h;
        g.IsTree = tree;
        g.Label = LabelOf(c);
        try { g.AssignHandle(h); } catch (Exception x_11) { Fail("Protect", x_11); return; }
        guards[h] = g;
        if (tree) Log("guard on server tree 0x" + h.ToInt64().ToString("X"));
        if (tree && TraceOn) Trace("guard installed on tree " + g.Label);
    }

    // Recorder only (trace mode): watch any other control too, so whatever the server list really is
    // shows up in the recording. Changes nothing.
    static void ProtectPassive(Control c)
    {
        if (!TraceOn || c.IsDisposed || !c.IsHandleCreated || IsRdp(c) || guards.Count > 300) return;
        IntPtr h = c.Handle;
        if (guards.ContainsKey(h)) return;
        Guard g = new Guard();
        g.Owner = h;
        g.Passive = true;
        g.Label = LabelOf(c);
        try { g.AssignHandle(h); } catch (Exception x_12) { Fail("ProtectPassive", x_12); return; }
        guards[h] = g;
    }

    // True when the tree control already uses our background color.
    static bool TreeBackIsOurs(IntPtr h)
    {
        try
        {
            IntPtr r = SendMessage(h, TVM_GETBKCOLOR, IntPtr.Zero, IntPtr.Zero);
            return (int)(r.ToInt64() & 0xFFFFFF) == (Ref(CBack) & 0xFFFFFF);
        }
        catch (Exception x_13) { Fail("TreeBackIsOurs", x_13); return false; }
    }

    // Once per tree window: take away the themed extras that animate or light up while focus and the
    // mouse move around (hover highlight, expander fade), and apply the optional double-buffer switch.
    static void HardenTree(TreeView tv)
    {
        IntPtr h = tv.Handle;
        if (hardenedTrees.Contains(h)) return;
        hardenedTrees.Add(h);
        if (!Opt("keephot"))
        {
            int st = GetWindowLong(h, GWL_STYLE);
            if ((st & TVS_TRACKSELECT) != 0)
            {
                SetWindowLong(h, GWL_STYLE, st & ~TVS_TRACKSELECT);
                Log("server tree: hover highlight (hot tracking) switched off");
            }
        }
        if (!Opt("keepfade")) SendMessage(h, TVM_SETEXTENDEDSTYLE, (IntPtr)TVS_EX_FADEINOUTEXPANDOS, IntPtr.Zero);
        if (Opt("nodouble")) SendMessage(h, TVM_SETEXTENDEDSTYLE, (IntPtr)TVS_EX_DOUBLEBUFFER, IntPtr.Zero);
    }

    // ---- recorder (off unless -Trace / the T menu key / "trace" in the options file) ------------------
    // Writes %TEMP%\rdcman-color-trace.txt. Any focus change on a watched window arms it for ~0.8 s; during
    // that time every erase / paint / custom-draw / tree message of the watched windows is written with its
    // timing, the area involved and the pixel color after painting (WHITE is flagged). No server names are
    // written.
    public static bool TraceOn;
    public static string TracePath;
    static int traceStart, traceArmedUntil, traceLines, inventoryRuns;
    static readonly object traceLock = new object();
    const int TraceMaxLines = 3000;

    static void Trace(string msg)
    {
        if (!TraceOn || string.IsNullOrEmpty(TracePath)) return;
        lock (traceLock)
        {
            if (traceLines > TraceMaxLines) return;
            traceLines++;
            string line = traceLines > TraceMaxLines
                ? "-- trace file is full; start again with trace on to record more --"
                : (Environment.TickCount - traceStart).ToString().PadLeft(8) + " ms  " + msg;
            try { System.IO.File.AppendAllText(TracePath, Scrub(line) + Environment.NewLine); } catch { }   // the trace file itself failed: nowhere to report it
        }
    }

    static bool Armed() { return TraceOn && (traceArmedUntil - Environment.TickCount) > 0; }
    static void Arm() { traceArmedUntil = Environment.TickCount + 800; }

    static bool TraceWanted(int m)
    {
        switch (m)
        {
            case 0x0007: case 0x0008: case 0x000B: case 0x000F: case 0x0014:
            case 0x007D: case 0x0085: case 0x0127: case 0x0128: case 0x031A:
            case 0x204E:
            case 0x1102: case 0x1109: case 0x110B: case 0x110D: case 0x1114:
            case 0x111D: case 0x111E: case 0x1125: case 0x1128: case 0x112C: case 0x113F:
                return true;
        }
        return false;
    }

    static string Hx(int v) { return "0x" + v.ToString("X"); }
    static string RectText(RECT r) { return r.L + "," + r.T + " - " + r.R + "," + r.B; }

    static string RefText(int c)
    {
        if (c == -1 || c == unchecked((int)0xFF000000)) return "default";
        return "#" + (c & 255).ToString("X2") + ((c >> 8) & 255).ToString("X2") + ((c >> 16) & 255).ToString("X2");
    }

    static string MsgName(int m)
    {
        switch (m)
        {
            case 0x0007: return "WM_SETFOCUS";
            case 0x0008: return "WM_KILLFOCUS";
            case 0x000B: return "WM_SETREDRAW";
            case 0x000F: return "WM_PAINT";
            case 0x0014: return "WM_ERASEBKGND";
            case 0x007D: return "WM_STYLECHANGED";
            case 0x0085: return "WM_NCPAINT";
            case 0x0127: return "WM_CHANGEUISTATE";
            case 0x0128: return "WM_UPDATEUISTATE";
            case 0x031A: return "WM_THEMECHANGED";
            case 0x204E: return "WM_NOTIFY(reflected)";
            case 0x111D: return "TVM_SETBKCOLOR";
            case 0x111E: return "TVM_SETTEXTCOLOR";
            case 0x1128: return "TVM_SETLINECOLOR";
            case 0x110B: return "TVM_SELECTITEM";
            case 0x112C: return "TVM_SETEXTENDEDSTYLE";
        }
        if (m >= 0x1100 && m < 0x1200) return "TVM_" + Hx(m);
        return Hx(m);
    }

    static string FlagsText(int state)
    {
        StringBuilder sb = new StringBuilder();
        if ((state & 0x1) != 0) sb.Append("SELECTED ");
        if ((state & 0x2) != 0) sb.Append("GRAYED ");
        if ((state & 0x4) != 0) sb.Append("DISABLED ");
        if ((state & 0x8) != 0) sb.Append("CHECKED ");
        if ((state & 0x10) != 0) sb.Append("FOCUS ");
        if ((state & 0x40) != 0) sb.Append("HOT ");
        if ((state & 0x80) != 0) sb.Append("MARKED ");
        return sb.ToString().Trim();
    }

    static string PixelText(IntPtr h, int x, int y)
    {
        IntPtr hdc = GetDC(h);
        if (hdc == IntPtr.Zero) return "?";
        try
        {
            int c = GetPixel(hdc, x, y);
            if (c == -1) return "?";
            string s = RefText(c);
            if ((c & 255) >= 0xF8 && ((c >> 8) & 255) >= 0xF8 && ((c >> 16) & 255) >= 0xF8) s += " WHITE";
            else if ((c & 255) >= 0xD8 && ((c >> 8) & 255) >= 0xD8 && ((c >> 16) & 255) >= 0xD8) s += " LIGHT";
            return s;
        }
        finally { ReleaseDC(h, hdc); }
    }

    // NM_CUSTOMDRAW (-12): draw stage, item state, what the control answered and the colors it chose.
    static string NotifyText(ref Message m)
    {
        if (m.LParam == IntPtr.Zero) return "";
        int p = IntPtr.Size;
        int code = Marshal.ReadInt32(m.LParam, p * 2);
        if (code != -12)
        {
            if (code == -2) return " NM_CLICK";
            if (code == -3) return " NM_DBLCLK";
            if (code == -7) return " NM_SETFOCUS";
            if (code == -8) return " NM_KILLFOCUS";
            if (code == -450) return " TVN_SELCHANGING";
            if (code == -451) return " TVN_SELCHANGED";
            return null;                       // everything else is noise
        }
        int stage = Marshal.ReadInt32(m.LParam, p * 3);
        int state = Marshal.ReadInt32(m.LParam, 6 * p + 16);
        if ((stage & 0x10000) != 0 && (state & (0x1 | 0x10 | 0x40)) == 0) return null;   // other rows: skip
        string s = " NM_CUSTOMDRAW stage " + Hx(stage) + " state [" + FlagsText(state) + "] answer " + Hx(unchecked((int)m.Result.ToInt64()));
        if ((stage & 0x10000) != 0)
        {
            int sz = (p == 8) ? 80 : 48;
            s += " text " + RefText(Marshal.ReadInt32(m.LParam, sz)) + " textbk " + RefText(Marshal.ReadInt32(m.LParam, sz + 4));
        }
        return s;
    }

    static void TraceAfter(Guard g, ref Message m, RECT upd, string note)
    {
        try
        {
            int msg = m.Msg;
            string s = g.Label + "  " + MsgName(msg);
            if (msg == WM_PAINT)
            {
                s += "  area " + RectText(upd);
                if (upd.R > upd.L && upd.B > upd.T)
                {
                    int cy = (upd.T + upd.B) / 2;
                    s += "  left " + PixelText(m.HWnd, upd.L + 2, cy) + "  middle " + PixelText(m.HWnd, (upd.L + upd.R) / 2, cy);
                }
                if (g.IsTree)
                {
                    // What the selected row really looks like on screen right after this paint: inside its
                    // highlight (left / right padding) and just outside it (the list background).
                    RECT sr;
                    if (SelectedRowRect(m.HWnd, out sr))
                    {
                        int sy = (sr.T + sr.B) / 2;
                        s += "  || SELECTED ROW " + RectText(sr) + ": inside-left " + PixelText(m.HWnd, sr.L + 2, sy)
                           + "  inside-right " + PixelText(m.HWnd, sr.R - 3, sy) + "  outside-right " + PixelText(m.HWnd, sr.R + 12, sy);
                    }
                }
            }
            else if (msg == WM_ERASEBKGND)
            {
                RECT cb;
                if (m.WParam != IntPtr.Zero && GetClipBox(m.WParam, out cb) > 0) s += "  area " + RectText(cb);
            }
            else if (msg == WM_REFLECT_NOTIFY)
            {
                string nt = NotifyText(ref m);
                if (nt == null) return;
                s += nt;
            }
            else if (msg >= 0x1100 && msg < 0x1200) s += "  w=" + m.WParam.ToInt64().ToString("X") + " l=" + m.LParam.ToInt64().ToString("X");
            if (note.Length > 0) s += "   [" + note + "]";
            Trace(s);
        }
        catch (Exception x_14) { Fail("TraceAfter", x_14); }
    }

    static void DumpInventory(string why)
    {
        if (!TraceOn || inventoryRuns >= 3) return;
        inventoryRuns++;
        Trace("==== control inventory (" + why + ") ====");
        List<Form> forms = new List<Form>();
        try { foreach (Form f in Application.OpenForms) forms.Add(f); } catch (Exception x_15) { Fail("DumpInventory", x_15); }
        foreach (Form f in forms)
        {
            try { if (!f.IsDisposed && f.IsHandleCreated) InventoryOf(f, 0); } catch (Exception x_16) { Fail("DumpInventory#2", x_16); }
        }
        Trace("==== end of inventory ====");
    }

    static void InventoryOf(Control c, int depth)
    {
        StringBuilder sb = new StringBuilder();
        sb.Append(new string(' ', depth * 2));
        Type t = c.GetType();
        sb.Append(t.FullName);
        Type b = t.BaseType;
        int n = 0;
        while (b != null && b != typeof(Control) && n++ < 8) { sb.Append(" : ").Append(b.Name); b = b.BaseType; }
        try { if (!string.IsNullOrEmpty(c.Name)) sb.Append("  name=").Append(c.Name); } catch (Exception x_17) { Fail("InventoryOf", x_17); }
        try { sb.Append("  ").Append(c.Bounds.Width).Append('x').Append(c.Bounds.Height).Append(" visible=").Append(c.Visible).Append(" dock=").Append(c.Dock); } catch (Exception x_18) { Fail("InventoryOf#2", x_18); }
        if (IsRdp(c)) { sb.Append("  (RDP session - not entered)"); Trace(sb.ToString()); return; }
        IntPtr h = IntPtr.Zero;
        if (c.IsHandleCreated)
        {
            h = c.Handle;
            sb.Append("  class=").Append(ClassOf(h));
            try { sb.Append("  style=").Append(Hx(GetWindowLong(h, GWL_STYLE))).Append(" exstyle=").Append(Hx(GetWindowLong(h, -20))); } catch (Exception x_19) { Fail("InventoryOf#3", x_19); }
        }
        try
        {
            System.Reflection.PropertyInfo db = typeof(Control).GetProperty("DoubleBuffered", System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic);
            if (db != null) sb.Append("  DoubleBuffered=").Append(db.GetValue(c, null));
        }
        catch (Exception x_20) { Fail("InventoryOf#4", x_20); }
        TreeView tv = c as TreeView;
        if (tv != null)
        {
            try
            {
                sb.Append("  [TreeView DrawMode=").Append(tv.DrawMode).Append(" HideSelection=").Append(tv.HideSelection)
                  .Append(" HotTracking=").Append(tv.HotTracking).Append(" FullRowSelect=").Append(tv.FullRowSelect)
                  .Append(" ShowLines=").Append(tv.ShowLines).Append(" Focused=").Append(tv.Focused).Append("]");
            }
            catch (Exception x_21) { Fail("InventoryOf#5", x_21); }
            if (tv.IsHandleCreated)
            {
                try
                {
                    sb.Append("  treeExStyle=").Append(Hx((int)SendMessage(h, TVM_GETEXTENDEDSTYLE, IntPtr.Zero, IntPtr.Zero).ToInt64()))
                      .Append(" treeBack=").Append(RefText((int)SendMessage(h, TVM_GETBKCOLOR, IntPtr.Zero, IntPtr.Zero).ToInt64()))
                      .Append(" treeText=").Append(RefText((int)SendMessage(h, TVM_GETTEXTCOLOR, IntPtr.Zero, IntPtr.Zero).ToInt64()));
                }
                catch (Exception x_22) { Fail("InventoryOf#6", x_22); }
            }
            try
            {
                TreeNode sn = tv.SelectedNode;
                if (sn != null) sb.Append("  selectedNode back=").Append(sn.BackColor).Append(" fore=").Append(sn.ForeColor);
            }
            catch (Exception x_23) { Fail("InventoryOf#7", x_23); }
        }
        ListView lv = c as ListView;
        if (lv != null)
        {
            try { sb.Append("  [ListView View=").Append(lv.View).Append(" OwnerDraw=").Append(lv.OwnerDraw).Append(" FullRowSelect=").Append(lv.FullRowSelect).Append(" HideSelection=").Append(lv.HideSelection).Append("]"); } catch (Exception x_24) { Fail("InventoryOf#8", x_24); }
        }
        ListBox lb = c as ListBox;
        if (lb != null)
        {
            try { sb.Append("  [ListBox DrawMode=").Append(lb.DrawMode).Append("]"); } catch (Exception x_25) { Fail("InventoryOf#9", x_25); }
        }
        Trace(sb.ToString());
        Control[] kids = new Control[c.Controls.Count];
        c.Controls.CopyTo(kids, 0);
        foreach (Control k in kids) InventoryOf(k, depth + 1);
    }

    // Safety valve: if some code keeps fighting us, stop correcting events (the sweep still runs).
    static bool CanFix()
    {
        int now = Environment.TickCount;
        if (now - fixWindowStart > 1000 || now < fixWindowStart) { fixWindowStart = now; fixCount = 0; }
        return ++fixCount < 400;
    }

    static void WatchAx(AxHost ax)
    {
        if (watched.Contains(ax)) return;
        watched.Add(ax);
        ax.HandleCreated += delegate (object sender, EventArgs e) { try { if (Opt("sessionguard")) Protect((Control)sender, false); } catch (Exception x_26) { Fail("WatchAx", x_26); } };
        ax.Disposed += delegate (object sender, EventArgs e) { try { watched.Remove((Control)sender); } catch (Exception ex) { Fail("WatchAx disposed", ex); } };
    }

    // ---- window class brush + creation hook -------------------------------------------
    // Windows paints a brand-new (or just-invalidated) window with its CLASS background brush
    // before anyone gets a say - that is the white frame. So the class brush of every WinForms
    // window class is swapped to the theme color, and a WH_CBT hook (runs synchronously inside
    // CreateWindowEx, on RDCMan's UI thread) does it for a class the moment its first window is
    // created, i.e. before that window can ever be drawn.
    // Only plain WinForms windows ("WindowsForms10.Window.*": forms, panels, drop-downs, the RDP
    // wrapper) are touched - never the RDP control's own windows or native dialogs.
    delegate IntPtr CbtProc(int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll", EntryPoint = "SetWindowsHookExW")] static extern IntPtr SetWindowsHookEx(int idHook, CbtProc fn, IntPtr hMod, uint threadId);
    [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll", EntryPoint = "SetClassLongPtrW")] static extern IntPtr SetClassLongPtr64(IntPtr h, int index, IntPtr value);
    [DllImport("user32.dll", EntryPoint = "SetClassLongW")] static extern IntPtr SetClassLong32(IntPtr h, int index, IntPtr value);

    const int WH_CBT = 5, HCBT_CREATEWND = 3, GCLP_HBRBACKGROUND = -10;
    static CbtProc cbtProc;
    static readonly Dictionary<uint, IntPtr> cbtHooks = new Dictionary<uint, IntPtr>();
    static readonly HashSet<string> fixedClasses = new HashSet<string>();

    static void EnsureBgBrush()
    {
        if (bgBrush == IntPtr.Zero) bgBrush = CreateSolidBrush(Ref(CBack));
    }

    // Installs the creation hook on the calling thread (must be RDCMan's UI thread; called again
    // from the sweep, which always runs there, in case the first call came from another thread).
    static void EnsureCbt()
    {
        if (!GuardOn) return;
        try
        {
            uint tid = GetCurrentThreadId();
            lock (cbtHooks)
            {
                if (cbtHooks.ContainsKey(tid)) return;
                if (cbtProc == null) cbtProc = OnCbt;
                IntPtr hk = SetWindowsHookEx(WH_CBT, cbtProc, IntPtr.Zero, tid);
                cbtHooks[tid] = hk;
                Log("window-creation hook " + (hk != IntPtr.Zero ? "installed" : "NOT installed") + " on thread " + tid);
            }
        }
        catch (Exception x_27) { Fail("EnsureCbt", x_27); }
    }

    static IntPtr OnCbt(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode == HCBT_CREATEWND) { try { FixClass(wParam); } catch (Exception x_28) { Fail("OnCbt", x_28); } }
        return CallNextHookEx(IntPtr.Zero, nCode, wParam, lParam);
    }

    static void FixClass(IntPtr h)
    {
        if (!GuardOn || h == IntPtr.Zero) return;
        string cls = ClassOf(h);
        if (cls.IndexOf("WindowsForms10.Window.", StringComparison.OrdinalIgnoreCase) != 0) return;
        lock (fixedClasses) { if (!fixedClasses.Add(cls)) return; }
        EnsureBgBrush();
        if (IntPtr.Size == 8) SetClassLongPtr64(h, GCLP_HBRBACKGROUND, bgBrush);
        else SetClassLong32(h, GCLP_HBRBACKGROUND, bgBrush);
        if (fixedClasses.Count <= 12) Log("class brush set: " + cls);
    }

    static bool FillBackground(IntPtr h, IntPtr hdc)
    {
        if (hdc == IntPtr.Zero) return false;
        EnsureBgBrush();
        RECT rc;
        if (!GetClientRect(h, out rc)) return false;
        int saved = SaveDC(hdc);
        for (IntPtr k = GetWindow(h, GW_CHILD); k != IntPtr.Zero; k = GetWindow(k, GW_HWNDNEXT))
        {
            if (!IsWindowVisible(k)) continue;
            RECT kr;
            GetWindowRect(k, out kr);
            MapWindowPoints(IntPtr.Zero, h, ref kr, 2);
            ExcludeClipRect(hdc, kr.L, kr.T, kr.R, kr.B);
        }
        FillRect(hdc, ref rc, bgBrush);
        RestoreDC(hdc, saved);
        return true;
    }

    static void CollectBackgroundWindows(IntPtr parent, List<IntPtr> found, StringBuilder tree, int depth)
    {
        for (IntPtr k = GetWindow(parent, GW_CHILD); k != IntPtr.Zero; k = GetWindow(k, GW_HWNDNEXT))
        {
            string cls = ClassOf(k);
            RECT r; GetWindowRect(k, out r);
            bool session = InList(cls, SessionClasses);
            bool bg = !session && InList(cls, BackgroundClasses);
            if (tree != null)
                tree.AppendFormat("  {0}{1}  {2}x{3}  visible={4}{5}{6}",
                    new string(' ', depth * 2), cls, r.R - r.L, r.B - r.T, IsWindowVisible(k),
                    session ? "  (session - never touched)" : (bg ? "  (background recolored)" : ""), Environment.NewLine);
            if (session) continue;                  // never look inside the session windows
            if (bg) found.Add(k);
            CollectBackgroundWindows(k, found, tree, depth + 1);
        }
    }

    static void HookRdpBackground(AxHost ax)
    {
        if (!ax.IsHandleCreated) return;
        IntPtr root = ax.Handle;
        StringBuilder tree = bgLogged.Contains(root) ? null : new StringBuilder();
        List<IntPtr> found = new List<IntPtr>();
        CollectBackgroundWindows(root, found, tree, 0);
        if (tree != null)
        {
            bgLogged.Add(root);
            Log("RDP control " + ax.GetType().Name + " windows:" + Environment.NewLine + tree.ToString().TrimEnd());
        }
        foreach (IntPtr h in found)
        {
            if (bgHooks.ContainsKey(h)) continue;
            EraseHook hook = new EraseHook();
            hook.AssignHandle(h);
            bgHooks[h] = hook;
            InvalidateRect(h, IntPtr.Zero, true);   // repaint only this container's empty area
        }
    }

    static void CleanBackgroundHooks()
    {
        List<IntPtr> dead = new List<IntPtr>();
        foreach (IntPtr h in bgHooks.Keys) if (!IsWindow(h)) dead.Add(h);
        foreach (IntPtr h in dead) bgHooks.Remove(h);
        if (bgLogged.Count > 500) bgLogged.Clear();
    }

    static Color Hex(string s)
    {
        s = (s ?? "").Trim().TrimStart('#');
        int v = Convert.ToInt32(s, 16);
        return Color.FromArgb(255, (v >> 16) & 255, (v >> 8) & 255, v & 255);
    }

    public static bool SessionBg;   // color the empty area around a small session

    public static void Begin(string back, string text, string line, int pollMs)
    {
        if (started) return;
        started = true;
        try { AppDomain.CurrentDomain.FirstChanceException += OnFirstChance; }
        catch (Exception ex) { Log("crash note not armed: " + ex.GetType().Name + " " + ex.Message); }
        try { GuardOn = !System.IO.File.Exists(System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "rdcman-color-noguard.txt")); } catch (Exception x_29) { Fail("Begin", x_29); }
        LoadOptions();
        if (Opt("trace")) TraceOn = true;
        if (TraceOn)
        {
            if (string.IsNullOrEmpty(TracePath)) TracePath = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "rdcman-color-trace.txt");
            traceStart = Environment.TickCount;
            traceArmedUntil = traceStart - 1;
            try
            {
                System.IO.File.WriteAllText(TracePath, "RDCMan color trace  " + DateTime.Now.ToString("s") + Environment.NewLine
                    + "runtime " + Environment.Version + "  os " + Environment.OSVersion.VersionString + "  pointer " + IntPtr.Size + " bytes" + Environment.NewLine
                    + "guard " + GuardOn + "  options [" + string.Join(" ", new List<string>(opts).ToArray()) + "]" + Environment.NewLine
                    + "colors back " + back + " text " + text + " line " + line + Environment.NewLine
                    + "How to read this: a focus change arms the recorder for 0.8 s; lines after it are what the windows did." + Environment.NewLine);
            }
            catch (Exception x_30) { Fail("Begin#2", x_30); }
        }
        CBack = Hex(back);
        CText = Hex(text);
        CLine = Hex(line);
        CAccent = Mix(CBack, CText, 0.25);
        Dark = (0.299 * CBack.R + 0.587 * CBack.G + 0.114 * CBack.B) < 140;
        EnsureCbt();
        // RDCMan 3.x calls Begin on its start-up thread, which is not the thread its windows live on. The
        // events of this first hook are handed over to the right thread (OnWinEvent); the sweep then adds a
        // hook on RDCMan's UI thread itself.
        EnsureWinEvent();
        // Backup sweep in case anything was missed.
        timer = new System.Threading.Timer(Tick, null, 300, Math.Max(250, pollMs));
    }

    static Color Mix(Color a, Color b, double t)
    {
        return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));
    }

    static int Ref(Color c) { return c.R | (c.G << 8) | (c.B << 16); }

    static Form sweepHost;          // the form the last sweep was handed to

    static void Tick(object state)
    {
        // Runs on a thread-pool thread: an error escaping from here would end RDCMan.
        if (Interlocked.CompareExchange(ref busy, 1, 0) != 0)
        {
            // A sweep handed to a form that closed before it ran never runs, so it never clears busy and the
            // sweep would stop for good. Only then is a new one started; a slow sweep is waited for.
            Form last = sweepHost;
            if (last == null || (!last.IsDisposed && last.IsHandleCreated)) return;
            Note("sweep lost with its window, starting a new one");
        }
        try
        {
            List<Form> forms = new List<Form>();
            try { foreach (Form f in Application.OpenForms) forms.Add(f); } catch (Exception x_31) { Fail("Tick", x_31); }
            Form host = null;
            foreach (Form f in forms) { if (f.IsHandleCreated && !f.IsDisposed) { host = f; break; } }
            if (host == null) { sweepHost = null; Interlocked.Exchange(ref busy, 0); return; }
            sweepHost = host;
            host.BeginInvoke(new MethodInvoker(delegate { PaintAll(forms); }));
        }
        catch (Exception x_32) { Fail("Tick#2", x_32); Interlocked.Exchange(ref busy, 0); }
    }

    static void PaintAll(List<Form> forms)
    {
        try
        {
            EnsureCbt();
            EnsureWinEvent();
            if (TraceOn && inventoryRuns == 0 && Environment.TickCount - traceStart > 4000) DumpInventory("4 s after start");
            if (themed.Count > 5000) themed.Clear();
            if (scrollState.Count > 5000) scrollState.Clear();
            if (smoothTrees.Count > 1000) smoothTrees.Clear();
            CleanBackgroundHooks();
            if (captioned.Count > 1000) captioned.Clear();
            if (pending.Count > 1000) pending.Clear();
            if (renderer == null) renderer = new Renderer();
            if (ToolStripManager.Renderer != renderer) ToolStripManager.Renderer = renderer;
            foreach (Form f in forms)
            {
                if (f.IsDisposed || !f.IsHandleCreated || f.InvokeRequired) continue;
                if (ReadyForWork(f)) Caption(f);      // a form still being built gets it from WhenCreated
                Walk(f);
            }
        }
        catch (Exception x_33) { Fail("PaintAll", x_33); }
        finally { Interlocked.Exchange(ref busy, 0); }
    }

    // Title bar + border (color on Windows 11; dark/light title on Windows 10).
    static void CaptionAttrs(IntPtr h)
    {
        try
        {
            int dark = Dark ? 1 : 0;
            if (DwmSetWindowAttribute(h, 20, ref dark, 4) != 0) DwmSetWindowAttribute(h, 19, ref dark, 4);
            int cap = Ref(CBack), txt = Ref(CText), brd = Ref(CLine);
            DwmSetWindowAttribute(h, 35, ref cap, 4);   // caption color  (Windows 11)
            DwmSetWindowAttribute(h, 36, ref txt, 4);   // title text     (Windows 11)
            DwmSetWindowAttribute(h, 34, ref brd, 4);   // border         (Windows 11)
        }
        catch (Exception x_34) { Fail("CaptionAttrs", x_34); }
    }

    // Title bar colors are normally set the moment the window is created (before it is
    // ever drawn), so there is nothing to redraw and nothing flickers. Only a window that
    // was already on screen when first seen gets one frame repaint.
    static void Caption(Form f)
    {
        if (f.IsDisposed || !f.IsHandleCreated) return;    // f.Handle would build a new window
        IntPtr h = f.Handle;
        string title = f.Text ?? "";
        string last;
        bool seen = captioned.TryGetValue(h, out last);
        if (seen && last == title) return;
        captioned[h] = title;
        CaptionAttrs(h);
        if (!seen && IsWindowVisible(h))
        {
            try { RedrawWindow(h, IntPtr.Zero, IntPtr.Zero, RDW_FRAME_NOW); } catch (Exception x_35) { Fail("Caption", x_35); }
        }
    }

    // Hooks the window events on the calling thread. The events of an out-of-context hook arrive on the
    // thread that set it up, so RDCMan's UI thread needs its own (added by the sweep, which runs there).
    static void EnsureWinEvent()
    {
        try
        {
            uint tid = GetCurrentThreadId();
            lock (winEventHooks)
            {
                if (winEventHooks.ContainsKey(tid)) return;
                if (winEventProc == null) winEventProc = OnWinEvent;
                IntPtr hk = SetWinEventHook(EVENT_OBJECT_CREATE, EVENT_OBJECT_SHOW, IntPtr.Zero,
                                            winEventProc, GetCurrentProcessId(), 0, WINEVENT_OUTOFCONTEXT);
                winEventHooks[tid] = hk;
                Log("window-event hook " + (hk != IntPtr.Zero ? "installed" : "NOT installed") + " on thread " + tid);
            }
        }
        catch (Exception ex) { Log("window-event hook failed: " + ex.GetType().Name + " " + ex.Message); }
    }

    static bool HasWinEvent(uint tid)
    {
        lock (winEventHooks) { IntPtr hk; return winEventHooks.TryGetValue(tid, out hk) && hk != IntPtr.Zero; }
    }

    // A window is only ever touched on the thread that owns it. Touched from another thread, a window
    // RDCMan has just closed (a Properties dialog, say) gets a new handle built on that thread, and if
    // RDCMan disposes the dialog at that moment it fails with "Dispose() cannot be called while doing
    // CreateHandle()". So an event that arrives on the wrong thread is left to the owner's own hook, or
    // handed over to the owner when it has none yet.
    static void OnWinEvent(IntPtr hook, uint ev, IntPtr hwnd, int idObject, int idChild, uint thread, uint time)
    {
        if (idObject != 0 || idChild != 0 || hwnd == IntPtr.Zero) return;   // whole windows only
        if (ev == EVENT_OBJECT_DESTROY) return;                             // inside the hooked range, not wanted
        try
        {
            uint owner = GetWindowThreadProcessId(hwnd, IntPtr.Zero);
            if (owner == 0) return;                                         // the window is gone
            // Title bar colors go on right here, whatever the thread: they must be set before the window is
            // first drawn or Windows keeps the light frame until it is activated again, and the owner thread
            // only gets to its events after the window is on screen. This is a plain call on the window
            // handle; it never touches the form or builds a handle.
            if (ev == EVENT_OBJECT_CREATE && Control.FromHandle(hwnd) is Form) CaptionAttrs(hwnd);
            if (owner != GetCurrentThreadId())
            {
                if (HasWinEvent(owner)) return;                             // the owner's hook gets this event too
                Control oc = Control.FromHandle(hwnd);
                if (oc == null || oc.IsDisposed || !oc.IsHandleCreated) return;
                // BeginInvoke never builds a handle: it fails if the window is gone, and is dropped if the
                // window closes before it runs.
                oc.BeginInvoke(new MethodInvoker(delegate { OnWindowEvent(ev, hwnd); }));
                return;
            }
            OnWindowEvent(ev, hwnd);
        }
        catch (Exception ex) { Note("event handover failed: " + ex.GetType().Name); Fail("OnWinEvent", ex); }
    }

    // Runs on the window's own thread.
    static void OnWindowEvent(uint ev, IntPtr hwnd)
    {
        try
        {
            if (!IsWindow(hwnd)) return;
            Control c = Control.FromHandle(hwnd);          // only RDCMan's own WinForms windows
            if (c == null || c.IsDisposed || !c.IsHandleCreated || c.Handle != hwnd) return;
            if (renderer == null) renderer = new Renderer();
            if (ToolStripManager.Renderer != renderer) ToolStripManager.Renderer = renderer;
            Form f = c as Form;
            if (ev == EVENT_OBJECT_CREATE)
            {
                if (f != null && !captioned.ContainsKey(hwnd))
                {
                    CaptionAttrs(hwnd);
                    captioned[hwnd] = "\u0000";             // seen; title not recorded yet
                }
                return;
            }
            Note("shown " + KindOf(c));
            if (f != null) WhenCreated(f, PendingCaption, "caption", delegate { Caption(f); });
            Walk(c);
        }
        catch (Exception ex) { Note("shown-handler failed: " + ex.GetType().Name); Fail("OnWindowEvent", ex); }
    }

    // New controls are colored the moment they are added, before they are drawn.
    static void Watch(Control c)
    {
        if (watched.Contains(c)) return;
        watched.Add(c);
        c.ControlAdded += delegate (object sender, ControlEventArgs e) { try { Walk(e.Control); } catch (Exception x_36) { Fail("Watch", x_36); } };
        c.HandleCreated += delegate (object sender, EventArgs e)
        {
            try { Control x = (Control)sender; Note("created " + KindOf(x)); Style(x); }
            catch (Exception ex) { Note("created-handler failed: " + ex.GetType().Name); Fail("Watch created", ex); }
        };
        // The moment something changes a color, put ours back (before the next paint, not on the next sweep).
        c.BackColorChanged += delegate (object sender, EventArgs e)
        {
            try { Control x = (Control)sender; if (!x.IsDisposed && !IsRdp(x) && x.BackColor != CBack) { if (TraceOn && x is TreeView) TraceWho("BackColor property set to", x.BackColor.Name); if (CanFix()) x.BackColor = CBack; } } catch (Exception x_37) { Fail("Watch#2", x_37); }
        };
        c.ForeColorChanged += delegate (object sender, EventArgs e)
        {
            try { Control x = (Control)sender; if (!x.IsDisposed && !IsRdp(x) && x.ForeColor != CText) { if (TraceOn && x is TreeView) TraceWho("ForeColor property set to", x.ForeColor.Name); if (CanFix()) x.ForeColor = CText; } } catch (Exception x_38) { Fail("Watch#3", x_38); }
        };
        c.Disposed += delegate (object sender, EventArgs e) { try { watched.Remove((Control)sender); } catch (Exception ex) { Fail("Watch disposed", ex); } };
    }

    // RDP session controls (the remote screen) and everything inside them are skipped.
    static bool IsRdp(Control c)
    {
        if (c is AxHost) return true;
        string n = c.GetType().FullName ?? "";
        return n.IndexOf("MsRdp", StringComparison.OrdinalIgnoreCase) >= 0
            || n.IndexOf("MsTsc", StringComparison.OrdinalIgnoreCase) >= 0;
    }

    static void Walk(Control c)
    {
        if (c.IsDisposed) return;
        if (IsRdp(c))
        {
            // Only the empty background around the session; the session itself is untouched.
            AxHost ax = c as AxHost;
            if (ax != null)
            {
                WatchAx(ax);
                try { if (Opt("sessionguard")) Protect(ax, false); } catch (Exception x_39) { Fail("Walk", x_39); }      // opt-in: wrapper window behind the session
                if (SessionBg) { try { HookRdpBackground(ax); } catch (Exception x_40) { Fail("Walk#2", x_40); } }
            }
            return;
        }
        Watch(c);
        Style(c);
        if (c.ContextMenuStrip != null) Strip(c.ContextMenuStrip);
        ToolStrip ts = c as ToolStrip;
        if (ts != null) Strip(ts);
        Control[] kids = new Control[c.Controls.Count];
        c.Controls.CopyTo(kids, 0);
        foreach (Control k in kids) Walk(k);
    }

    // Colors at once (cheap, and what stops the white flash); the window work waits until the window
    // and its form are fully created (WhenCreated), so it can never run in the middle of a window's
    // creation.
    static void Style(Control c)
    {
        try
        {
            if (c.BackColor != CBack) c.BackColor = CBack;
            if (c.ForeColor != CText) c.ForeColor = CText;
            TreeView lines = c as TreeView;
            if (lines != null && lines.LineColor != CLine) lines.LineColor = CLine;
        }
        catch (Exception ex) { Note("colors failed " + KindOf(c) + ": " + ex.GetType().Name); Fail("Style", ex); }
        if (c.IsHandleCreated) WhenCreated(c, PendingStyle, "style", delegate { StyleWindow(c); });
    }

    static void StyleWindow(Control c)
    {
        try
        {
            if (c.IsHandleCreated && !(c is ToolStrip))
            {
                if (c is TreeView) Protect(c, true);
                else if (c is ScrollableControl) Protect(c, false);   // forms, panels, split panels, tab pages ...
                else if (c is ListView && !Opt("darklist")) { ProtectList(c); UpdateHeader(c); }
                else if (TraceOn) ProtectPassive(c);                  // recorder only
            }
            TreeView tv = c as TreeView;
            if (tv != null && tv.IsHandleCreated && !smoothTrees.Contains(tv.Handle))
            {
                smoothTrees.Add(tv.Handle);
                if (!Opt("handsoff")) SendMessage(tv.Handle, TVM_SETEXTENDEDSTYLE, (IntPtr)TVS_EX_DOUBLEBUFFER, (IntPtr)TVS_EX_DOUBLEBUFFER);
            }
            if (tv != null && tv.IsHandleCreated) HardenTree(tv);
            if (c is TreeView || c is ListView || c is ListBox || c is TextBoxBase || c is ScrollableControl)
            {
                if ((c is TreeView || (c is ListView && !Opt("darklist"))) && Opt("notheme")) { if (!Opt("lightscroll")) ThemeScrollbarsOnly(c); }
                else Theme(c, Dark ? "DarkMode_Explorer" : "Explorer");
                FrameOnScrollChange(c);
            }
            else if (c is ComboBox)
                Theme(c, Dark ? "DarkMode_CFD" : "CFD");
        }
        catch (Exception ex) { Note("style failed " + KindOf(c) + ": " + ex.GetType().Name); Fail("StyleWindow", ex); }
    }

    // ---- windows that are still being built ---------------------------------------------------------
    // RDCMan can process messages while a window (a properties dialog, say) is still being created, and
    // our callbacks then run in the middle of that creation. Taking the window over, changing its theme or
    // redrawing its frame at that moment can end in WinForms' "Dispose() cannot be called while doing
    // CreateHandle()". Control.Created is true once a control is fully created, so the work waits for it.
    const int PendingStyle = 1, PendingCaption = 2;
    const int DeferTries = 60;                          // retried every 30 ms, so about 1.8 s at most
    static readonly Dictionary<Control, int> pending = new Dictionary<Control, int>();

    // Ready = the window has a handle and its form is not in the middle of being created. Only the form's
    // Created flag is used: a child whose handle was made some other way can stay "not Created" for good.
    static bool ReadyForWork(Control c)
    {
        if (c == null || c.IsDisposed || !c.IsHandleCreated) return false;
        Form f = c.FindForm();
        return f == null || (!f.IsDisposed && f.Created);
    }

    static void WhenCreated(Control c, int kind, string what, MethodInvoker work)
    {
        if (ReadyForWork(c)) { work(); return; }
        int flags;
        pending.TryGetValue(c, out flags);
        if ((flags & kind) != 0) return;                // already waiting for this window
        pending[c] = flags | kind;
        Note("wait " + what + " " + KindOf(c));
        // First try: a posted message runs before the window's first paint, so the theme is not late.
        try
        {
            c.BeginInvoke(new MethodInvoker(delegate
            {
                try { RunWhenCreated(c, kind, what, work, 0); }
                catch (Exception ex) { ClearPending(c, kind); Fail("RunWhenCreated", ex); }
            }));
        }
        catch (Exception ex)
        {
            ClearPending(c, kind);
            Note("wait failed " + what + " " + KindOf(c) + ": " + ex.GetType().Name);
            Fail("WhenCreated " + what, ex);
        }
    }

    static void RunWhenCreated(Control c, int kind, string what, MethodInvoker work, int tries)
    {
        if (c.IsDisposed) { ClearPending(c, kind); Note("dropped " + what + " (window closed)"); return; }
        if (!ReadyForWork(c))
        {
            if (tries >= DeferTries && c.IsHandleCreated)
            {
                // A form that never reports Created (its handle was made some other way) is not being
                // built any more after this long: do the work as before, so it still gets its theme.
                ClearPending(c, kind);
                Note("ran after waiting " + (DeferTries * 30) + " ms: " + what + " " + KindOf(c));
                try { work(); }
                catch (Exception ex)
                {
                    Note("failed " + what + " " + KindOf(c) + ": " + ex.GetType().Name);
                    Fail("RunWhenCreated " + what, ex);
                }
                return;
            }
            if (tries >= DeferTries)
            {
                ClearPending(c, kind);
                Note("dropped " + what + " (no handle) " + KindOf(c));
                return;
            }
            System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
            timer.Interval = 30;
            timer.Tick += delegate
            {
                try { timer.Stop(); timer.Dispose(); RunWhenCreated(c, kind, what, work, tries + 1); }
                catch (Exception ex) { ClearPending(c, kind); Fail("RunWhenCreated timer", ex); }
            };
            timer.Start();
            return;
        }
        ClearPending(c, kind);
        try { work(); Note("done " + what + " " + KindOf(c)); }
        catch (Exception ex)
        {
            Note("failed " + what + " " + KindOf(c) + ": " + ex.GetType().Name);
            Fail("RunWhenCreated " + what + "#2", ex);
        }
    }

    static void ClearPending(Control c, int kind)
    {
        int flags;
        if (!pending.TryGetValue(c, out flags)) return;
        flags &= ~kind;
        if (flags == 0) pending.Remove(c); else pending[c] = flags;
    }

    // A window's kind and handle for the crash note. Never its title: titles can hold server names.
    static string KindOf(Control c)
    {
        try { return c.GetType().Name + (c.IsHandleCreated ? "@" + c.Handle.ToInt64().ToString("X") : ""); }
        catch (Exception ex) { return "?(" + ex.GetType().Name + ")"; }
    }

    // ---- crash note -----------------------------------------------------------------------------------
    // The last 64 window steps are kept in memory. Only when WinForms reports a window closed or disposed
    // while it was being created are they written, with the call stack at that moment, to
    // %TEMP%\rdcman-color-crash.txt (replaced by the first note of each RDCMan run, at most 5 per run).
    // The exception itself is left alone: RDCMan behaves as before.
    static readonly string[] recent = new string[64];
    static int recentNext;
    static readonly object recentLock = new object();
    static int crashNotes;
    [ThreadStatic] static bool inCrashNote;

    static void Note(string what)
    {
        string line = DateTime.Now.ToString("HH:mm:ss.fff") + " " + what;
        lock (recentLock) { recent[recentNext] = line; recentNext = (recentNext + 1) % recent.Length; }
    }

    static void OnFirstChance(object sender, System.Runtime.ExceptionServices.FirstChanceExceptionEventArgs e)
    {
        if (inCrashNote) return;                        // an exception in here must not re-enter
        inCrashNote = true;
        try
        {
            InvalidOperationException ex = e.Exception as InvalidOperationException;
            if (ex == null || ex.Message == null || ex.Message.IndexOf("CreateHandle", StringComparison.Ordinal) < 0) return;
            int number = Interlocked.Increment(ref crashNotes);
            if (number > 5) return;                                              // at most 5 notes per RDCMan run
            string path = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "rdcman-color-crash.txt");
            StringBuilder sb = new StringBuilder();
            sb.AppendLine("==== " + DateTime.Now.ToString("s") + "  runtime " + Environment.Version + "  os " + Environment.OSVersion.VersionString);
            sb.AppendLine(ex.GetType().FullName + ": " + ex.Message);
            sb.AppendLine("Call stack at that moment:");
            sb.AppendLine(Environment.StackTrace);
            sb.AppendLine("Last window steps of the color script, oldest first:");
            lock (recentLock)
            {
                for (int i = 0; i < recent.Length; i++)
                {
                    string s = recent[(recentNext + i) % recent.Length];
                    if (s != null) sb.AppendLine("  " + s);
                }
            }
            // The first note of an RDCMan run replaces the file (the last run's note stays until then, so a
            // restart after a crash does not lose it); later notes of the same run are added below it.
            if (number == 1) System.IO.File.WriteAllText(path, Scrub(sb.ToString()));
            else System.IO.File.AppendAllText(path, Scrub(sb.ToString()));
            Log("crash note written to " + path);
        }
        catch (Exception ex2) { Log("crash note not written: " + ex2.GetType().Name + " " + ex2.Message); }
        finally { inCrashNote = false; }
    }

    // When a scrollbar appears or disappears (e.g. a group is expanded), repaint the frame
    // so the scrollbars and the corner square between them get the theme color right away.
    static void FrameOnScrollChange(Control c)
    {
        if (!c.IsHandleCreated) return;
        IntPtr h = c.Handle;
        int bars = GetWindowLong(h, GWL_STYLE) & WS_SCROLLBARS;
        int last;
        if (scrollState.TryGetValue(h, out last) && last == bars) return;
        scrollState[h] = bars;
        SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, SWP_REFRESH_FRAME);
        RedrawWindow(h, IntPtr.Zero, IntPtr.Zero, RDW_FRAME_NOW);
    }

    // Scrollbars and selection highlight follow the light/dark theme.
    [DllImport("user32.dll")] static extern IntPtr GetFocus();
    [DllImport("user32.dll", EntryPoint = "DrawTextW", CharSet = CharSet.Unicode)] static extern int DrawTextW(IntPtr hdc, string text, int len, ref RECT r, int format);
    [DllImport("gdi32.dll")] static extern int SetTextColor(IntPtr hdc, int color);
    [DllImport("gdi32.dll")] static extern int SetBkMode(IntPtr hdc, int mode);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);

    [StructLayout(LayoutKind.Sequential)]
    struct HDITEM
    {
        public uint mask; public int cxy; public IntPtr pszText; public IntPtr hbm; public int cchTextMax;
        public int fmt; public IntPtr lParam; public int iImage; public int iOrder; public uint type;
        public IntPtr pvFilter; public uint state;
    }

    // ---- the "connect servers" popup: its list gets classic rows, and its column header bar (a separate
    // native window that stays white on Windows 10 1909) is drawn here in the list colors -------------
    static void ProtectList(Control c)
    {
        if (!GuardOn || c.IsDisposed || !c.IsHandleCreated) return;
        IntPtr h = c.Handle;
        if (guards.ContainsKey(h)) return;
        Guard g = new Guard();
        g.Owner = h;
        g.IsList = true;
        g.Label = LabelOf(c);
        try { g.AssignHandle(h); } catch (Exception x_41) { Fail("ProtectList", x_41); return; }
        guards[h] = g;
    }

    static void UpdateHeader(Control c)
    {
        Guard g;
        if (!c.IsHandleCreated || !guards.TryGetValue(c.Handle, out g) || !g.IsList) return;
        IntPtr hdr = SendMessage(c.Handle, 0x101F, IntPtr.Zero, IntPtr.Zero);        // LVM_GETHEADER
        if (hdr == g.HeaderWnd) return;
        g.HeaderWnd = hdr;
        if (hdr == IntPtr.Zero) return;
        Log("list header 0x" + hdr.ToInt64().ToString("X") + " drawn by the script");
        if (TraceOn) Trace("list " + g.Label + ": header bar taken over (0x" + hdr.ToInt64().ToString("X") + ")");
        InvalidateRect(hdr, IntPtr.Zero, true);
    }

    static void FillWith(IntPtr hdc, RECT r, Color c)
    {
        IntPtr b = CreateSolidBrush(Ref(c));
        try { FillRect(hdc, ref r, b); }
        finally { DeleteObject(b); }
    }

    static string HeaderText(IntPtr hdr, int index)
    {
        IntPtr buf = Marshal.AllocHGlobal(512);
        IntPtr item = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(HDITEM)));
        try
        {
            HDITEM it = new HDITEM();
            it.mask = 0x0002;                      // HDI_TEXT
            it.pszText = buf;
            it.cchTextMax = 255;
            Marshal.WriteInt16(buf, 0, 0);
            Marshal.StructureToPtr(it, item, false);
            if (SendMessage(hdr, 0x120B, (IntPtr)index, item) == IntPtr.Zero) return "";     // HDM_GETITEMW
            string s = Marshal.PtrToStringUni(buf);
            return s == null ? "" : s;
        }
        finally { Marshal.FreeHGlobal(item); Marshal.FreeHGlobal(buf); }
    }

    // NM_CUSTOMDRAW of the header: paint the bar and each title in the list colors.
    static bool HeaderNotify(Guard g, ref Message m)
    {
        IntPtr lp = m.LParam;
        if (lp == IntPtr.Zero) return false;
        int p = IntPtr.Size;
        if (Marshal.ReadIntPtr(lp, 0) != g.HeaderWnd) return false;
        if (Marshal.ReadInt32(lp, p * 2) != -12) return false;
        int stage = Marshal.ReadInt32(lp, p * 3);
        IntPtr hdc = Marshal.ReadIntPtr(lp, 4 * p);
        RECT rc = new RECT();
        rc.L = Marshal.ReadInt32(lp, 5 * p); rc.T = Marshal.ReadInt32(lp, 5 * p + 4);
        rc.R = Marshal.ReadInt32(lp, 5 * p + 8); rc.B = Marshal.ReadInt32(lp, 5 * p + 12);
        Color bar = Mix(CBack, CText, 0.12);
        if (stage == 0x1)                                   // whole bar
        {
            FillWith(hdc, rc, bar);
            m.Result = (IntPtr)0x20;                        // CDRF_NOTIFYITEMDRAW
            return true;
        }
        if (stage == 0x10001)                               // one title
        {
            int index = Marshal.ReadInt32(lp, 5 * p + 16);
            FillWith(hdc, rc, bar);
            RECT divider = rc;
            divider.L = rc.R - 1;
            FillWith(hdc, divider, CLine);
            RECT tr = rc;
            tr.L += 6; tr.R -= 6;
            SetBkMode(hdc, 1);                              // TRANSPARENT
            SetTextColor(hdc, Ref(CText));
            string s = HeaderText(g.HeaderWnd, index);
            if (s.Length > 0) DrawTextW(hdc, s, -1, ref tr, 0x8824);   // left, v-centre, one line, ellipsis, no &-prefix
            m.Result = (IntPtr)0x4;                         // CDRF_SKIPDEFAULT
            return true;
        }
        return false;
    }
    static readonly HashSet<IntPtr> classicItemTrees = new HashSet<IntPtr>();

    // Dark scrollbars with classic (non-animated) rows. The list first drops its theme, so its rows are
    // drawn the classic way; then it gets the dark theme (scrollbars), and the guard keeps the resulting
    // theme-change notice away from the list so the rows stay classic.
    static void ThemeScrollbarsOnly(Control c)
    {
        if (!c.IsHandleCreated) return;
        IntPtr h = c.Handle;
        if (themed.Contains(h)) return;
        themed.Add(h);
        try
        {
            SetWindowTheme(h, "", "");
            classicItemTrees.Add(h);
            SetWindowTheme(h, Dark ? "DarkMode_Explorer" : "Explorer", null);
            SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, SWP_REFRESH_FRAME);
            RedrawWindow(h, IntPtr.Zero, IntPtr.Zero, RDW_FRAME_NOW);
            Log("server tree: dark scrollbars, classic rows");
            if (TraceOn) Trace("tree 0x" + h.ToInt64().ToString("X") + ": dark scrollbars with classic rows applied");
        }
        catch (Exception x_42) { Fail("ThemeScrollbarsOnly", x_42); }
    }

    static void Theme(Control c, string name)
    {
        if (!c.IsHandleCreated) return;
        IntPtr h = c.Handle;
        if (themed.Contains(h)) return;
        themed.Add(h);
        try
        {
            SetWindowTheme(h, name, null);
            // Repaint the frame now (scrollbars and the small corner square between them);
            // otherwise it only updates after the control is resized.
            SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, SWP_REFRESH_FRAME);
            RedrawWindow(h, IntPtr.Zero, IntPtr.Zero, RDW_FRAME_NOW);
        }
        catch (Exception x_43) { Fail("Theme", x_43); }
    }

    static void Strip(ToolStrip s)
    {
        try
        {
            if (s.Renderer != renderer) s.Renderer = renderer;
            if (s.BackColor != CBack) s.BackColor = CBack;
            if (s.ForeColor != CText) s.ForeColor = CText;
            ToolStripItem[] items = new ToolStripItem[s.Items.Count];
            s.Items.CopyTo(items, 0);
            foreach (ToolStripItem i in items) Item(i);
        }
        catch (Exception x_44) { Fail("Strip", x_44); }
    }

    static void Item(ToolStripItem i)
    {
        if (i.ForeColor != CText) i.ForeColor = CText;
        ToolStripDropDownItem d = i as ToolStripDropDownItem;
        if (d != null && d.HasDropDownItems) Strip(d.DropDown);
    }

    class Renderer : ToolStripProfessionalRenderer
    {
        public Renderer() : base(new Table()) { RoundedEdges = false; }

        // Only our colour choice is guarded. Errors in WinForms' own drawing (base) stay RDCMan's.
        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
        {
            try { e.TextColor = e.Item.Enabled ? CText : CLine; }
            catch (Exception ex) { Fail("OnRenderItemText", ex); }
            base.OnRenderItemText(e);
        }

        protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e)
        {
            try { e.ArrowColor = CText; }
            catch (Exception ex) { Fail("OnRenderArrow", ex); }
            base.OnRenderArrow(e);
        }
    }

    class Table : ProfessionalColorTable
    {
        public override Color MenuStripGradientBegin { get { return CBack; } }
        public override Color MenuStripGradientEnd { get { return CBack; } }
        public override Color ToolStripDropDownBackground { get { return CBack; } }
        public override Color ImageMarginGradientBegin { get { return CBack; } }
        public override Color ImageMarginGradientMiddle { get { return CBack; } }
        public override Color ImageMarginGradientEnd { get { return CBack; } }
        public override Color MenuItemSelected { get { return CAccent; } }
        public override Color MenuItemSelectedGradientBegin { get { return CAccent; } }
        public override Color MenuItemSelectedGradientEnd { get { return CAccent; } }
        public override Color MenuItemPressedGradientBegin { get { return CAccent; } }
        public override Color MenuItemPressedGradientMiddle { get { return CAccent; } }
        public override Color MenuItemPressedGradientEnd { get { return CAccent; } }
        public override Color MenuItemBorder { get { return CLine; } }
        public override Color MenuBorder { get { return CLine; } }
        public override Color SeparatorDark { get { return CLine; } }
        public override Color SeparatorLight { get { return CBack; } }
        public override Color ToolStripGradientBegin { get { return CBack; } }
        public override Color ToolStripGradientMiddle { get { return CBack; } }
        public override Color ToolStripGradientEnd { get { return CBack; } }
        public override Color ToolStripBorder { get { return CBack; } }
        public override Color StatusStripGradientBegin { get { return CBack; } }
        public override Color StatusStripGradientEnd { get { return CBack; } }
        public override Color ToolStripContentPanelGradientBegin { get { return CBack; } }
        public override Color ToolStripContentPanelGradientEnd { get { return CBack; } }
        public override Color ToolStripPanelGradientBegin { get { return CBack; } }
        public override Color ToolStripPanelGradientEnd { get { return CBack; } }
        public override Color OverflowButtonGradientBegin { get { return CBack; } }
        public override Color OverflowButtonGradientMiddle { get { return CBack; } }
        public override Color OverflowButtonGradientEnd { get { return CBack; } }
        public override Color ButtonSelectedHighlight { get { return CAccent; } }
        public override Color ButtonSelectedGradientBegin { get { return CAccent; } }
        public override Color ButtonSelectedGradientMiddle { get { return CAccent; } }
        public override Color ButtonSelectedGradientEnd { get { return CAccent; } }
        public override Color ButtonSelectedBorder { get { return CLine; } }
        public override Color ButtonPressedGradientBegin { get { return CAccent; } }
        public override Color ButtonPressedGradientMiddle { get { return CAccent; } }
        public override Color ButtonPressedGradientEnd { get { return CAccent; } }
        public override Color ButtonCheckedGradientBegin { get { return CAccent; } }
        public override Color ButtonCheckedGradientMiddle { get { return CAccent; } }
        public override Color ButtonCheckedGradientEnd { get { return CAccent; } }
        public override Color CheckBackground { get { return CAccent; } }
        public override Color CheckSelectedBackground { get { return CAccent; } }
        public override Color CheckPressedBackground { get { return CAccent; } }
        public override Color GripDark { get { return CLine; } }
        public override Color GripLight { get { return CBack; } }
    }
}

// RDCMan 2.x (.NET Framework): created inside RDCMan's AppDomain by this script.
public class RdcColorizer : MarshalByRefObject
{
    public override object InitializeLifetimeService() { return null; }
    public void Start(string back, string text, string line, int pollMs, bool sessionBg, bool trace, string tracePath, string logPath)
    {
        RdcPaint.LogPath = logPath;             // caught errors and hook notes from inside RDCMan go here
        RdcPaint.SessionBg = sessionBg;
        RdcPaint.TraceOn = trace;
        RdcPaint.TracePath = tracePath;
        RdcPaint.Begin(back, text, line, pollMs);
    }
}

// RDCMan 3.x (.NET 8, single exe): .NET loads this inside RDCMan at startup
// because the script sets DOTNET_STARTUP_HOOKS when it launches RDCMan.exe.
internal class StartupHook
{
    public static void Initialize()
    {
        string log = Environment.GetEnvironmentVariable("RDCMAN_COLOR_LOG");
        try
        {
            string back = Environment.GetEnvironmentVariable("RDCMAN_COLOR_BACK");
            string text = Environment.GetEnvironmentVariable("RDCMAN_COLOR_TEXT");
            string line = Environment.GetEnvironmentVariable("RDCMAN_COLOR_LINE");
            int poll;
            if (!int.TryParse(Environment.GetEnvironmentVariable("RDCMAN_COLOR_POLL"), out poll) || poll <= 0) poll = 1000;
            // Do not pass the hook on to anything RDCMan starts.
            Environment.SetEnvironmentVariable("DOTNET_STARTUP_HOOKS", null);
            if (string.IsNullOrEmpty(back)) { Log(log, "loaded, but no colors were given"); return; }
            RdcPaint.LogPath = log;
            RdcPaint.SessionBg = Environment.GetEnvironmentVariable("RDCMAN_COLOR_SESSIONBG") == "1";
            RdcPaint.TraceOn = Environment.GetEnvironmentVariable("RDCMAN_COLOR_TRACE") == "1";
            RdcPaint.TracePath = Environment.GetEnvironmentVariable("RDCMAN_COLOR_TRACELOG");
            RdcPaint.Begin(back, text, line, poll);
            Log(log, "loaded inside RDCMan");
        }
        catch (Exception e) { Log(log, "ERROR " + e); }
    }

    static void Log(string path, string msg)
    {
        if (string.IsNullOrEmpty(path)) return;
        try { System.IO.File.AppendAllText(path, DateTime.Now.ToString("s") + " " + RdcPaint.Scrub(msg) + Environment.NewLine); } catch { }   // the log itself failed: nowhere to report it
    }
}
'@

# Compiled fresh for every start under a new random name, never reused: RDCMan runs as Administrator, and a
# DLL that anything running as this user left in %TEMP% under the expected name must never be loaded into it.
# Copies from earlier starts are removed; one that a running RDCMan still has open stays (the delete fails).
function Get-ColorDll {
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($source))).Replace('-', '').Substring(0, 10)
    $script:typeName = "RdcColorizer_$hash"
    Get-ChildItem -LiteralPath $env:TEMP -Filter 'RdcColorizer_*.dll' -ErrorAction SilentlyContinue |
        Remove-Item -Force -ErrorAction SilentlyContinue
    $dll = Join-Path $env:TEMP ('{0}_{1}.dll' -f $script:typeName, [guid]::NewGuid().ToString('N').Substring(0, 12))
    Add-Type -TypeDefinition $source.Replace('RdcColorizer', $script:typeName) `
             -ReferencedAssemblies System.Windows.Forms, System.Drawing `
             -OutputAssembly $dll -OutputType Library
    return $dll
}

# ------------------------------------------------------------ pick a theme ---
if ($BackColor) { $theme = New-Theme 'Custom' $BackColor $TextColor $LineColor }
elseif ($Choice -ge 1 -and $Choice -le $themes.Count) { $theme = $themes[$Choice - 1] }
else { $theme = Select-Theme }
if (-not $theme) {
    Write-Host 'Cancelled.'
    if (-not $HostChild) { [void](Read-Host 'Press Enter to close') }
    return
}

# Not found anywhere (and not set in the menu): ask for it.
if (-not $script:exe) {
    Write-Host ''
    Write-Host 'RDCMan.exe was not found.' -ForegroundColor Yellow
    $script:exe = Read-RdcmanPath $null
}
$exe = $script:exe

# =================== which RDCMan is this? ===================================
# RDCMan 2.x is a plain .NET Framework exe (loaded inside the script).
# RDCMan 3.x is one big .NET 8 exe (started normally, color code loaded via startup hook).
function Test-ManagedExe([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $false }
    # A native exe (RDCMan 3.x) fails this check by design, so the failure is the answer, not an error.
    try { [void][Reflection.AssemblyName]::GetAssemblyName($Path); return $true } catch { return $false }
}

# =================== RDCMan 3.x: launch with the startup hook ================
function Show-TraceHint {
    if (-not $script:traceOn) { return }
    Write-Host ''
    if (Test-Path -LiteralPath $traceLog) {
        $n = @(Get-Content -LiteralPath $traceLog -ErrorAction SilentlyContinue).Count
        Write-Host "Blink trace saved: $traceLog  ($n lines)" -ForegroundColor Cyan
        Write-Host 'Attach or paste that file when reporting the blink.' -ForegroundColor Cyan
    }
    else { Write-Host 'No trace file was written (the color code may not have loaded).' -ForegroundColor Yellow }
}

# Closes the RDCMan.exe running in this Windows session the hard way (taskkill /f), for a copy that hangs or
# is stuck in the background. Unsaved changes in it are lost. Other users' RDCMan on a shared server (their own
# sessions) is never closed: as Administrator a plain /im would end theirs too. Returns $true once no RDCMan
# is left in this session.
function Stop-RdcmanForce {
    Write-Host 'Force closing RDCMan (taskkill /f) ...' -ForegroundColor Yellow
    $here = [Diagnostics.Process]::GetCurrentProcess().SessionId
    & (Join-Path ([Environment]::SystemDirectory) 'taskkill.exe') /f /im RDCMan.exe /fi "SESSION eq $here" 2>$null | Out-Null
    for ($i = 0; $i -lt 40; $i++) {
        if (-not (Get-RdcmanHere)) { Write-Host 'RDCMan closed.' -ForegroundColor Green; return $true }
        Start-Sleep -Milliseconds 250
    }
    Write-Host 'RDCMan is still running. It may run as admin while this window does not, or as another user.' -ForegroundColor Yellow
    return $false
}

# Force closes RDCMan until none is left, or the user gives up (Q). Returns $false when they quit.
function Close-RdcmanForce {
    while (-not (Stop-RdcmanForce)) {
        $ans = (Read-Host 'Press Enter to try again, or Q + Enter to quit').Trim()
        if ($ans -match '^[Qq]$') { return $false }
    }
    return $true
}

# True when Enter was pressed in this window (other keys are dropped). Never waits.
function Test-EnterPressed {
    try {
        while ([Console]::KeyAvailable) {
            if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Enter) { return $true }
        }
    }
    catch { Write-CaughtError 'read a key press' $_ }
    return $false
}

function Invoke-HookMode($Theme, [string]$Exe) {
    $dll = Get-ColorDll
    $vars = 'DOTNET_STARTUP_HOOKS', 'RDCMAN_COLOR_BACK', 'RDCMAN_COLOR_TEXT', 'RDCMAN_COLOR_LINE', 'RDCMAN_COLOR_POLL', 'RDCMAN_COLOR_LOG', 'RDCMAN_COLOR_SESSIONBG', 'RDCMAN_COLOR_TRACE', 'RDCMAN_COLOR_TRACELOG'

    while ($true) {
        Remove-Item -LiteralPath $hookLog -Force -ErrorAction SilentlyContinue
        Write-Host ''
        Write-Host ('Using "{0}": back {1}, text {2}, lines {3}' -f $Theme.Name, $Theme.Back, $Theme.Text, $Theme.Line) -ForegroundColor Green
        Write-Host ('Background around a small session: {0}' -f (Get-SessionBgText))
        Write-Host ('Freeze focus: {0}' -f (Get-FreezeFocusText))
        Write-Host "Starting $Exe (RDCMan 3.x)"

        $env:DOTNET_STARTUP_HOOKS = $dll
        $env:RDCMAN_COLOR_BACK = $Theme.Back
        $env:RDCMAN_COLOR_TEXT = $Theme.Text
        $env:RDCMAN_COLOR_LINE = $Theme.Line
        $env:RDCMAN_COLOR_POLL = "$PollMs"
        $env:RDCMAN_COLOR_SESSIONBG = if ($script:sessionBg) { '1' } else { '0' }
        $env:RDCMAN_COLOR_LOG  = $hookLog
        $env:RDCMAN_COLOR_TRACE = if ($script:traceOn) { '1' } else { '0' }
        $env:RDCMAN_COLOR_TRACELOG = $traceLog
        if ($script:traceOn) { Write-Host "Blink trace is ON - recording to $traceLog" -ForegroundColor Cyan }
        try { $proc = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path -LiteralPath $Exe) -PassThru }
        finally { foreach ($v in $vars) { Remove-Item -Path "Env:$v" -ErrorAction SilentlyContinue } }

        # Wait up to 30 s for the color code to report in from inside RDCMan.
        $loaded = $false
        for ($i = 0; $i -lt 60; $i++) {
            Start-Sleep -Milliseconds 500
            $txt = if (Test-Path -LiteralPath $hookLog) { Get-Content -LiteralPath $hookLog -Raw } else { '' }
            if ($txt -match 'loaded inside RDCMan') { $loaded = $true; break }
            if ($txt -match 'ERROR') { break }
            if ($proc.HasExited) { break }
        }

        if (-not $loaded) {
            Write-Host ''
            Write-Host 'The color code did not load inside RDCMan.' -ForegroundColor Yellow
            if (Test-Path -LiteralPath $hookLog) { Get-Content -LiteralPath $hookLog | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow } }
            if ($proc.HasExited) {
                Write-Host "RDCMan exited right away (exit code $($proc.ExitCode))." -ForegroundColor Yellow
                $again = (Read-Host 'Press R + Enter to try again, or just Enter to close').Trim()
                if ($again -match '^[Rr]$') { continue }
                return
            }
            Write-Host 'RDCMan is running normally; switching to outside mode (tree + title bar).' -ForegroundColor Yellow
            Invoke-OutsideMode $Theme
            return
        }

        Write-Host 'Colors are applied inside RDCMan (everything except the remote screens).' -ForegroundColor Green
        Write-Host 'RDCMan runs on its own now - closing this window does NOT close RDCMan.'
        Write-Host "Details (incl. the window layout of each connected session) are logged to $hookLog"
        Write-Host 'Waiting for RDCMan to close ...'
        Write-Host 'If RDCMan hangs, press Enter here: it is force closed and started again.' -ForegroundColor Cyan
        [void](Test-EnterPressed)                       # drop keys pressed before now
        $restart = $false
        while (-not $proc.WaitForExit(300)) {
            if (Test-EnterPressed) { $restart = $true; break }
        }
        if ($restart) {
            Write-Host ''
            if (-not (Close-RdcmanForce)) { return }
            Show-TraceHint
            Write-Host 'Starting RDCMan again ...' -ForegroundColor Green
            continue
        }
        $proc.WaitForExit()                             # also waits for the exit code

        Write-Host ''
        Write-Host "RDCMan closed (exit code $($proc.ExitCode))." -ForegroundColor Green
        Show-TraceHint
        $errs = @(Get-Content -LiteralPath $hookLog -ErrorAction SilentlyContinue | Where-Object { $_ -match 'ERROR' })
        if ($errs.Count) { $errs | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow } }
        $again = (Read-Host 'Press R + Enter to start RDCMan again, or just Enter to close').Trim()
        if ($again -notmatch '^[Rr]$') { return }
    }
}

# =================== outside mode (fallback): wait for RDCMan, recolor tree + title bar ===
$outsideSource = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class RdcOutside
{
    private delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] private static extern bool EnumChildWindows(IntPtr parent, EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] private static extern IntPtr GetParent(IntPtr hWnd);
    [DllImport("user32.dll")] private static extern bool InvalidateRect(IntPtr hWnd, IntPtr rect, bool erase);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, uint flags, uint timeoutMs, out IntPtr result);
    [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);

    private const uint TVM_SETBKCOLOR = 0x111D, TVM_SETTEXTCOLOR = 0x111E, TVM_GETBKCOLOR = 0x111F,
                       TVM_GETTEXTCOLOR = 0x1120, TVM_SETLINECOLOR = 0x1128;

    private static string ClassOf(IntPtr h) { StringBuilder sb = new StringBuilder(256); GetClassName(h, sb, sb.Capacity); return sb.ToString(); }

    private static List<IntPtr> AllWindows(uint pid)
    {
        List<IntPtr> all = new List<IntPtr>();
        EnumWindows(delegate (IntPtr top, IntPtr l1) {
            uint p; GetWindowThreadProcessId(top, out p);
            if (p == pid) { all.Add(top); EnumChildWindows(top, delegate (IntPtr c, IntPtr l2) { all.Add(c); return true; }, IntPtr.Zero); }
            return true;
        }, IntPtr.Zero);
        return all;
    }

    private static readonly string[] RdpHints = { "UIMainClass", "UIContainerClass", "TscShell", "IHWindowClass", "OPContainerClass", "OPWindowClass", "MsRdp", "ATL:" };
    private static bool IsRdp(string cls) { foreach (string h in RdpHints) if (cls.IndexOf(h, StringComparison.OrdinalIgnoreCase) >= 0) return true; return false; }

    private static bool InsideRdp(IntPtr h, IntPtr main)
    {
        IntPtr cur = h; int g = 0;
        while (cur != IntPtr.Zero && g++ < 64) { if (IsRdp(ClassOf(cur))) return true; if (cur == main) break; cur = GetParent(cur); }
        return false;
    }

    private static bool IsTree(IntPtr h, IntPtr main)
    {
        return h != main && ClassOf(h).IndexOf("TreeView", StringComparison.OrdinalIgnoreCase) >= 0 && !InsideRdp(h, main);
    }

    public static List<IntPtr> FindTrees(uint pid, IntPtr main)
    {
        List<IntPtr> t = new List<IntPtr>();
        foreach (IntPtr h in AllWindows(pid)) if (IsTree(h, main)) t.Add(h);
        return t;
    }

    public static string[] Dump(uint pid, IntPtr main)
    {
        List<string> lines = new List<string>();
        foreach (IntPtr h in AllWindows(pid))
        {
            int d = 0; IntPtr cur = GetParent(h); while (cur != IntPtr.Zero && d < 32) { d++; cur = GetParent(cur); }
            string cls = ClassOf(h), tag = "";
            if (h == main) tag = "   <== TITLE BAR / BORDER WILL BE RECOLORED";
            else if (IsTree(h, main)) tag = "   <== WILL BE RECOLORED";
            else if (InsideRdp(h, main)) tag = "   (RDP session - never touched)";
            lines.Add(string.Format("{0}0x{1:X}  {2}{3}", new string(' ', d * 2), h.ToInt64(), cls, tag));
        }
        return lines.ToArray();
    }

    private static bool Send(IntPtr h, uint msg, int l, out uint res)
    {
        IntPtr r; IntPtr ok = SendMessageTimeout(h, msg, IntPtr.Zero, new IntPtr(l), 2, 500, out r);
        res = (uint)(r.ToInt64() & 0xFFFFFFFFL); return ok != IntPtr.Zero;
    }

    public static int Apply(IntPtr tree, int back, int text, int line)
    {
        uint cb, ct, ig;
        if (!Send(tree, TVM_GETBKCOLOR, 0, out cb) || !Send(tree, TVM_GETTEXTCOLOR, 0, out ct)) return -1;
        if (cb == (uint)back && ct == (uint)text) return 0;
        Send(tree, TVM_SETBKCOLOR, back, out ig); Send(tree, TVM_SETTEXTCOLOR, text, out ig); Send(tree, TVM_SETLINECOLOR, line, out ig);
        InvalidateRect(tree, IntPtr.Zero, true);
        return 1;
    }

    public static void ApplyCaption(IntPtr main, int back, int text, int line, bool dark)
    {
        int d = dark ? 1 : 0;
        if (DwmSetWindowAttribute(main, 20, ref d, 4) != 0) DwmSetWindowAttribute(main, 19, ref d, 4);
        int a = back, b = text, c = line;
        DwmSetWindowAttribute(main, 35, ref a, 4); DwmSetWindowAttribute(main, 36, ref b, 4); DwmSetWindowAttribute(main, 34, ref c, 4);
    }
}
'@

function ConvertTo-ColorRef([string]$Hex) { $c = Get-Rgb $Hex; return [int]($c[0] -bor ($c[1] -shl 8) -bor ($c[2] -shl 16)) }

function Invoke-OutsideMode($Theme) {
    $h = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($outsideSource))).Replace('-', '').Substring(0, 10)
    $tn = "RdcOutside_$h"
    if (-not ($tn -as [type])) { Add-Type -TypeDefinition $outsideSource.Replace('RdcOutside', $tn) }
    $O = $tn -as [type]
    $back = ConvertTo-ColorRef $Theme.Back; $text = ConvertTo-ColorRef $Theme.Text; $line = ConvertTo-ColorRef $Theme.Line
    $rgb = Get-Rgb $Theme.Back
    $dark = ((0.299 * $rgb[0] + 0.587 * $rgb[1] + 0.114 * $rgb[2]) -lt 140)

    Write-Host ''
    Write-Host 'OUTSIDE MODE: the real RDCMan program could not be loaded into the script,' -ForegroundColor Yellow
    Write-Host 'so only the server tree and the title bar / border can be recolored.' -ForegroundColor Yellow
    Write-Host ('Using "{0}": back {1}, text {2}, lines {3}' -f $Theme.Name, $Theme.Back, $Theme.Text, $Theme.Line) -ForegroundColor Green
    Write-Host 'Waiting for RDCMan ... (Ctrl+C to stop; this window stays open)'

    $lastPid = 0; $capPid = 0; $warnedNoTree = $false; $warnedAccess = $false
    while ($true) {
        $p = Get-RdcmanHere | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
        if (-not $p) {
            if ($lastPid -ne 0) { Write-Host 'RDCMan closed. Waiting for it to start again ...'; $lastPid = 0; $capPid = 0; $warnedNoTree = $false; $warnedAccess = $false }
        }
        else {
            if ($p.Id -ne $lastPid) { Write-Host "RDCMan found (PID $($p.Id))."; $lastPid = $p.Id }
            if ($p.Id -ne $capPid) {
                try { $O::ApplyCaption([IntPtr]$p.MainWindowHandle, $back, $text, $line, $dark); Write-Host 'Recolored title bar / border.' } catch { Write-CaughtError 'outside mode title bar' $_ }
                $capPid = $p.Id
            }
            $trees = $O::FindTrees([uint32]$p.Id, [IntPtr]$p.MainWindowHandle)
            if ($trees.Count -eq 0) {
                if (-not $warnedNoTree) {
                    Write-Host 'No tree control found yet (RDCMan may still be loading). Windows RDCMan owns (first 40):'
                    $O::Dump([uint32]$p.Id, [IntPtr]$p.MainWindowHandle) | Select-Object -First 40 | ForEach-Object { Write-Host "  $_" }
                    $warnedNoTree = $true
                }
            }
            else {
                $warnedNoTree = $false
                foreach ($t in $trees) {
                    $r = $O::Apply($t, $back, $text, $line)
                    if ($r -eq 1) { Write-Host ('Recolored tree 0x{0:X}' -f $t.ToInt64()) }
                    elseif ($r -lt 0 -and -not $warnedAccess) { Write-Warning "Could not send messages to RDCMan's window."; $warnedAccess = $true }
                }
            }
        }
        Start-Sleep -Milliseconds 1500
    }
}

# =================== main window: start RDCMan in a child process and wait ===
# RDCMan runs in its own PowerShell process, so even if it crashes or exits hard
# this window is NOT closed - it shows what happened and waits for you.
if (-not $HostChild) {
    try { Set-Content -LiteralPath $savedPathFile -Value $exe -Encoding UTF8 } catch { Write-CaughtError 'save RDCMan location' $_ }

    # RDCMan must be started by this script; a copy opened normally cannot be recolored fully.
    # A copy that is open or stuck in the background is force closed on Enter, then started here.
    while (Get-RdcmanHere) {
        Write-Host ''
        Write-Host 'RDCMan is already open, or stuck in the background.' -ForegroundColor Yellow
        $ans = (Read-Host 'Press Enter to force close it and start it here (unsaved RDCMan changes are lost), or Q + Enter to quit').Trim()
        if ($ans -match '^[Qq]$') { return }
        if (-not (Close-RdcmanForce)) { return }
    }

    # RDCMan 3.x (single .NET 8 exe): launch it normally with the startup hook.
    if (-not (Test-ManagedExe $exe)) {
        Invoke-HookMode $theme $exe
        return
    }
    $hostExe = $exe

    while ($true) {
        Write-Host ''
        Write-Host ('Using "{0}": back {1}, text {2}, lines {3}' -f $theme.Name, $theme.Back, $theme.Text, $theme.Line) -ForegroundColor Green
        Write-Host ('Background around a small session: {0}' -f (Get-SessionBgText))
        Write-Host ('Freeze focus: {0}' -f (Get-FreezeFocusText))
        if ($script:traceOn) { Write-Host "Blink trace is ON - recording to $traceLog" -ForegroundColor Cyan }
        Write-Host "Starting $hostExe"
        Write-Host 'Everything except the remote screens is recolored. Keep this window open.'

        $childParams = @{
            NoElevate = $true; HostChild = $true; Trace = [bool]$script:traceOn
            BackColor = $theme.Back; TextColor = $theme.Text; LineColor = $theme.Line
            RdcmanPath = $hostExe; PollMs = $PollMs
            SessionBackground = $(if ($script:sessionBg) { 'On' } else { 'Off' })
        }
        $childArgs = Get-RelaunchArgs $childParams -PassExitCode
        & $psExe @childArgs
        $code = $LASTEXITCODE

        Write-Host ''
        if ($code -eq 0) { Write-Host 'RDCMan closed.' -ForegroundColor Green }
        else { Write-Host "RDCMan stopped with exit code $code. Details are above, in $logFile and in $hookLog" -ForegroundColor Yellow }

        Show-TraceHint
        $again = (Read-Host 'Press R + Enter to start RDCMan again, or just Enter to close').Trim()
        if ($again -notmatch '^[Rr]$') { break }
    }
    return
}

# =================== child process: host RDCMan with the recolor code ========
Remove-Item -LiteralPath $hookLog -Force -ErrorAction SilentlyContinue   # a fresh log for each start (absent at first start)
$dll = Get-ColorDll
$typeName = $script:typeName

# A downloaded RDCMan.exe is marked "from the internet"; .NET refuses to host it until unblocked.
try { Unblock-File -LiteralPath $exe -ErrorAction SilentlyContinue } catch { Write-CaughtError 'unblock RDCMan.exe' $_ }

$setup = New-Object AppDomainSetup
$setup.ApplicationBase = Split-Path -LiteralPath $exe
if (Test-Path -LiteralPath "$exe.config") { $setup.ConfigurationFile = "$exe.config" }
$domain = [AppDomain]::CreateDomain('RDCMan', [AppDomain]::CurrentDomain.Evidence, $setup)

$failed = $false
try {
    # PowerShell only sees the cross-domain object as a plain MarshalByRefObject,
    # so call Start through reflection on the real type (loaded here too).
    $colorizer = $domain.CreateInstanceFromAndUnwrap($dll, $typeName)
    $colorType = [Reflection.Assembly]::LoadFrom($dll).GetType($typeName, $true)
    $startArgs = [object[]]@([string]$theme.Back, [string]$theme.Text, [string]$theme.Line, [int]$PollMs, [bool]$script:sessionBg, [bool]$script:traceOn, [string]$traceLog, [string]$hookLog)
    [void]$colorType.GetMethod('Start').Invoke($colorizer, $startArgs)
    [void]$domain.ExecuteAssembly($exe)     # blocks until RDCMan is closed
}
catch {
    $failed = $true
    $msg = $_.Exception.ToString()
    Write-Host ''
    Write-Host 'RDCMan could not be started from the script:' -ForegroundColor Red
    Write-Host $msg -ForegroundColor Red
    try { Add-Content -LiteralPath $logFile -Value ("[{0}] {1}`r`n" -f (Get-Date), (Hide-Private $msg)) } catch { }   # the log itself failed: nowhere left to report it
}
finally {
    try { [AppDomain]::Unload($domain) } catch { Write-CaughtError 'unload RDCMan AppDomain' $_ }
}
if ($failed) { exit 1 } else { exit 0 }
__RDC_MAIN_END__#>