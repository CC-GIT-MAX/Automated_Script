@echo off
chcp 65001 > nul
REM ============================================================
REM  JLink flash wrapper (portable across projects)
REM
REM  Reads configuration from .scripts\project.env
REM  Does NOT call build.bat -- caller must compile first, to
REM  protect Flash from being written by a stale artifact.
REM
REM  The chip model comes from JLINK_DEVICE in project.env.bat.
REM  JLink is started with stdin redirected from NUL, so it can never
REM  stop and ask the operator to pick a device.
REM
REM  Usage (from project root):
REM      .scripts\flash.bat                 REM flash the latest artifact
REM      .scripts\flash.bat --verify        REM flash + read-back verify
REM      .scripts\flash.bat --no-run        REM download only, do not reset
REM
REM  Exit codes:
REM      0 = flash OK
REM      1 = flash failed (see the JLink log)
REM      2 = verify failed (--verify only)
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

REM A for loop over %* is used instead of a shift/goto loop: a goto whose
REM target label sits ABOVE the goto is not found reliably by cmd.
REM See PITFALLS 23.
for %%A in (%*) do (
    if /i "%%~A"=="--verify" set "VERIFY=1"
    if /i "%%~A"=="--no-run" set "RUN_AFTER=0"
)

call "%_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

REM ---- Per-project required + optional JLINK vars (script-local defaults) ----
if "%JLINK_BIN%"=="" goto :JLINK_BIN_MISSING
if "%JLINK_DEVICE%"=="" goto :JLINK_DEVICE_MISSING
if "%JLINK_IF%"=="" set "JLINK_IF=SWD"
if "%JLINK_SPEED%"=="" set "JLINK_SPEED=4000"
if "%IAR_OUTPUT_EXT%"=="" set "IAR_OUTPUT_EXT=.out"
if "%FLASH_LOG_DIR%"=="" set "FLASH_LOG_DIR=flash_logs"
if "%JLINK_TIMEOUT%"=="" set "JLINK_TIMEOUT=300"
REM JLINK_SERIAL is OPTIONAL. Set it to the S/N of the probe that is
REM wired to the board when several J-Links are attached to the PC:
REM without it the Commander stops and asks "which emulator?" and the
REM empty stdin means nobody can answer -- the run blocks until the
REM timeout (log stays 0 bytes). Empty = no selection option passed.
set "JLINK_SN_SHOWN=auto"
if not "%JLINK_SERIAL%"=="" set "JLINK_SN_SHOWN=S/N %JLINK_SERIAL%"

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

REM ---- The chip model comes from the configuration ----
REM JLINK_DEVICE is handed to J-Link with the documented batch option
REM -device, and the Commander is never asked to pick a device, so no
REM selection dialog can appear.
REM Do NOT export the device list here (ExpDevList): refreshing the
REM J-Link device database makes other J-Link tools (J-Flash, RTT Viewer)
REM re-validate their device and pop a "Device Selection" dialog.
REM If the exact device name needs checking, compare it with J-Link's own
REM device list (optional; no helper script is required at runtime).
set "JLINK_DEVICE_RESOLVED=%JLINK_DEVICE%"
if not exist "%PROJECT_ROOT%\%FLASH_LOG_DIR%" mkdir "%PROJECT_ROOT%\%FLASH_LOG_DIR%"

