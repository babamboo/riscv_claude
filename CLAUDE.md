# RISC-V RV32I 5段パイプライン IPコア開発仕様

## プロジェクト概要

| 項目 | 内容 |
|---|---|
| ISA | RV32I（基本整数命令セット） |
| パイプライン | 5段（IF / ID / EX / MEM / WB） |
| 対象言語 | SystemVerilog |
| シミュレーター | Questa (ModelSim-Intel FPGA Edition) |
| OS | Windows（HEX変換のみWSLを使用） |

---

## ディレクトリ構成

```
risc_v_rv32i/
│
├── CLAUDE.md                          ← 本ファイル
│
├── rtl/                               ← RTL実装
│   ├── alu.sv
│   ├── regfile.sv
│   ├── decoder.sv
│   ├── hazard_unit.sv
│   ├── pipeline_regs.sv
│   └── rv32i_top.sv
│
├── tb/
│   ├── unit/                          ← ユニットテストベンチ
│   │   ├── alu_tb.sv
│   │   ├── regfile_tb.sv
│   │   ├── decoder_tb.sv
│   │   ├── hazard_unit_tb.sv
│   │   └── pipeline_regs_tb.sv
│   └── integration/                   ← 統合テストベンチ
│       └── rv32i_top_tb.sv
│
├── docs/
│   ├── spec/                          ← モジュール設計仕様書（実装前に作成）
│   │   ├── alu_spec.md
│   │   ├── regfile_spec.md
│   │   ├── decoder_spec.md
│   │   ├── hazard_unit_spec.md
│   │   ├── pipeline_regs_spec.md
│   │   └── rv32i_top_spec.md
│   ├── review_report.md               ← レビューエージェントが書き込む
│   └── known_warnings.md              ← 既知の警告を記録
│
├── riscv-tests/
│   ├── isa/                           ← riscv-tests ビルド成果物（ELFファイル）
│   │   ├── rv32ui-p-add               ← ELFファイル（拡張子なし）
│   │   ├── rv32ui-p-add.dump          ← ダンプファイル（参照用）
│   │   └── ...
│   └── hex/                           ← $readmemh 用HEXファイル（変換後）
│       ├── rv32ui-p-add.hex
│       ├── rv32ui-p-sub.hex
│       └── ...
│
├── logs/                              ← Questaログ（自動生成・gitignore推奨）
│   ├── check_alu.log
│   ├── sim_alu.log
│   └── ...
│
└── sim/                               ← シミュレーション・変換スクリプト群
    ├── check.bat                      ← 単一ファイルの文法チェック
    ├── compile.bat                    ← 全体コンパイル（RTL + TB）
    ├── sim.bat                        ← ユニットテスト実行
    ├── riscv_tests.bat                ← riscv-tests 実行
    ├── questa_summary.py              ← Questaログフィルタリング・サマリー生成
    ├── elf2hex.bat                    ← ELF→HEX変換（WSL呼び出しラッパー）
    ├── elf2hex.sh                     ← ELF→HEX変換本体（WSL内で実行）
    └── bin2hex.py                     ← バイナリ→HEX変換（elf2hex.shから呼ばれる）
```

---

## riscv-tests の準備手順

ELFファイルを `$readmemh` 対応のHEXファイルに変換してから使用する。
変換は **一度だけ** 実施すればよい。

### Step 1: WSLにtoolchainをインストール（初回のみ）

```bash
sudo apt update
sudo apt install gcc-riscv64-unknown-elf
```

### Step 2: riscv-tests をビルド（WSL内）

```bash
cd /mnt/c/risc_v_rv32i
git clone https://github.com/riscv-software-src/riscv-tests
cd riscv-tests
git submodule update --init --recursive
autoconf
./configure --prefix=/mnt/c/risc_v_rv32i/riscv-tests
make isa
```

ビルド後、`riscv-tests/isa/` に `rv32ui-p-*` のELFファイルが生成される。

### Step 3: ELF → HEX 変換（Windowsのcmdから）

```bat
cd sim
elf2hex.bat
```

`riscv-tests/hex/` に `.hex` ファイルが生成されたら準備完了。

---

## アーキテクチャ仕様

