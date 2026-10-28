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

set "MODE=%~1"
if "%MODE%"=="" set "MODE=build"

if /i "%MODE%"=="flash" goto :SUB_FLASH
REM iarbuild has no "-rebuild" command. Its "-build" already rebuilds and
REM relinks every file, so map the friendly alias onto it.
set "IAR_MODE=%MODE%"
if /i "%MODE%"=="rebuild" set "IAR_MODE=build"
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
set "NINJA_LOG=%PROJECT_ROOT%\%IAR_PROJECT_SUBPATH%\%IAR_CONFIG%\.ninja_log"
set "NINJA_LOCKED=0"
if exist "%NINJA_LOG%" call :CHECK_NINJA_LOCK
if "%NINJA_LOCKED%"=="1" goto :NINJA_LOCKED

REM ASCII-safe timestamp via PowerShell
for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString(\"yyyyMMdd_HHmmss\")"') do set "TS=%%T"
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

if %RC% EQU 0 (
    echo [OK]  Build succeeded.
) else (
    echo [FAIL] Build failed with code %RC%.
    echo        See log: %LOG_FILE%
)
call :PRUNE_LOGS
goto :DONE

:SUB_FLASH
echo ============================================================
echo  Build + Flash chain
echo  Project : %PROJECT_NAME% (%MCU_FAMILY% / %BOARD_NAME%)
echo ============================================================
call :SUB_BUILD
if not %RC% EQU 0 (
    echo [FAIL] Build failed with %RC%, skipping flash.
    goto :DONE
)
echo.
echo ==== Build passed, proceeding to flash ====
echo.
if not exist "%~dp0flash.bat" (
    echo [ERROR] flash.bat not found alongside build.bat.
    echo         Install it with new_project.bat or update_scripts.bat.
    set "RC=4"
    goto :DONE
)
call "%~dp0flash.bat"
set "RC=%ERRORLEVEL%"
if %RC% NEQ 0 (
    echo [FAIL] Flash step failed with code %RC%.
) else (
    echo [OK] Build + Flash succeeded.
)

:DONE
endlocal & exit /b %RC%

:NINJA_LOCKED
echo [ERROR] A leftover ninja.exe is holding the IAR build log:
echo         %NINJA_LOG%
echo         A previous failed build left it running. Find and stop it:
echo           tasklist /FI "IMAGENAME eq ninja.exe"
echo           taskkill /IM ninja.exe /F
echo         (check the command line -- only kill the one for THIS project)
set "RC=4"
goto :DONE

:CHECK_NINJA_LOCK
powershell -NoProfile -Command "try{$s=[IO.File]::Open('%NINJA_LOG%','Open','Write','None');$s.Close()}catch{exit 1}" >nul 2>&1
if errorlevel 1 set "NINJA_LOCKED=1"
goto :EOF

:PRUNE_LOGS
if "%KEEP_LOGS%"=="" set "KEEP_LOGS=5"
if exist "%~dp0lib\prune_logs.ps1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lib\prune_logs.ps1" -LogDir "%PROJECT_ROOT%\%LOG_DIR%" -Keep %KEEP_LOGS% -Pattern "*.log"
)
goto :EOF
