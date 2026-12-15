@echo off
chcp 65001 > nul
REM ============================================================
REM  Generate the project root AGENTS.md
REM
REM  Reads:
REM    .scripts\project.env.bat   human-confirmed facts (the AGENTS_* fields)
REM    <IAR_PROJECT_SUBPATH>\<IAR_PROJECT_FILE>   compiler facts
REM    the source tree                                structure facts
REM  Writes:
REM    <project root>\AGENTS.md
REM
REM  Usage (from project root):
REM      .scripts\generate_agents.bat             REM regenerate from config
REM      .scripts\generate_agents.bat --agent     REM ... and let the agent fill
REM                                                REM the code-analysis parts
REM
REM  Exit codes:
REM      0 = generated
REM      1 = bad input / generator failed
REM      99 = env loader failed
REM ============================================================

setlocal

set "_SCRIPT_DIR=%~dp0"

call "%_SCRIPT_DIR%lib\common.bat"
if errorlevel 1 exit /b 99

set "ENV_PATH=%PROJECT_ROOT%\.scripts\project.env.bat"
set "OUT_PATH=%PROJECT_ROOT%\AGENTS.md"
set "PS1=%_SCRIPT_DIR%generate_agents.ps1"

if not exist "%PS1%" (
    echo [ERROR] generate_agents.ps1 not found next to this script.
    echo         Run new_project.bat or update_scripts.bat --apply.
    exit /b 1
)

if /i "%~1"=="--agent" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -ProjectRoot "%PROJECT_ROOT%" -EnvFile "%ENV_PATH%" -OutputFile "%OUT_PATH%" -Agent
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -ProjectRoot "%PROJECT_ROOT%" -EnvFile "%ENV_PATH%" -OutputFile "%OUT_PATH%"
)

exit /b %ERRORLEVEL%
