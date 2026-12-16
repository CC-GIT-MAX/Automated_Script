@echo off
chcp 65001 > nul
REM ============================================================
REM  Bootstrap a new project for agent automation
REM
REM  Usage (run from the target project root):
REM      D:\path\to\Automated_Script_Summary\02_Template_Management\new_project_bat\new_project.bat ^
REM          --profile <name[,name...]>
REM          Deploy only the selected profiles and their required scripts.
REM          There is NO default script deployment: without --profile no
REM          scripts are copied (only project.env.bat / agents.imports.txt /
REM          AGENTS.md / optional RTT sidecar scaffolding is prepared).
REM      new_project.bat --list-profiles
REM      new_project.bat --private    REM keep .scripts\ and the generated
REM                                    REM AGENTS.md local (never committed)
REM      new_project.bat --force-rtt-stub
REM                                    REM install the rtt\ stub side-car even
REM                                    REM when official SEGGER RTT is found
REM ============================================================

setlocal enabledelayedexpansion
set "BOOTSTRAP_DIR=%~dp0"
if "%BOOTSTRAP_DIR:~-1%"=="\" set "BOOTSTRAP_DIR=%BOOTSTRAP_DIR:~0,-1%"
set "REPO_ROOT=%BOOTSTRAP_DIR%\..\.."
set "PROJECT_ROOT=%CD%"
set "SCRIPTS_DIR=%PROJECT_ROOT%\.scripts"
set "EXIT_CODE=0"
set "SYNC_ENV=1"
set "PRIVATE=0"
set "FORCE_STUB=0"
set "PROFILES="
set "LIST_PROFILES=0"
set "PENDING="
set "PROFILE_MODE=0"

REM ---- Argument parsing (%~dp0 is already cached above) ----
REM A for loop over %* is used instead of a shift/goto loop: a goto whose
REM target label sits ABOVE the goto is not found reliably by cmd.
REM See PITFALLS 23.
REM Note: cmd's for splits unquoted commas, so "--profile a,b" arrives as
REM two tokens. After the first --profile, non-option tokens are appended
REM to PROFILES; repeated --profile options also append.
for %%A in (%*) do (
    if not "!PENDING!"=="" (
        set "PENDING="
        if "!PROFILES!"=="" (
            set "PROFILES=%%~A"
        ) else (
            set "PROFILES=!PROFILES!,%%~A"
        )
        set "PROFILE_MODE=1"
    ) else (
        set "_TOK=%%~A"
        if /i "%%~A"=="--no-sync-env" set "SYNC_ENV=0"
        if /i "%%~A"=="--private" set "PRIVATE=1"
        if /i "%%~A"=="--force-rtt-stub" set "FORCE_STUB=1"
        if /i "%%~A"=="--list-profiles" set "LIST_PROFILES=1"
        if /i "%%~A"=="--profile" set "PENDING=PROFILE"
        if /i "%%~A"=="--profiles" set "PENDING=PROFILE"
        if "!PROFILE_MODE!"=="1" if not "!_TOK:~0,2!"=="--" (
            if not "!PENDING!"=="PROFILE" (
                if "!PROFILES!"=="" (
                    set "PROFILES=%%~A"
                ) else (
                    set "PROFILES=!PROFILES!,%%~A"
                )
            )
        )
    )
)

set "MANIFEST_FILE=%REPO_ROOT%\script_manifest.json"
set "MANIFEST_TOOL=%REPO_ROOT%\02_Template_Management\script_manifest_tools\manifest_tools.ps1"
set "AGENTS_IMPORTS_SRC=%REPO_ROOT%\05_Documentation\templates\agents.imports.txt"
set "DETECT_SRC=%REPO_ROOT%\03_Helper_Libraries\detect_project_ps1\detect_project.ps1"
set "ENV_EXAMPLE_SRC=%REPO_ROOT%\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"
set "GENERATE_SRC=%REPO_ROOT%\02_Template_Management\generate_agents_bat\generate_agents.ps1"

set "APP_RTT_LOG_SRC=%REPO_ROOT%\05_Documentation\templates\app_rtt_log.h"
set "RTT_HEADER_SRC=%REPO_ROOT%\05_Documentation\templates\rtt\segger_rtt_stub.h"
set "RTT_STUB_SRC=%REPO_ROOT%\05_Documentation\templates\rtt\segger_rtt_stub.c"
set "RTT_CONFIG_SRC=%REPO_ROOT%\05_Documentation\templates\rtt\rtt_config.h.example"

echo ============================================================
echo  Bootstrap agent automation into:
echo  %PROJECT_ROOT%
echo ============================================================

for %%F in ("%MANIFEST_FILE%" "%MANIFEST_TOOL%" "%AGENTS_IMPORTS_SRC%" "%DETECT_SRC%" "%ENV_EXAMPLE_SRC%" "%GENERATE_SRC%") do (
    if not exist "%%~fF" (
        echo [ERROR] Required template file missing: %%~fF
        set "EXIT_CODE=1"
        goto :DONE
    )
)

if "%LIST_PROFILES%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%MANIFEST_TOOL%" -Action ListProfiles -RepoRoot "%REPO_ROOT%"
    if errorlevel 1 set "EXIT_CODE=1"
    goto :DONE
)

if exist "%SCRIPTS_DIR%" (
    echo [WARN] .scripts\ already exists. Managed files will be overwritten.
    choice /C YN /M "Continue"
    if errorlevel 2 goto :ABORT
)

