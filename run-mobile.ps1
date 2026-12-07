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
$apiOrigin = 'http://127.0.0.1:3000'
try {
    $health = Invoke-RestMethod -Uri "$apiOrigin/health" -TimeoutSec 5
    if ($health.status -ne 'ok') { throw 'Respons /health bukan status ok.' }
    Write-Host "Backend dan database OK ($apiOrigin/health)." -ForegroundColor Green
} catch {
    $message = "Pemeriksaan $apiOrigin/health gagal: $($_.Exception.Message) Pastikan MySQL aktif dan 'npm run dev' berjalan di folder backend."
    if ($Target -eq 'android' -and -not $NoRun) { throw $message }
    Write-Warning $message
}

$flutterArgs = switch ($Target) {
    'web' { @('run', '-d', 'chrome', '--web-port', $Port) }
    'android' {
        $serial = '<serial-USB>'
        if (-not $NoRun) {
            # Pilih adb dari SDK proyek, termasuk saat platform-tools tidak ada di PATH.
            $properties = Join-Path $mobileDir 'android\local.properties'
            $sdk = $null
            if (Test-Path $properties) {
                $sdk = (ConvertFrom-StringData (Get-Content -Raw $properties)).'sdk.dir'
            }
            $adb = foreach ($dir in @($sdk, $env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk")) {
                if ($dir -and (Test-Path "$dir\platform-tools\adb.exe")) {
                    "$dir\platform-tools\adb.exe"
                    break
                }
            }
            if (-not $adb) { $adb = (Get-Command adb.exe -ErrorAction SilentlyContinue).Source }
            if (-not $adb) { throw 'adb.exe tidak ditemukan. Pasang Android SDK Platform-Tools.' }

            # -d memilih transport USB fisik, bukan emulator atau Wireless Debugging.
            $serial = & $adb -d get-serialno
            if ($LASTEXITCODE -ne 0 -or -not $serial -or $serial -eq 'unknown') {
                & $adb devices -l | Out-Host
                throw 'Sambungkan satu HP lewat kabel USB data, buka kuncinya, lalu izinkan USB debugging.'
            }
            $state = & $adb -s $serial get-state
            if ($LASTEXITCODE -ne 0 -or $state -ne 'device') {
                throw "Status USB bukan 'device'. Periksa dialog otorisasi dan sambungkan kembali HP."
            }
            & $adb -s $serial reverse tcp:3000 tcp:3000 | Out-Host
            if ($LASTEXITCODE -ne 0) {
                throw 'Gagal meneruskan port API melalui USB. Periksa adb devices -l lalu jalankan ulang.'
            }
            $reverse = & $adb -s $serial reverse --list
            if ($LASTEXITCODE -ne 0 -or -not ($reverse -match '(?:^|\s)tcp:3000\s+tcp:3000\s*$')) {
                throw 'Pemetaan USB tcp:3000 ke tcp:3000 tidak ditemukan setelah adb reverse.'
            }
        }
        @('run', '-d', $serial, "--dart-define=API_BASE_URL=$apiOrigin")
    }
    'windows' { @('run', '-d', 'windows') }
}

$perintah = "flutter $($flutterArgs -join ' ')"
Write-Host "== Menjalankan: $perintah ==" -ForegroundColor Cyan
Write-Host "Folder kerja: $mobileDir" -ForegroundColor DarkGray

if ($Target -eq 'android') {
    Write-Host 'Android USB: adb reverse tcp:3000 tcp:3000 pada HP yang dipilih.' -ForegroundColor DarkGray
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
