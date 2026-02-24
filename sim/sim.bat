@echo off
rem ============================================================
rem sim.bat - ユニットテスト実行
rem 使い方: sim.bat <module_name>
rem 例:     sim.bat alu
rem         sim.bat all   （全ユニットテスト順次実行）
rem ============================================================

set LOGDIR=..\logs

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

if "%~1"=="" (
    echo [ERROR] モジュール名を指定してください。
    echo 使い方: sim.bat ^<module_name^> または sim.bat all
    exit /b 1
)

rem 全モジュール順次実行
if /i "%~1"=="all" (
    call :run_all
    exit /b %ERRORLEVEL%
)

rem 単体実行
call :run_unit %~1
exit /b %ERRORLEVEL%

rem ============================================================
rem サブルーチン: 全ユニットテスト順次実行
rem ============================================================
:run_all
echo ============================================================
echo  Running All Unit Tests
echo ============================================================

set FAILED_MODULES=
set PASS_COUNT=0
set FAIL_COUNT=0

for %%M in (alu regfile decoder pipeline_regs hazard_unit) do (
    call :run_unit %%M
    if errorlevel 1 (
        set FAILED_MODULES=!FAILED_MODULES! %%M
        set /a FAIL_COUNT+=1
    ) else (
        set /a PASS_COUNT+=1
    )
)

echo.
echo ============================================================
echo  Unit Test Summary
echo  PASS: %PASS_COUNT%  FAIL: %FAIL_COUNT%
if not "%FAILED_MODULES%"=="" (
    echo  Failed modules: %FAILED_MODULES%
)
echo ============================================================

if %FAIL_COUNT% gtr 0 exit /b 1
exit /b 0

rem ============================================================
rem サブルーチン: 単体ユニットテスト実行
rem ============================================================
:run_unit
set MOD=%~1
set TBMOD=%MOD%_tb
set LOGFILE=%LOGDIR%\sim_%MOD%.log

echo.
echo [SIM] Running: %TBMOD%

rem エラボレーション
vopt work.%TBMOD% -o %TBMOD%_opt > "%LOGDIR%\vopt_%MOD%.log" 2>&1
if errorlevel 1 (
    python questa_summary.py --mode simulation --module "%MOD%" --log "%LOGDIR%\vopt_%MOD%.log"
    exit /b 1
)

rem シミュレーション実行
vsim -batch -do "run -all; quit" %TBMOD%_opt > "%LOGFILE%" 2>&1
set SIM_EXIT=%ERRORLEVEL%

rem サマリー生成
python questa_summary.py --mode simulation --module "%MOD%" --log "%LOGFILE%"

exit /b %SIM_EXIT%
