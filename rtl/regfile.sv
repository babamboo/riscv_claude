// ============================================================
// regfile.sv - Register File
// RV32I 5段パイプライン IPコア
// ============================================================

module regfile (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [4:0]  rs1_addr_i,   // 読み出しポート1 アドレス
    input  logic [4:0]  rs2_addr_i,   // 読み出しポート2 アドレス
    input  logic [4:0]  rd_addr_i,    // 書き込みアドレス
    input  logic [31:0] rd_data_i,    // 書き込みデータ
    input  logic        rd_we_i,      // 書き込みイネーブル
    output logic [31:0] rs1_data_o,   // 読み出しデータ1
    output logic [31:0] rs2_data_o    // 読み出しデータ2
);

    localparam int NUM_REGS = 32;

    // --------------------------------------------------------
    // レジスタファイル本体
    // --------------------------------------------------------
    logic [31:0] regs_r [NUM_REGS-1:0];

    // --------------------------------------------------------
    // 書き込み（同期、rst_n アクティブLow）
    // --------------------------------------------------------
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            for (int i = 0; i < NUM_REGS; i++) begin
                regs_r[i] <= 32'b0;
            end
        end else if (rd_we_i && (rd_addr_i != 5'b0)) begin
            regs_r[rd_addr_i] <= rd_data_i;
        end
    end

    // --------------------------------------------------------
    // 読み出し（組み合わせ、Write-First方式）
    // x0 は常に 0 を返す（最高優先）
    // 同一サイクルに書き込みがある場合は書き込み後の値を返す
    // --------------------------------------------------------
    always_comb begin
        // rs1
        if (rs1_addr_i == 5'b0) begin
            rs1_data_o = 32'b0;
        end else if (rd_we_i && (rd_addr_i == rs1_addr_i)) begin
            rs1_data_o = rd_data_i;   // Write-First
        end else begin
            rs1_data_o = regs_r[rs1_addr_i];
        end

        // rs2
        if (rs2_addr_i == 5'b0) begin
            rs2_data_o = 32'b0;
        end else if (rd_we_i && (rd_addr_i == rs2_addr_i)) begin
            rs2_data_o = rd_data_i;   // Write-First
        end else begin
            rs2_data_o = regs_r[rs2_addr_i];
        end
    end

endmodule
