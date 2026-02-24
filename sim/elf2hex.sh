#!/bin/bash
# ==============================================================
# elf2hex.sh - ELFファイルを $readmemh 対応HEXに一括変換 (WSL用)
#
# 前提:
#   sudo apt install gcc-riscv64-unknown-elf
#   python3 が使えること
#
# 使い方:
#   bash elf2hex.sh <elf_dir> <hex_dir>
#
# 例（WSLから実行する場合）:
#   cd /mnt/c/risc_v_rv32i/sim
#   bash elf2hex.sh ../riscv-tests/isa ../riscv-tests/hex
#
# 例（Windowsのcmdから呼び出す場合）:
#   wsl bash /mnt/c/risc_v_rv32i/sim/elf2hex.sh \
#       /mnt/c/risc_v_rv32i/riscv-tests/isa \
#       /mnt/c/risc_v_rv32i/riscv-tests/hex
# ==============================================================

set -euo pipefail

# ============================================================
# 引数チェック
# ============================================================
if [ $# -lt 2 ]; then
    echo "使い方: bash elf2hex.sh <elf_dir> <hex_dir>"
    exit 1
fi

ELF_DIR="$1"
HEX_DIR="$2"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN2HEX="${SCRIPT_DIR}/bin2hex.py"

if [ ! -d "$ELF_DIR" ]; then
    echo "[ERROR] ELFディレクトリが見つかりません: ${ELF_DIR}"
    exit 1
fi

mkdir -p "$HEX_DIR"

# ============================================================
# toolchain チェック
# ============================================================
if ! command -v riscv64-unknown-elf-objcopy &> /dev/null; then
    echo "[ERROR] riscv64-unknown-elf-objcopy が見つかりません。"
    echo "  インストール: sudo apt install gcc-riscv64-unknown-elf"
    exit 1
fi

if ! command -v python3 &> /dev/null; then
    echo "[ERROR] python3 が見つかりません。"
    exit 1
fi

# ============================================================
# 変換処理
# ============================================================
PASS=0
FAIL=0
FAILED_LIST=()

echo "============================================================"
echo " ELF → HEX 変換"
echo "  入力: ${ELF_DIR}"
echo "  出力: ${HEX_DIR}"
echo "============================================================"

for ELF_FILE in "${ELF_DIR}"/rv32ui-p-*; do
    # 拡張子付きファイル（.dump / .hex 等）をスキップ
    if [[ "$ELF_FILE" == *.* ]]; then
        continue
    fi

    # ファイルでなければスキップ
    if [ ! -f "$ELF_FILE" ]; then
        continue
    fi

    BASE=$(basename "$ELF_FILE")
    BIN_FILE="${HEX_DIR}/${BASE}.bin"
    HEX_FILE="${HEX_DIR}/${BASE}.hex"

    echo -n "[CONV] ${BASE} ... "

    # Step1: ELF → フラットバイナリ
    if ! riscv64-unknown-elf-objcopy \
            -O binary \
            "$ELF_FILE" \
            "$BIN_FILE" 2>/dev/null; then
        echo "FAIL (objcopy)"
        FAILED_LIST+=("$BASE")
        (( FAIL++ )) || true
        continue
    fi

    # Step2: バイナリ → HEX（アドレスタグ付き）
    if ! python3 "$BIN2HEX" \
            "$BIN_FILE" \
            "$HEX_FILE" \
            --base-addr 0x80000000 2>/dev/null; then
        echo "FAIL (bin2hex)"
        FAILED_LIST+=("$BASE")
        (( FAIL++ )) || true
        continue
    fi

    # 中間バイナリを削除（不要）
    rm -f "$BIN_FILE"

    echo "OK"
    (( PASS++ )) || true
done

# ============================================================
# サマリー
# ============================================================
echo ""
echo "============================================================"
echo " 変換完了"
echo "  PASS : ${PASS}"
echo "  FAIL : ${FAIL}"
if [ ${#FAILED_LIST[@]} -gt 0 ]; then
    echo "  失敗したファイル:"
    for F in "${FAILED_LIST[@]}"; do
        echo "    - ${F}"
    done
fi
echo "  出力先: ${HEX_DIR}"
echo "============================================================"

[ "$FAIL" -eq 0 ] || exit 1
