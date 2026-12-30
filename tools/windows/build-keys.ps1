param(
    [string] $OutputDirectory = (Join-Path $PSScriptRoot '..\..\build\tools')
)
$ErrorActionPreference = 'Stop'
$out = $OutputDirectory
New-Item -ItemType Directory -Force -Path $out | Out-Null
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$exe = Join-Path $out 'RabidoraKeys.exe'
& $csc /nologo /target:exe /optimize+ "/out:$exe" (Join-Path $PSScriptRoot 'RabidoraKeys.cs')
if ($LASTEXITCODE) { throw 'Credential helper build failed' }
