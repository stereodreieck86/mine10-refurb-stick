@echo off
REM ============================================================================
REM 01_Undo_Dateiendungen.cmd
REM Stellt die Windows-Standardverknuepfungen fuer .vbs, .vbe, .js, .jse,
REM .wsf, .wsh und .hta wieder her.
REM ============================================================================
setlocal EnableExtensions

net session >nul 2>&1
if errorlevel 1 (
    echo [FEHLER] Bitte per Rechtsklick "Als Administrator ausfuehren" starten!
    pause
    exit /b 1
)

echo Stelle Standard-Dateizuordnungen wieder her...
assoc .vbs=VBSFile
assoc .vbe=VBEFile
assoc .js=JSFile
assoc .jse=JSEFile
assoc .wsf=WSFFile
assoc .wsh=WSHFile
assoc .hta=htafile

echo.
echo [OK] Windows-Standardzuordnungen fuer Skript-Endungen wiederhergestellt.
pause
exit /b 0