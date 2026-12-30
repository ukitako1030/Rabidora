param(
    [string] $Godot = 'C:\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe',
    [switch] $IncludeIntegrations,
    [switch] $WithAtlas,
    [switch] $WithMcp,
    [switch] $Preview,
    [ValidatePattern('^Windows(?:-[a-zA-Z0-9][a-zA-Z0-9._-]*[a-zA-Z0-9])?$')]
    [string] $BundleName = 'Windows'
)

$ErrorActionPreference = 'Stop'
$Godot = (Get-Command $Godot -CommandType Application).Source
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$build = Join-Path $root 'build'
$bundle = Join-Path $build $BundleName
$archive = Join-Path $build "Rabidora-$BundleName.zip"
$workName = 'Windows-Package-' + [Guid]::NewGuid().ToString('N')
$work = Join-Path $build $workName
$pending = "$work.zip"
$exe = Join-Path $work 'Rabidora.exe'
$includeExtras = $IncludeIntegrations -or $WithAtlas

function Test-Playthrough([string] $Track, [int] $Journey, [int] $Rooms) {
    $tag = "shipqa-$BundleName-$Track"
    $stdout = Join-Path $build "$tag.log"
    $stderr = Join-Path $build "$tag-errors.log"
    $flags = @('--headless', '--fixed-fps', '60', '--', '--self-test')
    if ($Journey) { $flags += "--journey=$Journey" }
    $run = Start-Process -FilePath $exe -WorkingDirectory $work -WindowStyle Hidden -PassThru -ArgumentList $flags -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    try {
        # Windows PowerShell must hold the process handle to read ExitCode after waiting.
        $null = $run.Handle
        if (!$run.WaitForExit(180000)) {
            $run.Kill()
            throw "Packaged game self-test timed out ($Track). See $stdout and $stderr"
        }
        $ending = Select-String -LiteralPath $stdout -Pattern "^Ending reached\. Rooms verified = $Rooms$"
        if ($run.ExitCode -ne 0 -or (Select-String -LiteralPath $stderr -Pattern 'ERROR:' -Quiet) -or !$ending) {
            Get-Content -LiteralPath $stdout, $stderr -Tail 10
            throw "Packaged game self-test failed ($Track), status $($run.ExitCode)"
        }
        Write-Output "Verified ${Track}: $($ending.Line)"
    } finally {
        $run.Dispose()
    }
}

