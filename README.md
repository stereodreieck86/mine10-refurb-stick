# Win10 Mine10 Stick Repository

Reproduzierbare Skripte, Konfigurationsdateien und Dokumentationen für den Windows-10-LTSC-2021-/Mine10-Ventoy-Installationsstick (`G:\`) inkl. deutscher Lokalisierung, automatischem OOBE-Skip, Privacy-/Performance-Hardening und Intel-RST/VMD-Treiber-Vorbereitung.

> **Wichtiger Hinweis:** Dieses Repository enthält **ausschließlich** Text-, Konfigurations- und Skriptdateien (`*.ps1`, `*.cmd`, `*.xml`, `*.json`, `*.md`, `*.txt`). Alle Binärdateien, ISOs, WIMs, Treiber-Binaries und Installer werden über `.gitignore` strikt ausgeschlossen.

## Struktur

- `stick/Software_Fuer_Kaeufer/` – Käufer-Dokumentation (`LIESMICH_PROGRAMME_ERKLAERT.txt`) und optionale Profi-Hardening-Skripte (`11_Profi_Datenschutz_Hardening/`)
- `stick/ventoy/` – Ventoy-Bootmenü-Konfiguration (`ventoy.json`)
- `stick/Treiber_Lenovo_Intel_RST/` – Lizenz- und Übersichtsdateien zum Intel-RST/VMD-Treiberpaket
- `iso/` – Unattend-Konfiguration (`autounattend.xml`) und `$OEM$`-Post-Setup-Skripte (`SetupComplete.cmd`)
- `scripts/` – PowerShell-Automatisierungs- und Prüfskripte
- `docs/` – Aufbau- und Einrichtungsanleitungen

## Notfall-Wiederherstellung (USB-Stick 1:1 neu aufbauen)

Falls der USB-Stick (`G:\`) verloren geht oder neu erstellt werden muss, lässt er sich mit diesem Repository reproduzierbar wiederaufbauen.

### 1. Benötigte Basis-Dateien (nicht im Git-Repo enthalten)

- **Basis-OS-ISO:** Windows 10 Enterprise LTSC 2021 x64 (Build `19044` / Mine10 / `tiny10 x64 23h2.iso`)
- **Offizielle Microsoft Sprach- & Feature-ISOs (x64, passend zu Windows 10 2004/21H2 / Build 1904x):**
  - *Language Pack ISO* (enthält `Microsoft-Windows-Client-Language-Pack_x64_de-de.cab` sowie `Windows Preinstallation Environment\amd64\WinPE_OCs\de-de\`)
  - *Features on Demand (FoD) ISO* (enthält `Language.Basic~~~de-DE`, `Language.OCR~~~de-DE`, `Language.Handwriting~~~de-DE` sowie die `de-DE`-FoD-CABs)
- **ISO-Tool & Bootloader:** `oscdimg.exe` (aus dem Windows ADK) sowie ein frisch mit **Ventoy** eingerichteter USB-Stick (`G:\`, Dateisystem `exFAT`)
- **Hardware-Treiber & Käufer-Software:** Entpackte Intel-RST/VMD-Treiber (`IRST_8-9G`, `IRST_10-11G`, `IRST_12-13G`, `IRST_12-15G`, `IRST-Ultra-Series-3`) und die Offline-Installer für `G:\Software_Fuer_Kaeufer\`

### 2. Ausführungsreihenfolge

1. **Ventoy-Konfiguration & Intel-RST/VMD-Treiber auf `G:\` einrichten und prüfen:**
   - `stick\ventoy\ventoy.json` nach `G:\ventoy\ventoy.json` sowie die 5 Treiberordner nach `G:\Treiber_Lenovo_Intel_RST\` kopieren (Details in `docs/LENOVO_INTEL_RST_SETUP.md`).
   - Prüfung:
     ```powershell
     .\scripts\Stage-LenovoRstDrivers.ps1 -StickRoot G:\
     ```
2. **Eingedeutschte & gehärtete `Mine10_x64.iso` bauen (inkl. Defender & Auto-Updates AN, Edge/EdgeUpdate RAUS, WebView2 erhalten):**
   - `Build-Mine10GermanIso.ps1` integriert das `de-DE`-Sprachpaket, WinPE-`de-DE`, `iso\autounattend.xml` (OOBE-Skip) und ruft `Apply-Mine10OfflineHardening.ps1` (Offline-Registry-Tweaks + `SetupComplete.cmd`) auf:
     ```powershell
     .\scripts\Build-Mine10GermanIso.ps1 `
       -SourceIso "D:\Downloads\tiny10\tiny10 x64 23h2.iso" `
       -LanguagePackIso "<Pfad>\Win10_LanguagePack_x64.iso" `
       -FodIso "<Pfad>\Win10_FOD_x64.iso" `
       -OscdimgPath "D:\Downloads\tiny10\oscdimg.exe" `
       -HardeningScriptPath ".\scripts\Apply-Mine10OfflineHardening.ps1" `
       -WorkRoot "D:\Temp_Mine10"
     ```
   - Danach die erzeugte `D:\Temp_Mine10\Mine10_x64.iso` als `G:\Mine10_x64.iso` auf den Stick kopieren.
3. **Software-Sammlung & `LIESMICH` auf `G:\Software_Fuer_Kaeufer\` verifizieren (37/37):**
   - Inhalt von `stick\Software_Fuer_Kaeufer\` (inkl. `LIESMICH_PROGRAMME_ERKLAERT.txt` und `11_Profi_Datenschutz_Hardening\*.cmd` / `*.ps1`) sowie die Installer nach `G:\Software_Fuer_Kaeufer\` kopieren.
   - Verifizierte Open-Source-Targets lassen sich optional automatisch laden (`-DownloadMissing`), anschließend alles exakt 1:1 prüfen:
     ```powershell
     .\scripts\Verify-StickSoftware.ps1 -StickRoot G:\ -DownloadMissing -VerifyHashes
     ```
4. **Abschließende Konsistenzprüfungen (optional, ohne Schreibzugriff):**
   ```powershell
   .\scripts\Apply-Mine10OfflineHardening.ps1 -VerifyOnly
   .\scripts\Build-Mine10GermanIso.ps1 -VerifyOnly -BuildDir D:\Temp_Mine10\build
   ```
