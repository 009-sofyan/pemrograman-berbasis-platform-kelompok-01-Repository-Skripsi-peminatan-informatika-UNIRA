<#
.SYNOPSIS
    Menjalankan aplikasi Flutter repository skripsi dari root repo.

.DESCRIPTION
    Skrip ini berpindah ke folder frontend/mobile, memeriksa apakah backend
    sedang berjalan, lalu menjalankan `flutter run` sesuai target yang dipilih.
    Tidak perlu `cd` manual lagi.

.PARAMETER Target
    Target menjalankan aplikasi: web (default), android, atau windows.

.PARAMETER Port
    Port untuk target web. Default 5000 karena CORS backend hanya mengizinkan
    http://localhost:5000 dan http://127.0.0.1:5000.

.PARAMETER NoRun
    Hanya memeriksa konfigurasi dan menampilkan perintah, tanpa menjalankan
    Flutter. Berguna untuk memastikan skrip sudah benar.

.EXAMPLE
    .\run-mobile.ps1

.EXAMPLE
    .\run-mobile.ps1 -Target android

.EXAMPLE
    .\run-mobile.ps1 -NoRun
#>
[CmdletBinding()]
param(
    [ValidateSet('web', 'android', 'windows')]
    [string]$Target = 'web',

    [int]$Port = 5000,

    [switch]$NoRun
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileDir = Join-Path $root 'frontend\mobile'
$pubspec = Join-Path $mobileDir 'pubspec.yaml'

if (-not (Test-Path $pubspec)) {
    throw "pubspec.yaml tidak ditemukan di '$mobileDir'. Pastikan skrip ini berada di root repo."
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "Perintah 'flutter' tidak ditemukan di PATH. Pasang Flutter SDK lalu buka terminal baru."
}

Write-Host '== Memeriksa backend ==' -ForegroundColor Cyan
try {
    $health = Invoke-WebRequest -Uri 'http://localhost:3000/health' -UseBasicParsing -TimeoutSec 5
    Write-Host "Backend OK (HTTP $($health.StatusCode)): $($health.Content)" -ForegroundColor Green
} catch {
    Write-Warning "Backend di http://localhost:3000 belum merespons."
    Write-Warning "Jalankan 'npm run dev' di folder backend pada terminal lain."
    Write-Warning 'Aplikasi tetap dijalankan, tetapi katalog akan menampilkan pesan tidak dapat terhubung ke server.'
}

$flutterArgs = switch ($Target) {
    'web' { @('run', '-d', 'chrome', '--web-port', $Port) }
    'android' { @('run') }
    'windows' { @('run', '-d', 'windows') }
}

$perintah = "flutter $($flutterArgs -join ' ')"
Write-Host "== Menjalankan: $perintah ==" -ForegroundColor Cyan
Write-Host "Folder kerja: $mobileDir" -ForegroundColor DarkGray

if ($Target -eq 'android') {
    Write-Host 'Catatan: emulator harus aktif atau HP terhubung dengan USB debugging.' -ForegroundColor DarkGray
}

if ($Target -eq 'windows') {
    Write-Host 'Catatan: target Windows membutuhkan Visual Studio dengan C++ desktop workload.' -ForegroundColor DarkGray
}

if ($NoRun) {
    Write-Host '(-NoRun) Perintah tidak dieksekusi.' -ForegroundColor Yellow
    return
}

Push-Location $mobileDir
try {
    & flutter @flutterArgs
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
