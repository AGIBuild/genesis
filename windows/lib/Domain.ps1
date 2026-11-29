# Domain layer: pure catalog entities, No-Hardcoded-Version Specification, and provider-agnostic channel resolution.

function Assert-GenesisCatalogEntryValid {
    param(
        [Parameter(Mandatory)]$Entry,
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][hashtable]$SeenIds
    )

    $id = [string]$Entry.id
    $name = [string]$Entry.name
    $profileName = ([string]$Entry.profile).ToLowerInvariant()
    $dotnetSdk = if ($Entry.PSObject.Properties['dotnetSdk']) { [string]$Entry.dotnetSdk } else { '' }
    $installerUrl = if ($Entry.PSObject.Properties['installerUrl']) { [string]$Entry.installerUrl } else { '' }
    $officialUrl = if ($Entry.PSObject.Properties['officialUrl']) { [string]$Entry.officialUrl } else { '' }

    if ($id -notmatch '^[a-z0-9][a-z0-9._-]*$') {
        throw "Invalid software id '$id' in $SourcePath"
    }
    if ($SeenIds.ContainsKey($id)) {
        throw "Duplicate software id '$id' in $SourcePath"
    }
    $SeenIds[$id] = $true

    if ([string]::IsNullOrWhiteSpace($name)) {
        throw "Missing display name for '$id' in $SourcePath"
    }
    if ($profileName -notmatch '^[a-z0-9][a-z0-9_-]*$') {
        throw "Invalid profile '$profileName' for '$id' in $SourcePath"
    }
    if ($dotnetSdk -and $dotnetSdk -ne 'any') {
        throw "dotnetSdk for '$id' must be 'any' (hardcoded SDK major versions are not allowed) in $SourcePath"
    }
    if ($installerUrl -and $installerUrl -notmatch '^https://\S+$') {
        throw "installerUrl must be HTTPS for '$id' in $SourcePath"
    }
    if ($installerUrl -and $installerUrl -match '[0-9]+\.[0-9]+\.[0-9]+') {
        throw "Hardcoded version in installerUrl '$installerUrl' for '$id' is not allowed; use an evergreen URL or officialUrl in $SourcePath"
    }
    if ($officialUrl -and $officialUrl -notmatch '^https://\S+$') {
        throw "officialUrl must be HTTPS for '$id' in $SourcePath"
    }
    if ($installerUrl -and -not $officialUrl) {
        throw "Entry '$id' defines installerUrl without a fallback officialUrl in $SourcePath"
    }
}

