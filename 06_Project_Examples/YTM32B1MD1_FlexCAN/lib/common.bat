@echo off
REM ============================================================
REM  Common helpers for all projects
REM  Source this from build.bat / fix_build.bat
REM
REM  Usage:
REM      call "%~dp0lib\common.bat"
REM ============================================================

if "%PROJECT_ENV_LOADED%"=="1" goto :EOF

set "SCRIPT_DIR=%~dp0"
REM PROJECT_ROOT defaults to the parent of .scripts\ (this file lives in
REM <project>\.scripts\lib\). project.env.bat may override it -- set
REM PROJECT_ROOT=... there when the project was moved, or when the scripts
REM live outside the project tree.
pushd "%SCRIPT_DIR%..\.." >nul 2>&1
set "_DEFAULT_PROJECT_ROOT=%CD%"
popd >nul 2>&1
set "PROJECT_ROOT=%_DEFAULT_PROJECT_ROOT%"

REM The .bat extension is REQUIRED on the env file. Without it,
REM cmd treats it as data, not a script, and the set statements
REM never run. See project.env.bat.example for the format.
set "ENV_FILE=%PROJECT_ROOT%\.scripts\project.env.bat"

if not exist "%ENV_FILE%" (
    echo [ERROR] project.env.bat not found at %ENV_FILE%
    echo         Run new_project.bat first to bootstrap a new project.
    exit /b 99
)

call "%ENV_FILE%"

REM The env file may have set PROJECT_ROOT. Keep it only if it is non-empty
REM and points at a real directory, otherwise fall back to the auto-detected
REM one. (The template ships an empty PROJECT_ROOT, so the empty case is
REM the normal path -- it must fall back, not stay empty.)
if "%PROJECT_ROOT%"=="" set "PROJECT_ROOT=%_DEFAULT_PROJECT_ROOT%"
if not exist "%PROJECT_ROOT%\" set "PROJECT_ROOT=%_DEFAULT_PROJECT_ROOT%"

if "%IAR_BIN%"=="" goto :ENV_MISSING
if "%IAR_PROJECT_FILE%"=="" goto :ENV_MISSING
if "%IAR_CONFIG%"=="" goto :ENV_MISSING

if not "%LOG_DIR%"=="" goto :ENV_LOGDIR_OK
set "LOG_DIR=build_logs"
:ENV_LOGDIR_OK

REM How many build/flash log files to keep. 0 = keep all.
if "%KEEP_LOGS%"=="" set "KEEP_LOGS=5"

if "%PROJECT_NAME%"=="" set "PROJECT_NAME=%IAR_PROJECT_FILE%"

if "%MCU_FAMILY%"=="" set "MCU_FAMILY=UNSPECIFIED"
if "%BOARD_NAME%"=="" set "BOARD_NAME=UNSPECIFIED"

set "PROJECT_ENV_LOADED=1"
goto :EOF

:ENV_MISSING
echo [ERROR] project.env.bat is missing required variables.
echo         Required: IAR_BIN, IAR_PROJECT_FILE, IAR_CONFIG
echo         See project.env.bat.example for full list.
exit /b 99


