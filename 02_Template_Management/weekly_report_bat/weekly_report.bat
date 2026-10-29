@echo off
chcp 65001 > nul
REM ============================================================
REM  weekly_report.bat -- generate a weekly report from daily entries
REM
REM  Usage (from project root):
REM      .scripts\weekly_report                              REM this week (Mon-Sun)
REM      .scripts\weekly_report --from 2026-07-06 --to 2026-07-12   explicit range
REM      .scripts\weekly_report --no-codex                   skip Codex, manual template only
REM ============================================================

setlocal enabledelayedexpansion

REM IMPORTANT: cache %~dp0 BEFORE any shift/goto operations
set "_WR_SCRIPT_DIR=%~dp0"

call "%_WR_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

set _WR_ARGS=
REM A for loop over %* is used instead of a shift/goto loop: a goto whose
REM target label sits ABOVE the goto is not found reliably by cmd.
REM See PITFALLS 23.
set "PENDING="
for %%A in (%*) do (
    if defined PENDING (
        REM %%~A drops the quotes the shell put around the value
        if /i "!PENDING!"=="--from" set _WR_ARGS=!_WR_ARGS! -From "%%~A"
        if /i "!PENDING!"=="--to" set _WR_ARGS=!_WR_ARGS! -To "%%~A"
        set "PENDING="
    ) else (
        set "KNOWN=0"
        if /i "%%~A"=="--no-codex" set _WR_ARGS=!_WR_ARGS! -NoCodex & set "KNOWN=1"
        if /i "%%~A"=="--from" set "PENDING=--from" & set "KNOWN=1"
        if /i "%%~A"=="--to" set "PENDING=--to" & set "KNOWN=1"
        if "!KNOWN!"=="0" set _WR_ARGS=!_WR_ARGS! %%A
    )
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%_WR_SCRIPT_DIR%weekly_report.ps1" -ProjectRoot "%PROJECT_ROOT%" -ProjectName "%PROJECT_NAME%" -McuFamily "%MCU_FAMILY%" %_WR_ARGS%
endlocal
exit /b %ERRORLEVEL%
