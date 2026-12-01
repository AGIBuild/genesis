# Use-case layer: pure application orchestration (zero ANSI / zero direct console I/O / zero UI dependencies).
# Depends only on Domain & Port Registries; all output is emitted as structured events via Publish-GenesisEvent.

function New-GenesisSummary {
    return [pscustomobject]@{
        Installed = [Collections.Generic.List[string]]::new()
        Already   = [Collections.Generic.List[string]]::new()
        Manual    = [Collections.Generic.List[string]]::new()
        Failed    = [Collections.Generic.List[string]]::new()
        Profile   = 'skipped'
    }
}

function Get-GenesisInventorySnapshot {
    param(
        [Parameter(Mandatory)][object[]]$Items,
        $WinGetSource = $null,
        $DotNetSource = $null
    )

    $wingetIds = @($Items | Where-Object { $_.WinGet } | ForEach-Object { $_.WinGet })
    $wingetMap = @{}
    if ($WinGetSource -and $wingetIds.Count -gt 0) {
        $wingetMap = Get-WinGetInstalledVersions -WinGetSource $WinGetSource -PackageIds $wingetIds
    }
    $dotnetInv = Get-DotNetInventory -DotNetSource $DotNetSource
    $registryApps = @(Get-WindowsRegistryAppMap)
    $agentSkills = Get-AgentSkillInventory

    $ctx = [pscustomobject]@{
        WinGetMap    = $wingetMap
        DotNet       = $dotnetInv
        RegistryApps = $registryApps
        AgentSkills  = $agentSkills
    }

    $detectors = @(Get-GenesisDetectors)
    $statusById = @{}
    foreach ($item in $Items) {
        $ver = $null
        foreach ($det in $detectors) {
            $ver = & $det.DetectVersion $item $ctx
            if ($ver) { break }
        }
        $statusById[$item.Id] = $ver
    }
    return $statusById
}

function Expand-GenesisPrerequisites {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items,
        [AllowEmptyCollection()][object[]]$Catalog = @()
    )

    $expanded = [Collections.Generic.List[object]]::new()
    $added = [Collections.Generic.List[object]]::new()
    $seenIds = @{}
    foreach ($it in $Items) {
        $expanded.Add($it)
        $seenIds[$it.Id] = $true
    }
    if ($Catalog.Count -eq 0) {
        return [pscustomobject]@{ Items = $expanded.ToArray(); Added = @() }
    }

    $catalogById = @{}
    foreach ($c in $Catalog) { $catalogById[$c.Id] = $c }
    $providersByName = @{}
    foreach ($p in @(Get-GenesisProviders)) { $providersByName[$p.Name] = $p }

    $changed = $true
    while ($changed) {
        $changed = $false
        foreach ($it in @($expanded.ToArray())) {
            if (-not $it.AutoProvider -or -not $providersByName.ContainsKey($it.AutoProvider)) { continue }
            $prov = $providersByName[$it.AutoProvider]
            if (-not $prov.GetMissingPrereqId) { continue }
            $prereqIds = @(& $prov.GetMissingPrereqId $it | Where-Object { $_ })
            foreach ($prereqId in $prereqIds) {
                if (-not $catalogById.ContainsKey($prereqId) -or $seenIds.ContainsKey($prereqId)) { continue }
                $reqItem = $catalogById[$prereqId]
                $expanded.Add($reqItem)
                $added.Add($reqItem)
                $seenIds[$prereqId] = $true
                $changed = $true
            }
        }
    }

    return [pscustomobject]@{ Items = $expanded.ToArray(); Added = $added.ToArray() }
}

function Ensure-GenesisProviderBootstraps {
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items)

    $providers = @(Get-GenesisProviders)
    foreach ($prov in $providers) {
        $group = @($Items | Where-Object { $_.AutoProvider -eq $prov.Name })
        if ($group.Count -eq 0 -or -not $prov.Bootstrap) { continue }
        if (& $prov.TestAvailable) { continue }
        Publish-GenesisEvent -EventName 'BootstrapProviderStart' -Payload @{ Name = $prov.Name }
        if (& $prov.Bootstrap) {
            Publish-GenesisEvent -EventName 'BootstrapProviderDone' -Payload @{ Name = $prov.Name }
        } else {
            Publish-GenesisEvent -EventName 'BootstrapProviderFailed' -Payload @{ Name = $prov.Name }
        }
    }
}

