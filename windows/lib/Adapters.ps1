# Adapter layer: WinGet gateway, Windows Uninstall Registry probe, official installer/URL launchers, and config adapters.

function Sync-ProcessEnvironmentPath {
    if ($env:OS -ne 'Windows_NT') { return }
    $merged = [Collections.Generic.List[string]]::new()
    foreach ($scope in @('Machine', 'User')) {
        $raw = [Environment]::GetEnvironmentVariable('Path', $scope)
        foreach ($part in ($raw -split ';' | Where-Object { $_ })) {
            if (-not $merged.Contains($part)) { $merged.Add($part) }
        }
    }
    foreach ($part in ($env:PATH -split ';' | Where-Object { $_ })) {
        if (-not $merged.Contains($part)) { $merged.Add($part) }
    }
    $env:PATH = ($merged -join ';')
}

function Find-WinGetCommand {
    foreach ($name in @('winget.exe', 'winget')) {
        $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    if ($env:LOCALAPPDATA) {
        $fallback = Join-Path (Join-Path (Join-Path $env:LOCALAPPDATA 'Microsoft') 'WindowsApps') 'winget.exe'
        if (Test-Path -LiteralPath $fallback -PathType Leaf) { return $fallback }
    }
    return $null
}

function Find-DotNetCommand {
    if ($env:DOTNET_ROOT) {
        foreach ($leaf in @('dotnet.exe', 'dotnet')) {
            $candidate = Join-Path $env:DOTNET_ROOT $leaf
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }
    foreach ($name in @('dotnet.exe', 'dotnet')) {
        $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    foreach ($baseDir in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $baseDir) { continue }
        $candidate = Join-Path (Join-Path $baseDir 'dotnet') 'dotnet.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    return $null
}

function Find-WindowsNpxCli {
    Sync-ProcessEnvironmentPath
    foreach ($name in @('npx.cmd', 'npx')) {
        $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    if ($env:OS -eq 'Windows_NT') {
        foreach ($baseDir in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
            if (-not $baseDir) { continue }
            $p = Join-Path (Join-Path $baseDir 'nodejs') 'npx.cmd'
            if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
        }
    }
    return $null
}

function Get-AgentSkillInventory {
    $map = @{}
    $lockPath = Join-Path (Join-Path $HOME '.agents') '.skill-lock.json'
    $skillsRoot = Join-Path (Join-Path $HOME '.agents') 'skills'
    if (-not (Test-Path -LiteralPath $lockPath -PathType Leaf) -or -not (Test-Path -LiteralPath $skillsRoot -PathType Container)) {
        return $map
    }
    try {
        $lockObj = ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $lockPath -Raw -Encoding UTF8))
        if ($lockObj -and $lockObj.PSObject.Properties['skills'] -and $lockObj.skills) {
            foreach ($prop in $lockObj.skills.PSObject.Properties) {
                $skillName = [string]$prop.Name
                $skillMd = Join-Path (Join-Path $skillsRoot $skillName) 'SKILL.md'
                if (-not (Test-Path -LiteralPath $skillMd -PathType Leaf)) { continue }
                $val = $prop.Value
                if ($val -and $val.PSObject.Properties['source'] -and $val.source) {
                    $commit = if ($val.PSObject.Properties['commit'] -and $val.commit) { [string]$val.commit } else { '' }
                    $ver = if ($commit.Length -ge 7) { $commit.Substring(0, 7) } elseif ($commit) { $commit } else { 'tracked' }
                    $skillPath = if ($val.PSObject.Properties['skillPath'] -and $val.skillPath) { [string]$val.skillPath } else { '' }
                    $map[$skillName] = [pscustomobject]@{
                        Source    = [string]$val.source
                        SkillPath = $skillPath
                        Version   = $ver
                    }
                }
            }
        }
    } catch {}
    return $map
}

function Install-GlobalAgentSkill {
    param([Parameter(Mandatory)][string]$Spec)

    $npxCli = Find-WindowsNpxCli
    if (-not $npxCli) { return $false }
    if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) { return $false }

    $parts = $Spec -split '#', 2
    $repo = $parts[0]
    $skillName = $parts[1]
    $agentsRaw = if ($env:GENESIS_SKILL_AGENTS) { $env:GENESIS_SKILL_AGENTS } else { 'codex,cursor,github-copilot' }
    $agents = @($agentsRaw -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    $npxArgs = [Collections.Generic.List[string]]::new()
    foreach ($tok in @('--yes', 'skills', 'add', $repo, '-g', '-s', $skillName)) { $npxArgs.Add($tok) }
    if ($agents.Count -gt 0) {
        $npxArgs.Add('-a')
        foreach ($ag in $agents) { $npxArgs.Add($ag) }
    }
    $npxArgs.Add('-y')

    return (Invoke-ExternalWithLiveTick -Executable $npxCli -Arguments $npxArgs.ToArray())
}

function Update-AllGlobalAgentSkills {
    $npxCli = Find-WindowsNpxCli
    if (-not $npxCli) { throw 'Node.js (npx) is required to upgrade global skills.' }
    if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) { throw 'Git is required to upgrade global skills.' }
    $PSNativeCommandUseErrorActionPreference = $false
    & $npxCli --yes skills update -g -y
    return ($LASTEXITCODE -eq 0)
}

function Get-CommandToolVersion {
    param([Parameter(Mandatory)][string]$CommandName)

    $cmd = Get-Command $CommandName -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $exe = if ($cmd) { $cmd.Source } else { $null }
    if (-not $exe) {
        $candidates = [Collections.Generic.List[string]]::new()
        if ($env:LOCALAPPDATA) {
            $candidates.Add((Join-Path (Join-Path $env:LOCALAPPDATA 'cursor-agent') "$CommandName.exe"))
            $candidates.Add((Join-Path (Join-Path $env:LOCALAPPDATA 'cursor-agent') "$CommandName.cmd"))
        }
        if ($HOME) {
            $candidates.Add((Join-Path (Join-Path $HOME '.local\bin') "$CommandName.exe"))
            $candidates.Add((Join-Path (Join-Path $HOME '.local\bin') "$CommandName.cmd"))
        }
        foreach ($alt in $candidates) {
            if (Test-Path -LiteralPath $alt -PathType Leaf) { $exe = $alt; break }
        }
    }
    if (-not $exe) { return $null }

    $PSNativeCommandUseErrorActionPreference = $false
    $line = (& $exe --version 2>$null | Select-Object -First 1)
    if ($LASTEXITCODE -ne 0 -or -not $line) {
        $line = (& $exe -version 2>$null | Select-Object -First 1)
    }
    if (-not $line) { return 'installed' }
    $text = [string]$line
    if ($text -match 'v?([0-9]+(\.[0-9A-Za-z._+-]+)*)') {
        return $Matches[1]
    }
    return 'installed'
}

function Get-DotNetInventory {
    param($DotNetSource)

    $sdks = @{}
    $tools = @{}
    if (-not $DotNetSource) {
        return [pscustomobject]@{ Sdks = $sdks; Tools = $tools }
    }

    $PSNativeCommandUseErrorActionPreference = $false
    $prevTelemetry = $env:DOTNET_CLI_TELEMETRY_OPTOUT
    $prevNoLogo = $env:DOTNET_NOLOGO
    $env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    $env:DOTNET_NOLOGO = '1'
    try {
        $sdkLines = & $DotNetSource --list-sdks 2>$null
        if ($LASTEXITCODE -eq 0) {
            foreach ($line in @($sdkLines)) {
                $text = ([string]$line).Trim()
                if ($text -match '^(([0-9]+)\.[0-9A-Za-z._+-]+)\s+\[') {
                    $fullVer = $Matches[1]
                    $major = $Matches[2]
                    $sdks[$major] = $fullVer
                    $sdks['any'] = $fullVer
                }
            }
        }

        $toolLines = & $DotNetSource tool list --global 2>$null
        if ($LASTEXITCODE -eq 0) {
            foreach ($line in @($toolLines)) {
                $text = ([string]$line).Trim()
                if ($text -match '^([A-Za-z0-9._-]+)\s+([0-9][^\s]*)\s+') {
                    $tools[$Matches[1].ToLowerInvariant()] = $Matches[2]
                }
            }
        }
    } finally {
        $env:DOTNET_CLI_TELEMETRY_OPTOUT = $prevTelemetry
        $env:DOTNET_NOLOGO = $prevNoLogo
    }

    return [pscustomobject]@{ Sdks = $sdks; Tools = $tools }
}

function Install-DotNetGlobalTool {
    param(
        [Parameter(Mandatory)]$DotNetSource,
        [Parameter(Mandatory)][string]$ToolId
    )

    $PSNativeCommandUseErrorActionPreference = $false
    $prevTelemetry = $env:DOTNET_CLI_TELEMETRY_OPTOUT
    $prevNoLogo = $env:DOTNET_NOLOGO
    $env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    $env:DOTNET_NOLOGO = '1'
    try {
        return (Invoke-ExternalWithLiveTick -Executable $DotNetSource -Arguments @('tool', 'install', '--global', $ToolId))
    } finally {
        $env:DOTNET_CLI_TELEMETRY_OPTOUT = $prevTelemetry
        $env:DOTNET_NOLOGO = $prevNoLogo
    }
}

function Get-WindowsRegistryAppMap {
    $entries = [Collections.Generic.List[pscustomobject]]::new()
    if ($env:OS -ne 'Windows_NT') { return $entries.ToArray() }

    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        foreach ($prop in (Get-ItemProperty -Path $root -ErrorAction SilentlyContinue)) {
            $displayName = [string]$prop.DisplayName
            if ([string]::IsNullOrWhiteSpace($displayName)) { continue }
            $displayVer = [string]$prop.DisplayVersion
            $entries.Add([pscustomobject]@{
                Name    = $displayName
                Version = if ($displayVer) { $displayVer } else { 'installed' }
            })
        }
    }
    return $entries.ToArray()
}

