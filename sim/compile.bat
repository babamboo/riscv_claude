@echo off
rem ============================================================
rem compile.bat - プロジェクト全体またはモジュール単体のコンパイル
rem 使い方: compile.bat [module_name]
rem 例1（全体）:  compile.bat
rem 例2（単体）:  compile.bat alu
rem ============================================================

set LOGDIR=..\logs
set RTLDIR=..\rtl
set TBDIR=..\tb

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

rem ワークライブラリの初期化
if not exist work (
    vlib work
    vmap work work
)

rem 引数がある場合は単体モジュールのみコンパイル
if not "%~1"=="" (
    call :compile_module %~1
    exit /b %ERRORLEVEL%
)

rem 全体コンパイル（依存関係順）
echo ============================================================
echo  Full Project Compile
echo ============================================================

call :compile_rtl alu          || goto :error
call :compile_rtl regfile      || goto :error
call :compile_rtl decoder      || goto :error
call :compile_rtl pipeline_regs || goto :error
call :compile_rtl hazard_unit  || goto :error
call :compile_rtl rv32i_top    || goto :error

echo.
echo [OK] All RTL compiled successfully.

call :compile_tb alu           || goto :error
call :compile_tb regfile       || goto :error
call :compile_tb decoder       || goto :error
call :compile_tb pipeline_regs || goto :error
call :compile_tb hazard_unit   || goto :error
call :compile_tb rv32i_top     || goto :error

echo.
echo [OK] All testbenches compiled successfully.
echo ============================================================
exit /b 0

rem ============================================================
rem サブルーチン: RTLコンパイル
rem ============================================================
:compile_rtl
set MOD=%~1
set LOGFILE=%LOGDIR%\compile_%MOD%_rtl.log
echo [RTL] %MOD%.sv
vlog -sv "%RTLDIR%\%MOD%.sv" > "%LOGFILE%" 2>&1
set EXIT=%ERRORLEVEL%
python questa_summary.py --mode compile --module "%MOD%" --log "%LOGFILE%"
exit /b %EXIT%

rem ============================================================
rem サブルーチン: テストベンチコンパイル
rem ============================================================
:compile_tb
set MOD=%~1
set TBFILE=%TBDIR%\unit\%MOD%_tb.sv

rem 統合TBはパスが異なる
if "%MOD%"=="rv32i_top" set TBFILE=%TBDIR%\integration\rv32i_top_tb.sv

set LOGFILE=%LOGDIR%\compile_%MOD%_tb.log
echo [TB ] %MOD%_tb.sv
vlog -sv "%TBFILE%" > "%LOGFILE%" 2>&1
set EXIT=%ERRORLEVEL%
python questa_summary.py --mode compile --module "%MOD%_tb" --log "%LOGFILE%"
exit /b %EXIT%

rem ============================================================
rem サブルーチン: 単体モジュールのコンパイル（RTL+TB）
rem ============================================================
:compile_module
set MOD=%~1
call :compile_rtl %MOD% || exit /b 1
call :compile_tb  %MOD% || exit /b 1
exit /b 0

:error
echo.
echo [ERROR] Compilation failed. See logs\ for details.
exit /b 1
