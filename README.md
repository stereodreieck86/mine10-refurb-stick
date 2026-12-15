# Win10 Mine10 Stick Repository

Reproduzierbare Skripte, Konfigurationsdateien und Dokumentationen für den Windows-10-LTSC-2021-/Mine10-Ventoy-Installationsstick (`G:\`) inkl. deutscher Lokalisierung, automatischem OOBE-Skip, Privacy-/Performance-Hardening und Intel-RST/VMD-Treiber-Vorbereitung.

> **Wichtiger Hinweis:** Dieses Repository enthält **ausschließlich** Text-, Konfigurations- und Skriptdateien (`*.ps1`, `*.cmd`, `*.xml`, `*.json`, `*.md`, `*.txt`). Alle Binärdateien, ISOs, WIMs, Treiber-Binaries und Installer werden über `.gitignore` strikt ausgeschlossen.

## Struktur

- `stick/Software_Fuer_Kaeufer/` – Käufer-Dokumentation (`LIESMICH_PROGRAMME_ERKLAERT.txt`)
- `stick/ventoy/` – Ventoy-Bootmenü-Konfiguration (`ventoy.json`)
- `stick/Treiber_Lenovo_Intel_RST/` – Lizenz- und Übersichtsdateien zum Intel-RST/VMD-Treiberpaket
- `iso/` – Unattend-Konfiguration (`autounattend.xml`) und `$OEM$`-Post-Setup-Skripte (`SetupComplete.cmd`)
- `scripts/` – PowerShell-Automatisierungs- und Prüfskripte
- `docs/` – Aufbau- und Einrichtungsanleitungen
