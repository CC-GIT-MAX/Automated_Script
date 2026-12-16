@echo off
chcp 65001 > nul
REM ============================================================
REM  IAR build wrapper (portable across projects)
REM
REM  Reads configuration from .scripts\project.env
REM  Sub-commands:
REM      build    - standard build (default)
REM      clean    - clean intermediate files
REM      rebuild  - full rebuild (alias of build)
REM      make     - incremental make
REM      flash    - build, then flash to chip via flash.bat
REM                 (flash.bat is an independent script; this call
REM                  is skipped silently if flash.bat is not present)
REM
REM  Usage:
REM      build.bat                       (defaults to build)
REM      build.bat build | clean | rebuild | make | flash
REM ============================================================

setlocal

call "%~dp0lib\common.bat"
if errorlevel 1 exit /b 99

set "RC=0"
set "DO_FLASH_AFTER=0"

set "MODE=%~1"
if "%MODE%"=="" set "MODE=build"

REM iarbuild has no "-rebuild" command. Its "-build" already rebuilds and
REM relinks every file, so map the friendly alias onto it.
REM IAR_MODE is set BEFORE the flash branch: the flash chain falls into
REM :SUB_BUILD, and an unset IAR_MODE makes iarbuild run as
REM "iarbuild <project> - FLASH" (error: Unknown command "-").
set "IAR_MODE=%MODE%"
if /i "%MODE%"=="rebuild" set "IAR_MODE=build"

if /i "%MODE%"=="flash" goto :SUB_FLASH
goto :SUB_BUILD

REM ---- Build + Flash chain ----
REM This used to be "call :SUB_BUILD". That is gone on purpose: the build
REM step ends at :DONE, whose "endlocal" would tear down the environment
REM (and with it %RC%) before the flash step could read it. The chain now
REM falls through with a flag instead of calling a subroutine.
:SUB_FLASH
echo ============================================================
echo  Build + Flash chain
echo  Project : %PROJECT_NAME% (%MCU_FAMILY% / %BOARD_NAME%)
echo ============================================================
set "DO_FLASH_AFTER=1"
REM "flash" is this script's own mode name, not an iarbuild command. The build
REM step of the chain has to compile with -build, otherwise iarbuild is
REM invoked as "iarbuild <project> -flash FLASH" and exits with code 31
REM ("Unknown command").
set "IAR_MODE=build"
goto :SUB_BUILD

:SUB_BUILD
REM Resolve absolute project path for iarbuild
set "IAR_PROJECT_PATH=%PROJECT_ROOT%\%IAR_PROJECT_SUBPATH%\%IAR_PROJECT_FILE%"

if not exist "%IAR_PROJECT_PATH%" (
    echo [ERROR] IAR project file not found: %IAR_PROJECT_PATH%
    echo         Check IAR_PROJECT_FILE and IAR_PROJECT_SUBPATH in project.env
    set "RC=3"
    goto :DONE
)

if not exist "%PROJECT_ROOT%\%LOG_DIR%" mkdir "%PROJECT_ROOT%\%LOG_DIR%"

REM ---- Optional: cap the number of parallel compiler jobs ----
REM IAR 9.x drives the build through ninja. On Windows the .rsp command file
REM can still be held when iccarm opens it, which fails the build with
REM "[Su007]: Unable to open the command file". Setting IAR_PARALLEL=1 in
REM project.env.bat trades speed for reliability.
set "IAR_PARALLEL_ARG="
if not "%IAR_PARALLEL%"=="" set "IAR_PARALLEL_ARG=-parallel %IAR_PARALLEL%"

REM ---- Detect a leftover ninja.exe holding the IAR build log ----
REM A failed build can leave ninja.exe running; it holds <config>\.ninja_log
REM exclusively and EVERY later build then dies with "Permission denied".
REM The check is inlined on purpose: "call :label" does not resolve reliably
REM in this file (cmd's label lookup depends on where the label sits in the
REM file), so there is no subroutine here -- only "goto".
set "NINJA_LOG=%PROJECT_ROOT%\%IAR_PROJECT_SUBPATH%\%IAR_CONFIG%\.ninja_log"
set "NINJA_LOCKED=0"
if not exist "%NINJA_LOG%" goto :NINJA_CHECK_DONE
powershell -NoProfile -Command "try{$s=[IO.File]::Open('%NINJA_LOG%','Open','Write','None');$s.Close()}catch{exit 1}" >nul 2>&1
if errorlevel 1 set "NINJA_LOCKED=1"
:NINJA_CHECK_DONE
if "%NINJA_LOCKED%"=="1" goto :NINJA_LOCKED

REM ---- Quality gate: no new warnings, no errors ----
REM Baselines are the counts the tree had before the change; they live in
REM project.env.bat as IAR_WARN_BASELINE / IAR_ERROR_BASELINE.
if "%IAR_WARN_BASELINE%"=="" set "IAR_WARN_BASELINE=0"
if "%IAR_ERROR_BASELINE%"=="" set "IAR_ERROR_BASELINE=0"

REM ASCII-safe timestamp via PowerShell
for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString(\""yyyyMMdd_HHmmss\"")"') do set "TS=%%T"
set "LOG_FILE=%PROJECT_ROOT%\%LOG_DIR%\%MODE%_%TS%.log"

