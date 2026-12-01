# UI layer: Zero-dependency internationalization (i18n) for PowerShell 5.1 & PowerShell 7+.
# Supports 4-level language resolution (-Lang > GENESIS_LANG > ~/.config/genesis/lang > OS UI culture),
# automatic fallback chain (zh-TW -> zh-CN -> en), non-UTF-8 console protection,
# and instant live language switching ('l') inside interactive TUI menus.

$script:GenesisLang = 'en'
$script:GenesisLocalesDir = ''
$script:GenesisI18nMap = @{}

function Resolve-GenesisLangCode {
    param([AllowEmptyString()][string]$Raw)
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }
    $clean = $Raw.Trim()
    $dotIdx = $clean.IndexOf('.')
    if ($dotIdx -ge 0) { $clean = $clean.Substring(0, $dotIdx) }
    $atIdx = $clean.IndexOf('@')
    if ($atIdx -ge 0) { $clean = $clean.Substring(0, $atIdx) }
    $lower = $clean.ToLowerInvariant().Replace('_', '-')

    if ($lower -eq 'en' -or $lower.StartsWith('en-')) { return 'en' }
    if ($lower -in @('zh-tw', 'zh-hk', 'zh-mo', 'zh-hant') -or $lower.StartsWith('zh-hant-')) { return 'zh-TW' }
    if ($lower -eq 'zh' -or $lower -in @('zh-cn', 'zh-sg', 'zh-hans') -or $lower.StartsWith('zh-hans-') -or $lower.StartsWith('zh-')) { return 'zh-CN' }
    return $null
}

function Get-GenesisLangPrefFile {
    if ($env:GENESIS_LANG_FILE) { return $env:GENESIS_LANG_FILE }
    return (Join-Path (Join-Path (Join-Path $HOME '.config') 'genesis') 'lang')
}

function Save-GenesisLangPref {
    param([Parameter(Mandatory)][string]$Lang)
    try {
        $file = Get-GenesisLangPrefFile
        $dir = Split-Path -Parent $file
        if ($dir) { [void][IO.Directory]::CreateDirectory($dir) }
        Set-Content -LiteralPath $file -Value $Lang -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch {}
}

function Read-GenesisLangPref {
    $file = Get-GenesisLangPrefFile
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return $null }
    try {
        $raw = (Get-Content -LiteralPath $file -Encoding UTF8 -ErrorAction Stop | Select-Object -First 1)
        return (Resolve-GenesisLangCode -Raw ([string]$raw))
    } catch {
        return $null
    }
}

function Get-GenesisOsLang {
    # Respect POSIX locale vars first when explicitly set (common on non-Windows hosts or cross-platform terminals).
    $posixLoc = if ($env:LC_ALL) { $env:LC_ALL } elseif ($env:LC_MESSAGES) { $env:LC_MESSAGES } elseif ($env:LANG) { $env:LANG } else { '' }
    if ($posixLoc) {
        if ($posixLoc -ceq 'C' -or $posixLoc -ceq 'POSIX') { return 'en' }
        if ($posixLoc.Contains('.')) {
            $enc = $posixLoc.Substring($posixLoc.IndexOf('.') + 1)
            $atIdx = $enc.IndexOf('@')
            if ($atIdx -ge 0) { $enc = $enc.Substring(0, $atIdx) }
            $encLower = $enc.ToLowerInvariant()
            if ($encLower -notin @('utf-8', 'utf8')) { return 'en' }
        }
        $normPosix = Resolve-GenesisLangCode -Raw $posixLoc
        if ($normPosix) { return $normPosix }
    }

    try {
        $uiName = [System.Globalization.CultureInfo]::CurrentUICulture.Name
        $normUi = Resolve-GenesisLangCode -Raw $uiName
        if ($normUi) { return $normUi }
    } catch {}

    return 'en'
}

function Resolve-GenesisLocalesDir {
    param([string]$ScriptRoot)
    if ($env:GENESIS_LOCALES_DIR -and (Test-Path -LiteralPath $env:GENESIS_LOCALES_DIR -PathType Container)) {
        return $env:GENESIS_LOCALES_DIR
    }
    if ($ScriptRoot) {
        $parent = Split-Path -Parent $ScriptRoot
        if ($parent) {
            $shared = Join-Path $parent 'locales'
            if (Test-Path -LiteralPath $shared -PathType Container) { return $shared }
        }
        $local = Join-Path $ScriptRoot 'locales'
        if (Test-Path -LiteralPath $local -PathType Container) { return $local }
    }
    return ''
}

function Import-GenesisLangFile {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    foreach ($rawLine in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
        $line = [string]$rawLine
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) { continue }
        $eqIdx = $line.IndexOf('=')
        if ($eqIdx -le 0) { continue }
        $k = $line.Substring(0, $eqIdx).Trim()
        $v = $line.Substring($eqIdx + 1)
        $script:GenesisI18nMap[$k] = $v
    }
}

function Set-GenesisLanguage {
    param([Parameter(Mandatory)][string]$Lang)
    $script:GenesisLang = $Lang
    $script:GenesisI18nMap = @{}
    if (-not $script:GenesisLocalesDir) { return }

    # Fallback overlay chain: en -> zh-CN -> zh-TW
    Import-GenesisLangFile -Path (Join-Path $script:GenesisLocalesDir 'en.lang')
    if ($Lang -eq 'zh-CN') {
        Import-GenesisLangFile -Path (Join-Path $script:GenesisLocalesDir 'zh-CN.lang')
    } elseif ($Lang -eq 'zh-TW') {
        Import-GenesisLangFile -Path (Join-Path $script:GenesisLocalesDir 'zh-CN.lang')
        Import-GenesisLangFile -Path (Join-Path $script:GenesisLocalesDir 'zh-TW.lang')
    }
}

