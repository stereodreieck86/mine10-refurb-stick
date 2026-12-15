<#
.SYNOPSIS
    Wendet Offline-Hardening, Datenschutz-Policies, Defender-Zero-Ping-Einstellungen
    und Performance-Optimierungen auf ein gemountetes Mine10/Windows-10-Image an und
    platziert SetupComplete.cmd im $OEM$-Verzeichnis des ISO-Builds.

.EXAMPLE
    .\Apply-Mine10OfflineHardening.ps1 -MountDir D:\Temp_Mine10\mount -BuildDir D:\Temp_Mine10\build
.EXAMPLE
    .\Apply-Mine10OfflineHardening.ps1 -VerifyOnly
#>
[CmdletBinding()]
param(
    [string]$MountDir = "D:\Temp_Mine10\mount",
    [string]$BuildDir = "",
    [string]$SetupCompleteSource = (Join-Path (Split-Path -Path $PSScriptRoot -Parent) "iso\sources\`$OEM`$\`$`$\Setup\Scripts\SetupComplete.cmd"),
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Set-OfflineDword {
    param(
        [string]$RegPath,
        [string]$Name,
        [int]$Value
    )
    if (-not (Test-Path $RegPath)) {
        New-Item -Path $RegPath -Force | Out-Null
    }
    New-ItemProperty -Path $RegPath -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null
}

if ($VerifyOnly) {
    if (-not (Test-Path $SetupCompleteSource)) {
        throw "SetupComplete.cmd nicht gefunden: $SetupCompleteSource"
    }
    $cmdText = Get-Content -Path $SetupCompleteSource -Raw
    $requiredPatterns = @(
        "DoNotUpdateToEdgeWithChromium",
        "SpynetReporting",
        "SubmitSamplesConsent",
        "DisableAntiSpyware",
        "powercfg -h off",
        "sc config WSearch start= disabled"
    )
    foreach ($pat in $requiredPatterns) {
        if ($cmdText -notmatch [regex]::Escape($pat)) {
            throw "Erwarteter Eintrag fehlt in SetupComplete.cmd: $pat"
        }
    }
    Write-Host "PASS: SetupComplete.cmd und Offline-Hardening-Spezifikation verifiziert." -ForegroundColor Green
    exit 0
}

$sysHive = Join-Path $MountDir "Windows\System32\config\SYSTEM"
$softHive = Join-Path $MountDir "Windows\System32\config\SOFTWARE"
$defHive = Join-Path $MountDir "Users\Default\NTUSER.DAT"

foreach ($hive in @($sysHive, $softHive, $defHive)) {
    if (-not (Test-Path $hive)) {
        throw "Offline-Registry-Hive nicht gefunden (WIM gemountet?): $hive"
    }
}

$sysKey = "HKLM\MINE10_SYS"
$softKey = "HKLM\MINE10_SOFT"
$defKey = "HKLM\MINE10_DEF"

& reg.exe load $sysKey $sysHive | Out-Null
if ($LASTEXITCODE -ne 0) { throw "reg load SYSTEM fehlgeschlagen" }
& reg.exe load $softKey $softHive | Out-Null
if ($LASTEXITCODE -ne 0) { reg.exe unload $sysKey | Out-Null; throw "reg load SOFTWARE fehlgeschlagen" }
& reg.exe load $defKey $defHive | Out-Null
if ($LASTEXITCODE -ne 0) { reg.exe unload $softKey | Out-Null; reg.exe unload $sysKey | Out-Null; throw "reg load NTUSER.DAT fehlgeschlagen" }

try {
    # 1. Dienste deaktivieren (Start = 4): Defender, WSearch, Telemetrie, EdgeUpdate
    $disabledServices = @(
        "WinDefend",
        "WdNisSvc",
        "SecurityHealthService",
        "WSearch",
        "DiagTrack",
        "dmwappushservice",
        "edgeupdate",
        "edgeupdatem"
    )
    foreach ($svc in $disabledServices) {
        $svcPath = "HKLM:\MINE10_SYS\ControlSet001\Services\$svc"
        if (Test-Path $svcPath) {
            Set-OfflineDword -RegPath $svcPath -Name "Start" -Value 4
        }
    }

    # 2. SOFTWARE Policies (Edge, Datenschutz, Cortana/WebSearch, Hintergrund-Apps, Defender Zero-Ping)
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\EdgeUpdate" -Name "DoNotUpdateToEdgeWithChromium" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\EdgeUpdate" -Name "UpdateDefault" -Value 0

    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\AdvertisingInfo" -Name "DisabledByGroupPolicy" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\Windows Search" -Name "AllowCortana" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\Windows Search" -Name "DisableWebSearch" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\Windows Search" -Name "ConnectedSearchUseWeb" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\AppPrivacy" -Name "LetAppsRunInBackground" -Value 2
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\CloudContent" -Name "DisableWindowsConsumerFeatures" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\DeliveryOptimization" -Name "DODownloadMode" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Value 0

    # Windows Defender bleibt deaktiviert (ohne Spynet-/Cloud-Pings)
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows Defender" -Name "DisableAntiSpyware" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows Defender\Spynet" -Name "SpynetReporting" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows Defender\Spynet" -Name "SubmitSamplesConsent" -Value 2

    # 3. Default User (NTUSER.DAT) fuer neue Benutzerkonten
    Set-OfflineDword -RegPath "HKLM:\MINE10_DEF\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" -Name "GlobalUserDisabled" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_DEF\Software\Microsoft\Windows\CurrentVersion\Search" -Name "BingSearchEnabled" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_DEF\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" -Name "Enabled" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_DEF\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" -Name "SystemPaneSuggestionsEnabled" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_DEF\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" -Name "SubscribedContent-338388Enabled" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_DEF\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" -Name "SubscribedContent-338389Enabled" -Value 0
} finally {
    [GC]::Collect()
    Start-Sleep -Milliseconds 300
    & reg.exe unload $defKey | Out-Null
    & reg.exe unload $softKey | Out-Null
    & reg.exe unload $sysKey | Out-Null
}

# 4. SetupComplete.cmd in $OEM$ ablegen (falls BuildDir uebergeben)
if ($BuildDir) {
    if (-not (Test-Path $SetupCompleteSource)) {
        throw "SetupComplete.cmd nicht gefunden: $SetupCompleteSource"
    }
    $targetScriptsDir = Join-Path $BuildDir "sources\`$OEM`$\`$`$\Setup\Scripts"
    New-Item -ItemType Directory -Path $targetScriptsDir -Force | Out-Null
    Copy-Item -Path $SetupCompleteSource -Destination (Join-Path $targetScriptsDir "SetupComplete.cmd") -Force
}

Write-Host "PASS: Offline-Hardening erfolgreich auf $MountDir angewendet." -ForegroundColor Green
exit 0
