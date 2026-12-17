Describe 'QuakeCommon' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '..\src\quake_common.ps1')
        $script:tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("quake-tests-" + [System.Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:tempRoot -Force | Out-Null
        $script:origEnvPath = $env:Path
        $script:origLocalAppData = $env:LOCALAPPDATA
        $script:origProgramFiles = $env:ProgramFiles
    }

    AfterAll {
        $env:Path = $script:origEnvPath
        $env:LOCALAPPDATA = $script:origLocalAppData
        $env:ProgramFiles = $script:origProgramFiles
        if ($script:tempRoot -and (Test-Path $script:tempRoot)) {
            Remove-Item -Path $script:tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Context 'Merge-QuakeIniContent' {
        It 'appends a missing section' {
            $template = @"
[SectionA]
KeyA = 1

[SectionB]
KeyB = 2
"@
            $dest = @"
[SectionA]
KeyA = 1
"@
            $res = Merge-QuakeIniContent -TemplateText $template -DestinationText $dest
            $res.AddedSections | Should -Contain 'SectionB'
            $res.Text | Should -Match '\[SectionB\]'
            $res.Text | Should -Match 'KeyB\s*=\s*2'
        }

        It 'appends a missing key at the end of its section' {
            $template = @"
[SectionA]
Key1 = 1
Key2 = 2
"@
            $dest = @"
[SectionA]
Key1 = 1
"@
            $res = Merge-QuakeIniContent -TemplateText $template -DestinationText $dest
            $res.AddedKeys | Should -Contain 'Key2'
            $res.Text | Should -Match 'Key1 = 1[\s\S]*Key2 = 2'
        }

        It 'never duplicates a key that already exists (case-insensitive)' {
            $template = @"
[SectionA]
key1 = 99
KEY2 = 100
"@
            $dest = @"
[SectionA]
Key1 = 1
key2 = 2
"@
            $res = Merge-QuakeIniContent -TemplateText $template -DestinationText $dest
            $res.AddedKeys.Count | Should -Be 0
            $res.Text | Should -Match 'Key1 = 1'
            $res.Text | Should -Not -Match '99'
        }

        It 'preserves existing comments and ordering' {
            $template = @"
[SectionA]
Key1 = 1
NewKey = 2
"@
            $dest = @"
# Header comment
[SectionA]
; Comment before Key1
Key1 = 1
# Trailing comment
"@
            $res = Merge-QuakeIniContent -TemplateText $template -DestinationText $dest
            $res.Text | Should -Match '# Header comment[\s\S]*; Comment before Key1[\s\S]*Key1 = 1[\s\S]*# Trailing comment[\s\S]*NewKey = 2'
        }

        It 'preserves CRLF when the destination uses CRLF' {
            $template = "[SectionA]`nKeyA = 1`n"
            $dest = "[SectionA]`r`nKeyExisting = 0`r`n"
            $res = Merge-QuakeIniContent -TemplateText $template -DestinationText $dest
            $res.Text | Should -Match "`r`n"
            ($res.Text -replace "`r`n", "") | Should -Not -Match "`n"
        }
    }

    Context 'Update-QuakeIniSection' {
        It 'creates an absent section with its keys' {
            $res = Update-QuakeIniSection -Content "" -Section 'Shell:wsl' -Values ([ordered]@{ Program = 'wsl.exe'; LinuxStartDir = '~' })
            $res | Should -Match '\[Shell:wsl\]'
            $res | Should -Match 'Program=wsl\.exe'
            $res | Should -Match 'LinuxStartDir=~'
        }

        It 'appends an absent section at EOF without touching existing sections' {
            $dest = "# header`n[General]`nFirstRun=true`n"
            $res = Update-QuakeIniSection -Content $dest -Section 'Shell:cmd' -Values ([ordered]@{ Label = 'Command Prompt'; Program = 'cmd.exe' })
            $res | Should -Match '# header[\s\S]*\[General\][\s\S]*FirstRun=true[\s\S]*\[Shell:cmd\][\s\S]*Label=Command Prompt[\s\S]*Program=cmd\.exe'
            $res.IndexOf('[Shell:cmd]') | Should -BeGreaterThan $res.IndexOf('[General]')
        }

        It 'updates existing keys in place and preserves comments and ordering' {
            $dest = "# top`n[General]`n; keep me`nFirstRun=true`nDefaultShell=wsl`n; trailing`n"
            $res = Update-QuakeIniSection -Content $dest -Section 'General' -Values ([ordered]@{ DefaultShell = 'powershell' })
            $res | Should -Match '# top[\s\S]*; keep me[\s\S]*FirstRun=true[\s\S]*DefaultShell=powershell[\s\S]*; trailing'
            $res | Should -Not -Match 'DefaultShell=wsl'
        }

        It 'matches section and key names case-insensitively and does not duplicate' {
            $dest = "[shell:POWERSHELL]`nLabel=PowerShell`nprogram = powershell.exe`n"
            $res = Update-QuakeIniSection -Content $dest -Section 'Shell:PowerShell' -Values ([ordered]@{ PROGRAM = 'pwsh.exe' })
            $res | Should -Match '(?i)program\s*=\s*pwsh\.exe'
            ([regex]::Matches($res, '(?im)^\s*program\s*=')).Count | Should -Be 1
            $res | Should -Match 'Label=PowerShell'
        }

        It 'appends missing keys at the end of the matching section only' {
            $dest = "[SectionA]`nKey1=1`n`n[SectionB]`nKeyB=2`n"
            $res = Update-QuakeIniSection -Content $dest -Section 'SectionA' -Values ([ordered]@{ Key1 = '1'; Key2 = '2' })
            $res | Should -Match '\[SectionA\][\s\S]*Key1=1[\s\S]*Key2=2[\s\S]*\[SectionB\][\s\S]*KeyB=2'
            ([regex]::Matches($res, '(?m)^Key2=2$')).Count | Should -Be 1
        }

        It 'is idempotent when values already match' {
            $dest = "[General]`nDefaultShell=powershell`n`n[Shell:cmd]`nLabel=Command Prompt`nProgram=cmd.exe`n"
            $first = Update-QuakeIniSection -Content $dest -Section 'General' -Values ([ordered]@{ DefaultShell = 'powershell' })
            $first | Should -BeExactly $dest
            $second = Update-QuakeIniSection -Content $first -Section 'Shell:cmd' -Values ([ordered]@{ Label = 'Command Prompt'; Program = 'cmd.exe' })
            $second | Should -BeExactly $first
        }

        It 'preserves CRLF line endings when updating and appending' {
            $dest = "[General]`r`nDefaultShell=wsl`r`n"
            $res = Update-QuakeIniSection -Content $dest -Section 'General' -Values ([ordered]@{ DefaultShell = 'powershell'; NewKey = '1' })
            $res | Should -Match "`r`n"
            ($res -replace "`r`n", '') | Should -Not -Match "`n"
            $res | Should -Match 'DefaultShell=powershell'
            $res | Should -Match 'NewKey=1'
        }

        It 'returns the original text unchanged when no value differs' {
            $dest = "[General]`n; comment`nDefaultShell = powershell`n"
            $res = Update-QuakeIniSection -Content $dest -Section 'General' -Values ([ordered]@{ DefaultShell = 'powershell' })
            $res | Should -BeExactly $dest
        }
    }

    Context 'Compare-QuakeVersion' {
        It 'returns negative when left is older than right' {
            (Compare-QuakeVersion '0.13.5' '0.14.0') | Should -BeLessThan 0
        }

        It 'returns zero when build metadata differs' {
            (Compare-QuakeVersion '0.14.0+build.7' '0.14.0') | Should -Be 0
        }

        It 'returns positive when left is newer than right and handles v prefix' {
            (Compare-QuakeVersion 'v0.14.0' '0.13.9') | Should -BeGreaterThan 0
        }
    }

    Context 'Install state operations' {
        It 'round-trips Write-QuakeInstallState and Read-QuakeInstallState in a temp dir' {
            $testDir = Join-Path $script:tempRoot 'state-roundtrip'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            Write-QuakeInstallState -TargetDir $testDir -Version '0.14.0' -ConfigSchema 2 -GitCommit 'abcdef12' -Shell 'pwsh' -Layout 'quad'
            $state = Read-QuakeInstallState -TargetDir $testDir
            $state | Should -Not -BeNullOrEmpty
            $state.version | Should -Be '0.14.0'
            $state.configSchema | Should -Be 2
            $state.gitCommit | Should -Be 'abcdef12'
            $state.shell | Should -Be 'pwsh'
            $state.layout | Should -Be 'quad'
        }

        It 'returns null for a missing install state file' {
            $missingDir = Join-Path $script:tempRoot 'missing-state'
            New-Item -ItemType Directory -Path $missingDir -Force | Out-Null
            $state = Read-QuakeInstallState -TargetDir $missingDir
            $state | Should -BeNullOrEmpty
        }

        It 'round-trips osName, osBuild and osUBR and preserves them when a later call omits them' {
            $testDir = Join-Path $script:tempRoot 'state-os-roundtrip'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            Write-QuakeInstallState -TargetDir $testDir -Version '0.16.0' -ConfigSchema 2 -GitCommit 'abcdef12' -Shell 'pwsh' -Layout 'quad' -OSName 'Windows 11' -OSBuild 22631 -OSUBR 1
            $state = Read-QuakeInstallState -TargetDir $testDir
            $state.osName | Should -Be 'Windows 11'
            $state.osBuild | Should -Be 22631
            $state.osUBR | Should -Be 1

            Write-QuakeInstallState -TargetDir $testDir -Version '0.16.1' -ConfigSchema 2 -GitCommit '12345678' -Shell 'pwsh' -Layout 'quad'
            $rewritten = Read-QuakeInstallState -TargetDir $testDir
            $rewritten.version | Should -Be '0.16.1'
            $rewritten.osName | Should -Be 'Windows 11'
            $rewritten.osBuild | Should -Be 22631
            $rewritten.osUBR | Should -Be 1
        }
    }

    Context 'Get-QuakeWindowsInfo' {
        It 'reports Windows 11 for build 22631 and 26100' {
            $w11 = Get-QuakeWindowsInfo -CurrentBuild 22631 -UBR 1 -DisplayVersion '23H2' -Architecture 'AMD64' -WingetAvailable $true
            $w11.OSName | Should -Be 'Windows 11'
            $w11.CurrentBuild | Should -Be 22631
            $w11.UBR | Should -Be 1
            $w11.Build | Should -Be '22631.1'
            $w11.DisplayVersion | Should -Be '23H2'
            $w11.ConPtySupported | Should -BeTrue
            $w11.HasWinget | Should -BeTrue
            $w11.CanRunAlacritty | Should -BeTrue

            $w11New = Get-QuakeWindowsInfo -CurrentBuild 26100 -UBR 0 -DisplayVersion '24H2' -Architecture 'AMD64' -WingetAvailable $true
            $w11New.OSName | Should -Be 'Windows 11'
            $w11New.Build | Should -Be '26100'
            $w11New.ConPtySupported | Should -BeTrue
        }

        It 'reports Windows 10 for build 19045 (22H2)' {
            $w10 = Get-QuakeWindowsInfo -CurrentBuild 19045 -UBR 1234 -DisplayVersion '22H2' -Architecture 'AMD64' -WingetAvailable $false
            $w10.OSName | Should -Be 'Windows 10'
            $w10.Build | Should -Be '19045.1234'
            $w10.DisplayVersion | Should -Be '22H2'
            $w10.ConPtySupported | Should -BeTrue
            $w10.HasWinget | Should -BeFalse
            $w10.CanRunAlacritty | Should -BeTrue
        }

        It 'uses the build boundary 22000 for Windows 11 and 21999 for Windows 10' {
            (Get-QuakeWindowsInfo -CurrentBuild 22000 -UBR 0 -DisplayVersion '21H2' -Architecture 'AMD64' -WingetAvailable $true).OSName | Should -Be 'Windows 11'
            (Get-QuakeWindowsInfo -CurrentBuild 21999 -UBR 0 -DisplayVersion '2009' -Architecture 'AMD64' -WingetAvailable $true).OSName | Should -Be 'Windows 10'
        }

        It 'uses the ConPTY floor 17763 and rejects 17762' {
            $floor = Get-QuakeWindowsInfo -CurrentBuild 17763 -UBR 0 -DisplayVersion '1809' -Architecture 'AMD64' -WingetAvailable $true
            $floor.ConPtySupported | Should -BeTrue
            $floor.CanRunAlacritty | Should -BeTrue

            $below = Get-QuakeWindowsInfo -CurrentBuild 17762 -UBR 0 -DisplayVersion '1809' -Architecture 'AMD64' -WingetAvailable $true
            $below.ConPtySupported | Should -BeFalse
            $below.CanRunAlacritty | Should -BeFalse
        }

        It 'rejects 32-bit architectures and accepts AMD64/ARM64' {
            $x86 = Get-QuakeWindowsInfo -CurrentBuild 19045 -UBR 0 -DisplayVersion '22H2' -Architecture 'x86' -WingetAvailable $true
            $x86.Architecture | Should -Be 'X86'
            $x86.CanRunAlacritty | Should -BeFalse

            $arm = Get-QuakeWindowsInfo -CurrentBuild 22631 -UBR 0 -DisplayVersion '23H2' -Architecture 'arm64' -WingetAvailable $true
            $arm.Architecture | Should -Be 'ARM64'
            $arm.CanRunAlacritty | Should -BeTrue

            $unknown = Get-QuakeWindowsInfo -CurrentBuild 19045 -UBR 0 -DisplayVersion '22H2' -Architecture 'Unknown' -WingetAvailable $true
            $unknown.CanRunAlacritty | Should -BeFalse
        }

        It 'reports winget availability from the injected value' {
            (Get-QuakeWindowsInfo -CurrentBuild 19045 -UBR 0 -DisplayVersion '22H2' -Architecture 'AMD64' -WingetAvailable $true).HasWinget | Should -BeTrue
            (Get-QuakeWindowsInfo -CurrentBuild 19045 -UBR 0 -DisplayVersion '22H2' -Architecture 'AMD64' -WingetAvailable $false).HasWinget | Should -BeFalse
        }

        It 'probes the live host and returns a valid OS name and positive build' {
            $live = Get-QuakeWindowsInfo
            $live.OSName | Should -Match '^Windows (10|11)$'
            $live.CurrentBuild | Should -BeGreaterThan 0
            $live.Build | Should -Match '^\d+'
            $live.Architecture | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Version and schema discovery' {
        It 'reads a temp VERSION file verbatim' {
            $verDir = Join-Path $script:tempRoot 'ver-dir'
            New-Item -ItemType Directory -Path $verDir -Force | Out-Null
            Set-Content -Path (Join-Path $verDir 'VERSION') -Value '0.14.0'
            $ver = Get-QuakeVersionFromDir -Directory $verDir
            $ver | Should -Be '0.14.0'
        }

        It 'reads a temp CONFIG_SCHEMA integer' {
            $schemaDir = Join-Path $script:tempRoot 'schema-dir'
            New-Item -ItemType Directory -Path $schemaDir -Force | Out-Null
            Set-Content -Path (Join-Path $schemaDir 'CONFIG_SCHEMA') -Value '2'
            $schema = Get-QuakeConfigSchemaFromDir -Directory $schemaDir
            $schema | Should -Be 2
        }
    }

    Context 'Alacritty executable discovery' {
        It 'returns configured path when ConfiguredPath exists' {
            $fakeExe = Join-Path $script:tempRoot 'fake-alacritty.exe'
            New-Item -ItemType File -Path $fakeExe -Force | Out-Null
            $resolved = Get-QuakeAlacrittyExecutable -ConfiguredPath $fakeExe
            $resolved | Should -Be (Resolve-Path $fakeExe).Path
        }

        It 'returns null when no candidate exists' {
            $emptyTemp = Join-Path $script:tempRoot 'empty-env'
            New-Item -ItemType Directory -Path $emptyTemp -Force | Out-Null

            $savedPath = $env:Path
            $savedLocal = $env:LOCALAPPDATA
            $savedProg = $env:ProgramFiles

            try {
                $env:Path = ''
                $env:LOCALAPPDATA = $emptyTemp
                $env:ProgramFiles = $emptyTemp

                $exe = Get-QuakeAlacrittyExecutable
                $exe | Should -BeNullOrEmpty
            } finally {
                $env:Path = $savedPath
                $env:LOCALAPPDATA = $savedLocal
                $env:ProgramFiles = $savedProg
            }
        }
    }

    Context 'Managed Alacritty defaults import block' {
        It 'emits the [general] import block for Alacritty 0.14+ and unknown versions' {
            $modern = Get-QuakeManagedDefaultsImportBlock -AlacrittyVersion '0.14.0' -TargetDir 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $modern.Status | Should -Be 'import'
            $modern.Form | Should -Be 'general'
            $modern.Block | Should -Match '(?m)^# quake-defaults-schema: 1$'
            $modern.Block | Should -Match '(?m)^\[general\]$'
            $modern.Block | Should -Match '(?m)^import = \["quake-defaults\.toml"\]$'

            $unknown = Get-QuakeManagedDefaultsImportBlock -AlacrittyVersion $null -TargetDir 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $unknown.Status | Should -Be 'import'
            $unknown.Form | Should -Be 'general'
            $unknown.Block | Should -Be $modern.Block

            $unparseable = Get-QuakeManagedDefaultsImportBlock -AlacrittyVersion 'dev-build' -TargetDir 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $unparseable.Form | Should -Be 'general'
        }

        It 'emits a top-level absolute escaped import path for Alacritty 0.13.x' {
            $dir = 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $legacy = Get-QuakeManagedDefaultsImportBlock -AlacrittyVersion '0.13.3' -TargetDir $dir
            $legacy.Status | Should -Be 'import'
            $legacy.Form | Should -Be 'top-level'
            $legacy.Block.Contains('import = ["C:\\Example\\Profiles\\user\\AppData\\Roaming\\alacritty\\quake-defaults.toml"]') | Should -BeTrue
            $legacy.Block | Should -Not -Match '\[general\]'
        }

        It 'returns unsupported with the clipboard-binding snippet below 0.13' {
            $old = Get-QuakeManagedDefaultsImportBlock -AlacrittyVersion '0.12.9' -TargetDir 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $old.Status | Should -Be 'unsupported'
            $old.Form | Should -Be 'none'
            $old.Block | Should -Be ''
            $old.Snippet | Should -Match '\[keyboard\]'
            $old.Snippet | Should -Match 'key = "Insert", mods = "Control", action = "Copy"'
            $old.Snippet | Should -Match 'key = "Insert", mods = "Shift", action = "Paste"'
        }
    }

    Context 'Merge-QuakeAlacrittyManagedImport' {
        BeforeAll {
            $script:managedDir = 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $script:legacyToml = @'
# My legacy config
[window]
opacity = 0.80
decorations = "None"
blur = true

# user colors
[colors.primary]
background = "#1e1e2e"

[keyboard]
bindings = [
  { key = "T", mods = "Control|Shift", action = "SpawnNewInstance" },
]
'@
        }

        It 'prepends the managed block to a legacy config preserving every user line' {
            $res = Merge-QuakeAlacrittyManagedImport -Content $script:legacyToml -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'applied'
            $res.Content | Should -Match '(?s)^# quake-defaults-schema: 1\r?\n\[general\]\r?\nimport = \["quake-defaults\.toml"\]'
            $res.Content | Should -Match '# user colors'
            $res.Content | Should -Match 'action = "SpawnNewInstance"'
            $res.Content | Should -Match 'blur = true'
            $res.Content.EndsWith($script:legacyToml) | Should -BeTrue
        }

        It 'is idempotent when rerun with the same version form' {
            $first = Merge-QuakeAlacrittyManagedImport -Content $script:legacyToml -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $second = Merge-QuakeAlacrittyManagedImport -Content $first.Content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $second.Status | Should -Be 'unchanged'
            $second.Content | Should -Be $first.Content
        }

        It 'replaces a 0.13 top-level block when switching to 0.14 syntax' {
            $r13 = Merge-QuakeAlacrittyManagedImport -Content $script:legacyToml -AlacrittyVersion '0.13.3' -TargetDir $script:managedDir
            $r14 = Merge-QuakeAlacrittyManagedImport -Content $r13.Content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $r14.Status | Should -Be 'applied'
            $r14.Content | Should -Match '(?s)^# quake-defaults-schema: 1\r?\n\[general\]\r?\nimport = \["quake-defaults\.toml"\]'
            $r14.Content | Should -Not -Match 'C:\\\\Example'
            $r14.Content | Should -Match 'opacity = 0\.80'
            $r14.Content | Should -Match 'action = "SpawnNewInstance"'
        }

        It 'replaces a 0.14 block when switching to 0.13 syntax' {
            $r14 = Merge-QuakeAlacrittyManagedImport -Content $script:legacyToml -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $r13 = Merge-QuakeAlacrittyManagedImport -Content $r14.Content -AlacrittyVersion '0.13.3' -TargetDir $script:managedDir
            $r13.Status | Should -Be 'applied'
            $r13.Content | Should -Match '(?s)^# quake-defaults-schema: 1\r?\nimport = \["C:\\\\Example\\\\Profiles\\\\user\\\\AppData\\\\Roaming\\\\alacritty\\\\quake-defaults\.toml"\]'
            $r13.Content | Should -Not -Match '(?m)^\[general\]\r?$'
            $r13.Content | Should -Match 'opacity = 0\.80'
        }

        It 'inserts into a single existing [general] table instead of adding a header' {
            $content = "[general]`r`n`r`n# keep`nfont_size = 12`n`r`n[window]`r`nopacity = 0.5`r`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'applied'
            ([regex]::Matches($res.Content, '(?m)^\[general\]')).Count | Should -Be 1
            $res.Content | Should -Match "(?m)^\[general\]\r?\n# quake-defaults-schema: 1\r?\nimport = \[`"quake-defaults\.toml`"\]"
            $res.Content | Should -Match 'font_size = 12'
            $res.Content | Should -Match 'opacity = 0\.5'
        }

        It 'preserves CRLF and BOM' {
            $content = [string][char]0xFEFF + "[window]`r`nopacity = 0.7`r`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'applied'
            ([int]$res.Content[0]) | Should -Be 0xFEFF
            $res.Content.Contains("`r`n") | Should -BeTrue
            ($res.Content -replace "`r`n", '') | Should -Not -Match "`n"
        }

        It 'fails unsafe on an existing import key' {
            $content = "[general]`nimport = [`"other.toml`"]`n`n[window]`nopacity = 0.5`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'unsafe'
            $res.Content | Should -Be $content
            $res.Snippet | Should -Match 'import = \["quake-defaults\.toml"\]'
        }

        It 'fails unsafe on duplicate [general] tables' {
            $content = "[general]`nfoo = 1`n`n[general]`nbar = 2`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'unsafe'
            $res.Content | Should -Be $content
        }

        It 'fails unsafe on an existing top-level import for 0.13' {
            $content = "import = [`"other.toml`"]`n`n[window]`nopacity = 0.5`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.13.3' -TargetDir $script:managedDir
            $res.Status | Should -Be 'unsafe'
            $res.Content | Should -Be $content
        }

        It 'fails unsafe when a marker lacks its expected import' {
            $content = "# quake-defaults-schema: 1`n[window]`nopacity = 0.7`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'unsafe'
            $res.Content | Should -Be $content

            $wrong = "# quake-defaults-schema: 1`nimport = [`"other.toml`"]`n`n[window]`n"
            $resWrong = Merge-QuakeAlacrittyManagedImport -Content $wrong -AlacrittyVersion '0.13.3' -TargetDir $script:managedDir
            $resWrong.Status | Should -Be 'unsafe'
            $resWrong.Content | Should -Be $wrong
        }

        It 'fails unsafe when prepending [general] would capture top-level user keys' {
            $content = "font_size = 12`n`n[window]`nopacity = 0.5`n"
            $res = Merge-QuakeAlacrittyManagedImport -Content $content -AlacrittyVersion '0.14.0' -TargetDir $script:managedDir
            $res.Status | Should -Be 'unsafe'
            $res.Content | Should -Be $content
        }

        It 'returns unsupported below 0.13 without changing content' {
            $res = Merge-QuakeAlacrittyManagedImport -Content $script:legacyToml -AlacrittyVersion '0.12.9' -TargetDir $script:managedDir
            $res.Status | Should -Be 'unsupported'
            $res.Content | Should -Be $script:legacyToml
            $res.Snippet | Should -Match '\[keyboard\]'
        }
    }

    Context 'Remove-QuakeAlacrittyManagedImport' {
        BeforeAll {
            $script:removeDir = 'C:\Example\Profiles\user\AppData\Roaming\alacritty'
            $script:userToml = @'
# My legacy config
[window]
opacity = 0.80
decorations = "None"

[keyboard]
bindings = [
  { key = "T", mods = "Control|Shift", action = "SpawnNewInstance" },
]
'@
        }

        It 'leaves unmarked files unchanged' {
            $res = Remove-QuakeAlacrittyManagedImport -Content $script:userToml
            $res.Status | Should -Be 'unchanged'
            $res.Content | Should -Be $script:userToml
        }

        It 'round-trips a migrated 0.14 file back to the original user content' {
            $migrated = Merge-QuakeAlacrittyManagedImport -Content $script:userToml -AlacrittyVersion '0.14.0' -TargetDir $script:removeDir
            $removed = Remove-QuakeAlacrittyManagedImport -Content $migrated.Content
            $removed.Status | Should -Be 'removed'
            $removed.Content | Should -Be $script:userToml
        }

        It 'round-trips a migrated 0.13 file back to the original user content' {
            $migrated = Merge-QuakeAlacrittyManagedImport -Content $script:userToml -AlacrittyVersion '0.13.3' -TargetDir $script:removeDir
            $removed = Remove-QuakeAlacrittyManagedImport -Content $migrated.Content
            $removed.Status | Should -Be 'removed'
            $removed.Content | Should -Be $script:userToml
        }

        It 'preserves user keys in an existing [general] table' {
            $original = "[general]`nfoo = 1`n`n[window]`nopacity = 0.5`n"
            $migrated = Merge-QuakeAlacrittyManagedImport -Content $original -AlacrittyVersion '0.14.0' -TargetDir $script:removeDir
            $removed = Remove-QuakeAlacrittyManagedImport -Content $migrated.Content
            $removed.Status | Should -Be 'removed'
            $removed.Content | Should -Be $original
        }

        It 'preserves CRLF and BOM while removing the managed import' {
            $original = [string][char]0xFEFF + "[window]`r`nopacity = 0.7`r`n"
            $migrated = Merge-QuakeAlacrittyManagedImport -Content $original -AlacrittyVersion '0.14.0' -TargetDir $script:removeDir
            $removed = Remove-QuakeAlacrittyManagedImport -Content $migrated.Content
            $removed.Status | Should -Be 'removed'
            $removed.Content | Should -Be $original
        }
    }
}