### パイプラインステージ

| ステージ | 役割 |
|---|---|
| IF (Instruction Fetch) | PCに基づき命令メモリからフェッチ |
| ID (Instruction Decode) | デコード・レジスタ読み出し |
| EX (Execute) | ALU演算・分岐判定 |
| MEM (Memory Access) | データメモリの読み書き |
| WB (Write Back) | レジスタへの書き戻し |

### ハザード処理方針

| ハザード種別 | 対処方法 |
|---|---|
| データハザード（ALU→ALU） | フォワーディング（EX/MEMハザード） |
| データハザード（ロードユーズ） | 1サイクルストール + フォワーディング |
| 制御ハザード（分岐） | フラッシュ（分岐はEXステージで解決） |

### クロック・リセット

- クロック：`posedge clk`
- リセット：同期リセット、アクティブLow（`rst_n`）

---

## モジュール一覧と実装順序

依存関係に従い、以下の順番で実装すること。

```
1. alu.sv               （依存なし）
2. regfile.sv           （依存なし）
3. decoder.sv           （依存なし）
4. pipeline_regs.sv     （依存なし）
5. hazard_unit.sv       （decoder に依存）
6. rv32i_top.sv         （全モジュールに依存）
```

---

## 【重要】各モジュールの成果物ルール

モジュールを1つ実装するたびに、**必ず以下の3ファイルをセットで作成**すること。
いずれか1つでも欠けている場合は、そのモジュールの実装は未完了とみなす。

### 成果物セット（モジュールごと）

| ファイル | パス | 内容 |
|---|---|---|
| 設計仕様書 | `docs/spec/<module>_spec.md` | 仕様・ポート定義・動作説明 |
| RTL実装 | `rtl/<module>.sv` | SystemVerilogコード |
| テストベンチ | `tb/unit/<module>_tb.sv` | ユニットテスト |

### 設計仕様書（`_spec.md`）に必ず含める項目

```markdown
# <モジュール名> 設計仕様書

## 概要
モジュールの役割・責務を2〜3文で記述。

## ポート定義
| ポート名 | 方向 | ビット幅 | 説明 |
|---|---|---|---|
| clk | input | 1 | システムクロック |
| ...  | ...  | ... | ... |

## 機能仕様
各機能の動作を説明。真理値表・状態遷移図が必要な場合は記載。

## ハザード・エッジケース
このモジュールが関与するハザードやコーナーケースを列挙。

## テスト方針
ユニットテストで確認すべき項目を列挙。
```

---

## コーディング規約

### 命名規則

| 種別 | 規則 | 例 |
|---|---|---|
| 入力ポート | `_i` サフィックス | `alu_op_i` |
| 出力ポート | `_o` サフィックス | `result_o` |
| 内部レジスタ | `_r` サフィックス | `pc_r` |
| 内部ワイヤ | `_w` サフィックス | `alu_result_w` |
| パラメータ | 全大文字スネークケース | `DATA_WIDTH` |
| モジュール名 | スネークケース | `hazard_unit` |

### 設計ルール

- マジックナンバーは禁止。必ず `localparam` または `parameter` を使うこと
- 組み合わせ論理の `always` ブロックでは、センシティビティリストに `*` を使うこと
- ラッチを推定させる記述は禁止（`always_comb` で全出力に代入すること）
- 非同期リセットは使用禁止。同期リセット（`rst_n`）を使うこと
- `initial` ブロックはテストベンチ専用。RTLには使用禁止

---

## テストベンチ実装規約

### PASS/FAIL判定（全テストベンチに必須）

全てのテストベンチに以下のパターンを実装すること。
Questaエージェントはこの終了コードでPASS/FAILを判定する。

```systemverilog
// ファイル先頭付近
localparam string MODULE_NAME = "<module_name>";
int error_count = 0;

// テスト終了時（必須）
final begin
    if (error_count == 0) begin
        $display("*** UNIT TEST PASSED: %s ***", MODULE_NAME);
        $finish(0);
    end else begin
        $display("*** UNIT TEST FAILED: %s (%0d errors) ***",
                 MODULE_NAME, error_count);
        $finish(1);
    end
end
```

### アサーション

