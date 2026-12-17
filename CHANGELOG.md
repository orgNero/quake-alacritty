# Changelog

All notable changes to this project will be documented in this file.
Every merge from a development branch into `main` must add an entry describing what was included.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

---

## [0.16.1] - 2026-12-17

## Fixes
### Major
- **Startup error after updating to v0.16.0:** `BuildSettingsMenu()` and `ShowShellPicker()` named their local menu variable `menu`, which shadows the built-in AutoHotkey v2 `Menu` class; evaluating `menu := Menu()` raised "This local variable has not been assigned a value" during `SetupTrayMenu()` and broke the Settings submenu and the `Alt + Shift + Enter` shell picker. Renamed the locals to `settingsMenu`, `popupMenu` and `pickerMenu`; added a workflow check forbidding a local variable named `menu` bound to `Menu()`.

## Configuration & Tooling
- `tests/SettingsHub.Tests.ps1` / `tests/run-workflow-checks.ps1`: updated menu wiring assertions to the renamed variables and added the Menu-class shadowing guard.

---

## [0.16.0] - 2026-12-17

## Features
### Minor
- **Mixed-shell parallel panes (IDEA-006):** each Alacritty pane can now launch its own shell profile from `config.ini` (`[General] DefaultShell` plus `[Shell:powershell|wsl|gitbash|cmd]`) through `alacritty.exe -e "<Program>" <Args>`. Profiles define `Label`, `Program`, `Args`, `StartDir`, `LinuxStartDir` and optional `WslDistro`; unknown `[Shell:*]` sections are ignored and `config.ini` profiles win over `alacritty.toml [terminal.shell]`, which remains the bare-`alacritty.exe` fallback. A transient shell picker on `Alt + Shift + Enter` spawns a chosen profile, `Alt + Enter` inherits a focused pane's non-default profile, and a missing executable or removed `WslDistro` logs a `WARN`, shows one non-blocking `TrayTip` and falls back to the default profile (then legacy). WSL never receives a Windows working directory; CMD gets no startup help/env.
- **Settings menu entry points (IDEA-005 Phase 1):** tray **Settings** submenu plus global `Alt + Ctrl + S` open `config.ini`, `alacritty.toml` or the config folder, reload configuration, and reset either config to its deployed factory template after confirmation, timestamped `.bak` backup and atomic byte-preserving replace; Phase 2 settings GUI is deferred to a later release.
- **Taskbar and Alt-Tab declutter (IDEA-002):** opt-in `[Appearance] HideFromTaskbar=on` applies `WS_EX_TOOLWINDOW` to every visor pane (clearing `WS_EX_APPWINDOW` and preserving all other extended-style bits) so four panes no longer produce four taskbar buttons or four Alt-Tab entries, while each pane stays a separate `alacritty.exe` window and the tray icon remains. The style is deterministically applied before `WinShow` and after each successful `MovePane`, re-checked for visible workspaces in `ReconcileWorkAreas` (dropped styles log `taskbar: re-applied WS_EX_TOOLWINDOW ...`), and restored on reload/tray Exit so setting `off` + reload returns normal entries without restarting terminals. `Win + §` still enumerates styled panes for recovery; focus handoff and existing tray entries are unchanged; a missing/invalid value warns and falls back to `off`. A Settings hub for the toggle is deferred to IDEA-005 Phase 2 / future work.
- **Managed Alacritty defaults (`quake-defaults.toml`):** ships project-owned clipboard bindings (`Ctrl+Insert` Copy, `Shift+Insert` Paste) that are overwritten on every install/upgrade and imported before user settings, so user values and a user `[keyboard] bindings` override still win. Existing user `alacritty.toml` files are migrated once (marker `# quake-defaults-schema: 1`, timestamped `.bak` backup) with Alacritty 0.14+ `[general]` import syntax, Alacritty 0.13 top-level absolute import syntax, or a fail-closed manual snippet below 0.13. Removed the no-op `blur = true` line from the shipped user template without touching existing user blur settings.
- **Windows 10 compatibility (best-effort):** Windows 11 remains primary; Windows 10 1809+ (build 17763+) is supported on a best-effort, no-regression basis. The installer refuses builds below 17763 before any change, warns on Windows 10, and `quake-env`/bug-report diagnostics normalize `Windows 11` vs `Windows 10` by build number instead of the misleading `ProductName`. README documents the support statement and limitations (no Windows acrylic blur, manual test coverage only, `winget` may be absent on LTSC/Server).

## Configuration & Tooling
- **Post-update changelog link:** after a successful update, `quake-update` prints the changelog URL (`https://github.com/orgNero/quake-alacritty/blob/main/CHANGELOG.md`) and the release-notes URL for the installed version (falling back to the latest release page when the version is unresolved) via `Write-QuakePostUpdateMessage` and `Get-QuakeReleaseNotesUrl`.
- **Settings menu entry points (IDEA-005 Phase 1):** added a tray **Settings** submenu and global `Alt + Ctrl + S` (`[Hotkeys] Settings=!^s`, configurable; default keeps existing configs working). Items open `config.ini`, `alacritty.toml` or the config folder without creating/editing files, reload configuration, and reset either config from deployed `config.ini.default` / `alacritty.toml.default` templates after Yes/No confirmation (default No), a timestamped `<file>.<yyyyMMdd-HHmmss>.bak` backup and a byte-preserving PID-temp atomic replace; missing template/backup/replace failures fail closed. `config.ini` reset clears `.first-run-consumed` and reloads AHK; `alacritty.toml` reset reports live styling reload and new-pane-only shell settings. Installer refreshes both `.default` copies each run (`Update-QuakeDefaultConfigCopies`, dry-run/symlink parity) and uninstaller removes them; no new release files or schema bump. Phase 2 GUI remains deferred.
- **Settings self-test & tests (IDEA-005):** `RunSelfTest()` emits `settings_cases`/`settings_failures` from pure `QuakeSettingsSelfTest()` vectors (backup paths with spaces, template names) and `bindings_total` is now 19; `tests/SettingsHub.Tests.ps1`, `tests/run-selftest.ps1` (`settings_failures=0`, floor `settings_cases >= 4`), `tests/run-workflow-checks.ps1` and `tests/README.md` cover the new symbols.
- **`config.ini` template / installer:** added `DefaultShell=powershell`, `ShellPicker=!+Enter`, and `[Shell:powershell]` / `[Shell:cmd]` sections; installer Step 6 seeds `DefaultShell` (migrating from existing `alacritty.toml [terminal.shell]` or `.install-state.json` when absent) and discovers Git Bash/WSL profile sections without overwriting existing profile keys. Added `Update-QuakeIniSection` to `src/quake_common.ps1` for case-insensitive in-place INI updates that preserve comments, ordering and CRLF/LF.
- **Taskbar declutter config/template (IDEA-002):** added `HideFromTaskbar=off` (ASCII comments) under `[Appearance]` in `src/config.ini` and the README sample; installer merge already appends missing template keys on upgrade, so `install.ps1`/`quake_common.ps1` are unchanged. `Reload()`/tray Exit reverts all pane styles via `CleanupOnExit`, and `PruneHwndProfiles`/`OnPaneClosed` drop stale pane metadata.
- **Diagnostics & self-test (IDEA-002):** `BuildDiagnosticsText()` reports `Taskbar: HideFromTaskbar=<on|off>; styled panes=<n>`. `RunSelfTest()` emits `hideFromTaskbar` plus pure `QuakeTaskbarSelfTest()` vectors (`taskbar_cases`, `taskbar_failures`, `taskbar_firstFailure`), covering parser defaults/valid/invalid+warning and ex-style set/clear/preserve/restore/idempotence. `tests/run-selftest.ps1` requires `hideFromTaskbar` present, `taskbar_failures=0` and `taskbar_cases >= 6`; `tests/run-workflow-checks.ps1` asserts `HideFromTaskbar`, `ApplyPaneTaskbarStyle` and `g_ToolWindowMeta`; `tests/README.md` documents the new vectors/floor.
- **Diagnostics & self-test:** tray diagnostics report the resolved default shell id and configured profile ids; `RunSelfTest()` emits `defaultShell`, `profileCount`, and runs pure `QuakeShellProfileSelfTest()` golden vectors (`profile_cases`, `profile_failures`). `tests/QuakeCommon.Tests.ps1`, `tests/run-selftest.ps1`, `tests/run-workflow-checks.ps1` and `tests/README.md` cover the new INI helper, self-test keys/floor, and picker/profile symbols.
- **Docs:** `README.md` documents the shortcut picker, config.ini schema/precedence/WSL rules and per-shell help matrix; `src/alacritty.toml` notes the fallback precedence. `README.md` also documents `HideFromTaskbar` (effect, deterministic reapply, recovery route via `Win + §`/tray Reload/disable+reload, honest Alt-Tab/taskbar trade-off, IDEA-005 pairing) and the pane-hidden troubleshooting entry. `CONFIG_SCHEMA` is unchanged.
- `src/quake_common.ps1` / `src/install.ps1`: added version-aware managed import block generation, line-based TOML migration/removal helpers (preserving BOM/CRLF and unrelated user content), fail-closed preflight validation before deployment, and uninstaller cleanup that strips only the managed marker/import from a preserved `alacritty.toml`.
- `.github/workflows/release.yml`: release ZIP now ships 16 files (3 root + 13 source), including `quake-defaults.toml`; `tests/run-workflow-checks.ps1` asserts the new source file.
- `tests/QuakeCommon.Tests.ps1` / `tests/ManagedDefaults.Tests.ps1`: cover import block generation and path escaping, legacy migration/prepend, idempotent reruns, 0.13 ↔ 0.14 syntax replacement, unsafe/unsupported fail-closed cases, uninstaller marker/import removal, template invariants, and packaging file lists.
- `README.md` / `tests/README.md`: document managed defaults, Alacritty 0.13/0.14 import syntax, `< 0.13` fail-closed behavior, and the 16-file release layout.
- `src/quake_common.ps1` / `src/install.ps1` / `src/welcome.ps1`: added `Get-QuakeWindowsInfo` (build >= 22000 = Windows 11, else Windows 10; 17763 = ConPTY floor; injectable fields for tests), wrote `osName`/`osBuild`/`osUBR` into `.install-state.json` with backward-compatible preservation on calls that omit them, added the installer OS floor/warning gate after standalone modes (including under `-DryRun`), and reused the helper in `quake-env`.
- `.github/ISSUE_TEMPLATE/bug_report.md` / `feature_request.md`: environment one-liner reuses the helper with a build-number fallback and Windows 10/11 wording.
- `tests/QuakeCommon.Tests.ps1` / `tests/WindowsCompat.Tests.ps1` / `tests/README.md`: cover the helper boundaries/architectures/winget injection, install-state OS preservation, static wiring/docs parity, and the pending Windows 10 22H2 (19045) manual verification matrix.

