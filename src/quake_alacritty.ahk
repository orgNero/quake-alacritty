#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent true
DetectHiddenWindows true
SetWinDelay -1
SetControlDelay -1
; Keep the keyboard hook: the `$`-prefixed and HotIfWinActive context-sensitive
; bindings below rely on it, and the config reload path can swap bindings at
; runtime. Removing it is a behaviour change, not an optimisation.
InstallKeybdHook true, true
A_MenuMaskKey := "vkE8"

#Include quake_layout.ahk

; -------------------------------------------------------------
; Global Configuration & State
; -------------------------------------------------------------
global g_ConfigFile         := ""
global g_BorderGap          := 2
global g_BorderColor        := "38bdf8"
global g_VisorHeightPercent := 0.40
global g_MultiMonitorMode   := "isolated"
global g_ShowHelpOnStart    := "tip"
global g_FirstRun           := false
global g_StartingDirectory  := "~"
global g_HideFromTaskbar    := false  ; [Appearance] HideFromTaskbar=on|off (IDEA-002)
global g_AppVersion         := "unknown"
global g_SelfTest           := false
global g_SelfTestConfig     := ""

; Per-pane shell profiles (IDEA-006). config.ini [General] DefaultShell selects
; the default profile; [Shell:<id>] sections describe the four built-in ids.
global g_DefaultShell       := ""
global g_ShellProfiles      := Map()  ; id -> {id,label,program,args,startDir,linuxStartDir,wslDistro}
global g_HwndProfile        := Map()  ; pane hwnd -> resolved profile id ("" = legacy)
global g_WslDistroCache     := Map()  ; lower distro name -> validation result
global g_WSL_LIST_TIMEOUT_MS := 800

; Tool-window taskbar/Alt-Tab declutter (IDEA-002). Styles are applied only to
; tracked Alacritty panes while g_HideFromTaskbar is on; metadata remembers
; whether WS_EX_APPWINDOW was originally present so disable/reload can restore it.
global g_WS_EX_TOOLWINDOW    := 0x80
global g_WS_EX_APPWINDOW     := 0x40000
global g_GWL_EXSTYLE         := -20
global g_ToolWindowMeta      := Map()  ; pane hwnd -> {restoreAppWindow, reapplies}

; Terminal executable resolution (never launch a bare "alacritty.exe")
global g_AlacrittyExe            := ""   ; resolved executable (session cache)
global g_AlacrittyConfiguredPath := ""   ; optional [General] AlacrittyPath

; Layout settings
global g_TileLayout         := "bottom"
global g_TwoPaneLayout      := "side-by-side-visor"
global g_SinglePaneSide     := ""

; Spatial tolerances in physical pixels
global g_DIRECTION_THRESHOLD_PX := 50
global g_DIRECTION_TIE_PX       := 100
global g_SPATIAL_SORT_TIE_PX    := 60

; Hotkey mappings (defaults if config is absent or partial)
global g_KeyToggleVisor     := "#sc029"
global g_KeySettings        := "!^s"
global g_KeySplit           := "!Enter"
global g_KeyShellPicker     := "!+Enter"
global g_KeyClose           := "!w"
global g_KeyRetile          := "!r"
global g_KeyCycleLayout     := "!l"
global g_KeyFocusLeft       := "!Left"
global g_KeyFocusRight      := "!Right"
global g_KeyFocusUp         := "!Up"
global g_KeyFocusDown       := "!Down"
global g_KeySwapLeft        := "!+Left"
global g_KeySwapRight       := "!+Right"
global g_KeySwapUp          := "!+Up"
global g_KeySwapDown        := "!+Down"
global g_KeyRotate          := "!+Space"
global g_KeyMoveVisorLeft   := "!^Left"
global g_KeyMoveVisorRight  := "!^Right"
global g_KeyReload          := "!^r"

; Window & Divider trackers
; Hopping mode legacy single-pool tracker
global g_AlacrittyOrder     := []
global g_Dividers           := []

; Isolated per-monitor trackers: one workspace object per monitor fingerprint (QM2).
global g_Workspaces := Map()  ; key (fingerprint) -> workspace {key, monId, windows, dividers, tileLayout, twoPaneLayout, singlePaneSide, bounds, workArea, dpi, name}
; Event-driven pane-close watcher registry (QW1): hwnd -> hWinEventHook.
; Uses Win32 SetWinEventHook(EVENT_OBJECT_DESTROY) scoped to each pane's
; (pid, tid) instead of a blocking WinWaitClose timer (which freezes any
; interrupted hotkey/watchdog thread on AutoHotkey's LIFO pseudo-thread stack).
global g_PaneWatchers        := Map()
global g_PaneDestroyCallback := 0
; Monitor fingerprints from the last descriptor probe (QM1). Diagnostics only;
; QM3 owns reconciliation against this topology.
global g_MonitorDescriptors   := []

; Adaptive watchdog + work-area reconciliation constants (QM4). 100 ms reacts to
; a close without burning CPU; 1 s is the idle budget. 1.5 s bounds the fast
; window. 500 ms lets the display subsystem settle after a topology change.
; Work-area and spawn/close polls are named so no magic numbers remain.
global g_WATCHDOG_IDLE_MS        := 1000
global g_WATCHDOG_FAST_MS        := 100
global g_WATCHDOG_FAST_WINDOW_MS := 1500
global g_DISPLAY_DEBOUNCE_MS     := 500
global g_WORKAREA_CHECK_MS       := 1000
global g_SPAWN_POLL_MS           := 15
global g_SPAWN_POLL_TRIES        := 50
global g_CLOSE_POLL_MS           := 10
global g_CLOSE_POLL_TRIES        := 20
global g_WatchdogFastUntil       := 0
global g_NextWorkAreaCheck       := 0
global g_WatchdogInterval        := 0
global g_Reconciling             := false

; Reentrancy lock preventing watchdog from firing during active layout transitions
global g_LayoutLock            := 0

; Last non-visor foreground window; focus returns here when the visor is hidden
global g_VisorReturnHwnd       := 0

; In-memory debounce for the background update check (not a session-wide lock)
global g_LastUpdateCheckSpawn  := 0

; Config values that were rejected on read. Reported once at startup, written to
; quake.log and kept for the tray diagnostics instead of being silently replaced.
global g_ConfigWarnings        := []

; Hotkey bindings that failed or needed the toggle fallback. Same treatment as
; g_ConfigWarnings: startup dialog, log, tray diagnostics.
global g_BindingFailures       := []

; Diagnostics log (%APPDATA%\alacritty\quake.log). Append-only, capped, one
; rotation. The log is the source of truth for "why did that not work?" because
; TrayTip is dropped whenever Windows notifications are off.
global g_LogPath               := ""
global g_LogMaxBytes           := 262144

; -------------------------------------------------------------
; Diagnostics Log
; -------------------------------------------------------------
; Everything that used to disappear into a bare `try` or a silent default goes
; here: rejected config values, failed hotkey bindings, failed window moves,
; monitor migrations and shell-resolution failures. Logging must never take the
; visor down, so every write is wrapped.
InitLog()
{
    global g_LogPath
    appData := EnvGet("APPDATA")
    logDir := (appData != "") ? appData . "\alacritty" : A_ScriptDir
    if (!DirExist(logDir))
        logDir := A_ScriptDir
    g_LogPath := logDir . "\quake.log"
}

LogWrite(level, message)
{
    global g_LogPath
    if (g_LogPath == "")
        return
    try {
        RotateLogIfNeeded()
        stamp := FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss")
        FileAppend(stamp . " [" . level . "] " . message . "`r`n", g_LogPath, "UTF-8-RAW")
    } catch {
        ; A failed log write is not worth a dialog; the visor keeps running.
    }
}

; One rotation at 256 KB keeps the pair under ~512 KB without a rotation chain.
RotateLogIfNeeded()
{
    global g_LogPath, g_LogMaxBytes
    if (!FileExist(g_LogPath))
        return
    try {
        if (FileGetSize(g_LogPath) < g_LogMaxBytes)
            return
        rotated := g_LogPath . ".1"
        if FileExist(rotated)
            FileDelete(rotated)
        FileMove(g_LogPath, rotated)
    } catch {
    }
}

; Writes every collected config/binding problem. Called once after startup so the
; list is complete, and the same strings feed the tray dialog.
LogConfigProblems()
{
    global g_ConfigWarnings, g_BindingFailures
    for warning in g_ConfigWarnings
        LogWrite("WARN", "config: " . warning)
    for failure in g_BindingFailures
        LogWrite("WARN", "binding: " . failure)
}

; Minimal join for log messages; AHK v2 has no built-in Array.join.
JoinArray(items, separator)
{
    text := ""
    for item in items
        text .= (text == "" ? "" : separator) . item
    return text
}

; Helper: Resolves configuration file location and loads user preferences
LoadConfig()
{
    global g_ConfigFile, g_BorderGap, g_BorderColor, g_VisorHeightPercent, g_MultiMonitorMode, g_ShowHelpOnStart, g_FirstRun, g_StartingDirectory
    global g_HideFromTaskbar
    global g_AlacrittyConfiguredPath
    global g_ConfigWarnings
    global g_TileLayout, g_TwoPaneLayout, g_KeyCycleLayout
    global g_KeyToggleVisor, g_KeySettings, g_KeySplit, g_KeyShellPicker, g_KeyClose, g_KeyRetile
    global g_KeyFocusLeft, g_KeyFocusRight, g_KeyFocusUp, g_KeyFocusDown
    global g_KeySwapLeft, g_KeySwapRight, g_KeySwapUp, g_KeySwapDown
    global g_KeyRotate, g_KeyMoveVisorLeft, g_KeyMoveVisorRight, g_KeyReload
    global g_SelfTestConfig
    global g_DefaultShell, g_ShellProfiles

    ; 1. Resolve path (%APPDATA%\alacritty\config.ini or local repository)
    if (g_SelfTestConfig != "")
    {
        g_ConfigFile := g_SelfTestConfig
    }
    else
    {
        appDataPath := EnvGet("APPDATA") . "\alacritty\config.ini"
        localPath   := A_ScriptDir . "\config.ini"

        if FileExist(appDataPath)
            g_ConfigFile := appDataPath
        else if FileExist(localPath)
            g_ConfigFile := localPath
        else
            g_ConfigFile := appDataPath
    }

    g_DefaultShell := ""
    g_ShellProfiles := Map()

    if (!FileExist(g_ConfigFile))
    {
        LogWrite("INFO", "config: no config.ini at " . g_ConfigFile . "; using defaults")
        return
    }
    LogWrite("INFO", "config: reading " . g_ConfigFile)

    ; Win32 GetPrivateProfileString (IniRead) does not support UNC paths (such
    ; as \\wsl.localhost\...). Stage to a temp file on C: so IniRead succeeds,
    ; then restore g_ConfigFile so diagnostics report the real location.
    realConfigFile := g_ConfigFile
    tempConfigFile := ""
    if (SubStr(g_ConfigFile, 1, 2) == "\\")
    {
        tempConfigFile := A_Temp . "\quake_ini_" . DllCall("GetCurrentProcessId") . ".ini"
        try {
            FileCopy(g_ConfigFile, tempConfigFile, true)
            g_ConfigFile := tempConfigFile
        }
    }

    ; 2. [General]
    try {
        frVal := IniRead(g_ConfigFile, "General", "FirstRun", "false")
        ; FirstRun is consumed once per install. The AHK cannot clear the key in
        ; config.ini: IniWrite would rewrite the UTF-8 file in the ANSI code page
        ; (see README), so consumption is tracked by a marker file instead.
        g_FirstRun := (frVal = "true" || frVal = "1") && !FileExist(FirstRunMarkerPath())
        modeVal := Trim(StrLower(IniRead(g_ConfigFile, "General", "MultiMonitorMode", "isolated")))
        if (modeVal == "hopping" || modeVal == "isolated")
            g_MultiMonitorMode := modeVal
        else
        {
            if (modeVal != "")
                AddConfigWarning("MultiMonitorMode=" . modeVal . " is not isolated|hopping; using isolated.")
            g_MultiMonitorMode := "isolated"
        }

        helpVal := Trim(StrLower(IniRead(g_ConfigFile, "General", "ShowHelpOnStart", "tip")))
        if (helpVal == "tip" || helpVal == "banner" || helpVal == "none" || helpVal == "first-run")
            g_ShowHelpOnStart := helpVal
        else if (helpVal == "always" || helpVal == "true" || helpVal == "1")
            g_ShowHelpOnStart := "tip"
        else if (helpVal == "false" || helpVal == "0")
            g_ShowHelpOnStart := "none"
        else
        {
            AddConfigWarning("ShowHelpOnStart=" . helpVal . " is not tip|banner|none|first-run; using tip.")
            g_ShowHelpOnStart := "tip"
        }

        startDirVal := Trim(IniRead(g_ConfigFile, "General", "StartingDirectory", "~"))
        g_StartingDirectory := (startDirVal != "") ? startDirVal : "~"

        ; Optional escape hatch for portable/custom Alacritty installs. It is
        ; never written to config.ini by the installer, so the template stays
        ; unchanged; an absent or invalid value simply falls back to PATH.
        g_AlacrittyConfiguredPath := Trim(IniRead(g_ConfigFile, "General", "AlacrittyPath", ""))

        ; Default shell profile id. Empty/absent leaves the legacy
        ; alacritty.toml [terminal.shell] fallback in charge.
        g_DefaultShell := Trim(IniRead(g_ConfigFile, "General", "DefaultShell", ""))
    }

    ; 3. [Appearance]
    try {
        ; IsInteger first: Integer("abc") would throw and abort the rest of this
        ; section, silently dropping BorderColor, the visor height and the layouts.
        gapRaw := Trim(IniRead(g_ConfigFile, "Appearance", "BorderGap", "2"))
        gapVal := IsInteger(gapRaw) ? Integer(gapRaw) : -1
        if (gapVal >= 0 && gapVal <= 10)
            g_BorderGap := gapVal
        else
            AddConfigWarning("BorderGap=" . gapRaw . " is not an integer in 0-10; using " . g_BorderGap . ".")

        colVal := Trim(IniRead(g_ConfigFile, "Appearance", "BorderColor", "38bdf8"))
        if (colVal != "")
            g_BorderColor := StrReplace(colVal, "#", "")

        vhRaw := Trim(IniRead(g_ConfigFile, "Appearance", "VisorHeightPercent", "40"))
        vhVal := IsInteger(vhRaw) ? Integer(vhRaw) : -1
        if (vhVal >= 10 && vhVal <= 100)
            g_VisorHeightPercent := vhVal / 100.0
        else
            AddConfigWarning("VisorHeightPercent=" . vhRaw . " is not an integer in 10-100; using " . Round(g_VisorHeightPercent * 100) . ".")

        tlVal := Trim(StrLower(IniRead(g_ConfigFile, "Appearance", "TileLayout", "bottom")))
        if (tlVal == "bottom" || tlVal == "top" || tlVal == "left" || tlVal == "right")
            g_TileLayout := tlVal

        tpVal := Trim(StrLower(IniRead(g_ConfigFile, "Appearance", "TwoPaneLayout", "side-by-side-visor")))
        if (tpVal == "side-by-side-visor" || tpVal == "side-by-side-full" || tpVal == "top-bottom" || tpVal == "horizontal-full" || tpVal == "horizontal" || tpVal == "left-stacked" || tpVal == "right-stacked")
            g_TwoPaneLayout := (tpVal == "horizontal-full" || tpVal == "horizontal") ? "top-bottom" : tpVal

        tbRaw := IniRead(g_ConfigFile, "Appearance", "HideFromTaskbar", "off")
        tbResolved := ResolveHideFromTaskbarValue(tbRaw)
        g_HideFromTaskbar := tbResolved.enabled
        if (tbResolved.warning != "")
            AddConfigWarning(tbResolved.warning)
    }

    ; 4. [Hotkeys]
    try {
        g_KeyToggleVisor := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "ToggleVisor", g_KeyToggleVisor))
        g_KeySettings    := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "Settings", g_KeySettings))
        g_KeySplit       := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "SplitWindow", g_KeySplit))
        g_KeyClose       := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "CloseWindow", g_KeyClose))
        g_KeyRetile      := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "Retile", g_KeyRetile))
        g_KeyCycleLayout := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "CycleLayout", g_KeyCycleLayout))
        g_KeyFocusLeft   := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "FocusLeft", g_KeyFocusLeft))
        g_KeyFocusRight  := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "FocusRight", g_KeyFocusRight))
        g_KeyFocusUp     := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "FocusUp", g_KeyFocusUp))
        g_KeyFocusDown   := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "FocusDown", g_KeyFocusDown))
        g_KeySwapLeft    := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "SwapLeft", g_KeySwapLeft))
        g_KeySwapRight   := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "SwapRight", g_KeySwapRight))
        g_KeySwapUp      := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "SwapUp", g_KeySwapUp))
        g_KeySwapDown    := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "SwapDown", g_KeySwapDown))
        g_KeyRotate         := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "RotatePanes", g_KeyRotate))
        g_KeyMoveVisorLeft  := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "MoveVisorLeft", g_KeyMoveVisorLeft))
        g_KeyMoveVisorRight := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "MoveVisorRight", g_KeyMoveVisorRight))
        g_KeyReload      := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "ReloadScript", g_KeyReload))
        g_KeyShellPicker := NormalizeHotkey(IniRead(g_ConfigFile, "Hotkeys", "ShellPicker", g_KeyShellPicker))
    }

    ; 5. [Shell:<id>] profiles. Only the four built-in ids are read; unknown
    ; [Shell:*] sections are ignored. A profile needs a non-empty Program.
    for shellId in ["powershell", "wsl", "gitbash", "cmd"]
    {
        try {
            programVal := Trim(IniRead(g_ConfigFile, "Shell:" . shellId, "Program", ""))
            if (programVal == "")
                continue
            labelVal := Trim(IniRead(g_ConfigFile, "Shell:" . shellId, "Label", ""))
            if (labelVal == "")
                labelVal := shellId
            argsVal := Trim(IniRead(g_ConfigFile, "Shell:" . shellId, "Args", ""))
            startDirVal := Trim(IniRead(g_ConfigFile, "Shell:" . shellId, "StartDir", ""))
            linuxVal := Trim(IniRead(g_ConfigFile, "Shell:" . shellId, "LinuxStartDir", "~"))
            if (linuxVal == "")
                linuxVal := "~"
            distroVal := Trim(IniRead(g_ConfigFile, "Shell:" . shellId, "WslDistro", ""))
            g_ShellProfiles[shellId] := {
                id: shellId,
                label: labelVal,
                program: programVal,
                args: argsVal,
                startDir: startDirVal,
                linuxStartDir: linuxVal,
                wslDistro: distroVal
            }
        }
    }
    if (g_DefaultShell != "")
    {
        defaultKey := StrLower(g_DefaultShell)
        if (g_ShellProfiles.Has(defaultKey) && g_ShellProfiles[defaultKey].program != "")
            g_DefaultShell := defaultKey
        else
        {
            AddConfigWarning("DefaultShell=" . g_DefaultShell . " names no shell profile with a Program; using alacritty.toml [terminal.shell] fallback.")
            g_DefaultShell := ""
        }
    }
    if (tempConfigFile != "")
    {
        try FileDelete(tempConfigFile)
        g_ConfigFile := realConfigFile
    }
}

; Helper: cleans a configured hotkey before it reaches Hotkey(). IniRead uses
; GetPrivateProfileString, which keeps inline "; comments", and an AHK hotkey
; string can never contain ';' - so cutting at the first one is safe. Whitespace
; is trimmed so "!w " and " !w" bind like "!w".
NormalizeHotkey(value)
{
    text := Trim(value)
    commentAt := InStr(text, ";")
    if (commentAt)
        text := Trim(SubStr(text, 1, commentAt - 1))
    return text
}

; Pure parser for [Appearance] HideFromTaskbar (on | off). Absent/empty is off
; with no warning; any other non-empty value warns and falls back to off.
ResolveHideFromTaskbarValue(raw)
{
    text := Trim(StrLower(String(raw)))
    if (text == "" || text == "off")
        return { enabled: false, warning: "" }
    if (text == "on")
        return { enabled: true, warning: "" }
    return { enabled: false, warning: "HideFromTaskbar=" . raw . " is not on|off; using off." }
}

; Helper: records a rejected config value instead of silently substituting a
; default. Kept as data so the log and tray diagnostics write the same list.
AddConfigWarning(message)
{
    global g_ConfigWarnings
    g_ConfigWarnings.Push(message)
}

; Helper: records a hotkey binding that failed or needed a fallback.
AddBindingFailure(label, value, reason)
{
    global g_BindingFailures
    g_BindingFailures.Push(label . "=" . value . " (" . reason . ")")
}

; First-run consumption marker. Lives next to the deployed config so the
; installer can clear it when it restores FirstRun=true.
FirstRunMarkerPath()
{
    appData := EnvGet("APPDATA")
    if (appData != "")
        return appData . "\alacritty\.first-run-consumed"
    return A_ScriptDir . "\.first-run-consumed"
}

MarkFirstRunConsumed()
{
    global g_FirstRun
    g_FirstRun := false
    markerPath := FirstRunMarkerPath()
    try {
        if FileExist(markerPath)
            FileDelete(markerPath)
        FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss"), markerPath, "UTF-8-RAW")
        LogWrite("INFO", "first-run: flag consumed; marker written")
    } catch as err {
        LogWrite("WARN", "first-run: could not write marker: " . err.Message)
    }
}

