@echo off
chcp 65001 > nul
REM ============================================================
REM  J-Link RTT Viewer launcher
REM
REM  Opens SEGGER's JLinkRTTViewer with the device, interface
REM  and speed taken from project.env.bat, so they do not have
REM  to be re-typed every session.
REM
REM  Usage (from project root):
REM      .scripts\rtt_viewer.bat                   REM open + connect
REM      .scripts\rtt_viewer.bat --no-autoconnect  REM open only
REM
REM  Exit codes:
REM      0 = viewer launched
REM      1 = viewer binary not found
REM      2 = JLINK_RTT_VIEWER not configured
REM      3 = JLINK_DEVICE not configured
REM      99 = env loader failed
REM
REM  NOTE: the target must already be running with the SEGGER
REM  RTT control block in RAM, otherwise the window stays empty.
REM
REM  NOTE: JLINK_DEVICE has to be the EXACT J-Link device name
REM  (e.g. YTM32B1MD14G0MLHT). With a family name such as
REM  YTM32B1MD1 the Viewer cannot pick one and pops a "Device
REM  Selection" dialog that has to be dismissed by hand.
REM ============================================================

setlocal

REM Capture script dir before argument parsing (PITFALLS 1)
set "_SCRIPT_DIR=%~dp0"

set "AUTOCONNECT=1"
set "EXIT_CODE=0"

REM A for loop over %* is used instead of a shift/goto loop: a goto whose
REM target label sits ABOVE the goto is not found reliably by cmd.
REM See PITFALLS 23.
for %%A in (%*) do (
    if /i "%%~A"=="--no-autoconnect" set "AUTOCONNECT=0"
)

call "%_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

if "%JLINK_RTT_VIEWER%"=="" goto :VIEWER_MISSING
if "%JLINK_DEVICE%"=="" goto :DEVICE_MISSING
if "%JLINK_IF%"=="" set "JLINK_IF=SWD"
if "%JLINK_SPEED%"=="" set "JLINK_SPEED=4000"

if not exist "%JLINK_RTT_VIEWER%" (
    echo [ERROR] RTT viewer binary not found: %JLINK_RTT_VIEWER%
    echo         Check JLINK_RTT_VIEWER in project.env.
    set "EXIT_CODE=1"
    goto :DONE
)

REM JLinkRTTViewer lists its interface values in lower case (swd/jtag/fine/usb).
REM Map the upper case names used in project.env.bat onto them.
set "RTT_IF=%JLINK_IF%"
if /i "%RTT_IF%"=="SWD" set "RTT_IF=swd"
if /i "%RTT_IF%"=="JTAG" set "RTT_IF=jtag"
if /i "%RTT_IF%"=="FINE" set "RTT_IF=fine"
if /i "%RTT_IF%"=="USB" set "RTT_IF=usb"

echo ============================================================
echo  J-Link RTT Viewer
echo  Device  : %JLINK_DEVICE%
echo  I/F     : %RTT_IF% @ %JLINK_SPEED% kHz
echo  Viewer  : %JLINK_RTT_VIEWER%
echo  Connect : %AUTOCONNECT%
echo ============================================================

REM Launch through PowerShell Start-Process on purpose. cmd's "start" hands the
REM child the inherited stdout pipe, so any caller that captures output
REM (Codex, CI, pipelines) stays blocked until the viewer window is closed.
REM Start-Process detaches the GUI completely and returns right away.
REM No -WindowStyle Hidden: the RTT window is the interactive output the
REM operator wants to see.
powershell -NoProfile -Command "Start-Process -FilePath '%JLINK_RTT_VIEWER%' -ArgumentList '--device','%JLINK_DEVICE%','--interface','%RTT_IF%','--speed','%JLINK_SPEED%','--autoconnect','%AUTOCONNECT%'"
if errorlevel 1 (
    echo [FAIL] Could not launch the RTT viewer.
    set "EXIT_CODE=1"
    goto :DONE
)

echo [OK] RTT viewer launched.

:DONE
endlocal & exit /b %EXIT_CODE%

:VIEWER_MISSING
echo [ERROR] JLINK_RTT_VIEWER is empty in project.env.bat.
echo         Example: set "JLINK_RTT_VIEWER=D:\IAR_AND_JLINK\JLink\JLinkRTTViewer.exe"
endlocal & exit /b 2

:DEVICE_MISSING
echo [ERROR] JLINK_DEVICE is empty in project.env.bat.
echo         Use the exact J-Link device name, e.g. set "JLINK_DEVICE=YTM32B1MD14G0MLHT"
endlocal & exit /b 3