function Invoke-GenesisAutoInstall {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items,
        [Parameter(Mandatory)]$Summary,
        [AllowEmptyCollection()][object[]]$Catalog = @()
    )

    if ($Items.Count -eq 0) { return }

    if ($Catalog.Count -gt 0) {
        $expanded = Expand-GenesisPrerequisites -Items $Items -Catalog $Catalog
        foreach ($req in $expanded.Added) {
            Publish-GenesisEvent -EventName 'PrereqAutoAdded' -Payload @{ Name = $req.Name; Detail = "$($req.AutoProvider):$($req.AutoSpec)" }
        }
        $Items = $expanded.Items
    }

    Ensure-GenesisProviderBootstraps -Items $Items

    $providers = @(Get-GenesisProviders)
    $ordered = [Collections.Generic.List[object]]::new()
    foreach ($prov in $providers) {
        foreach ($it in @($Items | Where-Object { $_.AutoProvider -eq $prov.Name })) {
            $ordered.Add($it)
        }
    }

    $total = $ordered.Count
    $step = 0
    Publish-GenesisEvent -EventName 'BatchPlanInit' -Payload @{ Items = $ordered.ToArray() }

    try {
        foreach ($prov in $providers) {
            $group = @($Items | Where-Object { $_.AutoProvider -eq $prov.Name })
            if ($group.Count -eq 0) { continue }

            if (-not (& $prov.TestAvailable)) {
                foreach ($item in $group) {
                    $step++
                    Publish-GenesisEvent -EventName 'InstallStepFailed' -Payload @{
                        Step = $step; Total = $total; Name = $item.Name; Reason = $prov.UnavailableReason; Elapsed = '0s'
                    }
                    $Summary.Failed.Add("$($item.Name) ($($prov.UnavailableReason))")
                }
                continue
            }

            if ($prov.SyncIndex) {
                & $prov.SyncIndex
            }

            foreach ($item in $group) {
                $step++
                $sw = [Diagnostics.Stopwatch]::StartNew()
                Publish-GenesisEvent -EventName 'InstallStepStart' -Payload @{
                    Step = $step; Total = $total; Name = $item.Name; Detail = "$($prov.Name):$($item.AutoSpec)"
                }
                try {
                    if (& $prov.InstallItem $item) {
                        $sw.Stop()
                        $elapsed = "$([int]$sw.Elapsed.TotalSeconds)s"
                        $wg = Find-WinGetCommand
                        $dn = Find-DotNetCommand
                        $snap = Get-GenesisInventorySnapshot -Items @($item) -WinGetSource $wg -DotNetSource $dn
                        $ver = if ($snap[$item.Id]) { $snap[$item.Id] } else { 'installed' }
                        $Summary.Installed.Add($item.Name)
                        Publish-GenesisEvent -EventName 'InstallStepDone' -Payload @{
                            Step = $step; Total = $total; Name = $item.Name; Version = $ver; Elapsed = $elapsed
                        }
                    } else {
                        $sw.Stop()
                        $elapsed = "$([int]$sw.Elapsed.TotalSeconds)s"
                        Publish-GenesisEvent -EventName 'InstallStepFailed' -Payload @{
                            Step = $step; Total = $total; Name = $item.Name; Reason = "$($prov.Name) install failed"; Elapsed = $elapsed
                        }
                        $Summary.Failed.Add($item.Name)
                    }
                } catch {
                    $sw.Stop()
                    $elapsed = "$([int]$sw.Elapsed.TotalSeconds)s"
                    Publish-GenesisEvent -EventName 'InstallStepFailed' -Payload @{
                        Step = $step; Total = $total; Name = $item.Name; Reason = $_.Exception.Message; Elapsed = $elapsed
                    }
                    $Summary.Failed.Add($item.Name)
                }
            }

            if ($prov.PostGroupRefresh) {
                & $prov.PostGroupRefresh
            }
        }
    } finally {
        Publish-GenesisEvent -EventName 'BatchPlanFinish' -Payload @{}
    }
}

