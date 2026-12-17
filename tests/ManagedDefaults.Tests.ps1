Describe 'Managed Alacritty defaults' {
    BeforeAll {
        $script:repoRoot = Split-Path $PSScriptRoot -Parent
        . (Join-Path $script:repoRoot 'src\quake_common.ps1')
        $script:defaultsPath = Join-Path $script:repoRoot 'src\quake-defaults.toml'
        $script:templatePath = Join-Path $script:repoRoot 'src\alacritty.toml'
        $script:defaultsText = ([System.IO.File]::ReadAllText($script:defaultsPath)) -replace "`r`n", "`n"
        $script:templateText = ([System.IO.File]::ReadAllText($script:templatePath)) -replace "`r`n", "`n"
    }

    Context 'Shipped quake-defaults.toml' {
        It 'exists and declares project ownership' {
            Test-Path -LiteralPath $script:defaultsPath | Should -BeTrue
            $script:defaultsText | Should -Match '(?i)overwritten by install\.ps1'
        }

        It 'contains the clipboard key bindings' {
            $script:defaultsText | Should -Match '(?m)^\[keyboard\]$'
            $script:defaultsText | Should -Match 'key = "Insert", mods = "Control", action = "Copy"'
            $script:defaultsText | Should -Match 'key = "Insert", mods = "Shift", action = "Paste"'
        }

        It 'stays limited to managed keyboard defaults' {
            $script:defaultsText | Should -Not -Match '(?im)\[window\]|\[font|opacity\s*=|blur\s*=|colors'
        }
    }

    Context 'Shipped alacritty.toml template' {
        It 'imports quake-defaults.toml with the managed marker' {
            $script:templateText | Should -Match '(?m)^# quake-defaults-schema: 1$'
            $script:templateText | Should -Match '(?m)^\[general\]$'
            $script:templateText | Should -Match '(?m)^import = \["quake-defaults\.toml"\]$'
        }

        It 'documents that user overrides belong in alacritty.toml' {
            $script:templateText | Should -Match '(?i)User overrides belong here in alacritty\.toml'
        }

        It 'retains window, shell and font settings without blur or bindings' {
            $script:templateText | Should -Match 'opacity = 0\.70'
            $script:templateText | Should -Match 'decorations = "None"'
            $script:templateText | Should -Match 'padding = \{ x = 12, y = 12 \}'
            $script:templateText | Should -Match '(?m)^\[terminal\.shell\]$'
            $script:templateText | Should -Match 'program = "powershell\.exe"'
            $script:templateText | Should -Match 'family = "JetBrainsMono Nerd Font"'
            $script:templateText | Should -Not -Match '(?i)blur'
            $script:templateText | Should -Not -Match '(?im)^\[keyboard\]'
        }

        It 'is already migrated for 0.14+ and converts to the 0.13 top-level form' {
            $dir = 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $modern = Merge-QuakeAlacrittyManagedImport -Content $script:templateText -AlacrittyVersion '0.14.0' -TargetDir $dir
            $modern.Status | Should -Be 'unchanged'
            $modern.Content | Should -Be $script:templateText

            $legacy = Merge-QuakeAlacrittyManagedImport -Content $script:templateText -AlacrittyVersion '0.13.3' -TargetDir $dir
            $legacy.Status | Should -Be 'applied'
            $legacy.Content | Should -Match '(?m)^import = \["C:\\\\Example\\\\Profiles\\\\user\\\\AppData\\\\Roaming\\\\alacritty\\\\quake-defaults\.toml"\]$'
            $legacy.Content | Should -Not -Match '(?m)^\[general\]$'
            $legacy.Content | Should -Match 'opacity = 0\.70'
        }
    }

    Context 'Installer and uninstaller wiring' {
        It 'deploys quake-defaults.toml and wires managed migration in install.ps1' {
            $installText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src\install.ps1'))
            $appFilesMatch = [regex]::Match($installText, '(?ms)\$appFiles\s*=\s*@\((.*?)\)')
            $appFilesMatch.Success | Should -BeTrue
            $appFilesMatch.Groups[1].Value | Should -Match 'quake-defaults\.toml'
            $installText | Should -Match 'Get-QuakeAlacrittyVersion\s+-Executable\s+\$alacrittyPath'
            $installText | Should -Match 'Get-QuakeManagedDefaultsImportBlock'
            $installText | Should -Match 'Merge-QuakeAlacrittyManagedImport'
        }

        It 'removes quake-defaults.toml and strips preserved alacritty.toml imports in uninstall.ps1' {
            $uninstallText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src\uninstall.ps1'))
            $artifactsMatch = [regex]::Match($uninstallText, '(?ms)\$artifactFiles\s*=\s*@\((.*?)\)')
            $artifactsMatch.Success | Should -BeTrue
            $artifactsMatch.Groups[1].Value | Should -Match 'quake-defaults\.toml'
            $uninstallText | Should -Match 'Remove-QuakeAlacrittyManagedImport'
        }
    }

    Context 'Packaging and workflow checks' {
        It 'ships quake-defaults.toml in the release source list and keeps 16 files' {
            $releaseText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot '.github\workflows\release.yml'))
            $sourceMatch = [regex]::Match($releaseText, '(?ms)\$sourceFiles\s*=\s*@\((.*?)\)')
            $rootMatch = [regex]::Match($releaseText, '(?ms)\$rootFiles\s*=\s*@\((.*?)\)')
            $sourceMatch.Success | Should -BeTrue
            $rootMatch.Success | Should -BeTrue
            $sourceMatch.Groups[1].Value | Should -Match "'quake-defaults\.toml'"
            $sourceCount = [regex]::Matches($sourceMatch.Groups[1].Value, "'[^']+'").Count
            $rootCount = [regex]::Matches($rootMatch.Groups[1].Value, "'[^']+'").Count
            $rootCount | Should -Be 3
            $sourceCount | Should -Be 13
            ($rootCount + $sourceCount) | Should -Be 16
        }

        It 'asserts quake-defaults.toml in the workflow checks script' {
            $checksText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests\run-workflow-checks.ps1'))
            $checksText | Should -Match 'quake-defaults\\\.toml'
        }
    }

    Context 'Documentation parity' {
        It 'documents managed defaults, version support and 16-file packaging in README' {
            $readmeText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'README.md'))
            $readmeText | Should -Match 'quake-defaults\.toml'
            $readmeText | Should -Match 'Alacritty 0\.13'
            $readmeText | Should -Match 'Alacritty 0\.14'
            $readmeText | Should -Match 'older than 0\.13'
            $readmeText | Should -Match '16 files \(3 root \+ 13 source\)'
            $readmeText | Should -Not -Match '(?i)blur\s*=\s*true'
        }

        It 'has a v0.16.0 changelog block and updated test docs' {
            $changelogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'CHANGELOG.md'))
            $releaseIndex = $changelogText.IndexOf('## [0.16.0] - 2026-12-17')
            $previousReleaseIndex = $changelogText.IndexOf('## [0.15.1]')
            $releaseIndex | Should -BeGreaterThan -1
            $releaseIndex | Should -BeLessThan $previousReleaseIndex
            $changelogText | Should -Match 'quake-defaults\.toml'

            $testDocs = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests\README.md'))
            $testDocs | Should -Match 'ManagedDefaults\.Tests\.ps1'
            $testDocs | Should -Match '16 files \(3 root \+ 13 source\)'
        }
    }
}
