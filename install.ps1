#requires -Version 5.1
# GENESIS unified root entry point & zero-Git one-line installer for Windows (PowerShell 5.1 & PowerShell 7+).
#
# Local repository clone (runs local scripts directly — zero GitHub Release download):
#   .\install.ps1
#   .\install.ps1 -Profile FullStack
#   .\install.ps1 -Action Install -Profile DotNet -Personalize all
#
# Fresh machine without Git / clone (downloads & verifies latest GitHub Release):
#   irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1 | iex
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1))) -Profile FullStack
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/AGIBuild/genesis/main/install.ps1))) -Action Install -Profile DotNet,Dev -Personalize all

param(
    [string]$Action = '',
    [Alias('Profile', 'Role')]
    [string[]]$PackageProfile = @(),
    [string[]]$Only = @(),
    [string[]]$Personalize = @(),
    [string]$AppSource = '',
    [string]$Lang = '',
    [switch]$ConfigureShell,
    [switch]$UpgradeSkills
)

$ErrorActionPreference = 'Stop'

if ($Action -and $Action -notin @('Setup', 'Plan', 'Install', 'Check')) {
    throw "GENESIS: invalid -Action '$Action' (expected Setup, Plan, Install, or Check)"
}
if ($AppSource -and $AppSource -notin @('Winget', 'Official')) {
    throw "GENESIS: invalid -AppSource '$AppSource' (expected Winget or Official)"
}

# Ensure TLS 1.2 is enabled on Windows PowerShell 5.1 before contacting GitHub.
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {}

function Write-GenesisInstallerMessage {
    param([Parameter(Mandatory)][string]$Message)
    Write-Output "GENESIS: $Message"
}

function Resolve-GenesisProxyUrl {
    param(
        [Parameter(Mandatory)][string]$Url,
        [string]$Proxy
    )
    if ([string]::IsNullOrWhiteSpace($Proxy)) {
        return $Url
    }
    return ($Proxy.TrimEnd('/') + '/' + $Url)
}

function Invoke-GenesisDownload {
    param(
        [Parameter(Mandatory)][string]$Url,
        [Parameter(Mandatory)][string]$Destination
    )
    $parsedUri = $null
    if ([Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$parsedUri) -and $parsedUri.IsFile) {
        if (-not (Test-Path -LiteralPath $parsedUri.LocalPath -PathType Leaf)) {
            throw "Local file not found: $($parsedUri.LocalPath)"
        }
        Copy-Item -LiteralPath $parsedUri.LocalPath -Destination $Destination -Force
        return
    }

    $prevProgress = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try {
        $lastError = $null
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            try {
                Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing -ErrorAction Stop
                return
            } catch {
                $lastError = $_
                if ($attempt -lt 3) {
                    Start-Sleep -Seconds $attempt
                }
            }
        }
        throw "failed to download ${Url}: $($lastError.Exception.Message)"
    } finally {
        $ProgressPreference = $prevProgress
    }
}

function Assert-GenesisChecksum {
    param(
        [Parameter(Mandatory)][string]$ArchiveFile,
        [Parameter(Mandatory)][string]$ArchiveName,
        [Parameter(Mandatory)][string]$SumsFile
    )
    $expected = $null
    foreach ($line in (Get-Content -LiteralPath $SumsFile -Encoding UTF8)) {
        if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') {
            if ($Matches[2] -eq $ArchiveName) {
                $expected = $Matches[1].ToLowerInvariant()
                break
            }
        }
    }
    if (-not $expected) {
        throw "GENESIS: checksum entry for $ArchiveName not found in SHA256SUMS"
    }

    $actual = (Get-FileHash -LiteralPath $ArchiveFile -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $expected) {
        throw "GENESIS: SHA256 mismatch for $ArchiveName (expected $expected, got $actual)"
    }
}

