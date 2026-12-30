[CmdletBinding()]
param(
    [string]$Godot = 'godot',
    [string]$OutputName = 'RabidoraLab',
    [string]$BundleName = 'PuzzleLab'
)
$ErrorActionPreference = 'Stop'
foreach ($name in @($OutputName, $BundleName)) {
    if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') { throw "Invalid output name: $name" }
}
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$build = Join-Path $root 'build'
$bundle = Join-Path $build $BundleName
$zip = Join-Path $build "$OutputName-Windows.zip"
if ((Test-Path -LiteralPath $bundle) -or (Test-Path -LiteralPath $zip)) {
    throw "Output already exists. Choose different names: $bundle, $zip"
}
$godotPath = (Get-Command $Godot -ErrorAction Stop).Source
New-Item -ItemType Directory -Force -Path $build | Out-Null
$work = Join-Path $build ('.puzzle-lab-' + [guid]::NewGuid().ToString('N'))
$project = Join-Path $work 'project'
$staging = Join-Path $work 'package'
New-Item -ItemType Directory -Force -Path $project, $staging | Out-Null
try {
    $files = @(
        'art/atlas.svg', 'scripts/puzzles/emergency.gd',
        'scripts/link/cloud_partner.gd', 'scripts/link/decisions.gd',
        'scripts/link/free_talk.gd', 'scripts/link/model_catalog.gd',
        'scripts/link/unassisted.gd', 'scripts/basic_rules.gd',
        'scripts/partner_input.gd', 'tools/puzzle_lab/main.tscn',
        'tools/puzzle_lab/main.gd', 'tools/puzzle_lab/board.gd',
        'tools/puzzle_lab/client.gd', 'scripts/puzzles/crew/crew.png','scripts/puzzles/crew/crew_board.gd',
        'scripts/puzzles/crew/team_one.png', 'scripts/puzzles/crew/team_two.png', 'scripts/puzzles/crew/crew.gdshader',
        'tools/puzzle_lab/task_panel.gd', 'scripts/puzzles/text_tasks.gd',
        'scripts/puzzles/optical.gd', 'scripts/puzzles/spatial.gd', 'tests/notices.gd'
    )
    foreach ($file in $files) {
        $source = Join-Path $root $file
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing source: $source" }
        $target = Join-Path $project $file
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
        Copy-Item -LiteralPath $source -Destination $target
    }
    $projectConfig = @'
config_version=5
[application]
config/name="ラビドラ 謎解き検証室"
config/icon="res://art/atlas.svg"
config/features=PackedStringArray("4.7", "GL Compatibility")
config/use_custom_user_dir=true
config/custom_user_dir_name="Rabidora Puzzle Lab"
run/main_scene="res://tools/puzzle_lab/main.tscn"
[display]
window/size/viewport_width=1440
window/size/viewport_height=940
window/size/window_width_override=1296
window/size/window_height_override=846
window/stretch/mode="canvas_items"
window/stretch/aspect="keep"
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
[debug]
file_logging/enable_file_logging=false
'@
    $preset = @'
[preset.0]
name="Windows Desktop"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="tests/*,build/*"
script_export_mode=2
[preset.0.options]
custom_template/debug=""
custom_template/release=""
debug/export_console_wrapper=0
binary_format/embed_pck=true
binary_format/architecture="x86_64"
application/modify_resources=false
codesign/enable=false
'@
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [IO.File]::WriteAllText((Join-Path $project 'project.godot'), $projectConfig, $utf8)
    [IO.File]::WriteAllText((Join-Path $project 'export_presets.cfg'), $preset, $utf8)
    & $godotPath --headless --path $project --editor --import
    if ($LASTEXITCODE -ne 0) { throw "Godot import failed ($LASTEXITCODE)" }
    & $godotPath --headless --path $project --check-only --script 'res://tools/puzzle_lab/main.gd'
    if ($LASTEXITCODE -ne 0) { throw "Lab script check failed ($LASTEXITCODE)" }
    $exe = Join-Path $staging "$OutputName.exe"
    & $godotPath --headless --path $project --export-release 'Windows Desktop' $exe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Godot export failed ($LASTEXITCODE)" }
    New-Item -ItemType Directory -Force -Path (Join-Path $project 'build/Windows') | Out-Null
    & $godotPath --headless --path $project --script 'res://tests/notices.gd' -- Windows
    if ($LASTEXITCODE -ne 0) { throw "License generation failed ($LASTEXITCODE)" }
    Copy-Item -LiteralPath (Join-Path $project 'build/Windows/THIRD-PARTY.txt') -Destination $staging
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'README.md') -Destination $staging
    $stagedZip = Join-Path $work 'package.zip'
    Compress-Archive -Path (Join-Path $staging '*') -DestinationPath $stagedZip
    $resolvedWork = (Resolve-Path -LiteralPath $work).Path
    $resolvedBuild = (Resolve-Path -LiteralPath $build).Path
    if ((Split-Path -Parent $resolvedWork) -ne $resolvedBuild) { throw 'Unexpected work directory' }
    foreach ($source in @($staging, $stagedZip)) {
        if ((Split-Path -Parent (Resolve-Path -LiteralPath $source).Path) -ne $resolvedWork) { throw 'Unexpected package location' }
    }
    foreach ($destination in @($bundle, $zip)) {
        if ((Split-Path -Parent ([IO.Path]::GetFullPath($destination))) -ne $resolvedBuild) { throw 'Unexpected output directory' }
    }
    if ((Test-Path -LiteralPath $bundle) -or (Test-Path -LiteralPath $zip)) { throw 'Output appeared during build; refusing to overwrite.' }
    Move-Item -LiteralPath $staging -Destination $bundle
    Move-Item -LiteralPath $stagedZip -Destination $zip
    Write-Host "Created $bundle and $zip"
}
finally {
    if (Test-Path -LiteralPath $work) {
        $resolved = (Resolve-Path -LiteralPath $work).Path
        if ((Split-Path -Parent $resolved) -eq (Resolve-Path -LiteralPath $build).Path -and
            (Split-Path -Leaf $resolved) -match '^\.puzzle-lab-[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