各テストベンチに `assert` によるチェックを必ず含めること。

```systemverilog
// アサーション記述例
assert (result_o === expected)
    else begin
        $error("FAIL: input=0x%08h, expected=0x%08h, got=0x%08h",
               input_val, expected, result_o);
        error_count++;
    end
```

---

## シミュレーション環境・実行手順

### 作業ディレクトリ

シミュレーション関連の操作は必ず `sim\` ディレクトリから実行すること。

### ステップ1：単一ファイルの文法チェック

```bat
cd sim
check.bat ..\rtl\<module>.sv
```

### ステップ2：モジュール単体コンパイル（RTL + TB）

```bat
cd sim
compile.bat <module>
```

### ステップ3：ユニットテスト実行

```bat
cd sim
sim.bat <module>
```

### ステップ4：全モジュール一括コンパイル

```bat
cd sim
compile.bat
```

### ステップ5：全ユニットテスト順次実行

```bat
cd sim
sim.bat all
```

### ステップ6：riscv-tests 実行（全ユニットテストPASS後のみ）

```bat
cd sim
riscv_tests.bat
```

---

## エージェント構成とフロー

### エージェント役割

| エージェント | 役割 |
|---|---|
| メイン（オーケストレーター） | 全体進捗管理・実装指示・エージェント間調整 |
| 実装エージェント | RTL・テストベンチ・設計仕様書の生成 |
| Questaエージェント | コンパイル・シミュレーション実行・ログサマリー生成 |
| レビューエージェント R1 | コーディングスタイル・可読性レビューと自動修正 |
| レビューエージェント R2 | パイプラインハザードロジックの論理検証 |
| レビューエージェント R3 | テストカバレッジ分析・不足アサーションの追加 |

### 開発フロー

```
モジュールごとに以下を繰り返す（実装順序: alu→regfile→decoder→pipeline_regs→hazard_unit→rv32i_top）:

  [実装エージェント]
    1. docs/spec/<module>_spec.md を確認（作成済みの場合は読むだけ）
    2. rtl/<module>.sv を実装
    3. tb/unit/<module>_tb.sv を実装

  [Questaエージェント]
    4. check.bat ..\rtl\<module>.sv でコンパイルチェック
       → FAIL: エラーサマリーを実装エージェントへフィードバック → 2へ戻る
       → PASS: 次へ
    5. compile.bat <module> でRTL+TBをコンパイル
       → FAIL: エラーサマリーを実装エージェントへフィードバック → 2へ戻る
       → PASS: 次へ
    6. sim.bat <module> でユニットテスト実行
       → FAIL: エラーサマリーを実装エージェントへフィードバック → 2へ戻る
       → PASS: 次のモジュールへ

全モジュール完了後:

  [Questaエージェント]
    7. riscv_tests.bat を実行
       → FAIL: 失敗したテスト名をメインへ報告 → 修正へ
       → PASS: 次へ

  [レビューエージェント R1 / R2 / R3]（並列実行）
    8. 全RTLをレビュー → docs/review_report.md に記録

  完了
```

### Questaエージェントのサマリー形式

Questaエージェントはログの生データをメインに渡さず、
以下の形式に整形してから返すこと。フルログは `logs/` に保存する。

```
──────────────────────────────────────
MODULE : <module_name>
STEP   : compile | simulation | riscv-tests
RESULT : PASSED | FAILED
ERRORS : <件数>
  - <ファイル>:<行>: <メッセージ>
WARNINGS: <件数> (詳細: logs\<logfile>)
──────────────────────────────────────
```

---

## 既知の警告

Questaが出力する警告のうち、設計上問題ないと判断したものは
`docs/known_warnings.md` に記録し、以後のレビューでは無視してよい。

---

## riscv-tests 合否判定

riscv-tests はテスト終了時に以下のアドレスへ書き込みを行う規約に従う。

| 値 | 意味 |
|---|---|
| `tohost == 1` | PASS |
| `tohost != 0 && tohost != 1` | FAIL（上位ビットにテスト番号） |

統合テストベンチはこの `tohost` 信号を監視してPASS/FAILを判定すること。
tohost のアドレスは `0x80001000`（riscv-tests デフォルト）。
