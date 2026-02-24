// ============================================================
// hazard_unit_tb.sv - Hazard Unit ユニットテストベンチ
// RV32I 5段パイプライン IPコア
//
// 純粋な組み合わせ論理のため、クロック不使用（#1 で伝播待ち）
// ============================================================

`timescale 1ns/1ps

module hazard_unit_tb;

    localparam string MODULE_NAME = "hazard_unit";
    int error_count = 0;

    // --------------------------------------------------------
    // フォワーディング定数
    // --------------------------------------------------------
    localparam logic [1:0] FWD_REGFILE   = 2'b00;
    localparam logic [1:0] FWD_MEM_STAGE = 2'b01;
    localparam logic [1:0] FWD_WB_STAGE  = 2'b10;

    // --------------------------------------------------------
    // DUT接続
    // --------------------------------------------------------
    logic [4:0] id_rs1_addr_i;
    logic [4:0] id_rs2_addr_i;
    logic [4:0] ex_rd_addr_i;
    logic       ex_reg_write_i;
    logic       ex_mem_read_i;
    logic [4:0] mem_rd_addr_i;
    logic       mem_reg_write_i;
    logic       branch_taken_i;
    logic       jump_i;

    logic [1:0] forward_a_o;
    logic [1:0] forward_b_o;
    logic       stall_if_o;
    logic       stall_id_o;
    logic       flush_id_o;
    logic       flush_ex_o;

    hazard_unit dut (
        .id_rs1_addr_i  (id_rs1_addr_i),
        .id_rs2_addr_i  (id_rs2_addr_i),
        .ex_rd_addr_i   (ex_rd_addr_i),
        .ex_reg_write_i (ex_reg_write_i),
        .ex_mem_read_i  (ex_mem_read_i),
        .mem_rd_addr_i  (mem_rd_addr_i),
        .mem_reg_write_i(mem_reg_write_i),
        .branch_taken_i (branch_taken_i),
        .jump_i         (jump_i),
        .forward_a_o    (forward_a_o),
        .forward_b_o    (forward_b_o),
        .stall_if_o     (stall_if_o),
        .stall_id_o     (stall_id_o),
        .flush_id_o     (flush_id_o),
        .flush_ex_o     (flush_ex_o)
    );

    // --------------------------------------------------------
    // タスク: 入力初期化
    // --------------------------------------------------------
    task automatic init_inputs();
        id_rs1_addr_i   = 5'b0;
        id_rs2_addr_i   = 5'b0;
        ex_rd_addr_i    = 5'b0;
        ex_reg_write_i  = 1'b0;
        ex_mem_read_i   = 1'b0;
        mem_rd_addr_i   = 5'b0;
        mem_reg_write_i = 1'b0;
        branch_taken_i  = 1'b0;
        jump_i          = 1'b0;
    endtask

    // 1ビットチェック
    task automatic chk1(
        input string label,
        input logic   actual,
        input logic   expected
    );
        assert (actual === expected)
            else begin
                $error("FAIL %s: expected=%0b got=%0b", label, expected, actual);
                error_count++;
            end
    endtask

    // 2ビットチェック
    task automatic chk2(
        input string  label,
        input logic [1:0] actual,
        input logic [1:0] expected
    );
        assert (actual === expected)
            else begin
                $error("FAIL %s: expected=2'b%02b got=2'b%02b",
                       label, expected, actual);
                error_count++;
            end
    endtask

    // 全出力チェック（fwd_a, fwd_b, stall_if, stall_id, flush_id, flush_ex）
    task automatic chk_all(
        input string      label,
        input logic [1:0] exp_fwd_a,
        input logic [1:0] exp_fwd_b,
        input logic       exp_stall_if,
        input logic       exp_stall_id,
        input logic       exp_flush_id,
        input logic       exp_flush_ex
    );
        chk2({label, ".fwd_a"},    forward_a_o, exp_fwd_a);
        chk2({label, ".fwd_b"},    forward_b_o, exp_fwd_b);
        chk1({label, ".stall_if"}, stall_if_o,  exp_stall_if);
        chk1({label, ".stall_id"}, stall_id_o,  exp_stall_id);
        chk1({label, ".flush_id"}, flush_id_o,  exp_flush_id);
        chk1({label, ".flush_ex"}, flush_ex_o,  exp_flush_ex);
    endtask

    // --------------------------------------------------------
    // メインテスト
    // --------------------------------------------------------
    initial begin
        $display("=== hazard_unit Unit Test Start ===");
        init_inputs();
        #1;

        // ---- Test 1: ハザードなし ----
        $display("-- Test 1: No hazard --");
        chk_all("no_hazard", FWD_REGFILE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 2: EX/MEMフォワーディング rs1 ----
        $display("-- Test 2: EX/MEM forwarding rs1 --");
        init_inputs();
        ex_rd_addr_i   = 5'd3;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd3;
        id_rs2_addr_i  = 5'd7;
        #1;
        chk_all("exmem_fwd_a", FWD_MEM_STAGE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 3: EX/MEMフォワーディング rs2 ----
        $display("-- Test 3: EX/MEM forwarding rs2 --");
        init_inputs();
        ex_rd_addr_i   = 5'd5;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd2;
        id_rs2_addr_i  = 5'd5;
        #1;
        chk_all("exmem_fwd_b", FWD_REGFILE, FWD_MEM_STAGE, 0, 0, 0, 0);

        // ---- Test 4: EX/MEMフォワーディング rs1 + rs2 両方 ----
        $display("-- Test 4: EX/MEM forwarding both rs1 and rs2 --");
        init_inputs();
        ex_rd_addr_i   = 5'd4;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd4;
        id_rs2_addr_i  = 5'd4;
        #1;
        chk_all("exmem_fwd_ab", FWD_MEM_STAGE, FWD_MEM_STAGE, 0, 0, 0, 0);

        // ---- Test 5: MEM/WBフォワーディング rs1 ----
        $display("-- Test 5: MEM/WB forwarding rs1 --");
        init_inputs();
        mem_rd_addr_i   = 5'd6;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd6;
        id_rs2_addr_i   = 5'd1;
        #1;
        chk_all("memwb_fwd_a", FWD_WB_STAGE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 6: MEM/WBフォワーディング rs2 ----
        $display("-- Test 6: MEM/WB forwarding rs2 --");
        init_inputs();
        mem_rd_addr_i   = 5'd8;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd2;
        id_rs2_addr_i   = 5'd8;
        #1;
        chk_all("memwb_fwd_b", FWD_REGFILE, FWD_WB_STAGE, 0, 0, 0, 0);

        // ---- Test 7: EX/MEM と MEM/WB 同一アドレス → EX/MEM 優先 ----
        $display("-- Test 7: EX/MEM priority over MEM/WB (same rd) --");
        init_inputs();
        ex_rd_addr_i    = 5'd3;
        ex_reg_write_i  = 1'b1;
        mem_rd_addr_i   = 5'd3;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd3;
        id_rs2_addr_i   = 5'd3;
        #1;
        chk_all("exmem_priority", FWD_MEM_STAGE, FWD_MEM_STAGE, 0, 0, 0, 0);

        // ---- Test 8: EX/MEM rs1 + MEM/WB rs2（異アドレス） ----
        $display("-- Test 8: EX/MEM for rs1, MEM/WB for rs2 (diff addr) --");
        init_inputs();
        ex_rd_addr_i    = 5'd3;
        ex_reg_write_i  = 1'b1;
        mem_rd_addr_i   = 5'd7;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd3;
        id_rs2_addr_i   = 5'd7;
        #1;
        chk_all("mixed_fwd_ab", FWD_MEM_STAGE, FWD_WB_STAGE, 0, 0, 0, 0);

        // ---- Test 9: MEM/WB rs1 + EX/MEM rs2（異アドレス） ----
        $display("-- Test 9: MEM/WB for rs1, EX/MEM for rs2 --");
        init_inputs();
        ex_rd_addr_i    = 5'd8;
        ex_reg_write_i  = 1'b1;
        mem_rd_addr_i   = 5'd2;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd2;
        id_rs2_addr_i   = 5'd8;
        #1;
        chk_all("mixed_fwd_ba", FWD_WB_STAGE, FWD_MEM_STAGE, 0, 0, 0, 0);

        // ---- Test 10: ex_rd = x0 → フォワードしない ----
        $display("-- Test 10: No forward when ex_rd=x0 --");
        init_inputs();
        ex_rd_addr_i   = 5'd0;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd0;
        id_rs2_addr_i  = 5'd0;
        #1;
        chk_all("no_fwd_x0_ex", FWD_REGFILE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 11: mem_rd = x0 → フォワードしない ----
        $display("-- Test 11: No forward when mem_rd=x0 --");
        init_inputs();
        mem_rd_addr_i   = 5'd0;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd0;
        id_rs2_addr_i   = 5'd0;
        #1;
        chk_all("no_fwd_x0_mem", FWD_REGFILE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 12: reg_write=0 → フォワードしない ----
        $display("-- Test 12: No forward when reg_write=0 --");
        init_inputs();
        ex_rd_addr_i    = 5'd5;
        ex_reg_write_i  = 1'b0;
        mem_rd_addr_i   = 5'd5;
        mem_reg_write_i = 1'b0;
        id_rs1_addr_i   = 5'd5;
        id_rs2_addr_i   = 5'd5;
        #1;
        chk_all("no_fwd_regwrite0", FWD_REGFILE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 13: ロードユーズストール（rs1） ----
        $display("-- Test 13: Load-use stall (rs1) --");
        init_inputs();
        ex_rd_addr_i   = 5'd7;
        ex_mem_read_i  = 1'b1;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd7;
        id_rs2_addr_i  = 5'd2;
        #1;
        chk1("load_use_rs1.stall_if", stall_if_o, 1'b1);
        chk1("load_use_rs1.stall_id", stall_id_o, 1'b1);
        chk1("load_use_rs1.flush_ex", flush_ex_o, 1'b1);
        chk1("load_use_rs1.flush_id", flush_id_o, 1'b0);

        // ---- Test 14: ロードユーズストール（rs2） ----
        $display("-- Test 14: Load-use stall (rs2) --");
        init_inputs();
        ex_rd_addr_i   = 5'd9;
        ex_mem_read_i  = 1'b1;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd1;
        id_rs2_addr_i  = 5'd9;
        #1;
        chk1("load_use_rs2.stall_if", stall_if_o, 1'b1);
        chk1("load_use_rs2.stall_id", stall_id_o, 1'b1);
        chk1("load_use_rs2.flush_ex", flush_ex_o, 1'b1);
        chk1("load_use_rs2.flush_id", flush_id_o, 1'b0);

        // ---- Test 15: ex_rd=x0 → ロードユーズなし ----
        $display("-- Test 15: No load-use when ex_rd=x0 --");
        init_inputs();
        ex_rd_addr_i  = 5'd0;
        ex_mem_read_i = 1'b1;
        id_rs1_addr_i = 5'd0;
        id_rs2_addr_i = 5'd0;
        #1;
        chk_all("no_load_use_x0", FWD_REGFILE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 16: ex_mem_read=0 → ロードユーズなし（EX/MEM fwd のみ） ----
        $display("-- Test 16: No load-use when mem_read=0 (EX/MEM fwd only) --");
        init_inputs();
        ex_rd_addr_i   = 5'd5;
        ex_mem_read_i  = 1'b0;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd5;
        id_rs2_addr_i  = 5'd5;
        #1;
        chk1("no_load_use_mem0.stall_if", stall_if_o, 1'b0);
        chk1("no_load_use_mem0.stall_id", stall_id_o, 1'b0);
        chk1("no_load_use_mem0.flush_ex", flush_ex_o, 1'b0);
        chk2("no_load_use_mem0.fwd_a",    forward_a_o, FWD_MEM_STAGE);
        chk2("no_load_use_mem0.fwd_b",    forward_b_o, FWD_MEM_STAGE);

        // ---- Test 17: 分岐成立 → flush_id + flush_ex ----
        $display("-- Test 17: Branch taken --");
        init_inputs();
        branch_taken_i = 1'b1;
        #1;
        chk_all("branch_taken", FWD_REGFILE, FWD_REGFILE, 0, 0, 1, 1);

        // ---- Test 18: ジャンプ → flush_id + flush_ex ----
        $display("-- Test 18: Jump --");
        init_inputs();
        jump_i = 1'b1;
        #1;
        chk_all("jump", FWD_REGFILE, FWD_REGFILE, 0, 0, 1, 1);

        // ---- Test 19: 分岐なし・ジャンプなし → フラッシュなし ----
        $display("-- Test 19: No branch/jump -> no flush --");
        init_inputs();
        branch_taken_i = 1'b0;
        jump_i         = 1'b0;
        #1;
        chk1("no_ctrl.flush_id", flush_id_o, 1'b0);
        chk1("no_ctrl.flush_ex", flush_ex_o, 1'b0);

        // ---- Test 20: ロードユーズ + 分岐成立同時 → ストール優先（flush_id=0） ----
        $display("-- Test 20: Load-use + branch_taken (stall wins, flush_id=0) --");
        init_inputs();
        ex_rd_addr_i   = 5'd5;
        ex_mem_read_i  = 1'b1;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd5;
        branch_taken_i = 1'b1;
        #1;
        chk1("load_branch.stall_if", stall_if_o, 1'b1);
        chk1("load_branch.stall_id", stall_id_o, 1'b1);
        chk1("load_branch.flush_id", flush_id_o, 1'b0); // ストール優先
        chk1("load_branch.flush_ex", flush_ex_o, 1'b1);

        // ---- Test 21: rs1・rs2 がどちらも無関係 → フォワードなし ----
        $display("-- Test 21: No hazard (addr mismatch) --");
        init_inputs();
        ex_rd_addr_i    = 5'd10;
        ex_reg_write_i  = 1'b1;
        mem_rd_addr_i   = 5'd11;
        mem_reg_write_i = 1'b1;
        id_rs1_addr_i   = 5'd1;
        id_rs2_addr_i   = 5'd2;
        #1;
        chk_all("addr_mismatch", FWD_REGFILE, FWD_REGFILE, 0, 0, 0, 0);

        // ---- Test 22: ロードユーズ rs1+rs2 同時マッチ ----
        $display("-- Test 22: Load-use stall (rs1 AND rs2 match) --");
        init_inputs();
        ex_rd_addr_i   = 5'd4;
        ex_mem_read_i  = 1'b1;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd4;
        id_rs2_addr_i  = 5'd4;
        #1;
        chk1("load_use_both.stall_if", stall_if_o, 1'b1);
        chk1("load_use_both.stall_id", stall_id_o, 1'b1);
        chk1("load_use_both.flush_ex", flush_ex_o, 1'b1);

        // ---- Test 23: ジャンプ + フォワーディング同時 ----
        $display("-- Test 23: Jump with forwarding active --");
        init_inputs();
        ex_rd_addr_i   = 5'd3;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd3;
        jump_i         = 1'b1;
        #1;
        chk2("jump_fwd.fwd_a",   forward_a_o, FWD_MEM_STAGE);
        chk1("jump_fwd.flush_id", flush_id_o,  1'b1);
        chk1("jump_fwd.flush_ex", flush_ex_o,  1'b1);

        // ---- Test 24: ロードユーズストール rs1 マッチ + rs2 不一致 ----
        $display("-- Test 24: Load-use stall rs1 match, rs2 no match --");
        init_inputs();
        ex_rd_addr_i   = 5'd6;
        ex_mem_read_i  = 1'b1;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd6;
        id_rs2_addr_i  = 5'd7;
        #1;
        chk1("load_use_rs1_only.stall_if", stall_if_o, 1'b1);
        chk1("load_use_rs1_only.stall_id", stall_id_o, 1'b1);

        // ---- Test 25: 全レジスタアドレス境界(x31)でのフォワーディング ----
        $display("-- Test 25: Forwarding with x31 --");
        init_inputs();
        ex_rd_addr_i   = 5'd31;
        ex_reg_write_i = 1'b1;
        id_rs1_addr_i  = 5'd31;
        id_rs2_addr_i  = 5'd31;
        #1;
        chk_all("fwd_x31", FWD_MEM_STAGE, FWD_MEM_STAGE, 0, 0, 0, 0);

        $display("=== hazard_unit Unit Test End (errors=%0d) ===", error_count);
        $finish;
    end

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