---

## [0.15.1] - 2026-12-16

## Fixes
### Major
- **`Win + §` no longer locks up or leaves new terminals untiled:** v0.15.0's `WatchPaneClose` scheduled a 1 ms timer that blocked inside `WinWaitClose("ahk_id " hwnd)`. Because AutoHotkey v2 runs pseudo-threads on a single LIFO stack (and `#MaxThreadsPerHotkey` defaults to 1), `WaitForPaneClose` interrupted `ToggleVisor`, `TileAlacritty`, and `WatchdogCheck` mid-flight and froze them until that terminal window was manually closed — silently dropping every further `Win + §` press, stopping the watchdog, and leaving newly spawned panes untiled. Replaced with a non-blocking per-pane Win32 `SetWinEventHook` (`EVENT_OBJECT_DESTROY`, `WINEVENT_OUTOFCONTEXT`) scoped to each pane's `(pid, tid)`, unhooked on close and script exit.
- **Work-area reconciliation no longer retiles and spams `quake.log` every second:** `GetWorkspace` overwrote `ws.bounds` with full monitor bounds (`MonitorGet`, including the taskbar) on every call, while `ReconcileWorkAreas` compared `ws.bounds` against `MonitorGetWorkArea` (excluding the taskbar). On any display with a taskbar this fired every second forever, rotating `quake.log` and retiling continuously. Work-area caching now lives in a dedicated `ws.workArea` field (updated on workspace creation and `TileAlacritty`, never overwritten by `MonitorGet`), and `ReconcileWorkAreas` retiles without running cross-monitor `SyncMonitorWindows`.
- **New visors and splits no longer open on the wrong monitor:** `LaunchNewTerminal` and `SpawnSplit` previously pushed the new HWND to the target workspace and then called `TileAlacritty(targetMon)` with `syncWindows := true` without holding `g_LayoutLock`. When Windows spawned Alacritty visibly on the primary monitor, `SyncMonitorWindows` misclassified the brand-new window as user-dragged and ejected it onto the primary display before `MovePane` could place it on the cursor's monitor, and the 1 s `ReconcileWorkAreas` loop could steal untracked spawning windows onto another visible display. Both spawn paths now hold `g_LayoutLock`, deduplicate across workspaces, and tile with `syncWindows := false` before any drag-detection pass runs.

### Minor
- `OnPaneClosed` resolves a closed pane's workspace dynamically by HWND instead of relying on a key captured at registration time, so monitor swaps (`Alt + Ctrl + Left/Right`), drags, and display changes cannot leave a stale close-handler key.
- `HandleDisplayChange` now snapshots `oldDescs` before refreshing descriptors and migrates live panes from disconnected (unmatched) workspaces onto the primary display instead of dropping them from `g_Workspaces`.
- `GetMonitorKey` refreshes `g_MonitorDescriptors` if `MonitorGetName` at that ordinal disagrees with the cached name (e.g. display reordering before `WM_DISPLAYCHANGE` settles).

## Window Management & Multi-Monitor
- Separated `ws.workArea` (`MonitorGetWorkArea`) from `ws.bounds` (`MonitorGet`) and prevented `GetWorkspace` from clobbering a live `ws.dpi` reading with a stale descriptor value.
- Internal retile paths (`LaunchNewTerminal`, `SpawnSplit`, `CloseSplit`, `ToggleVisor` show, `OnPaneClosed`, `ReconcileWorkAreas`, `HandleDisplayChange`, `WatchdogCheck`) pass `syncWindows := false` once windows are already synced so tiling one display never steals untracked panes from another.

## Configuration & Tooling
- `tests/run-workflow-checks.ps1`: replaced the `WinWaitClose(` check with assertions requiring `SetWinEventHook` and forbidding `WinWaitClose(`.
- `src/quake_alacritty.ahk` / `tests/run-selftest.ps1`: self-test now verifies `SetWinEventHook` callback creation (`pane_watchers=1`) and checks that `GetWorkspace` preserves `ws.workArea` (`workarea_stable=1`).
- `README.md` / `tests/README.md`: updated watcher documentation to `SetWinEventHook` (`EVENT_OBJECT_DESTROY`).

---

## [0.15.0] - 2026-12-14

## Features
### Major
- **Pure geometry engine and golden vectors:** extracted tiling geometry into the shipped pure module `src/quake_layout.ahk`; `QuakeComputeLayout` is the only source of pane and divider rectangles and `TileAlacritty` computes a layout then moves windows and creates dividers. 34 literal golden vectors freeze the behaviour, including 5-pane, `gap: 0`, `gap: 10`, negative-origin, left/top taskbar and 125%/150% work-area cases.
- **Fingerprint-keyed monitor workspaces and work-area reconciliation:** workspaces are keyed by a monitor fingerprint (display name from `MonitorGetName`), not an ordinal; bounds and DPI are metadata only, so a resolution or DPI change keeps the workspace on the same physical display. Work-area changes retile the visible workspace within about one second.

### Minor
- **One transition table:** `QuakeTransitionState` owns the pane-count transition rules shared by spawn, `Alt + W`/`Alt + F4` and the watchdog; a stacked split still preserves its column.
- **One directional target:** `FocusDirection` and `SwapDirection` both call `QuakeChooseDirectionalTarget` (50 px threshold, 100 px tie window).
- **Adaptive watchdog:** 100 ms around a spawn/close/display transition, 1 s when idle, with a bounded 1.5 s fast window; no `SetTimer(WatchdogCheck, 250)` remains.
- **Per-pane close watcher:** each tracked pane registers a `WinWaitClose` watcher that rebalances immediately on close; the one-second poll remains as backstop.

## Fixes
### Major
- _None_

### Minor
- A middle-monitor disconnect no longer renumbers later workspaces onto the wrong display.
- Background visors keep focus: a pane exiting in a hidden/background visor re-tiles silently instead of stealing focus.
- No timer-driven activation: the watchdog never activates a pane on a timer.

## Window Management & Multi-Monitor
- Fingerprint key (trimmed `MonitorGetName`, blank -> `DISPLAY#<index>`, duplicates -> `<name>#<index>`), compared case-insensitively with original case retained; bounds and DPI are metadata only.
- Reconciliation order: exact key, then the unmatched new display with the largest intersection area, then the nearest centre; ties break by smaller centre distance, then the new display's primary flag, then lower ordinal. Each new display is used at most once; surplus old workspaces stay unmatched and two collapsing workspaces merge their window lists.
- Covers 100%, 125% and 150% work-area cases, left/top taskbar, negative-origin and taskbar move; the ~1 s work-area guarantee (plus the 500 ms display debounce); a DPI-only change that leaves the physical work area unchanged needs no retile.

## Styling & Appearance
- _None_ (no visual change).

## Configuration & Tooling
- New shipped file `src/quake_layout.ahk` (pure geometry/monitor/transition/direction module), added to installer, uninstaller and release ZIP lists; release ZIP now has 15 files (3 root + 12 source).
- CI matrix runs on `windows-2022` and `windows-2025` (fail-fast disabled); self-test gates on geometry/monitor/transition/direction case floors and zero failures.
- No new config key, no new hotkey, no changed default; `CONFIG_SCHEMA` stays `1`; `src/VERSION` stays `0.14.0` until the release cut.

---

## [0.14.0] - 2026-11-06

## Features
### Major
_None_