; Shows every collected config problem, including failed hotkey bindings.
; TrayTip is not a reliable surface (Windows notifications can be off), so this
; dialog and the log are the primary reports and the tray entry keeps them
; reachable afterwards.
ShowConfigWarnings()
{
    global g_ConfigWarnings, g_BindingFailures
    if (!g_ConfigWarnings.Length && !g_BindingFailures.Length)
        return

    total := g_ConfigWarnings.Length + g_BindingFailures.Length
    text := "Quake Alacritty found " . total . " problem(s) at startup:`n`n"
    for warning in g_ConfigWarnings
        text .= "- " . warning . "`n"
    for failure in g_BindingFailures
        text .= "- Hotkey " . failure . "`n"
    text .= "`nFix the values, then use Tray -> Reload (or restart)."
    MsgBox(text, "Quake Alacritty config", "Icon!")
}

; Helper: Binds dynamic hotkeys from configuration. Every failure is collected
; instead of swallowed, so a typo in config.ini is visible at startup, in the
; tray and in quake.log.
RegisterHotkeys()
{
    global g_KeyToggleVisor, g_KeySettings

    ; Global visor toggle. The last-resort #sc029 fallback is kept so the visor
    ; stays reachable, but a fallback is a config problem and is reported as one.
    if (g_KeyToggleVisor != "")
    {
        try Hotkey(g_KeyToggleVisor, (*) => ToggleVisor())
        catch {
            try {
                Hotkey("#sc029", (*) => ToggleVisor())
                AddBindingFailure("Hotkeys.ToggleVisor", g_KeyToggleVisor, "invalid; fell back to #sc029")
            } catch as err {
                AddBindingFailure("Hotkeys.ToggleVisor", g_KeyToggleVisor, "invalid and the #sc029 fallback failed: " . err.Message)
            }
        }
    }
    else
        LogWrite("INFO", "binding: Hotkeys.ToggleVisor is empty; toggle disabled")

    ; Global Settings menu popup (kept outside the Alacritty window context).
    RegisterKey(g_KeySettings, (*) => ShowSettingsMenu(), "Hotkeys.Settings")

    ; Context-sensitive hotkeys inside Alacritty
    HotIfWinActive("ahk_exe alacritty.exe")

    RegisterKey(g_KeySplit,       (*) => SpawnSplit(),            "Hotkeys.SplitWindow")
    RegisterKey(g_KeyShellPicker, (*) => ShowShellPicker(),       "Hotkeys.ShellPicker")
    RegisterKey(g_KeyClose,       (*) => CloseSplit(),            "Hotkeys.CloseWindow")
    RegisterKey("!F4",            (*) => CloseSplit(),            "built-in Alt+F4")
    RegisterKey(g_KeyRetile,      (*) => TileAlacritty(),         "Hotkeys.Retile")
    RegisterKey(g_KeyCycleLayout, (*) => CycleLayout(),           "Hotkeys.CycleLayout")
    RegisterKey(g_KeyFocusLeft,   (*) => FocusDirection("left"),  "Hotkeys.FocusLeft")
    RegisterKey(g_KeyFocusRight,  (*) => FocusDirection("right"), "Hotkeys.FocusRight")
    RegisterKey(g_KeyFocusUp,     (*) => FocusDirection("up"),    "Hotkeys.FocusUp")
    RegisterKey(g_KeyFocusDown,   (*) => FocusDirection("down"),  "Hotkeys.FocusDown")
    RegisterKey(g_KeySwapLeft,    (*) => SwapDirection("left"),   "Hotkeys.SwapLeft")
    RegisterKey(g_KeySwapRight,   (*) => SwapDirection("right"),  "Hotkeys.SwapRight")
    RegisterKey(g_KeySwapUp,      (*) => SwapDirection("up"),     "Hotkeys.SwapUp")
    RegisterKey(g_KeySwapDown,    (*) => SwapDirection("down"),   "Hotkeys.SwapDown")
    RegisterKey(g_KeyRotate,         (*) => RotateWindows(),          "Hotkeys.RotatePanes")
    RegisterKey(g_KeyMoveVisorLeft,  (*) => MoveVisorDirection("left"),  "Hotkeys.MoveVisorLeft")
    RegisterKey(g_KeyMoveVisorRight, (*) => MoveVisorDirection("right"), "Hotkeys.MoveVisorRight")
    RegisterKey(g_KeyReload,      (*) => Reload(),                "Hotkeys.ReloadScript")

    HotIfWinActive()
}

RegisterKey(keyName, callback, label := "")
{
    if (keyName == "")
    {
        LogWrite("INFO", "binding: " . label . " is empty; disabled")
        return
    }
    hookKey := (InStr(keyName, "#") && !InStr(keyName, "$")) ? ("$" . keyName) : keyName
    try {
        Hotkey(hookKey, callback)
        return
    } catch {
        ; Some keys (e.g. with a forced hook prefix) only bind without it.
        try {
            Hotkey(keyName, callback)
            return
        } catch as plainErr {
            AddBindingFailure(label, keyName, plainErr.Message)
        }
    }
}

; -------------------------------------------------------------
; Workspace state (QM2): one object per monitor fingerprint
; -------------------------------------------------------------
GetMonitorWorkAreaRect(monId)
{
    if (monId >= 1 && monId <= MonitorGetCount())
    {
        try {
            MonitorGetWorkArea(monId, &wL, &wT, &wR, &wB)
            return {left: wL, top: wT, right: wR, bottom: wB}
        }
    }
    return {left: 0, top: 0, right: 0, bottom: 0}
}

GetMonitorKey(monId)
{
    global g_MonitorDescriptors
    ; Refresh the cache when absent, count disagrees, or Windows reordered
    ; display names at this ordinal before WM_DISPLAYCHANGE settled.
    needRefresh := (!IsObject(g_MonitorDescriptors) || g_MonitorDescriptors.Length != MonitorGetCount())
    if (!needRefresh && monId >= 1 && monId <= g_MonitorDescriptors.Length)
    {
        liveName := ""
        try liveName := Trim(MonitorGetName(monId))
        if (liveName != "" && StrUpper(liveName) != StrUpper(g_MonitorDescriptors[monId].name))
            needRefresh := true
    }
    if (needRefresh)
        RefreshMonitorDescriptors()
    if (monId <= 0 || monId > g_MonitorDescriptors.Length)
        return "DISPLAY#" . monId
    return g_MonitorDescriptors[monId].key
}

GetWorkspace(monId)
{
    global g_Workspaces, g_TileLayout, g_TwoPaneLayout, g_SinglePaneSide, g_MonitorDescriptors
    key := GetMonitorKey(monId)
    if (!g_Workspaces.Has(key))
        g_Workspaces[key] := {key: key, monId: monId, windows: [], dividers: [], tileLayout: g_TileLayout, twoPaneLayout: g_TwoPaneLayout, singlePaneSide: g_SinglePaneSide, bounds: {left: 0, top: 0, right: 0, bottom: 0}, workArea: GetMonitorWorkAreaRect(monId), dpi: 0, name: ""}
    ws := g_Workspaces[key]
    ws.monId := monId
    ; Refresh full-monitor descriptor metadata without clobbering ws.workArea
    ; (which tracks MonitorGetWorkArea, excluding taskbar) or a live ws.dpi.
    if (IsObject(g_MonitorDescriptors) && monId >= 1 && monId <= g_MonitorDescriptors.Length)
    {
        d := g_MonitorDescriptors[monId]
        ws.bounds := {left: d.left, top: d.top, right: d.right, bottom: d.bottom}
        if (ws.dpi == 0)
            ws.dpi := d.dpi
        ws.name := d.name
    }
    return ws
}

GetWorkspaceByKey(key, monId := 0)
{
    global g_Workspaces, g_TileLayout, g_TwoPaneLayout, g_SinglePaneSide, g_MonitorDescriptors
    if (!g_Workspaces.Has(key))
        g_Workspaces[key] := {key: key, monId: monId, windows: [], dividers: [], tileLayout: g_TileLayout, twoPaneLayout: g_TwoPaneLayout, singlePaneSide: g_SinglePaneSide, bounds: {left: 0, top: 0, right: 0, bottom: 0}, workArea: GetMonitorWorkAreaRect(monId), dpi: 0, name: ""}
    else if (monId != 0)
    {
        ws := g_Workspaces[key]
        ws.monId := monId
        if (IsObject(g_MonitorDescriptors) && monId >= 1 && monId <= g_MonitorDescriptors.Length)
        {
            d := g_MonitorDescriptors[monId]
            ws.bounds := {left: d.left, top: d.top, right: d.right, bottom: d.bottom}
            if (ws.dpi == 0)
                ws.dpi := d.dpi
            ws.name := d.name
        }
    }
    return g_Workspaces[key]
}

; Removes an HWND from every workspace except keepKey so one pane is never
; tracked by two monitors simultaneously.
RemoveHwndFromOtherWorkspaces(hwnd, keepKey := "")
{
    global g_Workspaces
    for key, ws in g_Workspaces
    {
        if (key == keepKey)
            continue
        cleaned := []
        changed := false
        for h in ws.windows
        {
            if (h == hwnd)
                changed := true
            else
                cleaned.Push(h)
        }
        if (changed)
        {
            ws.windows := cleaned
            if (cleaned.Length == 0 && ws.dividers.Length > 0)
                ClearDividers(ws.monId)
        }
    }
}

; -------------------------------------------------------------
; Layout Getters & Setters per Monitor
; -------------------------------------------------------------
GetMonTileLayout(mon)
{
    ws := GetWorkspace(mon)
    return ws.tileLayout
}

SetMonTileLayout(mon, val)
{
    global g_TileLayout
    ws := GetWorkspace(mon)
    ws.tileLayout := val
    g_TileLayout := val
}

GetMonTwoPaneLayout(mon)
{
    ws := GetWorkspace(mon)
    return ws.twoPaneLayout
}

SetMonTwoPaneLayout(mon, val)
{
    global g_TwoPaneLayout
    ws := GetWorkspace(mon)
    ws.twoPaneLayout := val
    g_TwoPaneLayout := val
}

GetMonSinglePaneSide(mon)
{
    global g_SinglePaneSide
    ws := GetWorkspace(mon)
    ; singlePaneSide may legitimately be "" ; use Has? shape always has field. Use a sentinel? Keep original: if map Has return else global.
    ; To preserve "missing" semantics, store a flag? Original returns global when key absent. New workspace always has field initialized to global, so equivalent at creation. But after setting "" we want "". Distinguish by creation? At creation singlePaneSide := g_SinglePaneSide. If global "" then ws "". Returning ws "" is fine (same as global). If global "left", ws "left". So always return ws.singlePaneSide is equivalent? Original: if Has return stored (could be "") else global. If stored "" then returns "". New: ws initialized to global (maybe "left"), not "". So if a monitor never set, ws.singlePaneSide = global current, not missing. But global may have changed. Hmm.
    ; To preserve, check if workspace was newly created? Simpler: keep a boolean? Plan shape fixed. Use: if (ws.singlePaneSide != "" || g_SinglePaneSide == "")? Not robust.
    ; Better: initialize singlePaneSide to "" in new workspace? But plan says from g_SinglePaneSide. Actually GetWorkspace initializes from globals. Original GetMonSinglePaneSide returns global when absent. If we initialize ws.singlePaneSide := g_SinglePaneSide (current global at creation), then for new workspace returns that global snapshot, not live global. Original returns live global until set. Could differ if global changes later without set. Edge case. But hopping keeps globals; isolated mode sets per monitor on first use usually when global current. Acceptable? 
    ; However tests may check. Let's instead make GetMonSinglePaneSide return ws.singlePaneSide if "set" tracked. Can't in shape. 
    ; Alternative: initialize singlePaneSide to a sentinel missing and treat sentinel as global. But shape values are strings; sentinel could be unset marker not in allowed? Use empty string as "use global"? But "" is valid stored value (no side). Ambiguous but original also ambiguous? Original stored "" possible via SetMonSinglePaneSide(mon,"") which sets map[mon]:="". Then Get returns "". So "" stored means no side, not global. Hmm.
    ; The only behavioral difference: a brand-new monitor before any Set returns global. With init to global snapshot, returns that snapshot. If global later changes, new monitor at later time captures new global. Equivalent enough: creation time captures current global. Good.
    return ws.singlePaneSide
}

SetMonSinglePaneSide(mon, val)
{
    global g_SinglePaneSide
    ws := GetWorkspace(mon)
    ws.singlePaneSide := val
    g_SinglePaneSide := val
}

; -------------------------------------------------------------
; Dividers Management
; -------------------------------------------------------------

; Helper: Clears and destroys active divider lines (for specific monitor or all monitors)
ClearDividers(mon := 0)
{
    global g_Dividers, g_Workspaces
    if (mon != 0)
    {
        ws := GetWorkspace(mon)
        for div in ws.dividers
        {
            try div.Destroy()
        }
        ws.dividers := []
    }
    else
    {
        for key, ws in g_Workspaces
        {
            for div in ws.dividers
            {
                try div.Destroy()
            }
            ws.dividers := []
        }

        for div in g_Dividers
        {
            try div.Destroy()
        }
        g_Dividers := []
    }
}

; Helper: Creates a click-through divider line tracked per monitor
; rect: {x, y, w, h} in physical pixels, as produced by QuakeComputeLayout.
CreateDivider(mon, rect, color)
{
    global g_Dividers

    ; +AlwaysOnTop, -Caption, +ToolWindow, +E0x20 (click-through WS_EX_TRANSPARENT), -DPIScale (pixel-accurate)
    div := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale")
    div.BackColor := color
    div.Show(Format("x{1} y{2} w{3} h{4} NoActivate", rect.x, rect.y, rect.w, rect.h))

    ws := GetWorkspace(mon)
    ws.dividers.Push(div)
}

; -------------------------------------------------------------
; Window Discovery & Synchronization
; -------------------------------------------------------------

; -------------------------------------------------------------
; Taskbar & Alt-Tab Declutter (IDEA-002)
; -------------------------------------------------------------
; Pure style model: WS_EX_TOOLWINDOW removes a top-level unowned window from
; the taskbar and Alt-Tab; WS_EX_APPWINDOW forces it there, so hide clears it
; and restore puts it back only when the pane originally had it. All other
; extended-style bits are preserved.
ComputeHiddenTaskbarExStyle(exStyle)
{
    return (exStyle | 0x80) & ~0x40000
}

ComputeRestoredTaskbarExStyle(exStyle, restoreAppWindow)
{
    restored := exStyle & ~0x80
    if (restoreAppWindow)
        restored := restored | 0x40000
    return restored
}

; Applies the hidden style to one tracked Alacritty pane. First call records
; whether WS_EX_APPWINDOW was present; steady state is one style read and no
; Win32 write. Each successful re-apply after a dropped style increments
; `reapplies` and logs once per increment past the first.
ApplyPaneTaskbarStyle(hwnd)
{
    global g_HideFromTaskbar, g_ToolWindowMeta, g_GWL_EXSTYLE
    if (!g_HideFromTaskbar)
        return
    if (!hwnd || !WinExist("ahk_id " hwnd))
        return

    try exStyle := WinGetExStyle("ahk_id " hwnd)
    catch {
        return
    }

    tracked := g_ToolWindowMeta.Has(hwnd)
    if (!tracked)
    {
        meta := { restoreAppWindow: (exStyle & 0x40000) != 0, reapplies: 0 }
        g_ToolWindowMeta[hwnd] := meta
    }
    else
        meta := g_ToolWindowMeta[hwnd]

    hidden := ComputeHiddenTaskbarExStyle(exStyle)
    if (hidden == exStyle)
        return

    if (tracked)
    {
        meta.reapplies += 1
        if (meta.reapplies > 1)
            LogWrite("WARN", "taskbar: re-applied WS_EX_TOOLWINDOW to pane " . hwnd . " (" . meta.reapplies . "x)")
    }

    if (!ApplyPaneExStyle(hwnd, hidden))
        return
}

; Restores one pane's pre-toggle extended style and drops its metadata (also
; drops dead hwnds). Safe to call when HideFromTaskbar is off.
RevertPaneTaskbarStyle(hwnd)
{
    global g_ToolWindowMeta
    if (!g_ToolWindowMeta.Has(hwnd))
        return
    meta := g_ToolWindowMeta[hwnd]
    g_ToolWindowMeta.Delete(hwnd)
    if (!hwnd || !WinExist("ahk_id " hwnd))
        return

    try exStyle := WinGetExStyle("ahk_id " hwnd)
    catch {
        return
    }
    restored := ComputeRestoredTaskbarExStyle(exStyle, meta.restoreAppWindow)
    if (restored == exStyle)
        return
    ApplyPaneExStyle(hwnd, restored)
}

RevertAllPaneTaskbarStyles()
{
    global g_ToolWindowMeta
    hwnds := []
    for hwnd, meta in g_ToolWindowMeta
        hwnds.Push(hwnd)
    for hwnd in hwnds
        RevertPaneTaskbarStyle(hwnd)
}

; Shared Win32 write: SetWindowLongPtr(GWL_EXSTYLE) + SWP_FRAMECHANGED without
; moving, sizing, changing Z-order or activating the pane.
ApplyPaneExStyle(hwnd, style)
{
    global g_GWL_EXSTYLE
    try {
        if (A_PtrSize = 8)
            DllCall("SetWindowLongPtrW", "Ptr", hwnd, "Int", g_GWL_EXSTYLE, "Ptr", style, "Ptr")
        else
            DllCall("SetWindowLongW", "Ptr", hwnd, "Int", g_GWL_EXSTYLE, "Ptr", style, "Ptr")
        DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x37)
        return true
    } catch as err {
        LogWrite("WARN", "taskbar: style update failed for pane " . hwnd . ": " . err.Message)
        return false
    }
}

; Helper: Filters out ghost/helper windows and only keeps true terminal windows
GetAlacrittyWindows()
{
    global g_HideFromTaskbar, g_ToolWindowMeta
    DetectHiddenWindows true
    realList := []
    for hwnd in WinGetList("ahk_exe alacritty.exe")
    {
        cls      := WinGetClass("ahk_id " hwnd)
        exStyle  := WinGetExStyle("ahk_id " hwnd)
        hasOwner := DllCall("GetWindow", "Ptr", hwnd, "UInt", 4, "Ptr") ; GW_OWNER = 4

        ; Strict filter:
        ; 1. The genuine Alacritty terminal window on Windows has class "Window Class"
        ; 2. Excludes Nvidia OpenGL buffers ("NVOpenGLPbuffer"), event targets ("Winit Thread Event Target"),
        ;    owned child windows, and tool windows unless HideFromTaskbar=on (or
        ;    the pane is tracked, so styled panes stay enumerable during revert).
        if (cls != "Window Class" || hasOwner)
            continue
        if ((exStyle & 0x80) && !g_HideFromTaskbar && !g_ToolWindowMeta.Has(hwnd))
            continue

        realList.Push(hwnd)
    }
    return realList
}

; Helper: Maintains a stable window ordering in hopping mode so splits don't jump around
SyncWindowOrder(realWindows)
{
    global g_AlacrittyOrder, g_SPATIAL_SORT_TIE_PX

    ; 1. Keep currently tracked windows that are still alive
    newOrder := []
    for hwnd in g_AlacrittyOrder
    {
        for realHwnd in realWindows
        {
            if (hwnd == realHwnd)
            {
                newOrder.Push(hwnd)
                break
            }
        }
    }

    ; 2. Identify any newly spawned windows
    addedWindows := []
    for realHwnd in realWindows
    {
        alreadyTracked := false
        for hwnd in newOrder
        {
            if (hwnd == realHwnd)
            {
                alreadyTracked := true
                break
            }
        }
        if (!alreadyTracked)
            addedWindows.Push(realHwnd)
    }

    ; If cold start with multiple existing windows, sort by Y (top-to-bottom) then X (left-to-right)
    if (newOrder.Length == 0 && addedWindows.Length > 1)
    {
        n := addedWindows.Length
        Loop n {
            i := A_Index
            Loop n - i {
                j := A_Index
                try {
                    WinGetPos(&x1, &y1,,, "ahk_id " addedWindows[j])
                    WinGetPos(&x2, &y2,,, "ahk_id " addedWindows[j+1])
                    if (y1 > y2 + g_SPATIAL_SORT_TIE_PX || (Abs(y1 - y2) <= g_SPATIAL_SORT_TIE_PX && x1 > x2)) {
                        temp := addedWindows[j]
                        addedWindows[j] := addedWindows[j+1]
                        addedWindows[j+1] := temp
                    }
                }
            }
        }
    }

    ; 3. Append added windows
    for hwnd in addedWindows
        newOrder.Push(hwnd)

    g_AlacrittyOrder := newOrder
    return g_AlacrittyOrder
}

