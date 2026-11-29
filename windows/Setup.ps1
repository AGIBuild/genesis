#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Setup', 'Plan', 'Install', 'Check')]
    [string]$Action = 'Plan',
    [Alias('Profile')]
    [string[]]$PackageProfile = @(),
    [string[]]$Only = @(),
    [string[]]$Personalize = @(),
    [ValidateSet('Winget', 'Official')]
    [string]$AppSource = 'Winget',
    [switch]$ConfigureShell
)

$ErrorActionPreference = 'Stop'

# Composition Root: wire layers inward-out (Ports/Registry -> Domain -> Use Cases -> Adapters -> UI/Presenter).
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Registry.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Domain.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'UseCases.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Adapters.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'Personalization.ps1')
. (Join-Path (Join-Path $PSScriptRoot 'lib') 'ConsoleUI.ps1')

Reset-GenesisRegistries
Register-GenesisConsolePresenter
Register-GenesisDefaultWindowsPlugins -ScriptRoot $PSScriptRoot
Register-GenesisPersonalizationPlugins -ScriptRoot $PSScriptRoot

$catalogPath = Join-Path (Join-Path $PSScriptRoot 'catalog') 'software.json'
$catalog = Read-GenesisCatalog -Path $catalogPath

if ($Action -eq 'Setup') {
    if ($PSBoundParameters.ContainsKey('PackageProfile') -or
        $PSBoundParameters.ContainsKey('Only') -or
        $PSBoundParameters.ContainsKey('Personalize') -or
        $PSBoundParameters.ContainsKey('AppSource') -or
        $PSBoundParameters.ContainsKey('ConfigureShell')) {
        throw 'Setup selects options interactively. Do not combine -Action Setup with filter or mode flags.'
    }
    $ok = Invoke-GenesisSetupWizard -Catalog $catalog -ScriptRoot $PSScriptRoot
    if (-not $ok) { exit 1 }
    return
}

$profileNames = @('base') + $PackageProfile
$selectedItems = Select-GenesisCatalogItems -Catalog $catalog -Profiles $profileNames -OnlyIds $Only
$succeeded = Invoke-GenesisCliRun -Action $Action -Items $selectedItems -AppSource $AppSource -ConfigureShell:$ConfigureShell -Personalize $Personalize -ScriptRoot $PSScriptRoot -Catalog $catalog
if (-not $succeeded) { exit 1 }
