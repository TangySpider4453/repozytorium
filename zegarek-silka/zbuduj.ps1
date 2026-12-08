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
    [string]$Zegarek
)
$ErrorActionPreference = 'Stop'
$proj = $PSScriptRoot
$sdk  = (Get-Content "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg" -Raw).Trim()
$out  = Join-Path $proj 'bin\silka.prg'
if (-not (Test-Path $Klucz)) { throw "Brak klucza: $Klucz" }

& "$sdk\bin\monkeyc.bat" -d $Urzadzenie -f "$proj\monkey.jungle" -o $out -y $Klucz -w
if ($LASTEXITCODE -ne 0) { throw 'Build nieudany.' }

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
