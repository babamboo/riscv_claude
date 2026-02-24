# RTL コードレビュー報告書

| 項目 | 内容 |
|---|---|
| レビュー日 | 2026-02-24 |
| レビュー対象 | `rtl/` 配下全 6 ファイル |
| レビュー観点 | R1: コーディングスタイル・命名規則・可読性 |
| 判定基準 | CLAUDE.md コーディング規約 |

---

## 1. 総合評価

| 評価 | 内容 |
|---|---|
| 全体判定 | **GOOD** - 高品質。致命的な規約違反なし |
| 修正済み | 3 件（自動修正適用・回帰テスト PASS 確認済み） |
| 推奨事項 | 2 件（将来改善を推奨） |
| 情報 | 2 件（問題なし、記録のみ） |

---

## 2. モジュール別レビュー結果

### 2.1 alu.sv

| 項目 | 判定 |
|---|---|
| 命名規則 (`_i`/`_o`) | PASS |
| マジックナンバー禁止 | PASS（`localparam ALU_*` 使用） |
| `always_comb` + 全出力代入 | PASS（`default` ケースあり） |
| `initial` ブロック不使用 | PASS |
| ラッチ推定リスク | なし |

**指摘事項: なし**

---

### 2.2 regfile.sv

| 項目 | 判定 |
|---|---|
| 命名規則 (`_i`/`_o`/`_r`) | PASS（`regs_r` レジスタサフィックス準拠） |
| マジックナンバー禁止 | PASS（`localparam NUM_REGS` 使用） |
| 同期リセット (`rst_n`) | PASS |
| `always_ff` / `always_comb` | PASS |
| `initial` ブロック不使用 | PASS |
| ラッチ推定リスク | なし |

**指摘事項: なし**

---

### 2.3 decoder.sv

| 項目 | 判定 |
|---|---|
| 命名規則 (`_i`/`_o`/`_w`) | PASS（`opcode_w`, `funct3_w` 等） |
| マジックナンバー禁止 | PASS（opcode, ALU, WB, MEM 全て `localparam`） |
| `always_comb` + 全出力代入 | PASS（冒頭デフォルト代入あり） |
| `initial` ブロック不使用 | PASS |
| ラッチ推定リスク | なし |

**指摘事項:**

#### [FIX-1] 冗長なデフォルト値再代入を削除（重要度: 低、修正済み）

- **修正前**: 各 opcode ケース内で、`always_comb` 冒頭のデフォルト値と同一の値（`mem_read_o = 1'b0` 等）を繰り返し代入していた
- **該当箇所**: `OP_R_TYPE`, `OP_I_ALU`, `OP_LOAD`, `OP_STORE`, `OP_BRANCH`, `OP_JAL`, `OP_JALR`, `OP_LUI`, `OP_AUIPC`（計 9 箇所）
- **問題点**: 各ケースで約 5〜9 行の冗長代入があり、**デフォルトとの差分が見えにくい**
- **修正内容**: デフォルト値と異なる信号のみ代入するよう整理。各ケースの行数を約 40% 削減
- **回帰テスト**: decoder_tb PASSED, rv32i_top_tb PASSED, riscv-tests (add) PASSED

#### [INFO-1] funct3/funct7 即値リテラル（重要度: 情報）

- `3'b000`（BEQ）、`7'b0000000`（funct7）等の ISA エンコーディング値がリテラルで記述されている
- RISC-V ISA 仕様で定義された固定値であり、コメントで命令名が付記されているため、可読性上は問題なし
- `localparam` 化するとかえって定義が膨大になり可読性が低下するため、**現状維持を推奨**

---

### 2.4 pipeline_regs.sv

| 項目 | 判定 |
|---|---|
| 命名規則 (`_i`/`_o`/`_r`) | PASS（`ifid_pc_r`, `idex_alu_op_r` 等） |
| 同期リセット (`rst_n`) | PASS |
| `always_ff` 使用 | PASS |
| `initial` ブロック不使用 | PASS |
| ラッチ推定リスク | なし |
| stall/flush 優先度 | 正しく文書化されている |

**指摘事項: なし**

