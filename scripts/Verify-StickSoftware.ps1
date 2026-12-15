<#
.SYNOPSIS
    Prüft (und ergänzt optional) das Software-Paket in Software_Fuer_Kaeufer auf dem USB-Stick
    und stellt den exakten 1:1-Abgleich (31/31) mit LIESMICH_PROGRAMME_ERKLAERT.txt sicher.

.EXAMPLE
    .\Verify-StickSoftware.ps1 -StickRoot G:\
.EXAMPLE
    .\Verify-StickSoftware.ps1 -StickRoot G:\ -DownloadMissing -VerifyHashes
#>
[CmdletBinding()]
param(
    [string]$StickRoot = "G:\",
    [string]$SoftwareDirName = "Software_Fuer_Kaeufer",
    [switch]$VerifyHashes,
    [switch]$DownloadMissing
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$softwareRoot = Join-Path $StickRoot $SoftwareDirName
$readmePath = Join-Path $softwareRoot "LIESMICH_PROGRAMME_ERKLAERT.txt"

$expectedFiles = @(
    @{ RelPath = "01_Internet_Browser\BraveBrowserStandaloneSetup_x64.exe"; Size = 89812523; Type = "MZ" },
    @{ RelPath = "01_Internet_Browser\Firefox_Setup_135.0_x64_de.exe"; Size = 71499240; Type = "MZ" },
    @{ RelPath = "01_Internet_Browser\LibreWolf_135.0_Setup_x64.exe"; Size = 149169002; Type = "MZ" },
    @{ RelPath = "02_Office_PDF\LibreOffice_25.8.7_Win_x86-64.msi"; Size = 366170112; Type = "OLE" },
    @{ RelPath = "02_Office_PDF\pdf24-creator-11.20.0-x64.exe"; Size = 358816672; Type = "MZ" },
    @{ RelPath = "02_Office_PDF\pdfarranger-1.14.0-windows-portable.zip"; Size = 60947990; Type = "PK" },
    @{ RelPath = "02_Office_PDF\SumatraPDF-3.5.2-64-install.exe"; Size = 8246744; Type = "MZ" },
    @{ RelPath = "03_Grafik_Foto\gimp-2.10.38-setup-x64.exe"; Size = 344465496; Type = "MZ" },
    @{ RelPath = "03_Grafik_Foto\paint.net.5.2.1.install.x64.zip"; Size = 90504314; Type = "PK" },
    @{ RelPath = "03_Grafik_Foto\ShareX-22.5.0-setup-x64.exe"; Size = 168213936; Type = "MZ" },
    @{ RelPath = "04_Entwicklung_Editoren\android-studio-2024.2.1.12-windows.exe"; Size = 1222651928; Type = "MZ" },
    @{ RelPath = "04_Entwicklung_Editoren\npp.8.7.7.Installer.x64.exe"; Size = 6659856; Type = "MZ" },
    @{ RelPath = "04_Entwicklung_Editoren\VSCodium-win32-x64-1.143.17232.zip"; Size = 231406156; Type = "PK" },
    @{ RelPath = "05_Audio_Video\MPC-HC.2.8.6.x64.exe"; Size = 23252631; Type = "MZ" },
    @{
        RelPath = "05_Audio_Video\tenacity-win-1.3.5-x86_64.exe"
        Size = 14159374
        Type = "MZ"
        Sha256 = "E8C5D9090CA2FFB64789E3DF9991CF7E05989C63482D811B9B7D8E1277643C5D"
        Url = "https://codeberg.org/tenacityteam/tenacity/releases/download/v1.3.5/tenacity-win-1.3.5-x86_64.exe"
    },
    @{ RelPath = "05_Audio_Video\vlc-3.0.21-win64.exe"; Size = 44943296; Type = "MZ" },
    @{ RelPath = "06_Messenger\LocalSend-1.19.1-windows-x86-64.exe"; Size = 19942288; Type = "MZ" },
    @{ RelPath = "06_Messenger\signal-desktop-win-7.46.0.exe"; Size = 277514064; Type = "MZ" },
    @{ RelPath = "06_Messenger\td-portable-win-x64-7.5.3.zip"; Size = 92109485; Type = "PK" },
    @{ RelPath = "07_E-Mail\betterbird-153.9.0esr-bb15.de.win64.installer.exe"; Size = 90868664; Type = "MZ" },
    @{ RelPath = "07_E-Mail\Thunderbird_Setup_135.0_x64_de.exe"; Size = 72626528; Type = "MZ" },
    @{ RelPath = "08_System_Hardware_Diagnose\BCUninstaller_6.3.0_portable.7z"; Size = 104837088; Type = "7Z" },
    @{
        RelPath = "08_System_Hardware_Diagnose\CrystalDiskInfo9_9_5.zip"
        Size = 8550138
        Type = "PK"
        Sha256 = "1A4CB60B54F721ACD878046FD248E911718662450EC843C717D2608A7B5CE4D7"
        Url = "https://sourceforge.net/projects/crystaldiskinfo/files/9.9.5/CrystalDiskInfo9_9_5.zip/download"
    },
    @{ RelPath = "08_System_Hardware_Diagnose\geek_portable.zip"; Size = 4866336; Type = "PK" },
    @{ RelPath = "08_System_Hardware_Diagnose\LibreHardwareMonitor.zip"; Size = 6632626; Type = "PK" },
    @{ RelPath = "08_System_Hardware_Diagnose\wiztree_4_30_portable.zip"; Size = 7752949; Type = "PK" },
    @{ RelPath = "09_Packprogramm_Sicherheit\7z2409-x64.exe"; Size = 1637343; Type = "MZ" },
    @{ RelPath = "09_Packprogramm_Sicherheit\Everything-1.4.1.1026.x64-Setup.exe"; Size = 1913064; Type = "MZ" },
    @{ RelPath = "09_Packprogramm_Sicherheit\KeePassXC-2.8.0-x64.msi"; Size = 69419008; Type = "OLE" },
    @{ RelPath = "10_Lokale_KI\gpt4all-installer-win64.exe"; Size = 318116056; Type = "MZ" },
    @{ RelPath = "10_Lokale_KI\koboldcpp_x64.exe"; Size = 660626255; Type = "MZ" }
)

function Test-BinaryMagic {
    param([string]$FilePath, [string]$ExpectedType)
    $fs = [System.IO.File]::OpenRead($FilePath)
    try {
        $buf = New-Object byte[] 4
        $read = $fs.Read($buf, 0, 4)
        if ($read -lt 4) { return $false }
        $hex = ($buf | ForEach-Object { "{0:X2}" -f $_ }) -join ""
        switch ($ExpectedType) {
            "MZ"  { return $hex.StartsWith("4D5A") }
            "PK"  { return $hex -eq "504B0304" }
            "OLE" { return $hex -eq "D0CF11E0" }
            "7Z"  { return $hex -eq "377ABCAF" }
            default { return $false }
        }
    } finally {
        $fs.Close()
    }
}

if (-not (Test-Path $softwareRoot)) {
    throw "Software-Ordner nicht gefunden: $softwareRoot"
}

$errors = New-Object System.Collections.Generic.List[string]

# 1. Optionaler Download fehlender Open-Source-Targets (mit verifizierter URL + SHA-256)
if ($DownloadMissing) {
    foreach ($item in $expectedFiles) {
        $target = Join-Path $softwareRoot $item.RelPath
        if ((-not (Test-Path $target)) -and $item.ContainsKey("Url")) {
            $parent = Split-Path -Path $target -Parent
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
            Write-Host "Lade herunter: $($item.RelPath) ..."
            Invoke-WebRequest -Uri $item.Url -OutFile $target -MaximumRedirection 5 -UseBasicParsing
            if ($item.ContainsKey("Sha256")) {
                $actualHash = (Get-FileHash -Path $target -Algorithm SHA256).Hash
                if ($actualHash -ne $item.Sha256) {
                    Remove-Item $target -Force -ErrorAction SilentlyContinue
                    throw "SHA-256-Fehler nach Download von $($item.RelPath): erwartet $($item.Sha256), erhalten $actualHash"
                }
            }
        }
    }
}

# 2. Unerwuenschte Altlasten im Stick-Root pruefen
$forbiddenRootFiles = @("Firefox Installer(1).exe", "Firefox Installer.exe")
foreach ($forbidden in $forbiddenRootFiles) {
    $p = Join-Path $StickRoot $forbidden
    if (Test-Path $p) {
        $errors.Add("Verbotener Stub im Stick-Root gefunden: $p")
    }
}

# 3. Exakte Dateipruefung (Existenz, Groesse, Header, optional SHA-256)
foreach ($item in $expectedFiles) {
    $fullPath = Join-Path $softwareRoot $item.RelPath
    if (-not (Test-Path $fullPath)) {
        $errors.Add("Fehlende Datei: $($item.RelPath)")
        continue
    }
    $fi = Get-Item $fullPath
    if ($fi.Length -ne $item.Size) {
        $errors.Add("Groessenabweichung bei $($item.RelPath): erwartet $($item.Size), ist $($fi.Length)")
    }
    if (-not (Test-BinaryMagic -FilePath $fullPath -ExpectedType $item.Type)) {
        $errors.Add("Ungueltiger Dateiheader ($($item.Type)) bei $($item.RelPath)")
    }
    if ($VerifyHashes -and $item.ContainsKey("Sha256")) {
        $hash = (Get-FileHash -Path $fullPath -Algorithm SHA256).Hash
        if ($hash -ne $item.Sha256) {
            $errors.Add("SHA-256-Abweichung bei $($item.RelPath): erwartet $($item.Sha256), ist $hash")
        }
    }
}

# 4. Pruefung auf zusaetzliche/verwaiste Dateien im Software-Ordner
$actualFiles = Get-ChildItem -Path $softwareRoot -Recurse -File |
    Where-Object { $_.FullName -ne $readmePath } |
    ForEach-Object { $_.FullName.Substring($softwareRoot.Length).TrimStart('\') }
$expectedRelSet = $expectedFiles | ForEach-Object { $_.RelPath }

foreach ($extra in ($actualFiles | Where-Object { $_ -notin $expectedRelSet })) {
    $errors.Add("Unerwartete Zusatzdatei im Software-Ordner: $extra")
}

# 5. 1:1-Abgleich mit LIESMICH_PROGRAMME_ERKLAERT.txt
if (-not (Test-Path $readmePath)) {
    $errors.Add("LIESMICH fehlt: $readmePath")
} else {
    $readmeContent = Get-Content -Path $readmePath -Raw -Encoding UTF8
    $readmeEntries = [regex]::Matches($readmeContent, '\[Datei:\s*([^\]]+)\]') |
        ForEach-Object { $_.Groups[1].Value.Trim() }
    $expectedNames = $expectedFiles | ForEach-Object { Split-Path $_.RelPath -Leaf }

    foreach ($name in $expectedNames) {
        if ($name -notin $readmeEntries) {
            $errors.Add("Eintrag fehlt in LIESMICH_PROGRAMME_ERKLAERT.txt: $name")
        }
    }
    foreach ($entry in $readmeEntries) {
        if ($entry -notin $expectedNames) {
            $errors.Add("Veralteter/ueberzaehliger LIESMICH-Eintrag: $entry")
        }
    }
    if ($readmeEntries.Count -ne $expectedNames.Count) {
        $errors.Add("Anzahl LIESMICH-Eintraege ($($readmeEntries.Count)) != erwartete Programme ($($expectedNames.Count))")
    }
}

if ($errors.Count -gt 0) {
    Write-Host "FAIL: Software-Paketpruefung fehlgeschlagen ($($errors.Count) Problem(e)):" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "PASS: Alle $($expectedFiles.Count)/$($expectedFiles.Count) Dateien und LIESMICH-Eintraege stimmen exakt 1:1 ueberein." -ForegroundColor Green
exit 0
