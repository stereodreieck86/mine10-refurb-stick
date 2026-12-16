<#
.SYNOPSIS
    Reproduzierbarer Build-Prozess für das eingedeutschte Mine10/Tiny10-x64-ISO
    (Windows 10 Enterprise LTSC 2021 / Build 19044) inkl. de-DE-Sprachpaket,
    WinPE-Setup-Lokalisierung, autounattend.xml (OOBE-Skip) und kompaktem WIM-Export.

.DESCRIPTION
    Speichersparender Ablauf (wichtig bei ~20 GB freiem Platz):
    1. Multi-Language-ISOs (LP / FOD) werden nacheinander gemountet, nur die
       benötigten de-DE-CABs extrahiert und große Quell-ISOs optional sofort wieder
       entfernt, BEVOR install.wim gemountet wird.
    2. install.wim (Index 1): de-DE Language Pack, Language.Basic/OCR/Handwriting,
       de-DE FoD-CABs, Intl/InputLocale/TimeZone setzen + kompakter Export.
    3. boot.wim (Index 2): WinPE de-DE lp.cab + Setup-Sprachpakete, Gen-LangINI,
       Set-SetupUILang:de-DE.
    4. Erstellung der bootfähigen UEFI/BIOS-ISO via oscdimg.exe.

.EXAMPLE
    .\Build-Mine10GermanIso.ps1 -VerifyOnly -BuildDir D:\Temp_Mine10\build -UnattendXmlPath .\iso\autounattend.xml
#>
[CmdletBinding()]
param(
    [string]$SourceIso = "D:\Downloads\tiny10\tiny10 x64 23h2.iso",
    [string]$WorkRoot = "D:\Temp_Mine10",
    [string]$BuildDir = "",
    [string]$CabRoot = "",
    [string]$LanguagePackIso = "",
    [string]$FodIso = "",
    [string]$OutputIso = "",
    [string]$UnattendXmlPath = (Join-Path (Split-Path -Path $PSScriptRoot -Parent) "iso\autounattend.xml"),
    [string]$OscdimgPath = "D:\Downloads\tiny10\oscdimg.exe",
    [string]$HardeningScriptPath = "",
    [switch]$DeleteLanguageIsosAfterExtract,
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $BuildDir) { $BuildDir = Join-Path $WorkRoot "build" }
if (-not $CabRoot) { $CabRoot = Join-Path $WorkRoot "cabs" }
if (-not $OutputIso) { $OutputIso = Join-Path $WorkRoot "Mine10_x64.iso" }
$mountDir = Join-Path $WorkRoot "mount"
$scratchDir = Join-Path $WorkRoot "scratch"
$logPath = Join-Path $WorkRoot "dism.log"

function Test-UnattendXml {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        throw "autounattend.xml nicht gefunden: $Path"
    }
    [xml]$doc = Get-Content -Path $Path -Raw -Encoding UTF8
    $ns = New-Object System.Xml.XmlNamespaceManager($doc.NameTable)
    $ns.AddNamespace("u", "urn:schemas-microsoft-com:unattend")

    $uiLangs = @($doc.SelectNodes("//u:UILanguage", $ns) | ForEach-Object { $_.InnerText })
    if (($uiLangs.Count -lt 3) -or ($uiLangs | Where-Object { $_ -ne "de-DE" })) {
        throw "UILanguage nicht durchgaengig auf de-DE gesetzt."
    }
    $localUser = $doc.SelectSingleNode("//u:LocalAccount/u:Name", $ns)
    if (-not $localUser -or $localUser.InnerText -ne "Benutzer") {
        throw "Lokaler Benutzername in autounattend.xml ist nicht 'Benutzer'."
    }
    $protectNode = $doc.SelectSingleNode("//u:OOBE/u:ProtectYourPC", $ns)
    if (-not $protectNode -or $protectNode.InnerText -ne "3") {
        throw "OOBE ProtectYourPC ist nicht auf 3 gesetzt."
    }
    return $true
}

function Invoke-DismChecked {
    param([string[]]$Arguments)
    Write-Host "DISM: $($Arguments -join ' ')"
    & dism.exe @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "DISM fehlgeschlagen mit ExitCode $LASTEXITCODE"
    }
}

function Extract-DeCabsFromIso {
    param(
        [string]$IsoPath,
        [string]$TargetDir,
        [string[]]$FilePatterns,
        [string]$SubFolderRelative = ""
    )
    if (-not $IsoPath -or -not (Test-Path $IsoPath)) { return }
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    $mounted = Mount-DiskImage -ImagePath $IsoPath -PassThru
    try {
        $vol = $mounted | Get-Volume
        $driveRoot = "$($vol.DriveLetter):\"
        $searchRoot = if ($SubFolderRelative) { Join-Path $driveRoot $SubFolderRelative } else { $driveRoot }
        if (Test-Path $searchRoot) {
            foreach ($pat in $FilePatterns) {
                Get-ChildItem -Path $searchRoot -Filter $pat -Recurse -File | ForEach-Object {
                    Copy-Item -Path $_.FullName -Destination (Join-Path $TargetDir $_.Name) -Force
                }
            }
        }
    } finally {
        Dismount-DiskImage -ImagePath $IsoPath | Out-Null
    }
    if ($DeleteLanguageIsosAfterExtract) {
        Remove-Item -Path $IsoPath -Force
    }
}

