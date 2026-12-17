[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$repo = Split-Path $PSScriptRoot -Parent
$workflowsDir = Join-Path $repo '.github\workflows'

if (-not (Test-Path -LiteralPath $workflowsDir)) {
    Write-Output "WORKFLOW_CHECK_FAIL: workflows directory missing: $workflowsDir"
    exit 1
}

$workflowFiles = @(Get-ChildItem -Path $workflowsDir -Filter '*.yml' -File | Sort-Object Name)
if ($workflowFiles.Count -eq 0) {
    Write-Output "WORKFLOW_CHECK_FAIL: no *.yml workflows found in $workflowsDir"
    exit 1
}

$failures = [System.Collections.Generic.List[string]]::new()

$pinRefRegex = '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9a-f]{40}$'
$commentRegex = '#\s*v\d+(\.\d+(\.\d+)?)?\b'

foreach ($file in $workflowFiles) {
    $lines = Get-Content -LiteralPath $file.FullName
    $lineNum = 0
    foreach ($line in $lines) {
        $lineNum++
        if ($line -match '^\s*(?:-\s*)?uses:\s*(\S+)') {
            $ref = $matches[1]
            $refMatches = $ref -match $pinRefRegex
            $hasComment = $line -match $commentRegex
            if (-not ($refMatches -and $hasComment)) {
                $failures.Add("WORKFLOW_PIN_FAIL $($file.Name):$lineNum $ref")
            }
        }
    }
}

$releasePath = Join-Path $workflowsDir 'release.yml'
if (-not (Test-Path -LiteralPath $releasePath)) {
    $failures.Add("WORKFLOW_CHECK_FAIL: release.yml not found")
} else {
    $releaseContent = Get-Content -LiteralPath $releasePath -Raw

    if ($releaseContent -notmatch 'actions/attest-build-provenance@4d101475d8b20a2381f78447822ac1eab6504dd8') {
        $failures.Add("WORKFLOW_CHECK_FAIL: release.yml missing actions/attest-build-provenance@4d101475d8b20a2381f78447822ac1eab6504dd8")
    }

    $sourceFilesMatch = [regex]::Match($releaseContent, '(?ms)\$sourceFiles\s*=\s*@\((.*?)\)')
    if (-not $sourceFilesMatch.Success -or $sourceFilesMatch.Groups[1].Value -notmatch "'quake_alacritty\.ahk'") {
        $failures.Add("WORKFLOW_CHECK_FAIL: release.yml `$sourceFiles must contain 'quake_alacritty.ahk'")
    }
    if (-not $sourceFilesMatch.Success -or $sourceFilesMatch.Groups[1].Value -notmatch "'quake_layout\.ahk'") {
        $failures.Add("WORKFLOW_CHECK_FAIL: release.yml `$sourceFiles must contain 'quake_layout.ahk'")
    }
    if (-not $sourceFilesMatch.Success -or $sourceFilesMatch.Groups[1].Value -notmatch "'quake-defaults\.toml'") {
        $failures.Add("WORKFLOW_CHECK_FAIL: release.yml `$sourceFiles must contain 'quake-defaults.toml'")
    }

    $rootFilesMatch = [regex]::Match($releaseContent, '(?ms)\$rootFiles\s*=\s*@\((.*?)\)')
    if ($rootFilesMatch.Success -and $rootFilesMatch.Groups[1].Value -match 'tests') {
        $failures.Add("WORKFLOW_CHECK_FAIL: release.yml `$rootFiles must not contain 'tests'")
    }
    if ($sourceFilesMatch.Success -and $sourceFilesMatch.Groups[1].Value -match 'tests') {
        $failures.Add("WORKFLOW_CHECK_FAIL: release.yml `$sourceFiles must not contain 'tests'")
    }
}

$ciPath = Join-Path $workflowsDir 'ci.yml'
if (-not (Test-Path -LiteralPath $ciPath)) {
    $failures.Add("WORKFLOW_CHECK_FAIL: ci.yml not found")
} else {
    $ciContent = Get-Content -LiteralPath $ciPath -Raw
    if ($ciContent -notmatch 'windows-2022') {
        $failures.Add("WORKFLOW_CHECK_FAIL: ci.yml must contain 'windows-2022'")
    }
    if ($ciContent -notmatch 'windows-2025') {
        $failures.Add("WORKFLOW_CHECK_FAIL: ci.yml must contain 'windows-2025'")
    }
}

$ahkPath = Join-Path $repo 'src\quake_alacritty.ahk'
if (-not (Test-Path -LiteralPath $ahkPath)) {
    $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk not found")
} else {
    $ahkContent = Get-Content -LiteralPath $ahkPath -Raw
    if ($ahkContent -notmatch 'SetWinEventHook') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'SetWinEventHook'")
    }
    if ($ahkContent -match 'WinWaitClose\(') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must not contain blocking 'WinWaitClose('")
    }
    if ($ahkContent -notmatch 'g_WATCHDOG_IDLE_MS\s*:=\s*1000') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'g_WATCHDOG_IDLE_MS := 1000'")
    }
    if ($ahkContent -notmatch 'g_WATCHDOG_FAST_MS\s*:=\s*100') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'g_WATCHDOG_FAST_MS := 100'")
    }
    if ($ahkContent -match 'SetTimer\(WatchdogCheck,\s*250\)') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must not contain 'SetTimer(WatchdogCheck, 250)'")
    }
    if ($ahkContent -notmatch 'ShowShellPicker') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'ShowShellPicker'")
    }
    if ($ahkContent -notmatch 'g_HwndProfile') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'g_HwndProfile'")
    }
    if ($ahkContent -notmatch 'ResolveEffectiveProfileId') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'ResolveEffectiveProfileId'")
    }
    if ($ahkContent -notmatch 'ResolveRequestedProfileId') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'ResolveRequestedProfileId'")
    }
    if ($ahkContent -notmatch 'BuildShellLaunchArgs') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'BuildShellLaunchArgs'")
    }
    if ($ahkContent -notmatch 'HideFromTaskbar') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'HideFromTaskbar'")
    }
    if ($ahkContent -notmatch 'ApplyPaneTaskbarStyle') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'ApplyPaneTaskbarStyle'")
    }
    if ($ahkContent -notmatch 'g_ToolWindowMeta') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'g_ToolWindowMeta'")
    }
    if ($ahkContent -notmatch 'ShowSettingsMenu') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'ShowSettingsMenu'")
    }
    if ($ahkContent -notmatch 'BuildSettingsMenu') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'BuildSettingsMenu'")
    }
    if ($ahkContent -notmatch 'g_KeySettings') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'g_KeySettings'")
    }
    if ($ahkContent -notmatch 'FormatConfigBackupPath') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'FormatConfigBackupPath'")
    }
    if ($ahkContent -notmatch 'config\.ini\.default') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'config.ini.default'")
    }
    if ($ahkContent -notmatch 'alacritty\.toml\.default') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must contain 'alacritty.toml.default'")
    }
    if ($ahkContent -match '(?m)^\s*menu\s*:=\s*Menu\(\)') {
        $failures.Add("WORKFLOW_CHECK_FAIL: src/quake_alacritty.ahk must not bind a local variable named 'menu' (shadowing the Menu class)")
    }
}

if ($failures.Count -gt 0) {
    foreach ($failure in $failures) {
        Write-Output $failure
    }
    exit 1
}

Write-Output "WORKFLOW_CHECKS_OK"
exit 0
