<#
.SYNOPSIS
    Stellt den normalen Windows-Defender-Standard (inkl. Signatur- und Cloud-Schutz)
    wieder her und entfernt die Profi-Policies aus 02_Defender_Profi_Modus.ps1.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[FEHLER] Bitte PowerShell als Administrator ausfuehren!" -ForegroundColor Red
    exit 1
}

$defPol = "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender"
$spynetPol = Join-Path $defPol "Spynet"

Remove-ItemProperty -Path $defPol -Name "DisableAntiSpyware" -ErrorAction SilentlyContinue
Remove-ItemProperty -Path $spynetPol -Name "SpynetReporting" -ErrorAction SilentlyContinue
Remove-ItemProperty -Path $spynetPol -Name "SubmitSamplesConsent" -ErrorAction SilentlyContinue

$svcMap = @{
    "WinDefend"             = 2
    "WdNisSvc"              = 3
    "SecurityHealthService" = 3
    "WdFilter"              = 0
    "WdNisDrv"              = 3
}
foreach ($kv in $svcMap.GetEnumerator()) {
    $p = "HKLM:\SYSTEM\CurrentControlSet\Services\$($kv.Key)"
    if (Test-Path $p) {
        try {
            New-ItemProperty -Path $p -Name "Start" -Value $kv.Value -PropertyType DWord -Force -ErrorAction Stop | Out-Null
        } catch {
            Write-Warning "Hinweis fuer $($kv.Key): $($_.Exception.Message)"
        }
    }
}

foreach ($svc in @("SecurityHealthService", "WinDefend", "WdNisSvc")) {
    try { Start-Service -Name $svc -ErrorAction SilentlyContinue } catch {}
}

if (Get-Command Set-MpPreference -ErrorAction SilentlyContinue) {
    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -MAPSReporting Advanced -SubmitSamplesConsent SendSafeSamples -ErrorAction SilentlyContinue
    } catch {}
}

Write-Host "[OK] Windows Defender wurde wieder auf Standard-Schutz zurueckgesetzt (Neustart empfohlen)." -ForegroundColor Green