---

### 2.5 hazard_unit.sv

| 項目 | 判定 |
|---|---|
| 命名規則 (`_i`/`_o`/`_w`) | PASS（`load_use_stall_w` 等） |
| マジックナンバー禁止 | PASS（`localparam FWD_*` 使用） |
| `always_comb` + 全出力代入 | PASS |
| 純粋組み合わせ論理 | PASS（クロック入力なし） |
| `initial` ブロック不使用 | PASS |
| ラッチ推定リスク | なし |

**指摘事項: なし**

---

### 2.6 rv32i_top.sv

| 項目 | 判定 |
|---|---|
| 命名規則 (`_i`/`_o`/`_r`/`_w`) | PASS（`pc_r`, `ex_forward_a_r`, 全ワイヤ `_w`） |
| マジックナンバー禁止 | FIX-2, FIX-3 で修正 |
| 同期リセット (`rst_n`) | PASS |
| `always_ff` / `always_comb` | PASS |
| `initial` ブロック不使用 | PASS |
| ラッチ推定リスク | なし（全 `always_comb` で default あり） |
| `parameter RESET_VECTOR` | PASS（全大文字スネークケース） |

**指摘事項:**

#### [FIX-2] マジックナンバー `32'd4`（PC増分）を `localparam` 化（重要度: 中、修正済み）

- **修正前**: `pc_r + 32'd4`, `ex_pc_w + 32'd4`
- **修正後**: `localparam logic [31:0] PC_INCR = 32'd4;` を定義し、`pc_r + PC_INCR` に統一
- **該当箇所**: 2 箇所（旧 L362, L482）

#### [FIX-3] マジックナンバー `~32'h1`（JALRアライメントマスク）を `localparam` 化（重要度: 中、修正済み）

- **修正前**: `ex_alu_result_w & ~32'h1`
- **修正後**: `localparam logic [31:0] JALR_ALIGN_MASK = ~32'h1;` を定義し使用
- **該当箇所**: 1 箇所（旧 L476）

#### [FIX-4] 未使用信号にドキュメントコメントを追加（重要度: 低、修正済み）

以下の信号はサブモジュール出力ポート接続のため宣言が必要だが、トップモジュール内で参照されていない。
将来の拡張（例外処理等）で使用予定であることをコメントで明示した。

| 信号名 | 接続元 | 備考 |
|---|---|---|
| `id_illegal_instr_w` | decoder | 将来の例外処理で使用予定 |
| `stall_id_w` | hazard_unit | `stall_if_w` と同値、ポート接続用 |
| `flush_ex_w` | hazard_unit | 実効制御は `stall_i` で代替 |

---

## 3. 推奨事項（将来改善）

### [REC-1] `localparam` 重複定義の共有パッケージ化（重要度: 中）

以下の `localparam` グループが複数モジュールで重複定義されている。
現状は値の一致が保証されているが、保守性の観点から共有パッケージの導入を推奨する。

| 定数グループ | 定義モジュール |
|---|---|
| `ALU_ADD` 〜 `ALU_AUIPC` (12種) | `alu.sv`, `decoder.sv`, `rv32i_top.sv`（1種のみ） |
| `WB_ALU` / `WB_MEM` / `WB_PC4` | `decoder.sv`, `rv32i_top.sv` |
| `MEM_BYTE` / `MEM_HALF` / `MEM_WORD` | `decoder.sv`, `rv32i_top.sv` |
| `FWD_REGFILE` / `FWD_MEM_STAGE` / `FWD_WB_STAGE` | `hazard_unit.sv`, `rv32i_top.sv` |

**推奨対応**: `rtl/rv32i_pkg.sv` を作成し、全定数を `package` として一元管理する

```systemverilog
package rv32i_pkg;
    // ALU operations
    localparam logic [3:0] ALU_ADD  = 4'b0000;
    // ... (以下同様)
endpackage
```

### [REC-2] ECALL/EBREAK/FENCE 命令の明示的デコード（重要度: 低）

