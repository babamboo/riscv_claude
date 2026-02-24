// ============================================================
// decoder_tb.sv - Decoder ユニットテストベンチ
// RV32I 5段パイプライン IPコア
// ============================================================

`timescale 1ns/1ps

module decoder_tb;

    localparam string MODULE_NAME = "decoder";
    int error_count = 0;

    // --------------------------------------------------------
    // 定数（RTLと同一定義）
    // --------------------------------------------------------
    // ALU ops
    localparam logic [3:0] ALU_ADD   = 4'b0000;
    localparam logic [3:0] ALU_SUB   = 4'b0001;
    localparam logic [3:0] ALU_AND   = 4'b0010;
    localparam logic [3:0] ALU_OR    = 4'b0011;
    localparam logic [3:0] ALU_XOR   = 4'b0100;
    localparam logic [3:0] ALU_SLL   = 4'b0101;
    localparam logic [3:0] ALU_SRL   = 4'b0110;
    localparam logic [3:0] ALU_SRA   = 4'b0111;
    localparam logic [3:0] ALU_SLT   = 4'b1000;
    localparam logic [3:0] ALU_SLTU  = 4'b1001;
    localparam logic [3:0] ALU_LUI   = 4'b1010;
    localparam logic [3:0] ALU_AUIPC = 4'b1011;
    // WB sel
    localparam logic [1:0] WB_ALU = 2'b00;
    localparam logic [1:0] WB_MEM = 2'b01;
    localparam logic [1:0] WB_PC4 = 2'b10;
    // Mem size
    localparam logic [1:0] MEM_BYTE = 2'b00;
    localparam logic [1:0] MEM_HALF = 2'b01;
    localparam logic [1:0] MEM_WORD = 2'b10;
    // Opcodes
    localparam logic [6:0] OP_R_TYPE = 7'b0110011;
    localparam logic [6:0] OP_I_ALU  = 7'b0010011;
    localparam logic [6:0] OP_LOAD   = 7'b0000011;
    localparam logic [6:0] OP_STORE  = 7'b0100011;
    localparam logic [6:0] OP_BRANCH = 7'b1100011;
    localparam logic [6:0] OP_JAL    = 7'b1101111;
    localparam logic [6:0] OP_JALR   = 7'b1100111;
    localparam logic [6:0] OP_LUI    = 7'b0110111;
    localparam logic [6:0] OP_AUIPC  = 7'b0010111;

    // --------------------------------------------------------
    // DUT接続
    // --------------------------------------------------------
    logic [31:0] instr_i;
    logic [4:0]  rs1_addr_o, rs2_addr_o, rd_addr_o;
    logic [31:0] imm_o;
    logic [3:0]  alu_op_o;
    logic        alu_src_b_o;
    logic        mem_read_o, mem_write_o;
    logic [1:0]  mem_size_o;
    logic        mem_signed_o;
    logic        reg_write_o;
    logic [1:0]  wb_sel_o;
    logic        branch_o;
    logic [2:0]  branch_type_o;
    logic        jump_o, jalr_o;
    logic        illegal_instr_o;

    decoder dut (.*);

    // --------------------------------------------------------
    // 命令ビルダ関数
    // --------------------------------------------------------
    function automatic logic [31:0] mk_r(
        input logic [6:0] f7,
        input logic [4:0] rs2, rs1,
        input logic [2:0] f3,
        input logic [4:0] rd,
        input logic [6:0] op
    );
        return {f7, rs2, rs1, f3, rd, op};
    endfunction

    function automatic logic [31:0] mk_i(
        input logic [11:0] imm,
        input logic [4:0]  rs1,
        input logic [2:0]  f3,
        input logic [4:0]  rd,
        input logic [6:0]  op
    );
        return {imm, rs1, f3, rd, op};
    endfunction

    function automatic logic [31:0] mk_s(
        input logic [11:0] imm,
        input logic [4:0]  rs2, rs1,
        input logic [2:0]  f3,
        input logic [6:0]  op
    );
        return {imm[11:5], rs2, rs1, f3, imm[4:0], op};
    endfunction

    function automatic logic [31:0] mk_b(
        input logic [12:0] imm,   // imm[0] = 0
        input logic [4:0]  rs2, rs1,
        input logic [2:0]  f3,
        input logic [6:0]  op
    );
        return {imm[12], imm[10:5], rs2, rs1, f3, imm[4:1], imm[11], op};
    endfunction

    function automatic logic [31:0] mk_u(
        input logic [19:0] imm,   // 上位20bit [31:12]
        input logic [4:0]  rd,
        input logic [6:0]  op
    );
        return {imm, rd, op};
    endfunction

    function automatic logic [31:0] mk_j(
        input logic [20:0] imm,   // imm[0] = 0
        input logic [4:0]  rd,
        input logic [6:0]  op
    );
        return {imm[20], imm[10:1], imm[11], imm[19:12], rd, op};
    endfunction

    // --------------------------------------------------------
    // チェックタスク
    // --------------------------------------------------------
    task automatic chk1(input string n, input logic got, input logic exp);
        assert (got === exp) else begin
            $error("FAIL [%s] instr=0x%08h: exp=%0b got=%0b", n, instr_i, exp, got);
            error_count++;
        end
    endtask

    task automatic chk2(input string n, input logic [1:0] got, input logic [1:0] exp);
        assert (got === exp) else begin
            $error("FAIL [%s] instr=0x%08h: exp=%02b got=%02b", n, instr_i, exp, got);
            error_count++;
        end
    endtask

    task automatic chk4(input string n, input logic [3:0] got, input logic [3:0] exp);
        assert (got === exp) else begin
            $error("FAIL [%s] instr=0x%08h: exp=%04b got=%04b", n, instr_i, exp, got);
            error_count++;
        end
    endtask

    task automatic chk5(input string n, input logic [4:0] got, input logic [4:0] exp);
        assert (got === exp) else begin
            $error("FAIL [%s] instr=0x%08h: exp=%05b got=%05b", n, instr_i, exp, got);
            error_count++;
        end
    endtask

    task automatic chk32(input string n, input logic [31:0] got, input logic [31:0] exp);
        assert (got === exp) else begin
            $error("FAIL [%s] instr=0x%08h: exp=0x%08h got=0x%08h", n, instr_i, exp, got);
            error_count++;
        end
    endtask

    // ---- カテゴリ別共通チェック ----

    task automatic chk_r(input string name, input logic [3:0] exp_alu_op,
                          input logic [4:0] exp_rs1, exp_rs2, exp_rd);
        chk5 ({name,".rs1"},     rs1_addr_o,     exp_rs1);
        chk5 ({name,".rs2"},     rs2_addr_o,     exp_rs2);
        chk5 ({name,".rd"},      rd_addr_o,      exp_rd);
        chk4 ({name,".alu_op"},  alu_op_o,       exp_alu_op);
        chk1 ({name,".src_b"},   alu_src_b_o,    1'b0);
        chk1 ({name,".mem_r"},   mem_read_o,     1'b0);
        chk1 ({name,".mem_w"},   mem_write_o,    1'b0);
        chk1 ({name,".reg_w"},   reg_write_o,    1'b1);
        chk2 ({name,".wb_sel"},  wb_sel_o,       WB_ALU);
        chk1 ({name,".branch"},  branch_o,       1'b0);
        chk1 ({name,".jump"},    jump_o,         1'b0);
        chk1 ({name,".jalr"},    jalr_o,         1'b0);
        chk1 ({name,".illegal"}, illegal_instr_o, 1'b0);
    endtask

    task automatic chk_i_alu(input string name, input logic [3:0] exp_alu_op,
                              input logic [31:0] exp_imm);
        chk4 ({name,".alu_op"},  alu_op_o,       exp_alu_op);
        chk1 ({name,".src_b"},   alu_src_b_o,    1'b1);
        chk32({name,".imm"},     imm_o,          exp_imm);
        chk1 ({name,".mem_r"},   mem_read_o,     1'b0);
        chk1 ({name,".mem_w"},   mem_write_o,    1'b0);
        chk1 ({name,".reg_w"},   reg_write_o,    1'b1);
        chk2 ({name,".wb_sel"},  wb_sel_o,       WB_ALU);
        chk1 ({name,".branch"},  branch_o,       1'b0);
        chk1 ({name,".jump"},    jump_o,         1'b0);
        chk1 ({name,".illegal"}, illegal_instr_o, 1'b0);
    endtask

    task automatic chk_load(input string name, input logic [1:0] exp_size,
                             input logic exp_signed, input logic [31:0] exp_imm);
        chk4 ({name,".alu_op"},    alu_op_o,       ALU_ADD);
        chk1 ({name,".src_b"},     alu_src_b_o,    1'b1);
        chk32({name,".imm"},       imm_o,          exp_imm);
        chk1 ({name,".mem_r"},     mem_read_o,     1'b1);
        chk1 ({name,".mem_w"},     mem_write_o,    1'b0);
        chk2 ({name,".mem_size"},  mem_size_o,     exp_size);
        chk1 ({name,".mem_sign"},  mem_signed_o,   exp_signed);
        chk1 ({name,".reg_w"},     reg_write_o,    1'b1);
        chk2 ({name,".wb_sel"},    wb_sel_o,       WB_MEM);
        chk1 ({name,".illegal"},   illegal_instr_o, 1'b0);
    endtask

    task automatic chk_store(input string name, input logic [1:0] exp_size,
                              input logic [31:0] exp_imm);
        chk4 ({name,".alu_op"},   alu_op_o,       ALU_ADD);
        chk1 ({name,".src_b"},    alu_src_b_o,    1'b1);
        chk32({name,".imm"},      imm_o,          exp_imm);
        chk1 ({name,".mem_r"},    mem_read_o,     1'b0);
        chk1 ({name,".mem_w"},    mem_write_o,    1'b1);
        chk2 ({name,".mem_size"}, mem_size_o,     exp_size);
        chk1 ({name,".reg_w"},    reg_write_o,    1'b0);
        chk1 ({name,".branch"},   branch_o,       1'b0);
        chk1 ({name,".jump"},     jump_o,         1'b0);
        chk1 ({name,".illegal"},  illegal_instr_o, 1'b0);
    endtask

    task automatic chk_branch(input string name, input logic [3:0] exp_alu_op,
                               input logic [2:0] exp_btype, input logic [31:0] exp_imm);
        chk4 ({name,".alu_op"},   alu_op_o,       exp_alu_op);
        chk1 ({name,".src_b"},    alu_src_b_o,    1'b0);
        chk32({name,".imm"},      imm_o,          exp_imm);
        chk1 ({name,".mem_r"},    mem_read_o,     1'b0);
        chk1 ({name,".mem_w"},    mem_write_o,    1'b0);
        chk1 ({name,".reg_w"},    reg_write_o,    1'b0);
        chk1 ({name,".branch"},   branch_o,       1'b1);
        // branch_type_o は常に funct3
        assert (branch_type_o === exp_btype) else begin
            $error("FAIL [%s.btype] instr=0x%08h: exp=%03b got=%03b",
                   name, instr_i, exp_btype, branch_type_o);
            error_count++;
        end
        chk1 ({name,".jump"},     jump_o,         1'b0);
        chk1 ({name,".illegal"},  illegal_instr_o, 1'b0);
    endtask

    // --------------------------------------------------------
    // メインテスト
    // --------------------------------------------------------
    initial begin
        instr_i = 32'b0;
        #1;

        $display("=== decoder Unit Test Start ===");

        // ========================================================
        // R型命令 (opcode = 0110011)
        // ========================================================
        $display("-- R-type --");

        // ADD x3, x1, x2
        instr_i = mk_r(7'b0000000, 5'd2, 5'd1, 3'b000, 5'd3, OP_R_TYPE); #1;
        chk_r("ADD", ALU_ADD, 5'd1, 5'd2, 5'd3);

        // SUB x6, x4, x5
        instr_i = mk_r(7'b0100000, 5'd5, 5'd4, 3'b000, 5'd6, OP_R_TYPE); #1;
        chk_r("SUB", ALU_SUB, 5'd4, 5'd5, 5'd6);

        // AND x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b111, 5'd1, OP_R_TYPE); #1;
        chk_r("AND", ALU_AND, 5'd2, 5'd3, 5'd1);

        // OR  x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b110, 5'd1, OP_R_TYPE); #1;
        chk_r("OR",  ALU_OR,  5'd2, 5'd3, 5'd1);

        // XOR x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b100, 5'd1, OP_R_TYPE); #1;
        chk_r("XOR", ALU_XOR, 5'd2, 5'd3, 5'd1);

        // SLL x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b001, 5'd1, OP_R_TYPE); #1;
        chk_r("SLL", ALU_SLL, 5'd2, 5'd3, 5'd1);

        // SRL x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b101, 5'd1, OP_R_TYPE); #1;
        chk_r("SRL", ALU_SRL, 5'd2, 5'd3, 5'd1);

        // SRA x1, x2, x3
        instr_i = mk_r(7'b0100000, 5'd3, 5'd2, 3'b101, 5'd1, OP_R_TYPE); #1;
        chk_r("SRA", ALU_SRA, 5'd2, 5'd3, 5'd1);

        // SLT x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b010, 5'd1, OP_R_TYPE); #1;
        chk_r("SLT",  ALU_SLT,  5'd2, 5'd3, 5'd1);

        // SLTU x1, x2, x3
        instr_i = mk_r(7'b0000000, 5'd3, 5'd2, 3'b011, 5'd1, OP_R_TYPE); #1;
        chk_r("SLTU", ALU_SLTU, 5'd2, 5'd3, 5'd1);

        // ========================================================
        // I型ALU命令 (opcode = 0010011)
        // ========================================================
        $display("-- I-type ALU --");

        // ADDI x1, x2, 100  (imm=0x064 → sign-ext = 0x00000064)
        instr_i = mk_i(12'd100, 5'd2, 3'b000, 5'd1, OP_I_ALU); #1;
        chk_i_alu("ADDI",  ALU_ADD,  32'h00000064);

        // SLTI x3, x4, -1  (imm=0xFFF → sign-ext = 0xFFFFFFFF)
        instr_i = mk_i(12'hFFF, 5'd4, 3'b010, 5'd3, OP_I_ALU); #1;
        chk_i_alu("SLTI",  ALU_SLT,  32'hFFFFFFFF);

        // SLTIU x5, x6, 0x7FF
        instr_i = mk_i(12'h7FF, 5'd6, 3'b011, 5'd5, OP_I_ALU); #1;
        chk_i_alu("SLTIU", ALU_SLTU, 32'h000007FF);

        // XORI x7, x8, -1
        instr_i = mk_i(12'hFFF, 5'd8, 3'b100, 5'd7, OP_I_ALU); #1;
        chk_i_alu("XORI",  ALU_XOR,  32'hFFFFFFFF);

        // ORI x9, x10, 0x100
        instr_i = mk_i(12'h100, 5'd10, 3'b110, 5'd9, OP_I_ALU); #1;
        chk_i_alu("ORI",   ALU_OR,   32'h00000100);

        // ANDI x11, x12, 0x0FF
        instr_i = mk_i(12'h0FF, 5'd12, 3'b111, 5'd11, OP_I_ALU); #1;
        chk_i_alu("ANDI",  ALU_AND,  32'h000000FF);

        // SLLI x1, x2, 3  (funct7=0, shamt=3)
        instr_i = mk_i({7'b0000000, 5'd3}, 5'd2, 3'b001, 5'd1, OP_I_ALU); #1;
        chk_i_alu("SLLI",  ALU_SLL,  {{20{1'b0}}, 7'b0000000, 5'd3});

        // SRLI x1, x2, 5  (funct7=0, shamt=5)
        instr_i = mk_i({7'b0000000, 5'd5}, 5'd2, 3'b101, 5'd1, OP_I_ALU); #1;
        chk_i_alu("SRLI",  ALU_SRL,  {{20{1'b0}}, 7'b0000000, 5'd5});

        // SRAI x1, x2, 7  (funct7=0100000, shamt=7)
        instr_i = mk_i({7'b0100000, 5'd7}, 5'd2, 3'b101, 5'd1, OP_I_ALU); #1;
        chk_i_alu("SRAI",  ALU_SRA,  {{20{1'b0}}, 7'b0100000, 5'd7});

        // ========================================================
        // ロード命令 (opcode = 0000011)
        // ========================================================
        $display("-- Load --");

        // LW  x1, 4(x2)    imm=4 → 0x00000004
        instr_i = mk_i(12'd4, 5'd2, 3'b010, 5'd1, OP_LOAD); #1;
        chk_load("LW",  MEM_WORD, 1'b1, 32'h00000004);

        // LH  x1, -8(x2)   imm=0xFF8 → 0xFFFFFFF8
        instr_i = mk_i(12'hFF8, 5'd2, 3'b001, 5'd1, OP_LOAD); #1;
        chk_load("LH",  MEM_HALF, 1'b1, 32'hFFFFFFF8);

        // LB  x1, 0x7FF(x2)
        instr_i = mk_i(12'h7FF, 5'd2, 3'b000, 5'd1, OP_LOAD); #1;
        chk_load("LB",  MEM_BYTE, 1'b1, 32'h000007FF);

        // LHU x1, 16(x2)
        instr_i = mk_i(12'd16, 5'd2, 3'b101, 5'd1, OP_LOAD); #1;
        chk_load("LHU", MEM_HALF, 1'b0, 32'h00000010);

        // LBU x1, 1(x2)
        instr_i = mk_i(12'd1, 5'd2, 3'b100, 5'd1, OP_LOAD); #1;
        chk_load("LBU", MEM_BYTE, 1'b0, 32'h00000001);

        // ========================================================
        // ストア命令 (opcode = 0100011)
        // ========================================================
        $display("-- Store --");

        // SW x2, 4(x1)    imm=4
        instr_i = mk_s(12'd4, 5'd2, 5'd1, 3'b010, OP_STORE); #1;
        chk_store("SW", MEM_WORD, 32'h00000004);

        // SH x2, -4(x1)   imm=0xFFC → 0xFFFFFFFC
        instr_i = mk_s(12'hFFC, 5'd2, 5'd1, 3'b001, OP_STORE); #1;
        chk_store("SH", MEM_HALF, 32'hFFFFFFFC);

        // SB x3, 0x7FF(x4)
        instr_i = mk_s(12'h7FF, 5'd3, 5'd4, 3'b000, OP_STORE); #1;
        chk_store("SB", MEM_BYTE, 32'h000007FF);

        // S型即値エンコードの確認: imm=0xABC (b1010_1011_1100, bit11=1 → sign-ext=0xFFFFFABC)
        // imm[11:5] → instr[31:25], imm[4:0] → instr[11:7]
        instr_i = mk_s(12'hABC, 5'd5, 5'd6, 3'b010, OP_STORE); #1;
        chk32("SW.s_imm", imm_o, 32'hFFFFFABC);

        // ========================================================
        // 分岐命令 (opcode = 1100011)
        // ========================================================
        $display("-- Branch --");

        // BEQ  x1, x2, +8   imm=0x008
        instr_i = mk_b(13'h008, 5'd2, 5'd1, 3'b000, OP_BRANCH); #1;
        chk_branch("BEQ",  ALU_SUB,  3'b000, 32'h00000008);

        // BNE  x3, x4, +16
        instr_i = mk_b(13'h010, 5'd4, 5'd3, 3'b001, OP_BRANCH); #1;
        chk_branch("BNE",  ALU_SUB,  3'b001, 32'h00000010);

        // BLT  x5, x6, -4   imm=0x1FFC (13-bit 2's complement of -4)
        instr_i = mk_b(13'h1FFC, 5'd6, 5'd5, 3'b100, OP_BRANCH); #1;
        chk_branch("BLT",  ALU_SLT,  3'b100, 32'hFFFFFFFC);

        // BGE  x7, x8, +20
        instr_i = mk_b(13'h014, 5'd8, 5'd7, 3'b101, OP_BRANCH); #1;
        chk_branch("BGE",  ALU_SLT,  3'b101, 32'h00000014);

        // BLTU x9, x10, +100
        instr_i = mk_b(13'h064, 5'd10, 5'd9, 3'b110, OP_BRANCH); #1;
        chk_branch("BLTU", ALU_SLTU, 3'b110, 32'h00000064);

        // BGEU x11, x12, +200
        instr_i = mk_b(13'h0C8, 5'd12, 5'd11, 3'b111, OP_BRANCH); #1;
        chk_branch("BGEU", ALU_SLTU, 3'b111, 32'h000000C8);

        // ========================================================
        // JAL (opcode = 1101111)
        // ========================================================
        $display("-- JAL --");

        // JAL x1, +256   imm=0x100
        instr_i = mk_j(21'h100, 5'd1, OP_JAL); #1;
        chk4 ("JAL.alu_op",  alu_op_o,       ALU_ADD);
        chk1 ("JAL.src_b",   alu_src_b_o,    1'b1);
        chk32("JAL.imm",     imm_o,          32'h00000100);
        chk1 ("JAL.mem_r",   mem_read_o,     1'b0);
        chk1 ("JAL.mem_w",   mem_write_o,    1'b0);
        chk1 ("JAL.reg_w",   reg_write_o,    1'b1);
        chk2 ("JAL.wb_sel",  wb_sel_o,       WB_PC4);
        chk1 ("JAL.branch",  branch_o,       1'b0);
        chk1 ("JAL.jump",    jump_o,         1'b1);
        chk1 ("JAL.jalr",    jalr_o,         1'b0);
        chk1 ("JAL.illegal", illegal_instr_o, 1'b0);

        // JAL x0, -4  (後方ジャンプ、21-bit 2's complement)
        instr_i = mk_j(21'h1FFFFC, 5'd0, OP_JAL); #1;
        chk32("JAL.neg_imm", imm_o, 32'hFFFFFFFC);
        chk1 ("JAL.neg.illegal", illegal_instr_o, 1'b0);

        // ========================================================
        // JALR (opcode = 1100111)
        // ========================================================
        $display("-- JALR --");

        // JALR x1, x2, 8
        instr_i = mk_i(12'd8, 5'd2, 3'b000, 5'd1, OP_JALR); #1;
        chk4 ("JALR.alu_op",  alu_op_o,       ALU_ADD);
        chk1 ("JALR.src_b",   alu_src_b_o,    1'b1);
        chk32("JALR.imm",     imm_o,          32'h00000008);
        chk1 ("JALR.mem_r",   mem_read_o,     1'b0);
        chk1 ("JALR.mem_w",   mem_write_o,    1'b0);
        chk1 ("JALR.reg_w",   reg_write_o,    1'b1);
        chk2 ("JALR.wb_sel",  wb_sel_o,       WB_PC4);
        chk1 ("JALR.branch",  branch_o,       1'b0);
        chk1 ("JALR.jump",    jump_o,         1'b1);
        chk1 ("JALR.jalr",    jalr_o,         1'b1);
        chk1 ("JALR.illegal", illegal_instr_o, 1'b0);

        // ========================================================
        // LUI (opcode = 0110111)
        // ========================================================
        $display("-- LUI --");

        // LUI x5, 0xABCDE   imm[31:12]=0xABCDE → 0xABCDE000
        instr_i = mk_u(20'hABCDE, 5'd5, OP_LUI); #1;
        chk4 ("LUI.alu_op",  alu_op_o,       ALU_LUI);
        chk1 ("LUI.src_b",   alu_src_b_o,    1'b1);
        chk32("LUI.imm",     imm_o,          32'hABCDE000);
        chk1 ("LUI.mem_r",   mem_read_o,     1'b0);
        chk1 ("LUI.mem_w",   mem_write_o,    1'b0);
        chk1 ("LUI.reg_w",   reg_write_o,    1'b1);
        chk2 ("LUI.wb_sel",  wb_sel_o,       WB_ALU);
        chk1 ("LUI.branch",  branch_o,       1'b0);
        chk1 ("LUI.jump",    jump_o,         1'b0);
        chk1 ("LUI.illegal", illegal_instr_o, 1'b0);
        chk5 ("LUI.rd",      rd_addr_o,      5'd5);

        // ========================================================
        // AUIPC (opcode = 0010111)
        // ========================================================
        $display("-- AUIPC --");

        // AUIPC x6, 0x12345  → 0x12345000
        instr_i = mk_u(20'h12345, 5'd6, OP_AUIPC); #1;
        chk4 ("AUIPC.alu_op",  alu_op_o,       ALU_AUIPC);
        chk1 ("AUIPC.src_b",   alu_src_b_o,    1'b1);
        chk32("AUIPC.imm",     imm_o,          32'h12345000);
        chk1 ("AUIPC.reg_w",   reg_write_o,    1'b1);
        chk2 ("AUIPC.wb_sel",  wb_sel_o,       WB_ALU);
        chk1 ("AUIPC.illegal", illegal_instr_o, 1'b0);

        // ========================================================
        // レジスタアドレス抽出の境界値確認
        // ========================================================
        $display("-- Register address extraction --");

        // ADD x31, x30, x29
        instr_i = mk_r(7'b0, 5'd29, 5'd30, 3'b000, 5'd31, OP_R_TYPE); #1;
        chk5("REG.rs1=30",  rs1_addr_o, 5'd30);
        chk5("REG.rs2=29",  rs2_addr_o, 5'd29);
        chk5("REG.rd=31",   rd_addr_o,  5'd31);

        // ADD x0, x0, x0
        instr_i = mk_r(7'b0, 5'd0, 5'd0, 3'b000, 5'd0, OP_R_TYPE); #1;
        chk5("REG.all0.rs1", rs1_addr_o, 5'd0);
        chk5("REG.all0.rs2", rs2_addr_o, 5'd0);
        chk5("REG.all0.rd",  rd_addr_o,  5'd0);

        // ========================================================
        // 即値境界値テスト
        // ========================================================
        $display("-- Immediate boundary tests --");

        // I型: 最大正値 +0x7FF
        instr_i = mk_i(12'h7FF, 5'd1, 3'b000, 5'd2, OP_I_ALU); #1;
        chk32("IMM_I_MAX", imm_o, 32'h000007FF);

        // I型: 最小負値 -0x800
        instr_i = mk_i(12'h800, 5'd1, 3'b000, 5'd2, OP_I_ALU); #1;
        chk32("IMM_I_MIN", imm_o, 32'hFFFFF800);

        // B型: 最大正オフセット (imm=0x0FFE → +4094)
        instr_i = mk_b(13'h0FFE, 5'd1, 5'd2, 3'b000, OP_BRANCH); #1;
        chk32("IMM_B_MAX", imm_o, 32'h00000FFE);

        // B型: 最大負オフセット (imm=0x1000 → -4096 in 13-bit)
        instr_i = mk_b(13'h1000, 5'd1, 5'd2, 3'b000, OP_BRANCH); #1;
        chk32("IMM_B_MIN", imm_o, 32'hFFFFF000);

        // U型: 全ビット1 → 0xFFFFF000
        instr_i = mk_u(20'hFFFFF, 5'd1, OP_LUI); #1;
        chk32("IMM_U_ALL1", imm_o, 32'hFFFFF000);

        // J型: +0x100 (256)
        instr_i = mk_j(21'h100, 5'd1, OP_JAL); #1;
        chk32("IMM_J_POS", imm_o, 32'h00000100);

        // J型: -4 (21-bit 2's comp = 0x1FFFFC)
        instr_i = mk_j(21'h1FFFFC, 5'd1, OP_JAL); #1;
        chk32("IMM_J_NEG4", imm_o, 32'hFFFFFFFC);

        // ========================================================
        // NOP確認 (ADDI x0, x0, 0)
        // ========================================================
        $display("-- NOP (ADDI x0,x0,0) --");
        instr_i = mk_i(12'b0, 5'd0, 3'b000, 5'd0, OP_I_ALU); #1;
        chk4 ("NOP.alu_op",  alu_op_o,       ALU_ADD);
        chk1 ("NOP.src_b",   alu_src_b_o,    1'b1);
        chk1 ("NOP.reg_w",   reg_write_o,    1'b1);  // rd=x0 なので regfile が無視
        chk5 ("NOP.rd",      rd_addr_o,      5'd0);
        chk1 ("NOP.illegal", illegal_instr_o, 1'b0);

        // ========================================================
        // 不正命令テスト
        // ========================================================
        $display("-- Illegal instruction --");

        // 未定義 opcode (0000000)
        instr_i = 32'h00000000; #1;
        chk1("ILL.unknown_op", illegal_instr_o, 1'b1);
        chk1("ILL.mem_r",      mem_read_o,      1'b0);
        chk1("ILL.mem_w",      mem_write_o,     1'b0);
        chk1("ILL.reg_w",      reg_write_o,     1'b0);
        chk1("ILL.branch",     branch_o,        1'b0);
        chk1("ILL.jump",       jump_o,          1'b0);

        // 未定義 opcode (1111111)
        instr_i = 32'hFFFFFFFF; #1;
        chk1("ILL.all1_op", illegal_instr_o, 1'b1);

        // R型 funct7 不正 (funct7=0x01, funct3=000)
        instr_i = mk_r(7'b0000001, 5'd1, 5'd2, 3'b000, 5'd3, OP_R_TYPE); #1;
        chk1("ILL.r_bad_f7", illegal_instr_o, 1'b1);

        // I型ALU shift funct7 不正 (SLLI with funct7=0100000)
        instr_i = mk_i({7'b0100000, 5'd1}, 5'd2, 3'b001, 5'd3, OP_I_ALU); #1;
        chk1("ILL.slli_bad_f7", illegal_instr_o, 1'b1);

        // Branch funct3 不正 (010)
        instr_i = mk_b(13'h8, 5'd1, 5'd2, 3'b010, OP_BRANCH); #1;
        chk1("ILL.branch_f3_010", illegal_instr_o, 1'b1);
        chk1("ILL.branch_f3_010.br", branch_o, 1'b0);

        // Branch funct3 不正 (011)
        instr_i = mk_b(13'h8, 5'd1, 5'd2, 3'b011, OP_BRANCH); #1;
        chk1("ILL.branch_f3_011", illegal_instr_o, 1'b1);

        // Load funct3 不正 (011)
        instr_i = mk_i(12'h0, 5'd1, 3'b011, 5'd2, OP_LOAD); #1;
        chk1("ILL.load_f3_011", illegal_instr_o, 1'b1);

        // Store funct3 不正 (011)
        instr_i = mk_s(12'h0, 5'd1, 5'd2, 3'b011, OP_STORE); #1;
        chk1("ILL.store_f3_011", illegal_instr_o, 1'b1);

        // JALR funct3 不正 (001)
        instr_i = mk_i(12'h0, 5'd1, 3'b001, 5'd2, OP_JALR); #1;
        chk1("ILL.jalr_f3_001", illegal_instr_o, 1'b1);

        // ========================================================
        // SYSTEM opcode テスト (ECALL, EBREAK, CSR)
        // ========================================================
        $display("-- SYSTEM opcode --");

        // ECALL (opcode=1110011, funct3=000, imm=0)
        instr_i = 32'h00000073; #1;
        chk1("ECALL.illegal", illegal_instr_o, 1'b1);
        chk1("ECALL.reg_w",  reg_write_o,     1'b0);
        chk1("ECALL.mem_r",  mem_read_o,      1'b0);
        chk1("ECALL.mem_w",  mem_write_o,     1'b0);

        // EBREAK (opcode=1110011, imm=1)
        instr_i = 32'h00100073; #1;
        chk1("EBREAK.illegal", illegal_instr_o, 1'b1);

        // CSRRW (opcode=1110011, funct3=001)
        instr_i = 32'h30002073; #1;  // csrr zero, mstatus
        chk1("CSRRW.illegal", illegal_instr_o, 1'b1);

        // ========================================================
        // FENCE opcode テスト
        // ========================================================
        $display("-- FENCE opcode --");
        instr_i = 32'h0000000F; #1;  // FENCE
        chk1("FENCE.illegal", illegal_instr_o, 1'b1);
        chk1("FENCE.reg_w",  reg_write_o,     1'b0);

        // ========================================================
        // Load funct3 追加不正テスト (110, 111)
        // ========================================================
        $display("-- Load illegal funct3 --");
        instr_i = mk_i(12'h0, 5'd1, 3'b110, 5'd2, OP_LOAD); #1;
        chk1("ILL.load_f3_110", illegal_instr_o, 1'b1);
        instr_i = mk_i(12'h0, 5'd1, 3'b111, 5'd2, OP_LOAD); #1;
        chk1("ILL.load_f3_111", illegal_instr_o, 1'b1);

        // ========================================================
        // Store funct3 追加不正テスト (100, 101, 110, 111)
        // ========================================================
        $display("-- Store illegal funct3 --");
        instr_i = mk_s(12'h0, 5'd1, 5'd2, 3'b100, OP_STORE); #1;
        chk1("ILL.store_f3_100", illegal_instr_o, 1'b1);
        instr_i = mk_s(12'h0, 5'd1, 5'd2, 3'b101, OP_STORE); #1;
        chk1("ILL.store_f3_101", illegal_instr_o, 1'b1);
        instr_i = mk_s(12'h0, 5'd1, 5'd2, 3'b110, OP_STORE); #1;
        chk1("ILL.store_f3_110", illegal_instr_o, 1'b1);
        instr_i = mk_s(12'h0, 5'd1, 5'd2, 3'b111, OP_STORE); #1;
        chk1("ILL.store_f3_111", illegal_instr_o, 1'b1);

        // ========================================================
        // 相互排他: mem_read と mem_write が同時に1にならない
        // ========================================================
        $display("-- Mutual exclusion check --");
        begin
            logic [31:0] test_instrs[$];
            // R-type, I-ALU, Load, Store, Branch, JAL, JALR, LUI, AUIPC
            test_instrs.push_back(mk_r(7'b0, 5'd1, 5'd2, 3'b000, 5'd3, OP_R_TYPE));
            test_instrs.push_back(mk_i(12'd10, 5'd1, 3'b000, 5'd2, OP_I_ALU));
            test_instrs.push_back(mk_i(12'd4, 5'd1, 3'b010, 5'd2, OP_LOAD));
            test_instrs.push_back(mk_s(12'd4, 5'd1, 5'd2, 3'b010, OP_STORE));
            test_instrs.push_back(mk_b(13'd8, 5'd1, 5'd2, 3'b000, OP_BRANCH));
            test_instrs.push_back(mk_j(21'h100, 5'd1, OP_JAL));
            test_instrs.push_back(mk_i(12'd0, 5'd1, 3'b000, 5'd2, OP_JALR));
            test_instrs.push_back(mk_u(20'h12345, 5'd1, OP_LUI));
            test_instrs.push_back(mk_u(20'h12345, 5'd1, OP_AUIPC));

            foreach (test_instrs[i]) begin
                instr_i = test_instrs[i]; #1;
                assert (!(mem_read_o && mem_write_o))
                    else begin
                        $error("FAIL [mutex]: instr=0x%08h mem_read=%b mem_write=%b",
                               instr_i, mem_read_o, mem_write_o);
                        error_count++;
                    end
            end
        end

        // ========================================================
        // illegal_instr_o=1 のとき副作用なし
        // ========================================================
        $display("-- Illegal instr: no side effects --");
        begin
            logic [31:0] illegal_instrs[$];
            illegal_instrs.push_back(32'h00000000);
            illegal_instrs.push_back(32'hFFFFFFFF);
            illegal_instrs.push_back(32'h0000000F);  // FENCE
            illegal_instrs.push_back(32'h00000073);  // ECALL

            foreach (illegal_instrs[i]) begin
                instr_i = illegal_instrs[i]; #1;
                if (illegal_instr_o) begin
                    assert (reg_write_o == 1'b0 && mem_read_o == 1'b0 &&
                            mem_write_o == 1'b0 && branch_o == 1'b0 && jump_o == 1'b0)
                        else begin
                            $error("FAIL [ill_side_effect]: instr=0x%08h regw=%b memr=%b memw=%b br=%b j=%b",
                                   instr_i, reg_write_o, mem_read_o, mem_write_o, branch_o, jump_o);
                            error_count++;
                        end
                end
            end
        end

        $display("=== decoder Unit Test End (errors=%0d) ===", error_count);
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
