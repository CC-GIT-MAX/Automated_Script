@echo off
chcp 65001 > nul
REM ============================================================
REM  J-Link RTT Logger wrapper (portable across projects)
REM
REM  Records the RTT stream of the running board into a file with
REM  SEGGER's JLinkRTTLogger.exe. The RTT Viewer cannot do this from
REM  the command line -- its logging is GUI only -- but the logger
REM  takes a full command line and needs nothing from the firmware
REM  except the SEGGER RTT control block it already has.
REM
REM  Usage (from project root):
REM      .scripts\rtt_logger.bat                  REM 15 s -> logs\rtt_<ts>.log
REM      .scripts\rtt_logger.bat --duration 30
REM      .scripts\rtt_logger.bat --channel 1
REM      .scripts\rtt_logger.bat --out logs\my_run.log
REM      .scripts\rtt_logger.bat --reset          REM attach first, then reset
REM      .scripts\rtt_logger.bat --reset --reset-wait 20
REM
REM  --reset changes the capture order on purpose:
REM    A target reset clears the RTT up buffer, so whatever the
REM    firmware printed before the reset is gone by the time a
REM    logger attaches. "flash, then log" therefore always misses
REM    the power-on banner. With --reset the logger attaches first,
REM    the target is reset and released through J-Link, and the
REM    logger records the start-up burst in full.
REM    The logger and the reset session share the probe for that
REM    moment -- both can hold the same J-Link at the same time.
REM
REM  Recommended chain:
REM      .scripts\flash.bat --verify --no-run   REM download, do not reset
REM      .scripts\rtt_logger.bat --reset        REM attach, reset, record
REM
REM  Exit codes:
REM      0 = data captured
REM      1 = RTT logger binary not found
REM      2 = no RTT control block (target not running / no RTT build)
REM      3 = connected, but no data within the time window
REM      4 = logger created no output file
REM      5 = --reset was requested but the reset failed
REM      6 = --reset was requested but JLink.exe is missing
REM      99 = env loader failed
REM
REM  NOTE: close the RTT Viewer and the IAR debug session before
REM  running this. The probe is shared, not queued.
REM ============================================================

setlocal enabledelayedexpansion

REM Capture script dir before argument parsing (PITFALLS 1)
set "_SCRIPT_DIR=%~dp0"

set "DURATION="
set "CHANNEL="
set "OUT_FILE_ARG="
set "DO_RESET=0"
set "RESET_WAIT="
set "EXIT_CODE=0"

REM ---- Argument parsing ----
REM A "goto :PARSE_ARGS" loop is not used on purpose: a goto whose target
REM label sits ABOVE the goto is not found reliably by cmd (it rewinds the
REM batch file and the rewind can land on the wrong offset). Symptom:
REM "The system cannot find the batch label specified - PARSE_ARGS".
REM The for loop over %* has no backward jump -- see PITFALLS 23.
set "PENDING="
for %%A in (%*) do (
    if defined PENDING (
        REM %%~A drops the quotes the shell put around the value
        set "!PENDING!=%%~A"
        set "PENDING="
    ) else (
        if /i "%%~A"=="--duration" set "PENDING=DURATION"
        if /i "%%~A"=="--channel" set "PENDING=CHANNEL"
        if /i "%%~A"=="--out" set "PENDING=OUT_FILE_ARG"
        if /i "%%~A"=="--reset" set "DO_RESET=1"
        if /i "%%~A"=="--reset-wait" set "PENDING=RESET_WAIT"
    )
)

call "%_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

if "%JLINK_RTT_LOGGER%"=="" goto :LOGGER_MISSING
if "%JLINK_DEVICE%"=="" goto :DEVICE_MISSING
if "%JLINK_IF%"=="" set "JLINK_IF=SWD"
if "%JLINK_SPEED%"=="" set "JLINK_SPEED=4000"
if "%RTT_CHANNEL%"=="" set "RTT_CHANNEL=0"
if "%RTT_LOG_DURATION%"=="" set "RTT_LOG_DURATION=15"
if "%RTT_LOG_DIR%"=="" set "RTT_LOG_DIR=logs"
REM JLINK_SERIAL is OPTIONAL: the S/N of the probe wired to the board when
REM several J-Links are attached to the PC. Without it the logger stops
REM and asks "which emulator?" -- nobody can answer, the capture hangs.
REM Empty = no selection option passed.
set "JLINK_SN_SHOWN=auto"
if not "%JLINK_SERIAL%"=="" set "JLINK_SN_SHOWN=S/N %JLINK_SERIAL%"

