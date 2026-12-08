# Run only when Godot execution is permitted. Produces backdrops, imports them, then captures ten WINDOWED views.
param([string]$Godot = 'C:\Users\wanwi\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe')
$ErrorActionPreference = 'Stop'
& $Godot --path . --script res://tools/shots/boss_cards_backdrops.gd
if ($LASTEXITCODE -ne 0) { throw 'Backdrop rendering failed' }
& $Godot --headless --path . --import
if ($LASTEXITCODE -ne 0) { throw 'Import failed' }
New-Item -ItemType Directory -Force -Path build/boss_cards | Out-Null
foreach ($resolution in @('1280x720', '844x390')) {
    foreach ($kind in @('all', 'tilt', 'handbook', 'socket', 'drop')) {
        & $Godot --path . --script res://tools/shots/boss_cards_shots.gd -- $kind "res://build/boss_cards/${kind}_${resolution}.png" $resolution
        if ($LASTEXITCODE -ne 0) { throw "Screenshot failed: $kind $resolution" }
    }
}