### Minor
- **`quake.log` records what used to fail silently:** `%APPDATA%\alacritty\quake.log` is append-only UTF-8 with one rotation at 256 KB. It records rejected config values, failed hotkey bindings, failed window moves, monitor migrations, shell-resolution problems and update-check outcomes, so a typo is diagnosable without reading source. The tray gains **Open log** and **Copy diagnostics**; the diagnostics report contains version, AutoHotkey/Windows versions, monitor layout, resolved shell, pane count, config problems and the last 40 log lines, with `%APPDATA%`/`%USERPROFILE%` shortened to tokens so it can be pasted into a public issue.
- **Failed hotkey bindings are reported instead of swallowed:** `RegisterKey` records each failure as `label=value (reason)` and `RegisterHotkeys` reports the list through a startup tray tooltip, the **Config warnings** dialog/tray entry and the log. A failed `ToggleVisor` still falls back to `#sc029` so the visor stays reachable, but the fallback is reported rather than hidden.
- **Shell resolution reads only `[terminal.shell]`:** the welcome launch used to take the first `program = "..."` anywhere in `alacritty.toml`, so a commented-out shell or an unrelated table could win; the parser now tracks the current table header, ignores comments and accepts single- or double-quoted values. Backslash escapes in a double-quoted value (`C:\\Users\\...`) are undone, so the resolved path is a real path in the log and diagnostics. The resolved executable is quoted in the `-e` command, so a shell under `C:\Program Files\...` no longer splits at the space.

## Fixes
### Major
_None_

### Minor
- **A failed `WinMove` is no longer invisible:** tiling now goes through `MovePane`, which separates "the pane is already gone" (a race with a closing window, logged as `INFO`) from an invalid rectangle or a failed move (logged as `ERROR`), instead of discarding the result of `try WinMove` at 25 call sites.
- **Monitor migration is recorded:** when a monitor disappears, the log names the lost monitor ordinal and how many panes were migrated to the primary display.
- **`config.ini` is no longer rewritten by `IniWrite`:** consuming `FirstRun` used to call `IniWrite`, which converts the UTF-8 file to the system ANSI code page and can mangle non-ASCII comments. First-run consumption is now tracked by `%APPDATA%\alacritty\.first-run-consumed`, and the installer clears that marker whenever it restores a fresh `config.ini`. `FirstRun` is also consumed by the first successful launch in **every** shell path, which is what the docs always claimed: previously a PowerShell launch with `ShowHelpOnStart=tip` or `banner` left it set. The INI reader's real limitation is documented instead: values must stay ASCII because Windows only understands UTF-16 INI files as Unicode.
- **Unverified ZIP updates are refused:** `quake-update` fails closed when GitHub release notes carry no SHA-256 digest or a malformed token, refusing to extract unverified archives and printing the manual download link instead of proceeding with an unverified install; no bypass exists.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- `src/quake_alacritty.ahk`: added `InitLog`/`LogWrite`/`RotateLogIfNeeded`/`LogConfigProblems`, `MovePane`, `GetConfiguredShellInfo`, `FirstRunMarkerPath`/`MarkFirstRunConsumed`, `OpenLogFile`/`CopyDiagnostics`/`BuildDiagnosticsText`, and the two new tray entries; `ShowConfigWarnings` now includes binding failures.
- `src/quake_common.ps1`: added `Write-QuakeLog`, shared by the PowerShell helpers so one file explains a whole session.
- `src/update-check.ps1`: logs the check outcome (update available / up to date / failure / cache write failure).
- `src/install.ps1`: clears `.first-run-consumed` when it deploys or resets `config.ini`.
- `src/uninstall.ps1`: removes `.first-run-consumed`, `quake.log` and `quake.log.1`.
- `src/config.ini`: documents the ASCII-value rule and the first-run marker.
- `README.md`: documented the log, the two tray entries, the diagnostics report, binding-failure reporting, the ASCII limitation and the `[terminal.shell]`-only parser.
- `InstallKeybdHook true, true` is kept deliberately (documented in the source): the `$`-prefixed and context-sensitive bindings rely on it.
- **Automated test and linting harness**: added `tests/` with Pester 5 test suites (`QuakeCommon.Tests.ps1`, `Digest.Tests.ps1`), PSScriptAnalyzer static analysis rules (`PSScriptAnalyzerSettings.psd1`), and runner wrappers (`install-test-deps.ps1`, `run-lint.ps1`, `run-tests.ps1`, `run-selftest.ps1`, `run-workflow-checks.ps1`); tests are repository-only and not shipped in release archives (DEC-06).
- **Diagnostics CLI surface**: added `--selftest` and `--selftest-config <path>` flags to `quake_alacritty.ahk` along with `tests/run-selftest.ps1` runner to non-interactively validate configuration parsing, 17 hotkey bindings, shell resolution, and monitor detection without UI or side effects (DEC-06, DEC-07).
- **Continuous integration and provenance**: added `.github/workflows/ci.yml` running linting, Pester 5 suites, AutoHotkey v2 self-test, installer smoke dry-run, and workflow pin checks on Windows; pinned all GitHub Actions across workflows to immutable 40-character commit SHAs; added build provenance attestations (`actions/attest-build-provenance`) for release ZIPs verifiable via `gh attestation verify`.
- **WSL launch-only parity**: clarified WSL as launch-only in v0.14.0 (no helper scripts or update notices installed inside Linux distributions); bridged `QUAKE_SHOW_HELP` into WSL sessions via `WSLENV` (`QUAKE_SHOW_HELP/u`) without duplicating or overwriting existing flags; documented that `StartingDirectory` is Windows-only and does not apply to WSL working directories (DEC-05).
- **Security trust model and documentation parity**: added `SECURITY.md` documenting supported versions, trust model, installer touch points, install lifecycle, build provenance, and vulnerability reporting; updated `README.md` to reflect fail-closed update verification, WSL launch-only behavior, build provenance, and test suite documentation; added `Get-QuakeArchiveDigestFromNotes` pure parsing function to `src/quake_common.ps1`.

---

## [0.13.5] - 2026-10-28

## Features
### Major
_None_

### Minor
_None_

## Fixes
### Major
_None_

### Minor
- **A pane exiting in a background visor no longer steals focus:** `WatchdogCheck` re-tiled and then called `WinActivate` on the last remaining pane whenever a tracked window disappeared, in both isolated and hopping mode. If the visor was visible but you had switched to another application, a shell ending in the terminal yanked keyboard focus back out of that application. Focus is now reclaimed only when one of the visor's own panes owned the foreground window, mirroring the guard `HideVisorAndReturnFocus` already used; otherwise the layout re-balances silently.
- **Uninstalling no longer strands terminal windows:** `uninstall.ps1` stopped the AutoHotkey visor and then deleted files, but nothing ever touched `alacritty.exe`. A hidden visor left invisible panes and their shells running with no manager; a visible one left orphaned panes. The uninstaller now enumerates every Alacritty pane window (hidden ones included), prints the count and titles, and asks whether to close them. The default is **leave them open** — closing a terminal can destroy unsaved shell state — and panes that ignore `WM_CLOSE` within the grace period are reported and left running rather than force-killed. `-CloseTerminals` opts in without a prompt; `-NonInteractive` keeps the leave-open default.
- **Untitled panes are no longer invisible to the uninstaller:** `Get-QuakeTerminalWindows` treated "has a window title" as "is a pane". Alacritty derives its title from shell escape sequences, so a pane running `cmd`, a fresh PowerShell pane, or any shell that clears the title has an empty one — it was never enumerated, never received `WM_CLOSE`, and survived teardown while the uninstaller reported success. The same filter also counted framework windows (`MSCTFIME UI`, `Default IME`, `CiceroUIWndFrame`) as panes, so the prompt inflated one terminal into several. Panes are now identified the way `GetAlacrittyWindows` in the AHK already identifies them — class `Window Class`, no `WS_EX_TOOLWINDOW`, no owner — and the title is only a label. Survivors are tested by window handle instead of process, and the uninstaller ends by naming any `alacritty.exe` that is still alive, including processes with no window to close, so a stranded terminal can no longer disappear in silence.
- **A hotkey value with a trailing `; comment` now binds:** `IniRead` wraps `GetPrivateProfileString`, which keeps inline `;` text, so a hand-edited `ToggleVisor=#sc029 ; my note` reached `Hotkey()` as one unparseable string and the binding silently failed (the default install hid this, because the value the installer wrote matched the hardcoded fallback). Every hotkey read is now trimmed and cut at the first `;`, which is safe because an AutoHotkey hotkey string can never contain one.
- **Rejected config values are reported instead of silently dropped:** out-of-range `BorderGap` (0-10) or `VisorHeightPercent` (10-100), an unknown `MultiMonitorMode` or `ShowHelpOnStart`, and non-numeric values now produce a startup dialog and a **Config warnings** tray entry instead of quietly falling back to a default. `BorderGap=abc` previously threw inside the `[Appearance]` `try` block and discarded `BorderColor`, the visor height and both layout keys with it; the reads are now type-checked per key.

## Window Management & Multi-Monitor
- `WatchdogCheck` closure paths (isolated and hopping) capture foreground ownership before mutating tracked-window lists and gate the post-retile `WinActivate` on it; the foreground is tested against the pre-close list because the dying HWND is normally destroyed before the 250 ms tick observes it.

## Styling & Appearance
_None_

