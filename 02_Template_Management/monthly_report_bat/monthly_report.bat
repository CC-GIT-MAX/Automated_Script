@echo off
chcp 65001 > nul
REM ============================================================
REM  monthly_report.bat -- generate a monthly report from daily entries
REM
REM  Usage (from project root):
REM      .scripts\monthly_report                          REM this month
REM      .scripts\monthly_report 2026-07                  explicit month (YYYY-MM)
REM      .scripts\monthly_report --from 2026-07-01 --to 2026-07-31   explicit range
REM      .scripts\monthly_report --no-codex               skip Codex, manual template only
REM ============================================================

setlocal enabledelayedexpansion

REM IMPORTANT: cache %~dp0 BEFORE any shift/goto operations
set "_MR_SCRIPT_DIR=%~dp0"

call "%_MR_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

set _MR_ARGS=
REM A for loop over %* is used instead of a shift/goto loop: a goto whose
REM target label sits ABOVE the goto is not found reliably by cmd.
REM See PITFALLS 23.
set "PENDING="
for %%A in (%*) do (
    if defined PENDING (
        REM %%~A drops the quotes the shell put around the value
        if /i "!PENDING!"=="--from" set _MR_ARGS=!_MR_ARGS! -From "%%~A"
        if /i "!PENDING!"=="--to" set _MR_ARGS=!_MR_ARGS! -To "%%~A"
        set "PENDING="
    ) else (
        set "KNOWN=0"
        if /i "%%~A"=="--no-codex" set _MR_ARGS=!_MR_ARGS! -NoCodex & set "KNOWN=1"
        if /i "%%~A"=="--from" set "PENDING=--from" & set "KNOWN=1"
        if /i "%%~A"=="--to" set "PENDING=--to" & set "KNOWN=1"
        REM YYYY-MM month argument
        REM findstr /R has no ^ and $ anchors -- use the word markers
        REM \< and \>. See PITFALLS 25.
        echo %%~A | findstr /R /C:"\<[0-9][0-9][0-9][0-9]-[0-9][0-9]\>" >nul
        if not errorlevel 1 (
            set _MR_ARGS=!_MR_ARGS! -Month "%%~A"
            set "KNOWN=1"
        )
        if "!KNOWN!"=="0" set _MR_ARGS=!_MR_ARGS! %%A
    )
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%_MR_SCRIPT_DIR%monthly_report.ps1" -ProjectRoot "%PROJECT_ROOT%" -ProjectName "%PROJECT_NAME%" -McuFamily "%MCU_FAMILY%" %_MR_ARGS%
endlocal
exit /b %ERRORLEVEL%
