@echo off
chcp 65001 > nul
REM ============================================================
REM  Update project scripts from the shared template
REM
REM  Usage (run from the project root):
REM      C:\path\to\template\update_scripts.bat [--apply] [--no-backup]
REM
REM  Safety rules:
REM    - NEVER overwrite project.env.bat
REM    - NEVER delete scripts that exist in .scripts/ but not in template/
REM    - Always back up before overwriting
REM    - Dry-run by default; --apply to actually copy
REM ============================================================

setlocal enabledelayedexpansion

set "TEMPLATE_DIR=%~dp0"
if "%TEMPLATE_DIR:~-1%"=="\" set "TEMPLATE_DIR=%TEMPLATE_DIR:~0,-1%"
set "COMPARE_SCRIPT=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1"
set "TMP_RESULT=%TEMP%\agent_update_result_%RANDOM%.txt"
set "PROJECT_ROOT=%CD%"
set "SCRIPTS_DIR=%PROJECT_ROOT%\.scripts"

REM ---- Define the explicit file list before validating paths ----
set "FILE_BUILD_SRC=%TEMPLATE_DIR%\..\..\01_Build_Automation\build_bat\build.bat"
set "FILE_BUILD_DST=%SCRIPTS_DIR%\build.bat"
set "FILE_FLASH_SRC=%TEMPLATE_DIR%\..\..\01_Build_Automation\flash_bat\flash.bat"
set "FILE_FLASH_DST=%SCRIPTS_DIR%\flash.bat"
set "FILE_RTTLOGGER_SRC=%TEMPLATE_DIR%\..\..\01_Build_Automation\rtt_logger_bat\rtt_logger.bat"
set "FILE_RTTLOGGER_DST=%SCRIPTS_DIR%\rtt_logger.bat"
set "FILE_RTTLOGGER_PS1_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\rtt_logger_ps1\rtt_logger.ps1"
set "FILE_RTTLOGGER_PS1_DST=%SCRIPTS_DIR%\lib\rtt_logger.ps1"
set "FILE_RTT_CONF_CHECK_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\rtt_conf_check_ps1\rtt_conf_check.ps1"
set "FILE_RTT_CONF_CHECK_DST=%SCRIPTS_DIR%\lib\rtt_conf_check.ps1"
set "FILE_AGENT_CLI_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\agent_cli_ps1\agent_cli.ps1"
set "FILE_AGENT_CLI_DST=%SCRIPTS_DIR%\lib\agent_cli.ps1"
set "FILE_GENAGENTS_SRC=%TEMPLATE_DIR%\..\generate_agents_bat\generate_agents.bat"
set "FILE_GENAGENTS_DST=%SCRIPTS_DIR%\generate_agents.bat"
set "FILE_GENAGENTS_PS1_SRC=%TEMPLATE_DIR%\..\generate_agents_bat\generate_agents.ps1"
set "FILE_GENAGENTS_PS1_DST=%SCRIPTS_DIR%\generate_agents.ps1"
set "FILE_GENAGENTS_TPL_SRC=%TEMPLATE_DIR%\..\generate_agents_bat\agents_template.md"
set "FILE_GENAGENTS_TPL_DST=%SCRIPTS_DIR%\agents_template.md"
set "FILE_GENAGENTS_PROMPT_SRC=%TEMPLATE_DIR%\..\generate_agents_bat\agents_fill_prompt.md"
set "FILE_GENAGENTS_PROMPT_DST=%SCRIPTS_DIR%\agents_fill_prompt.md"
set "FILE_FIX_SRC=%TEMPLATE_DIR%\..\..\01_Build_Automation\fix_build_bat\fix_build.bat"
set "FILE_FIX_DST=%SCRIPTS_DIR%\fix_build.bat"
set "FILE_COMMON_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\common_bat\common.bat"
set "FILE_COMMON_DST=%SCRIPTS_DIR%\lib\common.bat"
set "FILE_PRUNE_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\prune_logs_ps1\prune_logs.ps1"
set "FILE_PRUNE_DST=%SCRIPTS_DIR%\lib\prune_logs.ps1"
set "FILE_JLINK_RESULT_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1"
set "FILE_JLINK_RESULT_DST=%SCRIPTS_DIR%\lib\jlink_result.ps1"
set "FILE_JLINK_RUN_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1"
set "FILE_JLINK_RUN_DST=%SCRIPTS_DIR%\lib\jlink_run.ps1"
set "FILE_JLINK_INJECT_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\jlink_inject_ps1\jlink_inject.ps1"
set "FILE_JLINK_INJECT_DST=%SCRIPTS_DIR%\lib\jlink_inject.ps1"
set "FILE_IAR_LOG_CHECK_SRC=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1"
set "FILE_IAR_LOG_CHECK_DST=%SCRIPTS_DIR%\lib\iar_log_check.ps1"
set "FILE_WATCHER_SRC=%TEMPLATE_DIR%\..\..\04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1"
set "FILE_WATCHER_DST=%SCRIPTS_DIR%\auto_build_watcher.ps1"