if not exist "%SCRIPTS_DIR%" mkdir "%SCRIPTS_DIR%"
if not exist "%SCRIPTS_DIR%\lib" mkdir "%SCRIPTS_DIR%\lib"

echo Deploying scripts by profile...
if "%PROFILES%"=="" echo [INFO] No --profile specified: no scripts will be deployed.
powershell -NoProfile -ExecutionPolicy Bypass -File "%MANIFEST_TOOL%" -Action Deploy -RepoRoot "%REPO_ROOT%" -ProjectRoot "%PROJECT_ROOT%" -Profiles "%PROFILES%"
if errorlevel 1 goto :DEPLOY_FAILED

if exist "%SCRIPTS_DIR%\project.env.bat" (
    echo [SKIP] Existing .scripts\project.env.bat reused; only derived identity fields are refreshed.
) else (
    copy /Y "%ENV_EXAMPLE_SRC%" "%SCRIPTS_DIR%\project.env.bat" > nul
    echo [OK] Created .scripts\project.env.bat
)

if exist "%SCRIPTS_DIR%\agents.imports.txt" (
    echo [SKIP] Existing .scripts\agents.imports.txt reused.
) else (
    copy /Y "%AGENTS_IMPORTS_SRC%" "%SCRIPTS_DIR%\agents.imports.txt" > nul
    echo [OK] Created .scripts\agents.imports.txt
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

REM   Delayed expansion is switched OFF for this section on purpose:
REM   the whitelist rules below start with "!", and cmd eats an unpaired
REM   "!" while delayed expansion is on (the rest of the script relies on
REM   !VAR!, so this section runs in its own setlocal without expansion).
REM   Do not move these lines out of the setlocal/endlocal pair.
setlocal DisableDelayedExpansion

set "GITIGNORE=%PROJECT_ROOT%\.gitignore"
if not exist "%GITIGNORE%" type nul > "%GITIGNORE%"
findstr /X /C:"build_logs/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo build_logs/>> "%GITIGNORE%"
findstr /X /C:"flash_logs/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo flash_logs/>> "%GITIGNORE%"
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
REM   .scripts\ holds a LOCAL install of the script stack -- the source of
REM   truth is the script repository, so the scripts themselves are not
REM   committed. Only the two project-level manifests travel with the repo:
REM     agents.imports.txt  the shared import list (AGENTS.md generation)
REM     scripts.manifest    which profiles this project installed; update.bat
REM                           syncs by it, so losing it silently falls back
REM                           to the legacy hardcoded script list.
REM   ".scripts/*" also keeps project.env.bat, reports\ and backup\ out of
REM   the repository -- they are machine-local by contract.
REM   The rule shape is identical for both .gitignore styles: "!/.scripts"
REM   re-opens the directory, "/.scripts/*" closes it again, and the two
REM   "!" lines re-open the manifests. Writing ".scripts/" instead would
REM   exclude the manifests as well -- do not use it here.
REM   Each line is added on its own (exact whole-line match), so a project
REM   that already carries part of the block keeps what it has.
if "%PRIVATE%"=="1" goto :GITIGNORE_PRIVATE
findstr /X /C:"!/.scripts" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo !/.scripts>> "%GITIGNORE%"
findstr /X /C:"/.scripts/*" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo /.scripts/*>> "%GITIGNORE%"
findstr /X /C:"!/.scripts/agents.imports.txt" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo !/.scripts/agents.imports.txt>> "%GITIGNORE%"
findstr /X /C:"!/.scripts/scripts.manifest" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo !/.scripts/scripts.manifest>> "%GITIGNORE%"
echo [OK] .scripts\ is local: only agents.imports.txt and scripts.manifest are tracked.
goto :GITIGNORE_DONE

:GITIGNORE_PRIVATE
REM ---- Private mode: the scripts and the generated docs stay local ----
REM Personal debug setups are not meant to be shared: nothing this tool
REM installs should ever reach the project repository.
findstr /X /C:".scripts/" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo .scripts/>> "%GITIGNORE%"
findstr /X /C:"AGENTS.md" "%GITIGNORE%" > nul 2>&1
if errorlevel 1 echo AGENTS.md>> "%GITIGNORE%"
echo [OK] Private mode: .scripts\ and the generated AGENTS.md stay local, never committed.
echo       Run "git rm -r --cached .scripts" once if the scripts were committed before.

:GITIGNORE_DONE

endlocal

echo.
echo [DONE] Bootstrap completed.
echo Next steps:
echo   1. Edit .scripts\project.env.bat if the deployed scripts need it.
if exist "%SCRIPTS_DIR%\scripts.manifest" echo   2. Review .scripts\scripts.manifest for deployed profiles and scripts.
if exist "%SCRIPTS_DIR%\scripts.manifest" echo   3. Run the deployed scripts (for example .scripts\build.bat build).
if not exist "%SCRIPTS_DIR%\scripts.manifest" echo   2. Deploy the scripts later: new_project.bat --profile profile-name
echo   4. See 05_Documentation\operation_guides\README.md in the repository.
goto :DONE

:DEPLOY_FAILED
echo [ERROR] Script deployment failed. See the message above.
set "EXIT_CODE=1"
goto :DONE

:ABORT
echo Aborted.
set "EXIT_CODE=1"

:DONE
endlocal & exit /b %EXIT_CODE%
