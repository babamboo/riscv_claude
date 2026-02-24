// ============================================================
// decoder.sv - Instruction Decoder (IDステージ)
// RV32I 5段パイプライン IPコア
// ============================================================

module decoder (
    input  logic [31:0] instr_i,          // 命令語

    output logic [4:0]  rs1_addr_o,       // ソースレジスタ1
    output logic [4:0]  rs2_addr_o,       // ソースレジスタ2
    output logic [4:0]  rd_addr_o,        // デスティネーションレジスタ
    output logic [31:0] imm_o,            // 符号拡張済み即値

    output logic [3:0]  alu_op_o,         // ALU演算種別
    output logic        alu_src_b_o,      // ALU-B選択(0:rs2, 1:imm)

    output logic        mem_read_o,       // メモリ読み出し
    output logic        mem_write_o,      // メモリ書き込み
    output logic [1:0]  mem_size_o,       // アクセスサイズ
    output logic        mem_signed_o,     // 符号拡張(ロード)

    output logic        reg_write_o,      // レジスタ書き込み
    output logic [1:0]  wb_sel_o,         // ライトバック選択

    output logic        branch_o,         // 分岐命令フラグ
    output logic [2:0]  branch_type_o,    // 分岐種別(funct3)
    output logic        jump_o,           // ジャンプフラグ
    output logic        jalr_o,           // JALRフラグ

    output logic        illegal_instr_o   // 不正命令
);

    // --------------------------------------------------------
    // ALU演算種別
    // --------------------------------------------------------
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

    // --------------------------------------------------------
    // ライトバック選択
    // --------------------------------------------------------
    localparam logic [1:0] WB_ALU = 2'b00;
    localparam logic [1:0] WB_MEM = 2'b01;
    localparam logic [1:0] WB_PC4 = 2'b10;

    // --------------------------------------------------------
    // メモリアクセスサイズ
    // --------------------------------------------------------
    localparam logic [1:0] MEM_BYTE = 2'b00;
    localparam logic [1:0] MEM_HALF = 2'b01;
    localparam logic [1:0] MEM_WORD = 2'b10;

    // --------------------------------------------------------
    // Opcode定義
    // --------------------------------------------------------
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
    // フィールド抽出
    // --------------------------------------------------------
    logic [6:0] opcode_w;
    logic [2:0] funct3_w;
    logic [6:0] funct7_w;

    assign opcode_w = instr_i[6:0];
    assign funct3_w = instr_i[14:12];
    assign funct7_w = instr_i[31:25];

    // 固定フィールド（常に該当ビットから取得）
    assign rs1_addr_o    = instr_i[19:15];
    assign rs2_addr_o    = instr_i[24:20];
    assign rd_addr_o     = instr_i[11:7];
    assign branch_type_o = funct3_w;

    // --------------------------------------------------------
    // 即値生成（各フォーマット）
    // --------------------------------------------------------
    logic [31:0] imm_i_w, imm_s_w, imm_b_w, imm_u_w, imm_j_w;

    assign imm_i_w = {{20{instr_i[31]}}, instr_i[31:20]};
    assign imm_s_w = {{20{instr_i[31]}}, instr_i[31:25], instr_i[11:7]};
    assign imm_b_w = {{19{instr_i[31]}}, instr_i[31], instr_i[7],
                      instr_i[30:25], instr_i[11:8], 1'b0};
    assign imm_u_w = {instr_i[31:12], 12'b0};
    assign imm_j_w = {{11{instr_i[31]}}, instr_i[31], instr_i[19:12],
                      instr_i[20], instr_i[30:21], 1'b0};

    // --------------------------------------------------------
    // 制御信号デコード（純粋組み合わせ論理）
    // --------------------------------------------------------
    always_comb begin
        // デフォルト：不正命令（全制御信号 = 0、illegal = 1）
        alu_op_o        = 4'b0;
        alu_src_b_o     = 1'b0;
        mem_read_o      = 1'b0;
        mem_write_o     = 1'b0;
        mem_size_o      = 2'b0;
        mem_signed_o    = 1'b0;
        reg_write_o     = 1'b0;
        wb_sel_o        = 2'b0;
        branch_o        = 1'b0;
        jump_o          = 1'b0;
        jalr_o          = 1'b0;
        illegal_instr_o = 1'b1;
        imm_o           = 32'b0;

        case (opcode_w)

            // ------------------------------------------------
            // R型: ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU
            // ------------------------------------------------
            OP_R_TYPE: begin
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_ALU;
                illegal_instr_o = 1'b0;

                case (funct3_w)
                    3'b000: case (funct7_w)
                                7'b0000000: alu_op_o = ALU_ADD;
                                7'b0100000: alu_op_o = ALU_SUB;
                                default:    illegal_instr_o = 1'b1;
                            endcase
                    3'b001: if (funct7_w == 7'b0000000) alu_op_o = ALU_SLL;
                            else                         illegal_instr_o = 1'b1;
                    3'b010: if (funct7_w == 7'b0000000) alu_op_o = ALU_SLT;
                            else                         illegal_instr_o = 1'b1;
                    3'b011: if (funct7_w == 7'b0000000) alu_op_o = ALU_SLTU;
                            else                         illegal_instr_o = 1'b1;
                    3'b100: if (funct7_w == 7'b0000000) alu_op_o = ALU_XOR;
                            else                         illegal_instr_o = 1'b1;
                    3'b101: case (funct7_w)
                                7'b0000000: alu_op_o = ALU_SRL;
                                7'b0100000: alu_op_o = ALU_SRA;
                                default:    illegal_instr_o = 1'b1;
                            endcase
                    3'b110: if (funct7_w == 7'b0000000) alu_op_o = ALU_OR;
                            else                         illegal_instr_o = 1'b1;
                    3'b111: if (funct7_w == 7'b0000000) alu_op_o = ALU_AND;
                            else                         illegal_instr_o = 1'b1;
                    default: illegal_instr_o = 1'b1;
                endcase
            end

            // ------------------------------------------------
            // I型ALU: ADDI/SLTI/SLTIU/XORI/ORI/ANDI/SLLI/SRLI/SRAI
            // ------------------------------------------------
            OP_I_ALU: begin
                alu_src_b_o     = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_ALU;
                imm_o           = imm_i_w;
                illegal_instr_o = 1'b0;

                case (funct3_w)
                    3'b000: alu_op_o = ALU_ADD;   // ADDI
                    3'b010: alu_op_o = ALU_SLT;   // SLTI
                    3'b011: alu_op_o = ALU_SLTU;  // SLTIU
                    3'b100: alu_op_o = ALU_XOR;   // XORI
                    3'b110: alu_op_o = ALU_OR;    // ORI
                    3'b111: alu_op_o = ALU_AND;   // ANDI
                    3'b001: if (funct7_w == 7'b0000000) alu_op_o = ALU_SLL;   // SLLI
                            else                         illegal_instr_o = 1'b1;
                    3'b101: case (funct7_w)                                    // SRLI/SRAI
                                7'b0000000: alu_op_o = ALU_SRL;
                                7'b0100000: alu_op_o = ALU_SRA;
                                default:    illegal_instr_o = 1'b1;
                            endcase
                    default: illegal_instr_o = 1'b1;
                endcase
            end

            // ------------------------------------------------
            // ロード: LB/LH/LW/LBU/LHU
            // ------------------------------------------------
            OP_LOAD: begin
                alu_op_o        = ALU_ADD;
                alu_src_b_o     = 1'b1;
                mem_read_o      = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_MEM;
                imm_o           = imm_i_w;
                illegal_instr_o = 1'b0;

                case (funct3_w)
                    3'b000: begin mem_size_o = MEM_BYTE; mem_signed_o = 1'b1; end  // LB
                    3'b001: begin mem_size_o = MEM_HALF; mem_signed_o = 1'b1; end  // LH
                    3'b010: begin mem_size_o = MEM_WORD; mem_signed_o = 1'b1; end  // LW
                    3'b100: begin mem_size_o = MEM_BYTE; mem_signed_o = 1'b0; end  // LBU
                    3'b101: begin mem_size_o = MEM_HALF; mem_signed_o = 1'b0; end  // LHU
                    default: illegal_instr_o = 1'b1;
                endcase
            end

            // ------------------------------------------------
            // ストア: SB/SH/SW
            // ------------------------------------------------
            OP_STORE: begin
                alu_op_o        = ALU_ADD;
                alu_src_b_o     = 1'b1;
                mem_write_o     = 1'b1;
                imm_o           = imm_s_w;
                illegal_instr_o = 1'b0;

                case (funct3_w)
                    3'b000: mem_size_o = MEM_BYTE;   // SB
                    3'b001: mem_size_o = MEM_HALF;   // SH
                    3'b010: mem_size_o = MEM_WORD;   // SW
                    default: illegal_instr_o = 1'b1;
                endcase
            end

            // ------------------------------------------------
            // 分岐: BEQ/BNE/BLT/BGE/BLTU/BGEU
            // ------------------------------------------------
            OP_BRANCH: begin
                branch_o        = 1'b1;
                imm_o           = imm_b_w;
                illegal_instr_o = 1'b0;

                case (funct3_w)
                    3'b000: alu_op_o = ALU_SUB;    // BEQ
                    3'b001: alu_op_o = ALU_SUB;    // BNE
                    3'b100: alu_op_o = ALU_SLT;    // BLT
                    3'b101: alu_op_o = ALU_SLT;    // BGE
                    3'b110: alu_op_o = ALU_SLTU;   // BLTU
                    3'b111: alu_op_o = ALU_SLTU;   // BGEU
                    default: begin
                        branch_o        = 1'b0;
                        illegal_instr_o = 1'b1;
                    end
                endcase
            end

            // ------------------------------------------------
            // JAL
            // ------------------------------------------------
            OP_JAL: begin
                alu_op_o        = ALU_ADD;
                alu_src_b_o     = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_PC4;
                jump_o          = 1'b1;
                imm_o           = imm_j_w;
                illegal_instr_o = 1'b0;
            end

            // ------------------------------------------------
            // JALR
            // ------------------------------------------------
            OP_JALR: begin
                if (funct3_w == 3'b000) begin
                    alu_op_o        = ALU_ADD;
                    alu_src_b_o     = 1'b1;
                    reg_write_o     = 1'b1;
                    wb_sel_o        = WB_PC4;
                    jump_o          = 1'b1;
                    jalr_o          = 1'b1;
                    imm_o           = imm_i_w;
                    illegal_instr_o = 1'b0;
                end
                // funct3 != 0 は不正命令（デフォルト illegal=1 が適用）
            end

            // ------------------------------------------------
            // LUI
            // ------------------------------------------------
            OP_LUI: begin
                alu_op_o        = ALU_LUI;
                alu_src_b_o     = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_ALU;
                imm_o           = imm_u_w;
                illegal_instr_o = 1'b0;
            end

            // ------------------------------------------------
            // AUIPC
            // ------------------------------------------------
            OP_AUIPC: begin
                alu_op_o        = ALU_AUIPC;
                alu_src_b_o     = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_ALU;
                imm_o           = imm_u_w;
                illegal_instr_o = 1'b0;
            end

            // ------------------------------------------------
            // デフォルト: 不正命令（デフォルト値がそのまま適用）
            // ------------------------------------------------
            default: begin /* illegal_instr_o = 1 はデフォルト適用済み */ end

        endcase
    end

endmodule