- 現在 `decoder.sv` の `default` ケースで `illegal_instr_o = 1` としてシステム命令を不正命令扱い
- riscv-tests で ecall はテストベンチ側で別途処理（`ifdef RISCV_TEST`）しているため実害なし
- 将来の拡張時にはシステム命令の明示的デコードを検討

---

## 4. 回帰テスト結果

修正適用後、以下の全テストが PASS であることを確認した。

| テスト | 結果 |
|---|---|
| `decoder_tb` (ユニットテスト) | PASSED |
| `rv32i_top_tb` (統合テスト) | PASSED |
| `rv32ui-p-add` (riscv-tests) | PASSED |

---

## 5. 修正ファイル一覧

| ファイル | 修正内容 |
|---|---|
| `rtl/decoder.sv` | FIX-1: 冗長なデフォルト値再代入を削除（9 opcode ケース） |
| `rtl/rv32i_top.sv` | FIX-2: `PC_INCR` localparam 追加（2箇所置換） |
| `rtl/rv32i_top.sv` | FIX-3: `JALR_ALIGN_MASK` localparam 追加（1箇所置換） |
| `rtl/rv32i_top.sv` | FIX-4: 未使用信号 3 件にドキュメントコメント追加 |

---
---

# R3: テストカバレッジ分析・SVAアサーション追加

| 項目 | 内容 |
|---|---|
| レビュー日 | 2026-02-24 |
| レビュー対象 | `tb/` 配下全 6 テストベンチ |
| レビュー観点 | R3: テストカバレッジ分析・コーナーケース・SVA追加 |

---

## R3-1. 総合結果

| テストベンチ | 結果 | 追加テスト数 | 追加SVA数 |
|---|---|---|---|
| alu_tb.sv | PASSED | 0 (十分) | 0 (組み合わせ論理) |
| regfile_tb.sv | PASSED | +3 テスト | +3 SVA |
| decoder_tb.sv | PASSED | +5 テスト群 | 0 (組み合わせ論理) |
| hazard_unit_tb.sv | PASSED | +4 テスト | 0 (組み合わせ論理) |
| pipeline_regs_tb.sv | PASSED | +3 テスト | +3 SVA |
| rv32i_top_tb.sv | PASSED | +7 テスト | +3 SVA |

**合計: 追加テスト 22件、追加SVA 9件、全PASSED**

---

## R3-2. モジュール別分析

### R3-2.1 alu_tb.sv

**既存カバレッジ評価: 優良 - 追加不要**

- 全12演算を個別テスト（ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU/LUI/AUIPC）
- オーバーフロー・アンダーフロー・ラップアラウンドの境界値テスト済み
- シフト量上位ビット無視 (mod 32) テスト済み
- 未定義ALU op (4'b1100~4'b1111) デフォルト出力テスト済み
- ランダムテスト120パターン（全演算種別カバー）
- zero_o / negative_o フラグ検証済み
- 組み合わせ論理のためSVA（クロック同期プロパティ）不要

---

### R3-2.2 regfile_tb.sv

**既存カバレッジ評価: 良好**

既存テスト (10項目):
リセット / 全レジスタR/W / x0固定 / Write-First / 同一アドレス読み / リセットクリア / 上書き

**追加テスト (3項目):**

| # | テスト内容 | 対象コーナーケース |
|---|---|---|
| Test 11 | `rd_we_i=0` で書き込みが発生しないこと | 書き込みイネーブル無効時の動作 |
| Test 12 | x0への書き込みが他レジスタを破壊しないこと | x0書き込みの副作用 |
| Test 13 | 境界値 (0x00000000 / 0xFFFFFFFF) | データ値の境界 |

**追加SVA (3件):**

| SVA | プロパティ | 検証内容 |
|---|---|---|
| `p_x0_rs1_always_zero` | `rs1_addr_i==0 \|-> rs1_data_o==0` | x0読み出しポート1が常に0 |
| `p_x0_rs2_always_zero` | `rs2_addr_i==0 \|-> rs2_data_o==0` | x0読み出しポート2が常に0 |
| `p_x0_immune_to_write` | `rd_we_i && rd_addr_i==0 \|=> regs_r[0]==0` | x0への書き込みが無視される |

---

