<#
.SYNOPSIS
    Menjalankan backend memakai database pengujian web.

.DESCRIPTION
    Membaca backend/.env.web-test lalu menjalankan `npm run dev`.
    Script hanya menerima DB_NAME "repository_skripsi_ftunira_test" dan menolak
    berjalan saat NODE_ENV=production.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendDir = Join-Path $root 'backend'
$envFile = Join-Path $backendDir '.env.web-test'

if (-not (Test-Path $envFile)) {
    throw "File $envFile tidak ditemukan. Jalankan .\setup-web-test.ps1 terlebih dahulu."
}

foreach ($line in Get-Content $envFile) {
    $trimmed = $line.Trim()
    if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }

    $separator = $trimmed.IndexOf('=')
    if ($separator -lt 1) { continue }

    $key = $trimmed.Substring(0, $separator).Trim()
    $value = $trimmed.Substring($separator + 1).Trim()

    if ($value.Length -ge 2) {
        $first = $value[0]
        $last = $value[$value.Length - 1]
        if (($first -eq '"' -and $last -eq '"') -or ($first -eq "'" -and $last -eq "'")) {
            $value = $value.Substring(1, $value.Length - 2)
        }
    }

    [Environment]::SetEnvironmentVariable($key, $value, 'Process')
}

$expectedDatabase = 'repository_skripsi_ftunira_test'
$database = if ($env:DB_NAME) { $env:DB_NAME.Trim() } else { '' }
$nodeEnv = if ($env:NODE_ENV) { $env:NODE_ENV.Trim().ToLowerInvariant() } else { '' }

if ($nodeEnv -eq 'production') {
    throw "Backend pengujian tidak boleh dijalankan saat NODE_ENV=production."
}

if ($database.ToLowerInvariant() -ne $expectedDatabase) {
    throw "DB_NAME '$database' bukan database pengujian '$expectedDatabase'. Backend tidak dijalankan."
}

$simatMode = if ($env:SIMAT_MODE) { $env:SIMAT_MODE.Trim().ToLowerInvariant() } else { 'http' }
$simatEnabled = if ($env:SIMAT_ENABLED) { $env:SIMAT_ENABLED.Trim().ToLowerInvariant() } else { 'false' }

if ($simatMode -eq 'http' -and $simatEnabled -eq 'true' -and -not $env:SIMAT_BASE_URL) {
    throw "SIMAT_MODE=http membutuhkan SIMAT_BASE_URL di backend/.env.web-test (mis. https://simat.example.test)."
}

$simatLabel = if ($simatMode -eq 'http') {
    'mode http (API SIMAT asli, profil dapat ditolak 403)'
} else {
    'mode mock (data simulasi, tanpa koneksi jaringan)'
}

Write-Host "== Backend pengujian ==" -ForegroundColor Cyan
Write-Host "Database : $database" -ForegroundColor DarkGray
Write-Host "SIMAT    : $simatLabel" -ForegroundColor DarkGray
Write-Host "URL      : http://localhost:$($env:PORT)" -ForegroundColor Green

Push-Location $backendDir
try {
    npm run dev
} finally {
    Pop-Location
}
