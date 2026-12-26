# Installs CivBattle into your Civ 5 user mods folder. -Uninstall removes it. -UserDir is for testing.
param([switch]$Uninstall, [string]$UserDir)
$ErrorActionPreference = 'Stop'
if (-not $UserDir) { $UserDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization 5" }
$name = 'CivBattle (v 1)'
$target = Join-Path $userDir "MODS\$name"

if ($Uninstall) {
    if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force; "Removed $target" }
    else { 'CivBattle is not installed.' }
    return
}
if (-not (Test-Path -LiteralPath $userDir)) {
    throw 'Civ 5 has not been run yet. Start it once, reach the main menu, quit, then run this again.'
}
$source = Join-Path $PSScriptRoot "dist\$name"
if (-not (Test-Path -LiteralPath $source)) { throw 'The mod files are missing. Extract the whole ZIP first, then run Install.bat again.' }
if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
Copy-Item -LiteralPath $source -Destination $target -Recurse
"Installed to $target"
