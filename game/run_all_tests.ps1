param(
    [switch]$HeadlessOnly
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$tests = @(
    @{ Name = "Combat & Weapons (16 tests)"; Script = "res://test_combat.gd"; Headless = $true },
    @{ Name = "Combat HUD & Cockpit (8 tests)"; Script = "res://test_combat_hud.gd"; Headless = $true },
    @{ Name = "Component Damage V2 + 6-Airframe RTB"; Script = "res://test_component_damage_v2.gd"; Headless = $true },
    @{ Name = "AA Defenses & Destructible AAA/SAM Gauntlet"; Script = "res://test_aa_defenses_gauntlet.gd"; Headless = $true }
)

if (-not $HeadlessOnly) {
    $tests += @(
        @{ Name = "Realism Gunnery (GPU)"; Script = "res://test_realism_gunnery.gd"; Headless = $false },
        @{ Name = "4-Map Grounding Audit (GPU)"; Script = "res://test_grounding_audit.gd"; Headless = $false },
        @{ Name = "Live Arcade + Realism AI Playtest (GPU)"; Script = "res://test_polish_playtest.gd"; Headless = $false }
    )
}

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  URBAN AIR SUPERIORITY - AUTOMATED REGRESSION TEST SUITE" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

$failed = 0
$totalSw = [System.Diagnostics.Stopwatch]::StartNew()

foreach ($t in $tests) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $argsList = @()
    if ($t.Headless) { $argsList += "--headless" }
    $argsList += @("--path", "game", "-s", $t.Script)
    Write-Host "`n[RUN] $($t.Name) ($($t.Script))..." -ForegroundColor Yellow
    & .\godot.cmd @argsList
    $code = $LASTEXITCODE
    $sw.Stop()
    if ($code -eq 0) {
        Write-Host "[PASS] $($t.Name) ($([math]::Round($sw.Elapsed.TotalSeconds, 1))s)" -ForegroundColor Green
    } else {
        Write-Host "[FAIL] $($t.Name) exited with code $code ($([math]::Round($sw.Elapsed.TotalSeconds, 1))s)" -ForegroundColor Red
        $failed++
    }
}

$totalSw.Stop()
Write-Host "`n======================================================================" -ForegroundColor Cyan
if ($failed -eq 0) {
    Write-Host "  ALL $($tests.Count) SUITES PASSED in $([math]::Round($totalSw.Elapsed.TotalSeconds, 1))s" -ForegroundColor Green
    exit 0
} else {
    Write-Host "  $failed / $($tests.Count) SUITES FAILED in $([math]::Round($totalSw.Elapsed.TotalSeconds, 1))s" -ForegroundColor Red
    exit 1
}
