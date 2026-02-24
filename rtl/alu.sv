// ============================================================
// alu.sv - ALU (Arithmetic Logic Unit)
// RV32I 5段パイプライン IPコア
// ============================================================

module alu (
    input  logic [3:0]  alu_op_i,      // 演算種別
    input  logic [31:0] operand_a_i,   // オペランドA
    input  logic [31:0] operand_b_i,   // オペランドB
    output logic [31:0] result_o,      // 演算結果
    output logic        zero_o,        // result_o == 0
    output logic        negative_o     // result_o[31]（符号ビット）
);

    // --------------------------------------------------------
    // ALU演算種別パラメータ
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
    // 演算本体（純粋組み合わせ論理）
    // --------------------------------------------------------
    always_comb begin
        case (alu_op_i)
            ALU_ADD:   result_o = operand_a_i + operand_b_i;
            ALU_SUB:   result_o = operand_a_i - operand_b_i;
            ALU_AND:   result_o = operand_a_i & operand_b_i;
            ALU_OR:    result_o = operand_a_i | operand_b_i;
            ALU_XOR:   result_o = operand_a_i ^ operand_b_i;
            ALU_SLL:   result_o = operand_a_i << operand_b_i[4:0];
            ALU_SRL:   result_o = operand_a_i >> operand_b_i[4:0];
            ALU_SRA:   result_o = 32'($signed(operand_a_i) >>> operand_b_i[4:0]);
            ALU_SLT:   result_o = ($signed(operand_a_i) < $signed(operand_b_i)) ? 32'd1 : 32'd0;
            ALU_SLTU:  result_o = (operand_a_i < operand_b_i) ? 32'd1 : 32'd0;
            ALU_LUI:   result_o = operand_b_i;
            ALU_AUIPC: result_o = operand_a_i + operand_b_i;
            default:   result_o = 32'b0;
        endcase
    end

    // --------------------------------------------------------
    // フラグ出力
    // --------------------------------------------------------
    assign zero_o     = (result_o == 32'b0);
    assign negative_o = result_o[31];

endmodule
