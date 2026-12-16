$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$outputDir = Join-Path $PSScriptRoot 'output'
$flutterApkDir = Join-Path $projectRoot 'build\app\outputs\flutter-apk'

Push-Location $projectRoot
try {
    flutter build apk --release --split-per-abi
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter build gagal dengan exit code $LASTEXITCODE."
    }

    # Ambil hanya APK hasil split-per-ABI release; abaikan app-release.apk
    # (universal, lebih besar) dan app-debug.apk yang mungkin tertinggal dari build lama.
    $apkFiles = Get-ChildItem -Path $flutterApkDir -Filter 'app-*-release.apk' -File |
        Where-Object { $_.Name -match '^app-(armeabi-v7a|arm64-v8a|x86_64)-release\.apk$' }
    if (-not $apkFiles) {
        throw "Build selesai tetapi APK split release tidak ditemukan di $flutterApkDir."
    }

    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    # Hindari menimpa file Windows bernama sama; APK disimpan berdampingan.
    foreach ($apk in $apkFiles) {
        Copy-Item -Path $apk.FullName -Destination (Join-Path $outputDir $apk.Name) -Force
    }

    Write-Host "APK release tersalin ke: $outputDir"
    $apkFiles | ForEach-Object { Write-Host " - $($_.Name)" }
}
finally {
    Pop-Location
}
