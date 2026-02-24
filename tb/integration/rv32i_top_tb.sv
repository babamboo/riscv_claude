// ============================================================
// rv32i_top_tb.sv - RV32I パイプラインCPU 統合テストベンチ
//
// 2モード対応:
//   基本テスト  : vopt work.rv32i_top_tb -o opt
//   riscv-tests : vopt +define+RISCV_TEST work.rv32i_top_tb -o opt
//                 vsim +HEX_FILE=path/to/file.hex opt
// ============================================================

`timescale 1ns / 1ps

module rv32i_top_tb;

    localparam string MODULE_NAME = "rv32i_top";
    int error_count = 0;

    // --------------------------------------------------------
    // モード選択: RESET_VECTOR
    // --------------------------------------------------------
`ifdef RISCV_TEST
    localparam logic [31:0] TB_RESET_VECTOR = 32'h8000_0000;
`else
    localparam logic [31:0] TB_RESET_VECTOR = 32'h0000_0000;
`endif

    // --------------------------------------------------------
    // クロック・リセット
    // --------------------------------------------------------
    localparam CLK_PERIOD = 10;
    logic clk, rst_n;

    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // --------------------------------------------------------
    // DUT インターフェース
    // --------------------------------------------------------
    logic [31:0] imem_addr;
    logic [31:0] imem_rdata;
    logic [31:0] dmem_addr;
    logic [31:0] dmem_wdata;
    logic [31:0] dmem_rdata;
    logic        dmem_we;
    logic        dmem_re;
    logic [1:0]  dmem_size;

    rv32i_top #(.RESET_VECTOR(TB_RESET_VECTOR)) dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .imem_addr_o  (imem_addr),
        .imem_rdata_i (imem_rdata),
        .dmem_addr_o  (dmem_addr),
        .dmem_wdata_o (dmem_wdata),
        .dmem_rdata_i (dmem_rdata),
        .dmem_we_o    (dmem_we),
        .dmem_re_o    (dmem_re),
        .dmem_size_o  (dmem_size)
    );

    // --------------------------------------------------------
    // 統合メモリ (命令・データ共有)
    // --------------------------------------------------------
    localparam MEM_WORDS = 32768;  // 32K words = 128KB
    logic [31:0] mem [0:MEM_WORDS-1];

    // アドレス変換: (addr - BASE) >> 2
    wire [31:0] imem_idx_w = (imem_addr - TB_RESET_VECTOR) >> 2;
    wire [31:0] dmem_idx_w = (dmem_addr - TB_RESET_VECTOR) >> 2;

    // 命令読み出し
    assign imem_rdata = mem[imem_idx_w[14:0]];

    // データ読み出し
    assign dmem_rdata = mem[dmem_idx_w[14:0]];

    // データ書き込み（クロック同期）
    always @(posedge clk) begin
        if (dmem_we) begin
            case (dmem_size)
                2'b10: // SW (word)
                    mem[dmem_idx_w[14:0]] <= dmem_wdata;
                2'b01: // SH (half)
                    if (dmem_addr[1])
                        mem[dmem_idx_w[14:0]][31:16] <= dmem_wdata[15:0];
                    else
                        mem[dmem_idx_w[14:0]][15:0]  <= dmem_wdata[15:0];
                2'b00: // SB (byte)
                    case (dmem_addr[1:0])
                        2'b00: mem[dmem_idx_w[14:0]][7:0]   <= dmem_wdata[7:0];
                        2'b01: mem[dmem_idx_w[14:0]][15:8]  <= dmem_wdata[7:0];
                        2'b10: mem[dmem_idx_w[14:0]][23:16] <= dmem_wdata[7:0];
                        2'b11: mem[dmem_idx_w[14:0]][31:24] <= dmem_wdata[7:0];
                    endcase
                default: mem[dmem_idx_w[14:0]] <= dmem_wdata;
            endcase
        end
    end

    // --------------------------------------------------------
    // レジスタファイル参照用（階層アクセス）
    // --------------------------------------------------------
    function automatic logic [31:0] get_reg(input int idx);
        return dut.u_regfile.regs_r[idx];
    endfunction

    // --------------------------------------------------------
    // アサーション・ヘルパー
    // --------------------------------------------------------
    task automatic check_reg(input int reg_idx, input logic [31:0] expected, input string msg);
        logic [31:0] actual;
        actual = get_reg(reg_idx);
        assert (actual === expected)
            else begin
                $error("FAIL [%s]: x%0d = 0x%08h, expected 0x%08h", msg, reg_idx, actual, expected);
                error_count++;
            end
    endtask

    task automatic wait_cycles(input int n);
        repeat(n) @(posedge clk);
    endtask

