@echo off
chcp 65001 > nul
REM ==========================================================
REM  dslogic.bat -- entry point for the DSLogic capture / decode tool
REM
REM  Usage:
REM      .scripts\dslogic.bat devices
REM      .scripts\dslogic.bat capture --channels 0 --rate 1M --duration 0.1 --out out\cap
REM      .scripts\dslogic.bat info --file out\cap.info.json
REM      .scripts\dslogic.bat decoders
REM      .scripts\dslogic.bat decode --file out\cap.vcd --protocol spi --bind clk=CH0
REM      .scripts\dslogic.bat selftest
REM
REM  The Python interpreter and sigrok-cli come from project.env.bat:
REM      DSLOGIC_PYTHON  full path of an interpreter that can import pydsview
REM      DSLOGIC_SIGROK  full path of sigrok-cli.exe (optional, PATH is used
REM                      when it is empty)
REM
REM  project.env.bat is called directly instead of through lib\common.bat:
REM  common.bat hard-requires the IAR toolchain slots and exits 99 on a
REM  project that has no IAR build, but this tool is instrument tooling
REM  and must work in any project.
REM
REM  Exit code: the tool exit code is passed through unchanged.
REM  96 = dslogic_tool.py missing, 97 = DSLOGIC_PYTHON unusable,
REM  98 = project.env.bat missing.
REM ==========================================================

setlocal

set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"

set "ENV_FILE=%SCRIPT_DIR%\project.env.bat"
if not exist "%ENV_FILE%" goto :NO_ENV
call "%ENV_FILE%"

if "%DSLOGIC_PYTHON%"=="" goto :NO_PYTHON
if not exist "%DSLOGIC_PYTHON%" goto :NO_PYTHON

set "TOOL_PY=%SCRIPT_DIR%\lib\dslogic_tool.py"
if not exist "%TOOL_PY%" goto :NO_TOOL

REM   Run the tool and pass its exit code straight through.
"%DSLOGIC_PYTHON%" "%TOOL_PY%" %*
exit /b %ERRORLEVEL%

:NO_ENV
echo [ERROR] project.env.bat not found at %ENV_FILE%
echo         Add a DSLOGIC_PYTHON slot to it, or set the variable in the shell.
exit /b 98

:NO_PYTHON
echo [ERROR] DSLOGIC_PYTHON is not set or does not exist.
echo         Point it at an interpreter that can import pydsview:
echo             pip install pydsview
exit /b 97

:NO_TOOL
echo [ERROR] dslogic_tool.py not found at %TOOL_PY%
echo         Deploy it with the dslogic profile (see SCRIPT_LIBRARY.md).
exit /b 96
