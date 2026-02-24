@echo off
rem ============================================================
rem check.bat - 単一ファイルの文法チェック
rem 使い方: check.bat <filepath>
rem 例:     check.bat ..\rtl\alu.sv
rem ============================================================

if "%~1"=="" (
    echo [ERROR] ファイルパスを指定してください。
    echo 使い方: check.bat ^<filepath^>
    exit /b 1
)

set TARGET=%~1
set LOGDIR=..\logs
set LOGFILE=%LOGDIR%\check_%~n1.log

rem ログディレクトリ作成
if not exist "%LOGDIR%" mkdir "%LOGDIR%"

echo [CHECK] Compiling: %TARGET%

rem コンパイル実行（ログ保存）
vlog -sv "%TARGET%" > "%LOGFILE%" 2>&1
set VLOG_EXIT=%ERRORLEVEL%

rem サマリー生成
python questa_summary.py --mode compile --module "%~n1" --log "%LOGFILE%"

if %VLOG_EXIT% neq 0 (
    exit /b 1
)
exit /b 0
