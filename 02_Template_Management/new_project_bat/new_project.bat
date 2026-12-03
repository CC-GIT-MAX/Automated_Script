@echo off
chcp 65001 > nul
REM ============================================================
REM  Bootstrap a new IAR project for Codex automation
REM
REM  Usage (run from the target project root):
REM      D:\path\to\Automated_Script_Summary\02_Template_Management\new_project_bat\new_project.bat
REM      new_project.bat --private    REM keep .scripts\ and the generated
REM                                    REM AGENTS.md local (never committed)
REM      new_project.bat --force-rtt-stub
REM                                    REM install the rtt\ stub side-car even
REM                                    REM when official SEGGER RTT is found
REM ============================================================

setlocal
set "BOOTSTRAP_DIR=%~dp0"
if "%BOOTSTRAP_DIR:~-1%"=="\" set "BOOTSTRAP_DIR=%BOOTSTRAP_DIR:~0,-1%"
set "REPO_ROOT=%BOOTSTRAP_DIR%\..\.."
set "PROJECT_ROOT=%CD%"
set "SCRIPTS_DIR=%PROJECT_ROOT%\.scripts"
set "EXIT_CODE=0"
set "SYNC_ENV=1"
set "PRIVATE=0"
set "FORCE_STUB=0"

REM ---- Argument parsing (%~dp0 is already cached above) ----
REM A for loop over %* is used instead of a shift/goto loop: a goto whose
REM target label sits ABOVE the goto is not found reliably by cmd.
REM See PITFALLS 23.
for %%A in (%*) do (
    if /i "%%~A"=="--no-sync-env" set "SYNC_ENV=0"
    if /i "%%~A"=="--private" set "PRIVATE=1"
    if /i "%%~A"=="--force-rtt-stub" set "FORCE_STUB=1"
)

set "BUILD_SRC=%REPO_ROOT%\01_Build_Automation\build_bat\build.bat"
set "FIX_SRC=%REPO_ROOT%\01_Build_Automation\fix_build_bat\fix_build.bat"
set "FLASH_SRC=%REPO_ROOT%\01_Build_Automation\flash_bat\flash.bat"
set "RTT_VIEWER_SRC=%REPO_ROOT%\01_Build_Automation\rtt_viewer_bat\rtt_viewer.bat"
set "RTT_LOGGER_SRC=%REPO_ROOT%\01_Build_Automation\rtt_logger_bat\rtt_logger.bat"
set "COMMON_SRC=%REPO_ROOT%\03_Helper_Libraries\common_bat\common.bat"
set "PRUNE_SRC=%REPO_ROOT%\03_Helper_Libraries\prune_logs_ps1\prune_logs.ps1"
set "JLINK_RESULT_SRC=%REPO_ROOT%\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1"
set "JLINK_DEVICE_SRC=%REPO_ROOT%\03_Helper_Libraries\jlink_device_ps1\jlink_device.ps1"
set "JLINK_RUN_SRC=%REPO_ROOT%\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1"
set "IAR_LOG_CHECK_SRC=%REPO_ROOT%\03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1"
set "RTT_LOGGER_PS1_SRC=%REPO_ROOT%\03_Helper_Libraries\rtt_logger_ps1\rtt_logger.ps1"
set "DETECT_SRC=%REPO_ROOT%\03_Helper_Libraries\detect_project_ps1\detect_project.ps1"
set "DAILY_SRC=%REPO_ROOT%\02_Template_Management\daily_report_bat\daily_report.bat"
set "WEEKLY_BAT_SRC=%REPO_ROOT%\02_Template_Management\weekly_report_bat\weekly_report.bat"
set "WEEKLY_PS1_SRC=%REPO_ROOT%\02_Template_Management\weekly_report_bat\weekly_report.ps1"
set "MONTHLY_BAT_SRC=%REPO_ROOT%\02_Template_Management\monthly_report_bat\monthly_report.bat"
set "MONTHLY_PS1_SRC=%REPO_ROOT%\02_Template_Management\monthly_report_bat\monthly_report.ps1"
set "WATCHER_SRC=%REPO_ROOT%\04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1"
set "UPDATE_WRAPPER_SRC=%REPO_ROOT%\02_Template_Management\update_bat\update.bat"
set "ENV_EXAMPLE_SRC=%REPO_ROOT%\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"
set "GENERATE_SRC=%REPO_ROOT%\02_Template_Management\generate_agents_bat\generate_agents.ps1"
set "GENERATE_BAT_SRC=%REPO_ROOT%\02_Template_Management\generate_agents_bat\generate_agents.bat"
set "GENERATE_TPL_SRC=%REPO_ROOT%\02_Template_Management\generate_agents_bat\agents_template.md"
set "GENERATE_PROMPT_SRC=%REPO_ROOT%\02_Template_Management\generate_agents_bat\agents_fill_prompt.md"

