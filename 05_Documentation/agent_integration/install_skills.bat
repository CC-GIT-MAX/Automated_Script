@echo off
chcp 65001 > nul
REM ============================================================
REM  Distribute the embedded-automation skill to the local agents
REM
REM  Usage (from anywhere):
REM      install_skills.bat                    REM install into the 4 default targets
REM      install_skills.bat --copy            REM copy (the default on this machine)
REM      install_skills.bat --link            REM symlink instead of copy
REM      install_skills.bat --target <dir>    REM one extra target
REM
REM  Targets by default:
REM      Codex        %USERPROFILE%\.codex\skills
REM      MiniMax Code %USERPROFILE%\.minimax\skills
REM      Claude CLI   %CLAUDE_CONFIG_DIR%\skills
REM      Claude Desk  D:\software_download\Claude\desktop-data\.claude\skills
REM
REM  The shared layer %USERPROFILE%\.agents\skills is NOT a target: Codex
REM  scans it too (and so does MiniMax Code's pi runtime), so a skill
REM  copied into both .codex\skills and .agents\skills appears TWICE.
REM
REM  Exit codes:
REM      0 = installed (or already up to date)
REM      1 = at least one target failed or conflicted
REM ============================================================

setlocal

set "_SCRIPT_DIR=%~dp0"
set "MODE=Copy"
set "EXTRA="

:PARSE_ARGS
if "%~1"=="" goto :PARSE_DONE
if /i "%~1"=="--copy" (
    set "MODE=Copy"
    shift
    goto :PARSE_ARGS
)
if /i "%~1"=="--link" (
    set "MODE=Link"
    shift
    goto :PARSE_ARGS
)
if /i "%~1"=="--target" (
    set "EXTRA=%~2"
    shift
    shift
    goto :PARSE_ARGS
)
shift
goto :PARSE_ARGS
:PARSE_DONE

set "HELPER=%_SCRIPT_DIR%install_skills.ps1"
if not exist "%HELPER%" (
    echo [ERROR] Missing helper: %HELPER%
    endlocal & exit /b 1
)

if "%EXTRA%"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Mode %MODE%
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Mode %MODE% -TargetDir "%EXTRA%"
)
set "EXIT_CODE=%ERRORLEVEL%"

endlocal & exit /b %EXIT_CODE%
