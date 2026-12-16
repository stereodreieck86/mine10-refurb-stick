<#
.SYNOPSIS
    Profi-Hardening fuer Windows Defender (interaktiv oder per -Mode A/B).
    Option A: Defender bleibt lokal aktiv, aber ohne Cloud/Uploads (SpynetReporting=0, SubmitSamplesConsent=2).
    Option B: Defender komplett aus (Start=4 fuer WinDefend/WdNisSvc/SecurityHealthService + DisableAntiSpyware=1).
    Zum Zuruecksetzen: .\02_Undo_Defender_Standard.ps1
#>
[CmdletBinding()]
param(
    [ValidateSet("A", "B", "")]
    [string]$Mode = ""
)

$ErrorActionPreference = "Stop"

# Admin-Rechte pruefen
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[FEHLER] Bitte PowerShell als Administrator ausfuehren!" -ForegroundColor Red
    exit 1
}

if (-not $Mode) {
    Write-Host "==============================================================" -ForegroundColor Cyan
    Write-Host " Windows Defender - Profi-Datenschutz-Modus" -ForegroundColor Cyan
    Write-Host "==============================================================" -ForegroundColor Cyan
    Write-Host " [A] Lokal aktiv, OHNE Cloud/Uploads (SpynetReporting=0, SubmitSamplesConsent=2)"
    Write-Host " [B] Defender KOMPLETT AUS (Dienste Start=4 + DisableAntiSpyware=1)"
    Write-Host " [Q] Abbrechen"
    Write-Host ""
    $choice = (Read-Host "Bitte Option waehlen (A/B/Q)").Trim().ToUpperInvariant()
    if ($choice -eq "Q" -or [string]::IsNullOrWhiteSpace($choice)) {
        Write-Host "Abgebrochen." -ForegroundColor Yellow
        exit 0
    }
    if ($choice -notin @("A", "B")) {
        Write-Host "[FEHLER] Ungueltige Auswahl: $choice" -ForegroundColor Red
        exit 1
    }
    $Mode = $choice
}

$defPol = "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender"
$spynetPol = Join-Path $defPol "Spynet"
if (-not (Test-Path $spynetPol)) {
    New-Item -Path $spynetPol -Force | Out-Null
}

if ($Mode -eq "A") {
    Write-Host "`nAktiviere Option A: Lokaler Defender ohne Cloud/Sample-Uploads..." -ForegroundColor Green
    Remove-ItemProperty -Path $defPol -Name "DisableAntiSpyware" -ErrorAction SilentlyContinue
    New-ItemProperty -Path $spynetPol -Name "SpynetReporting" -Value 0 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $spynetPol -Name "SubmitSamplesConsent" -Value 2 -PropertyType DWord -Force | Out-Null

    if (Get-Command Set-MpPreference -ErrorAction SilentlyContinue) {
        try {
            Set-MpPreference -MAPSReporting Disabled -SubmitSamplesConsent NeverSend -ErrorAction Stop
        } catch {
            Write-Warning "Set-MpPreference Hinweis (ggf. Manipulationsschutz aktiv): $($_.Exception.Message)"
        }
    }

    # Sicherstellen, dass Defender-Dienste nicht deaktiviert bleiben
    $svcMap = @{ "WinDefend" = 2; "WdNisSvc" = 3; "SecurityHealthService" = 3 }
    foreach ($kv in $svcMap.GetEnumerator()) {
        $p = "HKLM:\SYSTEM\CurrentControlSet\Services\$($kv.Key)"
        if (Test-Path $p) {
            try { New-ItemProperty -Path $p -Name "Start" -Value $kv.Value -PropertyType DWord -Force -ErrorAction Stop | Out-Null } catch {}
        }
    }
    Write-Host "[OK] Option A gesetzt: Defender lokal aktiv, Cloud/Spynet deaktiviert." -ForegroundColor Green
}
elseif ($Mode -eq "B") {
    Write-Host "`nAktiviere Option B: Defender komplett deaktivieren..." -ForegroundColor Yellow
    New-ItemProperty -Path $defPol -Name "DisableAntiSpyware" -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $spynetPol -Name "SpynetReporting" -Value 0 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $spynetPol -Name "SubmitSamplesConsent" -Value 2 -PropertyType DWord -Force | Out-Null

    if (Get-Command Set-MpPreference -ErrorAction SilentlyContinue) {
        try {
            Set-MpPreference -DisableRealtimeMonitoring $true -MAPSReporting Disabled -SubmitSamplesConsent NeverSend -ErrorAction SilentlyContinue
        } catch {}
    }

    foreach ($svc in @("WinDefend", "WdNisSvc", "SecurityHealthService")) {
        $p = "HKLM:\SYSTEM\CurrentControlSet\Services\$svc"
        if (Test-Path $p) {
            try {
                New-ItemProperty -Path $p -Name "Start" -Value 4 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
                Write-Host " - $svc Start=4 gesetzt"
            } catch {
                Write-Warning " - $svc geschuetzt (Manipulationsschutz in Windows-Sicherheit vorher deaktivieren oder im abgesicherten Modus ausfuehren): $($_.Exception.Message)"
            }
        }
    }
    Write-Host "[OK] Option B angewendet. Bitte System neu starten." -ForegroundColor Green
}