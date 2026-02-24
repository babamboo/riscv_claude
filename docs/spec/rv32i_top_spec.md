# RV32I Top (rv32i_top) 設計仕様書

## 概要

RV32I 5段パイプラインCPUのトップレベルモジュールである。
alu / regfile / decoder / pipeline_regs / hazard_unit を統合し、
命令メモリ・データメモリインターフェースを外部に公開する。
本モジュールはRTL統合の結節点であり、riscv-testsによる検証対象となる。

---

## ポート定義

| ポート名          | 方向   | ビット幅 | 説明                              |
|-------------------|--------|----------|-----------------------------------|
| `clk`             | input  | 1        | システムクロック                  |
| `rst_n`           | input  | 1        | 同期リセット（アクティブLow）     |
| `imem_addr_o`     | output | 32       | 命令メモリ アドレス（PC）         |
| `imem_rdata_i`    | input  | 32       | 命令メモリ 読み出しデータ         |
| `dmem_addr_o`     | output | 32       | データメモリ アドレス             |
| `dmem_wdata_o`    | output | 32       | データメモリ 書き込みデータ       |
| `dmem_rdata_i`    | input  | 32       | データメモリ 読み出しデータ       |
| `dmem_we_o`       | output | 1        | データメモリ 書き込みイネーブル   |
| `dmem_re_o`       | output | 1        | データメモリ 読み出しイネーブル   |
| `dmem_size_o`     | output | 2        | データメモリ アクセスサイズ       |

---

## 内部ブロック構成

```
rv32i_top
├── IF ステージ
│   └── PC レジスタ・次PC選択MUX
├── pipeline_regs (IF/ID)
├── ID ステージ
│   ├── decoder
│   └── regfile
├── pipeline_regs (ID/EX)
├── EX ステージ
│   ├── ALU オペランド選択MUX（フォワーディング含む）
│   ├── alu
│   └── 分岐アドレス・ジャンプアドレス計算
├── pipeline_regs (EX/MEM)
├── MEM ステージ
│   └── データメモリ インターフェース
├── pipeline_regs (MEM/WB)
├── WB ステージ
│   └── WBデータ選択MUX
└── hazard_unit（全ステージに制御信号を供給）
```

---

## 機能仕様

### PC 制御

| 条件 | 次PC |
|------|------|
| 通常 | PC + 4 |
| 分岐成立（BEQ等） | EXステージ: PC_EX + (imm << 1) |
| JAL | EXステージ: PC_EX + imm |
| JALR | EXステージ: (rs1 + imm) & ~1 |
| ストール | PC を保持 |

### フォワーディングMUX（EXステージ）

```
ALU オペランドA 選択:
  FWD_REGFILE  → ID/EX レジスタの rs1_data
  FWD_MEM_STAGE → EX/MEM レジスタの alu_result
  FWD_WB_STAGE  → WBステージの wb_data

ALU オペランドB 選択（フォワーディング後さらに）:
  alu_src_b == 0 → フォワーディング済み rs2_data
  alu_src_b == 1 → 即値 (imm)
```

### WBデータ選択

```
WB_ALU → ALU演算結果
WB_MEM → データメモリ読み出しデータ
WB_PC4 → PC + 4（JAL/JALRのリンクアドレス）
```

### riscv-tests インターフェース

riscv-testsはテスト終了時に `tohost` アドレスへ書き込む。
テストベンチはこの書き込みを監視してPASS/FAILを判定する。

```
tohost アドレス: 0x80001000 (riscv-tests デフォルト)
tohost == 1     → PASS
tohost != 0, 1  → FAIL（上位ビットにテスト番号）
```

---

## パイプライン動作タイムチャート（概略）

```
Clock:  1    2    3    4    5    6
ADD:   [IF] [ID] [EX] [ME] [WB]
SUB:        [IF] [ID] [EX] [ME] [WB]
AND:             [IF] [ID] [EX] [ME] [WB]

Load-Use Hazard (LW → ADD):
LW:    [IF] [ID] [EX] [ME] [WB]
ADD:        [IF] [ID] [--] [EX] [ME] [WB]  ← 1サイクルストール
                        ↑ バブル

Branch Taken:
BEQ:   [IF] [ID] [EX] [ME] [WB]
(n+1):      [IF] [ID]  ×   ← フラッシュ
(n+2):           [IF]  ×   ← フラッシュ
Target:               [IF] [ID] [EX] ...
```

---

## ハザード・エッジケース

| ケース | 内容 |
|--------|------|
| ロードユーズ | LW直後の命令が同レジスタ使用 → 1サイクルストール |
| 分岐成立 | 2ステージフラッシュ（2サイクルペナルティ）|
| 分岐不成立 | フラッシュなし。IFで投機フェッチした命令をそのまま使用 |
| JALR のアドレス計算 | `(rs1 + imm) & ~1` の最下位ビットクリアを忘れないこと |
| JAL/JALR の直後命令 | 2ステージフラッシュ |
| 連続分岐 | 2命令連続でBEQが成立する場合のフラッシュ動作 |
| ストア後ロード（同アドレス） | フォワーディング不要（MEMステージが順次処理）|

---

## テスト方針

### ユニット統合テスト（rv32i_top_tb.sv）
- NOPスライド（全ステージにNOPを流す）で初期化動作を確認する
- ADD / SUB / AND / OR / XOR の基本演算シーケンスを確認する
- ロードユーズハザードのストール動作を確認する
- BEQ（成立・不成立両方）の分岐動作を確認する
- JAL / JALR のジャンプとリンクアドレス保存を確認する
- LW / SW のメモリアクセスを確認する

### riscv-tests
- `rv32ui-p-*` の全テスト（ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU/LUI/AUIPC/LW/SW/BEQ/BNE/BLT/BGE/BLTU/BGEU/JAL/JALR 等）を通過すること
- `tohost == 1` でPASS判定すること
