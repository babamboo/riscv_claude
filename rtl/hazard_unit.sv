// ============================================================
// hazard_unit.sv - ハザード検出・解決ユニット
// RV32I 5段パイプライン IPコア
//
// 純粋な組み合わせ論理回路（クロックなし）
// - フォワーディング選択信号生成（EX/MEM優先 > MEM/WB）
// - ロードユーズストール検出（1サイクルストール）
// - 制御ハザード検出（分岐・ジャンプ時フラッシュ）
// - 優先順位: ロードユーズ(stall) > EX/MEM fwd > MEM/WB fwd > 制御ハザード
// ============================================================

module hazard_unit (
    // IDステージ ソースレジスタアドレス
    input  logic [4:0] id_rs1_addr_i,
    input  logic [4:0] id_rs2_addr_i,

    // EXステージ デスティネーション情報
    input  logic [4:0] ex_rd_addr_i,
    input  logic       ex_reg_write_i,
    input  logic       ex_mem_read_i,

    // MEMステージ デスティネーション情報
    input  logic [4:0] mem_rd_addr_i,
    input  logic       mem_reg_write_i,

    // 制御ハザード
    input  logic       branch_taken_i,
    input  logic       jump_i,

    // フォワーディング選択信号
    output logic [1:0] forward_a_o,      // ALUオペランドA
    output logic [1:0] forward_b_o,      // ALUオペランドB

    // ストール・フラッシュ信号
    output logic       stall_if_o,       // IFストール
    output logic       stall_id_o,       // IDストール
    output logic       flush_id_o,       // ID/EXパイプラインレジスタ フラッシュ
    output logic       flush_ex_o        // EX/MEMパイプラインレジスタ フラッシュ
);

    // ============================================================
    // フォワーディング選択値
    // ============================================================
    localparam logic [1:0] FWD_REGFILE   = 2'b00; // レジスタファイルから（通常）
    localparam logic [1:0] FWD_MEM_STAGE = 2'b01; // EX/MEMレジスタからフォワード
    localparam logic [1:0] FWD_WB_STAGE  = 2'b10; // MEM/WBレジスタからフォワード

    // ============================================================
    // ロードユーズストール検出
    // ============================================================
    logic load_use_stall_w;
    assign load_use_stall_w =
        ex_mem_read_i &&
        (ex_rd_addr_i != 5'b0) &&
        (ex_rd_addr_i == id_rs1_addr_i || ex_rd_addr_i == id_rs2_addr_i);

    // ============================================================
    // フォワーディング・ストール・フラッシュ生成
    // ============================================================
    always_comb begin
        // ---- デフォルト ----
        forward_a_o = FWD_REGFILE;
        forward_b_o = FWD_REGFILE;
        stall_if_o  = load_use_stall_w;
        stall_id_o  = load_use_stall_w;
        flush_id_o  = 1'b0;
        flush_ex_o  = load_use_stall_w; // ロードユーズ: EXへバブル挿入

        // ---- EX/MEMフォワーディング（優先度高） ----
        if (ex_reg_write_i && (ex_rd_addr_i != 5'b0) &&
                (ex_rd_addr_i == id_rs1_addr_i)) begin
            forward_a_o = FWD_MEM_STAGE;
        end
        if (ex_reg_write_i && (ex_rd_addr_i != 5'b0) &&
                (ex_rd_addr_i == id_rs2_addr_i)) begin
            forward_b_o = FWD_MEM_STAGE;
        end

        // ---- MEM/WBフォワーディング（EX/MEM非ヒット時のみ） ----
        if (mem_reg_write_i && (mem_rd_addr_i != 5'b0) &&
                (mem_rd_addr_i == id_rs1_addr_i) &&
                !(ex_reg_write_i && (ex_rd_addr_i != 5'b0) &&
                  (ex_rd_addr_i == id_rs1_addr_i))) begin
            forward_a_o = FWD_WB_STAGE;
        end
        if (mem_reg_write_i && (mem_rd_addr_i != 5'b0) &&
                (mem_rd_addr_i == id_rs2_addr_i) &&
                !(ex_reg_write_i && (ex_rd_addr_i != 5'b0) &&
                  (ex_rd_addr_i == id_rs2_addr_i))) begin
            forward_b_o = FWD_WB_STAGE;
        end

        // ---- 制御ハザード（ストール優先: load_use時はflush_id=0） ----
        if ((branch_taken_i || jump_i) && !load_use_stall_w) begin
            flush_id_o = 1'b1;
            flush_ex_o = 1'b1;
        end
    end

endmodule