set "APPLY=0"
set "DO_BACKUP=1"
set "EXIT_CODE=0"

REM ---- Argument parsing ----
REM Do NOT use a "goto :PARSE_ARGS" loop here: a goto whose target label
REM sits ABOVE the goto is not found reliably by cmd (it rewinds the batch
REM file to search, and the rewind can land on the wrong offset).
REM Symptom: "The system cannot find the batch label specified - PARSE_ARGS".
REM A for loop over %* has no backward jump at all -- see PITFALLS 23.
for %%A in (%*) do (
    if /i "%%~A"=="--apply" set "APPLY=1"
    if /i "%%~A"=="--no-backup" set "DO_BACKUP=0"
)

echo ============================================================
echo  Update project scripts from template
echo  Template : %TEMPLATE_DIR%
echo  Project  : %PROJECT_ROOT%
echo ============================================================

if not exist "%SCRIPTS_DIR%" (
    echo [ERROR] .scripts\ not found. Run new_project.bat first.
    set "EXIT_CODE=1"
    goto :DONE
)
REM ---- Manifest mode ----------------------------------------------------
REM   Projects created with new_project.bat --profile carry a
REM   .scripts\scripts.manifest. Sync only the scripts listed there (plus
REM   their manifest requirements) instead of the legacy hardcoded list.
REM   An EMPTY manifest (no profile was ever selected) must NOT enter
REM   manifest mode: syncing an empty list installs nothing and still
REM   reports success, and the legacy list would never be used again.
REM   Such a manifest is treated as absent, so the legacy list below is used.
set "MANIFEST_MODE=0"
set "MANIFEST_SCRIPT_COUNT="
if exist "%SCRIPTS_DIR%\scripts.manifest" (
    set "MANIFEST_COUNT_TMP=%TEMP%\agent_update_manifest_%RANDOM%.txt"
    powershell -NoProfile -Command "try { $m = ConvertFrom-Json -InputObject (Get-Content -LiteralPath '%SCRIPTS_DIR%\scripts.manifest' -Raw); @($m.scripts).Count } catch { 0 }" > "!MANIFEST_COUNT_TMP!" 2>&1
    set /p MANIFEST_SCRIPT_COUNT=<"!MANIFEST_COUNT_TMP!"
    del "!MANIFEST_COUNT_TMP!" > nul 2>&1
    if "!MANIFEST_SCRIPT_COUNT!"=="0" (
        echo [WARN] .scripts\scripts.manifest lists no scripts - empty or unreadable - ignoring it and using the legacy script list.
        echo        Re-run new_project.bat --profile profile-name to select the scripts this project needs.
    ) else (
        set "MANIFEST_MODE=1"
    )
)
if "!MANIFEST_MODE!"=="1" (
    set "MANIFEST_TOOL=%TEMPLATE_DIR%\..\script_manifest_tools\manifest_tools.ps1"
    if not exist "!MANIFEST_TOOL!" (
        echo [ERROR] Missing manifest helper: !MANIFEST_TOOL!
        set "EXIT_CODE=1"
        goto :DONE
    )
    set "PS_APPLY="
    if "%APPLY%"=="1" set "PS_APPLY=-Apply"
    set "PS_NOBACKUP="
    if "%DO_BACKUP%"=="0" set "PS_NOBACKUP=-NoBackup"
    powershell -NoProfile -ExecutionPolicy Bypass -File "!MANIFEST_TOOL!" -Action Sync -RepoRoot "%TEMPLATE_DIR%\..\.." -ProjectRoot "%PROJECT_ROOT%" !PS_APPLY! !PS_NOBACKUP!
    set "EXIT_CODE=!ERRORLEVEL!"
    goto :DONE
)
if not exist "%FILE_BUILD_SRC%" (
    echo [ERROR] Template incomplete. Missing build.bat.
    set "EXIT_CODE=1"
    goto :DONE
)
if not exist "%COMPARE_SCRIPT%" (
    echo [ERROR] Template missing compare_hash.ps1
    set "EXIT_CODE=1"
    goto :DONE
)

