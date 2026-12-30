param(
    [ValidatePattern('^Windows(?:-[a-zA-Z0-9][a-zA-Z0-9._-]*[a-zA-Z0-9])?$')]
    [string] $BundleName = 'Windows'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$out = Join-Path $root "build\$BundleName\tools\voice"
New-Item -ItemType Directory -Force $out | Out-Null
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$ref = Join-Path ${env:ProgramFiles(x86)} 'Reference Assemblies\Microsoft\Framework\.NETFramework\v4.7.2\System.Speech.dll'
$source = Join-Path $PSScriptRoot 'RabidoraVoice.cs'
$exe = Join-Path $out 'RabidoraVoice.exe'
& $csc /nologo /target:exe /optimize+ "/reference:$ref" "/out:$exe" $source
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