set "APP_RTT_LOG_SRC=%REPO_ROOT%\05_Documentation\templates\app_rtt_log.h"
set "RTT_HEADER_SRC=%REPO_ROOT%\05_Documentation\templates\rtt\segger_rtt_stub.h"
set "RTT_STUB_SRC=%REPO_ROOT%\05_Documentation\templates\rtt\segger_rtt_stub.c"
set "RTT_CONFIG_SRC=%REPO_ROOT%\05_Documentation\templates\rtt\rtt_config.h.example"

echo ============================================================
echo  Bootstrap Codex automation into:
echo  %PROJECT_ROOT%
echo ============================================================

for %%F in ("%BUILD_SRC%" "%FIX_SRC%" "%FLASH_SRC%" "%RTT_VIEWER_SRC%" "%RTT_LOGGER_SRC%" "%COMMON_SRC%" "%PRUNE_SRC%" "%JLINK_RESULT_SRC%" "%JLINK_DEVICE_SRC%" "%JLINK_RUN_SRC%" "%IAR_LOG_CHECK_SRC%" "%RTT_LOGGER_PS1_SRC%" "%DETECT_SRC%" "%DAILY_SRC%" "%WEEKLY_BAT_SRC%" "%WEEKLY_PS1_SRC%" "%MONTHLY_BAT_SRC%" "%MONTHLY_PS1_SRC%" "%WATCHER_SRC%" "%UPDATE_WRAPPER_SRC%" "%ENV_EXAMPLE_SRC%" "%GENERATE_BAT_SRC%" "%GENERATE_SRC%" "%GENERATE_TPL_SRC%" "%GENERATE_PROMPT_SRC%") do (
    if not exist "%%~fF" (
        echo [ERROR] Required template file missing: %%~fF
        set "EXIT_CODE=1"
        goto :DONE
    )
)

if exist "%SCRIPTS_DIR%" (
    echo [WARN] .scripts\ already exists. Managed files will be overwritten.
    choice /C YN /M "Continue"
    if errorlevel 2 goto :ABORT
)

if not exist "%SCRIPTS_DIR%" mkdir "%SCRIPTS_DIR%"
if not exist "%SCRIPTS_DIR%\lib" mkdir "%SCRIPTS_DIR%\lib"

echo Copying scripts...
copy /Y "%BUILD_SRC%" "%SCRIPTS_DIR%\build.bat" > nul
copy /Y "%FIX_SRC%" "%SCRIPTS_DIR%\fix_build.bat" > nul
copy /Y "%FLASH_SRC%" "%SCRIPTS_DIR%\flash.bat" > nul
copy /Y "%RTT_VIEWER_SRC%" "%SCRIPTS_DIR%\rtt_viewer.bat" > nul
copy /Y "%RTT_LOGGER_SRC%" "%SCRIPTS_DIR%\rtt_logger.bat" > nul
copy /Y "%COMMON_SRC%" "%SCRIPTS_DIR%\lib\common.bat" > nul
copy /Y "%PRUNE_SRC%" "%SCRIPTS_DIR%\lib\prune_logs.ps1" > nul
copy /Y "%JLINK_RESULT_SRC%" "%SCRIPTS_DIR%\lib\jlink_result.ps1" > nul
copy /Y "%JLINK_DEVICE_SRC%" "%SCRIPTS_DIR%\lib\jlink_device.ps1" > nul
copy /Y "%JLINK_RUN_SRC%" "%SCRIPTS_DIR%\lib\jlink_run.ps1" > nul
copy /Y "%IAR_LOG_CHECK_SRC%" "%SCRIPTS_DIR%\lib\iar_log_check.ps1" > nul
copy /Y "%RTT_LOGGER_PS1_SRC%" "%SCRIPTS_DIR%\lib\rtt_logger.ps1" > nul
copy /Y "%DAILY_SRC%" "%SCRIPTS_DIR%\daily_report.bat" > nul
copy /Y "%WEEKLY_BAT_SRC%" "%SCRIPTS_DIR%\weekly_report.bat" > nul
copy /Y "%WEEKLY_PS1_SRC%" "%SCRIPTS_DIR%\weekly_report.ps1" > nul
copy /Y "%MONTHLY_BAT_SRC%" "%SCRIPTS_DIR%\monthly_report.bat" > nul
copy /Y "%MONTHLY_PS1_SRC%" "%SCRIPTS_DIR%\monthly_report.ps1" > nul
copy /Y "%WATCHER_SRC%" "%SCRIPTS_DIR%\auto_build_watcher.ps1" > nul
copy /Y "%UPDATE_WRAPPER_SRC%" "%SCRIPTS_DIR%\update.bat" > nul
copy /Y "%GENERATE_SRC%" "%SCRIPTS_DIR%\generate_agents.ps1" > nul
copy /Y "%GENERATE_BAT_SRC%" "%SCRIPTS_DIR%\generate_agents.bat" > nul
copy /Y "%GENERATE_TPL_SRC%" "%SCRIPTS_DIR%\agents_template.md" > nul
copy /Y "%GENERATE_PROMPT_SRC%" "%SCRIPTS_DIR%\agents_fill_prompt.md" > nul

