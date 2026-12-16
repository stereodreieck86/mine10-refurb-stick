<#
.SYNOPSIS
    Wendet alltagstaugliches Offline-Hardening auf ein gemountetes Mine10/Windows-10-Image an:
    - Windows Defender & automatische Windows Updates bleiben aktiv
    - Microsoft Edge & EdgeUpdate werden offline und in SetupComplete.cmd entfernt (WebView2 bleibt)
    - Telemetrie-, Cortana-/WebSearch-, Hintergrund-App- und Hibernation-Optimierungen bleiben aktiv

.EXAMPLE
    .\Apply-Mine10OfflineHardening.ps1 -MountDir D:\Temp_Mine10\mount -BuildDir D:\Temp_Mine10\build
.EXAMPLE
    .\Apply-Mine10OfflineHardening.ps1 -VerifyOnly
#>
[CmdletBinding()]
param(
    [string]$MountDir = "D:\Temp_Mine10\mount",
    [string]$BuildDir = "",
    [string]$SetupCompleteSource = "",
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $SetupCompleteSource) {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    $SetupCompleteSource = Join-Path $repoRoot 'iso\sources\$OEM$\$$\Setup\Scripts\SetupComplete.cmd'
}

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

function Remove-OfflineValue {
    param(
        [string]$RegPath,
        [string]$Name
    )
    if (Test-Path $RegPath) {
        $props = Get-ItemProperty -Path $RegPath -ErrorAction SilentlyContinue
        if ($props -and ($props.PSObject.Properties.Name -contains $Name)) {
            Remove-ItemProperty -Path $RegPath -Name $Name -Force
        }
    }
}

if ($VerifyOnly) {
    if (-not (Test-Path $SetupCompleteSource)) {
        throw "SetupComplete.cmd nicht gefunden: $SetupCompleteSource"
    }
    $cmdText = Get-Content -Path $SetupCompleteSource -Raw
    $requiredPatterns = @(
        "DoNotUpdateToEdgeWithChromium",
        "UpdateDefault",
        "powercfg -h off",
        "sc config WSearch start= disabled",
        "sc delete edgeupdate",
        "sc delete edgeupdatem",
        'rd /s /q "%ProgramFiles(x86)%\Microsoft\Edge"',
        'rd /s /q "%ProgramFiles(x86)%\Microsoft\EdgeCore"',
        'rd /s /q "%ProgramFiles(x86)%\Microsoft\EdgeUpdate"'
    )
    foreach ($pat in $requiredPatterns) {
        if ($cmdText -notmatch [regex]::Escape($pat)) {
            throw "Erwarteter Eintrag fehlt in SetupComplete.cmd: $pat"
        }
    }
    $forbiddenPatterns = @(
        'reg\s+add[^\r\n]*DisableAntiSpyware',
        'reg\s+add[^\r\n]*SpynetReporting',
        'reg\s+add[^\r\n]*SubmitSamplesConsent',
        'reg\s+add[^\r\n]*NoAutoUpdate',
        'reg\s+add[^\r\n]*DisableWindowsUpdateAccess',
        'rd\s+/s\s+/q[^\r\n]*EdgeWebView'
    )
    foreach ($pat in $forbiddenPatterns) {
        if ($cmdText -match $pat) {
            throw "Verbotener Eintrag in SetupComplete.cmd gefunden ($pat)"
        }
    }
    Write-Host "PASS: SetupComplete.cmd und Offline-Hardening-Spezifikation (Defender/Updates AN, Edge RAUS) verifiziert." -ForegroundColor Green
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
    # 1. Windows Defender & Windows Update Dienste auf Standard-Starttyp sicherstellen
    $standardServices = @{
        "WinDefend"             = 2
        "WdNisSvc"              = 3
        "SecurityHealthService" = 3
        "WdFilter"              = 0
        "WdNisDrv"              = 3
        "wuauserv"              = 3
        "UsoSvc"                = 2
        "BITS"                  = 3
    }
    foreach ($svc in $standardServices.Keys) {
        $svcPath = "HKLM:\MINE10_SYS\ControlSet001\Services\$svc"
        if (Test-Path $svcPath) {
            Set-OfflineDword -RegPath $svcPath -Name "Start" -Value $standardServices[$svc]
        }
    }

    # 2. Telemetrie, WSearch und EdgeUpdate Dienste deaktivieren (Start = 4)
    $disabledServices = @(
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

    # 3. Defender-Deaktivierung & Spynet-Blockade entfernen (Standard-Schutz aktiv)
    $defPolKey = "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows Defender"
    Remove-OfflineValue -RegPath $defPolKey -Name "DisableAntiSpyware"
    Remove-OfflineValue -RegPath $defPolKey -Name "DisableRoutinelyTakingAction"
    $spynetPolKey = "$defPolKey\Spynet"
    if (Test-Path $spynetPolKey) {
        Remove-Item -Path $spynetPolKey -Recurse -Force
    }
    if (Test-Path $defPolKey) {
        $remProps = (Get-Item $defPolKey).Property
        $remSub = Get-ChildItem $defPolKey -ErrorAction SilentlyContinue
        if ((-not $remProps -or $remProps.Count -eq 0) -and (-not $remSub)) {
            Remove-Item -Path $defPolKey -Force
        }
    }
    Remove-OfflineValue -RegPath "HKLM:\MINE10_SOFT\Microsoft\Windows Defender" -Name "DisableAntiSpyware"

    # Eventuelle Windows-Update-Sperren in Policies entfernen
    $wuPolKey = "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\WindowsUpdate"
    Remove-OfflineValue -RegPath $wuPolKey -Name "DisableWindowsUpdateAccess"
    Remove-OfflineValue -RegPath $wuPolKey -Name "DoNotConnectToWindowsUpdateInternetLocations"
    Remove-OfflineValue -RegPath "$wuPolKey\AU" -Name "NoAutoUpdate"

    # 4. Edge-Reinstallationssperre & Edge/EdgeUpdate-Registry-Reste bereinigen (WebView2 bleibt unberuehrt!)
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\EdgeUpdate" -Name "DoNotUpdateToEdgeWithChromium" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\EdgeUpdate" -Name "UpdateDefault" -Value 0

    $edgeRegCleanupKeys = @(
        "HKLM:\MINE10_SOFT\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge",
        "HKLM:\MINE10_SOFT\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge Update",
        "HKLM:\MINE10_SOFT\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge",
        "HKLM:\MINE10_SOFT\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge Update",
        "HKLM:\MINE10_SOFT\WOW6432Node\Microsoft\EdgeUpdate\Clients\{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}",
        "HKLM:\MINE10_SOFT\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3C4FE00-EFD5-403B-9569-398A20F1BA4A}"
    )
    foreach ($ek in $edgeRegCleanupKeys) {
        if (Test-Path $ek) {
            Remove-Item -Path $ek -Recurse -Force
        }
    }

    $taskTreeRoot = "HKLM:\MINE10_SOFT\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache\Tree"
    if (Test-Path $taskTreeRoot) {
        Get-ChildItem -Path $taskTreeRoot -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -like "MicrosoftEdgeUpdate*" } |
            ForEach-Object { Remove-Item -Path $_.PSPath -Recurse -Force }
    }

    # 5. Datenschutz-, Cortana-/WebSearch-, Hintergrund-App- und P2P-Policies beibehalten
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\AdvertisingInfo" -Name "DisabledByGroupPolicy" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\Windows Search" -Name "AllowCortana" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\Windows Search" -Name "DisableWebSearch" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\Windows Search" -Name "ConnectedSearchUseWeb" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\AppPrivacy" -Name "LetAppsRunInBackground" -Value 2
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\CloudContent" -Name "DisableWindowsConsumerFeatures" -Value 1
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\DeliveryOptimization" -Name "DODownloadMode" -Value 0
    Set-OfflineDword -RegPath "HKLM:\MINE10_SOFT\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Value 0

    # 6. Default User (NTUSER.DAT) fuer neue Benutzerkonten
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

# 7. Offline Edge & EdgeUpdate Ordner/Tasks/Verknuepfungen entfernen (EdgeWebView bleibt unberuehrt!)
$edgeFolders = @(
    "Program Files (x86)\Microsoft\Edge",
    "Program Files (x86)\Microsoft\EdgeCore",
    "Program Files (x86)\Microsoft\EdgeUpdate",
    "Program Files\Microsoft\Edge",
    "Program Files\Microsoft\EdgeCore",
    "Program Files\Microsoft\EdgeUpdate"
)
foreach ($rel in $edgeFolders) {
    $fp = Join-Path $MountDir $rel
    if (Test-Path -LiteralPath $fp) {
        Remove-Item -LiteralPath $fp -Recurse -Force
    }
}

$tasksDir = Join-Path $MountDir "Windows\System32\Tasks"
if (Test-Path $tasksDir) {
    Get-ChildItem -Path $tasksDir -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "MicrosoftEdgeUpdate*" } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
}