## Configuration & Tooling
- **Dead "portable mode" branch removed:** `install.ps1` skipped the "Installed Apps" registration whenever the deploy target differed from `%APPDATA%\alacritty`, but the target is hardcoded to that path and there is no `-TargetDir`, so the skip could never fire. Registration now happens for every non-symlink deployment. Real portable installs would require `-TargetDir` to be threaded through install state, the uninstaller and the shortcut; that is deliberately not done here.
- **The installer writes `config.ini` in the shape the template uses:** the keyboard-layout note above `ToggleVisor` is its own comment line instead of trailing the value, and inline comments on any `[Hotkeys]` value are moved above the key once, idempotently, including the layout note from a previous install.
- **Code and docs now agree on every bound:** `config.ini` and the README sample document `BorderGap` 0-10 and `VisorHeightPercent` 10-100 (the ranges the code has always accepted), `ShowHelpOnStart=first-run` is documented including its one-shot behaviour (`FirstRun` is consumed by the first launch whether or not the mode is active), `-VerifyVersion` is marked repository-only because release ZIPs ship no `CHANGELOG.md`, the ZIP update wording no longer promises a digest check for releases that publish none, and `1 → 2 → 3 → 4` no longer reads as a pane limit — 5+ panes are documented as two equal rows (`ceil(n/2)` on top).

---

## [0.13.4] - 2026-10-28

## Features
### Major
- **ZIP installs update themselves:** `quake-update` no longer dead-ends at a download link. For `sourceType=zip` it reads the newest published release, downloads the `quake-alacritty-vX.Y.Z.zip` asset over HTTPS, compares its SHA-256 with the digest published in the release notes, extracts it to `%TEMP%`, runs the extracted `src\install.ps1 -Shell keep -NonInteractive`, and removes the temporary folder. Configuration in `%APPDATA%\alacritty` is preserved. A missing archive, digest mismatch, `VERSION`/release disagreement, or non-zero installer exit aborts before anything is written and falls back to the manual link.

### Minor
- **`quake-update -Check` is source-aware:** clone installs are told to run `quake-update`; ZIP installs are told it will download and install, and releases without an archive point at the download page instead of promising an install that cannot happen.
- **A clone branch that lost its upstream repairs itself:** when `refs/remotes/<remote>/<branch>` exists, `update.ps1` runs `git branch --set-upstream-to` and continues instead of stopping.

## Fixes
### Major
_None_

### Minor
- **`quake-update` reported "already on the latest version" while the installed copy was behind the clone:** The repo update path treated "the pull moved no commits" as "the deployment is current". After a manual merge, a re-clone or an interrupted install, the clone could sit ahead while `%APPDATA%\alacritty\VERSION` stayed on an older release, so every later run stopped before the installer ran. It now compares the clone's `src\VERSION` (root `VERSION` for the pre-`src/` layout) against the deployed version and re-deploys when the install is older. Only an equal-or-newer deployment reports "already on the latest version".
- **Same version, different commit is now detected:** `VERSION` only moves at release prep, so commits merged between releases were invisible to the freshness gate. The gate now also compares the `gitCommit` recorded in `.install-state.json` with the clone's `HEAD` (prefix match, because the record is abbreviated), and re-deploys when they differ.
- **The missing-upstream message no longer recommends pushing:** it suggested `git push -u origin <branch>`, which would publish a read-only clone's local branch over `origin`. When no remote-tracking branch exists, it now names `git branch --set-upstream-to=origin/<branch> <branch>`.
- **Concurrent installs are rejected:** `install.ps1` and `uninstall.ps1` hold a session-local `Local\QuakeAlacrittyInstaller` mutex, so two updates (or an update racing an uninstall) can no longer interleave file copies, registry writes and AHK restarts. An abandoned mutex from a crashed run is adopted.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- `src/update.ps1`: added the deployed-vs-clone version gate (version + commit) to the no-op-pull path, the ZIP download/verify/extract/install path, upstream adoption, and source-aware `-Check` output.
- `src/quake_common.ps1`: `Invoke-QuakeUpdateCheck` now returns `DownloadUrl`, `ReleaseBody` and `CanAutoUpdate` alongside the version fields, resolved from the release's ZIP asset.
- `src/install.ps1`, `src/uninstall.ps1`: named-mutex guard around the whole run.
- `README.md`: documented ZIP self-update, the digest check and the abort/fallback behaviour under **Updating**, and added troubleshooting entries for a failed self-update.
- Bumped `VERSION` to `0.13.4`.

---

## [0.13.3] - 2026-10-26

## Features
### Major
_None_

### Minor
_None_

## Fixes
### Major
_None_

### Minor
_None_

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- `README.md`: documented antivirus/EDR quarantine — why heuristic engines flag an unsigned script that installs a keyboard hook, creates a Startup shortcut and edits shell profiles; how to verify the download by SHA-256 before allowing it; `-DryRun` as the review path; how an enterprise EDR network containment is reverted; and what a quarantine does *not* clean up.
- `.github/workflows/release.yml`: published release notes now include the SHA-256 of the ZIP asset, so a download can be verified against the release text instead of the file itself.
- Bumped `VERSION` to `0.13.3`.

---

## [0.13.2] - 2026-10-26

## Features
### Major
_None_

### Minor
_None_

## Fixes
### Major
- **First `Win + §` after a dependency-installing install:** The visor no longer fails with AutoHotkey's "Failed attempt to launch program or document: Action: <alacritty.exe>" dialog. `quake_alacritty.ahk` now resolves the real executable before every launch (optional `[General] AlacrittyPath` override → `PATH` → `%LOCALAPPDATA%\Programs\Alacritty` → `%ProgramFiles%\Alacritty`), caches it for the session, re-resolves once if a launch fails, and shows one actionable message instead of an unhandled error. Both the welcome/first-run command and normal splits use the resolver.
- **Installer no longer reports a false success:** `install.ps1` rebuilds `$env:Path` from the Machine and User registry values after winget, re-probes Alacritty and AutoHotkey, and only prints "AutoHotkey visor is running!" when the terminal actually resolves. Otherwise it prints an explicit one-time log-out/restart instruction; re-running the installer is not required.

### Minor
- The first-run/welcome marker is only consumed after the terminal actually starts, so a failed first launch still shows the welcome tip next time.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- `quake_common.ps1`: added `Reset-QuakeProcessPath` (registry `PATH` rebuild with case-insensitive dedupe; session-only entries are kept last) and `Get-QuakeAlacrittyExecutable` (shared resolver mirroring the AutoHotkey search order). `Get-QuakeAlacrittyVersion` now uses it.
- `install.ps1`: dependency probing, the ARP display icon and the final status message use the resolved executable instead of `Get-Command alacritty`; `PATH` is refreshed once after the winget block. `Get-QuakeAlacrittyVersion` now also reads Alacritty's redirected stdout, because PowerShell's call operator cannot capture `--version` from a GUI-subsystem executable.
- `quake_alacritty.ahk`: added `ResolveAlacrittyExecutable`, `LaunchAlacritty` and a clear not-found dialog; no bare `Run("alacritty.exe")` remains.
- `README.md`: documented the one-time log-out/restart case and the optional `AlacrittyPath` override.
- Bumped `VERSION` to `0.13.2`.

---

## [0.13.1] - 2026-10-26

## Features
### Major
_None_

### Minor
_None_

## Fixes
### Major
_None_

### Minor
_None_

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- Moved the runtime scripts, templates and version markers into `src/`; the repository root now keeps `Install.cmd`, `README.md`, `CHANGELOG.md`, `LICENSE` and `.github/`.
- `Install.cmd` launches `src\install.ps1`, and the release ZIP mirrors the repository layout (`Install.cmd` plus `src/`).
- `install.ps1` resolves `CHANGELOG.md` from the repository root and records the clone root (not `src/`) as `sourceDir`.
- `update.ps1` looks for `src\install.ps1` and falls back to the pre-0.13.1 root location for existing install states.
- **Upgrade note:** an existing Git clone install must run `.\src\install.ps1` once after pulling this change, because the 0.13.0 `quake-update` only looks for `install.ps1` at the clone root. ZIP installs are unaffected.
- Updated the release workflow and `README.md` for the new layout.
- Removed `docs/BUGS_AND_GOTCHAS.md`; the repository now ships only the files the installer needs.
- Purged `AGENTS.md` and `GEMINI.md` from the entire Git history — every commit, branch and tag was rewritten, so clones, release ZIPs and GitHub source archives no longer contain them. Both files stay gitignored local-only notes.
- Release notes are now read as UTF-8 in the release workflow, so em dashes and emoji from `CHANGELOG.md` no longer arrive mangled on the release page.
- **Upgrade note:** because the history was rewritten, an existing Git clone cannot fast-forward any more — re-clone the repository once (or install from the new ZIP) and run the installer again. ZIP installs are unaffected.
- Bumped `VERSION` to `0.13.1`.

---

## [0.13.0] - 2026-10-26

