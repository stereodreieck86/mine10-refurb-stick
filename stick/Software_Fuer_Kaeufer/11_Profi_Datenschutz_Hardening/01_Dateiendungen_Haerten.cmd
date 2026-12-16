@echo off
REM ============================================================================
REM 01_Dateiendungen_Haerten.cmd
REM Verknuepft typische Skript-Endungen (.vbs, .vbe, .js, .jse, .wsf, .wsh, .hta)
REM sicher mit notepad.exe (txtfile) statt Windows Script Host / mshta.
REM Zum Rueckgaengigmachen: 01_Undo_Dateiendungen.cmd als Admin ausfuehren.
REM ============================================================================
setlocal EnableExtensions

net session >nul 2>&1
if errorlevel 1 (
    echo [FEHLER] Bitte per Rechtsklick "Als Administrator ausfuehren" starten!
    pause
    exit /b 1
)

echo Haerte gefaehrliche Skript-Dateiendungen auf Notepad (txtfile)...
for %%E in (.vbs .vbe .js .jse .wsf .wsh .hta) do (
    assoc %%E=txtfile
    if errorlevel 1 (
        echo [FEHLER] Konnte Verknuepfung fuer %%E nicht setzen.
        pause
        exit /b 1
    )
)

echo.
echo [OK] Alle 7 Dateiendungen (.vbs .vbe .js .jse .wsf .wsh .hta) oeffnen jetzt in Notepad.
echo Hinweis: Explizite Aufrufe ueber wscript.exe/cscript.exe bleiben davon unberuehrt.
pause
exit /b 0