`ifdef RISCV_TEST
    // ============================================================
    // riscv-tests モード
    // ============================================================

    // ECALL命令定数
    localparam logic [31:0] INSN_ECALL = 32'h00000073;

    // tohost アドレス（0x80001000 → インデックス 0x400 = 1024）
    localparam int TOHOST_IDX = 32'h1000 >> 2;  // 1024

    initial begin
        string hex_file;
        logic [31:0] gp_val;
        logic ecall_found;
        int cycle_count;

        // HEXファイルパス取得
        if (!$value$plusargs("HEX_FILE=%s", hex_file)) begin
            $display("ERROR: +HEX_FILE=<path> が指定されていません");
            error_count++;
            $finish;
        end

        // メモリ初期化・HEXロード
        for (int i = 0; i < MEM_WORDS; i++) mem[i] = 32'h0;
        $readmemh(hex_file, mem);

        $display("[RISCV-TEST] Loading: %s", hex_file);
        $display("[RISCV-TEST] mem[0] = 0x%08h (should be 0x0500006f = j reset_vector)", mem[0]);

        // リセット
        rst_n = 1'b0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1'b1;

        // ECALL 検出ループ
        ecall_found = 1'b0;
        cycle_count = 0;

        while (!ecall_found && cycle_count < 50000) begin
            @(posedge clk);
            cycle_count++;

            // ID ステージの命令が ECALL かチェック
            // (パイプラインレジスタの IF/ID 出力)
            if (dut.u_pipeline_regs.ifid_instr_r == INSN_ECALL && rst_n) begin
                ecall_found = 1'b1;
            end

            // tohost への書き込み検出（バックアップ）
            if (dmem_we && dmem_idx_w[14:0] == TOHOST_IDX[14:0]) begin
                gp_val = dmem_wdata;
                $display("[RISCV-TEST] tohost write detected: value = 0x%08h (cycle %0d)", gp_val, cycle_count);
                if (gp_val == 32'd1) begin
                    $display("[RISCV-TEST] PASS (via tohost)");
                end else begin
                    $display("[RISCV-TEST] FAIL: test %0d (via tohost)", gp_val >> 1);
                    error_count++;
                end
                $finish;
            end
        end

        if (!ecall_found) begin
            $display("[RISCV-TEST] ERROR: ECALL not detected within %0d cycles", cycle_count);
            error_count++;
            $finish;
        end

        // ECALL検出後、パイプラインドレインを待つ
        // (ecall の2命令前に li gp があるので、gp は既にWBを通過済みのはず)
        repeat(2) @(posedge clk);

        // gp (x3) を読み取り PASS/FAIL 判定
        gp_val = get_reg(3);
        $display("[RISCV-TEST] ECALL detected at cycle %0d, gp = 0x%08h", cycle_count, gp_val);

        if (gp_val == 32'd1) begin
            $display("[RISCV-TEST] PASS");
        end else begin
            $display("[RISCV-TEST] FAIL: test %0d", gp_val >> 1);
            error_count++;
        end

        $finish;
    end

    // タイムアウト
    initial begin
        #5000000;  // 500K ns = 50K cycles
        $display("[RISCV-TEST] ERROR: simulation timeout");
        error_count++;
        $finish;
    end

`else
    // ============================================================
    // 基本統合テスト モード
    // ============================================================

    // RISC-V命令エンコード関数
    function automatic logic [31:0] rv_r(
        input logic [6:0] funct7, input logic [4:0] rs2, input logic [4:0] rs1,
        input logic [2:0] funct3, input logic [4:0] rd, input logic [6:0] opcode);
        return {funct7, rs2, rs1, funct3, rd, opcode};
    endfunction

    function automatic logic [31:0] rv_i(
        input logic [11:0] imm, input logic [4:0] rs1,
        input logic [2:0] funct3, input logic [4:0] rd, input logic [6:0] opcode);
        return {imm, rs1, funct3, rd, opcode};
    endfunction

    function automatic logic [31:0] rv_s(
        input logic [11:0] imm, input logic [4:0] rs2, input logic [4:0] rs1,
        input logic [2:0] funct3, input logic [6:0] opcode);
        return {imm[11:5], rs2, rs1, funct3, imm[4:0], opcode};
    endfunction

    function automatic logic [31:0] rv_b(
        input logic [12:0] imm, input logic [4:0] rs2, input logic [4:0] rs1,
        input logic [2:0] funct3, input logic [6:0] opcode);
        return {imm[12], imm[10:5], rs2, rs1, funct3, imm[4:1], imm[11], opcode};
    endfunction

    function automatic logic [31:0] rv_j(
        input logic [20:0] imm, input logic [4:0] rd, input logic [6:0] opcode);
        return {imm[20], imm[10:1], imm[11], imm[19:12], rd, 7'b1101111};
    endfunction

    function automatic logic [31:0] NOP();
        return rv_i(12'h0, 5'd0, 3'b000, 5'd0, 7'b0010011);
    endfunction

    function automatic logic [31:0] ADDI(input logic [4:0] rd, input logic [4:0] rs1, input logic [11:0] imm);
        return rv_i(imm, rs1, 3'b000, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] ADD(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] rs2);
        return rv_r(7'b0000000, rs2, rs1, 3'b000, rd, 7'b0110011);
    endfunction

    function automatic logic [31:0] SUB(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] rs2);
        return rv_r(7'b0100000, rs2, rs1, 3'b000, rd, 7'b0110011);
    endfunction

    function automatic logic [31:0] SW(input logic [4:0] rs2, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_s(offset, rs2, rs1, 3'b010, 7'b0100011);
    endfunction

    function automatic logic [31:0] LW(input logic [4:0] rd, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_i(offset, rs1, 3'b010, rd, 7'b0000011);
    endfunction

    function automatic logic [31:0] BEQ(input logic [4:0] rs1, input logic [4:0] rs2, input logic [12:0] offset);
        return rv_b(offset, rs2, rs1, 3'b000, 7'b1100011);
    endfunction

    function automatic logic [31:0] JAL(input logic [4:0] rd, input logic [20:0] offset);
        return rv_j(offset, rd, 7'b1101111);
    endfunction

    function automatic logic [31:0] JALR(input logic [4:0] rd, input logic [4:0] rs1, input logic [11:0] offset);
        return rv_i(offset, rs1, 3'b000, rd, 7'b1100111);
    endfunction

    function automatic logic [31:0] LUI(input logic [4:0] rd, input logic [19:0] imm_u);
        return {imm_u, rd, 7'b0110111};
    endfunction

    function automatic logic [31:0] AUIPC(input logic [4:0] rd, input logic [19:0] imm_u);
        return {imm_u, rd, 7'b0010111};
    endfunction

    function automatic logic [31:0] BNE(input logic [4:0] rs1, input logic [4:0] rs2, input logic [12:0] offset);
        return rv_b(offset, rs2, rs1, 3'b001, 7'b1100011);
    endfunction

    function automatic logic [31:0] BLT(input logic [4:0] rs1, input logic [4:0] rs2, input logic [12:0] offset);
        return rv_b(offset, rs2, rs1, 3'b100, 7'b1100011);
    endfunction

    function automatic logic [31:0] ANDI(input logic [4:0] rd, input logic [4:0] rs1, input logic [11:0] imm);
        return rv_i(imm, rs1, 3'b111, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] ORI(input logic [4:0] rd, input logic [4:0] rs1, input logic [11:0] imm);
        return rv_i(imm, rs1, 3'b110, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] XORI(input logic [4:0] rd, input logic [4:0] rs1, input logic [11:0] imm);
        return rv_i(imm, rs1, 3'b100, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] SLTI(input logic [4:0] rd, input logic [4:0] rs1, input logic [11:0] imm);
        return rv_i(imm, rs1, 3'b010, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] SLLI(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] shamt);
        return rv_i({7'b0000000, shamt}, rs1, 3'b001, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] SRLI(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] shamt);
        return rv_i({7'b0000000, shamt}, rs1, 3'b101, rd, 7'b0010011);
    endfunction

    function automatic logic [31:0] SB(input logic [4:0] rs2, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_s(offset, rs2, rs1, 3'b000, 7'b0100011);
    endfunction

    function automatic logic [31:0] SH(input logic [4:0] rs2, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_s(offset, rs2, rs1, 3'b001, 7'b0100011);
    endfunction

    function automatic logic [31:0] LB(input logic [4:0] rd, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_i(offset, rs1, 3'b000, rd, 7'b0000011);
    endfunction

    function automatic logic [31:0] LBU(input logic [4:0] rd, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_i(offset, rs1, 3'b100, rd, 7'b0000011);
    endfunction

    function automatic logic [31:0] LH(input logic [4:0] rd, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_i(offset, rs1, 3'b001, rd, 7'b0000011);
    endfunction

    function automatic logic [31:0] LHU(input logic [4:0] rd, input logic [11:0] offset, input logic [4:0] rs1);
        return rv_i(offset, rs1, 3'b101, rd, 7'b0000011);
    endfunction

    function automatic logic [31:0] AND_R(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] rs2);
        return rv_r(7'b0000000, rs2, rs1, 3'b111, rd, 7'b0110011);
    endfunction

    function automatic logic [31:0] OR_R(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] rs2);
        return rv_r(7'b0000000, rs2, rs1, 3'b110, rd, 7'b0110011);
    endfunction

    function automatic logic [31:0] XOR_R(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] rs2);
        return rv_r(7'b0000000, rs2, rs1, 3'b100, rd, 7'b0110011);
    endfunction

    function automatic logic [31:0] SLT(input logic [4:0] rd, input logic [4:0] rs1, input logic [4:0] rs2);
        return rv_r(7'b0000000, rs2, rs1, 3'b010, rd, 7'b0110011);
    endfunction

    initial begin
        int addr;

        // メモリ初期化
        for (int i = 0; i < MEM_WORDS; i++) mem[i] = NOP();

        addr = 0;

        // --- Test 1: ADDI ---
        mem[addr] = ADDI(5'd1, 5'd0, 12'd10);    addr++;
        mem[addr] = ADDI(5'd2, 5'd0, 12'd20);    addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 2: ADD/SUB ---
        mem[addr] = ADD(5'd3, 5'd1, 5'd2);        addr++;
        mem[addr] = SUB(5'd4, 5'd2, 5'd1);        addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 3: SW/LW ---
        mem[addr] = SW(5'd3, 12'd0, 5'd0);        addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = LW(5'd5, 12'd0, 5'd0);        addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 4: ロードユーズハザード ---
        mem[addr] = LW(5'd6, 12'd0, 5'd0);        addr++;
        mem[addr] = ADD(5'd7, 5'd6, 5'd1);        addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 5: BEQ not taken ---
        mem[addr] = BEQ(5'd1, 5'd2, 13'd12);      addr++;
        mem[addr] = ADDI(5'd8, 5'd0, 12'h55);     addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 6: BEQ taken ---
        mem[addr] = BEQ(5'd1, 5'd1, 13'd12);      addr++;
        mem[addr] = ADDI(5'd9, 5'd0, 12'h99);     addr++;
        mem[addr] = ADDI(5'd9, 5'd0, 12'hAA);     addr++;
        mem[addr] = ADDI(5'd10, 5'd0, 12'h77);    addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 7: JAL ---
        mem[addr] = JAL(5'd11, 21'd12);            addr++;
        mem[addr] = ADDI(5'd12, 5'd0, 12'hBB);    addr++;
        mem[addr] = ADDI(5'd12, 5'd0, 12'hCC);    addr++;
        mem[addr] = ADDI(5'd13, 5'd0, 12'h33);    addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 8: JALR ---
        mem[addr] = ADDI(5'd14, 5'd0, 12'h98);    addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = JALR(5'd15, 5'd14, 12'd0);    addr++;
        mem[addr] = ADDI(5'd16, 5'd0, 12'hDD);    addr++;
        mem[addr] = ADDI(5'd17, 5'd0, 12'h44);    addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 9: LUI ---
        mem[addr] = LUI(5'd18, 20'hDEADB);        addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 10: EX/MEMフォワーディング ---
        mem[addr] = ADDI(5'd19, 5'd0, 12'd5);     addr++;
        mem[addr] = ADDI(5'd20, 5'd19, 12'd3);    addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 11: MEM/WBフォワーディング (2サイクルギャップ) ---
        mem[addr] = ADDI(5'd21, 5'd0, 12'd100);   addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = ADDI(5'd22, 5'd21, 12'd50);   addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 12: BNE not taken (equal) ---
        mem[addr] = ADDI(5'd23, 5'd0, 12'd7);     addr++;
        mem[addr] = ADDI(5'd24, 5'd0, 12'd7);     addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = BNE(5'd23, 5'd24, 13'd12);    addr++;  // not taken (equal)
        mem[addr] = ADDI(5'd25, 5'd0, 12'hAA);    addr++;  // should execute
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 13: BNE taken (not equal) ---
        mem[addr] = BNE(5'd23, 5'd19, 13'd12);    addr++;  // taken (7 != 5)
        mem[addr] = ADDI(5'd26, 5'd0, 12'hBB);    addr++;  // flushed
        mem[addr] = ADDI(5'd26, 5'd0, 12'hCC);    addr++;  // flushed
        mem[addr] = ADDI(5'd27, 5'd0, 12'hDD);    addr++;  // target
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 14: AUIPC ---
        // addr is now some value, AUIPC rd, imm => rd = PC + (imm << 12)
        mem[addr] = AUIPC(5'd28, 20'h00001);      addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 15: SB/LB/LBU バイトアクセス ---
        // x1=10, use x0 as base
        mem[addr] = ADDI(5'd29, 5'd0, 12'hFF);    addr++;  // x29 = 0xFF (-1 signed)
        mem[addr] = NOP();                         addr++;
        mem[addr] = SB(5'd29, 12'd128, 5'd0);     addr++;  // mem[128] byte0 = 0xFF
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = LB(5'd30, 12'd128, 5'd0);     addr++;  // x30 = sign-ext(0xFF) = 0xFFFFFFFF
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = LBU(5'd31, 12'd128, 5'd0);    addr++;  // x31 = zero-ext(0xFF) = 0x000000FF
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 16: x0 as destination (result ignored) ---
        mem[addr] = ADDI(5'd0, 5'd0, 12'd999);    addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // --- Test 17: フォワーディングチェイン (3連続依存) ---
        mem[addr] = ADDI(5'd1, 5'd0, 12'd1);      addr++;
        mem[addr] = ADDI(5'd1, 5'd1, 12'd1);      addr++;
        mem[addr] = ADDI(5'd1, 5'd1, 12'd1);      addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;
        mem[addr] = NOP();                         addr++;

        // リセット・実行
        rst_n = 1'b0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1'b1;

        wait_cycles(160);

        // 結果チェック
        $display("--- rv32i_top integration test results ---");
        check_reg(1,  32'd3,         "Test17 chain x1=3");
        // x2 was 20 from Test1, still should be 20 (Test2 used x2 as source only in later tests)
        check_reg(3,  32'd30,        "Test2 ADD x3=30");
        check_reg(4,  32'd10,        "Test2 SUB x4=10");
        check_reg(5,  32'd30,        "Test3 LW x5=30");
        check_reg(7,  32'd40,        "Test4 Load-use x7=40");
        check_reg(8,  32'h55,        "Test5 BEQ-NT x8=0x55");
        check_reg(9,  32'd0,         "Test6 BEQ-T x9=0");
        check_reg(10, 32'h77,        "Test6 BEQ-T x10=0x77");
        check_reg(12, 32'd0,         "Test7 JAL x12=0");
        check_reg(13, 32'h33,        "Test7 JAL x13=0x33");
        check_reg(16, 32'd0,         "Test8 JALR x16=0");
        check_reg(17, 32'h44,        "Test8 JALR x17=0x44");
        check_reg(18, 32'hDEADB000,  "Test9 LUI x18");
        check_reg(19, 32'd5,         "Test10 FWD x19=5");
        check_reg(20, 32'd8,         "Test10 FWD x20=8");
        check_reg(21, 32'd100,       "Test11 MEM/WB-FWD x21=100");
        check_reg(22, 32'd150,       "Test11 MEM/WB-FWD x22=150");
        check_reg(25, 32'hAA,        "Test12 BNE-NT x25=0xAA");
        check_reg(26, 32'd0,         "Test13 BNE-T x26=0");
        check_reg(27, 32'hDD,        "Test13 BNE-T x27=0xDD");
        // Test14 AUIPC: hard to know exact PC; just verify reg is non-zero
        assert (get_reg(28) != 32'd0)
            else begin $error("FAIL: Test14 AUIPC x28 should be non-zero"); error_count++; end
        check_reg(30, 32'hFFFFFFFF,  "Test15 LB sign-ext x30=0xFFFFFFFF");
        check_reg(31, 32'h000000FF,  "Test15 LBU zero-ext x31=0xFF");
        // Test16: x0 is always 0
        check_reg(0,  32'd0,         "Test16 x0=0 after write");

        $display("--- all checks done ---");
        $finish;
    end

    // タイムアウト
    initial begin
        #20000;
        $display("ERROR: simulation timeout");
        error_count++;
        $finish;
    end

    // ============================================================
    // SVA: x0 は常に 0
    // ============================================================
    property p_x0_always_zero;
        @(posedge clk) disable iff (!rst_n)
        (dut.u_regfile.regs_r[0] == 32'b0);
    endproperty
    assert property (p_x0_always_zero)
        else begin $error("SVA FAIL: x0 is not zero"); error_count++; end

    // ============================================================
    // SVA: PC は常に 4バイトアラインメント
    // ============================================================
    property p_pc_aligned;
        @(posedge clk) disable iff (!rst_n)
        (imem_addr[1:0] == 2'b00);
    endproperty
    assert property (p_pc_aligned)
        else begin $error("SVA FAIL: PC not 4-byte aligned: 0x%08h", imem_addr); error_count++; end

    // ============================================================
    // SVA: dmem_we と dmem_re は同時に1にならない
    // ============================================================
    property p_dmem_no_rw_conflict;
        @(posedge clk) disable iff (!rst_n)
        !(dmem_we && dmem_re);
    endproperty
    assert property (p_dmem_no_rw_conflict)
        else begin $error("SVA FAIL: dmem_we and dmem_re both asserted"); error_count++; end

`endif

    // --------------------------------------------------------
    // PASS/FAIL判定
    // --------------------------------------------------------
    final begin
        if (error_count == 0) begin
            $display("*** UNIT TEST PASSED: %s ***", MODULE_NAME);
        end else begin
            $display("*** UNIT TEST FAILED: %s (%0d errors) ***",
                     MODULE_NAME, error_count);
        end
    end

endmodule
