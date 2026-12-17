Describe 'Settings Hub (IDEA-005 Phase 1)' {
    BeforeAll {
        $script:repoRoot = Split-Path $PSScriptRoot -Parent
        $script:ahk = Get-Content -Path (Join-Path $script:repoRoot 'src\quake_alacritty.ahk') -Raw -Encoding UTF8
        $script:configIni = (Get-Content -Path (Join-Path $script:repoRoot 'src\config.ini') -Raw -Encoding UTF8) -replace "`r`n", "`n"
        $script:install = Get-Content -Path (Join-Path $script:repoRoot 'src\install.ps1') -Raw -Encoding UTF8
        $script:uninstall = Get-Content -Path (Join-Path $script:repoRoot 'src\uninstall.ps1') -Raw -Encoding UTF8
        $script:readme = Get-Content -Path (Join-Path $script:repoRoot 'README.md') -Raw -Encoding UTF8
        $script:changelog = Get-Content -Path (Join-Path $script:repoRoot 'CHANGELOG.md') -Raw -Encoding UTF8
        $script:releaseYml = Get-Content -Path (Join-Path $script:repoRoot '.github\workflows\release.yml') -Raw -Encoding UTF8
    }

    Context 'config.ini [Hotkeys]' {
        It 'adds Settings=!^s with a standalone ASCII comment' {
            $script:configIni | Should -Match '(?m)^;\s*Global Settings menu hotkey'
            $script:configIni | Should -Match '(?m)^Settings=!\^s$'
            $hotkeys = [regex]::Match($script:configIni, '(?ms)\[Hotkeys\](.*?)(?=^\[|\z)').Groups[1].Value
            $hotkeys | Should -Match '(?m)^Settings=!\^s$'
        }

        It 'keeps CONFIG_SCHEMA unchanged' {
            (Get-Content -Path (Join-Path $script:repoRoot 'src\CONFIG_SCHEMA') -Raw).Trim() | Should -Be '1'
        }
    }

    Context 'AutoHotkey settings helpers and menu wiring' {
        It 'declares the Settings hotkey and loads it from [Hotkeys]' {
            $script:ahk | Should -Match 'g_KeySettings\s*:=\s*"!\^s"'
            $script:ahk | Should -Match 'IniRead\(g_ConfigFile,\s*"Hotkeys",\s*"Settings",\s*g_KeySettings\)'
            $script:ahk | Should -Match 'RegisterKey\(g_KeySettings,\s*\(\*\)\s*=>\s*ShowSettingsMenu\(\),\s*"Hotkeys\.Settings"\)'
            $script:ahk | Should -Match 'EmitSelfTest\("bindings_total",\s*19\)'
        }

        It 'registers the Settings hotkey globally before HotIfWinActive' {
            $register = [regex]::Match($script:ahk, '(?ms)RegisterHotkeys\(\)\s*\{(.*?)\n\}').Groups[1].Value
            $settingsIndex = $register.IndexOf('Hotkeys.Settings')
            $hotIfIndex = $register.IndexOf('HotIfWinActive(')
            $settingsIndex | Should -BeGreaterThan -1
            $hotIfIndex | Should -BeGreaterThan -1
            $settingsIndex | Should -BeLessThan $hotIfIndex
        }

        It 'defines the required path, backup and atomic-replace helpers' {
            foreach ($symbol in @(
                'GetSettingsPaths()',
                'FormatConfigBackupPath(',
                'GetSettingsDefaultTemplateName(',
                'BackupSettingsFile(',
                'ReplaceSettingsFileAtomic(',
                'OpenSettingsTarget(',
                'ResetSettingsConfig(',
                'BuildSettingsMenu()',
                'ShowSettingsMenu()',
                'QuakeSettingsSelfTest()'
            )) {
                $script:ahk.IndexOf($symbol) | Should -BeGreaterThan -1 -Because "expected $symbol"
            }
            $script:ahk | Should -Match 'yyyyMMdd-HHmmss'
            $script:ahk | Should -Match '\.tmp-'
            $script:ahk | Should -Match 'FileMove\(tempPath,\s*target,\s*true\)'
            $script:ahk | Should -Match 'config\.ini\.default'
            $script:ahk | Should -Match 'alacritty\.toml\.default'
            $script:ahk | Should -Match 'YesNo Default2'
            $script:ahk | Should -Match 'FirstRunMarkerPath\(\)'
        }

        It 'defines the exact Settings menu labels in order' {
            $body = [regex]::Match($script:ahk, '(?ms)BuildSettingsMenu\(\)\s*\{(.*?)\n\}').Groups[1].Value
            $body | Should -Not -BeNullOrEmpty
            $labels = @(
                'Open config.ini',
                'Open alacritty.toml',
                'Open config folder',
                'Reload configuration',
                'Reset config.ini',
                'Reset alacritty.toml'
            )
            $last = -1
            foreach ($label in $labels) {
                $index = $body.IndexOf('"' + $label)
                $index | Should -BeGreaterThan $last -Because "$label must appear after the previous entry"
                $last = $index
            }
            $body | Should -Match 'Chr\(0x2026\)'
            $body | Should -Match 'settingsMenu\.Add\(\)'
        }

        It 'attaches a Settings submenu to the tray without changing existing entries' {
            $tray = [regex]::Match($script:ahk, '(?ms)SetupTrayMenu\(\)\s*\{(.*?)\n\}').Groups[1].Value
            $tray | Should -Match 'tray\.Add\("Settings",\s*BuildSettingsMenu\(\)\)'
            $tray | Should -Match 'Reload Quake Alacritty'
            $tray.IndexOf('Open log') | Should -BeLessThan $tray.IndexOf('Reload Quake Alacritty')
            $tray.IndexOf('Reload Quake Alacritty') | Should -BeLessThan $tray.IndexOf('"Exit"')
        }

        It 'cleans up the transient popup menu in finally' {
            $show = [regex]::Match($script:ahk, '(?ms)ShowSettingsMenu\(\)\s*\{(.*?)\n\}').Groups[1].Value
            $show | Should -Match 'BuildSettingsMenu\(\)'
            $show | Should -Match 'popupMenu\.Show\(\)'
            $show | Should -Match '(?s)finally\s*\{.*popupMenu\.Delete\(\)'
        }

        It 'ships pure settings self-test vectors' {
            $test = [regex]::Match($script:ahk, '(?ms)QuakeSettingsSelfTest\(\)\s*\{(.*?)\n\}').Groups[1].Value
            ([regex]::Matches($test, 'QSettingsCase\(')).Count | Should -BeGreaterThan 3
        }
    }

    Context 'Installer and uninstaller template parity' {
        It 'installer defines and calls Update-QuakeDefaultConfigCopies' {
            $script:install | Should -Match 'function Update-QuakeDefaultConfigCopies'
            $script:install | Should -Match 'Update-QuakeDefaultConfigCopies -SourceDir \$SourceDir -TargetDir \$TargetDir'
            $script:install | Should -Match '"config\.ini\.default"'
            $script:install | Should -Match '"alacritty\.toml\.default"'
            $script:install | Should -Match 'Test-ShouldApply'
        }

        It 'uninstaller removes both default template copies' {
            $artifacts = [regex]::Match($script:uninstall, '(?ms)\$artifactFiles\s*=\s*@\((.*?)\)').Groups[1].Value
            $artifacts | Should -Match '"config\.ini\.default"'
            $artifacts | Should -Match '"alacritty\.toml\.default"'
        }
    }

    Context 'Docs parity' {
        It 'README documents the Settings entry points, reset policy and deferred Phase 2' {
            $script:readme | Should -Match 'Alt \+ Ctrl \+ S'
            $script:readme | Should -Match 'Settings'
            $script:readme | Should -Match 'Settings=!\^s'
            $script:readme | Should -Match 'config\.ini\.default'
            $script:readme | Should -Match 'alacritty\.toml\.default'
            $script:readme | Should -Match '\.bak'
            $script:readme | Should -Match '\[terminal\.shell\]'
            $script:readme | Should -Match 'new panes'
            $script:readme | Should -Match 'Phase 2'
        }

        It 'README no longer claims a future settings hub is planned' {
            $script:readme | Should -Not -Match 'planned in IDEA-005'
        }

        It 'CHANGELOG v0.16.0 records Settings menu and config tooling' {
            $unreleased = [regex]::Match($script:changelog, '(?ms)## \[0\.16\.0\](.*?)\n---').Groups[1].Value
            $unreleased | Should -Match 'IDEA-005'
            $unreleased | Should -Match 'Settings'
        }
    }

    Context 'Release workflow file list' {
        It 'is unchanged for this feature (no new shipped files)' {
            $sourceFiles = [regex]::Match($script:releaseYml, '(?ms)\$sourceFiles\s*=\s*@\((.*?)\)').Groups[1].Value
            $sourceFiles | Should -Not -BeNullOrEmpty
            $sourceFiles | Should -Not -Match '\.default'
            $sourceFiles | Should -Not -Match 'tests'
            foreach ($file in @('quake_alacritty.ahk', 'quake_layout.ahk', 'alacritty.toml', 'config.ini', 'install.ps1', 'uninstall.ps1')) {
                $sourceFiles | Should -Match ([regex]::Escape("'$file'"))
            }
        }
    }
}