### R3-2.3 decoder_tb.sv

**既存カバレッジ評価: 良好**

既存テスト: R型全10命令 / I型ALU全9命令 / Load全5命令 / Store全3命令 / Branch全6命令 / JAL/JALR / LUI/AUIPC / 即値境界値 / NOP / 不正命令

**追加テスト (5群):**

| # | テスト内容 | 対象コーナーケース |
|---|---|---|
| SYSTEM opcode | ECALL/EBREAK/CSRRW → `illegal_instr_o=1` | 未実装SYSTEM命令の安全な拒否 |
| FENCE opcode | FENCE → `illegal_instr_o=1` | 未実装FENCE命令の安全な拒否 |
| Load funct3 | f3=110, 111 → illegal | Load未定義funct3の網羅 |
| Store funct3 | f3=100~111 → illegal | Store未定義funct3の網羅 |
| 相互排他・副作用 | 全合法命令で `!(mem_read && mem_write)` / illegal時に副作用なし | アーキテクチャ制約 |

---

### R3-2.4 hazard_unit_tb.sv

**既存カバレッジ評価: 良好**

既存テスト (21項目): ハザードなし / EX/MEM fwd / MEM/WB fwd / 優先度 / x0非fwd / ロードユーズ / 分岐フラッシュ / 同時発生

**追加テスト (4項目):**

| # | テスト内容 | 対象コーナーケース |
|---|---|---|
| Test 22 | ロードユーズ rs1+rs2 同時マッチ | 両ソースが同時にロード依存 |
| Test 23 | ジャンプ + フォワーディング同時 | 制御ハザードとデータハザードの並行 |
| Test 24 | ロードユーズ rs1 のみマッチ (rs2 不一致) | 片側のみのストール発生 |
| Test 25 | x31 でのフォワーディング | レジスタアドレス最大値の境界 |

---

### R3-2.5 pipeline_regs_tb.sv

**既存カバレッジ評価: 良好**

既存テスト (12項目): リセット / 4段通常伝搬 / ストール保持 / バブル挿入 / フラッシュ / stall+flush同時 / 多サイクル / MEM/WBフラッシュ非対象

**追加テスト (3項目):**

| # | テスト内容 | 対象コーナーケース |
|---|---|---|
| Test 13 | フラッシュ後の即時正常復帰 | 1サイクルフラッシュ→次サイクルロード |
| Test 14 | リセット中にstall_iアサート → リセット優先 | リセットとストールの優先順位 |
| Test 15 | ID/EXバブル時にデータフィールドもゼロ | 制御信号だけでなくデータもクリア確認 |

**追加SVA (3件):**

| SVA | プロパティ | 検証内容 |
|---|---|---|
| `p_ifid_hold_on_stall` | `stall && !flush \|=> id_pc==$past(id_pc)` | ストール時のIF/ID値保持 |
| `p_ifid_zero_on_flush` | `flush && !stall \|=> id_pc==0` | フラッシュ時のIF/IDゼロクリア |
| `p_idex_bubble_on_stall_or_flush` | `stall\|\|flush \|=> ex_reg_write==0 ...` | ストール/フラッシュ時のID/EXバブル |

---

### R3-2.6 rv32i_top_tb.sv (基本テストモード)

**既存カバレッジ評価: 基本的**

既存テスト (10項目): ADDI / ADD/SUB / SW/LW / ロードユーズ / BEQ(T/NT) / JAL / JALR / LUI / EX/MEMフォワーディング

**追加テスト (7項目):**

| # | テスト内容 | 対象コーナーケース |
|---|---|---|
| Test 11 | MEM/WBフォワーディング (2サイクルギャップ) | WBステージからのフォワーディング |
| Test 12 | BNE not-taken (等しい場合) | BNE命令の非分岐パス |
| Test 13 | BNE taken (異なる場合) | BNE命令の分岐パス |
| Test 14 | AUIPC | PC相対上位即値ロード |
| Test 15 | SB/LB/LBU バイトアクセス | バイト粒度のストア/ロード・符号拡張 |
| Test 16 | x0 as destination | 書き込み結果が無視されること |
| Test 17 | フォワーディングチェイン (3連続依存) | 連続命令のデータ依存連鎖 |