if not "%DURATION%"=="" set "RTT_LOG_DURATION=%DURATION%"
if not "%CHANNEL%"=="" set "RTT_CHANNEL=%CHANNEL%"

if not exist "%JLINK_RTT_LOGGER%" (
    echo [ERROR] RTT logger binary not found: %JLINK_RTT_LOGGER%
    echo         Check JLINK_RTT_LOGGER in project.env.
    set "EXIT_CODE=1"
    goto :DONE
)

if "%DO_RESET%"=="1" (
    if "%JLINK_BIN%"=="" goto :JLINK_BIN_MISSING
    if not exist "%JLINK_BIN%" goto :JLINK_BIN_MISSING
)

REM ---- Resolve the output file ----
if not "%OUT_FILE_ARG%"=="" goto :OUT_GIVEN
for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString(\"yyyyMMdd_HHmmss\")"') do set "TS=%%T"
set "OUT_FILE=%PROJECT_ROOT%\%RTT_LOG_DIR%\rtt_%TS%.log"
goto :OUT_READY
:OUT_GIVEN
set "OUT_FILE=%OUT_FILE_ARG%"
:OUT_READY
if exist "%OUT_FILE%" del "%OUT_FILE%" >nul 2>&1

set "RUNNER=%_SCRIPT_DIR%lib\rtt_logger.ps1"
if not exist "%RUNNER%" goto :NO_RUNNER

echo ============================================================
echo  J-Link RTT Logger
echo  Project : %PROJECT_NAME% (%MCU_FAMILY% / %BOARD_NAME%)
echo  Device  : %JLINK_DEVICE%
echo  Probe   : %JLINK_SN_SHOWN%
echo  I/F     : %JLINK_IF% @ %JLINK_SPEED% kHz
echo  Channel : %RTT_CHANNEL%
echo  Capture : %RTT_LOG_DURATION% s
if "%DO_RESET%"=="1" (
    echo  Reset   : yes - attach first, then reset and release the target^)
    if not "%RESET_WAIT%"=="" echo  Wait    : %RESET_WAIT% s for the logger to attach
)
echo  Out     : %OUT_FILE%
echo ============================================================

REM ---- Warn about an undersized RTT up buffer ----
REM The up buffer decides what happens when the target prints faster
REM than the host reads: below 4096 bytes a whole write can be lost.
set "CONF_CHECK=%_SCRIPT_DIR%lib\rtt_conf_check.ps1"
if exist "%CONF_CHECK%" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%CONF_CHECK%" -ProjectRoot "%PROJECT_ROOT%"
)

set "RESET_ARG="
if "%DO_RESET%"=="1" set "RESET_ARG=-Reset -JLinkBin "%JLINK_BIN%""
if not "%RESET_WAIT%"=="" set "RESET_ARG=%RESET_ARG% -ResetWaitSec %RESET_WAIT%"

powershell -NoProfile -ExecutionPolicy Bypass -File "%RUNNER%" -LoggerBin "%JLINK_RTT_LOGGER%" -Device "%JLINK_DEVICE%" -If "%JLINK_IF%" -Speed %JLINK_SPEED% -Channel %RTT_CHANNEL% -OutFile "%OUT_FILE%" -DurationSec %RTT_LOG_DURATION% -SerialNumber "%JLINK_SERIAL%" %RESET_ARG%
set "EXIT_CODE=%ERRORLEVEL%"
goto :DONE

:NO_RUNNER
echo [ERROR] Missing helper: %RUNNER%
echo         Reinstall the scripts with new_project.bat or update_scripts.bat.
set "EXIT_CODE=4"
goto :DONE

:DONE
endlocal & exit /b %EXIT_CODE%

:LOGGER_MISSING
echo [ERROR] JLINK_RTT_LOGGER is empty in project.env.bat.
echo         Example: set "JLINK_RTT_LOGGER=D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe"
endlocal & exit /b 1

:DEVICE_MISSING
echo [ERROR] JLINK_DEVICE is empty in project.env.bat.
echo         Use the exact J-Link device name, e.g. set "JLINK_DEVICE=YTM32B1MD14G0MLHT"
endlocal & exit /b 1

:JLINK_BIN_MISSING
echo [ERROR] --reset needs JLINK_BIN in project.env.bat.
echo         Example: set "JLINK_BIN=D:\IAR_AND_JLINK\JLink\JLink.exe"
endlocal & exit /b 6