echo ============================================================
echo  IAR Build Script
echo  Project : %PROJECT_NAME% (%MCU_FAMILY% / %BOARD_NAME%)
echo  File    : %IAR_PROJECT_PATH%
echo  Config  : %IAR_CONFIG%
echo  Mode    : %MODE%
echo  Log     : %LOG_FILE%
echo ============================================================

"%IAR_BIN%" "%IAR_PROJECT_PATH%" -%IAR_MODE% %IAR_CONFIG% %IAR_PARALLEL_ARG% > "%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" goto :BUILD_FAILED
goto :GATE_CHECK

REM ---- Gate: the build must not add warnings and must have no errors ----
:GATE_CHECK
if "%MODE%"=="clean" goto :CLEAN_OK
set "LOG_CHECK=%~dp0lib\iar_log_check.ps1"
if not exist "%LOG_CHECK%" goto :GATE_NO_HELPER
powershell -NoProfile -ExecutionPolicy Bypass -File "%LOG_CHECK%" -LogFile "%LOG_FILE%" -WarnBaseline "%IAR_WARN_BASELINE%" -ErrorBaseline "%IAR_ERROR_BASELINE%"
set "GATE_RC=%ERRORLEVEL%"
if "%GATE_RC%"=="1" goto :GATE_FAILED
if "%GATE_RC%"=="2" goto :GATE_CANNOT_VERIFY
if "%GATE_RC%"=="3" goto :GATE_NOT_APPLICABLE
goto :BUILD_OK

REM Nothing was recompiled -- IAR reported the project as already up to date,
REM so the log carries no warning/error totals. The build really did succeed,
REM but the gate was NOT evaluated. Say exactly that instead of claiming the
REM gate passed.
:GATE_NOT_APPLICABLE
echo [OK]  Build succeeded. ^(nothing recompiled -- quality gate not evaluated^)
goto :POST_BUILD

REM The build did work but the log has no totals, so the gate cannot be
REM verified. An unverifiable gate is NOT a passing gate: fail loudly.
:GATE_CANNOT_VERIFY
echo [FAIL] Build finished, but the warning/error gate could not be verified.
echo        The IAR log has no warning/error totals and the build was not a no-op.
echo        See log: %LOG_FILE%
set "RC=5"
goto :POST_BUILD

REM The gate helper is missing, so no gate can run at all. Same reasoning as
REM GATE_CANNOT_VERIFY: an unverifiable gate is not a passing gate.
:GATE_NO_HELPER
echo [FAIL] Missing helper: %LOG_CHECK% -- the warning/error gate could not run.
echo        Restore it with update_scripts.bat --apply, or copy it from the template.
set "RC=5"
goto :POST_BUILD

REM clean does not compile anything, so there is no gate to evaluate.
:CLEAN_OK
echo [OK]  Clean done. ^(no compilation -- quality gate not evaluated^)
goto :POST_BUILD

:BUILD_OK
echo [OK]  Build succeeded.
goto :POST_BUILD

:GATE_FAILED
echo [FAIL] Build finished, but the warning/error gate rejected it.
echo        Fix the new warnings/errors and build again.
echo        See log: %LOG_FILE%
set "RC=5"
goto :POST_BUILD

:BUILD_FAILED
echo [FAIL] Build failed with code %RC%.
echo        See log: %LOG_FILE%
goto :POST_BUILD

REM ---- Every build outcome lands here ----
:POST_BUILD
if "%DO_FLASH_AFTER%"=="1" goto :DO_FLASH
goto :PRUNE_LOGS

:DO_FLASH
if "%RC%"=="0" goto :FLASH_NOW
echo [FAIL] Build failed with %RC%, skipping flash.
goto :PRUNE_LOGS

:FLASH_NOW
echo.
echo ==== Build passed, proceeding to flash ====
echo.
if exist "%~dp0flash.bat" goto :FLASH_RUN
echo [ERROR] flash.bat not found alongside build.bat.
echo         Install it with new_project.bat or update_scripts.bat.
set "RC=4"
goto :PRUNE_LOGS

:FLASH_RUN
call "%~dp0flash.bat"
set "RC=%ERRORLEVEL%"
if "%RC%"=="0" goto :FLASH_OK
echo [FAIL] Flash step failed with code %RC%.
goto :PRUNE_LOGS

:FLASH_OK
echo [OK] Build + Flash succeeded.
goto :PRUNE_LOGS

:NINJA_LOCKED
echo [ERROR] A leftover ninja.exe is holding the IAR build log:
echo         %NINJA_LOG%
echo         A previous failed build left it running. Find and stop it:
echo           tasklist /FI "IMAGENAME eq ninja.exe"
echo           taskkill /IM ninja.exe /F
echo         (check the command line -- only kill the one for THIS project)
set "RC=4"
goto :DONE

:PRUNE_LOGS
if "%KEEP_LOGS%"=="" set "KEEP_LOGS=5"
if exist "%~dp0lib\prune_logs.ps1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lib\prune_logs.ps1" -LogDir "%PROJECT_ROOT%\%LOG_DIR%" -Keep %KEEP_LOGS% -Pattern "*.log"
)
goto :DONE

REM The exit label sits at the very end on purpose: a goto whose target
REM label is ABOVE the goto is not found reliably by cmd (it rewinds the
REM batch file and the rewind can land on the wrong offset). Symptom:
REM "The system cannot find the batch label specified - DONE".
REM Keeping :DONE last makes every goto :DONE a forward jump.
:DONE
endlocal & exit /b %RC%
