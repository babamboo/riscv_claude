// ============================================================
// pipeline_regs_tb.sv - Pipeline Registers ユニットテストベンチ
// RV32I 5段パイプライン IPコア
// ============================================================

`timescale 1ns/1ps

module pipeline_regs_tb;

    localparam string MODULE_NAME = "pipeline_regs";
    localparam int    CLK_PERIOD  = 10;
    int error_count = 0;

    // --------------------------------------------------------
    // DUT 信号
    // --------------------------------------------------------
    logic        clk, rst_n, stall_i, flush_i;

    // IF/ID
    logic [31:0] if_pc_i, if_instr_i;
    logic [31:0] id_pc_o, id_instr_o;

    // ID/EX inputs
    logic [31:0] id_pc_i, id_rs1_data_i, id_rs2_data_i, id_imm_i;
    logic [4:0]  id_rs1_addr_i, id_rs2_addr_i, id_rd_addr_i;
    logic [3:0]  id_alu_op_i;
    logic        id_alu_src_b_i, id_mem_read_i, id_mem_write_i;
    logic [1:0]  id_mem_size_i;
    logic        id_mem_signed_i, id_reg_write_i;
    logic [1:0]  id_wb_sel_i;
    logic        id_branch_i;
    logic [2:0]  id_branch_type_i;
    logic        id_jump_i, id_jalr_i;

    // ID/EX outputs (EX stage)
    logic [31:0] ex_pc_o, ex_rs1_data_o, ex_rs2_data_o, ex_imm_o;
    logic [4:0]  ex_rs1_addr_o, ex_rs2_addr_o, ex_rd_addr_o;
    logic [3:0]  ex_alu_op_o;
    logic        ex_alu_src_b_o, ex_mem_read_o, ex_mem_write_o;
    logic [1:0]  ex_mem_size_o;
    logic        ex_mem_signed_o, ex_reg_write_o;
    logic [1:0]  ex_wb_sel_o;
    logic        ex_branch_o;
    logic [2:0]  ex_branch_type_o;
    logic        ex_jump_o, ex_jalr_o;

    // EX/MEM inputs
    logic [31:0] ex_alu_result_i, ex_rs2_data_i;
    logic [4:0]  ex_rd_addr_i;
    logic        ex_mem_read_i, ex_mem_write_i;
    logic [1:0]  ex_mem_size_i;
    logic        ex_mem_signed_i, ex_reg_write_i;
    logic [1:0]  ex_wb_sel_i;
    logic [31:0] ex_pc4_i;

    // EX/MEM outputs (MEM stage)
    logic [31:0] mem_alu_result_o, mem_rs2_data_o;
    logic [4:0]  mem_rd_addr_o;
    logic        mem_mem_read_o, mem_mem_write_o;
    logic [1:0]  mem_mem_size_o;
    logic        mem_mem_signed_o, mem_reg_write_o;
    logic [1:0]  mem_wb_sel_o;
    logic [31:0] mem_pc4_o;

    // MEM/WB inputs
    logic [31:0] mem_alu_result_i, mem_read_data_i;
    logic [4:0]  mem_rd_addr_i;
    logic        mem_reg_write_i;
    logic [1:0]  mem_wb_sel_i;
    logic [31:0] mem_pc4_i;

    // MEM/WB outputs (WB stage)
    logic [31:0] wb_alu_result_o, wb_read_data_o;
    logic [4:0]  wb_rd_addr_o;
    logic        wb_reg_write_o;
    logic [1:0]  wb_wb_sel_o;
    logic [31:0] wb_pc4_o;

    // --------------------------------------------------------
    // DUT インスタンス
    // --------------------------------------------------------
    pipeline_regs dut (.*);

    // --------------------------------------------------------
    // クロック生成
    // --------------------------------------------------------
    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // --------------------------------------------------------
    // タスク
    // --------------------------------------------------------
    task automatic tick();
        @(posedge clk); #1;
    endtask

    task automatic chk1(input string n, input logic got, input logic exp);
        assert (got === exp) else begin
            $error("FAIL [%s]: exp=%0b got=%0b", n, exp, got);
            error_count++;
        end
    endtask

    task automatic chk5(input string n, input logic [4:0] got, input logic [4:0] exp);
        assert (got === exp) else begin
            $error("FAIL [%s]: exp=%05b got=%05b", n, exp, got);
            error_count++;
        end
    endtask

    task automatic chk32(input string n, input logic [31:0] got, input logic [31:0] exp);
        assert (got === exp) else begin
            $error("FAIL [%s]: exp=0x%08h got=0x%08h", n, exp, got);
            error_count++;
        end
    endtask

    // 全入力をデフォルト値（0）に初期化
    task automatic init_inputs();
        stall_i          = 1'b0;
        flush_i          = 1'b0;
        if_pc_i          = 32'b0;
        if_instr_i       = 32'b0;
        id_pc_i          = 32'b0;
        id_rs1_data_i    = 32'b0;
        id_rs2_data_i    = 32'b0;
        id_imm_i         = 32'b0;
        id_rs1_addr_i    = 5'b0;
        id_rs2_addr_i    = 5'b0;
        id_rd_addr_i     = 5'b0;
        id_alu_op_i      = 4'b0;
        id_alu_src_b_i   = 1'b0;
        id_mem_read_i    = 1'b0;
        id_mem_write_i   = 1'b0;
        id_mem_size_i    = 2'b0;
        id_mem_signed_i  = 1'b0;
        id_reg_write_i   = 1'b0;
        id_wb_sel_i      = 2'b0;
        id_branch_i      = 1'b0;
        id_branch_type_i = 3'b0;
        id_jump_i        = 1'b0;
        id_jalr_i        = 1'b0;
        ex_alu_result_i  = 32'b0;
        ex_rs2_data_i    = 32'b0;
        ex_rd_addr_i     = 5'b0;
        ex_mem_read_i    = 1'b0;
        ex_mem_write_i   = 1'b0;
        ex_mem_size_i    = 2'b0;
        ex_mem_signed_i  = 1'b0;
        ex_reg_write_i   = 1'b0;
        ex_wb_sel_i      = 2'b0;
        ex_pc4_i         = 32'b0;
        mem_alu_result_i = 32'b0;
        mem_read_data_i  = 32'b0;
        mem_rd_addr_i    = 5'b0;
        mem_reg_write_i  = 1'b0;
        mem_wb_sel_i     = 2'b0;
        mem_pc4_i        = 32'b0;
    endtask

    // --------------------------------------------------------
    // メインテスト
    // --------------------------------------------------------
    initial begin
        $display("=== pipeline_regs Unit Test Start ===");

        // ---- 初期化 & リセット ----
        init_inputs();
        rst_n = 1'b0;
        tick();
        rst_n = 1'b1;

        // ========================================================
        // Test 1: リセット後は全出力 = 0
        // ========================================================
        $display("-- Test 1: Reset --");
        chk32("rst.id_pc",         id_pc_o,         32'b0);
        chk32("rst.id_instr",      id_instr_o,      32'b0);
        chk32("rst.ex_pc",         ex_pc_o,         32'b0);
        chk32("rst.ex_rs1_data",   ex_rs1_data_o,   32'b0);
        chk1 ("rst.ex_reg_write",  ex_reg_write_o,  1'b0);
        chk1 ("rst.ex_branch",     ex_branch_o,     1'b0);
        chk1 ("rst.ex_jump",       ex_jump_o,       1'b0);
        chk32("rst.mem_alu_result",mem_alu_result_o,32'b0);
        chk1 ("rst.mem_reg_write", mem_reg_write_o, 1'b0);
        chk32("rst.wb_alu_result", wb_alu_result_o, 32'b0);
        chk1 ("rst.wb_reg_write",  wb_reg_write_o,  1'b0);

        // ========================================================
        // Test 2: IF/ID 通常伝搬
        // ========================================================
        $display("-- Test 2: IF/ID normal propagation --");
        if_pc_i    = 32'hDEAD_0010;
        if_instr_i = 32'hABCD_1234;
        tick();
        chk32("ifid.pc",    id_pc_o,    32'hDEAD_0010);
        chk32("ifid.instr", id_instr_o, 32'hABCD_1234);

        // ========================================================
        // Test 3: ID/EX 通常伝搬（全制御信号 + データ）
        // ========================================================
        $display("-- Test 3: ID/EX normal propagation --");
        id_pc_i          = 32'h0000_1000;
        id_rs1_data_i    = 32'hAAAA_1111;
        id_rs2_data_i    = 32'hBBBB_2222;
        id_imm_i         = 32'hFFFF_FFF8;  // -8 (sign-extended)
        id_rs1_addr_i    = 5'd10;
        id_rs2_addr_i    = 5'd11;
        id_rd_addr_i     = 5'd15;
        id_alu_op_i      = 4'b0001;         // ALU_SUB
        id_alu_src_b_i   = 1'b1;
        id_mem_read_i    = 1'b1;
        id_mem_write_i   = 1'b0;
        id_mem_size_i    = 2'b10;           // WORD
        id_mem_signed_i  = 1'b1;
        id_reg_write_i   = 1'b1;
        id_wb_sel_i      = 2'b01;           // WB_MEM
        id_branch_i      = 1'b0;
        id_branch_type_i = 3'b100;
        id_jump_i        = 1'b0;
        id_jalr_i        = 1'b0;
        tick();
        chk32("idex.pc",          ex_pc_o,          32'h0000_1000);
        chk32("idex.rs1_data",    ex_rs1_data_o,    32'hAAAA_1111);
        chk32("idex.rs2_data",    ex_rs2_data_o,    32'hBBBB_2222);
        chk32("idex.imm",         ex_imm_o,         32'hFFFF_FFF8);
        chk5 ("idex.rs1_addr",    ex_rs1_addr_o,    5'd10);
        chk5 ("idex.rs2_addr",    ex_rs2_addr_o,    5'd11);
        chk5 ("idex.rd_addr",     ex_rd_addr_o,     5'd15);
        assert (ex_alu_op_o      === 4'b0001) else begin $error("FAIL idex.alu_op"); error_count++; end
        chk1 ("idex.alu_src_b",  ex_alu_src_b_o,   1'b1);
        chk1 ("idex.mem_read",   ex_mem_read_o,    1'b1);
        chk1 ("idex.mem_write",  ex_mem_write_o,   1'b0);
        assert (ex_mem_size_o    === 2'b10)   else begin $error("FAIL idex.mem_size"); error_count++; end
        chk1 ("idex.mem_signed", ex_mem_signed_o,  1'b1);
        chk1 ("idex.reg_write",  ex_reg_write_o,   1'b1);
        assert (ex_wb_sel_o      === 2'b01)   else begin $error("FAIL idex.wb_sel"); error_count++; end
        chk1 ("idex.branch",     ex_branch_o,      1'b0);
        assert (ex_branch_type_o === 3'b100)  else begin $error("FAIL idex.btype"); error_count++; end
        chk1 ("idex.jump",       ex_jump_o,        1'b0);
        chk1 ("idex.jalr",       ex_jalr_o,        1'b0);

        // ========================================================
        // Test 4: EX/MEM 通常伝搬
        // ========================================================
        $display("-- Test 4: EX/MEM normal propagation --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;
        ex_alu_result_i = 32'hCAFE_BABE;
        ex_rs2_data_i   = 32'h1234_5678;
        ex_rd_addr_i    = 5'd7;
        ex_mem_read_i   = 1'b1;
        ex_mem_write_i  = 1'b0;
        ex_mem_size_i   = 2'b10;
        ex_mem_signed_i = 1'b1;
        ex_reg_write_i  = 1'b1;
        ex_wb_sel_i     = 2'b01;
        ex_pc4_i        = 32'h0000_1004;
        tick();
        chk32("exmem.alu_result", mem_alu_result_o, 32'hCAFE_BABE);
        chk32("exmem.rs2_data",   mem_rs2_data_o,   32'h1234_5678);
        chk5 ("exmem.rd_addr",    mem_rd_addr_o,    5'd7);
        chk1 ("exmem.mem_read",   mem_mem_read_o,   1'b1);
        chk1 ("exmem.mem_write",  mem_mem_write_o,  1'b0);
        assert (mem_mem_size_o   === 2'b10) else begin $error("FAIL exmem.size"); error_count++; end
        chk1 ("exmem.mem_signed", mem_mem_signed_o, 1'b1);
        chk1 ("exmem.reg_write",  mem_reg_write_o,  1'b1);
        assert (mem_wb_sel_o     === 2'b01) else begin $error("FAIL exmem.wb_sel"); error_count++; end
        chk32("exmem.pc4",        mem_pc4_o,        32'h0000_1004);

        // ========================================================
        // Test 5: MEM/WB 通常伝搬
        // ========================================================
        $display("-- Test 5: MEM/WB normal propagation --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;
        mem_alu_result_i = 32'hDEAD_BEEF;
        mem_read_data_i  = 32'h1111_2222;
        mem_rd_addr_i    = 5'd20;
        mem_reg_write_i  = 1'b1;
        mem_wb_sel_i     = 2'b10;
        mem_pc4_i        = 32'h0000_2008;
        tick();
        chk32("memwb.alu_result", wb_alu_result_o, 32'hDEAD_BEEF);
        chk32("memwb.read_data",  wb_read_data_o,  32'h1111_2222);
        chk5 ("memwb.rd_addr",    wb_rd_addr_o,    5'd20);
        chk1 ("memwb.reg_write",  wb_reg_write_o,  1'b1);
        assert (wb_wb_sel_o === 2'b10) else begin $error("FAIL memwb.wb_sel"); error_count++; end
        chk32("memwb.pc4",        wb_pc4_o,        32'h0000_2008);

        // ========================================================
        // Test 6: IF/ID ストール（値保持）
        // ========================================================
        $display("-- Test 6: IF/ID stall (hold) --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        // 1サイクル正常ロード
        if_pc_i    = 32'hAAAA_0100;
        if_instr_i = 32'h0000_0093;  // dummy instr
        tick();
        chk32("stall.ifid.pre_pc",    id_pc_o,    32'hAAAA_0100);
        chk32("stall.ifid.pre_instr", id_instr_o, 32'h0000_0093);

        // 次サイクル: 異なる入力 + stall_i=1 → 値保持
        if_pc_i    = 32'hBBBB_0200;
        if_instr_i = 32'hFFFF_FFFF;
        stall_i    = 1'b1;
        tick();
        chk32("stall.ifid.hold_pc",    id_pc_o,    32'hAAAA_0100);  // 保持
        chk32("stall.ifid.hold_instr", id_instr_o, 32'h0000_0093);  // 保持

        // stall 解除 → 新しい値をロード
        stall_i = 1'b0;
        tick();
        chk32("stall.ifid.rel_pc",    id_pc_o,    32'hBBBB_0200);
        chk32("stall.ifid.rel_instr", id_instr_o, 32'hFFFF_FFFF);

        // ========================================================
        // Test 7: ID/EX ストール時にバブル挿入
        // ========================================================
        $display("-- Test 7: ID/EX bubble on stall --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        // 1サイクル正常ロード
        id_reg_write_i = 1'b1;
        id_branch_i    = 1'b1;
        id_jump_i      = 1'b1;
        id_mem_read_i  = 1'b1;
        id_rd_addr_i   = 5'd5;
        id_rs1_data_i  = 32'hDEAD_0001;
        tick();
        chk1 ("stall.idex.pre_regw",  ex_reg_write_o, 1'b1);
        chk32("stall.idex.pre_data",  ex_rs1_data_o,  32'hDEAD_0001);

        // stall → ID/EX はバブル（全ゼロ）
        stall_i = 1'b1;
        tick();
        chk1 ("stall.idex.bubble_regw",  ex_reg_write_o, 1'b0);   // NOP
        chk1 ("stall.idex.bubble_branch",ex_branch_o,    1'b0);   // NOP
        chk1 ("stall.idex.bubble_jump",  ex_jump_o,      1'b0);   // NOP
        chk1 ("stall.idex.bubble_memr",  ex_mem_read_o,  1'b0);   // NOP
        chk5 ("stall.idex.bubble_rd",    ex_rd_addr_o,   5'd0);   // NOP

        // ========================================================
        // Test 8: フラッシュ（IF/ID + ID/EX NOP、EX/MEM は通常ラッチ）
        //   EX/MEM は flush 非対応。EXの命令（分岐/ジャンプ自身）は
        //   常に MEM→WB へ進み、JAL/JALRのリンクアドレスを保護する。
        // ========================================================
        $display("-- Test 8: Flush (IF/ID + ID/EX NOP, EX/MEM latch) --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        // 正常ロード
        if_pc_i         = 32'h1234_5678;
        if_instr_i      = 32'hABCD_EF01;
        id_reg_write_i  = 1'b1;
        id_branch_i     = 1'b1;
        id_rs1_data_i   = 32'h9876_5432;
        ex_reg_write_i  = 1'b1;
        ex_mem_write_i  = 1'b1;
        ex_alu_result_i = 32'hCAFE_0001;
        tick();
        // flush → IF/ID, ID/EX は NOP。EX/MEM は入力値をラッチ。
        flush_i = 1'b1;
        tick();
        chk32("flush.ifid.instr",    id_instr_o,      32'b0);
        chk1 ("flush.idex.reg_write",ex_reg_write_o,  1'b0);
        chk1 ("flush.idex.branch",   ex_branch_o,     1'b0);
        chk32("flush.idex.rs1_data", ex_rs1_data_o,   32'b0);
        // EX/MEM: flush非対応 → 入力値がそのままラッチされる
        chk1 ("flush.exmem.reg_write",mem_reg_write_o, 1'b1);
        chk1 ("flush.exmem.mem_write",mem_mem_write_o, 1'b1);
        chk32("flush.exmem.alu",     mem_alu_result_o, 32'hCAFE_0001);
        flush_i = 1'b0;

        // ========================================================
        // Test 9: stall+flush 同時 → stall 優先（IF/ID 保持）
        // ========================================================
        $display("-- Test 9: Stall+Flush simultaneous, stall wins for IF/ID --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        // 既知の値をロード
        if_pc_i    = 32'hAAAA_0004;
        if_instr_i = 32'h0000_1113;
        tick();
        chk32("sf.pre_pc",    id_pc_o,    32'hAAAA_0004);
        chk32("sf.pre_instr", id_instr_o, 32'h0000_1113);

        // 新しい入力で stall+flush 同時アサート
        if_pc_i    = 32'hCCCC_0008;
        if_instr_i = 32'hFFFF_0000;
        stall_i    = 1'b1;
        flush_i    = 1'b1;
        tick();
        // IF/ID: stall 優先 → 保持
        chk32("sf.ifid.hold_pc",    id_pc_o,    32'hAAAA_0004);
        chk32("sf.ifid.hold_instr", id_instr_o, 32'h0000_1113);
        // ID/EX: stall も flush もバブルを引き起こす → ゼロ
        chk1 ("sf.idex.bubble", ex_reg_write_o, 1'b0);
        // EX/MEM: flush非対応 → 入力値（= 0）をラッチ
        chk1 ("sf.exmem.bubble", mem_reg_write_o, 1'b0);
        stall_i = 1'b0;
        flush_i  = 1'b0;

        // ========================================================
        // Test 10: 多サイクルストール（IF/ID を複数サイクル保持）
        // ========================================================
        $display("-- Test 10: Multi-cycle stall --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        if_pc_i    = 32'h0000_CAFE;
        if_instr_i = 32'h0001_0013;
        tick();

        // 3サイクル連続ストール
        if_pc_i    = 32'hDEAD_DEAD;
        if_instr_i = 32'hBEEF_BEEF;
        stall_i    = 1'b1;
        repeat (3) tick();
        chk32("mstall.pc",    id_pc_o,    32'h0000_CAFE);  // 保持
        chk32("mstall.instr", id_instr_o, 32'h0001_0013);  // 保持
        stall_i = 1'b0;

        // ストール解除で新しい値をロード
        tick();
        chk32("mstall.rel_pc",    id_pc_o,    32'hDEAD_DEAD);
        chk32("mstall.rel_instr", id_instr_o, 32'hBEEF_BEEF);

        // ========================================================
        // Test 11: MEM/WB はフラッシュされないことを確認
        // ========================================================
        $display("-- Test 11: MEM/WB not flushed --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        mem_alu_result_i = 32'hFACE_FACE;
        mem_reg_write_i  = 1'b1;
        mem_rd_addr_i    = 5'd9;
        tick();
        chk32("memwb.nf.pre",       wb_alu_result_o, 32'hFACE_FACE);
        chk1 ("memwb.nf.regw_pre",  wb_reg_write_o,  1'b1);

        // flush してもMEM/WBは変化しない（次サイクルの入力値で更新される）
        flush_i          = 1'b1;
        mem_alu_result_i = 32'hAAAA_BBBB;
        mem_reg_write_i  = 1'b0;
        tick();
        flush_i = 1'b0;
        // MEM/WB は flush に関係なく mem_*_i の値をロードする
        chk32("memwb.nf.after_flush", wb_alu_result_o, 32'hAAAA_BBBB);
        chk1 ("memwb.nf.regw_after",  wb_reg_write_o,  1'b0);

        // ========================================================
        // Test 12: パイプライン 4 段の連続伝搬
        // ========================================================
        $display("-- Test 12: 4-stage pipeline propagation --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        // Cycle 1: IF→ID にロード
        if_pc_i    = 32'h0000_1000;
        if_instr_i = 32'h0000_0313;
        tick();
        chk32("pipe.c1.id_pc", id_pc_o, 32'h0000_1000);

        // Cycle 2: ID→EX にロード（同時に IF→ID も更新）
        id_pc_i       = 32'h0000_1000;
        id_reg_write_i = 1'b1;
        id_rd_addr_i  = 5'd6;
        if_pc_i       = 32'h0000_1004;
        if_instr_i    = 32'hBEEF_0000;
        tick();
        chk32("pipe.c2.ex_pc",   ex_pc_o,       32'h0000_1000);
        chk1 ("pipe.c2.reg_w",   ex_reg_write_o, 1'b1);
        chk5 ("pipe.c2.rd",      ex_rd_addr_o,   5'd6);
        chk32("pipe.c2.id_pc",   id_pc_o,       32'h0000_1004);

        // Cycle 3: EX→MEM にロード
        ex_alu_result_i = 32'hDEAD_C0DE;
        ex_reg_write_i  = 1'b1;
        ex_rd_addr_i    = 5'd6;
        ex_pc4_i        = 32'h0000_1004;
        tick();
        chk32("pipe.c3.mem_alu", mem_alu_result_o, 32'hDEAD_C0DE);
        chk1 ("pipe.c3.mem_regw",mem_reg_write_o,  1'b1);
        chk32("pipe.c3.mem_pc4", mem_pc4_o,        32'h0000_1004);

        // Cycle 4: MEM→WB にロード
        mem_alu_result_i = 32'hDEAD_C0DE;
        mem_reg_write_i  = 1'b1;
        mem_rd_addr_i    = 5'd6;
        mem_pc4_i        = 32'h0000_1004;
        tick();
        chk32("pipe.c4.wb_alu",  wb_alu_result_o, 32'hDEAD_C0DE);
        chk1 ("pipe.c4.wb_regw", wb_reg_write_o,  1'b1);
        chk5 ("pipe.c4.wb_rd",   wb_rd_addr_o,    5'd6);

        // ========================================================
        // Test 13: フラッシュ後の即時正常動作復帰
        // ========================================================
        $display("-- Test 13: Immediate recovery after flush --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        // フラッシュを1サイクルアサート
        if_pc_i    = 32'hAAAA_0000;
        if_instr_i = 32'hBBBB_0000;
        flush_i    = 1'b1;
        tick();
        chk32("recov.flush_pc",    id_pc_o,    32'b0);
        chk32("recov.flush_instr", id_instr_o, 32'b0);

        // 即座に解除 → 新しいデータをロード
        flush_i    = 1'b0;
        if_pc_i    = 32'hCCCC_0004;
        if_instr_i = 32'hDDDD_0004;
        tick();
        chk32("recov.post_pc",    id_pc_o,    32'hCCCC_0004);
        chk32("recov.post_instr", id_instr_o, 32'hDDDD_0004);

        // ========================================================
        // Test 14: リセット中にstall_iアサート → リセット優先
        // ========================================================
        $display("-- Test 14: Reset overrides stall --");
        stall_i    = 1'b1;
        rst_n      = 1'b0;
        if_pc_i    = 32'hDEAD_0000;
        if_instr_i = 32'hBEEF_0000;
        tick();
        chk32("rst_stall.pc",    id_pc_o,    32'b0);
        chk32("rst_stall.instr", id_instr_o, 32'b0);
        stall_i = 1'b0;
        rst_n   = 1'b1;

        // ========================================================
        // Test 15: ID/EXバブル時にデータフィールドもゼロ
        // ========================================================
        $display("-- Test 15: ID/EX bubble zeroes data fields --");
        init_inputs();
        rst_n = 1'b0; tick(); rst_n = 1'b1;

        id_pc_i       = 32'hAAAA_1234;
        id_rs1_data_i = 32'hBBBB_5678;
        id_imm_i      = 32'hCCCC_9ABC;
        id_rd_addr_i  = 5'd15;
        tick();
        chk32("bubble_pre.pc",  ex_pc_o,       32'hAAAA_1234);
        chk32("bubble_pre.imm", ex_imm_o,      32'hCCCC_9ABC);

        stall_i = 1'b1;
        tick();
        chk32("bubble.pc",       ex_pc_o,       32'b0);
        chk32("bubble.rs1_data", ex_rs1_data_o, 32'b0);
        chk32("bubble.imm",      ex_imm_o,      32'b0);
        chk5 ("bubble.rd_addr",  ex_rd_addr_o,  5'b0);
        stall_i = 1'b0;

        $display("=== pipeline_regs Unit Test End (errors=%0d) ===", error_count);
        $finish;
    end

    // ============================================================
    // SVA: ストール時 IF/ID は前の値を保持
    // ============================================================
    property p_ifid_hold_on_stall;
        @(posedge clk) disable iff (!rst_n)
        (stall_i && !flush_i) |=> (id_pc_o == $past(id_pc_o)) && (id_instr_o == $past(id_instr_o));
    endproperty
    assert property (p_ifid_hold_on_stall)
        else begin $error("SVA FAIL: IF/ID not held during stall"); error_count++; end

    // ============================================================
    // SVA: フラッシュ時（ストールなし） IF/ID はゼロ
    // ============================================================
    property p_ifid_zero_on_flush;
        @(posedge clk) disable iff (!rst_n)
        (flush_i && !stall_i) |=> (id_pc_o == 32'b0) && (id_instr_o == 32'b0);
    endproperty
    assert property (p_ifid_zero_on_flush)
        else begin $error("SVA FAIL: IF/ID not zeroed on flush"); error_count++; end

    // ============================================================
    // SVA: ストールまたはフラッシュ時、ID/EX 制御信号はゼロ
    // ============================================================
    property p_idex_bubble_on_stall_or_flush;
        @(posedge clk) disable iff (!rst_n)
        (stall_i || flush_i) |=> (ex_reg_write_o == 1'b0) && (ex_branch_o == 1'b0) &&
                                  (ex_jump_o == 1'b0) && (ex_mem_read_o == 1'b0) &&
                                  (ex_mem_write_o == 1'b0);
    endproperty
    assert property (p_idex_bubble_on_stall_or_flush)
        else begin $error("SVA FAIL: ID/EX not bubbled on stall/flush"); error_count++; end

    // --------------------------------------------------------
    // PASS/FAIL終了判定
    // --------------------------------------------------------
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

endmodule