if ($VerifyOnly) {
    [void](Test-UnattendXml -Path $UnattendXmlPath)
    Write-Host "PASS: autounattend.xml valide (de-DE, Benutzer, ProtectYourPC=3, OOBE-Skip)." -ForegroundColor Green
    if (Test-Path $BuildDir) {
        $langIni = Join-Path $BuildDir "sources\lang.ini"
        if (Test-Path $langIni) {
            $txt = Get-Content $langIni -Raw
            if ($txt -notmatch "de-DE\s*=\s*3") {
                throw "lang.ini enthaelt kein Standard-de-DE (= 3): $langIni"
            }
            Write-Host "PASS: lang.ini enthaelt de-DE als Standard-Setup-Sprache." -ForegroundColor Green
        }
    }
    exit 0
}

# --- Vollstaendiger Repro-Build ---
[void](Test-UnattendXml -Path $UnattendXmlPath)
if (-not (Test-Path $OscdimgPath)) {
    throw "oscdimg.exe nicht gefunden: $OscdimgPath"
}

New-Item -ItemType Directory -Path $WorkRoot, $BuildDir, $CabRoot, $mountDir, $scratchDir -Force | Out-Null

# 1. Nacheinander LP- und FOD-CABs extrahieren, dann grosse ISOs ggf. entfernen
Extract-DeCabsFromIso -IsoPath $LanguagePackIso -TargetDir $CabRoot -FilePatterns @("*Language-Pack_x64_de-de.cab")
Extract-DeCabsFromIso -IsoPath $LanguagePackIso -TargetDir (Join-Path $CabRoot "winpe_x64_de") -SubFolderRelative "Windows Preinstallation Environment\amd64\WinPE_OCs\de-de" -FilePatterns @("lp.cab", "winpe-*_de-de.cab")
Extract-DeCabsFromIso -IsoPath $FodIso -TargetDir (Join-Path $CabRoot "fod") -FilePatterns @("*de-de*.cab", "*de-DE*.cab", "FoDMetadata_Client.cab", "DesktopTargetCompDB_de-de.xml.cab")

# 2. Basis-ISO entpacken und ESD -> WIM konvertieren falls noetig
if (-not (Test-Path (Join-Path $BuildDir "sources\boot.wim"))) {
    if (-not (Test-Path $SourceIso)) { throw "SourceIso nicht gefunden: $SourceIso" }
    $srcImg = Mount-DiskImage -ImagePath $SourceIso -PassThru
    try {
        $srcDrive = "$(($srcImg | Get-Volume).DriveLetter):\"
        robocopy $srcDrive $BuildDir /E /R:1 /W:1 | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "robocopy Fehler: $LASTEXITCODE" }
    } finally {
        Dismount-DiskImage -ImagePath $SourceIso | Out-Null
    }
    Get-ChildItem $BuildDir -Recurse -Force | ForEach-Object { $_.IsReadOnly = $false }
}

$esdPath = Join-Path $BuildDir "sources\install.esd"
$wimPath = Join-Path $BuildDir "sources\install.wim"
if ((Test-Path $esdPath) -and (-not (Test-Path $wimPath))) {
    Invoke-DismChecked @("/Export-Image", "/SourceImageFile:$esdPath", "/SourceIndex:1", "/DestinationImageFile:$wimPath", "/Compress:max", "/LogPath:$logPath")
    Remove-Item $esdPath -Force
}

Copy-Item -Path $UnattendXmlPath -Destination (Join-Path $BuildDir "autounattend.xml") -Force

# 3. install.wim (Index 1): de-DE LP + FoD + Locale + optionales Hardening
$lpCab = Join-Path $CabRoot "Microsoft-Windows-Client-Language-Pack_x64_de-de.cab"
$fodDir = Join-Path $CabRoot "fod"
if (-not (Test-Path $lpCab)) { throw "de-DE LP CAB fehlt: $lpCab" }