set "CHANGE_COUNT=0"
set "NEW_COUNT=0"
REM ---- Expected file count, derived from the FILE_*_DST variables ----
REM The comparison phase must process exactly this many files. A cmd label
REM seek that lands on the wrong line silently drops or repeats entries,
REM which would make the "N to update" count wrong. The expected count comes
REM from the environment instead of a second hand-maintained list, so it
REM cannot drift away from the file list above.
set "EXPECTED_FILES=0"
set "EXPECTED_TMP=%TEMP%\agent_update_expected.txt"
powershell -NoProfile -Command "(Get-ChildItem Env: | Where-Object { $_.Name -like 'FILE_*_DST' }).Count" > "!EXPECTED_TMP!" 2>&1
set /p EXPECTED_FILES=<"!EXPECTED_TMP!"
if "!EXPECTED_FILES!"=="" set "EXPECTED_FILES=0"
del "!EXPECTED_TMP!" > nul 2>&1
set "CHECKED_COUNT=0"
set "APPLIED_COUNT=0"
echo Scanning for differences...
call :CHECK_ONE "%FILE_BUILD_SRC%" "%FILE_BUILD_DST%" "build.bat"
call :CHECK_ONE "%FILE_FLASH_SRC%" "%FILE_FLASH_DST%" "flash.bat"
call :CHECK_ONE "%FILE_RTTLOGGER_SRC%" "%FILE_RTTLOGGER_DST%" "rtt_logger.bat"
call :CHECK_ONE "%FILE_RTTLOGGER_PS1_SRC%" "%FILE_RTTLOGGER_PS1_DST%" "lib\rtt_logger.ps1"
call :CHECK_ONE "%FILE_RTT_CONF_CHECK_SRC%" "%FILE_RTT_CONF_CHECK_DST%" "lib\rtt_conf_check.ps1"
call :CHECK_ONE "%FILE_AGENT_CLI_SRC%" "%FILE_AGENT_CLI_DST%" "lib\agent_cli.ps1"
call :CHECK_ONE "%FILE_GENAGENTS_SRC%" "%FILE_GENAGENTS_DST%" "generate_agents.bat"
call :CHECK_ONE "%FILE_GENAGENTS_PS1_SRC%" "%FILE_GENAGENTS_PS1_DST%" "generate_agents.ps1"
call :CHECK_ONE "%FILE_GENAGENTS_TPL_SRC%" "%FILE_GENAGENTS_TPL_DST%" "agents_template.md"
call :CHECK_ONE "%FILE_GENAGENTS_PROMPT_SRC%" "%FILE_GENAGENTS_PROMPT_DST%" "agents_fill_prompt.md"
call :CHECK_ONE "%FILE_FIX_SRC%" "%FILE_FIX_DST%" "fix_build.bat"
call :CHECK_ONE "%FILE_COMMON_SRC%" "%FILE_COMMON_DST%" "lib\common.bat"
call :CHECK_ONE "%FILE_PRUNE_SRC%" "%FILE_PRUNE_DST%" "lib\prune_logs.ps1"
call :CHECK_ONE "%FILE_JLINK_RESULT_SRC%" "%FILE_JLINK_RESULT_DST%" "lib\jlink_result.ps1"
call :CHECK_ONE "%FILE_JLINK_RUN_SRC%" "%FILE_JLINK_RUN_DST%" "lib\jlink_run.ps1"
call :CHECK_ONE "%FILE_JLINK_INJECT_SRC%" "%FILE_JLINK_INJECT_DST%" "lib\jlink_inject.ps1"
call :CHECK_ONE "%FILE_IAR_LOG_CHECK_SRC%" "%FILE_IAR_LOG_CHECK_DST%" "lib\iar_log_check.ps1"
call :CHECK_ONE "%FILE_WATCHER_SRC%" "%FILE_WATCHER_DST%" "auto_build_watcher.ps1"
REM ---- Self-check: the comparison pass must have covered every file ----
if !CHECKED_COUNT! NEQ !EXPECTED_FILES! (
    echo [FAIL] The comparison pass processed !CHECKED_COUNT! of !EXPECTED_FILES! files.
    echo        This script control flow was interrupted -- refusing to report a count.
    set "EXIT_CODE=1"
    goto :DONE
)

echo.
if %CHANGE_COUNT% EQU 0 if %NEW_COUNT% EQU 0 (
    echo [OK] All scripts are up to date.
    goto :DONE
)

echo Summary: %CHANGE_COUNT% to update, %NEW_COUNT% to add.
echo.
if %APPLY%==0 (
    set /p CONFIRM="Apply these changes? (y/N): "
    if /i not "!CONFIRM!"=="y" (
        echo Aborted.
        goto :DONE
    )
)