function Initialize-GenesisI18n {
    param(
        [string]$ScriptRoot = '',
        [string]$Lang = ''
    )

    # Ensure UTF-8 console output on Windows PowerShell 5.1 / legacy hosts so CJK & Unicode badges render cleanly.
    try {
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    } catch {}

    $script:GenesisLocalesDir = Resolve-GenesisLocalesDir -ScriptRoot $ScriptRoot

    $resolved = $null
    if (-not [string]::IsNullOrWhiteSpace($Lang)) {
        $resolved = Resolve-GenesisLangCode -Raw $Lang
        if (-not $resolved) {
            throw "GENESIS: unsupported language '$Lang' (expected: en, zh-CN, zh-TW)"
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($env:GENESIS_LANG)) {
        $resolved = Resolve-GenesisLangCode -Raw $env:GENESIS_LANG
        if (-not $resolved) { $resolved = 'en' }
    } else {
        $resolved = Read-GenesisLangPref
        if (-not $resolved) { $resolved = Get-GenesisOsLang }
    }

    Set-GenesisLanguage -Lang $resolved
}

function Switch-GenesisLanguage {
    $next = switch ($script:GenesisLang) {
        'en'    { 'zh-CN' }
        'zh-CN' { 'zh-TW' }
        default { 'en' }
    }
    Set-GenesisLanguage -Lang $next
    Save-GenesisLangPref -Lang $next
    return $next
}

function Get-GenesisCurrentLang {
    return $script:GenesisLang
}

function Get-GenesisText {
    param(
        [Parameter(Mandatory)][string]$Key,
        [string]$Fallback = '',
        [object[]]$Values = @()
    )
    $msg = if ($script:GenesisI18nMap.ContainsKey($Key)) { [string]$script:GenesisI18nMap[$Key] } else { $Fallback }
    for ($i = 0; $i -lt $Values.Count; $i++) {
        $msg = $msg.Replace("{$i}", [string]$Values[$i])
    }
    return $msg
}

function Get-GenesisItemName {
    param([string]$Id, [string]$Fallback)
    if ($Id) {
        $winKey = "item.windows.$Id.name"
        if ($script:GenesisI18nMap.ContainsKey($winKey)) { return [string]$script:GenesisI18nMap[$winKey] }
        $sharedKey = "item.$Id.name"
        if ($script:GenesisI18nMap.ContainsKey($sharedKey)) { return [string]$script:GenesisI18nMap[$sharedKey] }
    }
    return $Fallback
}

function Get-GenesisItemDesc {
    param([string]$Id, [string]$Fallback)
    if ($Id) {
        $winKey = "item.windows.$Id.desc"
        if ($script:GenesisI18nMap.ContainsKey($winKey)) { return [string]$script:GenesisI18nMap[$winKey] }
        $sharedKey = "item.$Id.desc"
        if ($script:GenesisI18nMap.ContainsKey($sharedKey)) { return [string]$script:GenesisI18nMap[$sharedKey] }
    }
    return $Fallback
}

function Get-GenesisRoleTitle {
    param([string]$Id, [string]$Fallback)
    if ($Id) {
        $winKey = "role.windows.$Id.title"
        if ($script:GenesisI18nMap.ContainsKey($winKey)) { return [string]$script:GenesisI18nMap[$winKey] }
        $sharedKey = "role.$Id.title"
        if ($script:GenesisI18nMap.ContainsKey($sharedKey)) { return [string]$script:GenesisI18nMap[$sharedKey] }
    }
    return $Fallback
}

function Get-GenesisRoleDesc {
    param([string]$Id, [string]$Fallback)
    if ($Id) {
        $winKey = "role.windows.$Id.desc"
        if ($script:GenesisI18nMap.ContainsKey($winKey)) { return [string]$script:GenesisI18nMap[$winKey] }
        $sharedKey = "role.$Id.desc"
        if ($script:GenesisI18nMap.ContainsKey($sharedKey)) { return [string]$script:GenesisI18nMap[$sharedKey] }
    }
    return $Fallback
}

function Get-GenesisConfigDesc {
    param([string]$Key, [string]$Fallback)
    if ($Key) {
        $winKey = "cfg.windows.$Key.desc"
        if ($script:GenesisI18nMap.ContainsKey($winKey)) { return [string]$script:GenesisI18nMap[$winKey] }
        $sharedKey = "cfg.$Key.desc"
        if ($script:GenesisI18nMap.ContainsKey($sharedKey)) { return [string]$script:GenesisI18nMap[$sharedKey] }
    }
    return $Fallback
}

function Get-GenesisGroupLabel {
    param([string]$RawGroup)
    $key = switch ($RawGroup) {
        'shell & runtime'  { 'ui.group.shell_runtime' }
        'shell & terminal' { 'ui.group.shell_terminal' }
        'editor & system'  { 'ui.group.editor_system' }
        'sbc system'       { 'ui.group.sbc_system' }
        default            { "ui.group.$RawGroup" }
    }
    if ($script:GenesisI18nMap.ContainsKey($key)) { return [string]$script:GenesisI18nMap[$key] }
    return $RawGroup
}
