Describe 'Windows 10 compatibility' {
    BeforeAll {
        $script:repoRoot = Split-Path $PSScriptRoot -Parent
        $script:commonText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src\quake_common.ps1'))
        $script:installText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src\install.ps1'))
        $script:welcomeText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src\welcome.ps1'))
        $script:bugReportText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot '.github\ISSUE_TEMPLATE\bug_report.md'))
        $script:readmeText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'README.md'))
        $script:testsReadmeText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests\README.md'))
        $script:changelogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'CHANGELOG.md'))
    }

    Context 'Shared helper and installer wiring' {
        It 'defines Get-QuakeWindowsInfo in quake_common.ps1' {
            $script:commonText | Should -Match 'function Get-QuakeWindowsInfo'
            $script:commonText | Should -Match '17763'
            $script:commonText | Should -Match '22000'
        }

        It 'gates install.ps1 on ConPtySupported/17763 and passes OS fields to install state' {
            $script:installText | Should -Match 'Get-QuakeWindowsInfo'
            $script:installText | Should -Match 'ConPtySupported'
            $script:installText | Should -Match '17763'
            $script:installText | Should -Match '-OSName\s+\$windowsInfo\.OSName'
            $script:installText | Should -Match '-OSBuild\s+\$windowsInfo\.CurrentBuild'
            $script:installText | Should -Match '-OSUBR\s+\$windowsInfo\.UBR'
            $script:installText | Should -Not -Match 'ProductName'
        }

        It 'uses the helper in welcome.ps1 without a hardcoded Windows 11 OS literal' {
            $script:welcomeText | Should -Match 'Get-QuakeWindowsInfo'
            $script:welcomeText | Should -Not -Match 'Windows 11'
        }

        It 'uses the helper or build rule in the bug-report one-liner' {
            $script:bugReportText | Should -Match 'Get-QuakeWindowsInfo'
            $script:bugReportText | Should -Match '22000'
            $script:bugReportText | Should -Not -Match 'Windows 11 \$\('
        }
    }

    Context 'Documentation parity' {
        It 'documents the honest Windows 10 support statement and limitations in README' {
            $script:readmeText | Should -Match 'Windows 11 primary'
            $script:readmeText | Should -Match 'Windows 10 1809\+'
            $script:readmeText | Should -Match 'best-effort'
            $script:readmeText | Should -Match '(?i)no Windows acrylic blur'
            $script:readmeText | Should -Match '(?i)manual test coverage'
            $script:readmeText | Should -Match 'winget'
            $script:readmeText | Should -Not -Match '(?i)blur\s*=\s*true'
            $script:readmeText | Should -Not -Match '(?i)acrylic background blur'
        }

        It 'records the Windows 10 22H2 manual matrix in tests/README.md' {
            $script:testsReadmeText | Should -Match 'Manual Windows 10 Verification Matrix'
            $script:testsReadmeText | Should -Match 'Windows 10 22H2'
            $script:testsReadmeText | Should -Match '19045'
            $script:testsReadmeText | Should -Match '150%'
            $script:testsReadmeText | Should -Match 'taskbar'
            $script:testsReadmeText | Should -Match 'winget'
            $script:testsReadmeText | Should -Match 'uninstall'
        }

        It 'mentions Windows 10 compatibility in the v0.16.0 changelog block' {
            $unreleasedStart = $script:changelogText.IndexOf('## [0.16.0] - 2026-12-17')
            $lastRelease = $script:changelogText.IndexOf('## [0.15.1]')
            $unreleasedStart | Should -BeGreaterThan -1
            $lastRelease | Should -BeGreaterThan $unreleasedStart
            $unreleased = $script:changelogText.Substring($unreleasedStart, $lastRelease - $unreleasedStart)
            $unreleased | Should -Match 'Windows 10 compatibility'
        }
    }
}
