// ============================================================
// alu_tb.sv - ALU ユニットテストベンチ
// RV32I 5段パイプライン IPコア
// ============================================================

`timescale 1ns/1ps

module alu_tb;

    localparam string MODULE_NAME = "alu";
    int error_count = 0;

    // --------------------------------------------------------
    // ALU演算種別パラメータ（テストベンチ側）
    // --------------------------------------------------------
    localparam logic [3:0] ALU_ADD  = 4'b0000;
    localparam logic [3:0] ALU_SUB  = 4'b0001;
    localparam logic [3:0] ALU_AND  = 4'b0010;
    localparam logic [3:0] ALU_OR   = 4'b0011;
    localparam logic [3:0] ALU_XOR  = 4'b0100;
    localparam logic [3:0] ALU_SLL  = 4'b0101;
    localparam logic [3:0] ALU_SRL  = 4'b0110;
    localparam logic [3:0] ALU_SRA  = 4'b0111;
    localparam logic [3:0] ALU_SLT  = 4'b1000;
    localparam logic [3:0] ALU_SLTU = 4'b1001;
    localparam logic [3:0] ALU_LUI  = 4'b1010;
    localparam logic [3:0] ALU_AUIPC = 4'b1011;

    // --------------------------------------------------------
    // DUT接続
    // --------------------------------------------------------
    logic [3:0]  alu_op_i;
    logic [31:0] operand_a_i;
    logic [31:0] operand_b_i;
    logic [31:0] result_o;
    logic        zero_o;
    logic        negative_o;

    alu dut (
        .alu_op_i    (alu_op_i),
        .operand_a_i (operand_a_i),
        .operand_b_i (operand_b_i),
        .result_o    (result_o),
        .zero_o      (zero_o),
        .negative_o  (negative_o)
    );

    // --------------------------------------------------------
    // チェックタスク
    // --------------------------------------------------------
    task automatic check_result(
        input logic [3:0]  op,
        input logic [31:0] a,
        input logic [31:0] b,
        input logic [31:0] expected
    );
        logic [31:0] exp_result;
        logic        exp_zero;
        logic        exp_neg;

        alu_op_i    = op;
        operand_a_i = a;
        operand_b_i = b;
        #1;

        exp_result = expected;
        exp_zero   = (expected == 32'b0);
        exp_neg    = expected[31];

        assert (result_o === exp_result)
            else begin
                $error("FAIL [op=%04b]: a=0x%08h b=0x%08h expected=0x%08h got=0x%08h",
                       op, a, b, exp_result, result_o);
                error_count++;
            end

        assert (zero_o === exp_zero)
            else begin
                $error("FAIL [zero_o op=%04b]: a=0x%08h b=0x%08h expected=%0b got=%0b",
                       op, a, b, exp_zero, zero_o);
                error_count++;
            end

        assert (negative_o === exp_neg)
            else begin
                $error("FAIL [negative_o op=%04b]: a=0x%08h b=0x%08h expected=%0b got=%0b",
                       op, a, b, exp_neg, negative_o);
                error_count++;
            end
    endtask

    // --------------------------------------------------------
    // メインテスト
    // --------------------------------------------------------
    initial begin
        $display("=== ALU Unit Test Start ===");

        // ---- ADD ----
        $display("-- ADD --");
        check_result(ALU_ADD, 32'h00000001, 32'h00000001, 32'h00000002);
        check_result(ALU_ADD, 32'h00000000, 32'h00000000, 32'h00000000); // zero
        check_result(ALU_ADD, 32'h7FFFFFFF, 32'h00000001, 32'h80000000); // overflow
        check_result(ALU_ADD, 32'hFFFFFFFF, 32'h00000001, 32'h00000000); // wrap

        // ---- SUB ----
        $display("-- SUB --");
        check_result(ALU_SUB, 32'h00000005, 32'h00000003, 32'h00000002);
        check_result(ALU_SUB, 32'h00000003, 32'h00000003, 32'h00000000); // zero
        check_result(ALU_SUB, 32'h80000000, 32'h00000001, 32'h7FFFFFFF); // underflow
        check_result(ALU_SUB, 32'h00000000, 32'h00000001, 32'hFFFFFFFF); // negative

        // ---- AND ----
        $display("-- AND --");
        check_result(ALU_AND, 32'hFFFFFFFF, 32'h0F0F0F0F, 32'h0F0F0F0F);
        check_result(ALU_AND, 32'hAAAAAAAA, 32'h55555555, 32'h00000000); // zero
        check_result(ALU_AND, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'hFFFFFFFF);

        // ---- OR ----
        $display("-- OR --");
        check_result(ALU_OR,  32'hAAAAAAAA, 32'h55555555, 32'hFFFFFFFF);
        check_result(ALU_OR,  32'h00000000, 32'h00000000, 32'h00000000); // zero
        check_result(ALU_OR,  32'hF0F0F0F0, 32'h0F0F0F0F, 32'hFFFFFFFF);

        // ---- XOR ----
        $display("-- XOR --");
        check_result(ALU_XOR, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'h00000000); // zero
        check_result(ALU_XOR, 32'hAAAAAAAA, 32'h55555555, 32'hFFFFFFFF);
        check_result(ALU_XOR, 32'h12345678, 32'h12345678, 32'h00000000); // self XOR

        // ---- SLL ----
        $display("-- SLL --");
        check_result(ALU_SLL, 32'h00000001, 32'h00000001, 32'h00000002);
        check_result(ALU_SLL, 32'h00000001, 32'h0000001F, 32'h80000000); // shift 31
        check_result(ALU_SLL, 32'h00000001, 32'h00000000, 32'h00000001); // shift 0
        check_result(ALU_SLL, 32'hFFFFFFFF, 32'h00000001, 32'hFFFFFFFE);
        // シフト量の上位ビットは無視される（下位5bitのみ）
        check_result(ALU_SLL, 32'h00000001, 32'h00000020, 32'h00000001); // shift amount = 0 (mod 32)

        // ---- SRL ----
        $display("-- SRL --");
        check_result(ALU_SRL, 32'h80000000, 32'h00000001, 32'h40000000); // 論理右シフト
        check_result(ALU_SRL, 32'h80000000, 32'h0000001F, 32'h00000001); // shift 31
        check_result(ALU_SRL, 32'hFFFFFFFF, 32'h00000001, 32'h7FFFFFFF);
        check_result(ALU_SRL, 32'h00000001, 32'h00000001, 32'h00000000); // zero

        // ---- SRA ----
        $display("-- SRA --");
        check_result(ALU_SRA, 32'h80000000, 32'h00000001, 32'hC0000000); // 算術右シフト（符号拡張）
        check_result(ALU_SRA, 32'h80000000, 32'h0000001F, 32'hFFFFFFFF); // shift 31 → all ones
        check_result(ALU_SRA, 32'h7FFFFFFF, 32'h0000001F, 32'h00000000); // 正数シフト31
        check_result(ALU_SRA, 32'hFFFFFFFF, 32'h00000000, 32'hFFFFFFFF); // shift 0

        // ---- SLT ----
        $display("-- SLT --");
        check_result(ALU_SLT, 32'h00000001, 32'h00000002, 32'h00000001); // 1 < 2 → 1
        check_result(ALU_SLT, 32'h00000002, 32'h00000001, 32'h00000000); // 2 < 1 → 0
        check_result(ALU_SLT, 32'h00000001, 32'h00000001, 32'h00000000); // equal → 0
        check_result(ALU_SLT, 32'h80000000, 32'h00000001, 32'h00000001); // -2147483648 < 1 → 1
        check_result(ALU_SLT, 32'h00000001, 32'h80000000, 32'h00000000); // 1 < -2147483648 → 0

        // ---- SLTU ----
        $display("-- SLTU --");
        check_result(ALU_SLTU, 32'h00000001, 32'h00000002, 32'h00000001); // 1 < 2 → 1
        check_result(ALU_SLTU, 32'h00000002, 32'h00000001, 32'h00000000); // 2 < 1 → 0
        check_result(ALU_SLTU, 32'h80000000, 32'h00000001, 32'h00000000); // 0x80000000 > 1 (unsigned)
        check_result(ALU_SLTU, 32'h00000001, 32'h80000000, 32'h00000001); // 1 < 0x80000000 (unsigned)
        check_result(ALU_SLTU, 32'h00000000, 32'h00000000, 32'h00000000); // equal → 0

        // ---- LUI ----
        $display("-- LUI --");
        check_result(ALU_LUI, 32'h00000000, 32'hABCD0000, 32'hABCD0000); // Bをそのまま
        check_result(ALU_LUI, 32'hFFFFFFFF, 32'h12345000, 32'h12345000); // Aは無視
        check_result(ALU_LUI, 32'h00000000, 32'h00000000, 32'h00000000); // zero

        // ---- AUIPC ----
        $display("-- AUIPC --");
        check_result(ALU_AUIPC, 32'h00001000, 32'hABCD0000, 32'hABCD1000); // PC + imm
        check_result(ALU_AUIPC, 32'h00000000, 32'h00000000, 32'h00000000); // zero

        // ---- デフォルト（未定義op） ----
        $display("-- DEFAULT (undefined op) --");
        check_result(4'b1100, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'h00000000);
        check_result(4'b1101, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'h00000000);
        check_result(4'b1110, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'h00000000);
        check_result(4'b1111, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'h00000000);

        // ---- ランダムテスト（最低100パターン） ----
        $display("-- Random Tests --");
        begin
            logic [3:0]  rand_op;
            logic [31:0] rand_a, rand_b;
            logic [31:0] exp;
            logic [4:0]  shamt;
            int          i;

            for (i = 0; i < 120; i++) begin
                rand_a = $urandom();
                rand_b = $urandom();
                rand_op = $urandom_range(0, 11);
                shamt = rand_b[4:0];

                case (rand_op)
                    4'd0:  exp = rand_a + rand_b;
                    4'd1:  exp = rand_a - rand_b;
                    4'd2:  exp = rand_a & rand_b;
                    4'd3:  exp = rand_a | rand_b;
                    4'd4:  exp = rand_a ^ rand_b;
                    4'd5:  exp = rand_a << shamt;
                    4'd6:  exp = rand_a >> shamt;
                    4'd7:  exp = 32'($signed(rand_a) >>> shamt);
                    4'd8:  exp = ($signed(rand_a) < $signed(rand_b)) ? 32'd1 : 32'd0;
                    4'd9:  exp = (rand_a < rand_b) ? 32'd1 : 32'd0;
                    4'd10: exp = rand_b;
                    4'd11: exp = rand_a + rand_b;
                    default: exp = 32'b0;
                endcase

                check_result(rand_op[3:0], rand_a, rand_b, exp);
            end
        end

        $display("=== ALU Unit Test End (errors=%0d) ===", error_count);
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
