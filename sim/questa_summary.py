#!/usr/bin/env python3
"""
questa_summary.py - Questaログフィルタリング・サマリー生成ツール

Questaが出力する大量のログから Error / Warning を抽出し、
Claude Codeエージェントが消費するトークンを最小化する。

使い方:
  python questa_summary.py --mode compile    --module alu      --log logs\check_alu.log
  python questa_summary.py --mode simulation --module alu      --log logs\sim_alu.log
  python questa_summary.py --mode riscv-tests --pass-count 30 --fail-count 2
"""

import argparse
import re
import sys
import os
from pathlib import Path

# ============================================================
# 既知の警告（無視してよいパターン）
# docs/known_warnings.md に追記されたものをここにも反映する
# ============================================================
KNOWN_WARNING_PATTERNS = [
    r"Loading sv_std",
    r"Loading work\.",
    r"vsim.*Copyright",
    r"Questa Sim",
    r"Model Technology",
    r"\*\* Note:",
]

# ============================================================
# エラー・警告の抽出パターン
# ============================================================
ERROR_PATTERN   = re.compile(r"\*\*\s*Error[^:]*:(.*)", re.IGNORECASE)
WARNING_PATTERN = re.compile(r"\*\*\s*Warning[^:]*:(.*)", re.IGNORECASE)

# PASS/FAIL判定パターン（テストベンチの $display 出力）
PASS_PATTERN    = re.compile(r"UNIT TEST PASSED|tohost\s*=\s*1\b", re.IGNORECASE)
FAIL_PATTERN    = re.compile(r"UNIT TEST FAILED|tohost\s*=\s*[2-9]|tohost\s*=\s*[1-9][0-9]", re.IGNORECASE)


def is_known_warning(line: str) -> bool:
    """既知の警告かどうかを判定する"""
    for pattern in KNOWN_WARNING_PATTERNS:
        if re.search(pattern, line, re.IGNORECASE):
            return True
    return False


def parse_log(log_path: str) -> dict:
    """ログファイルを解析してエラー・警告・PASS/FAILを抽出する"""
    result = {
        "errors": [],
        "warnings": [],
        "known_warnings": [],
        "passed": None,  # None=不明, True=PASS, False=FAIL
        "raw_lines": 0,
    }

    if not os.path.exists(log_path):
        result["errors"].append(f"ログファイルが見つかりません: {log_path}")
        return result

    with open(log_path, "r", encoding="utf-8", errors="replace") as f:
        lines = f.readlines()

    result["raw_lines"] = len(lines)

    for line in lines:
        line_stripped = line.strip()

        # PASS/FAIL判定
        if PASS_PATTERN.search(line_stripped):
            result["passed"] = True
        if FAIL_PATTERN.search(line_stripped):
            result["passed"] = False

        # エラー抽出
        m = ERROR_PATTERN.search(line_stripped)
        if m:
            result["errors"].append(line_stripped)
            continue

        # 警告抽出（既知かどうか分類）
        m = WARNING_PATTERN.search(line_stripped)
        if m:
            if is_known_warning(line_stripped):
                result["known_warnings"].append(line_stripped)
            else:
                result["warnings"].append(line_stripped)

    return result


def format_summary(mode: str, module: str, log_path: str, parsed: dict) -> str:
    """サマリーを整形して返す"""
    sep = "─" * 54
    lines = []
    lines.append(sep)
    lines.append(f"MODULE : {module}")
    lines.append(f"STEP   : {mode}")

    # PASS/FAIL判定
    if len(parsed["errors"]) > 0:
        result_str = "FAILED"
    elif parsed["passed"] is False:
        result_str = "FAILED"
    elif parsed["passed"] is True:
        result_str = "PASSED"
    else:
        # エラーも明示的PASSもない場合
        result_str = "PASSED" if len(parsed["errors"]) == 0 else "FAILED"

    lines.append(f"RESULT : {result_str}")
    lines.append(f"ERRORS : {len(parsed['errors'])}")

    if parsed["errors"]:
        for e in parsed["errors"]:
            lines.append(f"  - {e}")

    warning_count = len(parsed["warnings"])
    known_count   = len(parsed["known_warnings"])
    lines.append(f"WARNINGS: {warning_count} new, {known_count} known")

    if parsed["warnings"]:
        for w in parsed["warnings"][:10]:  # 最大10件表示
            lines.append(f"  - {w}")
        if len(parsed["warnings"]) > 10:
            lines.append(f"  ... and {len(parsed['warnings']) - 10} more")

    lines.append(f"LOG    : {log_path} ({parsed['raw_lines']} lines)")
    lines.append(sep)

    return "\n".join(lines)


def handle_compile(args):
    parsed = parse_log(args.log)
    summary = format_summary("compile", args.module, args.log, parsed)
    print(summary)

    # 新規警告をknown_warnings.mdに追記するか確認（自動記録）
    if parsed["warnings"]:
        _record_warnings(args.module, "compile", parsed["warnings"])

    # 終了コード
    sys.exit(1 if parsed["errors"] else 0)


def handle_simulation(args):
    parsed = parse_log(args.log)
    summary = format_summary("simulation", args.module, args.log, parsed)
    print(summary)

    if parsed["warnings"]:
        _record_warnings(args.module, "simulation", parsed["warnings"])

    # シミュレーションはFAIL判定を優先
    if parsed["errors"] or parsed["passed"] is False:
        sys.exit(1)
    sys.exit(0)


def handle_riscv_tests(args):
    """riscv-tests全体のサマリーを出力"""
    sep = "─" * 54
    total = args.pass_count + args.fail_count
    lines = [
        sep,
        "MODULE : riscv-tests (RV32I)",
        "STEP   : riscv-tests",
        f"RESULT : {'PASSED' if args.fail_count == 0 else 'FAILED'}",
        f"TOTAL  : {total}",
        f"PASS   : {args.pass_count}",
        f"FAIL   : {args.fail_count}",
        sep,
    ]
    print("\n".join(lines))
    sys.exit(1 if args.fail_count > 0 else 0)


def _record_warnings(module: str, step: str, warnings: list):
    """
    新規警告を docs/known_warnings.md に追記する。
    エージェントが内容を確認して不要なものは削除すること。
    """
    known_path = Path("..") / "docs" / "known_warnings.md"
    known_path.parent.mkdir(parents=True, exist_ok=True)

    with open(known_path, "a", encoding="utf-8") as f:
        f.write(f"\n## {module} ({step}) - 要確認\n")
        f.write("<!-- 設計上問題なければ KNOWN_WARNING_PATTERNS に追加し、この項目を削除 -->\n")
        for w in warnings:
            f.write(f"- `{w}`\n")


def main():
    parser = argparse.ArgumentParser(description="Questaログサマリー生成ツール")
    parser.add_argument("--mode", choices=["compile", "simulation", "riscv-tests"], required=True)
    parser.add_argument("--module",      default="unknown")
    parser.add_argument("--log",         default="")
    parser.add_argument("--pass-count",  type=int, default=0)
    parser.add_argument("--fail-count",  type=int, default=0)

    args = parser.parse_args()

    if args.mode == "compile":
        handle_compile(args)
    elif args.mode == "simulation":
        handle_simulation(args)
    elif args.mode == "riscv-tests":
        handle_riscv_tests(args)


if __name__ == "__main__":
    main()