REM ASCII-safe timestamp (mirrors build.bat pattern)
for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString(\"yyyyMMdd_HHmmss\")"') do set "TS=%%T"
set "LOG_FILE=%PROJECT_ROOT%\%FLASH_LOG_DIR%\flash_%TS%.log"
set "JLINK_SCRIPT=%TEMP%\agent_jlink_%RANDOM%.jlink"

echo ============================================================
echo  JLink Flash Script
echo  Project : %PROJECT_NAME% (%MCU_FAMILY% / %BOARD_NAME%)
echo  Device  : %JLINK_DEVICE_RESOLVED%
echo  Probe   : %JLINK_SN_SHOWN%
echo  I/F     : %JLINK_IF% @ %JLINK_SPEED% kHz
echo  Image   : %FLASH_FILE%
echo  Verify  : %VERIFY%
echo  Run     : %RUN_AFTER%
echo  Log     : %LOG_FILE%
echo ============================================================

REM Build a JLink commander script; never pass interactive dialogs.
REM NOTE: JLink Commander has no "verify" command -- the read-back
REM compare is one of the phases inside "loadfile" (Prepare / Compare /
REM Erase / Program / Verify). A separate "verify" line only produces
REM "Unknown command." and hides the real result.
REM NOTE: the chip is pinned with the -device command line option, not with
REM a "device <name>" command -- that one can open the selection dialog.
> "%JLINK_SCRIPT%" echo ExitOnError 1
>> "%JLINK_SCRIPT%" echo connect
>> "%JLINK_SCRIPT%" echo loadfile "%FLASH_FILE%"
if "%RUN_AFTER%"=="1" >> "%JLINK_SCRIPT%" echo r
>> "%JLINK_SCRIPT%" echo exit

REM The runner starts J-Link with an empty stdin (no question can be
REM answered by a human) and a hard timeout (a dialog or a target that
REM stopped answering SWD can no longer hang the script forever).
set "RUNNER=%_SCRIPT_DIR%lib\jlink_run.ps1"
if not exist "%RUNNER%" goto :NO_RUNNER
powershell -NoProfile -ExecutionPolicy Bypass -File "%RUNNER%" -JLinkBin "%JLINK_BIN%" -Device "%JLINK_DEVICE_RESOLVED%" -If "%JLINK_IF%" -Speed "%JLINK_SPEED%" -Script "%JLINK_SCRIPT%" -LogFile "%LOG_FILE%" -Timeout %JLINK_TIMEOUT% -SerialNumber "%JLINK_SERIAL%"
set "JLINK_RC=%ERRORLEVEL%"

if exist "%JLINK_SCRIPT%" del "%JLINK_SCRIPT%" >nul 2>&1

if "%JLINK_RC%"=="2" goto :JLINK_TIMEOUT
if not "%JLINK_RC%"=="0" goto :JLINK_NONZERO

REM ---- Judge the result from the log (JLink always exits 0) ----
set "RESULT_HELPER=%_SCRIPT_DIR%lib\jlink_result.ps1"
if not exist "%RESULT_HELPER%" goto :NO_RESULT_HELPER
if "%VERIFY%"=="1" goto :ANALYZE_VERIFY
powershell -NoProfile -ExecutionPolicy Bypass -File "%RESULT_HELPER%" -LogFile "%LOG_FILE%" -ConfigDevice "%JLINK_DEVICE%"
set "RES_RC=%ERRORLEVEL%"
goto :ANALYZE_DONE

:ANALYZE_VERIFY
powershell -NoProfile -ExecutionPolicy Bypass -File "%RESULT_HELPER%" -LogFile "%LOG_FILE%" -ConfigDevice "%JLINK_DEVICE%" -RequireVerify
set "RES_RC=%ERRORLEVEL%"
goto :ANALYZE_DONE

:NO_RESULT_HELPER
echo [ERROR] Missing helper: %RESULT_HELPER%
echo         Reinstall the scripts with new_project.bat or update_scripts.bat.
set "EXIT_CODE=3"
goto :DONE

:NO_RUNNER
echo [ERROR] Missing helper: %RUNNER%
echo         Reinstall the scripts with new_project.bat or update_scripts.bat.
set "EXIT_CODE=3"
goto :DONE

:ANALYZE_DONE
if "%RES_RC%"=="0" goto :FLASH_OK
if "%RES_RC%"=="2" goto :VERIFY_FAILED
if "%RES_RC%"=="3" goto :DEVICE_UNPINNED
goto :FLASH_FAILED

:FLASH_OK
echo [OK] Flash succeeded.
if "%VERIFY%"=="1" echo [OK] Verify passed.
call :PRUNE_LOGS
goto :DONE

:FLASH_FAILED
echo [FAIL] Flash failed -- see log: %LOG_FILE%
set "EXIT_CODE=1"
goto :DONE

:VERIFY_FAILED
echo [FAIL] Verify failed -- see log: %LOG_FILE%
set "EXIT_CODE=2"
goto :DONE

:DEVICE_UNPINNED
echo [FAIL] The chip model was not pinned by project.env.bat (JLINK_DEVICE).
echo        Set JLINK_DEVICE to the exact J-Link device name, then re-run.
set "EXIT_CODE=3"
goto :DONE

:JLINK_NONZERO
echo [FAIL] JLink exited with code %JLINK_RC% -- see log: %LOG_FILE%
set "EXIT_CODE=1"
goto :DONE

:JLINK_TIMEOUT
echo [FAIL] J-Link did not finish within %JLINK_TIMEOUT% s -- see log: %LOG_FILE%
set "EXIT_CODE=1"
goto :DONE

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
echo         Use the exact J-Link device name, e.g. set "JLINK_DEVICE=YTM32B1MD14G0MLHT"
endlocal & exit /b 3