if exist "%SCRIPTS_DIR%\project.env.bat" (
    echo [SKIP] Existing .scripts\project.env.bat reused; only derived identity fields are refreshed.
) else (
    copy /Y "%ENV_EXAMPLE_SRC%" "%SCRIPTS_DIR%\project.env.bat" > nul
    echo [OK] Created .scripts\project.env.bat
)

REM ---- Effective project root for tree analysis ----
REM   Default: the directory this script was run from. An existing
REM   project.env.bat may point PROJECT_ROOT elsewhere (the project was
REM   moved, or the scripts live outside the project tree) -- then
REM   analyse that tree instead. The files themselves are still copied
REM   next to this script's target directory.
set "_BOOTSTRAP_ROOT=%PROJECT_ROOT%"
call "%SCRIPTS_DIR%\project.env.bat"
if "%PROJECT_ROOT%"=="" set "PROJECT_ROOT=%_BOOTSTRAP_ROOT%"
if not exist "%PROJECT_ROOT%\" set "PROJECT_ROOT=%_BOOTSTRAP_ROOT%"
set "_TREE_ROOT=%PROJECT_ROOT%"
if not "%_TREE_ROOT%"=="%_BOOTSTRAP_ROOT%" echo [INFO] project.env.bat points PROJECT_ROOT at %_TREE_ROOT%

REM ---- Detect project identity from the project tree ----
if "%SYNC_ENV%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%DETECT_SRC%" -ProjectRoot "%_TREE_ROOT%" -EnvFile "%SCRIPTS_DIR%\project.env.bat"
) else (
    echo [SKIP] Identity detection disabled by --no-sync-env.
)

REM ---- Generate the project AGENTS.md (facts from env + IAR project + tree) ----
powershell -NoProfile -ExecutionPolicy Bypass -File "%GENERATE_SRC%" -ProjectRoot "%_TREE_ROOT%" -EnvFile "%SCRIPTS_DIR%\project.env.bat" -OutputFile "%_TREE_ROOT%\AGENTS.md"

REM ---- RTT side-car (optional, recommended for stub-only projects) ----
REM   The side-car (rtt\segger_rtt_stub.{h,c} + rtt\rtt_config.h + .\app_rtt_log.h)
REM   is a host-build fallback: segger_rtt_stub does NOT implement the SEGGER RTT
REM   protocol, so J-Link RTT Viewer shows nothing until the official
REM   SEGGER_RTT.{h,c} are compiled in.
REM   A project that ALREADY integrates the official SEGGER_RTT.h in a compiled
REM   directory must not get the stub on top of it: that is how one project ended
REM   up with two RTT folders -- rtt\ (stub, unused, git-ignored) next to app\Rtt\
REM   (official, compiled into the image). Official presence is detected by
REM   SEGGER_RTT.h under app\* or inside rtt\ itself. --force-rtt-stub overrides.
set "RTT_DIR=%PROJECT_ROOT%\rtt"
set "RTT_CONFIG_DST=%RTT_DIR%\rtt_config.h"
set "RTT_SIDECAR=0"
set "RTT_OFFICIAL="
for /d %%D in ("%PROJECT_ROOT%\app\*") do if exist "%%~fD\SEGGER_RTT.h" if not defined RTT_OFFICIAL set "RTT_OFFICIAL=%%~fD\SEGGER_RTT.h"
if not defined RTT_OFFICIAL if exist "%RTT_DIR%\SEGGER_RTT.h" set "RTT_OFFICIAL=%RTT_DIR%\SEGGER_RTT.h"

