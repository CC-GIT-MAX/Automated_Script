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
REM
REM  Exit codes:
REM      0 = data captured
REM      1 = RTT logger binary not found
REM      2 = no RTT control block (target not running / no RTT build)
REM      3 = connected, but no data within the time window
REM      4 = logger created no output file
REM      99 = env loader failed
REM
REM  NOTE: one J-Link probe serves one client at a time. Close the
REM  RTT Viewer and the IAR debug session before running this.
REM ============================================================

setlocal enabledelayedexpansion

REM Capture script dir before argument parsing (PITFALLS 1)
set "_SCRIPT_DIR=%~dp0"

set "DURATION="
set "CHANNEL="
set "OUT_FILE_ARG="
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

if not "%DURATION%"=="" set "RTT_LOG_DURATION=%DURATION%"
if not "%CHANNEL%"=="" set "RTT_CHANNEL=%CHANNEL%"

if not exist "%JLINK_RTT_LOGGER%" (
    echo [ERROR] RTT logger binary not found: %JLINK_RTT_LOGGER%
    echo         Check JLINK_RTT_LOGGER in project.env.
    set "EXIT_CODE=1"
    goto :DONE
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
echo  I/F     : %JLINK_IF% @ %JLINK_SPEED% kHz
echo  Channel : %RTT_CHANNEL%
echo  Capture : %RTT_LOG_DURATION% s
echo  Out     : %OUT_FILE%
echo ============================================================

powershell -NoProfile -ExecutionPolicy Bypass -File "%RUNNER%" -LoggerBin "%JLINK_RTT_LOGGER%" -Device "%JLINK_DEVICE%" -If "%JLINK_IF%" -Speed %JLINK_SPEED% -Channel %RTT_CHANNEL% -OutFile "%OUT_FILE%" -DurationSec %RTT_LOG_DURATION%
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