Invoke-DismChecked @("/Mount-Wim", "/WimFile:$wimPath", "/Index:1", "/MountDir:$mountDir", "/LogPath:$logPath")
try {
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Add-Package", "/PackagePath:$lpCab")
    foreach ($cap in @("Language.Basic~~~de-DE~0.0.1.0", "Language.OCR~~~de-DE~0.0.1.0", "Language.Handwriting~~~de-DE~0.0.1.0")) {
        Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Add-Capability", "/CapabilityName:$cap", "/Source:$fodDir", "/LimitAccess")
    }
    $fodPackages = @(
        "Microsoft-Windows-MSPaint-FoD-Package~31bf3856ad364e35~amd64~de-DE~.cab",
        "Microsoft-Windows-MSPaint-FoD-Package~31bf3856ad364e35~wow64~de-DE~.cab",
        "Microsoft-Windows-Notepad-FoD-Package~31bf3856ad364e35~amd64~de-DE~.cab",
        "Microsoft-Windows-Notepad-FoD-Package~31bf3856ad364e35~wow64~de-DE~.cab",
        "Microsoft-Windows-WordPad-FoD-Package~31bf3856ad364e35~amd64~de-DE~.cab",
        "Microsoft-Windows-WordPad-FoD-Package~31bf3856ad364e35~wow64~de-DE~.cab",
        "Microsoft-Windows-PowerShell-ISE-FOD-Package~31bf3856ad364e35~amd64~de-DE~.cab",
        "Microsoft-Windows-PowerShell-ISE-FOD-Package~31bf3856ad364e35~wow64~de-DE~.cab",
        "Microsoft-Windows-Printing-PMCPPC-FoD-Package~31bf3856ad364e35~amd64~de-DE~.cab"
    )
    foreach ($pkg in $fodPackages) {
        $p = Join-Path $fodDir $pkg
        if (Test-Path $p) {
            Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Add-Package", "/PackagePath:$p")
        }
    }

    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-AllIntl:de-DE")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-InputLocale:0407:00000407")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-TimeZone:W. Europe Standard Time")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-UserLocale:de-DE")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-SysLocale:de-DE")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-UILang:de-DE")

    if ($HardeningScriptPath -and (Test-Path $HardeningScriptPath)) {
        & $HardeningScriptPath -MountDir $mountDir -BuildDir $BuildDir
        if ($LASTEXITCODE -ne 0) { throw "Hardening-Skript fehlgeschlagen: $LASTEXITCODE" }
    }

    Invoke-DismChecked @("/Unmount-Wim", "/MountDir:$mountDir", "/Commit", "/LogPath:$logPath")
} catch {
    dism.exe /Unmount-Wim /MountDir:$mountDir /Discard /LogPath:$logPath | Out-Null
    throw
}

# Kompakt-Export von install.wim
$compactWim = Join-Path $WorkRoot "install_compact.wim"
Invoke-DismChecked @("/Export-Image", "/SourceImageFile:$wimPath", "/SourceIndex:1", "/DestinationImageFile:$compactWim", "/Compress:max", "/LogPath:$logPath")
Move-Item -Path $compactWim -Destination $wimPath -Force

# 4. boot.wim (Index 2): WinPE de-DE + Setup-Sprache + lang.ini
$bootWim = Join-Path $BuildDir "sources\boot.wim"
$winpeDeDir = Join-Path $CabRoot "winpe_x64_de"
$winpeCabs = @(
    "lp.cab",
    "winpe-atbroker_de-de.cab",
    "winpe-audiocore_de-de.cab",
    "winpe-audiodrivers_de-de.cab",
    "winpe-enhancedstorage_de-de.cab",
    "winpe-narrator_de-de.cab",
    "winpe-scripting_de-de.cab",
    "winpe-securestartup_de-de.cab",
    "winpe-setup_de-de.cab",
    "winpe-setup-client_de-de.cab",
    "winpe-speech-tts_de-de.cab",
    "winpe-srh_de-de.cab",
    "winpe-srt_de-de.cab",
    "winpe-wds-tools_de-de.cab",
    "winpe-wmi_de-de.cab"
)

Invoke-DismChecked @("/Mount-Wim", "/WimFile:$bootWim", "/Index:2", "/MountDir:$mountDir", "/LogPath:$logPath")
try {
    foreach ($cab in $winpeCabs) {
        $p = Join-Path $winpeDeDir $cab
        if (Test-Path $p) {
            Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Add-Package", "/PackagePath:$p")
        }
    }
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-AllIntl:de-DE")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-InputLocale:0407:00000407")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-TimeZone:W. Europe Standard Time")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Gen-LangINI", "/Distribution:$BuildDir")
    Invoke-DismChecked @("/Image:$mountDir", "/ScratchDir:$scratchDir", "/LogPath:$logPath", "/Set-SetupUILang:de-DE", "/Distribution:$BuildDir")
    Invoke-DismChecked @("/Unmount-Wim", "/MountDir:$mountDir", "/Commit", "/LogPath:$logPath")
} catch {
    dism.exe /Unmount-Wim /MountDir:$mountDir /Discard /LogPath:$logPath | Out-Null
    throw
}

# 5. ISO bauen (BIOS + UEFI Dual-Boot)
$etfsboot = Join-Path $BuildDir "boot\etfsboot.com"
$efisys = Join-Path $BuildDir "efi\microsoft\boot\efisys.bin"
$bootData = "2#p0,e,b`"$etfsboot`"#pEF,e,b`"$efisys`""
& $OscdimgPath -m -o -u2 -udfver102 "-bootdata:$bootData" $BuildDir $OutputIso
if ($LASTEXITCODE -ne 0) {
    throw "oscdimg.exe fehlgeschlagen mit ExitCode $LASTEXITCODE"
}

Write-Host "PASS: ISO erfolgreich erstellt unter $OutputIso" -ForegroundColor Green
exit 0
