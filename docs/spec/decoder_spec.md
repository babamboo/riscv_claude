# Decoder (Instruction Decoder) 設計仕様書

## 概要

IDステージで32bit命令語を解析し、制御信号・即値・レジスタアドレスを生成する
純粋な組み合わせ論理モジュールである。
RV32Iの全命令フォーマット（R/I/S/B/U/J型）に対応する。

---

## ポート定義

| ポート名         | 方向   | ビット幅 | 説明                             |
|------------------|--------|----------|----------------------------------|
| `instr_i`        | input  | 32       | 命令語（IFステージから）         |
| `rs1_addr_o`     | output | 5        | ソースレジスタ1 アドレス         |
| `rs2_addr_o`     | output | 5        | ソースレジスタ2 アドレス         |
| `rd_addr_o`      | output | 5        | デスティネーションレジスタアドレス|
| `imm_o`          | output | 32       | 符号拡張済み即値                 |
| `alu_op_o`       | output | 4        | ALU演算種別（ALU_OP_* 参照）     |
| `alu_src_b_o`    | output | 1        | ALUオペランドB選択（0:rs2, 1:imm）|
| `mem_read_o`     | output | 1        | データメモリ読み出しイネーブル   |
| `mem_write_o`    | output | 1        | データメモリ書き込みイネーブル   |
| `mem_size_o`     | output | 2        | メモリアクセスサイズ（MEM_SIZE_*）|
| `mem_signed_o`   | output | 1        | ロード符号拡張（1:符号付き）     |
| `reg_write_o`    | output | 1        | レジスタ書き込みイネーブル       |
| `wb_sel_o`       | output | 2        | WBデータ選択（WB_SEL_* 参照）    |
| `branch_o`       | output | 1        | 分岐命令フラグ                   |
| `branch_type_o`  | output | 3        | 分岐種別（funct3）               |
| `jump_o`         | output | 1        | ジャンプ命令フラグ（JAL/JALR）   |
| `jalr_o`         | output | 1        | JALR命令フラグ                   |
| `illegal_instr_o`| output | 1        | 未定義命令検出フラグ             |

---

## 命令フォーマットと即値生成

### RV32I 命令フォーマット

```
R型: [ funct7(7) | rs2(5) | rs1(5) | funct3(3) | rd(5)  | opcode(7) ]
I型: [ imm[11:0](12)      | rs1(5) | funct3(3) | rd(5)  | opcode(7) ]
S型: [ imm[11:5](7) | rs2(5) | rs1(5) | funct3(3) | imm[4:0](5) | opcode(7) ]
B型: [ imm[12|10:5](7) | rs2(5) | rs1(5) | funct3(3) | imm[4:1|11](5) | opcode(7) ]
U型: [ imm[31:12](20)                            | rd(5)  | opcode(7) ]
J型: [ imm[20|10:1|11|19:12](20)                 | rd(5)  | opcode(7) ]
```

### 即値の符号拡張

| フォーマット | 即値ビット構成                                             |
|--------------|------------------------------------------------------------|
| I型          | `{{20{instr[31]}}, instr[31:20]}`                          |
| S型          | `{{20{instr[31]}}, instr[31:25], instr[11:7]}`             |
| B型          | `{{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0}` |
| U型          | `{instr[31:12], 12'b0}`                                    |
| J型          | `{{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0}` |

---

## 制御信号テーブル

### WBデータ選択（`wb_sel_o`）

| 値   | パラメータ名   | 選択内容           |
|------|----------------|--------------------|
| 2'b00 | `WB_ALU`      | ALU演算結果        |
| 2'b01 | `WB_MEM`      | データメモリ読み出し|
| 2'b10 | `WB_PC4`      | PC+4（リンクアドレス）|

### メモリアクセスサイズ（`mem_size_o`）

| 値   | パラメータ名   | サイズ     | 対応命令             |
|------|----------------|------------|----------------------|
| 2'b00 | `MEM_BYTE`    | 8bit       | LB, LBU, SB         |
| 2'b01 | `MEM_HALF`    | 16bit      | LH, LHU, SH         |
| 2'b10 | `MEM_WORD`    | 32bit      | LW, SW              |

---

## 命令別制御信号一覧

