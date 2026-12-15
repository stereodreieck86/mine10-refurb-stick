<#
.SYNOPSIS
    Prüft (und aktualisiert optional aus einer lokalen Quelle) ventoy.json sowie
    alle 5 Lenovo/Intel-RST-VMD-Treiberordner auf dem Ventoy-USB-Stick.

.EXAMPLE
    .\Stage-LenovoRstDrivers.ps1 -StickRoot G:\
#>
[CmdletBinding()]
param(
    [string]$StickRoot = "G:\",
    [string]$DriverSourceDir = "",
    [string]$RepoRoot = (Split-Path -Path $PSScriptRoot -Parent)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$errors = New-Object System.Collections.Generic.List[string]

# 1. Ventoy JSON pruefen (und optional aus Repo synchronisieren)
$ventoyJsonPath = Join-Path $StickRoot "ventoy\ventoy.json"
if (-not (Test-Path $ventoyJsonPath)) {
    $errors.Add("ventoy.json fehlt auf Stick: $ventoyJsonPath")
} else {
    try {
        $json = Get-Content -Path $ventoyJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $defaultImg = ($json.control | Where-Object { $_.PSObject.Properties.Name -contains "VTOY_DEFAULT_IMAGE" }).VTOY_DEFAULT_IMAGE
        $timeout = ($json.control | Where-Object { $_.PSObject.Properties.Name -contains "VTOY_MENU_TIMEOUT" }).VTOY_MENU_TIMEOUT
        if ($defaultImg -ne "/Mine10_x64.iso") {
            $errors.Add("VTOY_DEFAULT_IMAGE erwartet '/Mine10_x64.iso', ist '$defaultImg'")
        }
        if ($timeout -ne "3") {
            $errors.Add("VTOY_MENU_TIMEOUT erwartet '3', ist '$timeout'")
        }
    } catch {
        $errors.Add("ventoy.json ist kein gueltiges JSON: $_")
    }
}

# 2. Optional entpackte Treiber von lokaler Quelle auf den Stick kopieren
$rstRoot = Join-Path $StickRoot "Treiber_Lenovo_Intel_RST"
if ($DriverSourceDir) {
    if (-not (Test-Path $DriverSourceDir)) {
        throw "DriverSourceDir nicht gefunden: $DriverSourceDir"
    }
    New-Item -ItemType Directory -Path $rstRoot -Force | Out-Null
    Copy-Item -Path (Join-Path $DriverSourceDir "*") -Destination $rstRoot -Recurse -Force
}

# 3. Vollstaendigkeit aller 5 IRST-Generationen pruefen
$expectedFolders = @(
    @{ Name = "IRST_8-9G"; RequiredInfs = @("iaAHCIC.inf", "iaStorAC.inf") },
    @{ Name = "IRST_10-11G"; RequiredInfs = @("iaAHCIC.inf", "iaStorAC.inf") },
    @{ Name = "IRST_12-13G"; RequiredInfs = @("iaAHCIC.inf", "iaStorAC.inf") },
    @{ Name = "IRST_12-15G"; RequiredInfs = @("iaStorVD.inf") },
    @{ Name = "IRST-Ultra-Series-3"; RequiredInfs = @("iaStorVD21.inf") }
)

if (-not (Test-Path $rstRoot)) {
    $errors.Add("Treiberordner fehlt: $rstRoot")
} else {
    foreach ($doc in @("README.md", "license")) {
        if (-not (Test-Path (Join-Path $rstRoot $doc))) {
            $errors.Add("Fehlende Dokumentationsdatei in Treiber_Lenovo_Intel_RST: $doc")
        }
    }
    foreach ($folder in $expectedFolders) {
        $dir = Join-Path $rstRoot $folder.Name
        if (-not (Test-Path $dir)) {
            $errors.Add("Fehlender Treiber-Unterordner: $($folder.Name)")
            continue
        }
        foreach ($inf in $folder.RequiredInfs) {
            if (-not (Test-Path (Join-Path $dir $inf))) {
                $errors.Add("Fehlende INF-Datei in $($folder.Name): $inf")
            }
        }
        $sysCount = @(Get-ChildItem -Path $dir -Filter "*.sys" -File).Count
        $catCount = @(Get-ChildItem -Path $dir -Filter "*.cat" -File).Count
        if ($sysCount -lt 1 -or $catCount -lt 1) {
            $errors.Add("Unvollstaendiger Treiberordner $($folder.Name): sys=$sysCount, cat=$catCount")
        }
    }
}

if ($errors.Count -gt 0) {
    Write-Host "FAIL: Ventoy/RST-Pruefung fehlgeschlagen ($($errors.Count) Problem(e)):" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "PASS: ventoy.json (Timeout 3s) und alle 5 Intel-RST/VMD-Ordner sind vollstaendig vorhanden." -ForegroundColor Green
exit 0
