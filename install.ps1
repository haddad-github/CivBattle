# Installs CivBattle into your Civ 5 user mods folder. -Uninstall removes it. -UserDir is for testing.
param([switch]$Uninstall, [string]$UserDir)
$ErrorActionPreference = 'Stop'
function Stop-Install($text) { Write-Host "`n$text" -ForegroundColor Yellow; exit 1 }
if (-not $UserDir) { $UserDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization 5" }
$name = 'CivBattle (v 1)'
$target = Join-Path $UserDir "MODS\$name"
$source = Join-Path $PSScriptRoot "dist\$name"

if (-not $Uninstall) {
    if (-not (Test-Path -LiteralPath $UserDir)) {
        Stop-Install 'Civ 5 has not been started on this PC yet. Start it once, wait for the main menu, quit, then run Install.bat again.'
    }
    if (-not (Test-Path -LiteralPath $source)) { Stop-Install 'The mod files are missing. Download CivBattle again.' }
}
try {
    $installed = Test-Path -LiteralPath $target
    if ($installed) { Remove-Item -LiteralPath $target -Recurse -Force }
    if ($Uninstall) {
        if ($installed) { 'CivBattle was removed.' } else { 'CivBattle is not installed.' }
        return
    }
    New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Recurse
} catch { Stop-Install "It did not work. Close Civ 5 and try again.`nDetails: $_" }

Write-Host "`nCivBattle is installed!" -ForegroundColor Green
@"

To play:
  1. Start Civ 5 (restart it if it is open).
  2. Click Mods and tick CivBattle.
  3. Click Next > Single Player > Custom Game > CivBattle.

Installed in: $target
"@