function Get-WinGetInstalledVersions {
    param(
        [Parameter(Mandatory)]$WinGetSource,
        [string[]]$PackageIds = @()
    )

    $PSNativeCommandUseErrorActionPreference = $false
    $versions = @{}

    # Prefer a single JSON export pass to avoid locale-dependent headers and narrow-console ID truncation.
    $tempFile = Join-Path ([IO.Path]::GetTempPath()) ("genesis-winget-" + [Guid]::NewGuid().ToString('N') + ".json")
    try {
        $null = & $WinGetSource export --output $tempFile --source winget --include-versions --disable-interactivity 2>$null
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $tempFile -PathType Leaf)) {
            $exported = ConvertFrom-Json -InputObject ([string](Get-Content -LiteralPath $tempFile -Raw -Encoding UTF8))
            foreach ($src in @($exported.Sources)) {
                foreach ($pkg in @($src.Packages)) {
                    $id = [string]$pkg.PackageIdentifier
                    if ($id) {
                        $ver = [string]$pkg.Version
                        $versions[$id.ToLowerInvariant()] = if ($ver) { $ver } else { 'installed' }
                    }
                }
            }
            return $versions
        }
    } catch {
        # Fall back to exact per-ID list queries below.
    } finally {
        if (Test-Path -LiteralPath $tempFile) {
            Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
        }
    }

    foreach ($id in ($PackageIds | Where-Object { $_ } | Select-Object -Unique)) {
        if ($id.EndsWith('.*')) {
            $baseId = $id.Substring(0, $id.Length - 2)
            $output = & $WinGetSource list --id $baseId --source winget --disable-interactivity
            $code = $LASTEXITCODE
            if ($code -eq 0) {
                $pattern = '([A-Za-z0-9._+-]*' + [regex]::Escape("$baseId.") + '[0-9]+)\s+(\S+)'
                foreach ($line in @($output)) {
                    $text = [string]$line
                    if ($text -match $pattern) {
                        $versions[$Matches[1].ToLowerInvariant()] = $Matches[2]
                    }
                }
            } elseif ($code -ne [int]0x8A150014) {
                $output | Out-Host
                throw "WinGet list failed for $id (exit code $code)."
            }
            continue
        }

        $output = & $WinGetSource list --id $id --exact --source winget --disable-interactivity
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            $detectedVer = 'installed'
            foreach ($line in @($output)) {
                $text = [string]$line
                if ($text -match ([regex]::Escape($id) + '\s+(\S+)')) {
                    $detectedVer = $Matches[1]
                    break
                }
            }
            $versions[$id.ToLowerInvariant()] = $detectedVer
        } elseif ($code -ne [int]0x8A150014) {
            $output | Out-Host
            throw "WinGet list failed for $id (exit code $code)."
        }
    }
    return $versions
}

