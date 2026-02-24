// ============================================================
// pipeline_regs.sv - パイプラインレジスタ群
// RV32I 5段パイプライン IPコア
//
// 構成: IF/ID, ID/EX, EX/MEM, MEM/WB の 4 段
// stall_i : IF/ID ホールド & ID/EX バブル挿入
// flush_i : IF/ID / ID/EX の制御信号を 0 クリア（NOP化）
//           EX/MEM は flush 非対応（EXの命令は常に MEM→WB へ通過）
// 同時アサート: stall が優先（IF/ID はホールド、ID/EX はフラッシュ）
// ============================================================

module pipeline_regs (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        stall_i,        // ストール信号（IF/ID ホールド、ID/EX バブル）
    input  logic        flush_i,        // フラッシュ信号（IF/ID・ID/EX・EX/MEM NOP化）

    // ============================================================
    // IF/ID パイプラインレジスタ
    // ============================================================
    input  logic [31:0] if_pc_i,
    input  logic [31:0] if_instr_i,
    output logic [31:0] id_pc_o,
    output logic [31:0] id_instr_o,

    // ============================================================
    // ID/EX パイプラインレジスタ
    // ============================================================
    input  logic [31:0] id_pc_i,
    input  logic [31:0] id_rs1_data_i,
    input  logic [31:0] id_rs2_data_i,
    input  logic [31:0] id_imm_i,
    input  logic [4:0]  id_rs1_addr_i,
    input  logic [4:0]  id_rs2_addr_i,
    input  logic [4:0]  id_rd_addr_i,
    input  logic [3:0]  id_alu_op_i,
    input  logic        id_alu_src_b_i,
    input  logic        id_mem_read_i,
    input  logic        id_mem_write_i,
    input  logic [1:0]  id_mem_size_i,
    input  logic        id_mem_signed_i,
    input  logic        id_reg_write_i,
    input  logic [1:0]  id_wb_sel_i,
    input  logic        id_branch_i,
    input  logic [2:0]  id_branch_type_i,
    input  logic        id_jump_i,
    input  logic        id_jalr_i,
    output logic [31:0] ex_pc_o,
    output logic [31:0] ex_rs1_data_o,
    output logic [31:0] ex_rs2_data_o,
    output logic [31:0] ex_imm_o,
    output logic [4:0]  ex_rs1_addr_o,
    output logic [4:0]  ex_rs2_addr_o,
    output logic [4:0]  ex_rd_addr_o,
    output logic [3:0]  ex_alu_op_o,
    output logic        ex_alu_src_b_o,
    output logic        ex_mem_read_o,
    output logic        ex_mem_write_o,
    output logic [1:0]  ex_mem_size_o,
    output logic        ex_mem_signed_o,
    output logic        ex_reg_write_o,
    output logic [1:0]  ex_wb_sel_o,
    output logic        ex_branch_o,
    output logic [2:0]  ex_branch_type_o,
    output logic        ex_jump_o,
    output logic        ex_jalr_o,

    // ============================================================
    // EX/MEM パイプラインレジスタ
    // ============================================================
    input  logic [31:0] ex_alu_result_i,
    input  logic [31:0] ex_rs2_data_i,
    input  logic [4:0]  ex_rd_addr_i,
    input  logic        ex_mem_read_i,
    input  logic        ex_mem_write_i,
    input  logic [1:0]  ex_mem_size_i,
    input  logic        ex_mem_signed_i,
    input  logic        ex_reg_write_i,
    input  logic [1:0]  ex_wb_sel_i,
    input  logic [31:0] ex_pc4_i,
    output logic [31:0] mem_alu_result_o,
    output logic [31:0] mem_rs2_data_o,
    output logic [4:0]  mem_rd_addr_o,
    output logic        mem_mem_read_o,
    output logic        mem_mem_write_o,
    output logic [1:0]  mem_mem_size_o,
    output logic        mem_mem_signed_o,
    output logic        mem_reg_write_o,
    output logic [1:0]  mem_wb_sel_o,
    output logic [31:0] mem_pc4_o,

    // ============================================================
    // MEM/WB パイプラインレジスタ
    // ============================================================
    input  logic [31:0] mem_alu_result_i,
    input  logic [31:0] mem_read_data_i,
    input  logic [4:0]  mem_rd_addr_i,
    input  logic        mem_reg_write_i,
    input  logic [1:0]  mem_wb_sel_i,
    input  logic [31:0] mem_pc4_i,
    output logic [31:0] wb_alu_result_o,
    output logic [31:0] wb_read_data_o,
    output logic [4:0]  wb_rd_addr_o,
    output logic        wb_reg_write_o,
    output logic [1:0]  wb_wb_sel_o,
    output logic [31:0] wb_pc4_o
);

    // ============================================================
    // IF/ID 内部レジスタ
    // ============================================================
    logic [31:0] ifid_pc_r;
    logic [31:0] ifid_instr_r;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            ifid_pc_r    <= 32'b0;
            ifid_instr_r <= 32'b0;
        end else if (stall_i) begin
            // ストール優先: 値を保持（更新しない）
        end else if (flush_i) begin
            // フラッシュ: NOP化（命令を 0 にして制御信号を無効化）
            ifid_pc_r    <= 32'b0;
            ifid_instr_r <= 32'b0;
        end else begin
            ifid_pc_r    <= if_pc_i;
            ifid_instr_r <= if_instr_i;
        end
    end

    assign id_pc_o    = ifid_pc_r;
    assign id_instr_o = ifid_instr_r;

    // ============================================================
    // ID/EX 内部レジスタ
    // ============================================================
    logic [31:0] idex_pc_r;
    logic [31:0] idex_rs1_data_r;
    logic [31:0] idex_rs2_data_r;
    logic [31:0] idex_imm_r;
    logic [4:0]  idex_rs1_addr_r;
    logic [4:0]  idex_rs2_addr_r;
    logic [4:0]  idex_rd_addr_r;
    logic [3:0]  idex_alu_op_r;
    logic        idex_alu_src_b_r;
    logic        idex_mem_read_r;
    logic        idex_mem_write_r;
    logic [1:0]  idex_mem_size_r;
    logic        idex_mem_signed_r;
    logic        idex_reg_write_r;
    logic [1:0]  idex_wb_sel_r;
    logic        idex_branch_r;
    logic [2:0]  idex_branch_type_r;
    logic        idex_jump_r;
    logic        idex_jalr_r;

    always_ff @(posedge clk) begin
        if (!rst_n || stall_i || flush_i) begin
            // リセット / ストール / フラッシュ → バブル挿入（全ゼロ）
            idex_pc_r          <= 32'b0;
            idex_rs1_data_r    <= 32'b0;
            idex_rs2_data_r    <= 32'b0;
            idex_imm_r         <= 32'b0;
            idex_rs1_addr_r    <= 5'b0;
            idex_rs2_addr_r    <= 5'b0;
            idex_rd_addr_r     <= 5'b0;
            idex_alu_op_r      <= 4'b0;
            idex_alu_src_b_r   <= 1'b0;
            idex_mem_read_r    <= 1'b0;
            idex_mem_write_r   <= 1'b0;
            idex_mem_size_r    <= 2'b0;
            idex_mem_signed_r  <= 1'b0;
            idex_reg_write_r   <= 1'b0;
            idex_wb_sel_r      <= 2'b0;
            idex_branch_r      <= 1'b0;
            idex_branch_type_r <= 3'b0;
            idex_jump_r        <= 1'b0;
            idex_jalr_r        <= 1'b0;
        end else begin
            idex_pc_r          <= id_pc_i;
            idex_rs1_data_r    <= id_rs1_data_i;
            idex_rs2_data_r    <= id_rs2_data_i;
            idex_imm_r         <= id_imm_i;
            idex_rs1_addr_r    <= id_rs1_addr_i;
            idex_rs2_addr_r    <= id_rs2_addr_i;
            idex_rd_addr_r     <= id_rd_addr_i;
            idex_alu_op_r      <= id_alu_op_i;
            idex_alu_src_b_r   <= id_alu_src_b_i;
            idex_mem_read_r    <= id_mem_read_i;
            idex_mem_write_r   <= id_mem_write_i;
            idex_mem_size_r    <= id_mem_size_i;
            idex_mem_signed_r  <= id_mem_signed_i;
            idex_reg_write_r   <= id_reg_write_i;
            idex_wb_sel_r      <= id_wb_sel_i;
            idex_branch_r      <= id_branch_i;
            idex_branch_type_r <= id_branch_type_i;
            idex_jump_r        <= id_jump_i;
            idex_jalr_r        <= id_jalr_i;
        end
    end

    assign ex_pc_o           = idex_pc_r;
    assign ex_rs1_data_o     = idex_rs1_data_r;
    assign ex_rs2_data_o     = idex_rs2_data_r;
    assign ex_imm_o          = idex_imm_r;
    assign ex_rs1_addr_o     = idex_rs1_addr_r;
    assign ex_rs2_addr_o     = idex_rs2_addr_r;
    assign ex_rd_addr_o      = idex_rd_addr_r;
    assign ex_alu_op_o       = idex_alu_op_r;
    assign ex_alu_src_b_o    = idex_alu_src_b_r;
    assign ex_mem_read_o     = idex_mem_read_r;
    assign ex_mem_write_o    = idex_mem_write_r;
    assign ex_mem_size_o     = idex_mem_size_r;
    assign ex_mem_signed_o   = idex_mem_signed_r;
    assign ex_reg_write_o    = idex_reg_write_r;
    assign ex_wb_sel_o       = idex_wb_sel_r;
    assign ex_branch_o       = idex_branch_r;
    assign ex_branch_type_o  = idex_branch_type_r;
    assign ex_jump_o         = idex_jump_r;
    assign ex_jalr_o         = idex_jalr_r;

    // ============================================================
    // EX/MEM 内部レジスタ
    // ============================================================
    logic [31:0] exmem_alu_result_r;
    logic [31:0] exmem_rs2_data_r;
    logic [4:0]  exmem_rd_addr_r;
    logic        exmem_mem_read_r;
    logic        exmem_mem_write_r;
    logic [1:0]  exmem_mem_size_r;
    logic        exmem_mem_signed_r;
    logic        exmem_reg_write_r;
    logic [1:0]  exmem_wb_sel_r;
    logic [31:0] exmem_pc4_r;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            // リセットのみクリア（フラッシュ対象外）
            // EXステージの命令（分岐/ジャンプ自身）は常に MEM→WB へ進む。
            // JAL/JALR のリンクアドレス書き戻しを保護するため flush 非対応。
            exmem_alu_result_r <= 32'b0;
            exmem_rs2_data_r   <= 32'b0;
            exmem_rd_addr_r    <= 5'b0;
            exmem_mem_read_r   <= 1'b0;
            exmem_mem_write_r  <= 1'b0;
            exmem_mem_size_r   <= 2'b0;
            exmem_mem_signed_r <= 1'b0;
            exmem_reg_write_r  <= 1'b0;
            exmem_wb_sel_r     <= 2'b0;
            exmem_pc4_r        <= 32'b0;
        end else begin
            exmem_alu_result_r <= ex_alu_result_i;
            exmem_rs2_data_r   <= ex_rs2_data_i;
            exmem_rd_addr_r    <= ex_rd_addr_i;
            exmem_mem_read_r   <= ex_mem_read_i;
            exmem_mem_write_r  <= ex_mem_write_i;
            exmem_mem_size_r   <= ex_mem_size_i;
            exmem_mem_signed_r <= ex_mem_signed_i;
            exmem_reg_write_r  <= ex_reg_write_i;
            exmem_wb_sel_r     <= ex_wb_sel_i;
            exmem_pc4_r        <= ex_pc4_i;
        end
    end

    assign mem_alu_result_o = exmem_alu_result_r;
    assign mem_rs2_data_o   = exmem_rs2_data_r;
    assign mem_rd_addr_o    = exmem_rd_addr_r;
    assign mem_mem_read_o   = exmem_mem_read_r;
    assign mem_mem_write_o  = exmem_mem_write_r;
    assign mem_mem_size_o   = exmem_mem_size_r;
    assign mem_mem_signed_o = exmem_mem_signed_r;
    assign mem_reg_write_o  = exmem_reg_write_r;
    assign mem_wb_sel_o     = exmem_wb_sel_r;
    assign mem_pc4_o        = exmem_pc4_r;

    // ============================================================
    // MEM/WB 内部レジスタ（flush なし）
    // ============================================================
    logic [31:0] memwb_alu_result_r;
    logic [31:0] memwb_read_data_r;
    logic [4:0]  memwb_rd_addr_r;
    logic        memwb_reg_write_r;
    logic [1:0]  memwb_wb_sel_r;
    logic [31:0] memwb_pc4_r;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            memwb_alu_result_r <= 32'b0;
            memwb_read_data_r  <= 32'b0;
            memwb_rd_addr_r    <= 5'b0;
            memwb_reg_write_r  <= 1'b0;
            memwb_wb_sel_r     <= 2'b0;
            memwb_pc4_r        <= 32'b0;
        end else begin
            memwb_alu_result_r <= mem_alu_result_i;
            memwb_read_data_r  <= mem_read_data_i;
            memwb_rd_addr_r    <= mem_rd_addr_i;
            memwb_reg_write_r  <= mem_reg_write_i;
            memwb_wb_sel_r     <= mem_wb_sel_i;
            memwb_pc4_r        <= mem_pc4_i;
        end
    end

    assign wb_alu_result_o = memwb_alu_result_r;
    assign wb_read_data_o  = memwb_read_data_r;
    assign wb_rd_addr_o    = memwb_rd_addr_r;
    assign wb_reg_write_o  = memwb_reg_write_r;
    assign wb_wb_sel_o     = memwb_wb_sel_r;
    assign wb_pc4_o        = memwb_pc4_r;

endmodule
