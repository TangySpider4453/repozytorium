# Build apki "Nawiguj do" (Windows, PowerShell).
#   .\zbuduj.ps1                          # build na fenix7pro -> bin\nawiguj.prg
#   .\zbuduj.ps1 -Urzadzenie edge1040     # build na inne urzadzenie (lista w manifest.xml)
#   .\zbuduj.ps1 -Symulator               # build + symulator
#   .\zbuduj.ps1 -Testy                   # testy parsera w symulatorze
#   .\zbuduj.ps1 -Paczka                  # bin\nawiguj.iq na wszystkie urzadzenia (beta w Connect IQ Store)
# Klucz dewelopera NIE jest w repo: domyslnie Documents\Garmin\klucz\developer_key.der (albo -Klucz / GARMIN_KLUCZ).
param(
    [string]$Klucz = $(if ($env:GARMIN_KLUCZ) { $env:GARMIN_KLUCZ } else { "$env:USERPROFILE\Documents\Garmin\klucz\developer_key.der" }),
    [string]$Urzadzenie = 'fenix7pro',
    [switch]$Symulator,
    [switch]$Testy,
    [switch]$Paczka
)
$ErrorActionPreference = 'Stop'
$proj = $PSScriptRoot
$sdk  = (Get-Content "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg" -Raw).Trim()
if (-not (Test-Path $Klucz)) { throw "Brak klucza: $Klucz" }
New-Item -ItemType Directory -Force (Join-Path $proj 'bin') | Out-Null
$jungle = "$proj\monkey.jungle"
$ErrorActionPreference = 'Continue'
if ($Paczka) {
    & "$sdk\bin\monkeyc.bat" -e -r -f $jungle -o "$proj\bin\nawiguj.iq" -y $Klucz -w 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw 'Build nieudany.' }
    return
}
$out = Join-Path $proj $(if ($Testy) { 'bin\testy.prg' } else { 'bin\nawiguj.prg' })
$extra = @(); if ($Testy) { $extra = @('-t') }
& "$sdk\bin\monkeyc.bat" -d $Urzadzenie -f $jungle -o $out -y $Klucz -w @extra 2>&1 | ForEach-Object { "$_" }
$kod = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($kod -ne 0) { throw 'Build nieudany.' }
if ($Testy -or $Symulator) {
    if (-not (Get-Process simulator -ErrorAction SilentlyContinue)) {
        Start-Process "$sdk\bin\simulator.exe"
        Start-Sleep 6
    }
    $ErrorActionPreference = 'Continue'
    if ($Testy) { & "$sdk\bin\monkeydo.bat" $out $Urzadzenie /t 2>&1 | ForEach-Object { "$_" } }
    else { & "$sdk\bin\monkeydo.bat" $out $Urzadzenie }
}