function Add-GenesisBinToPath {
    param(
        [Parameter(Mandatory)][string]$BinDir,
        [bool]$SkipPersist
    )
    $sep = [IO.Path]::PathSeparator
    $currentEntries = @($env:PATH -split [regex]::Escape([string]$sep) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $normalizedTarget = $BinDir.TrimEnd('\', '/')
    $inSession = $false
    foreach ($entry in $currentEntries) {
        if ($entry.TrimEnd('\', '/').Equals($normalizedTarget, [StringComparison]::OrdinalIgnoreCase)) {
            $inSession = $true
            break
        }
    }
    if (-not $inSession) {
        $env:PATH = if ($env:PATH) { "$BinDir$sep$($env:PATH)" } else { $BinDir }
    }

    if ($SkipPersist -or $env:OS -ne 'Windows_NT') {
        return
    }

    try {
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        $userEntries = @($userPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        foreach ($entry in $userEntries) {
            if ($entry.TrimEnd('\', '/').Equals($normalizedTarget, [StringComparison]::OrdinalIgnoreCase)) {
                return
            }
        }
        $updatedUserPath = if ([string]::IsNullOrWhiteSpace($userPath)) {
            $BinDir
        } else {
            "$($userPath.TrimEnd(';'));$BinDir"
        }
        [Environment]::SetEnvironmentVariable('Path', $updatedUserPath, 'User')
    } catch {
        Write-GenesisInstallerMessage "Warning: could not update User PATH automatically; add $BinDir to PATH manually."
    }
}

$repo = if ($env:GENESIS_REPO) { $env:GENESIS_REPO } else { 'AGIBuild/genesis' }
$version = if ($env:GENESIS_VERSION) { $env:GENESIS_VERSION } else { 'latest' }
$ghProxy = if ($env:GENESIS_GH_PROXY) { $env:GENESIS_GH_PROXY } else { '' }
$defaultInstallDir = if ($env:LOCALAPPDATA) {
    Join-Path (Join-Path $env:LOCALAPPDATA 'genesis') 'app'
} else {
    Join-Path (Join-Path (Join-Path $HOME '.local') 'share') 'genesis'
}
$defaultBinDir = if ($env:LOCALAPPDATA) {
    Join-Path (Join-Path $env:LOCALAPPDATA 'genesis') 'bin'
} else {
    Join-Path (Join-Path $HOME '.local') 'bin'
}
$installDir = if ($env:GENESIS_INSTALL_DIR) { $env:GENESIS_INSTALL_DIR } else { $defaultInstallDir }
$binDir = if ($env:GENESIS_BIN_DIR) { $env:GENESIS_BIN_DIR } else { $defaultBinDir }
$archiveUrlOverride = if ($env:GENESIS_ARCHIVE_URL) { $env:GENESIS_ARCHIVE_URL } else { '' }
$checksumsUrlOverride = if ($env:GENESIS_CHECKSUMS_URL) { $env:GENESIS_CHECKSUMS_URL } else { '' }
$skipRun = ($env:GENESIS_SKIP_RUN -eq '1')
$noModifyPath = ($env:GENESIS_NO_MODIFY_PATH -eq '1')
$forceRelease = ($env:GENESIS_FORCE_RELEASE -eq '1')
$noShim = ($env:GENESIS_NO_SHIM -eq '1')

function Write-GenesisWindowsShims {
    param(
        [Parameter(Mandatory)][string]$EntryPath,
        [Parameter(Mandatory)][string]$TargetBinDir,
        [bool]$SkipPersistPath
    )
    if ($noShim) { return }
    [void][IO.Directory]::CreateDirectory($TargetBinDir)

    $escapedEntry = $EntryPath.Replace("'", "''")
    $psShim = @"
& '$escapedEntry' @args
"@
    Set-Content -LiteralPath (Join-Path $TargetBinDir 'genesis.ps1') -Value $psShim -Encoding UTF8

    $cmdShim = @"
@echo off
setlocal
where pwsh >nul 2>nul
if %errorlevel%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "$EntryPath" %*
) else (
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$EntryPath" %*
)
exit /b %errorlevel%
"@
    Set-Content -LiteralPath (Join-Path $TargetBinDir 'genesis.cmd') -Value $cmdShim -Encoding ASCII

    Add-GenesisBinToPath -BinDir $TargetBinDir -SkipPersist:$SkipPersistPath
}

$localEntry = if ($PSScriptRoot) { Join-Path (Join-Path $PSScriptRoot 'windows') 'Setup.ps1' } else { '' }
$localCatalog = if ($PSScriptRoot) { Join-Path (Join-Path (Join-Path $PSScriptRoot 'windows') 'catalog') 'software.json' } else { '' }
$useLocalCheckout = (-not $forceRelease) -and
    [string]::IsNullOrWhiteSpace($archiveUrlOverride) -and
    (-not [string]::IsNullOrWhiteSpace($localEntry)) -and
    (Test-Path -LiteralPath $localEntry -PathType Leaf) -and
    (Test-Path -LiteralPath $localCatalog -PathType Leaf)

$effectiveAction = if ($Action) { $Action } else { 'Setup' }

if ($useLocalCheckout) {
    $entry = $localEntry
    if ($skipRun -or ($effectiveAction -notin @('Plan', 'Check'))) {
        Write-GenesisWindowsShims -EntryPath $entry -TargetBinDir $binDir -SkipPersistPath:$noModifyPath
    }
    Write-GenesisInstallerMessage "Using local repository checkout at $PSScriptRoot (skipping release download)."
} else {
    $archiveName = 'genesis-windows.zip'
    if (-not [string]::IsNullOrWhiteSpace($archiveUrlOverride)) {
        $archiveUrl = $archiveUrlOverride
        $sumsUrl = $checksumsUrlOverride
    } else {
        if ($version -eq 'latest') {
            $baseUrl = "https://github.com/$repo/releases/latest/download"
        } else {
            $baseUrl = "https://github.com/$repo/releases/download/$version"
        }
        $archiveUrl = Resolve-GenesisProxyUrl -Url "$baseUrl/$archiveName" -Proxy $ghProxy
        $sumsUrl = Resolve-GenesisProxyUrl -Url "$baseUrl/SHA256SUMS" -Proxy $ghProxy
    }

    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("genesis-install-" + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($tmpDir)

    try {
        $archivePath = Join-Path $tmpDir $archiveName
        Write-GenesisInstallerMessage "Downloading $archiveName ($version)..."
        Invoke-GenesisDownload -Url $archiveUrl -Destination $archivePath

        if (-not [string]::IsNullOrWhiteSpace($sumsUrl)) {
            $sumsPath = Join-Path $tmpDir 'SHA256SUMS'
            $sumsDownloaded = $false
            try {
                Invoke-GenesisDownload -Url $sumsUrl -Destination $sumsPath
                $sumsDownloaded = $true
            } catch {
                if (-not [string]::IsNullOrWhiteSpace($checksumsUrlOverride)) {
                    throw "GENESIS: failed to download checksums from ${sumsUrl}: $($_.Exception.Message)"
                }
                Write-GenesisInstallerMessage 'Warning: SHA256SUMS not available for this release; skipping verification.'
            }
            if ($sumsDownloaded) {
                Assert-GenesisChecksum -ArchiveFile $archivePath -ArchiveName $archiveName -SumsFile $sumsPath
                Write-GenesisInstallerMessage "Verified SHA256 checksum for $archiveName."
            }
        }

        $stageDir = Join-Path $tmpDir 'stage'
        [void][IO.Directory]::CreateDirectory($stageDir)
        Expand-Archive -LiteralPath $archivePath -DestinationPath $stageDir -Force

        $stagedEntry = Join-Path (Join-Path $stageDir 'windows') 'Setup.ps1'
        if (-not (Test-Path -LiteralPath $stagedEntry -PathType Leaf)) {
            throw 'GENESIS: invalid archive: missing windows/Setup.ps1'
        }

        $installParent = Split-Path -Parent $installDir
        if ($installParent) {
            [void][IO.Directory]::CreateDirectory($installParent)
        }
        if (Test-Path -LiteralPath $installDir) {
            Remove-Item -LiteralPath $installDir -Recurse -Force
        }
        try {
            Move-Item -LiteralPath $stageDir -Destination $installDir
        } catch {
            Copy-Item -LiteralPath $stageDir -Destination $installDir -Recurse -Force
        }

        $entry = Join-Path (Join-Path $installDir 'windows') 'Setup.ps1'
        Write-GenesisWindowsShims -EntryPath $entry -TargetBinDir $binDir -SkipPersistPath:$noModifyPath
        Write-GenesisInstallerMessage "Installed GENESIS to $installDir (command: $(Join-Path $binDir 'genesis.cmd'))"
    } finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($skipRun) {
    return
}

$forwardParams = @{ Action = $effectiveAction }
if ($PackageProfile.Count -gt 0) { $forwardParams['PackageProfile'] = $PackageProfile }
if ($Only.Count -gt 0) { $forwardParams['Only'] = $Only }
if ($Personalize.Count -gt 0) { $forwardParams['Personalize'] = $Personalize }
if ($AppSource) { $forwardParams['AppSource'] = $AppSource }
if ($Lang) { $forwardParams['Lang'] = $Lang }
if ($ConfigureShell.IsPresent) { $forwardParams['ConfigureShell'] = $true }
if ($UpgradeSkills.IsPresent) { $forwardParams['UpgradeSkills'] = $true }

& $entry @forwardParams
