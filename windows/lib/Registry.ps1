# Domain Ports & Plugin Registries for Windows Setup (Clean Architecture).
# Decouples Domain and Use Cases from concrete package managers, version detectors, config files, and UI presenters.

$script:GenesisPresenter = $null
$script:GenesisProviders = [Collections.Generic.List[pscustomobject]]::new()
$script:GenesisDetectors = [Collections.Generic.List[pscustomobject]]::new()
$script:GenesisConfigTargets = [Collections.Generic.List[pscustomobject]]::new()

function Reset-GenesisRegistries {
    $script:GenesisPresenter = $null
    $script:GenesisProviders.Clear()
    $script:GenesisDetectors.Clear()
    $script:GenesisConfigTargets.Clear()
}

function Set-GenesisPresenter {
    param([Parameter(Mandatory)][scriptblock]$Handler)
    $script:GenesisPresenter = $Handler
}

function Publish-GenesisEvent {
    param(
        [Parameter(Mandatory)][string]$EventName,
        [hashtable]$Payload = @{}
    )
    if ($null -ne $script:GenesisPresenter) {
        & $script:GenesisPresenter $EventName $Payload
    }
}

function Register-GenesisProvider {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ItemProperty,
        [Parameter(Mandatory)][int]$Priority,
        [Parameter(Mandatory)][scriptblock]$TestAvailable,
        [Parameter(Mandatory)][string]$UnavailableReason,
        [Parameter(Mandatory)][scriptblock]$ValidateSpec,
        [Parameter(Mandatory)][scriptblock]$FormatMenuTag,
        [Parameter(Mandatory)][scriptblock]$FormatCliDetail,
        [scriptblock]$SyncIndex = $null,
        [Parameter(Mandatory)][scriptblock]$InstallItem,
        [scriptblock]$PostGroupRefresh = $null,
        [scriptblock]$Bootstrap = $null,
        [scriptblock]$GetMissingPrereqId = $null
    )

    $existing = $script:GenesisProviders | Where-Object { $_.Name -eq $Name }
    foreach ($e in @($existing)) { [void]$script:GenesisProviders.Remove($e) }

    $script:GenesisProviders.Add([pscustomobject]@{
        Name               = $Name
        ItemProperty       = $ItemProperty
        Priority           = $Priority
        TestAvailable      = $TestAvailable
        UnavailableReason  = $UnavailableReason
        ValidateSpec       = $ValidateSpec
        FormatMenuTag      = $FormatMenuTag
        FormatCliDetail    = $FormatCliDetail
        SyncIndex          = $SyncIndex
        InstallItem        = $InstallItem
        PostGroupRefresh   = $PostGroupRefresh
        Bootstrap          = $Bootstrap
        GetMissingPrereqId = $GetMissingPrereqId
    })
}

function Get-GenesisProviders {
    return @($script:GenesisProviders | Sort-Object -Property Priority)
}

function Register-GenesisDetector {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][int]$Order,
        [Parameter(Mandatory)][scriptblock]$DetectVersion
    )

    $existing = $script:GenesisDetectors | Where-Object { $_.Name -eq $Name }
    foreach ($e in @($existing)) { [void]$script:GenesisDetectors.Remove($e) }

    $script:GenesisDetectors.Add([pscustomobject]@{
        Name          = $Name
        Order         = $Order
        DetectVersion = $DetectVersion
    })
}

function Get-GenesisDetectors {
    return @($script:GenesisDetectors | Sort-Object -Property Order)
}

function Register-GenesisConfigTarget {
    param(
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][string]$Group,
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$Description,
        [bool]$InteractiveOnly = $false,
        [Parameter(Mandatory)][scriptblock]$GetState,
        [scriptblock]$ApplyIfMissing = $null
    )

    $existing = $script:GenesisConfigTargets | Where-Object { $_.Key -eq $Key }
    foreach ($e in @($existing)) { [void]$script:GenesisConfigTargets.Remove($e) }

    $script:GenesisConfigTargets.Add([pscustomobject]@{
        Key             = $Key
        Group           = $Group
        Label           = $Label
        Description     = $Description
        InteractiveOnly = $InteractiveOnly
        GetState        = $GetState
        ApplyIfMissing  = $ApplyIfMissing
    })
}

function Get-GenesisConfigTargets {
    return $script:GenesisConfigTargets.ToArray()
}
