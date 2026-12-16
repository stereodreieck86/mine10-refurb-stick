@echo off
REM Mine10 Post-Setup Hardening & Cleanup (Alltagstauglich: Defender & Updates AN, Edge RAUS, WebView2 bleibt)

REM 1. Remove Microsoft Edge if present (EdgeWebView stays untouched)
for /d %%D in ("%ProgramFiles(x86)%\Microsoft\Edge\Application\*") do (
    if exist "%%D\Installer\setup.exe" (
        "%%D\Installer\setup.exe" --uninstall --system-level --verbose-logging --force-uninstall >nul 2>&1
    )
)
for /d %%D in ("%ProgramFiles%\Microsoft\Edge\Application\*") do (
    if exist "%%D\Installer\setup.exe" (
        "%%D\Installer\setup.exe" --uninstall --system-level --verbose-logging --force-uninstall >nul 2>&1
    )
)

REM 2. Stop, disable & remove EdgeUpdate services, tasks, folders & shortcuts (never touch EdgeWebView)
sc stop edgeupdate >nul 2>&1
sc config edgeupdate start= disabled >nul 2>&1
sc delete edgeupdate >nul 2>&1
sc stop edgeupdatem >nul 2>&1
sc config edgeupdatem start= disabled >nul 2>&1
sc delete edgeupdatem >nul 2>&1
schtasks /Delete /TN "\MicrosoftEdgeUpdateTaskMachineCore" /F >nul 2>&1
schtasks /Delete /TN "\MicrosoftEdgeUpdateTaskMachineUA" /F >nul 2>&1
schtasks /Delete /TN "\MicrosoftEdgeUpdateBrowserReplacementTask" /F >nul 2>&1
if exist "%ProgramFiles(x86)%\Microsoft\Edge" rd /s /q "%ProgramFiles(x86)%\Microsoft\Edge" >nul 2>&1
if exist "%ProgramFiles(x86)%\Microsoft\EdgeCore" rd /s /q "%ProgramFiles(x86)%\Microsoft\EdgeCore" >nul 2>&1
if exist "%ProgramFiles(x86)%\Microsoft\EdgeUpdate" rd /s /q "%ProgramFiles(x86)%\Microsoft\EdgeUpdate" >nul 2>&1
if exist "%ProgramFiles%\Microsoft\Edge" rd /s /q "%ProgramFiles%\Microsoft\Edge" >nul 2>&1
if exist "%ProgramFiles%\Microsoft\EdgeCore" rd /s /q "%ProgramFiles%\Microsoft\EdgeCore" >nul 2>&1
if exist "%ProgramFiles%\Microsoft\EdgeUpdate" rd /s /q "%ProgramFiles%\Microsoft\EdgeUpdate" >nul 2>&1
if exist "%Public%\Desktop\Microsoft Edge.lnk" del /f /q "%Public%\Desktop\Microsoft Edge.lnk" >nul 2>&1
if exist "%ProgramData%\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk" del /f /q "%ProgramData%\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk" >nul 2>&1

REM 3. Ensure Windows Update services remain active
sc config wuauserv start= demand >nul 2>&1
sc config UsoSvc start= auto >nul 2>&1
sc config BITS start= demand >nul 2>&1

REM 4. Disable Hibernation (saves SSD space) & ensure WSearch disabled
powercfg -h off >nul 2>&1
sc stop WSearch >nul 2>&1
sc config WSearch start= disabled >nul 2>&1

REM 5. Disable Telemetry & Customer Experience Scheduled Tasks
schtasks /Change /TN "\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Application Experience\ProgramDataUpdater" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Application Experience\StartupAppTask" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Autochk\Proxy" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Customer Experience Improvement Program\Consolidator" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Feedback\Siuf\DmClient" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Maps\MapsToastTask" /Disable >nul 2>&1
schtasks /Change /TN "\Microsoft\Windows\Maps\MapsUpdateTask" /Disable >nul 2>&1

REM 6. Block automatic Microsoft Edge reinstallation via Windows Update
reg add "HKLM\SOFTWARE\Policies\Microsoft\EdgeUpdate" /v DoNotUpdateToEdgeWithChromium /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\EdgeUpdate" /v UpdateDefault /t REG_DWORD /d 0 /f >nul 2>&1

exit /b 0
