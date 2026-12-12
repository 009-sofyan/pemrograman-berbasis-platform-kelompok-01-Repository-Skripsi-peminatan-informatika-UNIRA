<#
.SYNOPSIS
    Menyiapkan database pengujian web terpisah untuk Stage 1.

.DESCRIPTION
    Skrip ini hanya bekerja pada database pengujian bernama persis
    "repository_skripsi_ftunira_test" dan menolak berjalan saat NODE_ENV=production.
    Langkah yang dijalankan:
    1. Membaca backend/.env.web-test.
    2. Membuat database pengujian bila belum ada.
    3. Menjalankan migration Drizzle pada database pengujian.
    4. Mengisi satu akun mahasiswa Informatika fiktif yang sudah ACTIVE.

    Database utama tidak disentuh.

.EXAMPLE
    .\setup-web-test.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendDir = Join-Path $root 'backend'
$envFile = Join-Path $backendDir '.env.web-test'

function Import-DotEnv {
    param([string]$Path)

    if (-not (Test-Path $Path)) {
        throw "File environment tidak ditemukan: $Path"
    }

    foreach ($line in Get-Content $Path) {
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
}

function Find-MysqlClient {
    $command = Get-Command mysql.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    $laragonMysql = 'C:\laragon\bin\mysql'
    if (Test-Path $laragonMysql) {
        $candidate = Get-ChildItem $laragonMysql -Directory -ErrorAction SilentlyContinue |
            ForEach-Object { Join-Path $_.FullName 'bin\mysql.exe' } |
            Where-Object { Test-Path $_ } |
            Select-Object -First 1

        if ($candidate) { return $candidate }
    }

    throw "mysql.exe tidak ditemukan. Pastikan MySQL/Laragon aktif dan mysql.exe ada di PATH."
}

Import-DotEnv -Path $envFile

$expectedDatabase = 'repository_skripsi_ftunira_test'
$database = if ($env:DB_NAME) { $env:DB_NAME.Trim() } else { '' }
$nodeEnv = if ($env:NODE_ENV) { $env:NODE_ENV.Trim().ToLowerInvariant() } else { '' }

if ($nodeEnv -eq 'production') {
    throw "Skrip pengujian tidak boleh dijalankan saat NODE_ENV=production."
}

if ($database.ToLowerInvariant() -ne $expectedDatabase) {
    throw "DB_NAME saat ini '$database'. Skrip ini hanya boleh dijalankan untuk database pengujian '$expectedDatabase'."
}

Write-Host "== Database pengujian: $database ==" -ForegroundColor Cyan
Write-Host 'Database utama tidak akan diubah.' -ForegroundColor DarkGray

$dbHost = if ($env:DB_HOST) { $env:DB_HOST } else { 'localhost' }
$dbPort = if ($env:DB_PORT) { $env:DB_PORT } else { '3306' }
$dbUser = if ($env:DB_USER) { $env:DB_USER } else { 'root' }

$mysql = Find-MysqlClient
$mysqlArgs = @(
    '-h', $dbHost,
    '-P', $dbPort,
    '-u', $dbUser
)

if ($env:DB_PASSWORD) {
    $mysqlArgs += "-p$($env:DB_PASSWORD)"
}

$createDatabaseSql = "CREATE DATABASE IF NOT EXISTS ``$database`` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
$mysqlArgs += @('-e', $createDatabaseSql)

Write-Host '== Membuat database pengujian bila belum ada ==' -ForegroundColor Cyan
& $mysql @mysqlArgs
if ($LASTEXITCODE -ne 0) {
    throw 'Gagal membuat database pengujian. Periksa MySQL dan kredensial di backend/.env.web-test.'
}

Push-Location $backendDir
try {
    Write-Host '== Menjalankan migration pada database pengujian ==' -ForegroundColor Cyan
    npm run db:migrate
    if ($LASTEXITCODE -ne 0) {
        throw 'Migration database pengujian gagal.'
    }

    Write-Host '== Mengisi akun mahasiswa fiktif ==' -ForegroundColor Cyan
    npm run db:seed:web-test
    if ($LASTEXITCODE -ne 0) {
        throw 'Seed akun uji web gagal.'
    }

    Write-Host '== Mengisi akun lokal Tendik dan Kaprodi ==' -ForegroundColor Cyan
    npm run db:seed:web-test:roles
    if ($LASTEXITCODE -ne 0) {
        throw 'Seed akun role pengujian gagal.'
    }
} finally {
    Pop-Location
}

Write-Host ''
Write-Host 'Database pengujian siap.' -ForegroundColor Green
Write-Host "Jalankan backend : .\run-web-test-backend.ps1" -ForegroundColor Yellow
Write-Host "Jalankan frontend: .\run-web-test-frontend.ps1" -ForegroundColor Yellow
