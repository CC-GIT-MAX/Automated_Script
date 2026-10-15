@echo off
chcp 65001 > nul
REM ============================================================
REM  IAR build wrapper (portable across projects)
REM
REM  Reads configuration from .scripts\project.env
REM  Sub-commands:
REM      build    - standard build (default)
REM      clean    - clean intermediate files
REM      rebuild  - clean + build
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

"%IAR_BIN%" "%IAR_PROJECT_PATH%" -%MODE% %IAR_CONFIG% > "%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"

if %RC% EQU 0 (
    echo [OK]  Build succeeded.
) else (
    echo [FAIL] Build failed with code %RC%.
    echo        See log: %LOG_FILE%
)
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