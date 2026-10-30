@echo off
chcp 65001 > nul
REM ============================================================
REM  Project-local wrapper to update from template
REM
REM  This wrapper knows where the template lives on YOUR machine.
REM  The line below is the default location. Override it per shell with
REM      set TEMPLATE_DIR=<folder that holds update_scripts.bat>
REM  or edit that line once.
REM
REM  Usage (from project root):
REM      .scripts\update [--apply] [--no-backup]
REM ============================================================

REM ===== EDIT THIS LINE to point at your template =====
if not defined TEMPLATE_DIR set "TEMPLATE_DIR=D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\update_scripts_bat"
REM =====================================================

set "EXIT_CODE=0"
if exist "%TEMPLATE_DIR%\update_scripts.bat" goto :RUN
echo [ERROR] Template not found at: %TEMPLATE_DIR%
echo         Edit TEMPLATE_DIR in this file, or set it in the environment.
set "EXIT_CODE=1"
goto :DONE

:RUN
call "%TEMPLATE_DIR%\update_scripts.bat" %*
set "EXIT_CODE=%ERRORLEVEL%"

:DONE
exit /b %EXIT_CODE%
