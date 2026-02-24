# 既知の警告・制限事項

## riscv-tests

| テスト名 | 状態 | 理由 |
|---|---|---|
| rv32ui-p-ma_data | FAIL (想定通り) | ミスアラインドデータアクセステスト。本CPUはミスアラインドLH/LW/SH/SW非対応。RV32I仕様では実装任意（IALIGN=32の場合）。 |

## CSR/特権命令

本CPUはRV32I基本整数命令セットのみ実装。以下の命令はデコーダで不正命令扱い（NOP動作）:

- CSR命令（csrr, csrw, csrrw等）
- ECALL / EBREAK
- MRET / SRET
- FENCE（命令フェンス）

riscv-tests の初期化コードに含まれるこれらの命令はNOPとして通過し、テスト本体の実行には影響しない。