foreach ($lnkRoot in @(
    (Join-Path $MountDir "ProgramData\Microsoft\Windows\Start Menu"),
    (Join-Path $MountDir "Users")
)) {
    if (Test-Path $lnkRoot) {
        Get-ChildItem -Path $lnkRoot -Recurse -Filter "*Microsoft Edge*.lnk" -Force -ErrorAction SilentlyContinue |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
    }
}

# 8. hosts-Datei pruefen (keine Blockade von Windows Update / Defender Signaturen)
$hostsPath = Join-Path $MountDir "Windows\System32\drivers\etc\hosts"
if (Test-Path $hostsPath) {
    $hostsText = Get-Content -Path $hostsPath -Raw
    if ($hostsText -match '(windowsupdate\.|update\.microsoft\.com|definitionupdates\.microsoft\.com|wdcp\.microsoft\.com|delivery\.mp\.microsoft\.com)') {
        throw "hosts enthaelt unerwuenschte Update-/Defender-Blockade!"
    }
}

# 9. SetupComplete.cmd in $OEM$ ablegen (falls BuildDir uebergeben)
if ($BuildDir) {
    if (-not (Test-Path $SetupCompleteSource)) {
        throw "SetupComplete.cmd nicht gefunden: $SetupCompleteSource"
    }
    $targetScriptsDir = Join-Path $BuildDir 'sources\$OEM$\$$\Setup\Scripts'
    New-Item -ItemType Directory -Path $targetScriptsDir -Force | Out-Null
    Copy-Item -Path $SetupCompleteSource -Destination (Join-Path $targetScriptsDir "SetupComplete.cmd") -Force
}

Write-Host "PASS: Alltagstaugliches Offline-Hardening (Defender/Updates AN, Edge RAUS) auf $MountDir angewendet." -ForegroundColor Green
exit 0
