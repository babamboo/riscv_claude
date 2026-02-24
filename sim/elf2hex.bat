@echo off
rem ==============================================================
rem elf2hex.bat - WSL経由でELF→HEX変換を実行するWindowsラッパー
rem
rem 使い方: elf2hex.bat
rem （パスはスクリプト内で自動解決します）
rem ==============================================================

setlocal enabledelayedexpansion

rem ============================================================
rem Windowsパス → WSLパスに変換するヘルパー
rem 例: C:\risc_v_rv32i → /mnt/c/risc_v_rv32i
rem ============================================================

rem このスクリプトのディレクトリを基準にプロジェクトルートを取得
set SCRIPT_DIR=%~dp0
rem sim\ の一つ上がプロジェクトルート
set PROJECT_DIR=%SCRIPT_DIR%..

rem 絶対パスに変換
pushd "%PROJECT_DIR%"
set PROJECT_DIR=%CD%
popd

rem Windowsパスを WSLパスに変換
rem 例: C:\Users\foo\project → /mnt/c/Users/foo/project
for /f "delims=" %%I in ('wsl wslpath -u "%PROJECT_DIR%"') do set WSL_PROJECT=%%I

set WSL_ELF_DIR=%WSL_PROJECT%/riscv-tests/isa
set WSL_HEX_DIR=%WSL_PROJECT%/riscv-tests/hex
set WSL_SCRIPT=%WSL_PROJECT%/sim/elf2hex.sh

echo ============================================================
echo  ELF → HEX 変換（WSL経由）
echo  プロジェクト: %PROJECT_DIR%
echo ============================================================
echo.

rem ============================================================
rem toolchain インストール確認
rem ============================================================
echo [CHECK] riscv64-unknown-elf-objcopy の確認...
wsl which riscv64-unknown-elf-objcopy > nul 2>&1
if errorlevel 1 (
    echo.
    echo [ERROR] riscv64-unknown-elf-objcopy が見つかりません。
    echo WSLで以下を実行してインストールしてください:
    echo   sudo apt update
    echo   sudo apt install gcc-riscv64-unknown-elf
    exit /b 1
)
echo [OK] toolchain を確認しました。

echo.

rem ============================================================
rem ELFファイルの存在確認
rem ============================================================
wsl test -d "%WSL_ELF_DIR%"
if errorlevel 1 (
    echo [ERROR] ELFディレクトリが見つかりません。
    echo riscv-tests をビルドして以下に配置してください:
    echo   %PROJECT_DIR%\riscv-tests\isa\
    exit /b 1
)

rem ============================================================
rem elf2hex.sh に実行権限を付与して実行
rem ============================================================
wsl chmod +x "%WSL_SCRIPT%"
wsl bash "%WSL_SCRIPT%" "%WSL_ELF_DIR%" "%WSL_HEX_DIR%"
set WSL_EXIT=%ERRORLEVEL%

echo.
if %WSL_EXIT% equ 0 (
    echo [OK] HEXファイルの生成が完了しました。
    echo 出力先: %PROJECT_DIR%\riscv-tests\hex\
) else (
    echo [ERROR] 変換中にエラーが発生しました。
    echo WSLのログを確認してください。
)

exit /b %WSL_EXIT%
