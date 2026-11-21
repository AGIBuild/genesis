$genesisDotNetTools = Join-Path $HOME '.dotnet\tools'
if ((Test-Path -LiteralPath $genesisDotNetTools -PathType Container) -and
    (($env:PATH -split [IO.Path]::PathSeparator) -notcontains $genesisDotNetTools)) {
    $env:PATH = "$env:PATH$([IO.Path]::PathSeparator)$genesisDotNetTools"
}
Remove-Variable genesisDotNetTools

$genesisPwshDir = Join-Path $HOME '.config\genesis\pwsh.d'
if (Test-Path -LiteralPath $genesisPwshDir -PathType Container) {
    Get-ChildItem -LiteralPath $genesisPwshDir -Filter '*.ps1' | Sort-Object Name | ForEach-Object { . $_.FullName }
}
Remove-Variable genesisPwshDir -ErrorAction SilentlyContinue

$genesisLocalProfile = Join-Path (Split-Path -Parent $PROFILE.CurrentUserAllHosts) 'Profile.local.ps1'
if (Test-Path -LiteralPath $genesisLocalProfile -PathType Leaf) {
    . $genesisLocalProfile
}
Remove-Variable genesisLocalProfile
