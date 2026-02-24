@echo off
rem ============================================================
rem riscv_tests.bat - riscv-tests 実行
rem 全ユニットテストPASS後に実行すること
rem 使い方: riscv_tests.bat [test_name]
rem 例1（全テスト）: riscv_tests.bat
rem 例2（単体）:     riscv_tests.bat rv32ui-p-add
rem ============================================================

setlocal enabledelayedexpansion

set LOGDIR=..\logs
set HEXDIR=..\riscv-tests\hex
set TBMOD=rv32i_top_tb
set PASS_COUNT=0
set FAIL_COUNT=0
set FAILED_TESTS=

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

rem 単体テスト指定の場合
if not "%~1"=="" (
    call :run_test %~1
    exit /b %ERRORLEVEL%
)

rem 全テスト実行
echo ============================================================
echo  riscv-tests (RV32I)
echo ============================================================

rem HEXファイルが存在するか確認
if not exist "%HEXDIR%\*.hex" (
    echo [ERROR] HEXファイルが見つかりません: %HEXDIR%
    echo riscv-tests\hex\ に .hex ファイルを配置してください。
    exit /b 1
)

rem HEXファイルを列挙して順次実行
for %%F in (%HEXDIR%\rv32ui-p-*.hex) do (
    set TESTNAME=%%~nF
    call :run_test !TESTNAME!
    if errorlevel 1 (
        set FAILED_TESTS=!FAILED_TESTS! !TESTNAME!
        set /a FAIL_COUNT+=1
    ) else (
        set /a PASS_COUNT+=1
    )
)

echo.
echo ============================================================
echo  riscv-tests Summary
echo  PASS: %PASS_COUNT%  FAIL: %FAIL_COUNT%
if not "%FAILED_TESTS%"=="" (
    echo  Failed tests:
    for %%T in (%FAILED_TESTS%) do echo    - %%T
)
echo ============================================================

python questa_summary.py --mode riscv-tests --pass-count %PASS_COUNT% --fail-count %FAIL_COUNT%

if %FAIL_COUNT% gtr 0 exit /b 1
exit /b 0

rem ============================================================
rem サブルーチン: 個別テスト実行
rem ============================================================
:run_test
set TESTNAME=%~1
set HEXFILE=%HEXDIR%\%TESTNAME%.hex
set LOGFILE=%LOGDIR%\riscv_%TESTNAME%.log

echo [TEST] %TESTNAME%

if not exist "%HEXFILE%" (
    echo [ERROR] HEXファイルが見つかりません: %HEXFILE%
    exit /b 1
)

rem エラボレーション（HEXファイルをパラメータで渡す）
vopt work.%TBMOD% -o riscv_test_opt +define+HEX_FILE="%HEXFILE%" > "%LOGDIR%\vopt_riscv_%TESTNAME%.log" 2>&1
if errorlevel 1 (
    python questa_summary.py --mode simulation --module "%TESTNAME%" --log "%LOGDIR%\vopt_riscv_%TESTNAME%.log"
    exit /b 1
)

rem シミュレーション実行
vsim -batch -do "run -all; quit" riscv_test_opt > "%LOGFILE%" 2>&1
set SIM_EXIT=%ERRORLEVEL%

python questa_summary.py --mode simulation --module "%TESTNAME%" --log "%LOGFILE%"
exit /b %SIM_EXIT%
