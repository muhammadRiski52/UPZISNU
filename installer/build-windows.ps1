$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$outputDir = Join-Path $PSScriptRoot 'output'
$windowsOutputDir = Join-Path $outputDir 'windows'
$releaseDir = Join-Path $projectRoot 'build\windows\x64\runner\Release'

Push-Location $projectRoot
try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter build Windows gagal dengan exit code $LASTEXITCODE."
    }

    if (-not (Test-Path (Join-Path $releaseDir 'ezakatnu.exe'))) {
        throw "Executable hasil build tidak ditemukan di $releaseDir."
    }

    New-Item -ItemType Directory -Path $windowsOutputDir -Force | Out-Null
    Get-ChildItem -Path $windowsOutputDir -Force | Remove-Item -Recurse -Force
    Get-ChildItem -Path $releaseDir -Force | Copy-Item -Destination $windowsOutputDir -Recurse -Force

    Write-Host "Aplikasi Windows release tersalin ke: $windowsOutputDir"
}
finally {
    Pop-Location
}