function Invoke-GenesisOfficialInstall {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items,
        [Parameter(Mandatory)]$Summary
    )

    foreach ($item in $Items) {
        try {
            if ($item.InstallerUrl) {
                $file = Start-OfficialWindowsInstaller -Id $item.Id -InstallerUrl $item.InstallerUrl
                Publish-GenesisEvent -EventName 'InstallerOpened' -Payload @{ Name = $item.Name; File = $file }
                $Summary.Manual.Add("$($item.Name) (installer)")
            } else {
                Open-OfficialWebPage -Url $item.OfficialUrl
                Publish-GenesisEvent -EventName 'WebsiteOpened' -Payload @{ Name = $item.Name; Url = $item.OfficialUrl }
                $Summary.Manual.Add("$($item.Name) (website)")
            }
        } catch {
            Publish-GenesisEvent -EventName 'Warning' -Payload @{
                Message = "Failed to open official download for $($item.Name); fallback URL: $($item.OfficialUrl)"
            }
            $Summary.Failed.Add("$($item.Name) (official download)")
        }
    }
}

function Invoke-GenesisShellProfile {
    param(
        [Parameter(Mandatory)][ValidateSet('Plan', 'Install', 'Check')][string]$Mode,
        [Parameter(Mandatory)][string]$ScriptRoot,
        [Parameter(Mandatory)]$Summary,
        [string[]]$PersonalizeKeys = @(),
        [bool]$IncludeCoreProfile = $true
    )

    $requested = [Collections.Generic.List[string]]::new()
    $selectAll = $false
    foreach ($rawKey in $PersonalizeKeys) {
        foreach ($part in ($rawKey -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })) {
            if ($part -eq 'all') { $selectAll = $true }
            elseif (-not $requested.Contains($part)) { $requested.Add($part) }
        }
    }

    $allConfigs = @(Get-GenesisConfigTargets)
    foreach ($req in $requested) {
        if (-not ($allConfigs | Where-Object { $_.Key -eq $req })) {
            throw "Unknown personalization key '$req'."
        }
    }

    $targets = @(foreach ($cfg in $allConfigs) {
        if (-not $cfg.InteractiveOnly -and $IncludeCoreProfile) { $cfg; continue }
        if ($selectAll -and $cfg.Key -ne 'git_identity') { $cfg; continue }
        if ($requested.Contains($cfg.Key)) { $cfg; continue }
    })

    $ok = $true
    foreach ($cfg in $targets) {
        $state = [string](& $cfg.GetState)
        if ($state.StartsWith('unavailable:')) {
            if ($cfg.Key -eq 'profile' -and -not $PROFILE.CurrentUserAllHosts) {
                throw 'The current PowerShell host does not provide a user profile path.'
            }
            Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'skipped'; Label = $cfg.Label; Note = $state.Substring(12) }
            continue
        }

        if ($cfg.Key -eq 'profile') { $Summary.Profile = $state }
        if ($state -eq 'template') {
            Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'template'; Label = $cfg.Label; Note = '' }
        } elseif ($state -eq 'preserved') {
            Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'preserved'; Label = $cfg.Label; Note = '' }
        } elseif ($state.StartsWith('configured:')) {
            Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'configured'; Label = $cfg.Label; Note = $state.Substring(11) }
        } elseif ($state -eq 'outdated' -or $state.StartsWith('outdated:')) {
            if ($Mode -eq 'Install' -and $cfg.ApplyIfMissing) {
                $updatedLabel = & $cfg.ApplyIfMissing
                Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'updated'; Label = $updatedLabel; Note = '' }
            } else {
                $note = if ($state.StartsWith('outdated:')) { $state.Substring(9) } else { $cfg.Description }
                Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'outdated'; Label = $cfg.Label; Note = $note }
                if ($Mode -eq 'Check') { $ok = $false }
            }
        } elseif ($state -eq 'missing') {
            if ($Mode -eq 'Install' -and $cfg.ApplyIfMissing) {
                $createdLabel = & $cfg.ApplyIfMissing
                Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'created'; Label = $createdLabel; Note = '' }
                if ($cfg.Key -eq 'profile') { $Summary.Profile = 'created' }
            } else {
                $note = if ($cfg.Key -eq 'profile') { $PROFILE.CurrentUserAllHosts } else { $cfg.Description }
                Publish-GenesisEvent -EventName 'ConfigStatus' -Payload @{ Status = 'missing'; Label = $cfg.Label; Note = $note }
                if ($Mode -eq 'Check') { $ok = $false }
            }
        }
    }
    return $ok
}