**追加SVA (3件):**

| SVA | プロパティ | 検証内容 |
|---|---|---|
| `p_x0_always_zero` | `regs_r[0] == 0` | x0が常に0（全サイクル監視） |
| `p_pc_aligned` | `imem_addr[1:0] == 2'b00` | PCの4バイトアラインメント |
| `p_dmem_no_rw_conflict` | `!(dmem_we && dmem_re)` | データメモリ読み書き同時禁止 |

---

## R3-3. 残存する未カバレッジ項目

以下は意図的に未カバレッジとしている項目:

| 項目 | 理由 |
|---|---|
| BLT/BGE/BLTU/BGEU 統合テスト | riscv-tests (41/42 PASS) でカバー済み |
| SH/LH/LHU ハーフワードアクセス | riscv-tests でカバー済み |
| SLLI/SRLI/SRAI 統合テスト | riscv-tests + alu_tb でカバー済み |
| AND/OR/XOR/SLT/SLTU R型統合テスト | riscv-tests でカバー済み |
| ミスアラインドアクセス | 非対応 (docs/known_warnings.md 参照) |
| CSR/ECALL/EBREAK/FENCE 実行 | 非実装（decoder_tbで不正命令検出を確認済み） |

---

## R3-4. SVAアサーション一覧

### regfile_tb.sv (3件)

```systemverilog
property p_x0_rs1_always_zero;
    @(posedge clk) disable iff (!rst_n)
    (rs1_addr_i == 5'd0) |-> (rs1_data_o == 32'b0);
endproperty

property p_x0_rs2_always_zero;
    @(posedge clk) disable iff (!rst_n)
    (rs2_addr_i == 5'd0) |-> (rs2_data_o == 32'b0);
endproperty

property p_x0_immune_to_write;
    @(posedge clk) disable iff (!rst_n)
    (rd_we_i && rd_addr_i == 5'd0) |=> (dut.regs_r[0] == 32'b0);
endproperty
```

### pipeline_regs_tb.sv (3件)

```systemverilog
property p_ifid_hold_on_stall;
    @(posedge clk) disable iff (!rst_n)
    (stall_i && !flush_i) |=> (id_pc_o == $past(id_pc_o)) &&
                                (id_instr_o == $past(id_instr_o));
endproperty

property p_ifid_zero_on_flush;
    @(posedge clk) disable iff (!rst_n)
    (flush_i && !stall_i) |=> (id_pc_o == 32'b0) && (id_instr_o == 32'b0);
endproperty

property p_idex_bubble_on_stall_or_flush;
    @(posedge clk) disable iff (!rst_n)
    (stall_i || flush_i) |=> (ex_reg_write_o == 1'b0) && (ex_branch_o == 1'b0) &&
                              (ex_jump_o == 1'b0) && (ex_mem_read_o == 1'b0) &&
                              (ex_mem_write_o == 1'b0);
endproperty
```

### rv32i_top_tb.sv (3件)

```systemverilog
property p_x0_always_zero;
    @(posedge clk) disable iff (!rst_n)
    (dut.u_regfile.regs_r[0] == 32'b0);
endproperty

property p_pc_aligned;
    @(posedge clk) disable iff (!rst_n)
    (imem_addr[1:0] == 2'b00);
endproperty

property p_dmem_no_rw_conflict;
    @(posedge clk) disable iff (!rst_n)
    !(dmem_we && dmem_re);
endproperty
```

---

## R3-5. 回帰テスト結果

| テスト | 結果 |
|---|---|
| alu_tb | PASSED (変更なし) |
| regfile_tb | PASSED (+3テスト, +3SVA) |
| decoder_tb | PASSED (+5テスト群) |
| hazard_unit_tb | PASSED (+4テスト) |
| pipeline_regs_tb | PASSED (+3テスト, +3SVA) |
| rv32i_top_tb (基本) | PASSED (+7テスト, +3SVA) |
| rv32i_top_tb (riscv-tests) | 41/42 PASSED (ma_data: 既知の制限) |
