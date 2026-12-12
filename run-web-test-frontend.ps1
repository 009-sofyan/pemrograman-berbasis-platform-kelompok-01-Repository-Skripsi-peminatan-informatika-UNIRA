<#
.SYNOPSIS
    Menjalankan frontend web (Vite) untuk pengujian Stage 1.

.DESCRIPTION
    Frontend memakai proxy Vite ke backend di http://localhost:3000,
    sehingga tidak perlu mengubah konfigurasi API.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$webDir = Join-Path $root 'frontend\web'

if (-not (Test-Path (Join-Path $webDir 'package.json'))) {
    throw "package.json frontend web tidak ditemukan di $webDir."
}

Write-Host '== Frontend web ==' -ForegroundColor Cyan
Write-Host 'URL : http://localhost:5173' -ForegroundColor Green
Write-Host 'Pastikan backend pengujian sudah berjalan di http://localhost:3000.' -ForegroundColor DarkGray

Push-Location $webDir
try {
    npm run dev
} finally {
    Pop-Location
}
