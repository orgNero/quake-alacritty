# ⚡ Quake Alacritty Terminal

A sleek, macOS/i3-style drop-down ("visor") terminal setup for **Windows 11** (primary) and **Windows 10 1809+** (best-effort) built with **Alacritty** and **AutoHotkey v2**.

Features mouse-aware multi-monitor detection, dynamic 2×2 quad grid tiling, translucent opacity, and pixel-accurate click-through cyan seam dividers, re-tiled when the work area changes.

[![GitHub Issues](https://img.shields.io/github/issues/orgNero/quake-alacritty?color=38bdf8)](https://github.com/orgNero/quake-alacritty/issues)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## 🚀 Key Features

* **Independent Per-Monitor Terminal Workspaces (`Win + §`):**
  * **Isolated Workspaces (`MultiMonitorMode=isolated`, Default):** Each physical monitor maintains its own independent terminal workspace, layout orientation, and seam dividers. Summoning or dismissing the visor on one screen never disturbs or flickers terminals running on another display.
  * **Hopping Mode (`MultiMonitorMode=hopping`):** Prefer a single floating visor? Switch mode to `hopping` in `config.ini` to let a single terminal pool travel between displays to follow your mouse.
  * **Display Topology Safety:** Workspaces are keyed by the display name (a monitor fingerprint), not its ordinal, so a reorder or a resolution change keeps a workspace on the same physical monitor. When a display disappears, its panes migrate to the surviving monitor with the largest overlap, then the nearest centre, then the primary display; two identical monitors can be ambiguous, the fallback is deterministic, and `quake.log` records `display: <old> -> <new>` with the reason.
  * **Cross-Monitor Visor Migration (`Alt + Ctrl + Left / Right`):** Seamlessly relocate or swap your active visor workspace between physical monitors without killing running sessions. Automatically handles spatial left-to-right monitor sorting, work area dimensions, and click-through cyan seam overlays across mixed-DPI displays.
* **Focus-Aware Dismissal (`Win + §`):** Hiding the visor hands keyboard focus back to the window you were using before summoning it, so typing never stays bound to the now-hidden terminal.
* **Smart Dynamic Multi-Pane Tiling (`Alt + Enter`, `Alt + L`):**
  * **1 Terminal:** Top visor (100% width, 40% height) or side half-screen column (50% width, 100% height).
  * **2 Terminals:** 5 flexible modes cycled live via `Alt + L`:
    * `side-by-side-visor`: Top row side-by-side (50% / 50% width, 40% visor height).
    * `side-by-side-full`: 2 full-height columns (50% / 50% width, 100% height).
    * `top-bottom`: 2 full-width rows (100% width, 50% / 50% height horizontal split).
    * `left-stacked`: 2 vertically stacked panes on the Left half (50% width each), keeping the Right half open for background desktop apps.
    * `right-stacked`: 2 vertically stacked panes on the Right half (50% width each), keeping the Left half open for background desktop apps.
  * **3 Terminals:** 4 cardinal master orientations configured in `config.ini` and cycled via `Alt + L`:
    * `bottom`: 2 top panes (50% each), 1 bottom master pane (100% width).
    * `top`: 1 top master pane (100% width), 2 bottom panes (50% each).
    * `left`: 1 left master pane (100% height), 2 right stacked panes (50% height each).
    * `right`: 2 left stacked panes (50% height each), 1 right master pane (100% height).
  * **4 Terminals:** Clean 2×2 quad grid (50% width & 50% height each, cyan cross seams).
  * **5+ Terminals:** No cap and no error. The top row gets `ceil(n/2)` equal columns and the bottom row takes the remainder, so 5 panes are 3 top / 2 bottom and 7 are 4 / 3. Panes get narrow rather than spilling off-screen; close a few and the layout re-balances back to the 4-pane grid.
  * **Mixed-Shell Parallel Panes (`Alt + Enter`, `Alt + Shift + Enter`):** Each pane launches its own shell profile from `config.ini` (`powershell`, `wsl`, `gitbash`, `cmd`) through `alacritty.exe -e`. The picker chooses a profile for a new split; `Alt + Enter` inherits the focused pane's non-default profile, otherwise uses the default. A broken profile logs a warning, shows a non-blocking toast and falls back to the default profile (or the legacy shell).
* **Adjacent Cyan Dividers:** 
  * Only borders between neighboring terminals are colored (outer screen edges and desktop boundaries remain completely clean and borderless).
  * Rendered as click-through overlay bars (`+E0x20` / `WS_EX_TRANSPARENT`), so mouse selections pass directly into the terminal without interference.
  * Coordinates are physical pixels: the rounding is pixel-accurate at the moment a layout is computed, and the layout is recomputed within about one second of a work-area change (taskbar move, resolution change). A DPI-only change which leaves the physical work area unchanged does not need a retile.
* **Auto-Rebalancing & Transitions (`Alt + W` / `Alt + F4`):** Closing any terminal automatically collapses and re-tiles the remaining ones (supported via `Alt + W`, `Alt + F4`, or shell `exit`). Closing a stacked split preserves the remaining terminal on its half-screen column without snapping to full-width visor. Terminal focus is only reclaimed when a pane already owned it, so a pane exiting in a background or hidden visor re-tiles silently instead of pulling you out of whatever app you switched to.
  * Pane close is detected by a non-blocking per-pane `SetWinEventHook` (`EVENT_OBJECT_DESTROY`) watcher, with a one-second poll as backstop.
  * The watchdog runs at 100 ms only around a spawn/close/display transition and at 1 s when idle; it never activates a pane on a timer.
  * The close transition uses the same table as `Alt + W`, so a stacked split still preserves its column.
* **Keyboard Pane Navigation (`Alt + Arrows`):** Hop typing focus between splits without touching the mouse, featuring deterministic tie-breaking across asymmetrical master layouts.
* **Window Swapping & Rotation (`Alt + Shift + Arrows`, `Alt + Shift + Space`):** Rearrange panes on the fly by swapping with adjacent windows or rotating all positions cyclically without losing keyboard focus.
* **In-Terminal Startup Help Hint & Cheat Sheet (`quake-help`, `quake-env`):** Displays a sleek 1-line reminder (`💡 Tip: Type 'quake-help' to view keyboard shortcuts`) on every terminal start. Configurable via `ShowHelpOnStart` in `config.ini` (`tip` for sleek 1-line hint, `banner` for full 20-line table, `none` for silent startup, `first-run` for a one-time tip after install — the one-time tip is remembered in `%APPDATA%\alacritty\.first-run-consumed`, so switching to `first-run` later usually shows nothing). Running `quake-help` displays the full electric cyan quickstart cheat sheet on demand anytime, while `quake-env` inspects your setup (OS, AutoHotkey, Alacritty, displays) and copies formatted Markdown to the clipboard for rapid bug reporting.
* **One-Word Updates (`quake-update`):** `quake-update` checks for a newer release and upgrades a Git clone in place (fast-forward pull + installer), and re-deploys when the clone is already ahead of the installed copy. ZIP installs download the release archive, verify it against the required SHA-256 published in the release notes (refusing any release without one), and run the extracted installer. `quake-update --check` (`-Check` in PowerShell) reports the version without changing anything.
* **Once-a-Day Update Notice:** When the cached background check has seen a newer published release, terminal startup prints a single line — `⬆ Update available: vX (you have vY). Type 'quake-update'.` — at most once per calendar day. The line comes from the local cache only (no network on launch), `quake-help` shows it while an update is pending, and `QUAKE_SHOW_HELP=none` suppresses startup messages.
* **Taskbar & Alt-Tab Declutter (`HideFromTaskbar=on`):** Optional tool-window mode removes visor panes from the taskbar and Alt-Tab while keeping the tray icon and every pane as a separate Alacritty window. The extended style is reapplied before every show/move and during work-area reconciliation, focus handoff is unchanged, and disabling the option + reloading (or tray Exit) restores normal entries without closing terminals. Default is `off`.
* **Settings Menu (`Alt + Ctrl + S` / tray → Settings):** Open `config.ini`, `alacritty.toml` or the config folder, reload configuration, or reset either config to its shipped factory template (confirmation required, timestamped `.bak` backup, atomic byte-preserving replace). The global Settings hotkey is configurable under `[Hotkeys]` (`Settings=!^s`).
* **Taskbar Awareness:** Respects custom work areas (such as left-docked taskbars) using `MonitorGetWorkArea`.

---

## 🖥️ Platform Support & Limitations

**Support status:** Windows 11 primary; Windows 10 1809+ best-effort.

- **Windows 11 (primary):** Full support and primary test target. The installer detects the OS from the Windows build number (`>= 22000`) because `ProductName` still reports "Windows 10" on Windows 11.
- **Windows 10 1809+ (build 17763 or newer, best-effort):** Supported on a best-effort, no-regression basis. The installer refuses older builds (below 17763) with a clear error before any file, registry or dependency write — including under `-DryRun` — and prints a best-effort warning on Windows 10. Windows 10 is ESU-only/no-regression support: existing behavior is kept working, but no new Windows 10-specific features are added.
- **Limitations:**
  - **No Windows acrylic blur.** Alacritty's `window.blur` option applies only on macOS and KDE Wayland, so it has no effect on Windows 10 or Windows 11; transparency comes from `window.opacity` (translucent opacity) only.
  - **Manual test coverage only on Windows 10.** GitHub Actions runners are Windows 11/Windows Server builds, so Windows 10 verification is manual (see the matrix in [tests/README.md](tests/README.md)).
  - **`winget` may be missing.** Windows 10 LTSC and Server editions can lack `winget`; the installer still works, and manual prerequisite installation remains first-class.
  - **Install state records the OS.** `install.ps1` writes the detected `osName`, `osBuild` and `osUBR` to `.install-state.json`, and `quake-env` reports them.

---

## ⌨️ Shortcuts Reference

| Shortcut | Context | Description |
| :--- | :--- | :--- |
| **`Win + §`** | **Global** | Toggle terminal visor (shows on the monitor under the mouse cursor; hiding returns focus to the previous window) |
| **`Alt + Ctrl + S`** | **Global** | Open the Settings menu (or use tray → **Settings**): open configs/folder, reload, or reset to factory templates with backup |
| **`Alt + Enter`** | Inside Alacritty | Spawn a new split (inherits the focused pane's non-default shell profile, otherwise the default; auto-tiles 1 → 2 → 3 → 4; 5+ panes split into two equal rows, see above) |
| **`Alt + Shift + Enter`** | Inside Alacritty | Open the shell picker menu and spawn a new split with the chosen profile (default marked; Esc/cancel spawns nothing) |
| **`Alt + W`** / **`Alt + F4`** | Inside Alacritty | Close focused split and smoothly rebalance remaining windows |
| **`Alt + R`** | Inside Alacritty | Force re-tile / balance windows |
| **`Alt + L`** | Inside Alacritty | Cycle pane layout mode / master orientation live |
| **`Alt + Left` / `Right`** | Inside Alacritty | Move active typing focus between left & right panes |
| **`Alt + Up` / `Down`** | Inside Alacritty | Move active typing focus between top & bottom panes |
| **`Alt + Shift + Left` / `Right`** | Inside Alacritty | Swap active pane position with left / right neighbor |
| **`Alt + Shift + Up` / `Down`** | Inside Alacritty | Swap active pane position with top / bottom neighbor |
| **`Alt + Shift + Space`** | Inside Alacritty | Rotate all terminal pane positions cyclically clockwise |
| **`Alt + Ctrl + Left` / `Right`** | Inside Alacritty | Move / swap entire visor workspace across monitors (spatial order) |
| **`Alt + Ctrl + R`** | Inside Alacritty | Instant in-process script reload (development & config refresh) |
| **`Ctrl + Insert`** / **`Ctrl + Shift + C`** | Inside Alacritty | Copy selected text to the clipboard |
| **`Shift + Insert`** / **`Ctrl + Shift + V`** | Inside Alacritty | Paste clipboard contents into the terminal |

---

## 📦 Prerequisites (Optional for Automated Install)

> [!TIP]
> **No dependencies required beforehand!**
> You do **not** need to install any prerequisites before running the automated installer. The setup script (`.\src\install.ps1`) automatically inspects your machine, detects if Alacritty, AutoHotkey v2, or JetBrainsMono Nerd Font are missing, and offers to install them for you via `winget`.
>
> Only run the manual commands below if you prefer installing dependencies yourself or are performing a manual setup (Option B).

If you prefer installing prerequisites manually, run the following in PowerShell:

```powershell
# 1. Alacritty Terminal
winget install -e --id Alacritty.Alacritty

# 2. AutoHotkey v2 (required for window management)
winget install -e --id AutoHotkey.AutoHotkey

# 3. JetBrainsMono Nerd Font (icons & glyphs)
winget install -e --id DEVCOM.JetBrainsMonoNerdFont
```

---

## ⚡ Quick Start

### Option A: Download the Latest Release (Recommended)

No Git, no clone, no developer tools:

1. Open **[Releases](https://github.com/orgNero/quake-alacritty/releases/latest)** and download `quake-alacritty-vX.Y.Z.zip`.
2. Extract the **whole** archive to a folder of your choice (keep every file together).
3. Double-click **`Install.cmd`**. It forwards to `src\install.ps1` with `-ExecutionPolicy Bypass` (process-scoped only) and keeps the window open if something fails.

`Install.cmd` contains no install logic of its own; everything is still owned by `src\install.ps1`, so ZIP installs and clone installs behave identically. To pass flags, run it from a terminal:

```bat
Install.cmd -Shell wsl -KeyboardLayout us -InstallDependencies -CreateStartupShortcut
```

> [!NOTE]
> **Windows may warn about a downloaded ZIP.** Extracted files carry Mark-of-the-Web, so SmartScreen can show "Windows protected your PC" for the launcher. That is expected for an unsigned script; choose **More info → Run anyway**. If your organisation blocks `.cmd` files outright, run PowerShell manually with `-ExecutionPolicy Bypass` as shown below. Do not disable execution policy machine-wide. On a machine with managed endpoint security (SentinelOne, CrowdStrike Falcon, Defender for Endpoint), see the antivirus/EDR quarantine entry under [Troubleshooting](#-troubleshooting) before running the installer.

> [!NOTE]
> **Zero setup required beforehand:** Running the installer works immediately on a fresh Windows 11 (or Windows 10 1809+) machine without needing any pre-installed software—it will automatically detect, prompt for, and install all missing dependencies for you when `winget` is available. On editions without `winget` (some Windows 10 LTSC/Server builds), install the prerequisites manually first.

> [!NOTE]
> **First install that had to add Alacritty:** Windows only publishes new `PATH` entries to programs started afterwards. The installer refreshes its own environment and launches the visor with it, and the visor also checks the standard Alacritty folders, so the default `winget` install normally works right away. If `Win + §` still reports that Alacritty cannot be found, log out and back in (or restart) once. At sign-in the Startup shortcut relaunches Quake Alacritty automatically; if you skipped it, start `quake_alacritty.ahk` again, then press the shortcut. Re-running the installer after the reboot is **not** needed.

### Option B: From a Git Clone (Development)

```powershell
git clone https://github.com/orgNero/quake-alacritty.git
cd quake-alacritty
```

Run PowerShell from inside the repository folder:

```powershell
# Interactive setup wizard (prompts for shell, keyboard layout, dependencies & startup)
.\src\install.ps1

# If script execution is blocked in your session:
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\install.ps1

# Or run headless / unattended with explicit options:
.\src\install.ps1 -Shell wsl -KeyboardLayout us -InstallDependencies -CreateStartupShortcut
```

The runtime scripts, templates and version markers live in `src/`; only `Install.cmd`, `README.md` and repository metadata stay at the root. The release ZIP mirrors that layout, so the same relative paths work in both places.

The setup wizard guides you through:
1. **Prerequisite Check**: Automatically detects if Alacritty, AutoHotkey v2, or JetBrainsMono Nerd Font are missing and offers to install them via `winget`.
2. **Shell Selection**: Choose your default environment out of the box — **PowerShell**, **WSL (Ubuntu / Linux Bash)**, or **Git Bash**.
3. **Keyboard Layout**: Select **Nordic / Swedish (`Win + §`)** or **US / Standard ANSI (`` `Win + ` `` / `Win + ~`)**.
4. **Startup Integration**: Configures automatic startup with Windows.

#### Upgrading an Existing Install

Re-running `install.ps1` is a safe upgrade, not a reinstall. The script reads `%APPDATA%\alacritty\.install-state.json` (falling back to the deployed script for older installs) and reports `Existing install found (vX) -> upgrading to vY`.

- **Configuration is preserved by default.** `config.ini` is merged by appending only missing sections/keys; existing lines, ordering, comments and custom values are never rewritten. `alacritty.toml` is only patched when you explicitly choose a shell, and its managed `quake-defaults.toml` import is migrated once (marker `# quake-defaults-schema: 1`, timestamped `.bak` backup first) without touching your other settings. `quake-defaults.toml` itself is project-owned and overwritten on every install/upgrade; your own values and `[keyboard] bindings` in `alacritty.toml` win over the imported defaults. Every modification is preceded by a timestamped `.bak` backup.
- **Alacritty 0.13 and 0.14+ import syntax are supported.** Alacritty 0.14+ receives a `[general]` `import = ["quake-defaults.toml"]`; Alacritty 0.13 receives the equivalent top-level absolute `import`. If the existing `alacritty.toml` is unsafe to migrate (an existing `import` key, duplicate `[general]`, or a marker without its import) or the installed Alacritty is older than 0.13, the installer fails closed before deploying files, leaves `alacritty.toml` untouched, prints the exact snippet to add manually, and exits with status `1`.
- **Running instances are stopped gracefully.** `install.ps1` and `uninstall.ps1` detect AutoHotkey processes through `Win32_Process.CommandLine`, validate the script path, send `WM_CLOSE` so `OnExit` can destroy seam overlays, and only force-kill after a grace period.
- **Windows "Installed Apps" is updated.** A per-user `HKCU` uninstall entry (version, install location, size, uninstall command) is refreshed on every upgrade and removed by the uninstaller.
- **OS compatibility is checked first.** The installer refuses Windows builds below 17763 (Windows 10 1809) before touching files, warns on Windows 10 that support is best-effort, and records the detected OS/build (`osName`, `osBuild`, `osUBR`) in `.install-state.json`.

| Flag | What it does |
| --- | --- |
| `-ResetConfig` | Deliberately restore factory `config.ini` / `alacritty.toml` with the version-appropriate managed import (timestamped backups first) |
| `-Shell keep` | Keep the existing `[terminal.shell]` block in headless/CI runs |
| `-KeyboardLayout nordic\|us` | Rebind `ToggleVisor`; omit it to keep your current binding |
| `-UpgradeDependencies` | Print installed vs. winget-available versions, then run `winget upgrade` |
| `-CheckForUpdates` | Advisory check against the newest **published GitHub release** (never downloads or installs) |
| `-DryRun` | Print every planned file write, backup, shortcut, registry key and process action without applying it |
| `-VerifyVersion` | Repository checkouts only: fail when `VERSION`, the newest `CHANGELOG.md` heading and git tags disagree. Release ZIPs ship no `CHANGELOG.md`, so this always fails on an installed copy |
| `-NonInteractive` | Never prompt; use defaults for anything not supplied |
| `-PassThru` | With `-CheckForUpdates`, return a result object instead of relying on text output |

> [!NOTE]
> Re-running without `-Shell` or `-KeyboardLayout` no longer changes an existing shell block or rewrites a user-rebound `ToggleVisor` hotkey.

#### Updating

The installer registers a `quake-update` command in PowerShell and Git Bash:

```powershell
quake-update            # check, then update
quake-update -Check     # PowerShell: report only, change nothing
```

```bash
quake-update            # check, then update
quake-update --check    # Git Bash: report only, change nothing
```

- **Git clone installs** are fast-forwarded with `git pull --ff-only` and then re-deployed by the freshly pulled `install.ps1`. A dirty working tree, a detached HEAD, or a branch without an upstream stops the update with a plain message. Nothing is ever stashed, reset, or discarded automatically. A branch that lost its upstream is re-attached to `origin/<branch>` automatically when that remote-tracking branch exists.
- **"Already on the latest version" means the deployment is current, not just the clone.** If the pull brings no new commits but the clone's `src\VERSION` is newer than the deployed copy — or the deployed copy was installed from a different commit, which is the normal case between releases — `quake-update` re-runs the installer instead of stopping. Re-deploying preserves your `alacritty.toml` and `config.ini` settings; the only change it may make to `alacritty.toml` is the one-time managed import migration (with a timestamped backup).
- **ZIP installs update themselves.** `quake-update` reads the newest published release, downloads `quake-alacritty-vX.Y.Z.zip` over HTTPS, compares its SHA-256 with the digest in the release notes (a release that publishes no digest, or a malformed one, is refused), extracts it to a temporary folder and runs the extracted `src\install.ps1` (configuration preserved). The temporary folder is removed afterwards, and nothing outside `%APPDATA%\alacritty` is touched.
- **Post-update changelog link.** After a successful update, `quake-update` prints the link to the repository [CHANGELOG.md](https://github.com/orgNero/quake-alacritty/blob/main/CHANGELOG.md) and the GitHub release notes for the installed version (or the latest release page when the version cannot be resolved), so you can review what changed.
- **Any failure falls back to the download link.** No connection, a missing asset, a missing or malformed digest, a digest mismatch, an archive whose `VERSION` disagrees with the release, or an installer that exits non-zero leaves your current install untouched and prints the manual download link instead of half-applying an update.
- **Watch for the notice:** the once-a-day line (`⬆ Update available: vX (you have vY). Type 'quake-update'.`) is rendered from the cached result of the background check, so it never slows down or blocks a new terminal. It appears at most once per calendar day; `QUAKE_SHOW_HELP=none` hides it along with the startup tip. Run `quake-update` to apply it.
- **The check reads published releases, not `main`.** A tag that has no GitHub release is never advertised, and the 60-requests-per-hour unauthenticated API limit is ample for a once-a-day check. If GitHub cannot be reached, the previous cached result is kept and the check retries later; failures never block terminal startup.
- **Your current shell keeps the old functions** until you open a new terminal pane. The update itself runs a child installer, so the running command is never replaced mid-flight.

Manual fallback: for a clone, `git pull` followed by `.\src\install.ps1`; for a ZIP, download the newer release and run its `Install.cmd`.

### Option C: Manual Setup
1. Copy the runtime files from `src\` (`alacritty.toml`, `quake-defaults.toml`, `quake_alacritty.ahk`, `config.ini`, `welcome.ps1`, `quake_common.ps1`, `update.ps1`, `update-check.ps1`, `uninstall.ps1`, `VERSION`, and `CONFIG_SCHEMA`) to your configuration folder:
   ```
   C:\Users\<YourUsername>\AppData\Roaming\alacritty\
   ```
   Also copy `config.ini` and `alacritty.toml` to `config.ini.default` and `alacritty.toml.default` beside them if you want the Settings menu's Reset actions available (the installer deploys and refreshes these template copies automatically).
2. Run `quake_alacritty.ahk` with AutoHotkey v2.
3. Press **`Win + §`** (or **`` `Win + ` ``** on US ANSI) anywhere to summon your terminal!

---

## 🎨 Customization

Quake Alacritty uses a clean separation of concerns:
- **`config.ini`**: Governs wrapper behavior, window dimensions, seam borders, and all hotkey bindings.
- **`alacritty.toml`**: User-owned terminal configuration — styling, font definitions, opacity, window padding, shell and your overrides. It imports the managed defaults, so your own settings and `[keyboard] bindings` take precedence.
- **`quake-defaults.toml`**: Project-owned managed defaults (clipboard bindings: `Ctrl+Insert` Copy, `Shift+Insert` Paste). It is overwritten on every install/upgrade — put overrides in `alacritty.toml` instead.

> **Alacritty 0.13 / 0.14+ import syntax:** the installer writes `[general]` `import = ["quake-defaults.toml"]` for Alacritty 0.14+ and a top-level absolute `import` for Alacritty 0.13. Alacritty versions older than 0.13 have no config import support; installation fails closed and prints the clipboard-binding snippet to add manually.

### Configuration File (`config.ini`)
Located at `%APPDATA%\alacritty\config.ini` (or `src\config.ini` in the repository):

```ini
[General]
FirstRun=true
; Multi-monitor visor workspace mode (isolated | hopping)
MultiMonitorMode=isolated
; Help command hint on terminal launch (tip | banner | none | first-run)
ShowHelpOnStart=tip
; Default starting directory for newly spawned terminal windows (~ or empty defaults to user profile directory)
StartingDirectory=~
; Default shell profile id for new panes (powershell | wsl | gitbash | cmd).
; config.ini profiles win over alacritty.toml [terminal.shell]; absent/empty or
; invalid falls back to alacritty.toml [terminal.shell] (bare alacritty.exe).
DefaultShell=powershell

[Appearance]
; Seam divider thickness in pixels (0-10; 0 removes the seam entirely)
BorderGap=2

; Seam divider hex RGB color (without # prefix)
; Electric Cyan: 38bdf8 | One Dark Cyan: 56b6c2 | Purple: c678dd | Gray: 3e4452
BorderColor=38bdf8

; Visor height coverage percentage for the top visor row (10-100)
; 10 is a thin strip; 100 covers the whole work area and hides everything behind it.
VisorHeightPercent=40

; 3-pane master orientation layout mode (bottom | top | left | right)
; bottom: Top row 2 panes (50%/50%), Bottom master pane (100% width)
; top:    Top master pane (100% width), Bottom row 2 panes (50%/50%)
; left:   Left master pane (100% height), Right column 2 stacked panes
; right:  Right master pane (100% height), Left column 2 stacked panes
TileLayout=bottom

; 2-pane split mode (side-by-side-visor | side-by-side-full | top-bottom | left-stacked | right-stacked)
; side-by-side-visor: 2 columns at VisorHeightPercent
; side-by-side-full:  2 columns at 100% work area height
; top-bottom:         2 full-width rows (50%/50% height horizontal split)
; left-stacked:       2 stacked panes on Left half, desktop open on Right
; right-stacked:      2 stacked panes on Right half, desktop open on Left
TwoPaneLayout=side-by-side-visor

; Hide visor panes from the taskbar and Alt-Tab (on | off; default off)
; Panes remain separate Alacritty windows; the tray icon remains visible.
; Recover with the toggle hotkey, tray Reload, or set off and Reload (tray Exit also restores entries).
HideFromTaskbar=off

[Hotkeys]
; Values are AutoHotkey key strings. Anything after a ';' on the same line is
; ignored, so keep comments on their own line (the installer writes them that way).
; Global toggle hotkey (shows / hides visor on monitor under mouse cursor)
; #sc029 is Win + § (the key directly under Escape on Swedish/Nordic keyboards)
ToggleVisor=#sc029
; Global Settings menu hotkey (opens config/reset/reload popup menu; Alt + Ctrl + S)
Settings=!^s

; Window management shortcuts (active while inside Alacritty)
SplitWindow=!Enter
; Shell picker menu: choose a shell profile for the new split (Alt + Shift + Enter)
ShellPicker=!+Enter
CloseWindow=!w
Retile=!r
CycleLayout=!l

; Focus navigation
FocusLeft=!Left
FocusRight=!Right
FocusUp=!Up
FocusDown=!Down

; Position swapping & rotation
SwapLeft=!+Left
SwapRight=!+Right
SwapUp=!+Up
SwapDown=!+Down
RotatePanes=!+Space

; Multi-monitor visor migration & swapping
MoveVisorLeft=!^Left
MoveVisorRight=!^Right

; Development in-process reload
ReloadScript=!^r

[Shell:powershell]
Label=PowerShell
Program=powershell.exe

[Shell:cmd]
Label=Command Prompt
Program=cmd.exe
```

> [!TIP]
> After saving changes in `config.ini`, press **`Alt + Ctrl + R`** while inside Alacritty to instantly reload settings without restarting the terminal!

> [!NOTE]
> Out-of-range or unrecognized values are not silently replaced. A bad `BorderGap`, `VisorHeightPercent`, `MultiMonitorMode`, `ShowHelpOnStart`, `HideFromTaskbar` or `DefaultShell` value (including a `DefaultShell` naming a profile without a `Program`, or a `HideFromTaskbar` value other than `on`/`off`) is reported in a dialog at startup and stays reachable from the tray menu under **Config warnings**; the rest of the file still loads. Hotkey values may carry a trailing `; comment` — text after the first `;` is ignored. A hotkey string that is still invalid binds nothing and is reported at startup (tray tooltip plus the same **Config warnings** entry), and a failed `ToggleVisor` falls back to `#sc029` while saying so. Every config and binding problem is also written to `quake.log`; see **Diagnostics log** below.
>
> Values must stay **ASCII**. The file is deployed as UTF-8, but Windows reads INI values through the system ANSI code page (only UTF-16 files are treated as Unicode), so a non-ASCII path such as `C:\Users\José` is not supported. Comments may be UTF-8 — they are never parsed as values.

### Settings Menu (`Alt + Ctrl + S` / tray → Settings)

**Entry points:** the tray menu's **Settings** submenu and the global **`Alt + Ctrl + S`** hotkey (rebindable under `[Hotkeys]` as `Settings=!^s`; an absent key keeps the `!^s` default, and an invalid value is reported as a config/binding warning). Both use the same menu items, in order: `Open config.ini`, `Open alacritty.toml`, `Open config folder`, separator, `Reload configuration`, separator, `Reset config.ini…`, `Reset alacritty.toml…`. The popup opens at the cursor, uses no always-on-top window, never toggles the visor, and cleans up after closing.

- **Open actions never create or edit files.** `Open config.ini` / `Open alacritty.toml` launch Notepad on `%APPDATA%\alacritty\config.ini` (or the active config) and `%APPDATA%\alacritty\alacritty.toml` (falling back to the repository/script copy when it exists); a missing file shows a message naming the path and suggesting a reinstall or Reset. `Open config folder` opens `%APPDATA%\alacritty` in Explorer, creating the folder only if it does not exist. `Reload configuration` is the same in-process reload as tray → **Reload**.
- **Factory templates:** the installer deploys/refreshes `config.ini.default` and `alacritty.toml.default` beside the live configs on every run (symlinked when `-UseSymlinks` is used) and the uninstaller always removes them, even when you keep your config files. Reset reads these deployed templates rather than embedded defaults, so it matches the installer's factory content (including the version-appropriate `quake-defaults.toml` import on Alacritty 0.13/0.14+). If a template is missing, Reset fails closed: it changes nothing, logs a `WARN` and tells you to re-run the installer.
- **Reset confirmation and backup:** `Reset config.ini…` / `Reset alacritty.toml…` ask for confirmation (Yes/No, safe default **No**) naming the target file, the backup path and the post-reset effect; **No** aborts. On **Yes**, an existing target is first copied to `<file>.<yyyyMMdd-HHmmss>.bak` (same naming as the installer's `.bak` backups) and its path is logged; if the backup fails, nothing is changed. The template is then copied to `<target>.tmp-<pid>` and atomically moved over the target, preserving encoding/BOM/CRLF and comments byte-for-byte; a failure deletes the temp file and leaves the existing target untouched. Reset never parses or serialises the config and never uses `IniWrite`.
- **After reset:** `config.ini` restores `FirstRun=true` and clears the `.first-run-consumed` marker (installer parity), then reloads AutoHotkey so the toggle hotkey and all settings rebind. `alacritty.toml` needs no AutoHotkey reload: Alacritty live-reloads styling, while `[terminal.shell]` and new-pane settings (`DefaultShell`/`[Shell:*]`, `StartingDirectory`) apply only to panes opened afterwards.
- **Roadmap:** this release ships **Phase 1** (entry points, open/reload, safe reset). A curated settings GUI (tabs, hotkey capture, TOML editor, stale-file checks) is **Phase 2** and is not yet shipped; continue using the files or the Settings menu for now.

### Adjusting Opacity
Edit [`alacritty.toml`](src/alacritty.toml):
```toml
[window]
opacity = 0.70    # 0.0 is completely transparent, 1.0 is solid
decorations = "None"
```

> **Windows note:** Alacritty's `window.blur` setting has no effect on Windows (it is supported only on macOS and KDE Wayland). Use `opacity` for translucency; shipped templates contain no blur setting, and any blur line already in your own `alacritty.toml` is left untouched.

### Configuring Your Shell (PowerShell, WSL Bash, Git Bash, CMD)

Quake Alacritty natively supports any Windows shell inside Alacritty without forcing PowerShell wrappers. Shell profiles in `config.ini` are the primary mechanism, and the `alacritty.toml [terminal.shell]` block remains the fallback.

Quake Alacritty supports mixed-shell panes: every pane launches its own shell profile with `alacritty.exe -e "<Program>" <Args>`. Profiles live in `config.ini` under the four built-in ids `powershell`, `wsl`, `gitbash` and `cmd`; `[General] DefaultShell` chooses the default (and picker default).

**Schema (`[Shell:<id>]`):**

| Key | Meaning |
| --- | --- |
| `Label` | Display name in the picker (default is the id) |
| `Program` | Required. Existing path or a name resolved on `PATH` (with `.exe`) |
| `Args` | Raw argument string appended verbatim after the quoted program |
| `StartDir` | Non-WSL working directory; empty uses `[General] StartingDirectory` |
| `LinuxStartDir` | WSL landing directory (default `~`) |
| `WslDistro` | Optional WSL distro name (`wsl.exe -d <WslDistro> ...`) |

Unknown `[Shell:*]` sections are ignored. The `config.ini` template ships `[Shell:powershell]` and `[Shell:cmd]`; the installer adds `[Shell:gitbash]` and `[Shell:wsl]` when it discovers Git Bash / WSL on the machine.

**Precedence:** `config.ini` profiles win. When `DefaultShell` is absent/empty, or names no profile with a non-empty `Program`, the existing `alacritty.toml [terminal.shell]` block is used as a fallback and launches bare `alacritty.exe` (no `-e`) as before. A resolved profile always launches through `-e`. A non-empty unknown `DefaultShell` or a named profile with an empty `Program` raises a **Config warnings** entry and falls back to the legacy path.

```ini
[General]
DefaultShell=powershell

[Shell:powershell]
Label=PowerShell
Program=powershell.exe

[Shell:wsl]
Label=WSL
Program=wsl.exe
Args=~
LinuxStartDir=~
; WslDistro=Ubuntu-22.04

[Shell:gitbash]
Label=Git Bash
Program=C:\Program Files\Git\bin\bash.exe
Args=--login -i

[Shell:cmd]
Label=Command Prompt
Program=cmd.exe
```

**WSL rules:** A WSL profile never receives a Windows working directory. Its argv is `wsl.exe [-d <WslDistro>] <LinuxStartDir>` (default `~`), so panes land in the Linux home. `StartDir` applies only to non-WSL profiles. When `WslDistro` is set, the installer/runtime validates it against a short bounded `wsl.exe --list --quiet` check (cached per session; timeout or unparseable output assumes present).

| profile | startup tip/banner | `quake-help` / `quake-env` / `quake-update` |
| --- | --- | --- |
| PowerShell (`powershell`) | yes (`welcome.ps1`) | yes |
| Git Bash (`gitbash`) | yes (`QUAKE_SHOW_HELP`) | yes (written to `~/.bashrc`) |
| WSL (`wsl`) | yes, via `WSLENV` (`QUAKE_SHOW_HELP/u`) | **no** — launch-only; no file is written inside the distro |
| CMD (`cmd`) | no | no |

**Picker and inheritance:** `Alt + Shift + Enter` opens a transient menu of usable profiles in fixed order (`powershell`, `wsl`, `gitbash`, `cmd`), with the default marked; choosing an item spawns a new split with that profile. Esc/cancel spawns nothing and returns focus to the visor if focus left it. `Alt + Enter` inherits the focused pane's profile only when that pane maps to a non-default profile, otherwise it uses the default.

**Failure handling:** A missing executable or a removed `WslDistro` writes one `WARN` line to `quake.log` naming the profile and failure, shows one non-blocking `TrayTip`, then launches the default profile. If the default profile is broken too, it falls back to the legacy bare launch. A broken profile never spawns a crashing pane.

**WSL is launch-only in this release.** No helper block is installed inside a distro and the once-a-day update notice does not appear in WSL; the startup tip crosses the Windows/Linux boundary because `QUAKE_SHOW_HELP` is exported through `WSLENV`.

The `alacritty.toml [terminal.shell]` block remains the fallback (for installs without `config.ini` profiles or with `DefaultShell` cleared); keeping it unchanged preserves the pre-profile behaviour:

```toml
# Fallback only — ignored when config.ini has a usable DefaultShell profile
[terminal.shell]
program = "powershell.exe"
```

WSL fallback example:
```toml
[terminal.shell]
program = "wsl.exe"
args = ["~"]
```

---

### Hiding Panes from the Taskbar & Alt-Tab (`HideFromTaskbar`)

By default (`HideFromTaskbar=off`), every visor pane is a normal top-level window with its own taskbar button and Alt-Tab entry. Set the option under `[Appearance]` in `config.ini` to hide panes from both surfaces:

```ini
[Appearance]
HideFromTaskbar=on
```

- **Default & effect:** Absent/empty or `off` keeps normal taskbar/Alt-Tab entries; `on` applies `WS_EX_TOOLWINDOW` to each Alacritty pane (and clears `WS_EX_APPWINDOW`). Any other non-empty value logs/raises a config warning and falls back to `off`.
- **What stays the same:** Every pane remains a separate `alacritty.exe` window with its own shell/profile; layout geometry, DPI/work-area math, click-through seams, focus handoff and the tray icon are unchanged. The tray icon remains the reliable anchor while panes are absent from the taskbar/Alt-Tab.
- **Deterministic reapply:** The style is applied before each pane is shown and after each successful tile move (`TileAlacritty`), covering spawn, show/hide, `Alt + R` / `Alt + L`, close rebalance, display change, startup and work-area retiles; `ReconcileWorkAreas` also re-applies it to visible tracked panes after a dropped style (for example an Alacritty config reload or a DPI-only change). Steady state is a single style read with no Win32 write. Repeated drops are logged as `taskbar: re-applied WS_EX_TOOLWINDOW to pane <hwnd> (<n>x)` in `quake.log`.
- **Recovery route:** The global toggle hotkey (`Win + §`) still enumerates styled panes and re-tiles them onto the work area (including a pane left off-screen); tray → **Reload** (or `Alt + Ctrl + R`) reverts panes and re-applies the current config; set `HideFromTaskbar=off` and reload to restore normal taskbar/Alt-Tab entries without restarting terminals, and tray → **Exit** also reverts styles on exit. The IDEA-005 Phase 1 Settings menu opens `config.ini` and can reset/reload it, but does not toggle `HideFromTaskbar` yet; edit `config.ini` and reload for now.
- **Trade-off:** While `HideFromTaskbar=on`, panes intentionally have no taskbar buttons and no Alt-Tab entries — switch to them with `Win + §` or the tray menu. Tray diagnostics report `Taskbar: HideFromTaskbar=...; styled panes=N`.

---

## 🗑️ Uninstallation

To cleanly remove Quake Alacritty, run the uninstaller:

```powershell
# From the repository:
.\src\uninstall.ps1

# Or from your AppData installation folder:
powershell -ExecutionPolicy Bypass -File "$env:APPDATA\alacritty\uninstall.ps1"
```

The uninstaller:
- Requests a graceful shutdown of the running AutoHotkey visor process (force-kill only as a fallback) so seam overlays are cleaned up. This stops the manager, **not your terminals**.
- Lists any Alacritty panes that are still running — hidden ones are marked `(hidden)` — and asks whether to close them gracefully. Panes are found by Alacritty's window class, so an untitled pane (a shell that never sets a window title, such as a fresh `cmd` or PowerShell pane) is still found and closed. The default is to **leave them open**, because closing a terminal can discard a running command. Panes that do not exit within the grace period are reported and left running, never force-killed, and any `alacritty.exe` process that is still alive when the teardown finishes — including one with no window at all — is named instead of being left behind silently. `-NonInteractive` leaves them open; `-CloseTerminals` closes them without prompting.
- Removes the Windows Startup shortcut.
- Removes the per-user "Installed Apps" registry entry (`HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\QuakeAlacritty`).
- Cleans up the `quake-help`, `quake-env` and `quake-update` commands from your PowerShell `$PROFILE` and Git Bash `~/.bashrc`.
- Removes deployed application files and installer artifacts (`.install-state.json`, `.update-check.json`, `.update-notice`, `.first-run-consumed`, `quake.log`, `quake.log.1`, `VERSION`, `CONFIG_SCHEMA`, `config.ini.default`, `alacritty.toml.default`, `quake_common.ps1`, `update.ps1`, `update-check.ps1`, and the managed `quake-defaults.toml`), while giving you the option to keep or delete your custom configuration files (`config.ini` and `alacritty.toml`). The `.default` factory templates are always removed, even when you keep your configs. When `alacritty.toml` is preserved, the uninstaller strips only the managed marker/import after a timestamped backup so no dangling import to the removed managed file remains, leaving your styling, shell and bindings untouched. Choosing to delete the configuration also removes the timestamped `.bak` backups and the now-empty install folder.

> **Hidden panes keep running.** The visor hides terminal windows instead of closing them, so a pane you have not opened in days can still hold a shell. Uninstalling removes the manager and its files, but those shells persist until you close or reboot. Run `Get-Process alacritty` afterwards to confirm nothing is left over.

---

### Development & Tests

The automated test and linting harness is documented in [tests/README.md](tests/README.md), including the manual Windows 10 22H2 matrix. Continuous integration runs static analysis (PSScriptAnalyzer), unit test suites (Pester 5), the AutoHotkey v2 self-test, workflow pin assertions, and an installer dry run on `windows-2022` and `windows-2025` (Windows 11/Server builds; Windows 10 remains manual-test coverage). The self-test covers the geometry, monitor-match, transition, direction, shell-profile, taskbar-declutter and settings-hub vectors (floors: 30 geometry, 14 monitor-match, 13 transition, 14 direction, 8 profile, 6 taskbar, 4 settings cases). The geometry module is shipped as `quake_layout.ahk`, the managed defaults ship as `quake-defaults.toml`, and the release ZIP now has 16 files (3 root + 13 source). Test files and development scripts are repository-only and are not part of the release ZIP artifact.

Official release ZIP archives carry build provenance attestations; see [SECURITY.md#build-provenance](SECURITY.md#build-provenance) for verification using `gh attestation verify`.

---

## 🩺 Troubleshooting

**`Install.cmd` closes immediately or does nothing**
- Extract the **whole** ZIP first; `Install.cmd` refuses to run when `src\install.ps1` is missing.
- Run it from a terminal (or `cmd /k Install.cmd`) so the error stays visible.
- If `.cmd` files are blocked by policy, use PowerShell directly:
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\src\install.ps1
  ```
  `-ExecutionPolicy Bypass` applies to that process only; it does not change machine or user policy.

**SmartScreen or "Windows protected your PC" on a downloaded ZIP**
- Downloaded files carry Mark-of-the-Web. Open **More info → Run anyway**, or right-click the ZIP → **Properties → Unblock** *before* extracting.
- This project ships unsigned scripts only. There is no compiled installer and no certificate to trust.
- On a machine with managed endpoint security (SentinelOne, CrowdStrike Falcon, Defender for Endpoint), also read the quarantine entry below before running anything.
- The trust model, what the installer touches, and how to report a vulnerability are documented in [SECURITY.md](SECURITY.md).

**Antivirus or endpoint security quarantines the ZIP, `Install.cmd` or the visor**
- **The release contains no executable.** It is a `.cmd`, plain-text `.ps1`/`.ahk` files and the default configs. If the archive you downloaded contains an `.exe`, `.dll` or `.scr`, it is not an official release — stop, delete it, and re-download from **[Releases](https://github.com/orgNero/quake-alacritty/releases/latest)**.
- **Verify before you allow it:**
  ```powershell
  Get-FileHash .\quake-alacritty-vX.Y.Z.zip -Algorithm SHA256
  ```
  The expected hash is printed in the release notes of the tag you downloaded. Extract from that verified archive only.
- **`quake-update` performs that check automatically** for ZIP installs: it downloads the archive, compares it with the digest in the release notes, and refuses to extract when the digest is missing, malformed or does not match. If endpoint security blocks the temporary download, the update stops and your current install stays untouched.
- **Heuristic detections are expected**, because everything the installer legitimately does is also what malware does: it runs an unsigned script with `-ExecutionPolicy Bypass`, creates a Startup shortcut and an `HKCU` uninstall entry, rewrites `$PROFILE` and `~/.bashrc`, calls `winget` (installing AutoHotkey, which many engines already flag on its own), and the visor installs a global keyboard hook (`InstallKeybdHook`) and enumerates windows through Win32 calls. Static AI and script engines react to that pattern, not to a specific bad file.
- **Preview instead of trusting:** `.\src\install.ps1 -DryRun` prints every planned file write, shortcut, registry key and profile edit and changes nothing.
- **After reviewing it**, add exclusions for the extracted folder and for `%APPDATA%\alacritty`, or submit a false-positive report to your vendor with the SHA-256 above.
- **On a managed machine**, enterprise EDR can respond to a detection by cutting the endpoint's network access (SentinelOne's "disconnect from network" / containment, leaving only the management console reachable). That is the security agent, not Quake Alacritty, and a local user usually cannot lift it — ask IT to reconnect the endpoint. Ask them for the detection name and the engine (static vs. behavioural) as well.
- **Recovering from a quarantine:** removing the files does not undo what the installer already did. Run `%APPDATA%\alacritty\uninstall.ps1` if it survived; otherwise remove `%APPDATA%\alacritty`, the `quake_alacritty.lnk` shortcut in `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup`, the `HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\QuakeAlacritty` key, and the `# >>> Quake Alacritty >>>` … `# <<< Quake Alacritty <<<` block in `$PROFILE` and `~/.bashrc`.

**`quake-update` says "Could not update from GitHub"**
- Check the connection and retry. Dirty trees, detached HEADs, missing upstreams and missing Git are intentionally stop states; nothing is stashed or reset for you.
- A branch without an upstream is re-attached to `origin/<branch>` automatically when that remote-tracking branch exists, so this error should not come back on its own.
- The current shell keeps its old functions until a new pane is opened.

**`quake-update` downloaded a release but did not install it**
- It prints the reason and leaves your current version deployed. A release without a valid digest, a digest mismatch, a release without an archive, an archive whose `VERSION` disagrees with the release, and a non-zero installer exit all abort before anything is written.
- Antivirus or EDR can block the archive in `%TEMP%`; see the quarantine entry above. The manual download link is always printed as the fallback.

**`quake-update` cannot fast-forward after upgrading to v0.13.1**
- v0.13.1 rewrote the repository history to remove files that should never have been published, so clones made before it share no common commit with `main` and `git pull --ff-only` refuses to continue. Re-clone once, then redeploy:
  ```bash
  git clone https://github.com/orgNero/quake-alacritty.git
  cd quake-alacritty
  pwsh -File .\src\install.ps1
  ```
  Your `config.ini` and `alacritty.toml` in `%APPDATA%\alacritty` are preserved.

**`-CheckForUpdates` reports "No published release found yet."**
- That is expected before the first GitHub release exists. Tags alone are not advertised; only a published release is.

**The update notice does not appear**
- The check runs at most once a day after a success (once an hour after a failure) and is triggered when the visor starts or is toggled. Give it a moment, then open a new pane.
- `QUAKE_SHOW_HELP=none` suppresses the notice together with the startup tip. `quake-help` still shows a pending update without consuming the daily marker.

**The first `Win + §` says Alacritty cannot be found**
- This only affects the session in which the installer itself installed Alacritty: the already-running installer and its AutoHotkey child keep the `PATH` they inherited before Alacritty existed. The installer now refreshes `PATH` from the registry and the visor also checks `%LOCALAPPDATA%\Programs\Alacritty` and `%ProgramFiles%\Alacritty`, so a default `winget` install normally opens on the first press.
- If it still cannot find the executable, log out or restart Windows once so the updated `PATH` reaches every process. Start Quake Alacritty again at sign-in (the Startup shortcut does this automatically; otherwise launch `quake_alacritty.ahk`), then press the shortcut again. **Do not re-run the installer**; nothing else needs to change.
- Alacritty in a custom or portable folder? Add the optional override under `[General]` in `%APPDATA%\alacritty\config.ini`, then reload with `Alt + Ctrl + R`:
  ```ini
  [General]
  AlacrittyPath=C:\full\path\to\alacritty.exe
  ```
  This key is not part of the default template, so leaving it out keeps the normal resolution order (`PATH` → `%LOCALAPPDATA%\Programs\Alacritty` → `%ProgramFiles%\Alacritty`).

**Diagnostics log (`quake.log`)**
- Every failure that used to be silent is appended to `%APPDATA%\alacritty\quake.log`: rejected config values, failed hotkey bindings (including a `ToggleVisor` fallback), failed window moves, monitor migrations, shell-resolution problems and update-check outcomes. The file is UTF-8, append-only, and rotates once at 256 KB (`quake.log.1`).
- Right-click the tray icon → **Open log** to read it, or **Copy diagnostics** to copy a report to the clipboard. The report contains the version, AutoHotkey/Windows versions, monitor layout, resolved legacy shell, default shell profile id, configured profile ids (program paths shortened), pane count, `Taskbar: HideFromTaskbar=<on|off>; styled panes=<n>`, config problems and the last 40 log lines, with `%APPDATA%`/`%USERPROFILE%` shortened to tokens so it is safe to paste into a public issue.
- `TrayTip` notifications are dropped when Windows notifications are off, so the log and the **Config warnings** tray entry are the reliable record — not the toast.

**A pane landed on the wrong monitor after unplugging one**
- Workspaces are keyed by a monitor fingerprint (the display name), not its ordinal. When a display disappears, its panes migrate to the surviving monitor with the largest overlap, then the nearest centre, then the primary display. The log names the mapping as `display: <old> -> <new>` with the reason.

**The layout did not follow a taskbar/resolution change**
- The idle watchdog reconciles work areas about once a second; a taskbar move or resolution change retiles within about one second plus the 500 ms display debounce. A DPI-only change that leaves the physical work area unchanged is invisible by design and does not retile.

**A pane is missing from the taskbar/Alt-Tab or disappeared off-screen**
- With `HideFromTaskbar=on`, panes intentionally have no taskbar button or Alt-Tab entry; the tray icon remains. Press **`Win + §`** (or right-click the tray icon → **Reload** / **Exit**) to show, re-tile or restore them. A pane left off-screen is recovered by `Win + §` or tray → **Reload**, which re-tiles visible workspaces. To restore normal taskbar/Alt-Tab entries without closing terminals, set `HideFromTaskbar=off` in `config.ini` and reload (`Alt + Ctrl + R` or tray → **Reload**); tray **Exit** also reverts the style. Repeated style drops are recorded as `taskbar:` lines in `quake.log`; tray **Copy diagnostics** reports `Taskbar: HideFromTaskbar=...; styled panes=...`.

**A closed pane takes about a second to re-tile**
- A non-blocking per-pane `SetWinEventHook` (`EVENT_OBJECT_DESTROY`) watcher normally rebalances immediately; the one-second poll is the backstop. Check `quake.log` for `(event)` lines to see which path handled the close.

---

## 🔖 Version Metadata

- **`VERSION`** — one-line semantic version of the app, deployed to `%APPDATA%\alacritty\VERSION`. Published versions are listed on **[Releases](https://github.com/orgNero/quake-alacritty/releases)**.
- **`CONFIG_SCHEMA`** — one-line integer that is bumped when `config.ini` keys are renamed or removed.
- **`%APPDATA%\alacritty\.install-state.json`** — machine state written on every deploy (`version`, `configSchema`, `gitCommit`, `installedAt`, `updatedAt`, `shell`, `layout`, `targetDir`, `sourceType`, `sourceDir`). It is informational only; `VERSION`/`CONFIG_SCHEMA` remain the source of truth. `sourceType` records whether the install came from a `repo` clone or a `zip` archive, and `sourceDir` is the clone path used by `quake-update`.
- **`%APPDATA%\alacritty\.update-check.json`** — cached result of the throttled background update check (`installedVersion`, `latestVersion`, `checkedAtUtc`, `nextCheckAtUtc`, `lastError`). Read by the terminal notice; never used as a version source of truth.
- **`%APPDATA%\alacritty\.update-notice`** — the local date (`yyyyMMdd`) of the last automatic update notice, so it shows at most once per day. Written only by the startup path.
- The AutoHotkey tray tooltip/menu and the `quake-help` cheat sheet read `VERSION` at runtime instead of embedding constants.
- Run `.\src\install.ps1 -VerifyVersion` **in a repository checkout** to assert that `VERSION` and the newest `CHANGELOG.md` heading agree (and the nearest git tag, once tags exist). Release ZIPs deliberately exclude `CHANGELOG.md`, so this check cannot pass on an installed copy.

---

## 💬 Feedback & Issues

Have an idea for a new feature, workflow improvement, or encountered a bug?

- 🐛 **Report a Bug**: [Open Bug Report](https://github.com/orgNero/quake-alacritty/issues/new?template=bug_report.md)
  > 💡 *Quick Tip*: Run `quake-env` in your terminal to automatically capture your Windows build, monitor resolution, and software versions directly to your clipboard before filing!
- 💡 **Request a Feature**: [Open Feature Request](https://github.com/orgNero/quake-alacritty/issues/new?template=feature_request.md)
- 📋 **All Issues & Discussions**: [Browse GitHub Issues](https://github.com/orgNero/quake-alacritty/issues)

---

## 📄 License
MIT License. Feel free to use, modify, and share!
