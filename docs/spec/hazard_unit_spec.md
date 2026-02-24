# Hazard Unit 設計仕様書

## 概要

5段パイプラインにおけるデータハザードと制御ハザードを検出・解決するモジュールである。
フォワーディングパスの選択信号、パイプラインストール信号、フラッシュ信号を生成する
純粋な組み合わせ論理回路である。

---

## ポート定義

| ポート名              | 方向   | ビット幅 | 説明                                      |
|-----------------------|--------|----------|-------------------------------------------|
| `id_rs1_addr_i`       | input  | 5        | IDステージ rs1 アドレス                   |
| `id_rs2_addr_i`       | input  | 5        | IDステージ rs2 アドレス                   |
| `ex_rd_addr_i`        | input  | 5        | EXステージ rd アドレス                    |
| `ex_reg_write_i`      | input  | 1        | EXステージ レジスタ書き込みイネーブル     |
| `ex_mem_read_i`       | input  | 1        | EXステージ メモリ読み出しイネーブル       |
| `mem_rd_addr_i`       | input  | 5        | MEMステージ rd アドレス                   |
| `mem_reg_write_i`     | input  | 1        | MEMステージ レジスタ書き込みイネーブル    |
| `branch_taken_i`      | input  | 1        | EXステージ 分岐成立フラグ                 |
| `jump_i`              | input  | 1        | EXステージ ジャンプ命令フラグ             |
| `forward_a_o`         | output | 2        | ALUオペランドA フォワーディング選択       |
| `forward_b_o`         | output | 2        | ALUオペランドB フォワーディング選択       |
| `stall_if_o`          | output | 1        | IFステージ ストール信号                   |
| `stall_id_o`          | output | 1        | IDステージ ストール信号                   |
| `flush_id_o`          | output | 1        | ID/EXパイプラインレジスタ フラッシュ信号  |
| `flush_ex_o`          | output | 1        | EX/MEMパイプラインレジスタ フラッシュ信号 |

---

## 機能仕様

### フォワーディング選択（`forward_a_o` / `forward_b_o`）

| 値    | パラメータ名      | フォワーディング元   |
|-------|-------------------|----------------------|
| 2'b00 | `FWD_REGFILE`     | レジスタファイル（通常）|
| 2'b01 | `FWD_MEM_STAGE`   | MEMステージ出力      |
| 2'b10 | `FWD_WB_STAGE`    | WBステージ出力       |

#### EX/MEMハザード（1サイクル前の結果をフォワード）
```
条件:
  ex_reg_write_i == 1
  && ex_rd_addr_i != 0
  && ex_rd_addr_i == id_rs1_addr_i (またはrs2)
→ forward_a_o = FWD_MEM_STAGE
```

#### MEM/WBハザード（2サイクル前の結果をフォワード）
```
条件:
  mem_reg_write_i == 1
  && mem_rd_addr_i != 0
  && mem_rd_addr_i == id_rs1_addr_i (またはrs2)
  && !(EX/MEMハザード条件が成立している)  ← EX/MEMが優先
→ forward_a_o = FWD_WB_STAGE
```

---

### ロードユーズハザード（ストール）

LW命令の直後に同レジスタを使用する場合、1サイクルストールが必要。

```
条件:
  ex_mem_read_i == 1
  && ex_rd_addr_i != 0
  && (ex_rd_addr_i == id_rs1_addr_i || ex_rd_addr_i == id_rs2_addr_i)
→ stall_if_o = 1
   stall_id_o = 1
   flush_ex_o = 1  ← EXステージにバブルを挿入
```

---

### 制御ハザード（分岐・ジャンプ）

分岐はEXステージで解決するため、IF・IDの2ステージをフラッシュする。

```
分岐成立時:
  branch_taken_i == 1
→ flush_id_o = 1   ← IDステージをバブルに
  flush_ex_o = 1   ← EXステージをバブルに（fetch済みの2命令を破棄）

ジャンプ命令（JAL/JALR）:
  jump_i == 1
→ flush_id_o = 1
  flush_ex_o = 1
```

---

## ハザード優先順位

複数のハザードが同時に発生した場合の優先順位：

```
1. ロードユーズ（ストール）     ← 最優先
2. EX/MEMフォワーディング       ← EX/MEMハザード
3. MEM/WBフォワーディング       ← EX/MEMが成立しない場合のみ
4. 制御ハザード（フラッシュ）
```

---

## ハザード・エッジケース

| ケース | 内容 |
|--------|------|
| rd == x0 へのフォワーディング | x0は常に0のため、フォワーディング不要（条件に `rd != 0` を含める）|
| ロードユーズ + 分岐 | ストールを優先。フラッシュは次サイクル |
| 連続ロードユーズ | LD→LD→USE：2サイクルストールではなく1サイクルずつ判定する |
| フォワーディング元が x0 | `mem_rd_addr == 0` はフォワード不要 |
| EX/MEM と MEM/WB の同時ヒット | EX/MEM（より新しい値）を優先する |
| NOP直後の命令 | NOPは `reg_write=1, rd=x0` のためハザード発生しない |

---

## テスト方針

- EX/MEMフォワーディング（ALU→ALU 連続命令）を確認する
- MEM/WBフォワーディング（2命令後の依存）を確認する
- EX/MEM と MEM/WB の同時ヒットで EX/MEM が優先されることを確認する
- ロードユーズハザードで1サイクルストールが発生することを確認する
- 分岐成立時に2ステージフラッシュされることを確認する
- x0 への書き込みではフォワーディングが発生しないことを確認する