if %DO_BACKUP%==1 (
    for /f "usebackq delims=" %%T in (`powershell -NoProfile -Command "(Get-Date).ToString('yyyyMMdd_HHmmss')"`) do set "TS=%%T"
    if "!TS!"=="" set "TS=00000000_000000"
    set "BACKUP_DIR=%SCRIPTS_DIR%\backup\!TS!"
    if not exist "!BACKUP_DIR!" mkdir "!BACKUP_DIR!"
    if not exist "!BACKUP_DIR!\lib" mkdir "!BACKUP_DIR!\lib"
    echo Backing up current scripts to .scripts\backup\!TS!\ ...
    if exist "%FILE_BUILD_DST%" copy /Y "%FILE_BUILD_DST%" "!BACKUP_DIR!\build.bat" > nul
    if exist "%FILE_FLASH_DST%" copy /Y "%FILE_FLASH_DST%" "!BACKUP_DIR!\flash.bat" > nul
    if exist "%FILE_RTTLOGGER_DST%" copy /Y "%FILE_RTTLOGGER_DST%" "!BACKUP_DIR!\rtt_logger.bat" > nul
    if exist "%FILE_RTTLOGGER_PS1_DST%" copy /Y "%FILE_RTTLOGGER_PS1_DST%" "!BACKUP_DIR!\lib\rtt_logger.ps1" > nul
    if exist "%FILE_RTT_CONF_CHECK_DST%" copy /Y "%FILE_RTT_CONF_CHECK_DST%" "!BACKUP_DIR!\lib\rtt_conf_check.ps1" > nul
    if exist "%FILE_AGENT_CLI_DST%" copy /Y "%FILE_AGENT_CLI_DST%" "!BACKUP_DIR!\lib\agent_cli.ps1" > nul
    if exist "%FILE_GENAGENTS_DST%" copy /Y "%FILE_GENAGENTS_DST%" "!BACKUP_DIR!\generate_agents.bat" > nul
    if exist "%FILE_GENAGENTS_PS1_DST%" copy /Y "%FILE_GENAGENTS_PS1_DST%" "!BACKUP_DIR!\generate_agents.ps1" > nul
    if exist "%FILE_GENAGENTS_TPL_DST%" copy /Y "%FILE_GENAGENTS_TPL_DST%" "!BACKUP_DIR!\agents_template.md" > nul
    if exist "%FILE_GENAGENTS_PROMPT_DST%" copy /Y "%FILE_GENAGENTS_PROMPT_DST%" "!BACKUP_DIR!\agents_fill_prompt.md" > nul
    if exist "%FILE_FIX_DST%" copy /Y "%FILE_FIX_DST%" "!BACKUP_DIR!\fix_build.bat" > nul
    if exist "%FILE_COMMON_DST%" copy /Y "%FILE_COMMON_DST%" "!BACKUP_DIR!\lib\common.bat" > nul
    if exist "%FILE_PRUNE_DST%" copy /Y "%FILE_PRUNE_DST%" "!BACKUP_DIR!\lib\prune_logs.ps1" > nul
    if exist "%FILE_JLINK_RESULT_DST%" copy /Y "%FILE_JLINK_RESULT_DST%" "!BACKUP_DIR!\lib\jlink_result.ps1" > nul
    if exist "%FILE_JLINK_RUN_DST%" copy /Y "%FILE_JLINK_RUN_DST%" "!BACKUP_DIR!\lib\jlink_run.ps1" > nul
    if exist "%FILE_JLINK_INJECT_DST%" copy /Y "%FILE_JLINK_INJECT_DST%" "!BACKUP_DIR!\lib\jlink_inject.ps1" > nul
    if exist "%FILE_IAR_LOG_CHECK_DST%" copy /Y "%FILE_IAR_LOG_CHECK_DST%" "!BACKUP_DIR!\lib\iar_log_check.ps1" > nul
    if exist "%FILE_WATCHER_DST%" copy /Y "%FILE_WATCHER_DST%" "!BACKUP_DIR!\auto_build_watcher.ps1" > nul
    if exist "%SCRIPTS_DIR%\project.env.bat" copy /Y "%SCRIPTS_DIR%\project.env.bat" "!BACKUP_DIR!\project.env.bat" > nul
)