function Invoke-GenesisCliRun {
    param(
        [Parameter(Mandatory)][ValidateSet('Plan', 'Install', 'Check')][string]$Action,
        [Parameter(Mandatory)][object[]]$Items,
        [ValidateSet('Winget', 'Official')][string]$AppSource = 'Winget',
        [bool]$ConfigureShell = $false,
        [string[]]$Personalize = @(),
        [Parameter(Mandatory)][string]$ScriptRoot,
        [AllowEmptyCollection()][object[]]$Catalog = @(),
        [bool]$UpgradeSkills = $false
    )

    $summary = New-GenesisSummary
    $providersByName = @{}
    foreach ($p in @(Get-GenesisProviders)) { $providersByName[$p.Name] = $p }
    $effectiveCatalog = if ($Catalog.Count -gt 0) { $Catalog } else { $Items }

    $winget = Find-WinGetCommand
    $dotnet = Find-DotNetCommand

    $statusById = if (($Action -eq 'Plan' -or $Action -eq 'Install') -and -not $winget -and -not $dotnet) {
        $skillInv = Get-AgentSkillInventory
        $onlySkillMap = @{}
        foreach ($it in $Items) {
            if ($it.NpxSkill) {
                $parts = $it.NpxSkill -split '#', 2
                if ($skillInv.ContainsKey($parts[1]) -and $skillInv[$parts[1]].Source -eq $parts[0]) {
                    $onlySkillMap[$it.Id] = $skillInv[$parts[1]].Version
                }
            }
        }
        $onlySkillMap
    } else {
        Get-GenesisInventorySnapshot -Items $Items -WinGetSource $winget -DotNetSource $dotnet
    }

    if ($Action -eq 'Plan' -and -not $winget) {
        Publish-GenesisEvent -EventName 'Info' -Payload @{ Message = 'WinGet not found; WinGet will be installed automatically on Install (live version checks skipped).' }
    }

    $failed = $false
    $autoQueue = [Collections.Generic.List[object]]::new()
    $officialQueue = [Collections.Generic.List[object]]::new()

    Publish-GenesisEvent -EventName 'Section' -Payload @{ Title = "Software ($Action)" }
    foreach ($item in $Items) {
        $ver = $statusById[$item.Id]
        if ($ver) {
            Publish-GenesisEvent -EventName 'SoftwareInstalled' -Payload @{ Id = $item.Id; Name = $item.Name; Version = $ver; Desc = $item.Desc }
            $summary.Already.Add("$($item.Name) ($ver)")
            continue
        }

        $channel = Resolve-GenesisInstallChannel -Item $item -AppSource $AppSource
        switch ($channel) {
            'installer' {
                $detail = "official installer: $($item.InstallerUrl)"
                $officialQueue.Add($item)
            }
            'website' {
                $detail = "official download page: $($item.OfficialUrl)"
                $officialQueue.Add($item)
            }
            default {
                $prov = $providersByName[$channel]
                $detail = & $prov.FormatCliDetail $item.AutoSpec
                $autoQueue.Add($item)
            }
        }
        Publish-GenesisEvent -EventName 'SoftwareMissing' -Payload @{ Id = $item.Id; Name = $item.Name; Detail = $detail; Desc = $item.Desc }
        if ($Action -eq 'Check') { $failed = $true }
    }

    if ($Action -eq 'Install') {
        if ($autoQueue.Count -gt 0) {
            Invoke-GenesisAutoInstall -Items $autoQueue.ToArray() -Summary $summary -Catalog $effectiveCatalog
        }
        if ($officialQueue.Count -gt 0) {
            Invoke-GenesisOfficialInstall -Items $officialQueue.ToArray() -Summary $summary
        }
        if ($summary.Failed.Count -gt 0) { $failed = $true }
    }

    if ($ConfigureShell -or $Personalize.Count -gt 0) {
        if (-not (Invoke-GenesisShellProfile -Mode $Action -ScriptRoot $ScriptRoot -Summary $summary -PersonalizeKeys $Personalize -IncludeCoreProfile:$ConfigureShell)) {
            $failed = $true
        }
    }

    if ($Action -eq 'Install' -and $UpgradeSkills) {
        Publish-GenesisEvent -EventName 'Section' -Payload @{ Title = 'Global AI Agent Skills (Upgrade)' }
        if (-not (Update-AllGlobalAgentSkills)) {
            $failed = $true
        }
    }

    return (-not $failed)
}
