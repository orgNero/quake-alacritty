[CmdletBinding()]
param(
    [string]$ConfigPath
)

$ErrorActionPreference = 'Stop'

if (-not $ConfigPath) {
    $ConfigPath = Join-Path $PSScriptRoot '..\src\config.ini'
}

$ahk = if ($env:QUAKE_AHK -and (Test-Path -LiteralPath $env:QUAKE_AHK)) {
    $env:QUAKE_AHK
} elseif ($env:LOCALAPPDATA -and (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\AutoHotkey\v2\AutoHotkey64.exe'))) {
    Join-Path $env:LOCALAPPDATA 'Programs\AutoHotkey\v2\AutoHotkey64.exe'
} elseif ($env:ProgramFiles -and (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'))) {
    Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'
} else {
    $null
}

if (-not $ahk) {
    Write-Output "SELFTEST: AutoHotkey64.exe not found"
    exit 2
}

$repo = Split-Path $PSScriptRoot -Parent
$lines = [System.Collections.Generic.List[string]]::new()
& $ahk /ErrorStdOut (Join-Path $repo 'src\quake_alacritty.ahk') --selftest --selftest-config $ConfigPath 2>&1 | ForEach-Object {
    $line = "$_"
    $lines.Add($line)
    Write-Output $line
}
$ahkExit = $LASTEXITCODE

$joined = $lines -join "`n"

function Get-SelfTestValue {
    param([string]$Key)
    $m = [regex]::Match($joined, "(?m)^$([regex]::Escape($Key))=(.+)$")
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return $null
}

$requiredExact = @(
    @{ Key = 'selftest.ok'; Value = '1' },
    @{ Key = 'selftest.bindingFailures'; Value = '0' },
    @{ Key = 'selftest.configWarnings'; Value = '0' },
    @{ Key = 'selftest.geometry_failures'; Value = '0' },
    @{ Key = 'selftest.monitor_match_failures'; Value = '0' },
    @{ Key = 'selftest.transition_failures'; Value = '0' },
    @{ Key = 'selftest.direction_failures'; Value = '0' },
    @{ Key = 'selftest.profile_failures'; Value = '0' },
    @{ Key = 'selftest.taskbar_failures'; Value = '0' },
    @{ Key = 'selftest.settings_failures'; Value = '0' },
    @{ Key = 'selftest.pane_watchers'; Value = '1' },
    @{ Key = 'selftest.workarea_stable'; Value = '1' },
    @{ Key = 'selftest.watchdog_idle_ms'; Value = '1000' },
    @{ Key = 'selftest.watchdog_fast_ms'; Value = '100' }
)

$failures = [System.Collections.Generic.List[string]]::new()

foreach ($req in $requiredExact) {
    $actual = Get-SelfTestValue -Key $req.Key
    if ($null -eq $actual) {
        $failures.Add("SELFTEST_MISSING_KEY: $($req.Key)")
    } elseif ($actual -ne $req.Value) {
        $failures.Add("SELFTEST_BAD_VALUE: $($req.Key) expected $($req.Value) got $actual")
    }
}

$requiredPresent = @(
    'selftest.defaultShell',
    'selftest.hideFromTaskbar'
)

foreach ($reqKey in $requiredPresent) {
    $actual = Get-SelfTestValue -Key $reqKey
    if ([string]::IsNullOrWhiteSpace($actual)) {
        $failures.Add("SELFTEST_MISSING_KEY: $reqKey")
    }
}

$floorChecks = @(
    @{ Key = 'selftest.geometry_cases'; Floor = 30 },
    @{ Key = 'selftest.monitor_match_cases'; Floor = 14 },
    @{ Key = 'selftest.transition_cases'; Floor = 13 },
    @{ Key = 'selftest.direction_cases'; Floor = 14 },
    @{ Key = 'selftest.profile_cases'; Floor = 8 },
    @{ Key = 'selftest.taskbar_cases'; Floor = 6 },
    @{ Key = 'selftest.settings_cases'; Floor = 4 }
)

foreach ($fc in $floorChecks) {
    $actual = Get-SelfTestValue -Key $fc.Key
    if ($null -eq $actual) {
        $failures.Add("SELFTEST_MISSING_KEY: $($fc.Key)")
    } else {
        $num = 0
        if (-not [int]::TryParse($actual, [ref]$num)) {
            $failures.Add("SELFTEST_BAD_VALUE: $($fc.Key) not an integer: $actual")
        } elseif ($num -lt $fc.Floor) {
            $failures.Add("SELFTEST_FLOOR: $($fc.Key) expected >= $($fc.Floor) got $num")
        }
    }
}

if ($failures.Count -gt 0) {
    foreach ($f in $failures) {
        Write-Output $f
    }
    exit 1
}

exit $ahkExit