echo Applying changes...
call :APPLY_ONE "%FILE_BUILD_SRC%" "%FILE_BUILD_DST%" "build.bat"
call :APPLY_ONE "%FILE_FLASH_SRC%" "%FILE_FLASH_DST%" "flash.bat"
call :APPLY_ONE "%FILE_RTTLOGGER_SRC%" "%FILE_RTTLOGGER_DST%" "rtt_logger.bat"
call :APPLY_ONE "%FILE_RTTLOGGER_PS1_SRC%" "%FILE_RTTLOGGER_PS1_DST%" "lib\rtt_logger.ps1"
call :APPLY_ONE "%FILE_RTT_CONF_CHECK_SRC%" "%FILE_RTT_CONF_CHECK_DST%" "lib\rtt_conf_check.ps1"
call :APPLY_ONE "%FILE_AGENT_CLI_SRC%" "%FILE_AGENT_CLI_DST%" "lib\agent_cli.ps1"
call :APPLY_ONE "%FILE_GENAGENTS_SRC%" "%FILE_GENAGENTS_DST%" "generate_agents.bat"
call :APPLY_ONE "%FILE_GENAGENTS_PS1_SRC%" "%FILE_GENAGENTS_PS1_DST%" "generate_agents.ps1"
call :APPLY_ONE "%FILE_GENAGENTS_TPL_SRC%" "%FILE_GENAGENTS_TPL_DST%" "agents_template.md"
call :APPLY_ONE "%FILE_GENAGENTS_PROMPT_SRC%" "%FILE_GENAGENTS_PROMPT_DST%" "agents_fill_prompt.md"
call :APPLY_ONE "%FILE_FIX_SRC%" "%FILE_FIX_DST%" "fix_build.bat"
call :APPLY_ONE "%FILE_COMMON_SRC%" "%FILE_COMMON_DST%" "lib\common.bat"
call :APPLY_ONE "%FILE_PRUNE_SRC%" "%FILE_PRUNE_DST%" "lib\prune_logs.ps1"
call :APPLY_ONE "%FILE_JLINK_RESULT_SRC%" "%FILE_JLINK_RESULT_DST%" "lib\jlink_result.ps1"
call :APPLY_ONE "%FILE_JLINK_RUN_SRC%" "%FILE_JLINK_RUN_DST%" "lib\jlink_run.ps1"
call :APPLY_ONE "%FILE_JLINK_INJECT_SRC%" "%FILE_JLINK_INJECT_DST%" "lib\jlink_inject.ps1"
call :APPLY_ONE "%FILE_IAR_LOG_CHECK_SRC%" "%FILE_IAR_LOG_CHECK_DST%" "lib\iar_log_check.ps1"
call :APPLY_ONE "%FILE_WATCHER_SRC%" "%FILE_WATCHER_DST%" "auto_build_watcher.ps1"
REM ---- Self-check: the apply pass must have covered every file too ----
if !APPLIED_COUNT! NEQ !EXPECTED_FILES! (
    echo [FAIL] The apply pass processed !APPLIED_COUNT! of !EXPECTED_FILES! files.
    echo        This script control flow was interrupted -- the project may be out of sync.
    set "EXIT_CODE=1"
    goto :DONE
)

echo.
echo [DONE] Scripts updated. Your project.env.bat was preserved.

:DONE
if exist "!TMP_RESULT!" del "!TMP_RESULT!" > nul 2>&1
endlocal & exit /b %EXIT_CODE%

:CHECK_ONE
set /a CHECKED_COUNT+=1
if not exist "%~1" (
    echo   [ERROR] %~3 - template source is missing
    set "EXIT_CODE=1"
    goto :EOF
)
if not exist "%~2" (
    echo   [NEW]   %~3 - will be added
    set /a NEW_COUNT+=1
    goto :EOF
)
powershell -NoProfile -ExecutionPolicy Bypass -File "!COMPARE_SCRIPT!" "%~1" "%~2" > "!TMP_RESULT!" 2>&1
set "RESULT="
set /p RESULT=<"!TMP_RESULT!"
if "!RESULT!"=="SAME" (
    echo   [SAME]  %~3 - no change
) else (
    echo   [DIFF]  %~3 - will be updated
    set /a CHANGE_COUNT+=1
)
goto :EOF

:APPLY_ONE
set /a APPLIED_COUNT+=1
if not exist "%~2" (
    copy /Y "%~1" "%~2" > nul
    echo   [OK]   %~2 ^(new^)
    goto :EOF
)
powershell -NoProfile -ExecutionPolicy Bypass -File "!COMPARE_SCRIPT!" "%~1" "%~2" > "!TMP_RESULT!" 2>&1
set "RESULT="
set /p RESULT=<"!TMP_RESULT!"
if "!RESULT!"=="SAME" (
    echo   [SKIP] %~2 ^(same^)
) else (
    copy /Y "%~1" "%~2" > nul
    echo   [OK]   %~2 ^(updated^)
)
goto :EOF