## Features
### Major
- **Background Update Check with Cached Notice**: `quake_alacritty.ahk` silently spawns `update-check.ps1` when the visor starts or is toggled, comparing the deployed `VERSION` with the newest published GitHub release. Results are cached in `%APPDATA%\alacritty\.update-check.json` and throttled to once per day after success (once per hour after a failure). The check is advisory only: nothing is downloaded, extracted or executed, and the terminal launch path never touches the network.
- **One-Word Update (`quake-update`)**: A new `update.ps1` plus `quake-update` shell command (PowerShell `$PROFILE` and Git Bash `~/.bashrc`) updates a Git clone with a fast-forward-only pull followed by the freshly pulled installer, and points ZIP installs at the release page because there is nothing to pull. `quake-update --check` (`-Check` in PowerShell) reports only. Dirty trees, detached HEADs, missing upstreams and missing Git stop with a plain message; nothing is stashed, reset or discarded.
- **Once-a-Day In-Terminal Notice**: `welcome.ps1` renders a single line from the local cache at startup — `⬆ Update available: vX (you have vY). Type 'quake-update'.` — at most once per calendar day and only when the cached release is newer than the deployed `VERSION`. Git Bash receives the same notice through the startup hook. Manual `quake-help` shows the line without consuming the daily marker; `QUAKE_SHOW_HELP=none` suppresses it.
- **Published Releases & Downloadable ZIP**: A new `.github/workflows/release.yml` runs on every `vX.Y.Z` tag, asserts that the tag, `VERSION` and newest `CHANGELOG.md` heading agree (and that the heading date is not in the future), builds `quake-alacritty-vX.Y.Z.zip` from an explicit script-only file list, and publishes a GitHub release whose notes are extracted verbatim from `CHANGELOG.md` with a compare link to the previous tag. `Install.cmd` gives ZIP users a double-click launcher that forwards flags to `install.ps1` and keeps the window open only on failure.
- **Release-Based Update Checks**: `install.ps1 -CheckForUpdates`, `update.ps1` and the background cache now read `https://api.github.com/repos/orgNero/quake-alacritty/releases/latest` instead of the tip of `main`. A tag without a published release is never advertised, and an empty release list reports "No published release found yet." instead of falling back to in-progress branch code.

### Minor
- `quake-update` reports the new version after a successful repo update and reminds the user to toggle the visor to retile.
- The installer records `sourceType` (`repo` or `zip`) and `sourceDir` in `.install-state.json` so the updater knows which path applies.
- `uninstall.ps1` removes the update cache, the once-a-day notice marker and the update scripts alongside the other deployed artifacts.

## Fixes
### Major
- _None_

### Minor
- A failed update check now keeps the last known release version in the cache while recording a short `lastError`, so a transient offline period does not erase an already-known update.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- Bumped `VERSION` to `0.13.0`.
- Added `update-check.ps1`, `update.ps1` and the shared `Invoke-QuakeUpdateCheck` implementation in `quake_common.ps1`; `install.ps1`, the background checker and the updater share one result shape and one compare helper.
- Added `.github/workflows/release.yml`, which uses only `actions/checkout` plus the runner's preinstalled `gh`.
- Added `*.cmd text eol=crlf` to `.gitattributes` so `Install.cmd` keeps CRLF in the repository, on Windows checkouts and inside the release ZIP.
- Documented the ZIP quick start, `quake-update`, the startup notice, the new update-check source, Mark-of-the-Web/SmartScreen behavior and the required `-ExecutionPolicy Bypass` invocation in `README.md`.
- Recorded the release/ZIP and update-API traps in `docs/BUGS_AND_GOTCHAS.md`.

---

## [0.12.1] - 2026-10-25

## Features
### Major
_None_
### Minor
_None_

## Fixes
### Major
- **Visor Hide Focus Handoff (`Win + §`)**: Dismissing the visor now returns keyboard focus to the window that was active before it was summoned. The previous implementation hid every pane with `WinHide`, which maps to `ShowWindow(SW_HIDE)` and does not deactivate the window, so the invisible terminal could remain the foreground window and keep swallowing keystrokes. Added foreground tracking (`g_VisorReturnHwnd`), a pre-hide activation step, post-hide verification with a `SwitchToThisWindow` fallback, and a Z-order fallback when the remembered window was closed or minimized while the visor was open. Focus is only reclaimed when a pane being hidden owns it, so switching to another app with the visor open is never overridden.

### Minor
_None_

## Window Management & Multi-Monitor
- Isolated multi-monitor mode now returns focus to the remembered window even when it lives on another display; panes on other monitors are never used as a return target, and hiding a visor whose panes do not own focus leaves the focused window untouched.

## Styling & Appearance
_None_

## Configuration & Tooling
- Documented hidden-foreground behavior and the focus-handoff helpers in `docs/BUGS_AND_GOTCHAS.md` §8.
- README shortcut reference and feature list now state that hiding the visor restores the previous window's focus.

---

## [0.12.0] - 2026-10-24

## Features
### Major
- **Idempotent Upgrade Path (`install.ps1`)**: Re-running the installer is now an explicit, safe upgrade instead of a blind reinstall. The script reads a canonical `VERSION`/`CONFIG_SCHEMA`, detects existing installs through `%APPDATA%\alacritty\.install-state.json` (falling back to the deployed script for legacy installs), reports "Existing install found (vX) -> upgrading to vY", and warns before installing an older version over a newer one.
- **Config Preservation by Default (`config.ini`, `alacritty.toml`)**: Existing user configuration is no longer clobbered. `config.ini` is merged by appending only missing sections/keys (comments, ordering and user edits untouched), `alacritty.toml` is only patched when a shell is explicitly supplied, and every modification is preceded by a timestamped `.bak` backup. `-ResetConfig` performs a deliberate factory reset.
- **Graceful Teardown & Uninstaller Parity**: Process detection now uses `Get-CimInstance Win32_Process` (the `Get-Process ... CommandLine` check never worked in Windows PowerShell 5.1) and validates the parsed script path against the deployed and repository copies. Running instances receive `WM_CLOSE` first so AHK `OnExit` cleanup can destroy seam overlays, with a force-kill fallback after a grace period. Both `install.ps1` and `uninstall.ps1` share the same logic through the new `quake_common.ps1`.
- **Windows "Installed Apps" Registration**: Deployments write a per-user Add/Remove Programs entry (`HKCU\...\Uninstall\QuakeAlacritty`) with `DisplayVersion`, `InstallLocation`, `EstimatedSize`, `UninstallString`/`QuietUninstallString`, and `NoModify`/`NoRepair`. The entry is refreshed on every upgrade, skipped for symlink/portable deployments, and deleted unconditionally by the uninstaller.

### Minor
- **`-UpgradeDependencies`**: Opt-in dependency upgrades. Reports installed Alacritty, AutoHotkey v2 and Nerd Font versions alongside winget-reported availability, then runs `winget upgrade` per package. Plain installs remain install-only.
- **`-CheckForUpdates` / `-PassThru`**: Advisory update check against the raw `VERSION` on the default branch with a 3-second timeout, semver validation, TLS 1.2 and no-cache headers. It never downloads or executes anything and can run standalone (with `-PassThru` for CI consumers).
- **`-DryRun`**: Lists every planned file write, backup, shortcut, registry key, profile edit, package upgrade and process action without applying it (explicitly not `ShouldProcess`/`-WhatIf` semantics).
- **`-VerifyVersion`**: Fails with a clear message when `VERSION`, the newest `CHANGELOG.md` heading and (when tags exist) the nearest git tag disagree.
- **Configurable Starting Directory (`StartingDirectory=~`)**: Terminal windows previously inherited the AutoHotkey script's working directory (`%APPDATA%\alacritty`). Now defaults to the user home directory (`%USERPROFILE%` / `~`) across all shells (PowerShell, WSL, Git Bash) and is fully customizable in `config.ini` (`StartingDirectory` supports `~`, environment variables like `%USERPROFILE%\repos`, or absolute paths with safe fallback).

- **Git Bash `quake-help` and Startup Hint Support**: Extended `ShowHelpOnStart` to Git Bash sessions via environment signaling (`QUAKE_SHOW_HELP`) and registered `quake-help` / `quake-env` in `~/.bashrc`. Git Bash terminal launches now display the starter hint (`💡 Tip: Type 'quake-help' to view keyboard shortcuts`) matching PowerShell parity without startup lag. `uninstall.ps1` cleanly removes both registrations.
## Fixes
### Major
- **Multi-Path Git Bash Discovery & Startup Crash Prevention (`install.ps1`)**:
  - `install.ps1` previously only scanned hardcoded standard paths for `bash.exe` and defaulted to `C:\Program Files\Git\bin\bash.exe` if not found. Systems with custom Git install directories (e.g. `C:\Users\<user>\Program\Git`) received an invalid path in `alacritty.toml`, causing Alacritty to crash immediately upon launch with OS error 5 (`Access Denied`).
  - Added robust detection: registry queries (`HKLM`/`HKCU` `Software\GitForWindows\InstallPath`), deriving install root from `git.exe` in PATH (`Get-Command git.exe`), common installation directories, and interactive validation/fallback before modifying `alacritty.toml`.
- **AutoHotkey `TargetError` Crash Guard on Visor Open (`quake_alacritty.ahk`)**:
  - If a terminal process crashes or exits prematurely during cold start (e.g. from an invalid shell binary or early exit), AutoHotkey threw an unhandled `TargetError: Target window not found` on `WinSetAlwaysOnTop(1, "ahk_id " hwnd)` / `WinShow` / `WinMove`.
  - Wrapped `WinShow`, `WinSetAlwaysOnTop`, `WinMove`, `WinHide`, and `WinActivate` in defensive `try` blocks and guarded window assignment arrays with `WinExist` to prevent AHK runtime modal crashes.

