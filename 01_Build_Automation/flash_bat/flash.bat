@echo off
chcp 65001 > nul
REM ============================================================
REM  JLink flash wrapper (portable across projects)
REM
REM  Reads configuration from .scripts\project.env
REM  Does NOT call build.bat -- caller must compile first, to
REM  protect Flash from being written by a stale artifact.
REM
REM  Usage (from project root):
REM      .scripts\flash.bat                 REM flash the latest artifact
REM      .scripts\flash.bat --verify        REM flash + verify
REM      .scripts\flash.bat --no-run        REM download only, do not reset
REM
REM  Exit codes:
REM      0 = flash OK
REM      1 = flash failed (JLink returned non-zero)
REM      2 = flash artifact mismatch / verify mismatch
REM      3 = config / path error
REM      4 = JLink binary not found
REM      99 = env loader failed
REM ============================================================

setlocal

REM Capture script dir before argument parsing (PITFALLS 1)
set "_SCRIPT_DIR=%~dp0"

set "VERIFY=0"
set "RUN_AFTER=1"
set "EXIT_CODE=0"

:PARSE_ARGS
if "%~1"=="" goto :PARSE_DONE
if /i "%~1"=="--verify" set "VERIFY=1"
if /i "%~1"=="--no-run" set "RUN_AFTER=0"
shift
goto :PARSE_ARGS
:PARSE_DONE

call "%_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

REM ---- Per-project required + optional JLINK vars (script-local defaults) ----
if "%JLINK_BIN%"=="" goto :JLINK_BIN_MISSING
if "%JLINK_DEVICE%"=="" goto :JLINK_DEVICE_MISSING
if "%JLINK_IF%"=="" set "JLINK_IF=SWD"
if "%JLINK_SPEED%"=="" set "JLINK_SPEED=4000"
if "%IAR_OUTPUT_EXT%"=="" set "IAR_OUTPUT_EXT=.out"
if "%FLASH_LOG_DIR%"=="" set "FLASH_LOG_DIR=flash_logs"

REM ---- Resolve the flash artifact ----
set "FLASH_FILE="
if not "%JLINK_FLASH_FILE%"=="" (
    set "FLASH_FILE=%PROJECT_ROOT%\%JLINK_FLASH_FILE%"
) else (
    set "FLASH_FILE=%PROJECT_ROOT%\%IAR_PROJECT_SUBPATH%\%IAR_CONFIG%\Exe\%PROJECT_NAME%%IAR_OUTPUT_EXT%"
)
if not exist "%FLASH_FILE%" (
    echo [ERROR] Flash artifact not found: %FLASH_FILE%
    echo         Either run build.bat build first, or set JLINK_FLASH_FILE explicitly.
    set "EXIT_CODE=3"
    goto :DONE
)

REM ---- Validate JLink binary ----
if not exist "%JLINK_BIN%" (
    echo [ERROR] JLink binary not found: %JLINK_BIN%
    echo         Check JLINK_BIN in project.env.
    set "EXIT_CODE=4"
    goto :DONE
)

if not exist "%PROJECT_ROOT%\%FLASH_LOG_DIR%" mkdir "%PROJECT_ROOT%\%FLASH_LOG_DIR%"

REM ASCII-safe timestamp (mirrors build.bat pattern)
for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString(\"yyyyMMdd_HHmmss\")"') do set "TS=%%T"
set "LOG_FILE=%PROJECT_ROOT%\%FLASH_LOG_DIR%\flash_%TS%.log"
set "JLINK_SCRIPT=%TEMP%\codex_jlink_%RANDOM%.jlink"

echo ============================================================
echo  JLink Flash Script
echo  Project : %PROJECT_NAME% (%MCU_FAMILY% / %BOARD_NAME%)
echo  Device  : %JLINK_DEVICE%
echo  I/F     : %JLINK_IF% @ %JLINK_SPEED% kHz
echo  Image   : %FLASH_FILE%
echo  Verify  : %VERIFY%
echo  Run     : %RUN_AFTER%
echo  Log     : %LOG_FILE%
echo ============================================================

REM Build a JLink commander script; never pass interactive dialogs.
> "%JLINK_SCRIPT%" echo connect
>> "%JLINK_SCRIPT%" echo loadfile "%FLASH_FILE%"
if "%VERIFY%"=="1" >> "%JLINK_SCRIPT%" echo verify
if "%RUN_AFTER%"=="1" >> "%JLINK_SCRIPT%" echo r
>> "%JLINK_SCRIPT%" echo exit

"%JLINK_BIN%" -device %JLINK_DEVICE% -if %JLINK_IF% -speed %JLINK_SPEED% -autoconnect 1 -CommanderScript "%JLINK_SCRIPT%" > "%LOG_FILE%" 2>&1
set "JLINK_RC=%ERRORLEVEL%"

if exist "%JLINK_SCRIPT%" del "%JLINK_SCRIPT%" >nul 2>&1

if %JLINK_RC% NEQ 0 (
    echo [FAIL] Flash failed with JLink exit code %JLINK_RC%.
    echo        See log: %LOG_FILE%
    set "EXIT_CODE=1"
    goto :DONE
)

if "%VERIFY%"=="1" findstr /C:"Verification successful" "%LOG_FILE%" >nul 2>&1
if "%VERIFY%"=="1" if errorlevel 1 (
    echo [FAIL] JLink reported exit 0 but the log does not contain "Verification successful".
    echo        Treating this as a verify failure -- inspect: %LOG_FILE%
    set "EXIT_CODE=2"
    goto :DONE
)

echo [OK] Flash succeeded.
if "%VERIFY%"=="1" echo [OK] Verify passed.
call :PRUNE_LOGS

:DONE
endlocal & exit /b %EXIT_CODE%

:PRUNE_LOGS
if "%KEEP_LOGS%"=="" set "KEEP_LOGS=5"
if exist "%~dp0lib\prune_logs.ps1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lib\prune_logs.ps1" -LogDir "%PROJECT_ROOT%\%FLASH_LOG_DIR%" -Keep %KEEP_LOGS% -Pattern "flash_*.log"
)
goto :EOF

:JLINK_BIN_MISSING
echo [ERROR] JLINK_BIN is empty in project.env.bat.
echo         Example: set "JLINK_BIN=D:\IAR_AND_JLINK\JLink_Vxxx\JLink.exe"
endlocal & exit /b 3

:JLINK_DEVICE_MISSING
echo [ERROR] JLINK_DEVICE is empty in project.env.bat.
echo         Example: set "JLINK_DEVICE=YTM32B1MD1"
endlocal & exit /b 3