function Read-GenesisCatalog {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Catalog file not found: $Path"
    }
    $raw = [string](Get-Content -LiteralPath $Path -Raw -Encoding UTF8)
    if ($raw -notmatch '^\s*\[') {
        throw "Expected a JSON array of software entries in $Path"
    }

    $parsed = @(ConvertFrom-Json -InputObject $raw)
    $seenIds = @{}
    $providers = @(Get-GenesisProviders)
    $items = [Collections.Generic.List[pscustomobject]]::new()

    foreach ($entry in $parsed) {
        Assert-GenesisCatalogEntryValid -Entry $entry -SourcePath $Path -SeenIds $seenIds

        $id = [string]$entry.id
        $name = [string]$entry.name
        $profileName = ([string]$entry.profile).ToLowerInvariant()
        $winget = if ($entry.PSObject.Properties['winget']) { [string]$entry.winget } else { '' }
        $dotnetTool = if ($entry.PSObject.Properties['dotnetTool']) { [string]$entry.dotnetTool } else { '' }
        $dotnetSdk = if ($entry.PSObject.Properties['dotnetSdk']) { [string]$entry.dotnetSdk } else { '' }
        $detectName = if ($entry.PSObject.Properties['detectName']) { [string]$entry.detectName } else { '' }
        $detectCmd = if ($entry.PSObject.Properties['detectCmd']) { [string]$entry.detectCmd } else { '' }
        $detectFont = if ($entry.PSObject.Properties['detectFont']) { [string]$entry.detectFont } else { '' }
        $installerUrl = if ($entry.PSObject.Properties['installerUrl']) { [string]$entry.installerUrl } else { '' }
        $officialUrl = if ($entry.PSObject.Properties['officialUrl']) { [string]$entry.officialUrl } else { '' }
        $desc = if ($entry.PSObject.Properties['desc']) { [string]$entry.desc } else { '' }

        $autoProvider = $null
        $autoSpec = ''

        if ($providers.Count -gt 0) {
            foreach ($prov in $providers) {
                $propName = $prov.ItemProperty
                $val = if ($entry.PSObject.Properties[$propName]) { [string]$entry.$propName } else { '' }
                if ($val) {
                    & $prov.ValidateSpec $val $id $Path
                    if (-not $autoProvider) {
                        $autoProvider = $prov.Name
                        $autoSpec = $val
                    }
                }
            }
        } else {
            # Fallback validation when Domain.ps1 is loaded standalone in isolated unit tests without adapters.
            if ($winget) {
                if ($winget -notmatch '^[A-Za-z0-9][A-Za-z0-9._+-]*(\.\*)?$') {
                    throw "Invalid WinGet package ID '$winget' for '$id' in $Path"
                }
                if ($winget -match '(\.[0-9]+)+$' -or $winget -match '\.20[0-9]{2}\.') {
                    throw "Hardcoded version in WinGet package ID '$winget' for '$id' is not allowed; use an unversioned ID or '.*' wildcard in $Path"
                }
                $autoProvider = 'winget'
                $autoSpec = $winget
            } elseif ($dotnetTool) {
                if ($dotnetTool -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
                    throw "Invalid dotnetTool ID '$dotnetTool' for '$id' in $Path"
                }
                $autoProvider = 'dotnet-tool'
                $autoSpec = $dotnetTool
            } elseif ($entry.PSObject.Properties['scriptUrl'] -and [string]$entry.scriptUrl) {
                $scriptUrl = [string]$entry.scriptUrl
                if ($scriptUrl -notmatch '^https://\S+$') {
                    throw "scriptUrl must be HTTPS for '$id' in $Path"
                }
                $autoProvider = 'ps-script'
                $autoSpec = $scriptUrl
            }
        }

        $hasAuto = [bool]$autoProvider
        $hasOfficial = [bool]($installerUrl -or $officialUrl)
        if (-not $hasAuto -and -not $hasOfficial) {
            throw "Entry '$id' must define an automatic provider or official download URL in $Path"
        }

        $props = [ordered]@{
            Id           = $id
            Name         = $name
            Profile      = $profileName
            AutoProvider = $autoProvider
            AutoSpec     = $autoSpec
            WinGet       = $winget
            DotNetTool   = $dotnetTool
            DotNetSdk    = $dotnetSdk
            DetectName   = $detectName
            DetectCmd    = $detectCmd
            DetectFont   = $detectFont
            InstallerUrl = $installerUrl
            OfficialUrl  = $officialUrl
            Desc         = $desc
            HasAuto      = $hasAuto
            HasOfficial  = $hasOfficial
        }
        foreach ($extraProp in $entry.PSObject.Properties) {
            if ($extraProp.Name -notin @('id', 'name', 'profile', 'winget', 'dotnetTool', 'dotnetSdk', 'detectName', 'detectCmd', 'detectFont', 'installerUrl', 'officialUrl', 'desc') -and -not $props.Contains($extraProp.Name)) {
                $props[$extraProp.Name] = $extraProp.Value
            }
        }
        $items.Add([pscustomobject]$props)
    }

    return $items.ToArray()
}

function Get-GenesisCatalogProfiles {
    param([Parameter(Mandatory)][object[]]$Catalog)
    $profiles = [Collections.Generic.List[string]]::new()
    foreach ($item in $Catalog) {
        if (-not $profiles.Contains($item.Profile)) {
            $profiles.Add($item.Profile)
        }
    }
    return $profiles.ToArray()
}

function Select-GenesisCatalogItems {
    param(
        [Parameter(Mandatory)][object[]]$Catalog,
        [string[]]$Profiles = @('base'),
        [string[]]$OnlyIds = @()
    )

    if ($OnlyIds.Count -gt 0) {
        $byId = @{}
        foreach ($item in $Catalog) { $byId[$item.Id] = $item }
        $result = [Collections.Generic.List[object]]::new()
        $added = @{}
        foreach ($rawId in $OnlyIds) {
            foreach ($id in ($rawId -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })) {
                if (-not $byId.ContainsKey($id)) {
                    throw "Unknown software id '$id'."
                }
                if (-not $added.ContainsKey($id)) {
                    $added[$id] = $true
                    $result.Add($byId[$id])
                }
            }
        }
        return $result.ToArray()
    }

    $availableProfiles = Get-GenesisCatalogProfiles -Catalog $Catalog
    $normalized = [Collections.Generic.List[string]]::new()
    foreach ($p in $Profiles) {
        foreach ($part in ($p -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })) {
            if ($availableProfiles -notcontains $part) {
                throw "Unknown profile '$part' (available: $($availableProfiles -join ', '))."
            }
            if (-not $normalized.Contains($part)) {
                $normalized.Add($part)
            }
        }
    }

    return @($Catalog | Where-Object { $normalized.Contains($_.Profile) })
}

function Resolve-GenesisInstallChannel {
    param(
        [Parameter(Mandatory)][pscustomobject]$Item,
        [ValidateSet('Winget', 'Official')][string]$AppSource = 'Winget'
    )

    if ($AppSource -eq 'Official' -and $Item.HasOfficial) {
        if ($Item.InstallerUrl) { return 'installer' }
        return 'website'
    }
    if ($Item.AutoProvider) { return $Item.AutoProvider }
    if ($Item.InstallerUrl) { return 'installer' }
    return 'website'
}