### Minor
- **Headless "keep" Configuration**: `keep` is now accepted by the `-Shell` `ValidateSet`, so scripted/CI upgrades can preserve configuration. Previously only the interactive menu could select it.
- **Silent `ToggleVisor` Rewrite**: The toggle hotkey is only rewritten when `-KeyboardLayout` is explicitly supplied (or chosen interactively); preserving configuration no longer silently resets a user-rebound hotkey to `#sc029`.
- **Uninstaller Artifact Leak**: `uninstall.ps1` now deletes `.install-state.json`, `VERSION`, `CONFIG_SCHEMA`, `quake_common.ps1`, timestamped `.bak` files (when removing configs) and the HKCU uninstall key, instead of relying on the folder being empty and leaking the directory, metadata and a stale "Installed Apps" entry.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- Added repository `VERSION` (`0.12.0`) and `CONFIG_SCHEMA` (`1`) as the single source of truth for release and configuration-schema identity.
- Added `quake_common.ps1` (shared version, install-state, process-detection, teardown and INI-merge helpers) and deployed it alongside the other application files.
- `quake_alacritty.ahk` now reads `A_ScriptDir\VERSION` at startup for the tray tooltip and "Quake Alacritty vX" tray menu label, registers `OnExit` cleanup to remove orphan seam overlays, and handles `WM_CLOSE` by exiting through `OnExit`.
- `welcome.ps1` shows the deployed version in the `quake-help` cheat sheet title.
- Documented upgrades, `-DryRun`, `-ResetConfig`, dependency upgrades, update checks, version verification and the new metadata files in `README.md`.

---

## [0.11.3] - 2026-10-23

## Features
### Major
_None_
### Minor
_None_

## Fixes
### Major
_None_
### Minor
- **`Ctrl + Insert` Copy Support**: Alacritty ships no default `Ctrl + Insert` binding, so copying a mouse selection silently did nothing (the keystroke was forwarded to the shell as an unmapped escape sequence). Added explicit `[keyboard]` bindings: `Ctrl + Insert` → `Copy` and `Shift + Insert` → `Paste`, matching Windows Terminal and standard Bash terminal behavior.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- Documented the clipboard shortcuts (`Ctrl + Insert` / `Ctrl + Shift + C`, `Shift + Insert` / `Ctrl + Shift + V`) in the `README.md` shortcuts reference.

---

## [0.11.2] - 2026-10-23

## Features
### Major
_None_
### Minor
- **Feature Request Issue Template (`.github/ISSUE_TEMPLATE/feature_request.md`)**: Added a structured GitHub issue template to guide user feature proposals. Includes dedicated sections for problem/workflow friction, proposed solution, configuration settings, alternatives considered, technical considerations/OS friction, and mockups.
- **System Tray Context Menu (`A_TrayMenu`)**: Added a native Windows notification area context menu to `quake_alacritty.ahk` providing quick 1-click access to report bugs/request features, open documentation, reload the script, or exit.
- **In-Session Feedback Reminders (`welcome.ps1`, `install.ps1`)**: Added subtle, non-intrusive issue tracker reminders to the bottom of the `quake-help` cheatsheet, direct issue link in `quake-env` clipboard diagnostics, and post-installation completion summary in `install.ps1`.
- **In-Repo Feedback & Issue Guidelines (`README.md`)**: Added dedicated `## 💬 Feedback & Issues` section with direct template links and repository header status badges.

## Fixes
### Major
_None_
### Minor
_None_

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- Added `.github/ISSUE_TEMPLATE/feature_request.md` pre-populated with Conventional Commits title prefix (`feat: `) and `enhancement` label.
- Updated `install.ps1` completion output to surface issue reporting instructions alongside the uninstaller command.

---

## [0.11.1] - 2026-10-20

## Features
### Major
_None_
### Minor
- **Native `Alt + F4` Hotkey Mapping**: Mapped `!F4` inside Alacritty directly to `CloseSplit()`, providing instant (0ms) closing, dynamic grid rebalancing, and divider cleanup identical to `Alt + W`.

## Fixes
### Major
- **Orphan Seam Divider Cleanup on External Close (`Alt + F4`, `exit`)**: Fixed a bug where closing terminals via `Alt + F4`, shell `exit`, or external process termination left cyan seam divider outlines permanently drawn on screen over the desktop. Introduced a lightweight background watchdog timer (`WatchdogCheck`, 250ms) that detects window destruction and immediately purges orphan dividers if all terminals on a monitor close, or automatically rebalances remaining panes if other splits are still open.
### Minor
_None_

## Window Management & Multi-Monitor
- Added reentrancy guard (`g_LayoutLock`) preventing concurrent watchdog execution during active split spawning, manual closing, or visor tiling operations.
- Added automatic divider cleanup to `SyncMonitorWindows` when dead windows are pruned to zero on an isolated monitor.
- Symmetrical remaining window focus activation in hopping mode on split close.

## Styling & Appearance
_None_

## Configuration & Tooling
- Documented `Alt + F4` alongside `Alt + W` across `README.md` and `config.ini`.
- Clarified in `README.md` that running the automated quick start installer (`install.ps1`) does not require installing any prerequisites beforehand (all dependencies are checked and installed automatically via `winget`).
- Added comprehensive root cause analysis and technical mitigation documentation to `docs/BUGS_AND_GOTCHAS.md` (Sections 13 & 14).

---

## [0.11.0] - 2026-10-20

## Features
### Major
_None_
### Minor
- **Environment Diagnostics Helper (quake-env)**: Added quake-env command to welcome.ps1 and PowerShell $PROFILE integration. Inspects Windows 11 build, AutoHotkey v2 version, Alacritty version, and multi-monitor setup (resolutions and primary monitor), formats the output in clean GitHub-flavored Markdown, and automatically copies it to the system clipboard.
- **Frictionless Bug Report Issue Template (.github/ISSUE_TEMPLATE/bug_report.md)**: Embedded a quick one-liner and quake-env instructions under the ## Environment section of the GitHub bug report template, enabling users to generate and paste complete diagnostics in seconds.

## Fixes
### Major
_None_
### Minor
_None_

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- Registered quake-env function alongside quake-help in install.ps1.
- Updated uninstall.ps1 to cleanly remove both quake-help and quake-env registrations from $PROFILE.
- Updated in-repo documentation in README.md.

---

## [0.10.0] - 2026-10-20

## Features
### Major
- **Cross-Monitor Visor Relocation & Workspace Swapping (`Alt + Ctrl + Left / Right`)**: Added dynamic multi-monitor visor migration allowing users to shift or swap their active terminal cluster across physical monitors without closing or restarting shells.
  - Supports both empty display migration (moving all windows and seam dividers to the target screen) and occupied display swapping (atomic pairwise exchange of terminal pools between screens).
  - Automatically sorts displays by physical X-coordinate (`mL`) rather than arbitrary Windows monitor IDs, ensuring directional arrows always map accurately to physical left/right desktop layouts.
  - Safely clamps at outer monitor boundaries to prevent accidental wraparound disorientation.
  - Full compatibility with both `MultiMonitorMode=isolated` (per-monitor workspaces) and `MultiMonitorMode=hopping` (roaming single pool).
### Minor
- **In-Terminal Cheat Sheet Synchronization (`welcome.ps1`)**: Added `Alt + Ctrl + Left/Right` to the quickstart cheat sheet table and patched the `config.ini` parser to strip inline comments.

## Fixes
### Major
- **Multi-Monitor Swap Reversion Fix (`TileAlacritty`)**: Prevented `SyncMonitorWindows` from checking physical window positions and reverting array swaps before `WinMove` coordinates are applied during `MoveVisorDirection`.
- **Windows OS Native Hotkey Hijack Mitigation (`!^Left` / `!^Right`)**: Replaced `Win + Shift + Left / Right` with `Alt + Ctrl + Left / Right`. In Windows 11, `Win + Shift + Left / Right` is natively hooked by DWM/Explorer at the shell level to move single windows between monitors, bypassing non-elevated user-mode keyboard hooks and preventing full-visor swapping. Defaulting to `Alt + Ctrl` cleanly avoids OS interception while aligning with the internal `Alt` modifier navigation hierarchy.

### Minor
- **Inline Comment Sanitization in Help Banner**: Fixed an issue where inline comments in `config.ini` (e.g. `ToggleVisor=#sc029 ; Win + Â§`) were erroneously parsed as modifier tokens by `welcome.ps1`.

## Window Management & Multi-Monitor
- Implemented physical monitor spatial sorting (`MoveVisorDirection`) using `MonitorGet` coordinates.
- Preserves and swaps per-monitor layout states (`g_MonitorTileLayout`, `g_MonitorTwoPaneLayout`, `g_MonitorSinglePaneSide`) during cross-monitor relocation.
- Re-tiles destination windows with `MonitorGetWorkArea` and updates click-through seam divider GUIs (`-DPIScale`) on both source and destination monitors.

## Styling & Appearance
_None_

## Configuration & Tooling
- Added `[Hotkeys] MoveVisorLeft` (`!^Left`) and `MoveVisorRight` (`!^Right`) to `config.ini` and `README.md`.