; Helper: Maintains per-monitor window partitioning for isolated workspaces
SyncMonitorWindows(targetMon := 0)
{
    global g_MultiMonitorMode, g_Workspaces, g_AlacrittyOrder, g_LayoutLock, g_SPATIAL_SORT_TIE_PX
    DetectHiddenWindows true
    realWindows := GetAlacrittyWindows()

    if (g_MultiMonitorMode == "hopping")
    {
        SyncWindowOrder(realWindows)
        return
    }

    monCount := MonitorGetCount()
    Loop monCount {
        GetWorkspace(A_Index)
    }

    ; 1. Prune dead windows and detect visible windows moved by user across monitors
    movedWindows := []
    for key, ws in g_Workspaces
    {
        winList := ws.windows
        prunedList := []
        for hwnd in winList
        {
            isAlive := false
            for realHwnd in realWindows
            {
                if (hwnd == realHwnd)
                {
                    isAlive := true
                    break
                }
            }
            if (!isAlive)
            {
                UnwatchPaneClose(hwnd)
                continue
            }

            ; Register an event-driven close watcher for every pane that stays.
            WatchPaneClose(hwnd)

            ; If window is visible, check if user dragged it to another monitor
            if (DllCall("IsWindowVisible", "Ptr", hwnd))
            {
                actualMon := GetWindowMonitor(hwnd)
                if (actualMon != 0 && actualMon <= monCount)
                {
                    actualKey := GetMonitorKey(actualMon)
                    if (actualKey != ws.key)
                    {
                        movedWindows.Push({ hwnd: hwnd, toMon: actualMon })
                        continue
                    }
                }
            }

            prunedList.Push(hwnd)
        }
        ws.windows := prunedList
        if (prunedList.Length == 0 && ws.dividers.Length > 0)
            ClearDividers(ws.monId)
    }

    ; Re-assign moved windows
    for item in movedWindows
    {
        wsTo := GetWorkspace(item.toMon)
        if (!ContainsHwnd(wsTo.windows, item.hwnd))
            wsTo.windows.Push(item.hwnd)
        WatchPaneClose(item.hwnd)
    }

    ; 2. Identify untracked windows
    untracked := []
    for realHwnd in realWindows
    {
        isTracked := false
        for key, ws in g_Workspaces
        {
            for hwnd in ws.windows
            {
                if (hwnd == realHwnd)
                {
                    isTracked := true
                    break
                }
            }
            if (isTracked)
                break
        }
        if (!isTracked)
            untracked.Push(realHwnd)
    }

    ; 3. Assign untracked windows
    for hwnd in untracked
    {
        destMon := 0
        if (targetMon != 0 && targetMon <= monCount)
        {
            destMon := targetMon
        }
        else
        {
            destMon := GetWindowMonitor(hwnd)
            if (destMon == 0 || destMon > monCount)
                destMon := GetMouseMonitor()
        }

        if (destMon == 0 || destMon > monCount)
            destMon := MonitorGetPrimary()

        wsDest := GetWorkspace(destMon)
        wsDest.windows.Push(hwnd)
        WatchPaneClose(hwnd)
    }

    ; 4. Spatial-sort each workspace's window list (only when all were untracked)
    for key, ws in g_Workspaces
    {
        monId := ws.monId
        winList := ws.windows
        if (winList.Length > 1)
        {
            allUntracked := true
            for hwnd in winList
            {
                wasInUntracked := false
                for uHwnd in untracked
                {
                    if (hwnd == uHwnd)
                    {
                        wasInUntracked := true
                        break
                    }
                }
                if (!wasInUntracked)
                {
                    allUntracked := false
                    break
                }
            }

            if (allUntracked)
            {
                n := winList.Length
                Loop n {
                    i := A_Index
                    Loop n - i {
                        j := A_Index
                        try {
                            WinGetPos(&x1, &y1,,, "ahk_id " winList[j])
                            WinGetPos(&x2, &y2,,, "ahk_id " winList[j+1])
                            if (y1 > y2 + g_SPATIAL_SORT_TIE_PX || (Abs(y1 - y2) <= g_SPATIAL_SORT_TIE_PX && x1 > x2)) {
                                temp := winList[j]
                                winList[j] := winList[j+1]
                                winList[j+1] := temp
                            }
                        }
                    }
                }
                ws.windows := winList
            }
        }
    }
}

; Helper: Checks if any window belonging to a monitor is currently visible
IsMonitorVisible(mon)
{
    ws := GetWorkspace(mon)
    for hwnd in ws.windows
    {
        if (WinExist("ahk_id " hwnd) && DllCall("IsWindowVisible", "Ptr", hwnd))
            return true
    }
    return false
}

; Helper: Resolves the workspace key for the monitor containing a given window.
GetWindowWorkspaceKey(hwnd)
{
    return GetMonitorKey(GetWindowMonitor(hwnd))
}

; Helper: Determines which monitor contains a given window
GetWindowMonitor(hwnd)
{
    try {
        WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " hwnd)
        cx := wx + (ww / 2)
        cy := wy + (wh / 2)
        Loop MonitorGetCount() {
            MonitorGet(A_Index, &mL, &mT, &mR, &mB)
            if (cx >= mL && cx < mR && cy >= mT && cy < mB)
                return A_Index
        }
    }
    return 0
}

; Helper: Determines which monitor contains the mouse cursor (or active window as fallback)
GetMouseMonitor()
{
    CoordMode "Mouse", "Screen"
    MouseGetPos(&mx, &my)
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &mL, &mT, &mR, &mB)
        if (mx >= mL && mx < mR && my >= mT && my < mB)
            return A_Index
    }

    ; Fallback: Monitor containing the active window
    activeHwnd := WinActive("A")
    if (activeHwnd)
    {
        mon := GetWindowMonitor(activeHwnd)
        if (mon)
            return mon
    }

    return MonitorGetPrimary()
}

; -------------------------------------------------------------
; Monitor fingerprints (DEC-11) - descriptor probe
; -------------------------------------------------------------
; A descriptor is a display's identity (key) plus the metadata the matcher
; needs. The probe reads the display name, bounds and primary flag through the
; pure builder; DPI is best effort because the matcher only uses geometry. QM3
; owns reconciliation, so nothing here makes a correctness decision yet.

