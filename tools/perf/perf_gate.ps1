# Fight performance gate (tech-artist 2026-11-27). Windowed (needs a GPU), gl_compatibility like the web build.
# Boss wave of every zone, desktop (1920x987, scale 0.75, MSAA 2x, drawn style on) and phone (932x430, scale 0.5,
# no MSAA, drawn style on) profiles, against data/perf/budgets.json. Each row runs 3 times; the median decides.
# Exit 1 when any row fails.
#   powershell -ExecutionPolicy Bypass -File tools\perf\perf_gate.ps1
$ErrorActionPreference = "Continue"
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$godot = (Get-Command godot -ErrorAction SilentlyContinue).Source
if (-not $godot) { $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot_v*_console.exe" | Select-Object -First 1).FullName }
$failed = 0
$runs = 3
foreach ($journey in @("goblin_waves", "mummy_waves", "orc_waves")) {
    foreach ($p in @(@("--size=1920x987", "--scale=0.75", "--aa=2", "--style=on"), @("--device=phone", "--size=932x430", "--scale=0.5", "--aa=0", "--style=on", "--cap=0"))) {
        # Median of $runs runs (vfx-artist 2026-11-28: the boss-wave frame moves +-15% draw calls run to run): the row
        # passes when the median run passes (a majority of runs pass every budget); the median dc_mean is printed.
        $pass = 0; $dcs = @()
        for ($i = 0; $i -lt $runs; $i++) {
            $out = & $godot --path $root --rendering-driver opengl3 "res://client/perf/fight_bench.tscn" -- "--journey=$journey" "--frames=600" "--gate" @p 2>&1 | Select-String "^GATE"
            Write-Host $out
            if ("$out" -match "GATE PASS") { $pass++ }
            if ("$out" -match "dc_mean=(\d+)") { $dcs += [int]$Matches[1] }
        }
        $median = if ($dcs.Count) { ($dcs | Sort-Object)[[int][math]::Floor($dcs.Count / 2)] } else { -1 }
        $ok = $pass -gt [math]::Floor($runs / 2)
        Write-Host ("ROW {0} {1} {2} median dc_mean={3} ({4}/{5} runs pass)" -f $(if ($ok) { "PASS" } else { "FAIL" }), $journey, $p[0], $median, $pass, $runs)
        if (-not $ok) { $failed++ }
    }
}
if ($failed -gt 0) { Write-Host "perf gate: $failed row(s) failed"; exit 1 }
Write-Host "perf gate: all rows pass"
