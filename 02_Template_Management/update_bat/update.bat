@echo off
chcp 65001 > nul
REM ============================================================
REM  Project-local wrapper to update from template
REM
REM  This wrapper finds the template automatically: it walks up from
REM  this script's own folder until it finds an ancestor that holds
REM  scripts\<repo>\02_Template_Management\update_scripts_bat\update_scripts.bat
REM  -- that ancestor is the workspace root.
REM
REM  No machine-local absolute path is stored in this file, so the very
REM  same copy works in every project and on every machine, no matter
REM  how deep the project sits under the workspace root. Nothing to edit
REM  after new_project.bat copies it in.
REM
REM  Override it per shell with
REM      set TEMPLATE_DIR=path-to-the-folder-holding-update_scripts.bat
REM
REM  Usage (from any working directory):
REM      <project>\.scripts\update [--apply] [--no-backup]
REM ============================================================

set "EXIT_CODE=0"

if not defined TEMPLATE_DIR call :AUTOFIND
if not defined TEMPLATE_DIR (
    echo [ERROR] Could not locate the template folder automatically.
    echo         Looked upward from "%~dp0" for an ancestor holding
    echo         scripts\*\02_Template_Management\update_scripts_bat\update_scripts.bat
    echo         Set TEMPLATE_DIR for this shell, e.g.
    echo             set TEMPLATE_DIR=path-to-the-folder-holding-update_scripts.bat
    set "EXIT_CODE=1"
    goto :DONE
)

if not exist "%TEMPLATE_DIR%\update_scripts.bat" (
    echo [ERROR] Template not found at: %TEMPLATE_DIR%
    echo         Edit TEMPLATE_DIR in this file, or set it in the environment.
    set "EXIT_CODE=1"
    goto :DONE
)

REM Always enter the project root so update_scripts.bat sees %CD% as the
REM project root, no matter where this wrapper was started from (for example
REM Explorer double-click or another working directory).
pushd "%~dp0.." >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Could not enter the project root from "%~dp0..".
    set "EXIT_CODE=1"
    goto :DONE
)
call "%TEMPLATE_DIR%\update_scripts.bat" %*
set "EXIT_CODE=%ERRORLEVEL%"
popd >nul 2>&1
goto :DONE

REM ---- Locate the template by walking up from this script ------------
:AUTOFIND
set "_TPL_DIR="
set "_DIR=%~dp0"
set "_DRV=%~dp0"
set "_DRV=%_DRV:~0,2%"
:AUTOFIND_LOOP
for /d %%R in ("%_DIR%scripts\*") do (
    if not defined _TPL_DIR if exist "%%~fR\02_Template_Management\update_scripts_bat\update_scripts.bat" (
        set "_TPL_DIR=%%~fR\02_Template_Management\update_scripts_bat"
    )
)
if defined _TPL_DIR goto :AUTOFIND_DONE
for %%I in ("%_DIR%..") do set "_PARENT=%%~fI"
if "%_PARENT%"=="%_DRV%\" goto :AUTOFIND_DONE
set "_DIR=%_PARENT%\"
goto :AUTOFIND_LOOP

:AUTOFIND_DONE
if defined _TPL_DIR set "TEMPLATE_DIR=%_TPL_DIR%"
goto :EOF

:DONE
exit /b %EXIT_CODE%