function Find-MatchingWinGetVersion {
    param(
        [Parameter(Mandatory)][hashtable]$WinGetMap,
        [Parameter(Mandatory)][string]$PackageSpec
    )

    if (-not $PackageSpec.EndsWith('.*')) {
        $key = $PackageSpec.ToLowerInvariant()
        if ($WinGetMap.ContainsKey($key)) { return $WinGetMap[$key] }
        return $null
    }

    $prefix = $PackageSpec.Substring(0, $PackageSpec.Length - 1).ToLowerInvariant()
    $pattern = '^' + [regex]::Escape($prefix) + '([0-9]+)$'
    $bestMajor = -1
    $bestVer = $null
    foreach ($k in $WinGetMap.Keys) {
        if ($k -match $pattern) {
            $maj = [int]$Matches[1]
            if ($maj -gt $bestMajor) {
                $bestMajor = $maj
                $bestVer = $WinGetMap[$k]
            }
        }
    }
    return $bestVer
}

function Update-WinGetSource {
    param([Parameter(Mandatory)]$WinGetSource)

    $PSNativeCommandUseErrorActionPreference = $false
    if ($WinGetSource -is [string]) {
        $stamp = Join-Path ([IO.Path]::GetTempPath()) 'genesis-winget-sync.stamp'
        if ((Test-Path -LiteralPath $stamp -PathType Leaf) -and
            (((Get-Date) - (Get-Item -LiteralPath $stamp).LastWriteTime).TotalMinutes -lt 360)) {
            return
        }
        Publish-GenesisEvent -EventName 'SyncIndex' -Payload @{ Manager = 'WinGet' }
        try {
            $proc = Start-Process -FilePath $WinGetSource -ArgumentList @('source', 'update', '--name', 'winget', '--disable-interactivity') `
                -NoNewWindow -PassThru -RedirectStandardOutput ([IO.Path]::GetTempFileName()) -RedirectStandardError ([IO.Path]::GetTempFileName())
            if (-not $proc.WaitForExit(20000)) {
                try { $proc.Kill() } catch {}
            } else {
                Set-Content -LiteralPath $stamp -Value ([DateTime]::UtcNow.ToString('o')) -Encoding UTF8 -ErrorAction SilentlyContinue
            }
        } catch {}
        return
    }

    Publish-GenesisEvent -EventName 'SyncIndex' -Payload @{ Manager = 'WinGet' }
    $null = & $WinGetSource source update --name winget --disable-interactivity 2>$null
}

function Resolve-LatestWinGetPackageId {
    param(
        [Parameter(Mandatory)]$WinGetSource,
        [Parameter(Mandatory)][string]$PackageSpec
    )

    if (-not $PackageSpec.EndsWith('.*')) { return $PackageSpec }

    $PSNativeCommandUseErrorActionPreference = $false
    $baseId = $PackageSpec.Substring(0, $PackageSpec.Length - 2)
    $prefixDot = "$baseId."
    $pattern = '(?i)\b(' + [regex]::Escape($prefixDot) + '([0-9]+))\b'
    $output = & $WinGetSource search --id $baseId --source winget --disable-interactivity
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to resolve latest WinGet package ID for '$PackageSpec'."
    }

    $bestMajor = -1
    $bestId = $null
    foreach ($line in @($output)) {
        $text = [string]$line
        foreach ($m in [regex]::Matches($text, $pattern)) {
            $candidateId = $m.Groups[1].Value
            $maj = [int]$m.Groups[2].Value
            if ($maj -gt $bestMajor) {
                $bestMajor = $maj
                $bestId = $candidateId
            }
        }
    }

    if (-not $bestId) {
        throw "No stable numbered WinGet package found matching '$PackageSpec'."
    }
    return $bestId
}

function Invoke-ExternalWithLiveTick {
    param(
        [Parameter(Mandatory)]$Executable,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    $PSNativeCommandUseErrorActionPreference = $false
    if ($Executable -isnot [string] -or [Console]::IsOutputRedirected) {
        & $Executable @Arguments
        return ($LASTEXITCODE -eq 0)
    }

    $outFile = Join-Path ([IO.Path]::GetTempPath()) ("genesis-step-" + [Guid]::NewGuid().ToString('N') + ".log")
    $errFile = "$outFile.err"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $proc = Start-Process -FilePath $Executable -ArgumentList $Arguments -NoNewWindow -PassThru `
            -RedirectStandardOutput $outFile -RedirectStandardError $errFile
        while (-not $proc.WaitForExit(200)) {
            $phase = 'installing...'
            if (Test-Path -LiteralPath $outFile -PathType Leaf) {
                $raw = [string](Get-Content -LiteralPath $outFile -Raw -ErrorAction SilentlyContinue)
                $mbMatches = [regex]::Matches($raw, '(\d+(\.\d+)?\s*(KB|MB|GB)\s*/\s*\d+(\.\d+)?\s*(KB|MB|GB))')
                $pctMatches = [regex]::Matches($raw, '(\d+(\.\d+)?%)')
                if ($mbMatches.Count -gt 0) {
                    $phase = "downloading $($mbMatches[$mbMatches.Count - 1].Value)"
                } elseif ($pctMatches.Count -gt 0) {
                    $phase = "downloading $($pctMatches[$pctMatches.Count - 1].Value)"
                } elseif ($raw -match '(?i)Starting package install') {
                    $phase = 'running installer...'
                } elseif ($raw -match '(?i)Verif') {
                    $phase = 'verifying...'
                } elseif ($raw -match '(?i)Download') {
                    $phase = 'downloading...'
                }
            }
            Publish-GenesisEvent -EventName 'InstallStepTick' -Payload @{
                Phase   = $phase
                Elapsed = "$([int]$sw.Elapsed.TotalSeconds)s"
            }
        }
        return ($proc.ExitCode -eq 0)
    } finally {
        Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue
    }
}

function Install-WinGetPackage {
    param(
        [Parameter(Mandatory)]$WinGetSource,
        [Parameter(Mandatory)][string]$PackageId
    )

    $PSNativeCommandUseErrorActionPreference = $false
    $resolvedId = Resolve-LatestWinGetPackageId -WinGetSource $WinGetSource -PackageSpec $PackageId
    return (Invoke-ExternalWithLiveTick -Executable $WinGetSource -Arguments @('install', '--id', $resolvedId, '--exact', '--source', 'winget', '--no-upgrade'))
}

function Install-WinGetOfficial {
    if (Find-WinGetCommand) { return $true }
    try {
        if (Get-Command Add-AppxPackage -ErrorAction SilentlyContinue) {
            try {
                Add-AppxPackage -RegisterByFamilyName -MainPackage 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe' -ErrorAction Stop
                Sync-ProcessEnvironmentPath
                if (Find-WinGetCommand) { return $true }
            } catch {
                # Fall through to official evergreen download.
            }

            $url = if ($env:GENESIS_WINGET_INSTALL_URL) { $env:GENESIS_WINGET_INSTALL_URL } else { 'https://aka.ms/getwinget' }
            $bundle = Join-Path ([IO.Path]::GetTempPath()) ("genesis-winget-" + [Guid]::NewGuid().ToString('N') + ".msixbundle")
            try {
                Invoke-WebRequest -Uri $url -OutFile $bundle -UseBasicParsing
                Add-AppxPackage -Path $bundle -ErrorAction Stop
            } finally {
                Remove-Item -LiteralPath $bundle -Force -ErrorAction SilentlyContinue
            }
            Sync-ProcessEnvironmentPath
            return [bool](Find-WinGetCommand)
        }
    } catch {
        return $false
    }
    return $false
}

function Install-OfficialPowerShellScript {
    param([Parameter(Mandatory)][string]$ScriptUrl)
    try {
        $content = (Invoke-WebRequest -Uri $ScriptUrl -UseBasicParsing).Content
        if ([string]::IsNullOrWhiteSpace($content)) { return $false }
        $sb = [scriptblock]::Create($content)
        & $sb
        Sync-ProcessEnvironmentPath
        return $true
    } catch {
        return $false
    }
}

function Test-DotNetSdkInstalled {
    $dn = Find-DotNetCommand
    if (-not $dn) { return $false }
    $inv = Get-DotNetInventory -DotNetSource $dn
    return $inv.Sdks.ContainsKey('any')
}

function Start-OfficialWindowsInstaller {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$InstallerUrl
    )

    $ext = if ($InstallerUrl -match '\.msi($|\?)') { '.msi' } else { '.exe' }
    $dir = Join-Path ([IO.Path]::GetTempPath()) ("genesis-installer-" + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($dir)
    $file = Join-Path $dir "$Id$ext"
    try {
        Invoke-WebRequest -Uri $InstallerUrl -OutFile $file -UseBasicParsing
    } catch {
        Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }
    Start-Process -FilePath $file
    return $file
}

function Open-OfficialWebPage {
    param([Parameter(Mandatory)][string]$Url)
    Start-Process -FilePath $Url
}

function Get-ShellProfileState {
    param([string]$Target, [string]$Template)

    if (-not (Test-Path -LiteralPath $Target)) {
        return 'missing'
    }
    if ((Test-Path -LiteralPath $Target -PathType Leaf) -and
        ((Get-FileHash -LiteralPath $Target).Hash -eq (Get-FileHash -LiteralPath $Template).Hash)) {
        return 'template'
    }
    return 'preserved'
}

function Install-ShellProfileIfMissing {
    param([string]$Target, [string]$Template)
    if (Test-Path -LiteralPath $Target) { return }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Target))
    [IO.File]::Copy($Template, $Target, $false)
}