| 命令    | opcode   | alu_op   | alu_src_b | mem_r | mem_w | reg_w | wb_sel | branch | jump |
|---------|----------|----------|-----------|-------|-------|-------|--------|--------|------|
| ADD     | 0110011  | ALU_ADD  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SUB     | 0110011  | ALU_SUB  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| AND     | 0110011  | ALU_AND  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| OR      | 0110011  | ALU_OR   | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| XOR     | 0110011  | ALU_XOR  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SLL     | 0110011  | ALU_SLL  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SRL     | 0110011  | ALU_SRL  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SRA     | 0110011  | ALU_SRA  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SLT     | 0110011  | ALU_SLT  | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SLTU    | 0110011  | ALU_SLTU | 0         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| ADDI    | 0010011  | ALU_ADD  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| ANDI    | 0010011  | ALU_AND  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| ORI     | 0010011  | ALU_OR   | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| XORI    | 0010011  | ALU_XOR  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SLLI    | 0010011  | ALU_SLL  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SRLI    | 0010011  | ALU_SRL  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SRAI    | 0010011  | ALU_SRA  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SLTI    | 0010011  | ALU_SLT  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| SLTIU   | 0010011  | ALU_SLTU | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| LW      | 0000011  | ALU_ADD  | 1         | 1     | 0     | 1     | WB_MEM | 0      | 0    |
| LH      | 0000011  | ALU_ADD  | 1         | 1     | 0     | 1     | WB_MEM | 0      | 0    |
| LB      | 0000011  | ALU_ADD  | 1         | 1     | 0     | 1     | WB_MEM | 0      | 0    |
| LHU     | 0000011  | ALU_ADD  | 1         | 1     | 0     | 1     | WB_MEM | 0      | 0    |
| LBU     | 0000011  | ALU_ADD  | 1         | 1     | 0     | 1     | WB_MEM | 0      | 0    |
| SW      | 0100011  | ALU_ADD  | 1         | 0     | 1     | 0     | -      | 0      | 0    |
| SH      | 0100011  | ALU_ADD  | 1         | 0     | 1     | 0     | -      | 0      | 0    |
| SB      | 0100011  | ALU_ADD  | 1         | 0     | 1     | 0     | -      | 0      | 0    |
| BEQ     | 1100011  | ALU_SUB  | 0         | 0     | 0     | 0     | -      | 1      | 0    |
| BNE     | 1100011  | ALU_SUB  | 0         | 0     | 0     | 0     | -      | 1      | 0    |
| BLT     | 1100011  | ALU_SLT  | 0         | 0     | 0     | 0     | -      | 1      | 0    |
| BGE     | 1100011  | ALU_SLT  | 0         | 0     | 0     | 0     | -      | 1      | 0    |
| BLTU    | 1100011  | ALU_SLTU | 0         | 0     | 0     | 0     | -      | 1      | 0    |
| BGEU    | 1100011  | ALU_SLTU | 0         | 0     | 0     | 0     | -      | 1      | 0    |
| JAL     | 1101111  | ALU_ADD  | 1         | 0     | 0     | 1     | WB_PC4 | 0      | 1    |
| JALR    | 1100111  | ALU_ADD  | 1         | 0     | 0     | 1     | WB_PC4 | 0      | 1    |
| LUI     | 0110111  | ALU_LUI  | 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |
| AUIPC   | 0010111  | ALU_AUIPC| 1         | 0     | 0     | 1     | WB_ALU | 0      | 0    |

---

## ハザード・エッジケース

| ケース | 内容 |
|--------|------|
| 未定義命令 | `illegal_instr_o = 1` を出力。他の制御信号は全て 0 |
| NOP (ADDI x0,x0,0) | `reg_write_o = 1` だが `rd_addr = 0` のため regfile で無視される |
| FENCE, ECALL, EBREAK | RV32I基本実装ではNOPとして扱ってよい |
| funct7 / funct3 の不正な組み合わせ | `illegal_instr_o = 1` を出力 |

---

## テスト方針

- 全47命令について制御信号の正しさをアサーションで確認する
- 各フォーマット（R/I/S/B/U/J型）の即値生成を境界値で確認する
- 未定義opcodeで `illegal_instr_o = 1` になることを確認する
- NOP命令が正しくデコードされることを確認する
