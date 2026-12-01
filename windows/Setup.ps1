#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Setup', 'Plan', 'Install', 'Check')]
    [string]$Action = 'Plan',
    [Alias('Profile', 'Role')]
    [string[]]$PackageProfile = @(),
    [string[]]$Only = @(),
    [string[]]$Personalize = @(),
    [ValidateSet('Winget', 'Official')]
    [string]$AppSource = 'Winget',
    [string]$Lang = '',
    [switch]$ConfigureShell,
    [switch]$UpgradeSkills
)

$ErrorActionPreference = 'Stop'

# Composition Root: wire layers inward-out (Ports/Registry -> Domain -> Use Cases -> Adapters -> UI/Presenter).
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Registry.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Domain.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'UseCases.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Adapters.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Personalization.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'I18n.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'ConsoleUI.ps1')

Initialize-GenesisI18n -ScriptRoot $PSScriptRoot -Lang $Lang
Reset-GenesisRegistries
Register-GenesisConsolePresenter
Register-GenesisDefaultWindowsPlugins -ScriptRoot $PSScriptRoot
Register-GenesisPersonalizationPlugins -ScriptRoot $PSScriptRoot

$catalogPath = Join-Path (Join-Path $PSScriptRoot 'catalog') 'software.json'
$rolesPath = Join-Path (Join-Path $PSScriptRoot 'catalog') 'roles.json'
$catalog = Read-GenesisCatalog -Path $catalogPath
$roles = Read-GenesisRoles -Path $rolesPath

if ($Action -eq 'Setup') {
    if ($PSBoundParameters.ContainsKey('AppSource')) {
        throw 'Setup displays both automatic and official install stages interactively; omit -AppSource with -Action Setup.'
    }
    $ok = Invoke-GenesisSetupWizard -Catalog $catalog -ScriptRoot $PSScriptRoot -Roles $roles `
        -PreselectProfiles $PackageProfile -PreselectOnly $Only -PreselectPersonalize $Personalize `
        -UpgradeSkills:$UpgradeSkills
    if (-not $ok) { exit 1 }
    return
}

$selectedItems = if ($Only.Count -gt 0 -and $PackageProfile.Count -eq 0) {
    Select-GenesisCatalogItems -Catalog $catalog -OnlyIds $Only -Roles $roles
} else {
    $profileNames = @('base') + $PackageProfile
    Select-GenesisCatalogItems -Catalog $catalog -Profiles $profileNames -OnlyIds $Only -Roles $roles
}
$succeeded = Invoke-GenesisCliRun -Action $Action -Items $selectedItems -AppSource $AppSource `
    -ConfigureShell:$ConfigureShell -Personalize $Personalize -ScriptRoot $PSScriptRoot `
    -Catalog $catalog -UpgradeSkills:$UpgradeSkills
if (-not $succeeded) { exit 1 }
