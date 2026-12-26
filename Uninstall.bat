@echo off
setlocal
title CivBattle uninstaller
rem Works alone, also from inside the ZIP. The optional argument is a Civ 5 user folder, for testing.
set "USERDIR=%~1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$u=$env:USERDIR; if (-not $u) { $u=[Environment]::GetFolderPath('MyDocuments')+'\My Games\Sid Meier''s Civilization 5' }; $t=$u+'\MODS\CivBattle (v 1)'; if (-not (Test-Path -LiteralPath $t)) { 'CivBattle is not installed.' } else { try { Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction Stop; 'CivBattle was removed.' } catch { 'Could not remove CivBattle. Close Civ 5 and try again.' } }"
echo.
pause
