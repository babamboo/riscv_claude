// ============================================================
// regfile_tb.sv - Register File ユニットテストベンチ
// RV32I 5段パイプライン IPコア
// ============================================================

`timescale 1ns/1ps

module regfile_tb;

    localparam string MODULE_NAME  = "regfile";
    localparam int    CLK_PERIOD   = 10;
    int error_count = 0;

    // --------------------------------------------------------
    // DUT接続
    // --------------------------------------------------------
    logic        clk;
    logic        rst_n;
    logic [4:0]  rs1_addr_i;
    logic [4:0]  rs2_addr_i;
    logic [4:0]  rd_addr_i;
    logic [31:0] rd_data_i;
    logic        rd_we_i;
    logic [31:0] rs1_data_o;
    logic [31:0] rs2_data_o;

    regfile dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .rs1_addr_i (rs1_addr_i),
        .rs2_addr_i (rs2_addr_i),
        .rd_addr_i  (rd_addr_i),
        .rd_data_i  (rd_data_i),
        .rd_we_i    (rd_we_i),
        .rs1_data_o (rs1_data_o),
        .rs2_data_o (rs2_data_o)
    );

    // --------------------------------------------------------
    // クロック生成
    // --------------------------------------------------------
    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // --------------------------------------------------------
    // タスク定義
    // --------------------------------------------------------

    // 1クロック進める（posedge + 小遅延）
    task automatic tick();
        @(posedge clk);
        #1;
    endtask

    // レジスタへの書き込み（1サイクル）
    task automatic write_reg(input logic [4:0] addr, input logic [31:0] data);
        rd_addr_i = addr;
        rd_data_i = data;
        rd_we_i   = 1'b1;
        tick();
        rd_we_i   = 1'b0;
    endtask

    // rs1_data_o のチェック
    task automatic check_rs1(
        input logic [4:0]  addr,
        input logic [31:0] expected,
        input string       label = ""
    );
        rs1_addr_i = addr;
        #1;
        assert (rs1_data_o === expected)
            else begin
                $error("FAIL rs1[%0d] %s: expected=0x%08h got=0x%08h",
                       addr, label, expected, rs1_data_o);
                error_count++;
            end
    endtask

    // rs2_data_o のチェック
    task automatic check_rs2(
        input logic [4:0]  addr,
        input logic [31:0] expected,
        input string       label = ""
    );
        rs2_addr_i = addr;
        #1;
        assert (rs2_data_o === expected)
            else begin
                $error("FAIL rs2[%0d] %s: expected=0x%08h got=0x%08h",
                       addr, label, expected, rs2_data_o);
                error_count++;
            end
    endtask

    // --------------------------------------------------------
    // メインテスト
    // --------------------------------------------------------
    initial begin
        $display("=== regfile Unit Test Start ===");

        // 初期化
        rst_n      = 1'b0;
        rd_we_i    = 1'b0;
        rd_addr_i  = 5'b0;
        rd_data_i  = 32'b0;
        rs1_addr_i = 5'b0;
        rs2_addr_i = 5'b0;

        // ---- Test 1: リセット後は全レジスタ = 0 ----
        $display("-- Test 1: Reset --");
        tick();
        rst_n = 1'b1;

        for (int i = 0; i < 32; i++) begin
            check_rs1(5'(i), 32'b0, "after_reset");
            check_rs2(5'(i), 32'b0, "after_reset");
        end

        // ---- Test 2: 全レジスタ（x1〜x31）書き込み・読み出し ----
        $display("-- Test 2: Write/Read all regs x1-x31 --");
        for (int i = 1; i < 32; i++) begin
            write_reg(5'(i), 32'(i) * 32'hDEAD_0001);
        end
        for (int i = 1; i < 32; i++) begin
            check_rs1(5'(i), 32'(i) * 32'hDEAD_0001, "all_regs");
            check_rs2(5'(i), 32'(i) * 32'hDEAD_0001, "all_regs");
        end

        // ---- Test 3: x0 は常に 0（書き込み無視） ----
        $display("-- Test 3: x0 hardwired to 0 --");
        write_reg(5'd0, 32'hFFFF_FFFF);
        check_rs1(5'd0, 32'b0, "x0_write");
        check_rs2(5'd0, 32'b0, "x0_write");

        // ---- Test 4: Write-First RAW ----
        $display("-- Test 4: Write-First RAW --");
        // 先にx5に初期値を書く
        write_reg(5'd5, 32'hAAAA_1111);
        check_rs1(5'd5, 32'hAAAA_1111, "before_raw");

        // 同サイクルにx5への書き込みとx5からの読み出しを同時実行
        rd_addr_i  = 5'd5;
        rd_data_i  = 32'h5A5A_BEEF;
        rd_we_i    = 1'b1;
        rs1_addr_i = 5'd5;
        rs2_addr_i = 5'd5;
        #1; // 組み合わせ論理の収束を待つ

        // Write-First: 書き込み中の新データが読み出せること
        assert (rs1_data_o === 32'h5A5A_BEEF)
            else begin
                $error("FAIL RAW rs1: expected=0x%08h got=0x%08h",
                       32'h5A5A_BEEF, rs1_data_o);
                error_count++;
            end
        assert (rs2_data_o === 32'h5A5A_BEEF)
            else begin
                $error("FAIL RAW rs2: expected=0x%08h got=0x%08h",
                       32'h5A5A_BEEF, rs2_data_o);
                error_count++;
            end

        // クロック後もレジスタに書き込まれていること
        tick();
        rd_we_i = 1'b0;
        check_rs1(5'd5, 32'h5A5A_BEEF, "after_raw");

        // ---- Test 5: x0 Write-First でも 0 を返す ----
        $display("-- Test 5: x0 Write-First stays 0 --");
        rd_addr_i  = 5'd0;
        rd_data_i  = 32'hDEAD_BEEF;
        rd_we_i    = 1'b1;
        rs1_addr_i = 5'd0;
        rs2_addr_i = 5'd0;
        #1;
        assert (rs1_data_o === 32'b0)
            else begin
                $error("FAIL x0 write-first rs1: expected=0 got=0x%08h", rs1_data_o);
                error_count++;
            end
        assert (rs2_data_o === 32'b0)
            else begin
                $error("FAIL x0 write-first rs2: expected=0 got=0x%08h", rs2_data_o);
                error_count++;
            end
        tick();
        rd_we_i = 1'b0;

        // ---- Test 6: rs1 == rs2 同一アドレス同時読み出し ----
        $display("-- Test 6: rs1 == rs2 same address --");
        write_reg(5'd7, 32'hCAFE_BABE);
        rs1_addr_i = 5'd7;
        rs2_addr_i = 5'd7;
        #1;
        assert (rs1_data_o === 32'hCAFE_BABE)
            else begin
                $error("FAIL same_addr rs1[7]: expected=0x%08h got=0x%08h",
                       32'hCAFE_BABE, rs1_data_o);
                error_count++;
            end
        assert (rs2_data_o === 32'hCAFE_BABE)
            else begin
                $error("FAIL same_addr rs2[7]: expected=0x%08h got=0x%08h",
                       32'hCAFE_BABE, rs2_data_o);
                error_count++;
            end

        // ---- Test 7: rs1 != rs2 異アドレス同時読み出し ----
        $display("-- Test 7: rs1 != rs2 different addresses --");
        write_reg(5'd10, 32'h1234_5678);
        write_reg(5'd11, 32'h8765_4321);
        rs1_addr_i = 5'd10;
        rs2_addr_i = 5'd11;
        #1;
        assert (rs1_data_o === 32'h1234_5678)
            else begin
                $error("FAIL diff_addr rs1[10]: expected=0x%08h got=0x%08h",
                       32'h1234_5678, rs1_data_o);
                error_count++;
            end
        assert (rs2_data_o === 32'h8765_4321)
            else begin
                $error("FAIL diff_addr rs2[11]: expected=0x%08h got=0x%08h",
                       32'h8765_4321, rs2_data_o);
                error_count++;
            end

        // ---- Test 8: リセットで全レジスタがクリアされること ----
        $display("-- Test 8: Reset clears all regs --");
        // x1-x31 に書き込んでからリセット
        for (int i = 1; i < 32; i++) begin
            write_reg(5'(i), 32'hFFFF_FFFF);
        end
        rst_n   = 1'b0;
        rd_we_i = 1'b0;
        tick();
        rst_n = 1'b1;
        for (int i = 0; i < 32; i++) begin
            check_rs1(5'(i), 32'b0, "post_reset");
            check_rs2(5'(i), 32'b0, "post_reset");
        end

        // ---- Test 9: 連続書き込み（異なるアドレス） ----
        $display("-- Test 9: Sequential writes different addresses --");
        write_reg(5'd1,  32'hDEAD_CAFE);
        write_reg(5'd2,  32'hBEEF_1234);
        write_reg(5'd31, 32'h0000_ABCD);
        check_rs1(5'd1,  32'hDEAD_CAFE, "seq_write");
        check_rs2(5'd2,  32'hBEEF_1234, "seq_write");
        check_rs1(5'd31, 32'h0000_ABCD, "seq_write");

        // ---- Test 10: 同一アドレスへの上書き ----
        $display("-- Test 10: Overwrite same address --");
        write_reg(5'd15, 32'h1111_1111);
        check_rs1(5'd15, 32'h1111_1111, "overwrite_1");
        write_reg(5'd15, 32'h2222_2222);
        check_rs1(5'd15, 32'h2222_2222, "overwrite_2");
        write_reg(5'd15, 32'hAAAA_BBBB);
        check_rs1(5'd15, 32'hAAAA_BBBB, "overwrite_3");

        // ---- Test 11: rd_we_i=0 では書き込まれないこと ----
        $display("-- Test 11: No write when rd_we_i=0 --");
        write_reg(5'd20, 32'h1234_ABCD);
        check_rs1(5'd20, 32'h1234_ABCD, "pre_nowe");
        rd_addr_i = 5'd20;
        rd_data_i = 32'hFFFF_FFFF;
        rd_we_i   = 1'b0;
        tick();
        check_rs1(5'd20, 32'h1234_ABCD, "no_write");

        // ---- Test 12: x0への書き込みで他レジスタが破壊されないこと ----
        $display("-- Test 12: x0 write does not corrupt other regs --");
        write_reg(5'd1, 32'hAAAA_BBBB);
        write_reg(5'd0, 32'hDEAD_BEEF);
        check_rs1(5'd1, 32'hAAAA_BBBB, "no_corrupt");
        check_rs1(5'd0, 32'h0000_0000, "x0_still_0");

        // ---- Test 13: 全レジスタ境界値テスト (0x00000000 / 0xFFFFFFFF) ----
        $display("-- Test 13: Boundary values --");
        write_reg(5'd3, 32'h0000_0000);
        check_rs1(5'd3, 32'h0000_0000, "min_val");
        write_reg(5'd3, 32'hFFFF_FFFF);
        check_rs1(5'd3, 32'hFFFF_FFFF, "max_val");

        $display("=== regfile Unit Test End (errors=%0d) ===", error_count);
        $finish;
    end

    // --------------------------------------------------------
    // SVA: x0 は常に 0 を返す
    // --------------------------------------------------------
    property p_x0_rs1_always_zero;
        @(posedge clk) disable iff (!rst_n)
        (rs1_addr_i == 5'd0) |-> (rs1_data_o == 32'b0);
    endproperty
    assert property (p_x0_rs1_always_zero)
        else begin $error("SVA FAIL: x0 on rs1 not zero"); error_count++; end

    property p_x0_rs2_always_zero;
        @(posedge clk) disable iff (!rst_n)
        (rs2_addr_i == 5'd0) |-> (rs2_data_o == 32'b0);
    endproperty
    assert property (p_x0_rs2_always_zero)
        else begin $error("SVA FAIL: x0 on rs2 not zero"); error_count++; end

    // --------------------------------------------------------
    // SVA: rd_we_i=1 かつ rd_addr=x0 のとき、x0 は変化しない
    // --------------------------------------------------------
    property p_x0_immune_to_write;
        @(posedge clk) disable iff (!rst_n)
        (rd_we_i && rd_addr_i == 5'd0) |=> (dut.regs_r[0] == 32'b0);
    endproperty
    assert property (p_x0_immune_to_write)
        else begin $error("SVA FAIL: x0 changed after write attempt"); error_count++; end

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
