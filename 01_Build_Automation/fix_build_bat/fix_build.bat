@echo off
chcp 65001 > nul
REM ============================================================
REM  IAR compile-fix auto loop (portable across projects)
REM
REM  Reads configuration from .scripts\project.env
REM  Usage: .\.scripts\fix_build.bat [max_retry]
REM
REM  Exit codes:
REM      0 = build passed
REM      1 = max_retry exhausted
REM      2 = agent CLI not found
REM      3 = config / path error
REM ============================================================

setlocal enabledelayedexpansion

set "MAX_RETRY=%~1"
if "%MAX_RETRY%"=="" set "MAX_RETRY=5"

call "%~dp0lib\common.bat"
if errorlevel 1 exit /b 99

set "LOG_DIR_ABS=%PROJECT_ROOT%\%LOG_DIR%"

echo ============================================================
echo  Compile-Fix Auto Loop
echo  Project : %PROJECT_NAME% (%MCU_FAMILY%)
echo  Project root : %PROJECT_ROOT%
echo  Max retry    : %MAX_RETRY%
echo ============================================================

set "AGENT_CLI=%~dp0lib\agent_cli.ps1"
if not exist "%AGENT_CLI%" goto :NO_AGENT_HELPER

powershell -NoProfile -ExecutionPolicy Bypass -File "%AGENT_CLI%" -ProjectRoot "%PROJECT_ROOT%" -CheckOnly
if errorlevel 1 goto :NO_AGENT

if not exist "%~dp0build.bat" goto :NO_BUILDBAT

set "ATTEMPT=0"
set "FINAL_RC=1"

REM The retry loop is a "for /l" loop, not a goto loop: a goto whose target
REM label sits ABOVE the goto is not found reliably by cmd (it rewinds the
REM batch file and the rewind can land on the wrong offset).
REM Symptom: "The system cannot find the batch label specified - RETRY_LOOP".
REM See PITFALLS 23.
for /l %%A in (1,1,%MAX_RETRY%) do (
    set /a ATTEMPT=%%A
    echo.
    echo ==== Attempt %%A / %MAX_RETRY% ====

    call "%~dp0build.bat" build
    set "BUILD_RC=!ERRORLEVEL!"

    if !BUILD_RC! EQU 0 (
        REM No parentheses in the text below: a ")" inside a for block
        REM closes the block early and cmd then tries to run the rest
        REM of the line as a command. See PITFALLS 24.
        echo [OK] Build passed after %%A attempts.
        set "FINAL_RC=0"
        goto :DONE
    )

    echo [FAIL] Build failed, invoking agent...

    set "LATEST_LOG="
    for /f "delims=" %%F in ('dir /b /od /a-d "%LOG_DIR_ABS%\build_*.log" 2^>nul') do set "LATEST_LOG=%%F"

    if "!LATEST_LOG!"=="" (
        echo [ERROR] No %LOG_DIR%\build_*.log found.
        set "FINAL_RC=3"
        goto :DONE
    )

    set "LOG_PATH=%LOG_DIR_ABS%\!LATEST_LOG!"
    echo   Log file: !LOG_PATH!
    echo   Calling agent to fix...

    powershell -NoProfile -ExecutionPolicy Bypass -File "%AGENT_CLI%" -ProjectRoot "%PROJECT_ROOT%" -Sandbox workspace-write -Prompt "Read the IAR build log at !LOG_PATH!. Project is %PROJECT_NAME% on MCU %MCU_FAMILY%. Fix the compile errors following AGENTS.md rules. Constraints: do not modify startup_*.s / startup_*.c; do not modify *.icf / *.sct linker scripts; do not modify .ewp / .eww project files; change at most 1 file per cycle; do not commit; print final git diff summary."

    set "AGENT_RC=!ERRORLEVEL!"
    if !AGENT_RC! NEQ 0 echo [WARN] agent returned non-zero exit code !AGENT_RC!, continuing to verify build.

    if %%A GEQ %MAX_RETRY% goto :MAX_RETRY_REACHED
    timeout /t 2 /nobreak >nul
)
goto :MAX_RETRY_REACHED

:NO_AGENT
echo [ERROR] No CLI available for the current agent harness.
echo         Install the active harness CLI [mcode, codex, claude, dsh] or set AGENT_BIN.
echo         See lib\agent_cli.ps1 for the selection rules.
set "FINAL_RC=2"
goto :DONE

:NO_AGENT_HELPER
echo [ERROR] Missing helper: %AGENT_CLI%
echo         Reinstall the scripts with new_project.bat or update_scripts.bat.
set "FINAL_RC=3"
goto :DONE

:NO_BUILDBAT
echo [ERROR] build.bat not found.
set "FINAL_RC=3"
goto :DONE

:MAX_RETRY_REACHED
echo.
echo [FAIL] Max retry %MAX_RETRY% reached. Manual intervention needed.
echo        Last log: !LOG_PATH!
set "FINAL_RC=1"
goto :DONE

:DONE
endlocal
exit /b %FINAL_RC%
