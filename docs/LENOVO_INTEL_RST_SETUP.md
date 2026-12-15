# Ventoy-Boot & Lenovo Intel RST / VMD Treiber-Anleitung

## 1. Ventoy-Konfiguration (`ventoy/ventoy.json`)

Auf dem USB-Stick liegt unter `ventoy\ventoy.json`:

- `VTOY_DEFAULT_IMAGE`: `"/Mine10_x64.iso"`
- `VTOY_MENU_TIMEOUT`: `"3"` (3 Sekunden Countdown bis zum automatischen Boot von `Mine10_x64.iso`)

Hinweis: Bei Bedarf (z. B. BIOS-Bootauswahl) sofort am Lenovo-Laptop **F12** (bzw. **Fn+F12** oder **Novo-Button**) drücken, um den Ventoy-USB-Stick als UEFI-Bootmedium auszuwählen.

## 2. Intel RST / VMD Speichercontroller (Lenovo Laptops)

Falls das Windows-10-Setup auf einem modernen Lenovo-Gerät (Intel 10./11./12./13./14./15. Gen oder Core Ultra) beim Partitionierungsdialog **"Es wurden keine Laufwerke gefunden"** bzw. **"No device drivers were found"** meldet, fehlt der Intel-VMD-/RST-Treiber im WinPE-Setup.

### Passende Treiberordner auf dem Stick (`G:\Treiber_Lenovo_Intel_RST\`)

| Ordner | Intel-Plattform / CPU-Generation | Relevante INF-Dateien |
| :--- | :--- | :--- |
| `IRST_8-9G` | Intel 8. & 9. Gen | `iaAHCIC.inf`, `iaStorAC.inf` |
| `IRST_10-11G` | Intel 10. & 11. Gen | `iaAHCIC.inf`, `iaStorAC.inf` |
| `IRST_12-13G` | Intel 12. & 13. Gen | `iaAHCIC.inf`, `iaStorAC.inf` |
| `IRST_12-15G` | Intel 12. bis 15. Gen (VMD) | `iaStorVD.inf` |
| `IRST-Ultra-Series-3` | Intel Core Ultra Series 3 | `iaStorVD21.inf` |

### Vorgehen im Windows-Setup

1. Im Dialog *"Wo möchten Sie Windows installieren?"* auf **Treiber laden** klicken.
2. Auf **Durchsuchen** klicken und zum USB-Stick -> `Treiber_Lenovo_Intel_RST` -> den zur CPU-Generation passenden Unterordner navigieren.
3. Den angezeigten *Intel RST VMD Controller*-Treiber auswählen und **Weiter** klicken.
4. Danach erscheint die interne NVMe-SSD zur Partitionierung und Installation.

## 3. Verifizierung auf dem Stick

```powershell
.\scripts\Stage-LenovoRstDrivers.ps1 -StickRoot G:\
```