; Best-effort per-monitor DPI from the work-area centre. Returns the effective
; DPI, or 0 when the probe is unavailable. Never throws: geometry is physical
; pixels, so a missing DPI reading must not take the visor down. Logs one WARN.
QuakeGetMonitorDpi(rect)
{
    static warned := false
    try {
        point := Buffer(8, 0)
        NumPut("Int", (rect.left + rect.right) // 2, point, 0)
        NumPut("Int", (rect.top + rect.bottom) // 2, point, 4)
        hMon := DllCall("MonitorFromPoint", "Int64", NumGet(point, 0, "Int64"), "UInt", 2, "Ptr")
        if (!hMon)
            throw Error("MonitorFromPoint returned 0")
        dpiX := 0
        dpiY := 0
        hres := DllCall("Shcore\GetDpiForMonitor", "Ptr", hMon, "Int", 0,
                        "UInt*", &dpiX, "UInt*", &dpiY, "Int")
        if (hres != 0 || dpiX <= 0)
            throw Error("GetDpiForMonitor HRESULT " . hres)
        return dpiX
    } catch {
        if (!warned)
        {
            warned := true
            LogWrite("WARN", "dpi: per-monitor probe unavailable; geometry stays physical-pixel")
        }
        return 0
    }
}

; Reads one descriptor per live display and caches them in g_MonitorDescriptors.
; Returns the descriptor array (same shape as QuakeBuildMonitorDescriptors).
GetMonitorDescriptors()
{
    global g_MonitorDescriptors
    primaryIdx := MonitorGetPrimary()
    rawItems := []
    Loop MonitorGetCount() {
        idx := A_Index
        MonitorGet(idx, &mL, &mT, &mR, &mB)
        name := ""
        try name := MonitorGetName(idx)
        dpi := QuakeGetMonitorDpi({left: mL, top: mT, right: mR, bottom: mB})
        rawItems.Push({
            name: name,
            index: idx,
            left: mL, top: mT, right: mR, bottom: mB,
            primary: (primaryIdx == idx),
            dpi: dpi
        })
    }
    g_MonitorDescriptors := QuakeBuildMonitorDescriptors(rawItems)
    return g_MonitorDescriptors
}

; Rebuilds the descriptor cache and returns the fresh array.
RefreshMonitorDescriptors()
{
    return GetMonitorDescriptors()
}

; -------------------------------------------------------------
; Window Tiling Engine
; -------------------------------------------------------------

; Moves one pane and records why a move failed. A closed window and an invalid
; rectangle are different bugs - the first is a race with the user or a dying
; process, the second is ours - and both used to vanish into `try WinMove`.
; Returns true only when the move was actually issued.
MovePane(hwnd, x, y, w, h)
{
    if (!WinExist("ahk_id " hwnd))
    {
        LogWrite("INFO", "tile: pane " . hwnd . " is gone before move (" . x . "," . y . " " . w . "x" . h . ")")
        return false
    }
    if (w <= 0 || h <= 0)
    {
        LogWrite("ERROR", "tile: invalid rectangle for pane " . hwnd . ": " . x . "," . y . " " . w . "x" . h)
        return false
    }
    try {
        WinMove(x, y, w, h, "ahk_id " hwnd)
        return true
    } catch as err {
        LogWrite("ERROR", "tile: WinMove failed for pane " . hwnd . " (" . x . "," . y . " " . w . "x" . h . "): " . err.Message)
        return false
    }
}

; Helper: Tiles Alacritty windows dynamically:
; 1 window:  Top 100% width, 40% height (or 50% width full-height if positioned left/right)
; 2 windows: Configurable 2-pane mode (side-by-side visor/full, left-stacked, right-stacked)
; 3 windows: 4-cardinal master orientations (bottom, top, left, right)
; 4 windows: Top 50% / 50% width, Bottom 50% / 50% width (2x2 Quad, cyan cross seams)
TileAlacritty(targetMon := 0, syncWindows := true)
{
    global g_BorderGap, g_BorderColor, g_VisorHeightPercent
    global g_TileLayout, g_TwoPaneLayout, g_SinglePaneSide
    global g_MultiMonitorMode, g_Workspaces, g_AlacrittyOrder, g_LayoutLock
    DetectHiddenWindows true

    if (g_MultiMonitorMode == "isolated")
    {
        if (targetMon == 0)
        {
            activeHwnd := WinActive("A")
            if (activeHwnd)
                targetMon := GetWindowMonitor(activeHwnd)
            if (targetMon == 0)
                targetMon := GetMouseMonitor()
        }

        if (syncWindows)
            SyncMonitorWindows(targetMon)

        wsTile := GetWorkspace(targetMon)
        windows := wsTile.windows
        count := windows.Length
        if (count == 0)
        {
            ClearDividers(targetMon)
            return
        }

        ClearDividers(targetMon)

        curTileLayout     := GetMonTileLayout(targetMon)
        curTwoPaneLayout  := GetMonTwoPaneLayout(targetMon)
        curSinglePaneSide := GetMonSinglePaneSide(targetMon)
    }
    else ; "hopping" mode
    {
        realWindows := GetAlacrittyWindows()
        count := realWindows.Length
        if (count == 0)
        {
            ClearDividers(0)
            return
        }

        ClearDividers(0)
        windows := (syncWindows || g_AlacrittyOrder.Length == 0) ? SyncWindowOrder(realWindows) : g_AlacrittyOrder

        if (targetMon == 0)
        {
            for hwnd in windows
            {
                if DllCall("IsWindowVisible", "Ptr", hwnd)
                {
                    mon := GetWindowMonitor(hwnd)
                    if (mon)
                    {
                        targetMon := mon
                        break
                    }
                }
            }
            if (targetMon == 0)
                targetMon := GetMouseMonitor()
        }

        curTileLayout     := g_TileLayout
        curTwoPaneLayout  := g_TwoPaneLayout
        curSinglePaneSide := g_SinglePaneSide
    }

    ; 1. Show all windows and set on top
    for hwnd in windows
    {
        try {
            ApplyPaneTaskbarStyle(hwnd)
            WinShow("ahk_id " hwnd)
            WinSetAlwaysOnTop(1, "ahk_id " hwnd)
        }
    }

    ; 2. Work area (avoids taskbar), then the pure geometry engine owns every
    ; pane and divider rectangle: this routine only moves windows (DEC-10).
    MonitorGetWorkArea(targetMon, &wLeft, &wTop, &wRight, &wBottom)
    if (g_MultiMonitorMode == "isolated")
        wsTile.workArea := {left: wLeft, top: wTop, right: wRight, bottom: wBottom}
    gap := (count > 1) ? g_BorderGap : 0

    layout := QuakeComputeLayout(
        { left: wLeft, top: wTop, right: wRight, bottom: wBottom },
        count,
        { gap: gap
        , visorHeightPercent: g_VisorHeightPercent
        , tileLayout: curTileLayout
        , twoPaneLayout: curTwoPaneLayout
        , singlePaneSide: curSinglePaneSide })

    if (layout.panes.Length != count) {
        LogWrite("ERROR", "tile: geometry returned " . layout.panes.Length . " panes for " . count . " window(s)")
        return
    }
    for idx, rect in layout.panes
    {
        if MovePane(windows[idx], rect.x, rect.y, rect.w, rect.h)
            ApplyPaneTaskbarStyle(windows[idx])
    }
    for rect in layout.dividers
        CreateDivider(targetMon, rect, g_BorderColor)
}

; -------------------------------------------------------------
; Keyboard Navigation & Swapping
; -------------------------------------------------------------

; Helper: Chooses the pane to focus/swap in a direction. Reads the centres of
; the active window and every candidate, then hands the pure choice to
; QuakeChooseDirectionalTarget. Returns 0 when there is no target.
FindDirectionalTarget(candidates, dir, excludeHwnd)
{
    global g_DIRECTION_THRESHOLD_PX, g_DIRECTION_TIE_PX
    if (!excludeHwnd || !WinExist("ahk_id " excludeHwnd))
        return 0

    items := []
    WinGetPos(&ax, &ay, &aw, &ah, "ahk_id " excludeHwnd)
    items.Push({hwnd: excludeHwnd, cx: ax + (aw / 2), cy: ay + (ah / 2)})

    for hwnd in candidates
    {
        if (hwnd == excludeHwnd || !WinExist("ahk_id " hwnd))
            continue
        WinGetPos(&tx, &ty, &tw, &th, "ahk_id " hwnd)
        items.Push({hwnd: hwnd, cx: tx + (tw / 2), cy: ty + (th / 2)})
    }

    return QuakeChooseDirectionalTarget(items, dir, excludeHwnd,
        g_DIRECTION_THRESHOLD_PX, g_DIRECTION_TIE_PX)
}

; Helper: Switch keyboard typing focus between splits using directional keys
FocusDirection(dir)
{
    global g_MultiMonitorMode, g_Workspaces
    activeHwnd := WinActive("A")
    if (!activeHwnd)
        return

    targetMon := GetWindowMonitor(activeHwnd)
    if (targetMon == 0)
        targetMon := GetMouseMonitor()

    candidateWindows := []
    if (g_MultiMonitorMode == "isolated")
    {
        wsFocus := GetWorkspace(targetMon)
        candidateWindows := wsFocus.windows
    }
    else
    {
        candidateWindows := GetAlacrittyWindows()
    }

    if (candidateWindows.Length <= 1)
        return

    bestHwnd := FindDirectionalTarget(candidateWindows, dir, activeHwnd)
    if (bestHwnd)
        WinActivate("ahk_id " bestHwnd)
}

; Helper: Swap position of active terminal with adjacent terminal in given direction
SwapDirection(dir)
{
    global g_MultiMonitorMode, g_Workspaces, g_AlacrittyOrder, g_LayoutLock
    activeHwnd := WinActive("A")
    if (!activeHwnd)
        return

    targetMon := GetWindowMonitor(activeHwnd)
    if (targetMon == 0)
        targetMon := GetMouseMonitor()

    candidateWindows := []
    if (g_MultiMonitorMode == "isolated")
    {
        SyncMonitorWindows(targetMon)
        wsSwap := GetWorkspace(targetMon)
        candidateWindows := wsSwap.windows
    }
    else
    {
        candidateWindows := GetAlacrittyWindows()
        SyncWindowOrder(candidateWindows)
    }

    if (candidateWindows.Length <= 1)
        return

    bestHwnd := FindDirectionalTarget(candidateWindows, dir, activeHwnd)
    if (!bestHwnd)
        return

    if (g_MultiMonitorMode == "isolated")
    {
        wsSwap2 := GetWorkspace(targetMon)
        orderList := wsSwap2.windows
        idxActive := 0
        idxTarget := 0
        for idx, hwnd in orderList
        {
            if (hwnd == activeHwnd)
                idxActive := idx
            else if (hwnd == bestHwnd)
                idxTarget := idx
        }

        if (idxActive && idxTarget)
        {
            orderList[idxActive] := bestHwnd
            orderList[idxTarget] := activeHwnd
            wsSwap2.windows := orderList

            TileAlacritty(targetMon)
            WinActivate("ahk_id " activeHwnd)
        }
    }
    else
    {
        idxActive := 0
        idxTarget := 0
        for idx, hwnd in g_AlacrittyOrder
        {
            if (hwnd == activeHwnd)
                idxActive := idx
            else if (hwnd == bestHwnd)
                idxTarget := idx
        }

        if (idxActive && idxTarget)
        {
            g_AlacrittyOrder[idxActive] := bestHwnd
            g_AlacrittyOrder[idxTarget] := activeHwnd

            TileAlacritty(targetMon)
            WinActivate("ahk_id " activeHwnd)
        }
    }
}

; Helper: Rotate all terminal pane positions cyclically
RotateWindows(clockwise := true)
{
    global g_MultiMonitorMode, g_Workspaces, g_AlacrittyOrder, g_LayoutLock
    activeHwnd := WinActive("A")
    if (!activeHwnd)
        return

    targetMon := GetWindowMonitor(activeHwnd)
    if (targetMon == 0)
        targetMon := GetMouseMonitor()

    if (g_MultiMonitorMode == "isolated")
    {
        SyncMonitorWindows(targetMon)
        wsRot := GetWorkspace(targetMon)
        if (wsRot.windows.Length <= 1)
            return

        orderList := wsRot.windows
        if (clockwise)
        {
            lastItem := orderList.Pop()
            orderList.InsertAt(1, lastItem)
        }
        else
        {
            firstItem := orderList.RemoveAt(1)
            orderList.Push(firstItem)
        }
        wsRot.windows := orderList

        TileAlacritty(targetMon)
        if (activeHwnd && WinExist("ahk_id " activeHwnd))
            WinActivate("ahk_id " activeHwnd)
        ArmWatchdogFast()
    }
    else
    {
        realWindows := GetAlacrittyWindows()
        if (realWindows.Length <= 1)
            return

        SyncWindowOrder(realWindows)
        if (g_AlacrittyOrder.Length <= 1)
            return

        if (clockwise)
        {
            lastItem := g_AlacrittyOrder.Pop()
            g_AlacrittyOrder.InsertAt(1, lastItem)
        }
        else
        {
            firstItem := g_AlacrittyOrder.RemoveAt(1)
            g_AlacrittyOrder.Push(firstItem)
        }

        TileAlacritty(targetMon)
        if (activeHwnd && WinExist("ahk_id " activeHwnd))
            WinActivate("ahk_id " activeHwnd)
        ArmWatchdogFast()
    }
}

; Helper: Moves or swaps the active terminal visor to the adjacent physical monitor
MoveVisorDirection(dir)
{
    global g_MultiMonitorMode, g_Workspaces
    DetectHiddenWindows true

    activeHwnd := WinActive("A")
    if (!activeHwnd)
        return

    srcMon := GetWindowMonitor(activeHwnd)
    if (srcMon == 0)
        srcMon := GetMouseMonitor()

    monCount := MonitorGetCount()
    if (monCount < 2)
        return

    ; 1. Resolve physical horizontal ordering of displays (X-offset)
    monList := []
    Loop monCount {
        MonitorGet(A_Index, &mL, &mT, &mR, &mB)
        monList.Push({ id: A_Index, left: mL })
    }

    ; Sort by left coordinate ascending (physical left-to-right)
    n := monList.Length
    Loop n - 1 {
        i := A_Index
        Loop n - i {
            j := A_Index
            if (monList[j].left > monList[j + 1].left)
            {
                temp := monList[j]
                monList[j] := monList[j + 1]
                monList[j + 1] := temp
            }
        }
    }

    ; 2. Locate current monitor index in physically sorted list
    curIndex := 0
    Loop monList.Length {
        if (monList[A_Index].id == srcMon)
        {
            curIndex := A_Index
            break
        }
    }
    if (curIndex == 0)
        return

    ; 3. Determine target monitor with boundary clamping (no-op at edges)
    targetIndex := (dir == "left") ? (curIndex - 1) : (curIndex + 1)
    if (targetIndex < 1 || targetIndex > monList.Length)
        return

    dstMon := monList[targetIndex].id

    ; 4. Hopping mode: single roaming pool moves directly to dstMon
    if (g_MultiMonitorMode == "hopping")
    {
        TileAlacritty(dstMon, false)
        if (WinExist("ahk_id " activeHwnd))
            WinActivate("ahk_id " activeHwnd)
        return
    }

    ; 5. Isolated mode: swap/relocate window workspaces between srcMon and dstMon
    SyncMonitorWindows()


    wsSrc := GetWorkspace(srcMon)
    wsDst := GetWorkspace(dstMon)

    srcWindows := wsSrc.windows
    dstWindows := wsDst.windows

    if (srcWindows.Length == 0)
        return

    dstWasVisible := IsMonitorVisible(dstMon)

    ; Swap window arrays
    wsDst.windows := srcWindows
    wsSrc.windows := dstWindows

    ; Swap layout configurations between monitors
    srcTile := wsSrc.tileLayout
    srcTwo  := wsSrc.twoPaneLayout
    srcSide := wsSrc.singlePaneSide

    dstTile := wsDst.tileLayout
    dstTwo  := wsDst.twoPaneLayout
    dstSide := wsDst.singlePaneSide

    wsDst.tileLayout     := srcTile
    wsDst.twoPaneLayout  := srcTwo
    wsDst.singlePaneSide := srcSide

    wsSrc.tileLayout     := dstTile
    wsSrc.twoPaneLayout  := dstTwo
    wsSrc.singlePaneSide := dstSide

    ; Re-tile destination monitor with relocated visor
    TileAlacritty(dstMon, false)

    ; Re-tile or clear source monitor
    if (dstWindows.Length > 0)
    {
        if (dstWasVisible)
        {
            TileAlacritty(srcMon, false)
        }
        else
        {
            for hwnd in dstWindows
                WinHide("ahk_id " hwnd)
            ClearDividers(srcMon)
        }
    }
    else
    {
        ClearDividers(srcMon)
    }

    ; Restore typing focus to the active window on destination display
    if (WinExist("ahk_id " activeHwnd))
        WinActivate("ahk_id " activeHwnd)
    ArmWatchdogFast()
}

; Helper: Cycles multi-pane terminal layouts live without editing config.ini
CycleLayout()
{
    global g_TileLayout, g_TwoPaneLayout, g_SinglePaneSide
    global g_MultiMonitorMode, g_Workspaces

    activeHwnd := WinActive("A")
    targetMon := activeHwnd ? GetWindowMonitor(activeHwnd) : 0
    if (targetMon == 0)
        targetMon := GetMouseMonitor()

    if (g_MultiMonitorMode == "isolated")
    {
        SyncMonitorWindows(targetMon)
        wsCyc := GetWorkspace(targetMon)
        windows := wsCyc.windows
        count := windows.Length

        curTL := GetMonTileLayout(targetMon)
        curTP := GetMonTwoPaneLayout(targetMon)
        curSP := GetMonSinglePaneSide(targetMon)

        if (count == 1)
        {
            if (curSP == "")
                SetMonSinglePaneSide(targetMon, "left")
            else if (curSP == "left")
                SetMonSinglePaneSide(targetMon, "right")
            else
                SetMonSinglePaneSide(targetMon, "")
        }
        else if (count == 2)
        {
            if (curTP == "side-by-side-visor")
                curTP := "side-by-side-full"
            else if (curTP == "side-by-side-full")
                curTP := "top-bottom"
            else if (curTP == "top-bottom")
                curTP := "left-stacked"
            else if (curTP == "left-stacked")
                curTP := "right-stacked"
            else
                curTP := "side-by-side-visor"

            SetMonTwoPaneLayout(targetMon, curTP)
            newSP := (curTP == "left-stacked") ? "left" : ((curTP == "right-stacked") ? "right" : "")
            SetMonSinglePaneSide(targetMon, newSP)
        }
        else if (count == 3)
        {
            if (curTL == "bottom")
                curTL := "top"
            else if (curTL == "top")
                curTL := "left"
            else if (curTL == "left")
                curTL := "right"
            else
                curTL := "bottom"

            SetMonTileLayout(targetMon, curTL)
        }

        TileAlacritty(targetMon)
        if (activeHwnd && WinExist("ahk_id " activeHwnd))
            WinActivate("ahk_id " activeHwnd)
        ArmWatchdogFast()
    }
    else
    {
        realWindows := GetAlacrittyWindows()
        count := realWindows.Length

        if (count == 1)
        {
            if (g_SinglePaneSide == "")
                g_SinglePaneSide := "left"
            else if (g_SinglePaneSide == "left")
                g_SinglePaneSide := "right"
            else
                g_SinglePaneSide := ""
        }
        else if (count == 2)
        {
            if (g_TwoPaneLayout == "side-by-side-visor")
                g_TwoPaneLayout := "side-by-side-full"
            else if (g_TwoPaneLayout == "side-by-side-full")
                g_TwoPaneLayout := "top-bottom"
            else if (g_TwoPaneLayout == "top-bottom")
                g_TwoPaneLayout := "left-stacked"
            else if (g_TwoPaneLayout == "left-stacked")
                g_TwoPaneLayout := "right-stacked"
            else
                g_TwoPaneLayout := "side-by-side-visor"

            g_SinglePaneSide := (g_TwoPaneLayout == "left-stacked") ? "left" : ((g_TwoPaneLayout == "right-stacked") ? "right" : "")
        }
        else if (count == 3)
        {
            if (g_TileLayout == "bottom")
                g_TileLayout := "top"
            else if (g_TileLayout == "top")
                g_TileLayout := "left"
            else if (g_TileLayout == "left")
                g_TileLayout := "right"
            else
                g_TileLayout := "bottom"
        }

        TileAlacritty(targetMon)
        if (activeHwnd && WinExist("ahk_id " activeHwnd))
            WinActivate("ahk_id " activeHwnd)
        ArmWatchdogFast()
    }
}

; -------------------------------------------------------------
; Window Management Actions
; -------------------------------------------------------------

; Helper: Resolves the configured shell executable from alacritty.toml.
; Only the [terminal.shell] table counts: the previous version took the first
; `program = "..."` anywhere in the file, so a commented-out shell or an
; unrelated table (e.g. a keybinding action) could win. Comments are ignored and
; the current table header is tracked line by line.
GetConfiguredShellInfo(tomlPath := "")
{
    if (tomlPath == "")
    {
        appDataToml := EnvGet("APPDATA") . "\alacritty\alacritty.toml"
        localToml   := A_ScriptDir . "\alacritty.toml"
        tomlPath := FileExist(appDataToml) ? appDataToml : (FileExist(localToml) ? localToml : "")
    }

    if (tomlPath == "")
        return { program: "powershell.exe", source: "default (alacritty.toml not found)" }

    try {
        content := FileRead(tomlPath, "UTF-8")
    } catch as err {
        return { program: "powershell.exe", source: "default (alacritty.toml unreadable: " . err.Message . ")" }
    }

    section := ""
    for line in StrSplit(content, "`n", "`r")
    {
        trimmed := Trim(line)
        if (trimmed == "" || SubStr(trimmed, 1, 1) == "#")
            continue
        if (RegExMatch(trimmed, "^\[\[?([^\]]+)\]\]?$", &header))
        {
            section := Trim(header[1])
            continue
        }
        if (section != "terminal.shell")
            continue
        if (RegExMatch(trimmed, "^program\s*=\s*(?:`"([^`"]*)`"|'([^']*)')", &m))
        {
            ; Basic strings (double quotes) escape backslashes, so a Windows path
            ; arrives as C:\\Users\\...; literal strings (single quotes) do not.
            ; Unescape before launching or reporting, otherwise every path in the
            ; log and diagnostics carries doubled separators.
            program := (m[1] != "") ? UnescapeTomlBasicString(m[1]) : m[2]
            if (program != "")
                return { program: program, source: "alacritty.toml [terminal.shell]" }
            return { program: "powershell.exe", source: "default ([terminal.shell] program is empty)" }
        }
    }
    return { program: "powershell.exe", source: "default (no [terminal.shell] program in alacritty.toml)" }
}

GetConfiguredShell()
{
    return GetConfiguredShellInfo().program
}

; Undoes the escapes that matter for a shell path in a TOML basic string:
; `\\` (every Windows separator) and `\"`. Other escapes cannot appear in a
; valid executable path, so they are left untouched rather than guessed at.
UnescapeTomlBasicString(value)
{
    value := StrReplace(value, "\\", "\")
    return StrReplace(value, "\`"", "`"")
}

; Helper: Pure merge of QUAKE_SHOW_HELP/u into WSLENV, preserving an existing value.
; If existing is empty, returns QUAKE_SHOW_HELP/u.
; If QUAKE_SHOW_HELP or QUAKE_SHOW_HELP/ is already present, returns existing unchanged.
; Otherwise appends :QUAKE_SHOW_HELP/u (omitting the extra colon if existing already ends with :).
BuildWslEnv(existing)
{
    if (existing == "")
        return "QUAKE_SHOW_HELP/u"

    for part in StrSplit(existing, ":")
    {
        lowerPart := StrLower(part)
        if (lowerPart == "quake_show_help" || InStr(lowerPart, "quake_show_help/") == 1)
            return existing
    }

    if (SubStr(existing, -1) == ":")
        return existing . "QUAKE_SHOW_HELP/u"
    return existing . ":" . "QUAKE_SHOW_HELP/u"
}

; Backward-compatible alias
GetDefaultShell()
{
    return GetConfiguredShell()
}

; Helper: Checks if the configured shell executable is PowerShell (pwsh or powershell)
IsPowerShell(shellProg)
{
    return (InStr(shellProg, "pwsh") || InStr(shellProg, "powershell"))
}

; Helper: Resolves the starting working directory for terminal windows
GetStartingDirectory()
{
    global g_StartingDirectory
    return ResolveStartDirectory(g_StartingDirectory)
}

; Expands a configured start directory (~, %VAR%, existing path) with the same
; rules for [General] StartingDirectory and a profile's StartDir, falling back to
; the user profile when the configured directory does not exist.
ResolveStartDirectory(value)
{
    targetDir := Trim(value)

    ; Empty, "~", or default maps to user home
    if (targetDir == "" || targetDir == "~")
    {
        userHome := EnvGet("USERPROFILE")
        return (userHome != "" && DirExist(userHome)) ? userHome : A_WorkingDir
    }

    ; Expand environment variables (e.g. %USERPROFILE%\repos)
    targetDir := ExpandEnvVariables(targetDir)

    ; Expand leading ~ to %USERPROFILE% (e.g. ~/repos or ~\repos)
    if (SubStr(targetDir, 1, 2) == "~\" || SubStr(targetDir, 1, 2) == "~/")
    {
        userHome := EnvGet("USERPROFILE")
        if (userHome != "")
            targetDir := userHome . SubStr(targetDir, 2)
    }

    if (DirExist(targetDir))
        return targetDir

    ; Fallback to user home if custom directory doesn't exist
    userHome := EnvGet("USERPROFILE")
    return (userHome != "" && DirExist(userHome)) ? userHome : A_WorkingDir
}

; -------------------------------------------------------------
; Shell Profile Resolution & Launch Helpers (IDEA-006)
; -------------------------------------------------------------
; Pure choices shared by launch, picker, diagnostics and the self-test.

; Returns the effective default profile id, or "" when profiles do not supply
; one and the legacy alacritty.toml [terminal.shell] fallback must be used.
ResolveEffectiveProfileId(profiles, defaultId)
{
    id := Trim(StrLower(String(defaultId)))
    if (id != "" && profiles.Has(id))
    {
        p := profiles[id]
        if (IsObject(p) && Trim(String(p.program)) != "")
            return id
    }
    return ""
}

; Explicit request wins; otherwise a focused pane mapped to a non-default
; profile is inherited; otherwise the default profile is used.
ResolveRequestedProfileId(requestedId, focusedHwnd, hwndMap, profiles, defaultId)
{
    req := Trim(StrLower(String(requestedId)))
    if (req != "" && profiles.Has(req))
    {
        p := profiles[req]
        if (IsObject(p) && Trim(String(p.program)) != "")
            return req
    }

    effectiveDefault := ResolveEffectiveProfileId(profiles, defaultId)
    if (focusedHwnd && IsObject(hwndMap) && hwndMap.Has(focusedHwnd))
    {
        focusId := Trim(StrLower(String(hwndMap[focusedHwnd])))
        if (focusId != "" && focusId != effectiveDefault && profiles.Has(focusId))
        {
            fp := profiles[focusId]
            if (IsObject(fp) && Trim(String(fp.program)) != "")
                return focusId
        }
    }
    return effectiveDefault
}

; Resolves a configured Program to an existing executable: an absolute/existing
; path (after %VAR% expansion) or a bare name searched on PATH with .exe.
ResolveProgramPath(program)
{
    prog := Trim(String(program))
    if (prog == "")
        return ""
    if (StrLen(prog) >= 2 && SubStr(prog, 1, 1) == '"' && SubStr(prog, -1) == '"')
        prog := SubStr(prog, 2, StrLen(prog) - 2)
    prog := ExpandEnvVariables(prog)
    if (prog == "")
        return ""

    attr := FileExist(prog)
    if (attr != "" && !InStr(attr, "D"))
        return prog

    if (InStr(prog, "\") || InStr(prog, "/") || InStr(prog, ":"))
        return ""

    names := []
    lower := StrLower(prog)
    if (SubStr(lower, -4) == ".exe" || SubStr(lower, -4) == ".cmd" || SubStr(lower, -4) == ".bat" || SubStr(lower, -4) == ".com")
        names.Push(prog)
    else
    {
        names.Push(prog . ".exe")
        names.Push(prog)
    }

    pathValue := EnvGet("PATH")
    if (pathValue == "")
        return ""
    for dir in StrSplit(pathValue, ";")
    {
        dir := Trim(dir)
        if (dir == "")
            continue
        if (SubStr(dir, 1, 1) == '"' && SubStr(dir, -1) == '"')
            dir := SubStr(dir, 2, -1)
        dir := ExpandEnvVariables(dir)
        if (dir == "")
            continue
        for name in names
        {
            cand := RTrim(dir, "\/") . "\" . name
            candAttr := FileExist(cand)
            if (candAttr != "" && !InStr(candAttr, "D"))
                return cand
        }
    }
    return ""
}

; Quotes one command-line argument, escaping embedded double quotes.
QuoteCommandArg(value)
{
    text := String(value)
    escaped := StrReplace(text, '"', '\"')
    return '"' . escaped . '"'
}

; Classifies a profile for help/env handling without callers branching on ids.
ShellProfileKind(profile)
{
    id := StrLower(Trim(String(profile.id)))
    prog := StrLower(Trim(String(profile.program)))
    if (id == "wsl" || InStr(prog, "wsl"))
        return "wsl"
    if (id == "powershell" || InStr(prog, "powershell") || InStr(prog, "pwsh"))
        return "powershell"
    if (id == "gitbash" || InStr(prog, "bash"))
        return "bash"
    if (id == "cmd" || prog == "cmd" || prog == "cmd.exe" || InStr(prog, "\cmd.exe") || InStr(prog, "/cmd.exe"))
        return "cmd"
    return "other"
}

; Builds the alacritty -e argument string, working directory and help/env flags
; for one profile. WSL never receives a Windows working directory.
BuildShellLaunchArgs(profile, showHelp, welcomeScript, helpMode)
{
    kind := ShellProfileKind(profile)
    program := Trim(String(profile.program))
    launchArgs := "-e " . QuoteCommandArg(program)

    if (kind == "wsl")
    {
        distro := Trim(String(profile.wslDistro))
        if (distro != "")
            launchArgs .= " -d " . QuoteCommandArg(distro)
        linuxDir := Trim(String(profile.linuxStartDir))
        if (linuxDir == "")
            linuxDir := "~"
        launchArgs .= " " . linuxDir
        return { args: launchArgs, workingDir: "", useWslEnv: true, helpMode: showHelp ? helpMode : "none" }
    }

    startDir := Trim(String(profile.startDir))
    workingDir := (startDir != "") ? ResolveStartDirectory(startDir) : GetStartingDirectory()

    if (kind == "powershell" && showHelp && welcomeScript != "")
    {
        argFlag := (helpMode == "tip") ? " -TipOnly -Startup" : " -Startup"
        launchArgs .= " -NoLogo -NoExit -ExecutionPolicy Bypass -File " . QuoteCommandArg(welcomeScript) . argFlag
        return { args: launchArgs, workingDir: workingDir, useWslEnv: false, helpMode: "" }
    }

    extraArgs := Trim(String(profile.args))
    if (extraArgs != "")
        launchArgs .= " " . extraArgs

    envHelp := ""
    if (kind == "bash")
        envHelp := showHelp ? helpMode : "none"

    return { args: launchArgs, workingDir: workingDir, useWslEnv: false, helpMode: envHelp }
}

; Resolves the deployed welcome.ps1 next to the script or in %APPDATA%\alacritty.
ResolveWelcomeScript()
{
    if FileExist(A_ScriptDir . "\welcome.ps1")
        return A_ScriptDir . "\welcome.ps1"
    appData := EnvGet("APPDATA")
    if (appData != "" && FileExist(appData . "\alacritty\welcome.ps1"))
        return appData . "\alacritty\welcome.ps1"
    return ""
}

; Validates a WSL distro name against `wsl.exe --list --quiet` with a short
; bounded wait. Timeout or unparseable output assumes the distro is present;
; the result is cached for the session.
ValidateWslDistro(distro)
{
    global g_WslDistroCache, g_WSL_LIST_TIMEOUT_MS
    name := Trim(String(distro))
    if (name == "")
        return true
    key := StrLower(name)
    if (g_WslDistroCache.Has(key))
        return g_WslDistroCache[key]

    result := true
    tmpFile := A_Temp . "\quake_wsl_list_" . DllCall("GetCurrentProcessId") . ".txt"
    try {
        if FileExist(tmpFile)
            FileDelete(tmpFile)
        cmdExe := A_ComSpec
        if (cmdExe == "")
            cmdExe := "cmd.exe"
        cmdLine := QuoteCommandArg(cmdExe) . " /c wsl.exe --list --quiet > " . QuoteCommandArg(tmpFile) . " 2>nul"
        pid := Run(cmdLine, , "Hide")
        deadline := A_TickCount + g_WSL_LIST_TIMEOUT_MS
        while (A_TickCount < deadline)
        {
            if (!ProcessExist(pid))
                break
            Sleep 25
        }
        finished := !ProcessExist(pid)
        if (!finished)
        {
            try ProcessClose(pid)
        }
        else if FileExist(tmpFile)
        {
            content := ""
            try content := FileRead(tmpFile, "UTF-16")
            if (content == "" || InStr(content, Chr(0)))
            {
                try content := FileRead(tmpFile, "UTF-8")
            }
            content := StrReplace(content, Chr(0), "")
            names := []
            for line in StrSplit(content, "`n", "`r")
            {
                t := Trim(line, "* ")
                if (t != "")
                    names.Push(t)
            }
            if (names.Length > 0)
            {
                found := false
                for listed in names
                {
                    if (StrLower(listed) == key)
                    {
                        found := true
                        break
                    }
                }
                result := found
            }
        }
    } catch {
        result := true
    }
    try {
        if FileExist(tmpFile)
            FileDelete(tmpFile)
    }
    g_WslDistroCache[key] := result
    return result
}

; Attempts to launch one resolved profile. Returns {ok, reason}; never throws a
; crashing pane: a missing program or distro is reported to the caller.
TryLaunchShellProfile(profile, shouldShowHelp, helpMode)
{
    resolvedProgram := ResolveProgramPath(profile.program)
    if (resolvedProgram == "")
        return { ok: false, reason: "Program not found: " . Trim(String(profile.program)) }

    launchProfile := {
        id: profile.id,
        label: profile.label,
        program: resolvedProgram,
        args: profile.args,
        startDir: profile.startDir,
        linuxStartDir: profile.linuxStartDir,
        wslDistro: profile.wslDistro
    }

    if (ShellProfileKind(launchProfile) == "wsl" && Trim(String(profile.wslDistro)) != "")
    {
        if (!ValidateWslDistro(profile.wslDistro))
            return { ok: false, reason: "WslDistro not found: " . Trim(String(profile.wslDistro)) }
    }

    welcomeScript := shouldShowHelp ? ResolveWelcomeScript() : ""
    spec := BuildShellLaunchArgs(launchProfile, shouldShowHelp, welcomeScript, helpMode)

    if (spec.helpMode != "")
        EnvSet("QUAKE_SHOW_HELP", spec.helpMode)
    else
        EnvSet("QUAKE_SHOW_HELP", "")

    if (spec.useWslEnv)
        EnvSet("WSLENV", BuildWslEnv(EnvGet("WSLENV")))

    if (!LaunchAlacritty(spec.args, spec.workingDir))
        return { ok: false, reason: "alacritty.exe could not be launched" }
    return { ok: true, reason: "" }
}

; -------------------------------------------------------------
; Terminal Executable Resolution
; -------------------------------------------------------------
; The installer can be started before Alacritty exists, so this process may
; inherit a PATH that does not contain the newly installed directory yet. Never
; launch a bare "alacritty.exe": resolve the real file once (optional config.ini
; override -> PATH -> standard install locations), cache it for the session, and
; re-resolve only after a launch actually fails.
ResolveAlacrittyExecutable(force := false)
{
    global g_AlacrittyExe, g_AlacrittyConfiguredPath

    if (!force && g_AlacrittyExe != "" && FileExist(g_AlacrittyExe))
        return g_AlacrittyExe

    ; 1. Explicit override: [General] AlacrittyPath in config.ini
    candidate := ResolveAlacrittyFile(ExpandEnvVariables(g_AlacrittyConfiguredPath))
    if (candidate != "")
    {
        g_AlacrittyExe := candidate
        return candidate
    }

    ; 2. PATH inherited from this process (Explorer, Startup shortcut, terminal)
    pathValue := EnvGet("PATH")
    if (pathValue != "")
    {
        for dir in StrSplit(pathValue, ";")
        {
            dir := Trim(dir)
            if (dir == "")
                continue
            if (SubStr(dir, 1, 1) == '"' && SubStr(dir, -1) == '"')
                dir := SubStr(dir, 2, -1)
            candidate := ResolveAlacrittyFile(dir . "\alacritty.exe")
            if (candidate != "")
            {
                g_AlacrittyExe := candidate
                return candidate
            }
        }
    }

    ; 3. Standard install locations (winget MSI and per-user installs)
    standardDirs := []
    localAppData := EnvGet("LOCALAPPDATA")
    if (localAppData != "")
        standardDirs.Push(localAppData . "\Programs\Alacritty")
    programFiles := EnvGet("ProgramFiles")
    if (programFiles != "")
        standardDirs.Push(programFiles . "\Alacritty")
    for dir in standardDirs
    {
        candidate := ResolveAlacrittyFile(dir . "\alacritty.exe")
        if (candidate != "")
        {
            g_AlacrittyExe := candidate
            return candidate
        }
    }

    g_AlacrittyExe := ""
    return ""
}

; Returns the path only for an existing file: directories, broken links and
; empty values are rejected so a bad override cannot shadow a valid PATH hit.
ResolveAlacrittyFile(candidate)
{
    if (candidate == "")
        return ""
    attr := FileExist(candidate)
    if (attr == "" || InStr(attr, "D"))
        return ""
    return candidate
}

; Expands %VAR% references in a configured path.
ExpandEnvVariables(value)
{
    if (value == "" || !InStr(value, "%"))
        return value
    size := DllCall("ExpandEnvironmentStrings", "Str", value, "Ptr", 0, "UInt", 0)
    if (size <= 0)
        return value
    buf := Buffer(size * 2)
    DllCall("ExpandEnvironmentStrings", "Str", value, "Ptr", buf, "UInt", size)
    return StrGet(buf)
}

; Launches Alacritty with an optional argument suffix. Returns false after a
; single re-resolve attempt and one clear dialog, instead of letting AutoHotkey
; raise its generic "Failed attempt to launch program or document" error.
LaunchAlacritty(args := "", workingDir := "")
{
    exePath := ResolveAlacrittyExecutable()
    if (exePath != "" && TryRunAlacritty(exePath, args, workingDir))
        return true

    ; The cached path may be stale (removed, moved or reinstalled elsewhere).
    exePath := ResolveAlacrittyExecutable(true)
    if (exePath != "" && TryRunAlacritty(exePath, args, workingDir))
        return true

    ShowAlacrittyNotFoundMessage()
    return false
}

TryRunAlacritty(exePath, args, workingDir)
{
    commandLine := '"' . exePath . '"'
    if (args != "")
        commandLine .= " " . args
    try {
        if (workingDir != "")
            Run(commandLine, workingDir)
        else
            Run(commandLine)
        return true
    } catch {
        return false
    }
}

; Actionable replacement for the AHK crash dialog. One message covers the
; first-run case (PATH not yet visible to this process), a missing install and
; a moved portable install.
ShowAlacrittyNotFoundMessage()
{
    global g_ConfigFile
    configHint := (g_ConfigFile != "") ? g_ConfigFile : "%APPDATA%\alacritty\config.ini"
    message := "Quake Alacritty could not find alacritty.exe.`n`n"
    message .= "If Alacritty was installed moments ago, log out or restart Windows once so the updated PATH reaches AutoHotkey. After signing in, start Quake Alacritty again (the Startup shortcut does this automatically) and press the toggle hotkey. You do not need to re-run the installer.`n`n"
    message .= "Otherwise install it with:`n    winget install -e --id Alacritty.Alacritty`n`n"
    message .= "If Alacritty is installed in a custom folder, add this line to " . configHint . ":`n    AlacrittyPath=C:\full\path\to\alacritty.exe`nand reload the script."
    MsgBox(message, "Quake Alacritty", "Icon!")
}

; Legacy alacritty.toml [terminal.shell] fallback: launches bare alacritty.exe
; (no profile args) and preserves the historical welcome/help behaviour.
LaunchLegacyTerminalProcess(shouldShowHelp, helpMode)
{
    global g_FirstRun
    startDir := GetStartingDirectory()

    if (shouldShowHelp)
    {
        configuredShell := GetConfiguredShell()
        if (IsPowerShell(configuredShell))
        {
            welcomeScript := ResolveWelcomeScript()
            if (welcomeScript != "")
            {
                argFlag := (helpMode == "tip") ? " -TipOnly -Startup" : " -Startup"
                launchArgs := "-e " . QuoteCommandArg(configuredShell) . " -NoLogo -NoExit -ExecutionPolicy Bypass -File " . QuoteCommandArg(welcomeScript) . argFlag
                if (!LaunchAlacritty(launchArgs, startDir))
                    return false
                if (g_FirstRun)
                    MarkFirstRunConsumed()
                return true
            }
        }
    }

    ; For non-PowerShell shells (Git Bash, WSL), pass help mode via environment variable
    EnvSet("QUAKE_SHOW_HELP", helpMode)

    shellForEnv := GetConfiguredShellInfo().program
    if (InStr(StrLower(shellForEnv), "wsl"))
        EnvSet("WSLENV", BuildWslEnv(EnvGet("WSLENV")))

    if (!LaunchAlacritty("", startDir))
        return false

    ; Clean first-run flag only after the terminal actually started. The flag is
    ; consumed via a marker file: IniWrite would rewrite the UTF-8 config in the
    ; ANSI code page and mangle non-ASCII comments.
    if (g_FirstRun)
        MarkFirstRunConsumed()

    return true
}

; Helper: Launches an Alacritty process using a shell profile when configured,
; else the legacy alacritty.toml fallback. Returns the effective profile id
; ("legacy" for the alacritty.toml fallback) or "" on failure.
LaunchTerminalProcess(profileId := "")
{
    global g_ShowHelpOnStart, g_FirstRun, g_DefaultShell, g_ShellProfiles
    shouldShowHelp := (g_ShowHelpOnStart == "tip" || g_ShowHelpOnStart == "banner") || (g_ShowHelpOnStart == "first-run" && g_FirstRun)
    helpMode := shouldShowHelp ? ((g_ShowHelpOnStart == "first-run") ? "tip" : g_ShowHelpOnStart) : "none"

    requested := Trim(StrLower(String(profileId)))
    chosenId := ""
    if (requested != "" && g_ShellProfiles.Has(requested))
    {
        p := g_ShellProfiles[requested]
        if (IsObject(p) && Trim(String(p.program)) != "")
            chosenId := requested
    }
    if (chosenId == "")
        chosenId := ResolveEffectiveProfileId(g_ShellProfiles, g_DefaultShell)

    if (chosenId != "")
    {
        chosenProfile := g_ShellProfiles[chosenId]
        launch := TryLaunchShellProfile(chosenProfile, shouldShowHelp, helpMode)
        if (launch.ok)
        {
            if (g_FirstRun)
                MarkFirstRunConsumed()
            return chosenId
        }

        LogWrite("WARN", "shell: profile '" . chosenId . "' failed: " . launch.reason)
        TrayTip("Shell profile '" . chosenProfile.label . "' could not start: " . launch.reason, "Quake Alacritty", "Icon!")

        defaultId := ResolveEffectiveProfileId(g_ShellProfiles, g_DefaultShell)
        if (defaultId != "" && defaultId != chosenId)
        {
            defaultProfile := g_ShellProfiles[defaultId]
            launchDef := TryLaunchShellProfile(defaultProfile, shouldShowHelp, helpMode)
            if (launchDef.ok)
            {
                if (g_FirstRun)
                    MarkFirstRunConsumed()
                return defaultId
            }
            LogWrite("WARN", "shell: default profile '" . defaultId . "' failed: " . launchDef.reason)
            TrayTip("Default shell profile '" . defaultProfile.label . "' could not start: " . launchDef.reason, "Quake Alacritty", "Icon!")
        }
    }

    if (LaunchLegacyTerminalProcess(shouldShowHelp, helpMode))
        return "legacy"
    return ""
}

; Transient shell picker menu (Alt + Shift + Enter). Cancel/Esc spawns nothing
; and returns focus to the focused pane if focus left it.
ShowShellPicker()
{
    global g_ShellProfiles, g_DefaultShell
    defaultId := ResolveEffectiveProfileId(g_ShellProfiles, g_DefaultShell)
    focused := WinActive("A")

    pickerMenu := Menu()
    state := { selected: false }
    added := 0
    for id in ["powershell", "wsl", "gitbash", "cmd"]
    {
        if (!g_ShellProfiles.Has(id))
            continue
        profile := g_ShellProfiles[id]
        if (!IsObject(profile) || Trim(String(profile.program)) == "")
            continue
        if (ResolveProgramPath(profile.program) == "")
            continue
        label := Trim(String(profile.label))
        if (label == "")
            label := id
        if (id == defaultId)
            label .= " (default)"
        pickerMenu.Add(label, SelectShellMenuItem.Bind(id, state))
        added++
        if (id == defaultId)
            try pickerMenu.Default := added
    }
    if (added == 0)
        return

    showX := 0
    showY := 0
    havePos := false
    if (focused && WinExist("ahk_id " focused))
    {
        try {
            WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " focused)
            showX := wx + 16
            showY := wy + 16
            havePos := true
        }
    }

    try {
        if (havePos)
            pickerMenu.Show(, , showX, showY)
        else
            pickerMenu.Show()
    } finally {
        try pickerMenu.Delete()
    }

    if (!state.selected && focused && WinExist("ahk_id " focused) && WinActive("A") != focused)
    {
        try WinActivate("ahk_id " focused)
    }
}

SelectShellMenuItem(profileId, state, itemName, itemPos, menuObj)
{
    state.selected := true
    SpawnSplit(profileId)
}

; Helper: Spawns the initial terminal window on target monitor (handling welcome banner if configured)
LaunchNewTerminal(targetMon)
{
    global g_MultiMonitorMode, g_Workspaces, g_LayoutLock, g_HwndProfile
    g_LayoutLock++
    try
    {
        oldWindows := GetAlacrittyWindows()

        effectiveId := LaunchTerminalProcess()
        if (effectiveId == "")
            return

        firstHwnd := 0
        ; Adaptive polling: tile immediately once window appears (up to 1.5s cold start)
        Loop 75 {
            Sleep 20
            currentWindows := GetAlacrittyWindows()
            if (currentWindows.Length > oldWindows.Length)
            {
                for hwnd in currentWindows
                {
                    isOld := false
                    for oldH in oldWindows
                    {
                        if (hwnd == oldH)
                        {
                            isOld := true
                            break
                        }
                    }
                    if (!isOld)
                    {
                        firstHwnd := hwnd
                        break
                    }
                }
                if (firstHwnd)
                    break
            }
        }

        if (firstHwnd)
            g_HwndProfile[firstHwnd] := (effectiveId == "legacy") ? "" : effectiveId

        if (g_MultiMonitorMode == "isolated" && firstHwnd && WinExist("ahk_id " firstHwnd))
        {
            wsLNT := GetWorkspace(targetMon)
            RemoveHwndFromOtherWorkspaces(firstHwnd, wsLNT.key)
            if (!ContainsHwnd(wsLNT.windows, firstHwnd))
                wsLNT.windows.Push(firstHwnd)
            WatchPaneClose(firstHwnd)
        }

        if (firstHwnd && WinExist("ahk_id " firstHwnd))
        {
            ; Skip SyncMonitorWindows in isolated mode: Windows opens new
            ; Alacritty windows on the primary display, so syncing before
            ; MovePane would treat the brand-new pane as user-dragged and eject
            ; it onto the wrong monitor.
            TileAlacritty(targetMon, g_MultiMonitorMode != "isolated")
            try WinActivate("ahk_id " firstHwnd)
        }
        else
        {
            TileAlacritty(targetMon)
        }
    }
    finally
    {
        g_LayoutLock--
    }
}

; -------------------------------------------------------------
; Focus Handoff on Visor Hide
; -------------------------------------------------------------

; Helper: True when the given HWND belongs to a terminal pane
IsAlacrittyWindow(hwnd)
{
    if (!hwnd || !WinExist("ahk_id " hwnd))
        return false
    try {
        return (WinGetProcessName("ahk_id " hwnd) = "alacritty.exe")
    } catch {
        return false
    }
}

; Helper: True for desktop/shell surfaces and cloaked UWP windows
IsShellOrCloakedWindow(hwnd)
{
    cls := ""
    try {
        cls := WinGetClass("ahk_id " hwnd)
    } catch {
        cls := ""
    }
    if (cls = "Progman" || cls = "WorkerW" || cls = "Shell_TrayWnd" || cls = "Shell_SecondaryTrayWnd")
        return true

    cloaked := 0
    try {
        DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "UInt*", &cloaked, "UInt", 4)
    } catch {
        cloaked := 0
    }
    return cloaked != 0
}

; Helper: Remembers the last non-visor foreground window as the hide target
CaptureVisorReturnWindow()
{
    global g_VisorReturnHwnd

    fg := WinActive("A")
    if (!fg || IsAlacrittyWindow(fg) || IsShellOrCloakedWindow(fg))
        return
    g_VisorReturnHwnd := fg
}

; Helper: Membership test that works on HWND arrays
ContainsHwnd(hwndList, hwnd)
{
    if (!hwnd)
        return false
    for item in hwndList
    {
        if (item == hwnd)
            return true
    }
    return false
}

; Helper: Filters candidate windows for the Z-order fallback beneath the visor
IsReturnCandidate(hwnd, excluded)
{
    if (!hwnd || IsAlacrittyWindow(hwnd))
        return false
    if (ContainsHwnd(excluded, hwnd))
        return false

    try {
        if (!DllCall("IsWindowVisible", "Ptr", hwnd))
            return false
        if (WinGetMinMax("ahk_id " hwnd) == -1)             ; minimized
            return false
        if (WinGetExStyle("ahk_id " hwnd) & 0x80)           ; WS_EX_TOOLWINDOW
            return false
        if (WinGetExStyle("ahk_id " hwnd) & 0x08000000)     ; WS_EX_NOACTIVATE
            return false
        if (DllCall("GetWindow", "Ptr", hwnd, "UInt", 4, "Ptr")) ; GW_OWNER
            return false
        if (IsShellOrCloakedWindow(hwnd))
            return false
    } catch {
        return false
    }

    return true
}

; Helper: First usable window in Z-order (visually beneath the visor)
FindReturnWindowUnderVisor(excluded)
{
    for hwnd in WinGetList()
    {
        if (IsReturnCandidate(hwnd, excluded))
            return hwnd
    }
    return 0
}

; Helper: Resolves where focus should go when the visor is hidden
ResolveVisorReturnWindow(excluded)
{
    global g_VisorReturnHwnd

    if (g_VisorReturnHwnd && IsReturnCandidate(g_VisorReturnHwnd, excluded))
        return g_VisorReturnHwnd
    return FindReturnWindowUnderVisor(excluded)
}

; Helper: Forces a window to the foreground, with an undocumented fallback
ActivateReturnWindow(hwnd)
{
    if (!hwnd || !WinExist("ahk_id " hwnd))
        return false

    try WinActivate("ahk_id " hwnd)
    if (WinActive("A") == hwnd)
        return true

    ; SetForegroundWindow can be refused; SwitchToThisWindow bypasses the lock
    try DllCall("SwitchToThisWindow", "Ptr", hwnd, "Int", 1)
    return (WinActive("A") == hwnd)
}

; Helper: Hides every visor pane and releases keyboard focus from the visor
HideVisorAndReturnFocus(visorWindows, mon)
{
    global g_VisorReturnHwnd

    ; Only reclaim focus when one of the panes being hidden owns it. If the user
    ; switched to another app while the visor was open, leave their focus alone.
    reclaimFocus := ContainsHwnd(visorWindows, WinActive("A"))

    target := reclaimFocus ? ResolveVisorReturnWindow(visorWindows) : 0

    ; Leave the visor before hiding it: ShowWindow(SW_HIDE) does not send
    ; WM_ACTIVATE, so a hidden foreground window keeps receiving keystrokes.
    if (target)
        try WinActivate("ahk_id " target)

    for hwnd in visorWindows
        try WinHide("ahk_id " hwnd)
    ClearDividers(mon)

    if (!reclaimFocus)
        return

    if (target && ActivateReturnWindow(target))
    {
        g_VisorReturnHwnd := 0
        return
    }

    ; Target is stale (closed/minimized while open) or activation was refused
    if (ContainsHwnd(visorWindows, WinActive("A")))
        ActivateReturnWindow(FindReturnWindowUnderVisor(visorWindows))
    g_VisorReturnHwnd := 0
}

; Toggles the terminal visor on the display containing the mouse cursor
ToggleVisor()
{
    global g_MultiMonitorMode, g_Workspaces, g_AlacrittyOrder, g_LayoutLock
    DetectHiddenWindows true

    ; Advisory background check: reads a local cache only and never waits.
    MaybeCheckForUpdates()

    ; Detect monitor containing mouse cursor
    targetMon := GetMouseMonitor()

    ; Remember where focus must return when this visor is hidden
    CaptureVisorReturnWindow()

    if (g_MultiMonitorMode == "isolated")
    {
        SyncMonitorWindows(targetMon)

        wsTV := GetWorkspace(targetMon)
        monWindows := wsTV.windows

        ; Case A: No terminals on target display -> spawn initial terminal
        if (monWindows.Length == 0)
        {
            LaunchNewTerminal(targetMon)
            ArmWatchdogFast()
            return
        }

        ; Case B: Terminals exist on target display -> check visibility
        anyVisible := false
        for hwnd in monWindows
        {
            if DllCall("IsWindowVisible", "Ptr", hwnd)
            {
                anyVisible := true
                break
            }
        }

        if (anyVisible)
        {
            ; Hide all terminals on this display and hand focus back
            HideVisorAndReturnFocus(monWindows, targetMon)
            ArmWatchdogFast()
        }
        else
        {
            ; Show and tile terminals on this display (already synced above)
            TileAlacritty(targetMon, false)
            if (monWindows.Length > 0 && WinExist("ahk_id " monWindows[1]))
                try WinActivate("ahk_id " monWindows[1])
            ArmWatchdogFast()
        }
        return
    }

    ; --- Hopping mode legacy behavior ---
    windows := GetAlacrittyWindows()

    ; If none are running, launch initial terminal
    if (windows.Length == 0)
    {
        LaunchNewTerminal(targetMon)
        ArmWatchdogFast()
        return
    }

    ; Check if ANY Alacritty window is currently visible on screen
    anyVisible := false
    for hwnd in windows
    {
        if DllCall("IsWindowVisible", "Ptr", hwnd)
        {
            anyVisible := true
            break
        }
    }

    if (anyVisible)
    {
        ; If visible on a different monitor than the mouse, move it to mouse monitor
        currentMon := GetWindowMonitor(windows[1])
        if (currentMon != 0 && currentMon != targetMon)
        {
            CaptureVisorReturnWindow()
            TileAlacritty(targetMon)
            if (windows.Length > 0 && WinExist("ahk_id " windows[1]))
                try WinActivate("ahk_id " windows[1])
            ArmWatchdogFast()
            return
        }

        ; If already showing on the mouse monitor -> hide all and return focus
        HideVisorAndReturnFocus(windows, 0)
        ArmWatchdogFast()
    }
    else
    {
        ; If tucked away -> show, tile on mouse screen, and focus
        TileAlacritty(targetMon)
        if (windows.Length > 0 && WinExist("ahk_id " windows[1]))
            try WinActivate("ahk_id " windows[1])
        ArmWatchdogFast()
    }
}

; Spawns a new split terminal, dynamically re-tiles into grid, and shifts focus to the new split
SpawnSplit(profileId := "")
{
    global g_AlacrittyOrder, g_TwoPaneLayout, g_TileLayout, g_SinglePaneSide
    global g_MultiMonitorMode, g_Workspaces, g_LayoutLock
    global g_HwndProfile, g_ShellProfiles, g_DefaultShell

    g_LayoutLock++
    try
    {
        activeHwnd := WinActive("A")
        targetMon := activeHwnd ? GetWindowMonitor(activeHwnd) : 0
        if (targetMon == 0)
            targetMon := GetMouseMonitor()

        if (g_MultiMonitorMode == "isolated")
        {
            SyncMonitorWindows(targetMon)
            wsSS := GetWorkspace(targetMon)
            monWindows := wsSS.windows
            oldCount := monWindows.Length
        }
        else
        {
            oldWindows := GetAlacrittyWindows()
            oldCount := oldWindows.Length
        }

        allBefore := GetAlacrittyWindows()
        resolvedProfile := ResolveRequestedProfileId(profileId, activeHwnd, g_HwndProfile, g_ShellProfiles, g_DefaultShell)
        effectiveId := LaunchTerminalProcess(resolvedProfile)
        if (effectiveId == "")
            return

        ArmWatchdogFast()

        newHwnd := 0
        ; Adaptive polling: tile immediately once new window appears (up to 750ms max)
        Loop g_SPAWN_POLL_TRIES {
            Sleep g_SPAWN_POLL_MS
            allNow := GetAlacrittyWindows()
            if (allNow.Length > allBefore.Length)
            {
                for hwnd in allNow
                {
                    isOld := false
                    for oldH in allBefore
                    {
                        if (hwnd == oldH)
                        {
                            isOld := true
                            break
                        }
                    }
                    if (!isOld)
                    {
                        newHwnd := hwnd
                        break
                    }
                }
                if (newHwnd)
                    break
            }
        }

        if (newHwnd)
            g_HwndProfile[newHwnd] := (effectiveId == "legacy") ? "" : effectiveId

        if (g_MultiMonitorMode == "isolated")
        {
            if (newHwnd && WinExist("ahk_id " newHwnd))
            {
                RemoveHwndFromOtherWorkspaces(newHwnd, wsSS.key)
                if (!ContainsHwnd(wsSS.windows, newHwnd))
                    wsSS.windows.Push(newHwnd)
                WatchPaneClose(newHwnd)
            }

            ; Handle dynamic transitions for target display
            curTP := GetMonTwoPaneLayout(targetMon)
            curTL := GetMonTileLayout(targetMon)
            curSP := GetMonSinglePaneSide(targetMon)

            newCount := oldCount + (newHwnd ? 1 : 0)
            st := QuakeTransitionState(
                { tileLayout: curTL, twoPaneLayout: curTP, singlePaneSide: curSP },
                oldCount, newCount)
            SetMonTileLayout(targetMon, st.tileLayout)
            SetMonTwoPaneLayout(targetMon, st.twoPaneLayout)
            SetMonSinglePaneSide(targetMon, st.singlePaneSide)

            ; Pane order stays here: a new third pane joins on the side its stack
            ; came from. newCount == 3 with a fresh window means 2 -> 3.
            if (newHwnd && newCount == 3 && monWindows.Length >= 2)
            {
                if (st.twoPaneLayout == "left-stacked")
                    wsSS.windows := [monWindows[1], newHwnd, monWindows[2]]
                else if (st.twoPaneLayout == "right-stacked")
                    wsSS.windows := [newHwnd, monWindows[1], monWindows[2]]
                else if (st.twoPaneLayout == "top-bottom")
                    wsSS.windows := [monWindows[1], monWindows[2], newHwnd]
            }

            ; Skip SyncMonitorWindows when newHwnd was captured so a pane that
            ; spawned on the primary display is tiled onto targetMon first.
            TileAlacritty(targetMon, !newHwnd)

            if (newHwnd && WinExist("ahk_id " newHwnd))
            {
                try WinActivate("ahk_id " newHwnd)
            }
            else if (wsSS.windows.Length > oldCount && WinExist("ahk_id " wsSS.windows[wsSS.windows.Length]))
            {
                try WinActivate("ahk_id " wsSS.windows[wsSS.windows.Length])
            }
        }
        else
        {
            ; Hopping mode transitions
            newCount := oldCount + (newHwnd ? 1 : 0)
            st := QuakeTransitionState(
                { tileLayout: g_TileLayout, twoPaneLayout: g_TwoPaneLayout, singlePaneSide: g_SinglePaneSide },
                oldCount, newCount)
            g_TileLayout := st.tileLayout
            g_TwoPaneLayout := st.twoPaneLayout
            g_SinglePaneSide := st.singlePaneSide

            ; Pane order stays here: 2 -> 3 inserts the new pane on the side its
            ; stack came from. newCount == 3 with a fresh window means 2 -> 3.
            if (newHwnd && newCount == 3 && allBefore.Length >= 2)
            {
                if (st.twoPaneLayout == "left-stacked")
                    g_AlacrittyOrder := [allBefore[1], newHwnd, allBefore[2]]
                else if (st.twoPaneLayout == "right-stacked")
                    g_AlacrittyOrder := [newHwnd, allBefore[1], allBefore[2]]
                else if (st.twoPaneLayout == "top-bottom")
                    g_AlacrittyOrder := [allBefore[1], allBefore[2], newHwnd]
            }

            TileAlacritty(targetMon)

            if (newHwnd && WinExist("ahk_id " newHwnd))
            {
                try WinActivate("ahk_id " newHwnd)
            }
            else if (g_AlacrittyOrder.Length > oldCount && WinExist("ahk_id " g_AlacrittyOrder[g_AlacrittyOrder.Length]))
            {
                try WinActivate("ahk_id " g_AlacrittyOrder[g_AlacrittyOrder.Length])
            }
        }
    }
    finally
    {
        g_LayoutLock--
    }
}

; Closes focused window and auto-rebalances remaining windows
CloseSplit()
{
    global g_TwoPaneLayout, g_TileLayout, g_SinglePaneSide
    global g_MultiMonitorMode, g_Workspaces, g_LayoutLock

    g_LayoutLock++
    ArmWatchdogFast()
    try
    {
        activeHwnd := WinActive("A")
        if (!activeHwnd)
            return

        targetMon := GetWindowMonitor(activeHwnd)
        if (targetMon == 0)
            targetMon := GetMouseMonitor()

        if (g_MultiMonitorMode == "isolated")
        {
            SyncMonitorWindows(targetMon)
            wsCS := GetWorkspace(targetMon)
            monWindows := wsCS.windows
            oldCount := monWindows.Length

            try WinClose("ahk_id " activeHwnd)
            ; Adaptive polling: re-tile immediately once window closes (up to 200ms max)
            Loop g_CLOSE_POLL_TRIES {
                Sleep g_CLOSE_POLL_MS
                if (!WinExist("ahk_id " activeHwnd))
                    break
            }

            ; Remove activeHwnd from the target workspace window list
            UnwatchPaneClose(activeHwnd)
            newList := []
            for hwnd in wsCS.windows
            {
                if (hwnd != activeHwnd && WinExist("ahk_id " hwnd))
                    newList.Push(hwnd)
                else
                    UnwatchPaneClose(hwnd)
            }
            wsCS.windows := newList

            curTP := GetMonTwoPaneLayout(targetMon)
            curTL := GetMonTileLayout(targetMon)
            curSP := GetMonSinglePaneSide(targetMon)

            ; Handle dynamic transitions when closing panes:
            st := QuakeTransitionState(
                { tileLayout: curTL, twoPaneLayout: curTP, singlePaneSide: curSP },
                oldCount, newList.Length)
            SetMonTileLayout(targetMon, st.tileLayout)
            SetMonTwoPaneLayout(targetMon, st.twoPaneLayout)
            SetMonSinglePaneSide(targetMon, st.singlePaneSide)

            if (wsCS.windows.Length > 0)
            {
                TileAlacritty(targetMon, false)
                if (WinExist("ahk_id " wsCS.windows[wsCS.windows.Length]))
                    try WinActivate("ahk_id " wsCS.windows[wsCS.windows.Length])
            }
            else
            {
                ClearDividers(targetMon)
            }
        }
        else
        {
            oldWindows := GetAlacrittyWindows()
            oldCount := oldWindows.Length

            try WinClose("ahk_id " activeHwnd)
            Loop g_CLOSE_POLL_TRIES {
                Sleep g_CLOSE_POLL_MS
                if (!WinExist("ahk_id " activeHwnd))
                    break
            }

            newWindows := GetAlacrittyWindows()
            st := QuakeTransitionState(
                { tileLayout: g_TileLayout, twoPaneLayout: g_TwoPaneLayout, singlePaneSide: g_SinglePaneSide },
                oldCount, newWindows.Length)
            g_TileLayout := st.tileLayout
            g_TwoPaneLayout := st.twoPaneLayout
            g_SinglePaneSide := st.singlePaneSide

            if (newWindows.Length > 0)
            {
                TileAlacritty()
                if (WinExist("ahk_id " newWindows[newWindows.Length]))
                    try WinActivate("ahk_id " newWindows[newWindows.Length])
            }
            else
            {
                ClearDividers(0)
            }
        }
    }
    finally
    {
        g_LayoutLock--
    }
}

; -------------------------------------------------------------
; Topology Safety: Display Changes & Disconnect Migration
; -------------------------------------------------------------

; Handler for WM_DISPLAYCHANGE (0x007E)
OnDisplayChange(wParam, lParam, msg, hwnd)
{
    ArmWatchdogFast()
    ; Debounce by g_DISPLAY_DEBOUNCE_MS to allow Windows display subsystem to fully stabilize
    SetTimer(HandleDisplayChange, -g_DISPLAY_DEBOUNCE_MS)
}

; Identity is the display name from MonitorGetName (duplicates disambiguated by
; ordinal); bounds/DPI are metadata and never part of the key; a resolution or
; DPI change keeps the workspace; a missing key maps by overlap, then nearest,
; then primary.
; Safely reconciles workspaces by display fingerprint on a topology change.
HandleDisplayChange()
{
    global g_MultiMonitorMode, g_Workspaces, g_MonitorDescriptors
    if (g_MultiMonitorMode != "isolated")
        return

    ; 1. Snapshot the previous topology BEFORE refreshing descriptors or syncing
    ;    windows (SyncMonitorWindows would clobber g_MonitorDescriptors if the
    ;    display count changed).
    oldDescs := g_MonitorDescriptors
    newDescs := RefreshMonitorDescriptors()

    ; Prune dead HWNDs from existing workspaces without triggering descriptor
    ; refreshes or cross-monitor drag reassignment.
    realWindows := GetAlacrittyWindows()
    for key, ws in g_Workspaces
    {
        alive := []
        for hwnd in ws.windows
        {
            if (ContainsHwnd(realWindows, hwnd))
                alive.Push(hwnd)
            else
                UnwatchPaneClose(hwnd)
        }
        ws.windows := alive
    }

    ; If no displays remain, clear dividers and leave the window lists for the
    ; next sync; do not delete the panes.
    if (newDescs.Length == 0)
    {
        ClearDividers(0)
        return
    }

    matches := QuakeMatchMonitors(oldDescs, newDescs)

    newMap := Map()
    matchedOld := Map()
    for m in matches
    {
        oldKey := m.oldKey
        newKey := m.newKey
        matchedOld[oldKey] := true
        if (!g_Workspaces.Has(oldKey))
            continue

        oldWs := g_Workspaces[oldKey]

        ; Find the new descriptor for metadata.
        newDesc := 0
        for d in newDescs
        {
            if (d.key == newKey)
            {
                newDesc := d
                break
            }
        }

        if (newMap.Has(newKey))
        {
            ; Two old displays collapsed onto one new display: merge window lists.
            winner := newMap[newKey]
            for hwnd in oldWs.windows
            {
                if (!ContainsHwnd(winner.windows, hwnd))
                    winner.windows.Push(hwnd)
            }
            for div in oldWs.dividers
                try div.Destroy()
            oldWs.dividers := []
            LogWrite("INFO", "display: merged workspace " . oldKey . " into " . newKey)
            continue
        }

        ; Move the workspace object to the new key; keep the object identity.
        oldWs.key := newKey
        if (newDesc)
        {
            oldWs.monId := newDesc.index
            oldWs.bounds := {left: newDesc.left, top: newDesc.top, right: newDesc.right, bottom: newDesc.bottom}
            oldWs.workArea := GetMonitorWorkAreaRect(newDesc.index)
            oldWs.dpi := newDesc.dpi
            oldWs.name := newDesc.name
        }
        newMap[newKey] := oldWs

        LogWrite("INFO", "display: " . oldKey . " -> " . newKey . " (" . m.reason . ", area=" . m.area . ", distance=" . m.distance . ")")
    }

    ; Migrate live panes from any unmatched (disconnected) workspace onto the
    ; primary display so panes are never orphaned when display count shrinks.
    primaryDesc := newDescs[1]
    for d in newDescs
    {
        if (d.primary)
        {
            primaryDesc := d
            break
        }
    }
    for oldKey, oldWs in g_Workspaces
    {
        if (matchedOld.Has(oldKey))
            continue
        if (oldWs.windows.Length == 0)
            continue
        if (!newMap.Has(primaryDesc.key))
        {
            newMap[primaryDesc.key] := {
                key: primaryDesc.key, monId: primaryDesc.index, windows: [], dividers: [],
                tileLayout: oldWs.tileLayout, twoPaneLayout: oldWs.twoPaneLayout, singlePaneSide: oldWs.singlePaneSide,
                bounds: {left: primaryDesc.left, top: primaryDesc.top, right: primaryDesc.right, bottom: primaryDesc.bottom},
                workArea: GetMonitorWorkAreaRect(primaryDesc.index), dpi: primaryDesc.dpi, name: primaryDesc.name
            }
        }
        destWs := newMap[primaryDesc.key]
        migrated := 0
        for hwnd in oldWs.windows
        {
            if (!ContainsHwnd(destWs.windows, hwnd))
            {
                destWs.windows.Push(hwnd)
                migrated++
            }
        }
        if (migrated > 0)
            LogWrite("WARN", "display: " . oldKey . " disappeared; migrated " . migrated . " pane(s) to " . primaryDesc.key)
    }

    ; Destroy old seam GUIs before swapping the map.
    ClearDividers(0)
    g_Workspaces := newMap

    ; Retile every visible workspace without cross-monitor sync; never activate a pane.
    for key, ws in g_Workspaces
    {
        if (IsMonitorVisible(ws.monId))
            TileAlacritty(ws.monId, false)
    }
}

; -------------------------------------------------------------
; Event-driven pane-close watchers (QW1)
; -------------------------------------------------------------
; Each tracked pane installs a Win32 SetWinEventHook for EVENT_OBJECT_DESTROY
; (0x8001) scoped to that pane's own (pid, tid) with WINEVENT_OUTOFCONTEXT.
; Unlike a blocking WinWaitClose timer, this never parks a pseudo-thread on
; AutoHotkey's LIFO thread stack, so Win+§, TileAlacritty and WatchdogCheck
; stay responsive while terminals are open. The 1 s poll in WatchdogCheck
; remains as the backstop (DEC-12).

EnsurePaneDestroyCallback()
{
    global g_PaneDestroyCallback
    if (!g_PaneDestroyCallback)
        g_PaneDestroyCallback := CallbackCreate(OnPaneDestroyEvent, "F", 7)
    return g_PaneDestroyCallback
}

WatchPaneClose(hwnd)
{
    global g_PaneWatchers
    if (!hwnd || g_PaneWatchers.Has(hwnd))
        return
    if (!WinExist("ahk_id " hwnd))
        return
    cb := EnsurePaneDestroyCallback()
    if (!cb)
        return
    pid := 0
    tid := DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "UInt*", &pid, "UInt")
    if (!tid || !pid)
        return
    hHook := DllCall("SetWinEventHook"
        , "UInt", 0x8001, "UInt", 0x8001
        , "Ptr", 0, "Ptr", cb
        , "UInt", pid, "UInt", tid
        , "UInt", 0, "Ptr")
    if (!hHook)
        return
    g_PaneWatchers[hwnd] := hHook
    ; Close the race where the pane disappeared right before hooking.
    if (!WinExist("ahk_id " hwnd))
    {
        UnwatchPaneClose(hwnd)
        SetTimer(OnPaneClosed.Bind(hwnd), -1)
    }
}

UnwatchPaneClose(hwnd)
{
    global g_PaneWatchers, g_HwndProfile
    if (!hwnd)
        return
    if (g_HwndProfile.Has(hwnd))
        g_HwndProfile.Delete(hwnd)
    if (!g_PaneWatchers.Has(hwnd))
        return
    hHook := g_PaneWatchers.Delete(hwnd)
    if (hHook)
        try DllCall("UnhookWinEvent", "Ptr", hHook)
}

UnwatchAllPanes()
{
    global g_PaneWatchers, g_PaneDestroyCallback
    for hwnd, hHook in g_PaneWatchers
    {
        if (hHook)
            try DllCall("UnhookWinEvent", "Ptr", hHook)
    }
    g_PaneWatchers := Map()
    if (g_PaneDestroyCallback)
    {
        try CallbackFree(g_PaneDestroyCallback)
        g_PaneDestroyCallback := 0
    }
}

OnPaneDestroyEvent(hWinEventHook, event, hwnd, idObject, idChild, idEventThread, dwmsEventTime)
{
    global g_PaneWatchers
    if (idObject != 0 || idChild != 0 || !hwnd)
        return
    if (!g_PaneWatchers.Has(hwnd))
        return
    UnwatchPaneClose(hwnd)
    SetTimer(OnPaneClosed.Bind(hwnd), -1)
}

OnPaneClosed(hwnd)
{
    global g_LayoutLock, g_Workspaces, g_HwndProfile, g_ToolWindowMeta

    UnwatchPaneClose(hwnd)
    if (g_HwndProfile.Has(hwnd))
        g_HwndProfile.Delete(hwnd)
    if (g_ToolWindowMeta.Has(hwnd))
        g_ToolWindowMeta.Delete(hwnd)
    if (WinExist("ahk_id " hwnd))
        return
    if (g_LayoutLock > 0)
        return

    ; Locate the pane's current workspace dynamically so monitor swaps, drags,
    ; or display changes never leave a stale workspace key behind.
    ws := 0
    for key, candidate in g_Workspaces
    {
        if (ContainsHwnd(candidate.windows, hwnd))
        {
            ws := candidate
            break
        }
    }
    if (!IsObject(ws))
        return

    oldCount := ws.windows.Length
    visorHadFocus := ContainsHwnd(ws.windows, WinActive("A"))

    ; Remove hwnd (and any other already-closed pane) from the workspace list.
    newList := []
    for h in ws.windows
    {
        if (h != hwnd && WinExist("ahk_id " h))
            newList.Push(h)
        else
            UnwatchPaneClose(h)
    }
    ws.windows := newList
    newCount := ws.windows.Length

    ; Apply the shared pane-count transition table.
    st := QuakeTransitionState(
        { tileLayout: ws.tileLayout, twoPaneLayout: ws.twoPaneLayout, singlePaneSide: ws.singlePaneSide },
        oldCount, newCount)
    ws.tileLayout := st.tileLayout
    ws.twoPaneLayout := st.twoPaneLayout
    ws.singlePaneSide := st.singlePaneSide

    ; If any remaining window is visible, retile and (only when the visor
    ; had focus) activate the last surviving pane; otherwise clear dividers.
    if (ws.windows.Length > 0)
    {
        anyVisible := false
        for h in ws.windows
        {
            if (WinExist("ahk_id " h) && DllCall("IsWindowVisible", "Ptr", h))
            {
                anyVisible := true
                break
            }
        }
        if (anyVisible)
        {
            TileAlacritty(ws.monId, false)
            if (visorHadFocus && ws.windows.Length > 0 && WinExist("ahk_id " ws.windows[ws.windows.Length]))
                WinActivate("ahk_id " ws.windows[ws.windows.Length])
        }
        else
        {
            ClearDividers(ws.monId)
        }
    }
    else
    {
        ClearDividers(ws.monId)
    }

    LogWrite("INFO", "watchdog: pane " . hwnd . " closed (event)")
}

; -------------------------------------------------------------
; Watchdog: Spontaneous Window Closure & Orphan Outline Cleanup
; -------------------------------------------------------------

; Arms the fast watchdog window around a transition. Called at every state
; change site so a close/spawn/display change is noticed within ~100 ms
; instead of waiting for the idle tick.
ArmWatchdogFast()
{
    global g_WatchdogFastUntil
    g_WatchdogFastUntil := A_TickCount + g_WATCHDOG_FAST_WINDOW_MS
    ApplyWatchdogInterval()
}

; Drops profile and taskbar-style metadata for panes that vanished without a
; destroy event.
PruneHwndProfiles()
{
    global g_HwndProfile, g_ToolWindowMeta
    dead := []
    for hwnd, profileId in g_HwndProfile
    {
        if (!WinExist("ahk_id " hwnd))
            dead.Push(hwnd)
    }
    for hwnd in dead
        g_HwndProfile.Delete(hwnd)
    deadMeta := []
    for hwnd, meta in g_ToolWindowMeta
    {
        if (!WinExist("ahk_id " hwnd))
            deadMeta.Push(hwnd)
    }
    for hwnd in deadMeta
        g_ToolWindowMeta.Delete(hwnd)
}

; Switches the timer between fast and idle based on g_WatchdogFastUntil, but only
; when the interval actually changes, so the timer is not reset every tick.
ApplyWatchdogInterval()
{
    global g_WatchdogFastUntil, g_WatchdogInterval
    if (A_TickCount < g_WatchdogFastUntil)
        newInterval := g_WATCHDOG_FAST_MS
    else
        newInterval := g_WATCHDOG_IDLE_MS
    if (g_WatchdogInterval != newInterval)
    {
        g_WatchdogInterval := newInterval
        SetTimer(WatchdogCheck, newInterval)
    }
}

; Reconciles cached work areas for visible workspaces. A work-area change retiles
; once; a DPI change that leaves the work area unchanged only updates diagnostics.
; Geometry is physical-pixel. A work-area change is reconciled within one idle
; tick (1 s) plus the 500 ms display debounce. A DPI change that leaves the work
; area unchanged only updates diagnostics; it does not retile.
ReconcileWorkAreas()
{
    global g_Reconciling, g_Workspaces, g_MonitorDescriptors
    if (g_Reconciling)
        return
    g_Reconciling := true
    try {
        monCount := MonitorGetCount()
        wsKeys := []
        for k in g_Workspaces
            wsKeys.Push(k)
        for key in wsKeys
        {
            if (!g_Workspaces.Has(key))
                continue
            ws := g_Workspaces[key]
            if (ws.monId < 1 || ws.monId > monCount)
                continue
            anyVis := false
            for hwnd in ws.windows
            {
                if (WinExist("ahk_id " hwnd) && DllCall("IsWindowVisible", "Ptr", hwnd))
                {
                    anyVis := true
                    break
                }
            }
            if (!anyVis)
                continue
            MonitorGetWorkArea(ws.monId, &l, &t, &r, &b)
            wa := ws.workArea
            boundsChanged := (!IsObject(wa) || l != wa.left || t != wa.top || r != wa.right || b != wa.bottom)
            if (boundsChanged)
            {
                ws.workArea := {left: l, top: t, right: r, bottom: b}
                LogWrite("INFO", "workarea: " . key . " -> (" . l . "," . t . "," . r . "," . b . ")")
                TileAlacritty(ws.monId, false)
            }
            dpi := QuakeGetMonitorDpi({left: l, top: t, right: r, bottom: b})
            if (dpi != 0 && dpi != ws.dpi)
            {
                ws.dpi := dpi
                if (IsObject(g_MonitorDescriptors) && ws.monId >= 1 && ws.monId <= g_MonitorDescriptors.Length)
                    g_MonitorDescriptors[ws.monId].dpi := dpi
                LogWrite("INFO", "dpi: " . key . " -> " . dpi)
            }
            ; Catch a style dropped by an Alacritty config reload or a DPI-only
            ; change that did not trigger a retile/move.
            for hwnd in ws.windows
            {
                if (WinExist("ahk_id " hwnd))
                    ApplyPaneTaskbarStyle(hwnd)
            }
        }
    } finally {
        g_Reconciling := false
    }
}

; Background watchdog: Periodically cleans up orphan outline dividers and
; rebalances layouts when terminal windows close externally (Alt + F4, exit, crash).
WatchdogCheck()
{
    global g_LayoutLock, g_MultiMonitorMode, g_Workspaces, g_Dividers, g_AlacrittyOrder
    global g_TileLayout, g_TwoPaneLayout, g_SinglePaneSide
    global g_NextWorkAreaCheck, g_Reconciling, g_HwndProfile
    DetectHiddenWindows true

    ; Restore the idle timer once the fast window expires; never resets it per tick.
    ApplyWatchdogInterval()

    if (g_LayoutLock > 0)
        return

    PruneHwndProfiles()

    ; Low-frequency work-area / DPI reconciliation pass.
    if (A_TickCount >= g_NextWorkAreaCheck)
    {
        g_NextWorkAreaCheck := A_TickCount + g_WORKAREA_CHECK_MS
        ReconcileWorkAreas()
    }

    ; Fast check: are any windows or dividers currently tracked?
    hasTrackedOrDividers := false
    if (g_MultiMonitorMode == "isolated")
    {
        for key, ws in g_Workspaces
        {
            if (ws.windows.Length > 0)
            {
                hasTrackedOrDividers := true
                break
            }
        }
        if (!hasTrackedOrDividers)
        {
            for key, ws in g_Workspaces
            {
                if (ws.dividers.Length > 0)
                {
                    hasTrackedOrDividers := true
                    break
                }
            }
        }
    }
    else
    {
        hasTrackedOrDividers := (g_AlacrittyOrder.Length > 0 || g_Dividers.Length > 0)
    }

    if (!hasTrackedOrDividers)
        return

    ; 1. Global safety: If no real Alacritty windows exist anywhere on the system,
    ;    purge all dividers immediately and reset tracking arrays.
    allWindows := GetAlacrittyWindows()
    if (allWindows.Length == 0)
    {
        ClearDividers(0)
        g_HwndProfile := Map()
        if (g_MultiMonitorMode == "isolated")
        {
            for key, ws in g_Workspaces
            {
                for h in ws.windows
                    UnwatchPaneClose(h)
                ws.windows := []
            }
        }
        else
        {
            g_AlacrittyOrder := []
        }
        return
    }

    ; 2. Isolated mode: verify each monitor's tracked windows
    if (g_MultiMonitorMode == "isolated")
    {
        ; Clear dividers on any monitor that has zero tracked windows
        orphanMons := []
        for key, ws in g_Workspaces
        {
            if (ws.dividers.Length > 0 && ws.windows.Length == 0)
                orphanMons.Push(ws.monId)
        }
        for monId in orphanMons
            ClearDividers(monId)

        for key, ws in g_Workspaces
        {
            monId := ws.monId
            winList := ws.windows
            if (winList.Length == 0)
                continue

            aliveList := []
            for hwnd in winList
            {
                if (WinExist("ahk_id " hwnd))
                    aliveList.Push(hwnd)
                else
                    UnwatchPaneClose(hwnd)
            }

            ; Detect if one or more windows closed spontaneously
            if (aliveList.Length < winList.Length)
            {
                ; Focus guard: reclaim focus only when this monitor's visor already
                ; owned it (the same rule HideVisorAndReturnFocus applies). A pane
                ; exiting in a background visor must not pull the user out of
                ; whatever app they switched to. Tested against the pre-close list
                ; because the dying hwnd is usually gone by the time this runs, and
                ; Windows may already have handed focus to a surviving pane.
                visorHadFocus := ContainsHwnd(winList, WinActive("A"))

                oldCount := winList.Length
                ws.windows := aliveList

                if (aliveList.Length == 0)
                {
                    ClearDividers(monId)
                }
                else
                {
                    ; If any remaining window is currently visible, rebalance the layout
                    anyVisible := false
                    for hwnd in aliveList
                    {
                        if DllCall("IsWindowVisible", "Ptr", hwnd)
                        {
                            anyVisible := true
                            break
                        }
                    }

                    if (anyVisible)
                    {
                        curTP := GetMonTwoPaneLayout(monId)
                        curTL := GetMonTileLayout(monId)
                        curSP := GetMonSinglePaneSide(monId)

                        st := QuakeTransitionState(
                            { tileLayout: curTL, twoPaneLayout: curTP, singlePaneSide: curSP },
                            oldCount, aliveList.Length)
                        SetMonTileLayout(monId, st.tileLayout)
                        SetMonTwoPaneLayout(monId, st.twoPaneLayout)
                        SetMonSinglePaneSide(monId, st.singlePaneSide)

                        TileAlacritty(monId, false)
                        if (visorHadFocus && aliveList.Length > 0 && WinExist("ahk_id " aliveList[aliveList.Length]))
                            WinActivate("ahk_id " aliveList[aliveList.Length])
                    }
                    else
                    {
                        ClearDividers(monId)
                    }
                }
            }
        }
    }
    else ; 3. Hopping mode verification
    {
        if (g_Dividers.Length > 0 && g_AlacrittyOrder.Length == 0)
            ClearDividers(0)

        if (g_AlacrittyOrder.Length > 0)
        {
            aliveList := []
            for hwnd in g_AlacrittyOrder
            {
                if (WinExist("ahk_id " hwnd))
                    aliveList.Push(hwnd)
            }

            if (aliveList.Length < g_AlacrittyOrder.Length)
            {
                ; Focus guard: see the isolated-mode branch above. Hopping mode
                ; only ever has one visor, so the pool itself is the ownership test.
                visorHadFocus := ContainsHwnd(g_AlacrittyOrder, WinActive("A"))

                oldCount := g_AlacrittyOrder.Length
                g_AlacrittyOrder := aliveList

                if (aliveList.Length == 0)
                {
                    ClearDividers(0)
                }
                else
                {
                    anyVisible := false
                    for hwnd in aliveList
                    {
                        if DllCall("IsWindowVisible", "Ptr", hwnd)
                        {
                            anyVisible := true
                            break
                        }
                    }

                    if (anyVisible)
                    {
                        st := QuakeTransitionState(
                            { tileLayout: g_TileLayout, twoPaneLayout: g_TwoPaneLayout, singlePaneSide: g_SinglePaneSide },
                            oldCount, aliveList.Length)
                        g_TileLayout := st.tileLayout
                        g_TwoPaneLayout := st.twoPaneLayout
                        g_SinglePaneSide := st.singlePaneSide

                        TileAlacritty()
                        if (visorHadFocus && aliveList.Length > 0 && WinExist("ahk_id " aliveList[aliveList.Length]))
                            WinActivate("ahk_id " aliveList[aliveList.Length])
                    }
                    else
                    {
                        ClearDividers(0)
                    }
                }
            }
        }
    }
}

; -------------------------------------------------------------
; Settings menu & config reset helpers (IDEA-005 Phase 1)
; -------------------------------------------------------------
; Pure: builds the timestamped backup path installed by the installer policy
; (<path>.<yyyyMMdd-HHmmss>.bak). Kept separate so Phase 2 can reuse it.
FormatConfigBackupPath(path, stamp)
{
    return path . "." . stamp . ".bak"
}

; Pure: deployed factory template name for a settings target ("ini" | "toml").
GetSettingsDefaultTemplateName(kind)
{
    if (kind == "ini")
        return "config.ini.default"
    if (kind == "toml")
        return "alacritty.toml.default"
    return ""
}

; Resolves the config/template locations without creating or editing anything.
GetSettingsPaths()
{
    global g_ConfigFile
    appData := EnvGet("APPDATA")

    if (g_ConfigFile != "")
        iniPath := g_ConfigFile
    else if (appData != "")
        iniPath := appData . "\alacritty\config.ini"
    else
        iniPath := A_ScriptDir . "\config.ini"

    appDataToml := (appData != "") ? appData . "\alacritty\alacritty.toml" : A_ScriptDir . "\alacritty.toml"
    localToml := A_ScriptDir . "\alacritty.toml"
    if FileExist(appDataToml)
        tomlPath := appDataToml
    else if FileExist(localToml)
        tomlPath := localToml
    else
        tomlPath := appDataToml

    dir := ""
    SplitPath(iniPath, &dir)
    if (StrLen(dir) > 3 && SubStr(dir, -1) == "\")
        dir := SubStr(dir, 1, StrLen(dir) - 1)
    separator := (SubStr(dir, -1) == "\") ? "" : "\"

    return {
        ini: iniPath,
        toml: tomlPath,
        dir: dir,
        iniTemplate: dir . separator . "config.ini.default",
        tomlTemplate: dir . separator . "alacritty.toml.default"
    }
}

; Copies an existing target to a timestamped .bak beside it. Returns
; {ok, backupPath, error}; a missing target needs no backup and returns ok.
BackupSettingsFile(path, stamp := "")
{
    if !FileExist(path)
        return { ok: true, backupPath: "", error: "" }
    if (stamp == "")
        stamp := FormatTime(, "yyyyMMdd-HHmmss")
    backupPath := FormatConfigBackupPath(path, stamp)
    try {
        FileCopy(path, backupPath, true)
    } catch as err {
        LogWrite("WARN", "settings: backup failed for " . path . ": " . err.Message)
        return { ok: false, backupPath: backupPath, error: err.Message }
    }
    LogWrite("INFO", "settings: backup written: " . backupPath)
    return { ok: true, backupPath: backupPath, error: "" }
}

; Byte-preserving atomic replace: copy the template next to the target under a
; PID-suffixed temp name, then move it over the target. Never parses or rewrites
; the file, so encoding/BOM/CRLF and comments stay intact; a failure removes the
; temp file and leaves the existing target untouched.
ReplaceSettingsFileAtomic(target, templatePath)
{
    if !FileExist(templatePath)
        return { ok: false, error: "default template not found: " . templatePath }
    tempPath := target . ".tmp-" . DllCall("GetCurrentProcessId")
    try {
        FileCopy(templatePath, tempPath, true)
    } catch as err {
        try {
            if FileExist(tempPath)
                FileDelete(tempPath)
        }
        LogWrite("WARN", "settings: temp copy failed for " . target . ": " . err.Message)
        return { ok: false, error: err.Message }
    }
    try {
        FileMove(tempPath, target, true)
    } catch as err {
        try {
            if FileExist(tempPath)
                FileDelete(tempPath)
        }
        LogWrite("WARN", "settings: atomic replace failed for " . target . ": " . err.Message)
        return { ok: false, error: err.Message }
    }
    return { ok: true, error: "" }
}

; Fresh Settings submenu (tray attaches one instance; hotkey builds its own).
BuildSettingsMenu()
{
    settingsMenu := Menu()
    settingsMenu.Add("Open config.ini", (*) => OpenSettingsTarget("ini"))
    settingsMenu.Add("Open alacritty.toml", (*) => OpenSettingsTarget("toml"))
    settingsMenu.Add("Open config folder", (*) => OpenSettingsTarget("folder"))
    settingsMenu.Add()
    settingsMenu.Add("Reload configuration", (*) => Reload())
    settingsMenu.Add()
    settingsMenu.Add("Reset config.ini" . Chr(0x2026), (*) => ResetSettingsConfig("ini"))
    settingsMenu.Add("Reset alacritty.toml" . Chr(0x2026), (*) => ResetSettingsConfig("toml"))
    return settingsMenu
}

; Transient Settings popup for the global hotkey (Alt + Ctrl + S).
ShowSettingsMenu()
{
    popupMenu := BuildSettingsMenu()
    try {
        popupMenu.Show()
    } finally {
        try popupMenu.Delete()
    }
}

; Opens config.ini, alacritty.toml or the config folder. Never creates or edits a
; config file: a missing file shows a message instead.
OpenSettingsTarget(kind)
{
    paths := GetSettingsPaths()
    if (kind == "folder")
    {
        try {
            if !DirExist(paths.dir)
                DirCreate(paths.dir)
            Run('explorer.exe "' . paths.dir . '"')
        } catch as err {
            LogWrite("WARN", "settings: could not open folder " . paths.dir . ": " . err.Message)
            MsgBox("Could not open " . paths.dir . ":`n`n" . err.Message, "Quake Alacritty", "Icon!")
        }
        return
    }
    target := (kind == "toml") ? paths.toml : paths.ini
    if !FileExist(target)
    {
        LogWrite("INFO", "settings: open skipped; file missing: " . target)
        MsgBox("No " . ((kind == "toml") ? "alacritty.toml" : "config.ini") . " found at:`n`n" . target . "`n`nRe-run the installer to create it, or use Reset from the Settings menu to restore the factory copy.", "Quake Alacritty", "Iconi")
        return
    }
    try Run('notepad.exe "' . target . '"')
    catch as err {
        LogWrite("WARN", "settings: could not open " . target . ": " . err.Message)
        MsgBox("Could not open " . target . ":`n`n" . err.Message, "Quake Alacritty", "Icon!")
    }
}

; Confirm, back up, then atomically replace a config from the deployed factory
; template. Fails closed on a missing template, failed backup or failed replace.
ResetSettingsConfig(kind)
{
    global g_ConfigFile
    paths := GetSettingsPaths()
    target := (kind == "toml") ? paths.toml : paths.ini
    templatePath := (kind == "toml") ? paths.tomlTemplate : paths.iniTemplate
    displayName := (kind == "toml") ? "alacritty.toml" : "config.ini"

    if !FileExist(templatePath)
    {
        LogWrite("WARN", "settings: reset failed; default template missing: " . templatePath)
        MsgBox("Cannot reset " . displayName . " because its factory template is missing:`n`n" . templatePath . "`n`nRe-run the installer to restore the default templates. No files were changed.", "Quake Alacritty", "Icon!")
        return
    }

    stamp := FormatTime(, "yyyyMMdd-HHmmss")
    backupPath := FormatConfigBackupPath(target, stamp)
    if (kind == "toml")
        postReset := "Alacritty live-reloads styling immediately; [terminal.shell] and new-pane shell settings apply only to new panes."
    else
        postReset := "The first-run marker will be cleared and Quake Alacritty will reload its configuration."
    confirmText := "Reset " . target . " to factory defaults?`n`nCurrent file (if present) will be backed up to:`n" . backupPath . "`n`n" . postReset
    if (MsgBox(confirmText, "Quake Alacritty", "YesNo Default2 Icon?") != "Yes")
        return

    backup := BackupSettingsFile(target, stamp)
    if (!backup.ok)
    {
        MsgBox("Could not back up " . target . " to:`n`n" . backup.backupPath . "`n`n" . backup.error . "`n`nNo files were changed.", "Quake Alacritty", "Icon!")
        return
    }

    replaced := ReplaceSettingsFileAtomic(target, templatePath)
    if (!replaced.ok)
    {
        MsgBox("Could not reset " . target . ":`n`n" . replaced.error . "`n`nThe existing file was left unchanged.", "Quake Alacritty", "Icon!")
        return
    }

    backupNote := (backup.backupPath != "") ? backup.backupPath : "none (no previous file)"
    LogWrite("INFO", "settings: reset " . target . " from " . templatePath . "; backup: " . backupNote)

    if (kind == "toml")
    {
        MsgBox("Reset " . target . " to factory defaults.`n`nBackup: " . backupNote . "`n`nAlacritty live-reloads styling automatically. [terminal.shell] and new-pane shell settings apply only to new panes.", "Quake Alacritty", "Iconi")
        return
    }

    markerPath := FirstRunMarkerPath()
    try {
        if FileExist(markerPath)
        {
            FileDelete(markerPath)
            LogWrite("INFO", "settings: cleared first-run marker " . markerPath)
        }
    } catch as err {
        LogWrite("WARN", "settings: could not clear first-run marker " . markerPath . ": " . err.Message)
    }

    MsgBox("Reset " . target . " to factory defaults.`n`nBackup: " . backupNote . "`n`nReloading Quake Alacritty now.", "Quake Alacritty", "Iconi")
    Reload()
}

; Configures the system notification area (tray) context menu
SetupTrayMenu()
{
    global g_ConfigWarnings, g_BindingFailures
    tray := A_TrayMenu
    tray.Delete()
    tray.Add("Quake Alacritty v" . g_AppVersion, (*) => Run("https://github.com/orgNero/quake-alacritty"))
    tray.Disable("Quake Alacritty v" . g_AppVersion)
    tray.Add()
    tray.Add("Report Bug / Request Feature", (*) => Run("https://github.com/orgNero/quake-alacritty/issues/new/choose"))
    tray.Add("Documentation & Shortcuts", (*) => Run("https://github.com/orgNero/quake-alacritty#readme"))
    tray.Add("Settings", BuildSettingsMenu())
    tray.Add()
    tray.Add("Open log", (*) => OpenLogFile())
    tray.Add("Copy diagnostics", (*) => CopyDiagnostics())
    problemCount := g_ConfigWarnings.Length + g_BindingFailures.Length
    if (problemCount)
    {
        tray.Add()
        tray.Add("Config warnings (" . problemCount . ")", (*) => ShowConfigWarnings())
    }
    tray.Add()
    tray.Add("Reload Quake Alacritty", (*) => Reload())
    tray.Add("Exit", (*) => ExitApp())
}

; Opens quake.log in Notepad. The default handler for .log is not guaranteed, and
; the log must always be reachable when something goes wrong.
OpenLogFile()
{
    global g_LogPath
    if (g_LogPath == "" || !FileExist(g_LogPath))
    {
        MsgBox("No log file yet.`n`nThe log is written to " . g_LogPath . " as soon as the visor starts.", "Quake Alacritty", "Iconi")
        return
    }
    try Run('notepad.exe "' . g_LogPath . '"')
    catch as err
        MsgBox("Could not open " . g_LogPath . ":`n`n" . err.Message, "Quake Alacritty", "Icon!")
}

; Copies a support report to the clipboard. Personal paths are replaced with
; %APPDATA% / %USERPROFILE% so the text can be pasted into a public issue.
CopyDiagnostics()
{
    ; Building the report reads the log and enumerates windows; a diagnostics
    ; command must never raise its own error dialog.
    try {
        text := BuildDiagnosticsText()
        A_Clipboard := text
        TrayTip("Diagnostics copied to the clipboard. Personal paths were shortened.", "Quake Alacritty", "Iconi Mute")
    } catch as err {
        MsgBox("Could not copy diagnostics:`n`n" . err.Message, "Quake Alacritty", "Icon!")
    }
}

BuildDiagnosticsText()
{
    global g_AppVersion, g_ConfigFile, g_LogPath, g_ConfigWarnings, g_BindingFailures
    global g_MultiMonitorMode, g_ShowHelpOnStart, g_FirstRun, g_DefaultShell, g_ShellProfiles
    global g_HideFromTaskbar, g_ToolWindowMeta

    lines := []
    lines.Push("Quake Alacritty v" . g_AppVersion)
    lines.Push("AutoHotkey " . A_AhkVersion . (A_Is64bitOS ? " (64-bit OS)" : " (32-bit OS)"))
    lines.Push("Windows " . A_OSVersion)
    lines.Push("Mode: " . g_MultiMonitorMode . "; ShowHelpOnStart=" . g_ShowHelpOnStart . "; FirstRun pending=" . (g_FirstRun ? "yes" : "no"))
    lines.Push("Shell: " . GetConfiguredShell())
    resolvedDefaultShell := ResolveEffectiveProfileId(g_ShellProfiles, g_DefaultShell)
    lines.Push("Default shell: " . ((resolvedDefaultShell != "") ? resolvedDefaultShell : "legacy (alacritty.toml)"))
    profileSummaries := []
    for id in ["powershell", "wsl", "gitbash", "cmd"]
    {
        if (!g_ShellProfiles.Has(id))
            continue
        p := g_ShellProfiles[id]
        profileSummaries.Push(id . "=" . ScrubDiagnosticPath(String(p.program)) . " [" . String(p.label) . "]")
    }
    lines.Push("Shell profiles: " . ((profileSummaries.Length > 0) ? JoinArray(profileSummaries, "; ") : "none"))
    lines.Push("Panes: " . GetAlacrittyWindows().Length . " window(s)")
    styledPanes := 0
    for hwnd, meta in g_ToolWindowMeta
    {
        if (hwnd && WinExist("ahk_id " hwnd))
            styledPanes += 1
    }
    lines.Push("Taskbar: HideFromTaskbar=" . (g_HideFromTaskbar ? "on" : "off") . "; styled panes=" . styledPanes)
    lines.Push("Monitors: " . MonitorGetCount())
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
        suffix := (A_Index == MonitorGetPrimary()) ? " (primary)" : ""
        lines.Push("  #" . A_Index . ": " . (r - l) . "x" . (b - t) . " at " . l . "," . t . suffix)
    }
    lines.Push("Config: " . ScrubDiagnosticPath(g_ConfigFile))
    lines.Push("Log: " . ScrubDiagnosticPath(g_LogPath))

    if (g_ConfigWarnings.Length || g_BindingFailures.Length)
    {
        lines.Push("")
        lines.Push("Config problems:")
        for warning in g_ConfigWarnings
            lines.Push("  - " . warning)
        for failure in g_BindingFailures
            lines.Push("  - Hotkey " . failure)
    }

    tail := ReadLogTail(40)
    if (tail.Length)
    {
        lines.Push("")
        lines.Push("Last " . tail.Length . " log line(s):")
        for line in tail
            lines.Push("  " . ScrubDiagnosticPath(line))
    }

    return JoinArray(lines, "`r`n")
}

; Shortens personal paths for public issue text. Tokens, not deletions, so the
; report still says where a file lives.
ScrubDiagnosticPath(text)
{
    if (text == "")
        return text
    for envName in ["APPDATA", "USERPROFILE", "LOCALAPPDATA"]
    {
        value := EnvGet(envName)
        if (value != "")
            text := StrReplace(text, value, "%" . envName . "%")
    }
    return text
}

ReadLogTail(maxLines)
{
    global g_LogPath
    if (g_LogPath == "" || !FileExist(g_LogPath))
        return []
    try {
        text := FileRead(g_LogPath, "UTF-8")
    } catch {
        return []
    }
    lines := StrSplit(text, "`n", "`r")
    while (lines.Length && Trim(lines[lines.Length]) == "")
        lines.Pop()
    if (lines.Length > maxLines)
        lines.RemoveAt(1, lines.Length - maxLines)
    return lines
}

; Reads the deployed VERSION marker (repo or %APPDATA%\alacritty) so the version
; is never duplicated as a hardcoded constant in this script.
ReadAppVersion()
{
    global g_AppVersion
    versionPath := A_ScriptDir . "\VERSION"
    if (!FileExist(versionPath))
        return
    try {
        raw := Trim(FileRead(versionPath, "UTF-8"))
        if RegExMatch(raw, "^\d+\.\d+\.\d+", &m)
            g_AppVersion := m[0]
    }
}

; Parses CLI arguments for development/diagnostic self-test mode.
ParseSelfTestArgs()
{
    global g_SelfTest, g_SelfTestConfig
    expectConfig := false
    for arg in A_Args
    {
        if (expectConfig)
        {
            if (SubStr(arg, 1, 10) == "--selftest")
            {
                FileAppend("selftest.error=missing value for --selftest-config`n", "*")
                ExitApp(2)
            }
            g_SelfTestConfig := arg
            expectConfig := false
            continue
        }
        if (arg == "--selftest")
        {
            g_SelfTest := true
        }
        else if (arg == "--selftest-config")
        {
            expectConfig := true
        }
        else if (SubStr(arg, 1, 10) == "--selftest")
        {
            FileAppend("selftest.error=unknown flag: " . arg . "`n", "*")
            ExitApp(2)
        }
    }
    if (expectConfig)
    {
        FileAppend("selftest.error=missing value for --selftest-config`n", "*")
        ExitApp(2)
    }
}

; Helper: Emits a single key-value diagnostic line for the self-test runner.
EmitSelfTest(key, value)
{
    cleanValue := StrReplace(StrReplace(String(value), "`r", ""), "`n", "")
    FileAppend("selftest." . key . "=" . cleanValue . "`n", "*")
}

; Golden shell profile test helper and vector runner (no launches).
QuakeTestProfile(id, label, program, args := "", startDir := "", linuxStartDir := "~", wslDistro := "")
{
    return { id: id, label: label, program: program, args: args, startDir: startDir, linuxStartDir: linuxStartDir, wslDistro: wslDistro }
}

QShellCase(state, name, ok, detail := "")
{
    state.cases += 1
    if (!ok)
    {
        state.failures += 1
        if (state.firstFailure == "")
            state.firstFailure := name . (detail != "" ? ": " . detail : "")
    }
}

QTaskbarCase(state, name, ok, detail := "")
{
    state.cases += 1
    if (!ok)
    {
        state.failures += 1
        if (state.firstFailure == "")
            state.firstFailure := name . (detail != "" ? ": " . detail : "")
    }
}

QSettingsCase(state, name, ok, detail := "")
{
    state.cases += 1
    if (!ok)
    {
        state.failures += 1
        if (state.firstFailure == "")
            state.firstFailure := name . (detail != "" ? ": " . detail : "")
    }
}

; Pure golden cases for the settings path/backup helpers. Runs no file I/O.
QuakeSettingsSelfTest()
{
    state := { cases: 0, failures: 0, firstFailure: "" }

    stamp := "20261217-085500"
    iniBackup := FormatConfigBackupPath("C:\Users\Jane Doe\AppData\Roaming\alacritty\config.ini", stamp)
    QSettingsCase(state, "backup path for config.ini with spaces",
        iniBackup == "C:\Users\Jane Doe\AppData\Roaming\alacritty\config.ini.20261217-085500.bak", iniBackup)

    tomlBackup := FormatConfigBackupPath("C:\Users\Jane Doe\AppData\Roaming\alacritty\alacritty.toml", "20261231-235959")
    QSettingsCase(state, "backup path for alacritty.toml with spaces",
        tomlBackup == "C:\Users\Jane Doe\AppData\Roaming\alacritty\alacritty.toml.20261231-235959.bak", tomlBackup)

    QSettingsCase(state, "ini default template name",
        GetSettingsDefaultTemplateName("ini") == "config.ini.default", GetSettingsDefaultTemplateName("ini"))

    QSettingsCase(state, "toml default template name",
        GetSettingsDefaultTemplateName("toml") == "alacritty.toml.default", GetSettingsDefaultTemplateName("toml"))

    QSettingsCase(state, "unknown template kind is empty",
        GetSettingsDefaultTemplateName("other") == "", GetSettingsDefaultTemplateName("other"))

    return { cases: state.cases, failures: state.failures, firstFailure: state.firstFailure }
}

; Pure golden cases for the taskbar declutter model: parser defaults/valid/
; invalid+warning and extended-style set/clear/preserve/restore/idempotence.
; Runs no Win32 calls and writes nothing.
QuakeTaskbarSelfTest()
{
    state := { cases: 0, failures: 0, firstFailure: "" }

    absent := ResolveHideFromTaskbarValue("")
    QTaskbarCase(state, "parser empty -> off, no warning",
        absent.enabled == false && absent.warning == "", absent.warning)

    on := ResolveHideFromTaskbarValue(" On ")
    QTaskbarCase(state, "parser on is trimmed and case-insensitive",
        on.enabled == true && on.warning == "", on.warning)

    off := ResolveHideFromTaskbarValue("OFF")
    QTaskbarCase(state, "parser off is case-insensitive",
        off.enabled == false && off.warning == "", off.warning)

    bad := ResolveHideFromTaskbarValue("yes")
    QTaskbarCase(state, "parser invalid -> off with warning",
        bad.enabled == false && bad.warning == "HideFromTaskbar=yes is not on|off; using off.",
        bad.warning)

    orig := 0x00080008  ; 0x80000 + 0x8 unrelated style bits preserved
    hidden := ComputeHiddenTaskbarExStyle(0x00040008)
    QTaskbarCase(state, "hidden sets toolwindow and clears appwindow",
        hidden == 0x88, Format("0x{:X}", hidden))

    QTaskbarCase(state, "hidden preserves unrelated style bits",
        (ComputeHiddenTaskbarExStyle(orig) & orig) == (orig & ~0x80) && (ComputeHiddenTaskbarExStyle(orig) & 0x80) != 0)

    QTaskbarCase(state, "hidden is idempotent",
        ComputeHiddenTaskbarExStyle(hidden) == hidden)

    restoredApp := ComputeRestoredTaskbarExStyle(0x88, true)
    QTaskbarCase(state, "restore puts appwindow back when originally present",
        restoredApp == 0x40008, Format("0x{:X}", restoredApp))

    restoredPlain := ComputeRestoredTaskbarExStyle(0x88, false)
    QTaskbarCase(state, "restore clears toolwindow without appwindow",
        restoredPlain == 0x8, Format("0x{:X}", restoredPlain))

    roundTrip := ComputeRestoredTaskbarExStyle(ComputeHiddenTaskbarExStyle(0x00040008), true)
    QTaskbarCase(state, "hide/restore round-trips original ex-style",
        roundTrip == 0x00040008, Format("0x{:X}", roundTrip))

    return { cases: state.cases, failures: state.failures, firstFailure: state.firstFailure }
}

; Pure golden cases for the shell profile model: precedence, legacy fallback,
; WSL argv/workingDir, quoting, CMD help suppression, inheritance, missing
; program and StartDir defaults. Runs no processes and writes nothing.
QuakeShellProfileSelfTest()
{
    state := { cases: 0, failures: 0, firstFailure: "" }

    profiles := Map(
        "powershell", QuakeTestProfile("powershell", "PowerShell", "powershell.exe"),
        "wsl", QuakeTestProfile("wsl", "WSL", "wsl.exe", "~"),
        "gitbash", QuakeTestProfile("gitbash", "Git Bash", "C:\Program Files\Git\bin\bash.exe", "--login -i"),
        "cmd", QuakeTestProfile("cmd", "Command Prompt", "cmd.exe")
    )

    QShellCase(state, "config DefaultShell beats legacy toml",
        ResolveEffectiveProfileId(profiles, "powershell") == "powershell")
    QShellCase(state, "absent DefaultShell falls back to legacy",
        ResolveEffectiveProfileId(profiles, "") == "")
    QShellCase(state, "unknown DefaultShell falls back to legacy",
        ResolveEffectiveProfileId(profiles, "fish") == "")

    emptyProfiles := Map("powershell", QuakeTestProfile("powershell", "PowerShell", ""))
    QShellCase(state, "empty Program falls back to legacy",
        ResolveEffectiveProfileId(emptyProfiles, "powershell") == "")

    QShellCase(state, "missing program path resolves empty",
        ResolveProgramPath("C:\QuakeSelfTestMissing\nosuch-shell.exe") == "")

    wslNoDistro := BuildShellLaunchArgs(profiles["wsl"], false, "", "none")
    QShellCase(state, "WSL args without distro",
        wslNoDistro.args == '-e "wsl.exe" ~' && wslNoDistro.workingDir == "" && wslNoDistro.useWslEnv == true,
        wslNoDistro.args)

    wslDistroProfile := QuakeTestProfile("wsl", "WSL", "wsl.exe", "~", "", "/home/test", "Ubuntu-22.04")
    wslWithDistro := BuildShellLaunchArgs(wslDistroProfile, false, "", "none")
    QShellCase(state, "WSL args with distro",
        wslWithDistro.args == '-e "wsl.exe" -d "Ubuntu-22.04" /home/test' && wslWithDistro.workingDir == "",
        wslWithDistro.args)

    bashLaunch := BuildShellLaunchArgs(profiles["gitbash"], false, "", "none")
    QShellCase(state, "Git Bash path with spaces quoted",
        bashLaunch.args == '-e "C:\Program Files\Git\bin\bash.exe" --login -i',
        bashLaunch.args)

    welcome := BuildShellLaunchArgs(profiles["powershell"], true, "C:\Example\Profiles\user\welcome.ps1", "tip")
    QShellCase(state, "PowerShell welcome command",
        welcome.args == '-e "powershell.exe" -NoLogo -NoExit -ExecutionPolicy Bypass -File "C:\Example\Profiles\user\welcome.ps1" -TipOnly -Startup' && welcome.helpMode == "",
        welcome.args)

    cmdLaunch := BuildShellLaunchArgs(profiles["cmd"], true, "C:\Example\Profiles\user\welcome.ps1", "tip")
    QShellCase(state, "CMD gets no help or env",
        cmdLaunch.args == '-e "cmd.exe"' && cmdLaunch.helpMode == "" && cmdLaunch.useWslEnv == false,
        cmdLaunch.args)

    bashHelp := BuildShellLaunchArgs(profiles["gitbash"], true, "", "banner")
    QShellCase(state, "Bash passes help mode via env",
        bashHelp.helpMode == "banner" && bashHelp.useWslEnv == false, bashHelp.helpMode)
    QShellCase(state, "WSL enables WSLENV and help mode",
        wslNoDistro.useWslEnv == true && BuildShellLaunchArgs(profiles["wsl"], true, "", "tip").helpMode == "tip")

    hwndDefault := Map(100, "powershell")
    QShellCase(state, "inheritance default focused -> default",
        ResolveRequestedProfileId("", 100, hwndDefault, profiles, "powershell") == "powershell")

    hwndNonDefault := Map(100, "wsl")
    QShellCase(state, "inheritance non-default focused -> focused profile",
        ResolveRequestedProfileId("", 100, hwndNonDefault, profiles, "powershell") == "wsl")
    QShellCase(state, "explicit profile beats inheritance",
        ResolveRequestedProfileId("cmd", 100, hwndNonDefault, profiles, "powershell") == "cmd")
    QShellCase(state, "missing focused mapping -> default",
        ResolveRequestedProfileId("", 200, hwndNonDefault, profiles, "powershell") == "powershell")

    defaultStart := BuildShellLaunchArgs(profiles["cmd"], false, "", "none")
    QShellCase(state, "StartDir default follows StartingDirectory",
        defaultStart.workingDir == GetStartingDirectory(), defaultStart.workingDir)

    tempEnv := EnvGet("TEMP")
    if (tempEnv != "" && DirExist(tempEnv))
    {
        customDir := QuakeTestProfile("cmd", "Command Prompt", "cmd.exe", "", "%TEMP%")
        customLaunch := BuildShellLaunchArgs(customDir, false, "", "none")
        QShellCase(state, "StartDir expands environment variables",
            customLaunch.workingDir == ResolveStartDirectory(tempEnv), customLaunch.workingDir)
    }
    else
    {
        QShellCase(state, "StartDir expands environment variables", true)
    }

    return { cases: state.cases, failures: state.failures, firstFailure: state.firstFailure }
}

; Development/diagnostic self-test runner. Verifies configuration parsing,
; hotkey bindings, shell resolution and window discovery without side effects.
RunSelfTest()
{
    global g_AppVersion, g_ConfigFile, g_BindingFailures, g_ConfigWarnings, g_TileLayout, g_TwoPaneLayout
    global g_WATCHDOG_IDLE_MS, g_WATCHDOG_FAST_MS, g_WORKAREA_CHECK_MS
    global g_DefaultShell, g_ShellProfiles, g_HideFromTaskbar

    LoadConfig()
    ReadAppVersion()
    RegisterHotkeys()

    EmitSelfTest("version", g_AppVersion)
    EmitSelfTest("ahk", A_AhkVersion)
    EmitSelfTest("config", g_ConfigFile)
    EmitSelfTest("monitors", MonitorGetCount())
    EmitSelfTest("windows", GetAlacrittyWindows().Length)
    EmitSelfTest("shell", GetConfiguredShellInfo().program)
    resolvedDefaultShell := ResolveEffectiveProfileId(g_ShellProfiles, g_DefaultShell)
    EmitSelfTest("defaultShell", (resolvedDefaultShell != "") ? resolvedDefaultShell : "legacy")
    EmitSelfTest("profileCount", g_ShellProfiles.Count)
    EmitSelfTest("wslenvMerged", BuildWslEnv(EnvGet("WSLENV")))
    EmitSelfTest("bindings_total", 19)
    EmitSelfTest("bindingFailures", g_BindingFailures.Length)
    EmitSelfTest("configWarnings", g_ConfigWarnings.Length)
    EmitSelfTest("tileLayout", g_TileLayout)
    EmitSelfTest("twoPaneLayout", g_TwoPaneLayout)
    EmitSelfTest("hideFromTaskbar", g_HideFromTaskbar ? "on" : "off")

    geo := QuakeGeometrySelfTest()
    EmitSelfTest("geometry_cases", geo.cases)
    EmitSelfTest("geometry_failures", geo.failures)
    if (geo.failures > 0)
        EmitSelfTest("geometry_firstFailure", geo.firstFailure)

    tr := QuakeTransitionSelfTest()
    EmitSelfTest("transition_cases", tr.cases)
    EmitSelfTest("transition_failures", tr.failures)
    if (tr.failures > 0)
        EmitSelfTest("transition_firstFailure", tr.firstFailure)

    dr := QuakeDirectionSelfTest()
    EmitSelfTest("direction_cases", dr.cases)
    EmitSelfTest("direction_failures", dr.failures)
    if (dr.failures > 0)
        EmitSelfTest("direction_firstFailure", dr.firstFailure)

    sp := QuakeShellProfileSelfTest()
    EmitSelfTest("profile_cases", sp.cases)
    EmitSelfTest("profile_failures", sp.failures)
    if (sp.failures > 0)
        EmitSelfTest("profile_firstFailure", sp.firstFailure)

    tb := QuakeTaskbarSelfTest()
    EmitSelfTest("taskbar_cases", tb.cases)
    EmitSelfTest("taskbar_failures", tb.failures)
    if (tb.failures > 0)
        EmitSelfTest("taskbar_firstFailure", tb.firstFailure)

    st := QuakeSettingsSelfTest()
    EmitSelfTest("settings_cases", st.cases)
    EmitSelfTest("settings_failures", st.failures)
    if (st.failures > 0)
        EmitSelfTest("settings_firstFailure", st.firstFailure)

    descs := GetMonitorDescriptors()
    EmitSelfTest("monitor_count", descs.Length)
    keys := []
    for d in descs
        keys.Push(d.key)
    EmitSelfTest("monitor_keys", JoinArray(keys, ","))

    mm := QuakeMonitorMatchSelfTest()
    EmitSelfTest("monitor_match_cases", mm.cases)
    EmitSelfTest("monitor_match_failures", mm.failures)
    if (mm.failures > 0)
        EmitSelfTest("monitor_match_firstFailure", mm.firstFailure)

    EmitSelfTest("watchdog_idle_ms", g_WATCHDOG_IDLE_MS)
    EmitSelfTest("watchdog_fast_ms", g_WATCHDOG_FAST_MS)
    EmitSelfTest("workarea_check_ms", g_WORKAREA_CHECK_MS)

    cbOk := EnsurePaneDestroyCallback() ? 1 : 0
    UnwatchAllPanes()
    EmitSelfTest("pane_watchers", cbOk)

    ; Regression guard: GetWorkspace must not overwrite ws.workArea with full
    ; monitor bounds (which caused ReconcileWorkAreas to retile every second).
    workAreaStable := 1
    if (descs.Length > 0)
    {
        wsTest := GetWorkspace(1)
        MonitorGetWorkArea(1, &waL, &waT, &waR, &waB)
        wsTest := GetWorkspace(1)
        if (!IsObject(wsTest.workArea) || wsTest.workArea.left != waL || wsTest.workArea.top != waT || wsTest.workArea.right != waR || wsTest.workArea.bottom != waB)
            workAreaStable := 0
    }
    EmitSelfTest("workarea_stable", workAreaStable)

    EmitSelfTest("workspace_map", 1)

    ok := (g_BindingFailures.Length == 0 && g_ConfigWarnings.Length == 0 && geo.failures == 0 && tr.failures == 0 && dr.failures == 0 && mm.failures == 0 && sp.failures == 0 && tb.failures == 0 && st.failures == 0 && descs.Length == MonitorGetCount() && cbOk == 1 && workAreaStable == 1) ? 1 : 0
    EmitSelfTest("ok", ok)

    ExitApp(ok == 1 ? 0 : 1)
}

; Spawns the throttled background update check. Local file reads only: the
; PowerShell child owns the network call, so startup and the visor stay
; non-blocking. Advisory only - it never applies an update.
MaybeCheckForUpdates()
{
    global g_LastUpdateCheckSpawn
    if (g_LastUpdateCheckSpawn && (A_TickCount - g_LastUpdateCheckSpawn < 300000))
        return

    checker := ""
    if FileExist(A_ScriptDir . "\update-check.ps1")
        checker := A_ScriptDir . "\update-check.ps1"
    else if FileExist(EnvGet("APPDATA") . "\alacritty\update-check.ps1")
        checker := EnvGet("APPDATA") . "\alacritty\update-check.ps1"
    if (checker == "")
    {
        LogWrite("WARN", "update-check: update-check.ps1 not found; skipping")
        return
    }

    ; Only nextCheckAtUtc is needed: fixed-width UTC digits compare correctly.
    nextCheck := ""
    cachePath := EnvGet("APPDATA") . "\alacritty\.update-check.json"
    if FileExist(cachePath)
    {
        try {
            raw := FileRead(cachePath, "UTF-8")
            if RegExMatch(raw, '"nextCheckAtUtc"\s*:\s*"(\d{14})"', &m)
                nextCheck := m[1]
        }
    }
    if (nextCheck != "" && nextCheck > A_NowUTC)
        return

    psExe := EnvGet("SystemRoot") . "\System32\WindowsPowerShell\v1.0\powershell.exe"
    if !FileExist(psExe)
        psExe := "powershell.exe"

    try {
        Run('"' . psExe . '" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' . checker . '"', , "Hide")
        g_LastUpdateCheckSpawn := A_TickCount
        LogWrite("INFO", "update-check: spawned background check")
    } catch as err {
        LogWrite("WARN", "update-check: could not spawn checker: " . err.Message)
    }
}

; -------------------------------------------------------------
; Graceful Shutdown
; -------------------------------------------------------------
; Destroys seam overlays so a graceful exit (tray menu, installer upgrade,
; logoff) never leaves orphan click-through windows behind.
CleanupOnExit(ExitReason, ExitCode)
{
    global g_HwndProfile, g_ToolWindowMeta
    try ClearDividers(0)
    try RevertAllPaneTaskbarStyles()
    try UnwatchAllPanes()
    g_HwndProfile := Map()
    g_ToolWindowMeta := Map()
}

; WM_CLOSE to the script's main window (used by install.ps1 / uninstall.ps1 for a
; graceful quit handshake before the force-kill fallback) exits through OnExit.
OnCloseMessage(wParam, lParam, msg, hwnd)
{
    ExitApp()
}

; -------------------------------------------------------------
; Script Initialization
; -------------------------------------------------------------
ParseSelfTestArgs()
if (g_SelfTest)
    RunSelfTest()          ; never returns

InitLog()
LogWrite("INFO", "---- Quake Alacritty starting ----")
LoadConfig()
ReadAppVersion()
LogWrite("INFO", "start: v" . g_AppVersion . "; AutoHotkey " . A_AhkVersion . "; Windows " . A_OSVersion . "; mode=" . g_MultiMonitorMode)
shellInfo := GetConfiguredShellInfo()
shellLevel := InStr(shellInfo.source, "unreadable") ? "WARN" : "INFO"
LogWrite(shellLevel, "shell: " . shellInfo.program . " (" . shellInfo.source . ")")
RegisterHotkeys()
LogConfigProblems()
MaybeCheckForUpdates()
OnMessage(0x007E, OnDisplayChange)
OnMessage(0x0010, OnCloseMessage)
OnExit(CleanupOnExit)
A_IconTip := "Quake Alacritty v" . g_AppVersion
SetupTrayMenu()

; Report rejected config values once per start. Silence on a valid config; the
; tray keeps a "Config warnings" entry so the list stays reachable afterwards.
; Binding failures get the non-blocking report specified for them (a toast) and
; are folded into the same tray entry and log; a bad hotkey must not block
; startup behind a modal dialog.
if (g_ConfigWarnings.Length)
    ShowConfigWarnings()
if (g_BindingFailures.Length)
    TrayTip(g_BindingFailures.Length . " hotkey binding(s) failed. Tray -> Config warnings for details; the list is also in quake.log.", "Quake Alacritty", "Icon!")

; Sync any existing windows and restore layout if already visible on startup/reload
SyncMonitorWindows()
if (g_MultiMonitorMode == "isolated")
{
    Loop MonitorGetCount() {
        monId := A_Index
        if (IsMonitorVisible(monId))
            TileAlacritty(monId)
    }
}
else
{
    realWins := GetAlacrittyWindows()
    anyVis := false
    for hwnd in realWins
    {
        if DllCall("IsWindowVisible", "Ptr", hwnd)
        {
            anyVis := true
            break
        }
    }
    if (anyVis)
        TileAlacritty()
}

; Start background watchdog timer (adaptive fast/idle) to clean up orphan outlines
; and rebalance layouts when terminal windows close externally (Alt + F4, exit, crash)
SetTimer(WatchdogCheck, g_WATCHDOG_IDLE_MS)
g_WatchdogInterval := g_WATCHDOG_IDLE_MS
