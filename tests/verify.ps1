param(
    [string] $Godot = 'C:\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe',
    [switch] $Capture,
    [string] $LogDirectory,
    [switch] $WithAtlas
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Push-Location -LiteralPath $root
try {
    $dir = if ($Capture) { Join-Path $root 'build\qa-capture' } else { Join-Path $root 'build\qa' }
    if ($LogDirectory) { $dir = $LogDirectory }
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $failures = @()
    & .\tools\windows\build-keys.ps1
    $keyTestId = [Guid]::NewGuid().ToString('N').Substring(0,16)
    $suitesForKeys = @('api_keys_write','api_keys_read')
    $suites = @('flow','campaign_inputs','stage_run','manual','forms','sound','rooms','recovery','extra_rooms','extra_recovery',
        'shard_routes','shard_orders','shard_early','shard_late','shard_corridors','free_talk','replay_storage','replay_rooms','replay_campaign','control_pilot','control_link','link_integration',
        'relay_rooms','signal_campaign','duo_reactions','relay_edges','foundry_rooms','foundry_campaign','intents','partner_turns','partner_settings','voice_dialogue')
    $suites += @('partner_budget','unassisted','journey_data','journey_wind','journey_radio','journey_cooling','journey_keys','journey_wings','journey_recovery','journey_resonance','journey_intents','journey_campaign')
    $suites += @('journey_passages','power_pairs','journey_power','journey_hold','emergency','story_puzzles','puzzle_ai','visual_api','visual_campaign','coach','consult')
    $showcases = @('sound_showcase','owl_showcase','relay_showcase')
    $visual = @('archive','expansion_ui','conversation') + $showcases
    if ($Capture) { $suites += $visual }
    $suites += $suitesForKeys
    foreach ($name in $suites) {
        $flags = @('--path','.')
        $userFlags = @('--verify')
        $script = $name
        if ($name -in $suitesForKeys) {
            $script = 'api_keys'
            $userFlags += @($name.Substring(9),$keyTestId)
        }
        if ($name -eq 'shard_corridors') {
            $script = 'shard_orders'
            $userFlags += @('--routes','--corridors')
        }
        if ($name -in @('journey_keys','journey_wings','journey_intents')) {
            $script = if ($name -eq 'journey_intents') { 'intents' } else { 'campaign_inputs' }
            $userFlags += '--journey'
            if ($name -eq 'journey_wings') { $userFlags += '--wings' }
        }
        if ($name -eq 'foundry_rooms') { $userFlags += '--scenario' }
        if ($Capture -and ($name -eq 'api_keys_read' -or $name -in $visual -or $name -in @('emergency','story_puzzles','flow','sound','signal_campaign','duo_reactions','foundry_campaign','partner_settings','voice_dialogue','shard_orders','journey_passages','journey_power','journey_hold'))) {
            $flags += @('--position','4000,2000','--disable-vsync','--audio-driver','Dummy')
            $userFlags += '--capture'
        } else {
            $flags += '--headless'
        }
        if ($name -notin @('link_integration','control_link')) {
            $rate = if ($name -in $showcases) { '30' } else { '60' }
            $flags += @('--fixed-fps',$rate)
        }
        if ($name -eq 'flow' -and !$Capture) { $userFlags += '--full' }
        $log = Join-Path $dir "$name.log"
        $ErrorActionPreference = 'Continue'
        & $Godot @flags --script "tests/$script.gd" '--' @userFlags *> $log
        $status = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($status -ne 0 -or (Select-String -Path $log -Pattern 'SCRIPT ERROR|(?:^| : )ERROR:|^FAIL ' -Quiet)) {
            $failures += $name
            Write-Output "[FAIL] $name"
            Get-Content -LiteralPath $log -Tail 10
        } else {
            Write-Output "[PASS] $name"
        }
    }
    & node tests/unassisted.mjs $Godot
    if ($LASTEXITCODE) { $failures += 'unassisted_protocol' }
    & node tests/journey_protocol.mjs
    if ($LASTEXITCODE) { $failures += 'journey_protocol' }
    & node tests/puzzle_ai_atlas.mjs $Godot
    if ($LASTEXITCODE) { $failures += 'puzzle_ai_atlas' }
    & node tests/mcp_stdio.mjs
    if ($LASTEXITCODE) { $failures += 'mcp_stdio' }
    $mcpFlags = @()
    if ($Capture) { $mcpFlags += '--capture' }
    & node tests/mcp_game.mjs $Godot @mcpFlags
    if ($LASTEXITCODE) { $failures += 'mcp_game' }
    # unittest's default progress stream is stderr, which Windows PowerShell treats as a failure when redirected.
    & python -B -c "import unittest,sys; suite=unittest.defaultTestLoader.discover('tools/live2d'); sys.exit(not unittest.TextTestRunner(stream=sys.stdout).run(suite).wasSuccessful())"
    if ($LASTEXITCODE -ne 0) { $failures += 'live2d' }
    if ($WithAtlas) {
        & node tests/atlas_session.mjs
        if ($LASTEXITCODE -ne 0) { $failures += 'atlas_session' }
    }
    if ($failures.Count) { throw "Failing suites: $($failures -join ', ')" }
    Write-Output "Passed $($suites.Count) Godot suites."
} finally {
    Pop-Location
}