function Get-LocalGitIdentitySummary {
    $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $gitCmd) { return $null }
    $PSNativeCommandUseErrorActionPreference = $false
    $name = (& $gitCmd.Source config --get user.name 2>$null | Select-Object -First 1)
    $email = (& $gitCmd.Source config --get user.email 2>$null | Select-Object -First 1)
    if ($name -and $email) { return "$name <$email>" }
    return $null
}

function Set-LocalGitIdentity {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Email
    )
    $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $gitCmd) { return $false }
    $localConfig = Join-Path $HOME '.gitconfig.local'
    $PSNativeCommandUseErrorActionPreference = $false
    $curName = (& $gitCmd.Source config --get user.name 2>$null | Select-Object -First 1)
    $curEmail = (& $gitCmd.Source config --get user.email 2>$null | Select-Object -First 1)
    if (-not $curName -and $Name) {
        & $gitCmd.Source config --file $localConfig user.name $Name
        if ($LASTEXITCODE -ne 0) { return $false }
    }
    if (-not $curEmail -and $Email) {
        & $gitCmd.Source config --file $localConfig user.email $Email
        if ($LASTEXITCODE -ne 0) { return $false }
    }
    return $true
}

function Register-GenesisDefaultWindowsPlugins {
    param([Parameter(Mandatory)][string]$ScriptRoot)

    # 1. Auto-Installer Provider Strategies (ordered by Priority: OS Package Manager 10 -> Runtime Tool Manager 20)
    Register-GenesisProvider -Name 'winget' -ItemProperty 'winget' -Priority 10 `
        -TestAvailable { [bool](Find-WinGetCommand) } `
        -UnavailableReason 'WinGet not found' `
        -ValidateSpec {
            param($Spec, $Id, $Path)
            if ($Spec -notmatch '^[A-Za-z0-9][A-Za-z0-9._+-]*(\.\*)?$') {
                throw "Invalid WinGet package ID '$Spec' for '$Id' in $Path"
            }
            if ($Spec -match '(\.[0-9]+)+$' -or $Spec -match '\.20[0-9]{2}\.') {
                throw "Hardcoded version in WinGet package ID '$Spec' for '$Id' is not allowed; use an unversioned ID or '.*' wildcard in $Path"
            }
        } `
        -FormatMenuTag { param($Spec) "winget:$Spec" } `
        -FormatCliDetail { param($Spec) "WinGet: $Spec" } `
        -SyncIndex {
            $wg = Find-WinGetCommand
            if ($wg) { Update-WinGetSource -WinGetSource $wg }
        } `
        -InstallItem {
            param($Item)
            $wg = Find-WinGetCommand
            if (-not $wg) { return $false }
            return (Install-WinGetPackage -WinGetSource $wg -PackageId $Item.WinGet)
        } `
        -PostGroupRefresh { Sync-ProcessEnvironmentPath } `
        -Bootstrap { Install-WinGetOfficial }

    Register-GenesisProvider -Name 'dotnet-tool' -ItemProperty 'dotnetTool' -Priority 20 `
        -TestAvailable { [bool]((Find-DotNetCommand) -or (Find-WinGetCommand)) } `
        -UnavailableReason '.NET SDK not found' `
        -ValidateSpec {
            param($Spec, $Id, $Path)
            if ($Spec -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
                throw "Invalid dotnetTool ID '$Spec' for '$Id' in $Path"
            }
        } `
        -FormatMenuTag { param($Spec) 'dotnet-tool' } `
        -FormatCliDetail { param($Spec) "dotnet tool: $Spec" } `
        -InstallItem {
            param($Item)
            $dn = Find-DotNetCommand
            if (-not $dn) { return $false }
            return (Install-DotNetGlobalTool -DotNetSource $dn -ToolId $Item.DotNetTool)
        } `
        -GetMissingPrereqId {
            if (-not (Test-DotNetSdkInstalled)) { return 'dotnet-sdk' }
            return $null
        }

    Register-GenesisProvider -Name 'npx-skill' -ItemProperty 'npxSkill' -Priority 25 `
        -TestAvailable { [bool](((Find-WindowsNpxCli) -and (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) -or (Find-WinGetCommand)) } `
        -UnavailableReason 'Node.js (npx) or Git not found' `
        -ValidateSpec {
            param($Spec, $Id, $Path)
            $skillSource = ($Spec -split '#', 2)[0]
            if ($Spec -notmatch '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*#(\*|[a-z0-9][a-z0-9._-]*)$' -or $skillSource -match '(^|/)\.\.?(/|$)') {
                throw "Invalid npxSkill spec '$Spec' for '$Id' in $Path"
            }
        } `
        -FormatMenuTag { param($Spec) 'npx-skill' } `
        -FormatCliDetail {
            param($Spec)
            $parts = $Spec -split '#', 2
            return "npx skills: $($parts[0]) ($($parts[1]))"
        } `
        -InstallItem {
            param($Item)
            return (Install-GlobalAgentSkill -Spec $Item.NpxSkill)
        } `
        -GetMissingPrereqId {
            param($Item)
            $reqs = [Collections.Generic.List[string]]::new()
            if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) { $reqs.Add('git') }
            if (-not (Find-WindowsNpxCli)) { $reqs.Add('node') }
            if ($Item -and $Item.Id -eq 'ffmpeg-skill' -and -not (Get-CommandToolVersion -CommandName 'ffmpeg')) { $reqs.Add('ffmpeg') }
            return $reqs.ToArray()
        }

    Register-GenesisProvider -Name 'ps-script' -ItemProperty 'scriptUrl' -Priority 30 `
        -TestAvailable { $true } `
        -UnavailableReason 'PowerShell unavailable' `
        -ValidateSpec {
            param($Spec, $Id, $Path)
            if ($Spec -notmatch '^https://\S+$') {
                throw "scriptUrl must be HTTPS for '$Id' in $Path"
            }
        } `
        -FormatMenuTag { param($Spec) 'official-script' } `
        -FormatCliDetail { param($Spec) "official install script: $Spec" } `
        -InstallItem {
            param($Item)
            return (Install-OfficialPowerShellScript -ScriptUrl $Item.scriptUrl)
        } `
        -PostGroupRefresh { Sync-ProcessEnvironmentPath }

    # 2. Version Detector Chain of Responsibility (Order 10 -> 50)
    Register-GenesisDetector -Name 'dotnet-sdk' -Order 10 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.DotNetSdk -and $Ctx.DotNet.Sdks.ContainsKey($Item.DotNetSdk)) {
            return $Ctx.DotNet.Sdks[$Item.DotNetSdk]
        }
        return $null
    }
    Register-GenesisDetector -Name 'dotnet-tool' -Order 20 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.DotNetTool) {
            $key = $Item.DotNetTool.ToLowerInvariant()
            if ($Ctx.DotNet.Tools.ContainsKey($key)) { return $Ctx.DotNet.Tools[$key] }
        }
        return $null
    }
    Register-GenesisDetector -Name 'npx-skill' -Order 25 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.NpxSkill -and $Ctx.PSObject.Properties['AgentSkills']) {
            $parts = $Item.NpxSkill -split '#', 2
            $source = $parts[0]
            $skillName = $parts[1]
            $segs = $source -split '/'
            $repo = "$($segs[0])/$($segs[1])"
            $subpath = if ($segs.Length -gt 2) { ($segs[2..($segs.Length - 1)] -join '/') } else { '' }

            if ($skillName -eq '*') {
                $matched = @($Ctx.AgentSkills.Values | Where-Object {
                    $_.Source -eq $repo -and (-not $subpath -or ($_.PSObject.Properties['SkillPath'] -and $_.SkillPath -and $_.SkillPath.StartsWith("$subpath/")))
                })
                if ($matched.Count -gt 0) {
                    $firstVer = [string]$matched[0].Version
                    $unit = if ($matched.Count -eq 1) { 'skill' } else { 'skills' }
                    if ($firstVer -and $firstVer -ne 'tracked') {
                        return "$firstVer · $($matched.Count) $unit"
                    }
                    return "$($matched.Count) $unit"
                }
                return $null
            }

            if ($Ctx.AgentSkills.ContainsKey($skillName)) {
                $entry = $Ctx.AgentSkills[$skillName]
                if ($entry.Source -eq $repo -and (-not $subpath -or ($entry.PSObject.Properties['SkillPath'] -and $entry.SkillPath -and $entry.SkillPath.StartsWith("$subpath/")))) {
                    return $entry.Version
                }
            }
        }
        return $null
    }
    Register-GenesisDetector -Name 'winget' -Order 30 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.WinGet) {
            return (Find-MatchingWinGetVersion -WinGetMap $Ctx.WinGetMap -PackageSpec $Item.WinGet)
        }
        return $null
    }
    Register-GenesisDetector -Name 'registry' -Order 40 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.DetectName) {
            foreach ($reg in $Ctx.RegistryApps) {
                if ($reg.Name -match $Item.DetectName) { return $reg.Version }
            }
        }
        return $null
    }
    Register-GenesisDetector -Name 'cmd' -Order 50 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.DetectCmd) {
            return (Get-CommandToolVersion -CommandName $Item.DetectCmd)
        }
        return $null
    }
    Register-GenesisDetector -Name 'font' -Order 55 -DetectVersion {
        param($Item, $Ctx)
        if ($Item.DetectFont -and $env:OS -eq 'Windows_NT') {
            foreach ($fontRoot in @(
                $(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts' }),
                $(if ($env:WINDIR) { Join-Path $env:WINDIR 'Fonts' })
            )) {
                if ($fontRoot -and (Test-Path -LiteralPath $fontRoot -PathType Container)) {
                    $found = Get-ChildItem -LiteralPath $fontRoot -Filter $Item.DetectFont -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($found) { return 'installed' }
                }
            }
        }
        return $null
    }

    # 3. Non-Overwriting Configuration Target Strategies
    $script:GenesisProfileTemplate = Join-Path (Join-Path $ScriptRoot 'config') 'Profile.ps1'
    Register-GenesisConfigTarget -Key 'profile' -Group 'dotfiles' `
        -Label 'PowerShell Profile' -Description 'PowerShell 启动与 ~/.dotnet/tools PATH 配置' `
        -InteractiveOnly $false `
        -GetState {
            if (-not $PROFILE.CurrentUserAllHosts) { return 'unavailable:no host profile path' }
            return (Get-ShellProfileState -Target $PROFILE.CurrentUserAllHosts -Template $script:GenesisProfileTemplate)
        } `
        -ApplyIfMissing {
            if (-not $PROFILE.CurrentUserAllHosts) { throw 'The current PowerShell host does not provide a user profile path.' }
            Install-ShellProfileIfMissing -Target $PROFILE.CurrentUserAllHosts -Template $script:GenesisProfileTemplate
            return $PROFILE.CurrentUserAllHosts
        }

    Register-GenesisConfigTarget -Key 'git_identity' -Group 'git' `
        -Label 'Git user.name & user.email' -Description '写入 ~/.gitconfig.local 本机提交身份' `
        -InteractiveOnly $true `
        -GetState {
            $cur = Get-LocalGitIdentitySummary
            if ($cur) { return "configured:$cur" }
            if (Get-Command git -CommandType Application -ErrorAction SilentlyContinue) { return 'missing' }
            return 'unavailable:git not available'
        }
}