function Write-VerifiedArchive([string[]] $Files) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::Open($pending, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in $Files) {
            $file = Join-Path $work $name
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file, $name, [IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $zip.Dispose() }

    $zip = [IO.Compression.ZipFile]::OpenRead($pending)
    try {
        if ($zip.Entries.Count -ne $Files.Count) { throw 'Unexpected ZIP entry count' }
        foreach ($name in $Files) {
            $entry = $zip.GetEntry($name)
            if (!$entry) { throw "Missing ZIP entry: $name" }
            $stream = $entry.Open()
            try {
                $archivedHash = (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash
                $sourceHash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $work $name)).Hash
                if ($archivedHash -ne $sourceHash) { throw "ZIP entry differs from source: $name" }
            } finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
}

if ((Test-Path -LiteralPath $bundle) -or (Test-Path -LiteralPath $archive)) {
    throw "The output already exists. Choose an unused -BundleName. Target: $bundle"
}

Push-Location -LiteralPath $root
try {
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    & .\tools\voice\build.ps1 -BundleName $workName
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath (Join-Path $work 'tools/voice/RabidoraVoice.exe') -PathType Leaf)) {
        throw 'Speech helper build failed'
    }
    & .\tools\windows\build-keys.ps1 -OutputDirectory (Join-Path $work 'tools')

    & $Godot --headless --path . --import
    if ($LASTEXITCODE) { throw 'Godot import failed' }
    & $Godot --headless --path . --export-release 'Windows Desktop' $exe
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Windows export failed' }
    & $Godot --headless --path $work --main-pack $exe --script (Join-Path $PSScriptRoot 'check-pack.gd')
    if ($LASTEXITCODE) { throw 'Embedded game resource check failed' }
    & $Godot --headless --path . --script tests/notices.gd '--' $workName
    if ($LASTEXITCODE) { throw 'License notice generation failed' }

    $files = @('Rabidora.exe', 'THIRD-PARTY.txt', 'tools/voice/RabidoraVoice.exe', 'tools/RabidoraKeys.exe')
    $copies = [ordered]@{
        '遊び方.txt' = 'tools/windows/遊び方.txt'
        'LICENSE.txt' = 'LICENSE'
        '素材の利用条件.txt' = 'ASSETS_LICENSE.md'
    }
    if ($WithMcp -or $includeExtras) {
        foreach ($item in @('docs/mcp.md', 'tools/mcp/server.mjs', 'tools/mcp/stdio.mjs', 'tools/atlas/session/game.mjs')) {
            $copies[$item] = $item
        }
    }
    if ($includeExtras) {
        $copies['ATLASと起動.cmd'] = 'tools/atlas/ATLASと起動.cmd'
        $copies['連携版について.txt'] = 'tools/atlas/連携版について.txt'
        foreach ($item in @('docs/journey.md', 'docs/atlas-session.md', 'docs/integration.md', 'docs/replay.md',
            'docs/live2d.md', 'docs/voice.md', 'docs/foundry.md', 'docs/playtest-checklist.md', 'tools/voice/irodori-pandora.mjs',
            'tools/atlas/console.py', 'tools/atlas/launch.mjs', 'tools/atlas/session/addon.mjs', 'tools/atlas/session/game.mjs',
            'tools/atlas/session/conductor.mjs', 'tools/atlas/session/panel.js', 'tools/live2d/bridge.py')) {
            $copies[$item] = $item
        }
        & node tools/windows/playtest.mjs (Join-Path $work 'テストチェックリスト.html')
        if ($LASTEXITCODE) { throw 'Checklist generation failed' }
        $files += 'テストチェックリスト.html'
    }
    foreach ($name in $copies.Keys) {
        $target = Join-Path $work $name
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
        Copy-Item -LiteralPath $copies[$name] -Destination $target
        $files += $name
    }

    if ($Preview) {
        Write-Output 'Preview build. Full playthroughs skipped.'
    } else {
        Test-Playthrough 'practice' 0 26
        Test-Playthrough 'story' 1 33
        Test-Playthrough 'extra' 13 5
    }

    if ($WithAtlas) {
        & node (Join-Path $work 'tools/atlas/launch.mjs') --check
        if ($LASTEXITCODE) { throw 'ATLAS compatibility check failed' }
        $previous = $env:RABIDORA_TEST_EXE
        try {
            $env:RABIDORA_TEST_EXE = $exe
            & node tests/atlas_session.mjs
            if ($LASTEXITCODE) { throw 'ATLAS integration test failed' }
        } finally { $env:RABIDORA_TEST_EXE = $previous }
    }

    Write-VerifiedArchive $files
    [IO.Directory]::Move($work, $bundle)
    [IO.File]::Move($pending, $archive)
    Write-Output "Verified $($files.Count) ZIP entries."
    Get-FileHash -Algorithm SHA256 -LiteralPath $archive
} finally {
    if (Test-Path -LiteralPath $pending -PathType Leaf) { Remove-Item -LiteralPath $pending -Force }
    if (Test-Path -LiteralPath $work -PathType Container) {
        $resolvedBuild = (Resolve-Path -LiteralPath $build).Path
        $resolvedWork = (Resolve-Path -LiteralPath $work).Path
        if ($resolvedWork -eq (Join-Path $resolvedBuild $workName)) {
            Remove-Item -LiteralPath $resolvedWork -Recurse -Force
        }
    }
    Pop-Location
}