---
## [0.9.0] - 2026-10-20

## Features
### Major
- **Interactive CLI Setup Wizard (`install.ps1`)**: Introduced a guided CLI setup wizard prompting users for prerequisite installations (Alacritty, AHK v2, Nerd Font via winget), default shell configuration (PowerShell, WSL Bash, Git Bash), keyboard layout mapping (Nordic `Win + §` vs. US ANSI `` `Win + ` ``), and Windows startup integration.
- **Dedicated Uninstaller (`uninstall.ps1`)**: Added a clean uninstallation script that stops running Quake Alacritty processes, removes startup shortcuts, unregisters profile hooks from `$PROFILE`, and removes deployed application scripts while allowing users to keep or delete their custom configuration files.
### Minor
- **Shell-Agnostic Launch Execution (`LaunchTerminalProcess`)**: Patched `quake_alacritty.ahk` to resolve `GetConfiguredShell()` from `alacritty.toml`. Non-PowerShell shells (e.g. `wsl.exe`, `bash.exe`) bypass PowerShell-specific startup flags (`-NoLogo -NoExit ... welcome.ps1`), allowing custom shells to launch cleanly without getting overridden.
- **Headless / Scripted Installer Flags**: Added automated parameter support (`-Shell`, `-KeyboardLayout`, `-InstallDependencies`, `-CreateStartupShortcut`, `-NonInteractive`) to `install.ps1` for unattended and CI deployments.

## Fixes
### Major
- **Non-PowerShell Startup Hijack**: Fixed an issue where `ShowHelpOnStart=tip` (or `FirstRun=true`) would force Alacritty to launch with `powershell.exe -e welcome.ps1` even when a user explicitly configured Bash or WSL in `alacritty.toml`.
### Minor
- **Windows PowerShell 5.1 BOM & Parser Resiliency**: Ensured installer and uninstaller `.ps1` files maintain proper UTF-8 BOM encoding and safe expression handling, preventing Windows-1252 ANSI character corruption and token parsing exceptions.

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
_None_

## Configuration & Tooling
- **Deploy Uninstaller**: `install.ps1` automatically deploys `uninstall.ps1` to `%APPDATA%\alacritty\uninstall.ps1`.
- **Automated Shell Injection**: Configures `[terminal.shell]` program and args dynamically in `alacritty.toml` during installation.
- **Keyboard Layout Localization**: Automatically annotates and configures `ToggleVisor` in `config.ini` for Nordic (`#sc029`) and US (`#sc029` / backtick) keyboard users.

---

## [0.8.0] - 2026-10-20

## Features
### Major
- **50/50 Full-Screen Horizontal Split (`TwoPaneLayout=top-bottom`)**: Added full-screen 50/50 horizontal dual-pane tiling with two 100% width panes stacked top and bottom with a pixel-perfect click-through horizontal divider seam.
### Minor
- **5-Mode 2-Pane Live Layout Cycling (`Alt + L`)**: Seamlessly integrated `top-bottom` into dynamic layout rotation (`side-by-side-visor` -> `side-by-side-full` -> `top-bottom` -> `left-stacked` -> `right-stacked`).
- **Smooth 2<->3 Pane Spawn and Despawn Transitions**: Spawning a 3rd pane (`Alt + Enter`) from `top-bottom` smoothly transitions into `top` master orientation without jarring window reordering; closing a pane from `top` or `bottom` 3-pane layouts automatically collapses into `top-bottom`.

## Fixes
_None_

## Window Management & Multi-Monitor
- Symmetrical horizontal work area division (`MonitorGetWorkArea`) maintaining exact DPI scale and click-through seam overlay alignment for horizontal splits.

## Styling & Appearance
_None_

## Configuration & Tooling
- **Configuration Option in `config.ini`**: Added `top-bottom` (with aliases `horizontal-full` and `horizontal`) to `[Appearance] TwoPaneLayout`.

## [0.7.0] - 2026-10-20

## Features
### Major
- **Sleek Startup Help Command Hint (`ShowHelpOnStart=tip`)**: Replaced full-table startup dumping with a clean, unobtrusive 1-line reminder (`ðŸ’¡ Tip: Type 'quake-help' to view keyboard shortcuts`) on every terminal launch (both visor cold starts and splits).
- **Interactive Quickstart Cheat Sheet on Demand (`quake-help`)**: Running `quake-help` anytime in any terminal session displays the complete 20-line ANSI quickstart cheat sheet box.
### Minor
- **Configurable Help Display Modes**: Added `[General] ShowHelpOnStart` supporting `tip` (sleek 1-line hint on start, default), `banner` (full table on start), and `none` (completely silent startup).
- **Centralized Terminal Launcher (`LaunchTerminalProcess`)**: Consolidated terminal invocation into a unified launcher across visor toggling and split creation.

## Fixes
### Major
- **PowerShell 5.1 ANSI Quote Parsing Fix (`welcome.ps1`)**: Resolved parser crash (`Unexpected token 'Å’'`) occurring in Windows PowerShell 5.1 when executing `welcome.ps1`. Replaced raw multibyte Unicode box characters with ASCII-safe `[string][char]0x...` definitions and ensured UTF-8 with BOM (`EF BB BF`) output encoding.
### Minor
_None_

## Window Management & Multi-Monitor
_None_

## Styling & Appearance
- **Cheat Sheet Label Polish**: Aligned visor shortcut description in `welcome.ps1` to reflect mouse-aware per-display toggling.

## Configuration & Tooling
- **Configuration Option in `config.ini`**: Added `[General] ShowHelpOnStart=tip` with documentation in `config.ini` and `README.md`.

---

## [0.6.0] - 2026-10-20

## Features
### Major
- **Independent Per-Monitor Terminal Workspaces (`MultiMonitorMode=isolated`)**: Each physical monitor now maintains its own isolated terminal workspace (`g_MonitorWindows := Map()`). Toggling the visor (`Win + Â§`) on one display strictly shows or hides only that display's terminals without disrupting terminals on other screens.
- **Display Topology Safety & Migration (`WM_DISPLAYCHANGE`)**: Added automatic event listener for Windows message `0x007E` (`WM_DISPLAYCHANGE`). If a secondary monitor is unplugged, disconnected, or enters sleep mode, any orphaned terminals belonging to it are automatically migrated to the primary display.
### Minor
- **Per-Monitor Divider Isolation**: Cyan seam dividers are now tracked independently per monitor (`g_MonitorDividers[targetMon] := []`). Tiling, showing, or hiding splits on one display never affects or flickers divider lines on other displays.
- **Per-Monitor Layout Memory**: Tile layouts (`TileLayout`), 2-pane modes (`TwoPaneLayout`), and half-screen states (`SinglePaneSide`) are tracked per display, allowing different layout presets (e.g. `left-stacked` on a secondary portrait display and `bottom` master on an ultrawide display).
- **Directional Navigation & Swapping Monitor Boundary Containment**: Confined `FocusDirection` (`Alt + Arrows`), `SwapDirection` (`Alt + Shift + Arrows`), and `RotateWindows` (`Alt + Shift + Space`) to the active display so split navigation never jumps unintentionally across physical screens.

## Fixes
### Major
_None_
### Minor
- **Display Drag Reassignment**: Added detection in `SyncMonitorWindows` for visible terminals dragged across monitors (or moved via `Win + Shift + Arrows`), seamlessly reassigning their tracking to the destination monitor.

## Window Management & Multi-Monitor
- **Partitioned Window Synchronization**: Implemented `SyncMonitorWindows(targetMon)` replacing the single-pool array with monitor-keyed partition lists while preserving backward compatibility for users configuring `MultiMonitorMode="hopping"`.
- **First-Run Banner per Monitor**: Ensured `LaunchNewTerminal(targetMon)` properly hooks first-run welcome banners on whichever monitor first summons the terminal.

## Styling & Appearance
- **Zero-Flicker Multi-Screen Seam Rendering**: Partitioned divider creation and destruction so redrawing dividers on one monitor does not destroy or blink dividers on other active monitors.

## Configuration & Tooling
- **Default Multi-Monitor Mode in `config.ini`**: Set `[General] MultiMonitorMode=isolated` as the default mode in `config.ini` with documentation for `isolated` and `hopping` options.

---

## [0.5.0] - 2026-10-18

## Features
### Major
- **Configurable Multi-Pane Terminal Layouts (`TileLayout` & `TwoPaneLayout`)**: Introduced 4-cardinal 3-pane master orientations (`bottom`, `top`, `left`, `right`) and configurable 2-pane modes (`side-by-side-visor`, `side-by-side-full`, `left-stacked`, `right-stacked`).
- **Live Layout Cycling (`Alt + L`)**: Added on-the-fly layout cycle shortcut (`CycleLayout=!l`) allowing live toggling between 2-pane modes and 3-pane master orientations without restarting or editing configuration files.
### Minor
- **Half-Screen Stacked Workspaces**: Added `left-stacked` and `right-stacked` 2-pane layouts that occupy 50% screen width while leaving the opposite half unobstructed for viewing browser documentation or IDEs.
- **Cheat Sheet & Banner Integration**: Updated `welcome.ps1` and `quake-help` to include the `Alt + L` layout cycle shortcut.

