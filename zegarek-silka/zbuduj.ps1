# Build apki silowej (Windows, PowerShell).
#   .\zbuduj.ps1                 # build -> bin\silka.prg
#   .\zbuduj.ps1 -Symulator      # build + uruchom w symulatorze
#   .\zbuduj.ps1 -Zegarek E:     # build + kopia na zegarek przez USB (E:\GARMIN\APPS)
# Klucz dewelopera NIE jest w repo: domyslnie Documents\Garmin\klucz\developer_key.der,
# inna sciezka: -Klucz <plik> albo zmienna srodowiskowa GARMIN_KLUCZ.
param(
    [string]$Klucz = $(if ($env:GARMIN_KLUCZ) { $env:GARMIN_KLUCZ } else { "$env:USERPROFILE\Documents\Garmin\klucz\developer_key.der" }),
    [string]$Urzadzenie = 'fenix7pro',
    [switch]$Symulator,
    [switch]$Testy,
    [string]$Zegarek
)
$ErrorActionPreference = 'Stop'
$proj = $PSScriptRoot
$sdk  = (Get-Content "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg" -Raw).Trim()
$out  = Join-Path $proj 'bin\silka.prg'
if (-not (Test-Path $Klucz)) { throw "Brak klucza: $Klucz" }

# Adres Trenera i token zegarka: tylko lokalnie poza repo (silka.json obok klucza: {"url": "...", "token": "..."}).
# Wstrzykiwane do builda przez bin\konfig\Konfig.mc (bin\ jest w .gitignore). Brak pliku = apka pokaze "No config".
$konfigJson = Join-Path (Split-Path $Klucz) 'silka.json'
$url = ''; $token = ''
if (Test-Path $konfigJson) {
    $k = Get-Content $konfigJson -Raw | ConvertFrom-Json
    $url = ([string]$k.url).TrimEnd('/'); $token = [string]$k.token
    if ($url + $token -match '["\\]') { throw 'Niedozwolone znaki w silka.json' }
} else { Write-Warning "Brak $konfigJson - build bez adresu Trenera" }
$kdir = Join-Path $proj 'bin\konfig'
New-Item -ItemType Directory -Force $kdir | Out-Null
@"
// WYGENEROWANE przez zbuduj.ps1 - nie commitowac (bin/ w .gitignore)
module Konfig {
    const URL = "$url";
    const TOKEN = "$token";
}
"@ | Set-Content -Encoding ascii (Join-Path $kdir 'Konfig.mc')
$kjungle = Join-Path $proj 'bin\konfig.jungle'
"base.sourcePath = $("$proj\source" -replace '\\','/');$($kdir -replace '\\','/')" | Set-Content -Encoding ascii $kjungle

# PowerShell 5.1 przy 'Stop' zatrzymuje sie na kazdej linii stderr (ostrzezenia kompilatora), wiec tu 'Continue'
$ErrorActionPreference = 'Continue'
if ($Testy) { $out = Join-Path $proj 'bin\testy.prg' }
$jungle = "$proj\monkey.jungle;$kjungle"
if ($Testy) {
    & "$sdk\bin\monkeyc.bat" -d $Urzadzenie -f $jungle -o $out -y $Klucz -w -t 2>&1 | ForEach-Object { "$_" }
} else {
    & "$sdk\bin\monkeyc.bat" -d $Urzadzenie -f $jungle -o $out -y $Klucz -w 2>&1 | ForEach-Object { "$_" }
}
$kod = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($kod -ne 0) { throw 'Build nieudany.' }

# testy jednostkowe (source\Testy.mc) w symulatorze
if ($Testy) {
    if (-not (Get-Process simulator -ErrorAction SilentlyContinue)) {
        Start-Process "$sdk\bin\simulator.exe"
        Start-Sleep 6
    }
    $ErrorActionPreference = 'Continue'
    & "$sdk\bin\monkeydo.bat" $out $Urzadzenie /t 2>&1 | ForEach-Object { "$_" }
    return
}

if ($Symulator) {
    if (-not (Get-Process simulator -ErrorAction SilentlyContinue)) {
        Start-Process "$sdk\bin\simulator.exe"
        Start-Sleep 6
    }
    & "$sdk\bin\monkeydo.bat" $out $Urzadzenie
}

if ($Zegarek) {
    $apps = Join-Path $Zegarek 'GARMIN\APPS'
    if (-not (Test-Path $apps)) { throw "Nie widze $apps - zegarek podlaczony przez USB?" }
    Copy-Item $out $apps -Force
    Write-Host "Skopiowano do $apps. Odlacz zegarek: apka bedzie w menu aktywnosci/apek."
}