if defined RTT_OFFICIAL if "%FORCE_STUB%"=="0" (
    echo [SKIP] Official SEGGER RTT already integrated: %RTT_OFFICIAL%
    echo        No rtt\ stub side-car and no .\app_rtt_log.h were added.
    echo        Project code can call SEGGER_RTT_printf on channel 0 directly.
    goto :GITIGNORE_BLOCK
)

if exist "%APP_RTT_LOG_SRC%" if exist "%RTT_HEADER_SRC%" if exist "%RTT_STUB_SRC%" if exist "%RTT_CONFIG_SRC%" (
    if not exist "%RTT_DIR%" mkdir "%RTT_DIR%"
    copy /Y "%APP_RTT_LOG_SRC%" "%PROJECT_ROOT%\app_rtt_log.h" > nul
    copy /Y "%RTT_HEADER_SRC%" "%RTT_DIR%\segger_rtt_stub.h" > nul
    copy /Y "%RTT_STUB_SRC%" "%RTT_DIR%\segger_rtt_stub.c" > nul
    set "RTT_SIDECAR=1"
    if not exist "%RTT_CONFIG_DST%" (
        copy /Y "%RTT_CONFIG_SRC%" "%RTT_CONFIG_DST%" > nul
        echo [OK] Copied RTT sidecar to .\rtt\ and .\app_rtt_log.h
    ) else (
        echo [SKIP] Existing .\rtt\rtt_config.h was preserved.
        echo [OK] Refreshed RTT stub + API header ^(rtt_config.h was preserved^).
    )
) else (
    echo [WARN] RTT templates not found under %REPO_ROOT%\05_Documentation\templates -- skipping RTT bootstrap.
)

:GITIGNORE_BLOCK

set "GITIGNORE=%PROJECT_ROOT%\.gitignore"
if not exist "%GITIGNORE%" type nul > "%GITIGNORE%"
findstr /X /C:".scripts/project.env.bat" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo .scripts/project.env.bat>> "%GITIGNORE%"
findstr /X /C:"build_logs/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo build_logs/>> "%GITIGNORE%"
findstr /X /C:"flash_logs/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo flash_logs/>> "%GITIGNORE%"
findstr /X /C:".scripts/reports/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo .scripts/reports/>> "%GITIGNORE%"
findstr /X /C:".scripts/backup/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo .scripts/backup/>> "%GITIGNORE%"
REM   RTT side-car only: when it was not installed there is nothing to ignore,
REM   and a bare rtt/ would hide a real app\Rtt\ on Windows (core.ignorecase).
REM   The leading "/" anchors both rules at the repository root for the same
REM   reason -- an unanchored rtt/ also matched app\Rtt\ and kept the official
REM   SEGGER sources out of the repository.
if "%RTT_SIDECAR%"=="1" (
    findstr /X /C:"/rtt/" "%GITIGNORE%" > nul 2>&1
    if errorlevel 1 echo /rtt/>> "%GITIGNORE%"
    findstr /X /C:"/app_rtt_log.h" "%GITIGNORE%" > nul 2>&1
    if errorlevel 1 echo /app_rtt_log.h>> "%GITIGNORE%"
)
findstr /X /C:"logs/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo logs/>> "%GITIGNORE%"
echo [OK] Runtime output entries are present in .gitignore.

REM ---- Private mode: the scripts and the generated docs stay local ----
REM Personal debug setups are not meant to be shared: nothing this tool
REM installs should ever reach the project repository.
if "%PRIVATE%"=="1" (
    findstr /X /C:".scripts/" "%GITIGNORE%" > nul 2>&1
    if errorlevel 1 echo .scripts/>> "%GITIGNORE%"
    findstr /X /C:"AGENTS.md" "%GITIGNORE%" > nul 2>&1
    if errorlevel 1 echo AGENTS.md>> "%GITIGNORE%"
    echo [OK] Private mode: .scripts\ and the generated AGENTS.md stay local, never committed.
    echo       Run "git rm -r --cached .scripts" once if the scripts were committed before.
)

echo.
echo [DONE] Bootstrap completed.
echo Next steps:
echo   1. Edit .scripts\project.env.bat (identity fields are auto-detected;
echo      still fill JLINK_BIN / JLINK_DEVICE).
echo   2. Run .scripts\build.bat build.
echo   3. Run .scripts\flash.bat to download and run.
echo   4. Open JLinkRTTViewer.exe for live RTT output.
echo   5. See 05_Documentation\operation_guides\README.md in the repository.
goto :DONE

:ABORT
echo Aborted.
set "EXIT_CODE=1"

:DONE
endlocal & exit /b %EXIT_CODE%