## Fixes
### Major
_None_
### Minor
- **Deterministic Directional Tie-Breaking**: Resolved equidistant centroid ambiguity in `FocusDirection` and `SwapDirection` across asymmetrical master layouts (preferring higher panes on horizontal navigation and leftmost panes on vertical navigation).

## Window Management & Multi-Monitor
- **Dynamic Spawning & Despawning Transitions**: Spawning a 3rd pane (`Alt + Enter`) from `left-stacked` or `right-stacked` expands into the opposite half as a full-height master (`right` or `left` layout). Closing a stacked pane (`Alt + W`) preserves the remaining terminal on its half-screen column (`50%` width, `100%` height) without snapping back to a full-width visor.
- **Cold-Start Slot Stability**: Aligned spatial `(Y, X)` coordinate reading order in `TileAlacritty()` across all 4 cardinal master orientations so script reloads (`Alt + Ctrl + R`) maintain pane slot stability.

## Styling & Appearance
- **Clean Half-Screen Boundary Seams**: Configured `CreateDivider` to render only internal divider seams between stacked panes in half-screen modes, avoiding intrusive outer borders against background desktop windows.

## Configuration & Tooling
- **Configuration Options in `config.ini`**: Added `[Appearance] TileLayout=bottom`, `[Appearance] TwoPaneLayout=side-by-side-visor`, and `[Hotkeys] CycleLayout=!l`.

---

## [0.4.0] - 2026-10-16

## Features
### Major
- **In-Terminal First-Run Welcome Banner (`welcome.ps1`)**: Renders a persistent ANSI quickstart cheat sheet directly inside the initial terminal buffer on cold start when `FirstRun=true` in `config.ini`, replacing transient OS notifications.
### Minor
- **Session & Profile Help Command (`quake-help`)**: Introduced `quake-help` command in PowerShell sessions allowing users to redisplay the quickstart cheat sheet anytime on demand.
- **Dynamic Hotkey Introspection**: The welcome cheat sheet dynamically parses `config.ini` to display custom user keybindings with clean human-readable labels.

## Fixes
### Major
_None_
### Minor
_None_

## Window Management & Multi-Monitor
- **First-Run Cold Start Launch Hook**: Integrated banner invocation into `ToggleVisor()` when `windows.Length == 0` and `g_FirstRun == true`, automatically writing `FirstRun=false` to `config.ini` so subsequent splits and future visor toggles spawn standard shells.
- **Shell Resolution (`GetDefaultShell`)**: Added automatic detection of configured shell in `alacritty.toml` to support `pwsh.exe` and `powershell.exe` with `-NoLogo -NoExit -ExecutionPolicy Bypass`.

## Styling & Appearance
- **Electric Cyan ANSI Theming**: Designed the cheat sheet using Unicode box-drawing borders and electric cyan (`#38bdf8`) ANSI color sequences aligned with Quake Alacritty's seam divider theme.

## Configuration & Tooling
- **Automated Deployment & Profile Integration (`install.ps1`)**: Updated `install.ps1` to deploy `welcome.ps1` to `%APPDATA%\alacritty\` and register the `quake-help` helper function in the user's PowerShell `$PROFILE`.

---

## [0.3.2] - 2026-10-15

## Features
### Major
_None_
### Minor
_None_

## Fixes
### Major
_None_
### Minor
- **Cold-Start Visor Focus (`Win + Â§`)**: Automatically shift keyboard typing focus via `WinActivate` to the newly launched Alacritty terminal on initial cold start, preventing focus from remaining on background desktop applications.

## Window Management & Multi-Monitor
- **Adaptive Cold-Start Polling**: Extended initial window appearance polling in `ToggleVisor()` to accommodate GPU context initialization during fresh process launch before asserting window focus.

## Styling & Appearance
_None_

## Configuration & Tooling
_None_

---

## [0.3.1] - 2026-10-15

## Features
### Major
_None_
### Minor
_None_

## Fixes
### Major
_None_
### Minor
- **Split Focus on Creation (`Alt + Enter`)**: Automatically shift keyboard typing focus to newly spawned Alacritty split terminals using `WinActivate` after dynamic grid retiling, preventing focus from remaining stuck in the parent pane.

## Window Management & Multi-Monitor
- **Live HWND Differential Tracking**: Enhanced `SpawnSplit()` to capture pre- and post-launch window sets, accurately isolating the new window ID and ensuring reliable focus transfer across multi-monitor setups.

## Styling & Appearance
_None_

## Configuration & Tooling
_None_

---

## [0.3.0] - 2026-10-15

## Features
### Major
- **Unified Configuration Engine (`config.ini`)**: Introduced centralized `.ini` configuration for Quake Alacritty wrapper behavior. Users can now customize hotkeys, seam borders, and visor height without modifying AutoHotkey scripts.
### Minor
- **Dynamic Hotkey Registration**: Replaced static AutoHotkey declarations with dynamic `Hotkey()` bindings, allowing any visor shortcut (including `ToggleVisor`, `SplitWindow`, `CloseWindow`, `Retile`, directional focus navigation, pane swapping, and cyclic rotation) to be rebound from `config.ini`.
- **Configurable Visor Coverage**: Added `VisorHeightPercent` setting in `config.ini` to let users adjust the top visor row coverage (from 10% to 100% of work area height).

## Fixes
### Major
_None_
### Minor
- **Configuration Preservation on Reinstall**: Updated `install.ps1` to prevent overwriting existing `%APPDATA%\alacritty\config.ini` during standard deployments, preserving user preferences across updates.

## Window Management & Multi-Monitor
- **Dynamic Layout Height**: `TileAlacritty()` dynamically calculates top row visor height based on `VisorHeightPercent` from `config.ini`.

## Styling & Appearance
- **Customizable Seam Borders**: Border gap thickness (`BorderGap`) and hex color (`BorderColor`) are now loaded directly from `config.ini` and applied dynamically to click-through divider GUIs.

## Configuration & Tooling
- **Deployment & Schema**: Added default `config.ini` template to repository and updated `install.ps1` to deploy `config.ini` alongside `alacritty.toml` and `quake_alacritty.ahk`.

---

## [0.2.0] - 2026-10-15

## Features
### Major
_None_
### Minor
- **Pane Position Swapping (`Alt + Shift + Arrows`)**: Swap the active terminal pane with its adjacent neighbor (left, right, up, down) using geometric center-point proximity calculation and continuous keyboard focus retention.
- **Cyclic Pane Rotation (`Alt + Shift + Space`)**: Cyclically rotate all pane positions clockwise across the active grid layout with zero directional ambiguity.
- **Development Script Reload (`Alt + Ctrl + R`)**: Instant in-process AutoHotkey reload for immediate development feedback and configuration updates without terminal intervention.

## Fixes
### Major
_None_
### Minor
_None_

## Window Management & Multi-Monitor
- **Instant Snap Performance (`SetWinDelay -1`)**: Disabled artificial AutoHotkey window delays (`SetWinDelay -1`, `SetControlDelay -1`), eliminating 100ms pauses between individual `WinMove` / `WinShow` calls for instantaneous pane swapping.
- **Adaptive Split Spawning**: Replaced static `Sleep 350` and `Sleep 200` delays in `Alt + Enter`, `Alt + W`, and `#Â§` with adaptive 15ms polling loops, shaving up to ~250ms off terminal split launch and collapse times.

## Styling & Appearance
_None_

## Configuration & Tooling
_None_

---

## [0.1.0] - 2026-10-14

## Features
### Major
- **Drop-Down Visor (`Win + Â§`)**: Global hotkey toggling terminal visor from top of screen on the display currently holding the mouse cursor; seamlessly hops screens if already open elsewhere.
- **Smart Dynamic 2Ã—2 Tiling (`Alt + Enter`, `Alt + W`, `Alt + R`)**:
  - Automatically balances layouts for 1 (top visor), 2 (top split), 3 (T-split), and 4 (2Ã—2 quad grid) terminals.
  - Automatically rebalances and collapses splits when closing any pane with `Alt + W`.

### Minor
- **Keyboard Pane Navigation (`Alt + Arrows`)**: Move active typing focus between left/right and top/bottom panes without touching the mouse.
- **Automated PowerShell Installer (`install.ps1`)**: Streamlined installation script supporting winget dependency installation, configuration directory setup, symbolic links, and Windows Startup shortcut generation.

## Fixes
### Major
_Initial release_
### Minor
_Initial release_

## Window Management & Multi-Monitor
- Multi-monitor coordinate detection with per-monitor DPI scaling awareness (`-DPIScale`).
- Taskbar work area awareness via `MonitorGetWorkArea` to support left/right/custom taskbar docking.

## Styling & Appearance
- Windows 11 acrylic blur effect and 0.70 background opacity via Alacritty config.
- Click-through electric cyan seam dividers (`+E0x20` / `WS_EX_TRANSPARENT`) rendered exclusively between neighboring panes with no outer border bleed.

## Configuration & Tooling
- Base `alacritty.toml` configuring JetBrainsMono Nerd Font, window padding, and decorations.
- Configurable global variables for border thickness (`g_BorderGap`) and seam color (`g_BorderColor`) in `quake_alacritty.ahk`.
