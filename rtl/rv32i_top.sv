// ============================================================
// rv32i_top.sv - RV32I 5段パイプラインCPU トップモジュール
// ============================================================

module rv32i_top (
    input  logic        clk,
    input  logic        rst_n,

    // 命令メモリインターフェース
    output logic [31:0] imem_addr_o,
    input  logic [31:0] imem_rdata_i,

    // データメモリインターフェース
    output logic [31:0] dmem_addr_o,
    output logic [31:0] dmem_wdata_o,
    input  logic [31:0] dmem_rdata_i,
    output logic        dmem_we_o,
    output logic        dmem_re_o,
    output logic [1:0]  dmem_size_o
);

    // ============================================================
    // パラメータ
    // ============================================================
    parameter logic [31:0] RESET_VECTOR = 32'h0000_0000;

    // ライトバック選択
    localparam logic [1:0] WB_ALU = 2'b00;
    localparam logic [1:0] WB_MEM = 2'b01;
    localparam logic [1:0] WB_PC4 = 2'b10;

    // フォワーディング選択
    localparam logic [1:0] FWD_REGFILE   = 2'b00;
    localparam logic [1:0] FWD_MEM_STAGE = 2'b01;
    localparam logic [1:0] FWD_WB_STAGE  = 2'b10;

    // ALU演算種別（オペランドA選択で使用）
    localparam logic [3:0] ALU_AUIPC = 4'b1011;

    // メモリアクセスサイズ
    localparam logic [1:0] MEM_BYTE = 2'b00;
    localparam logic [1:0] MEM_HALF = 2'b01;
    localparam logic [1:0] MEM_WORD = 2'b10;

    // PC増分・アドレスマスク
    localparam logic [31:0] PC_INCR        = 32'd4;
    localparam logic [31:0] JALR_ALIGN_MASK = ~32'h1;  // LSBクリア

    // ============================================================
    // IF ステージ
    // ============================================================
    logic [31:0] pc_r;                // PCレジスタ
    logic [31:0] pc_next_w;           // 次PC選択MUX出力
    logic [31:0] pc_plus4_w;          // PC + 4

    // ============================================================
    // ID ステージ（IF/IDパイプラインレジスタ出力）
    // ============================================================
    logic [31:0] id_pc_w;
    logic [31:0] id_instr_w;

    // ============================================================
    // ID ステージ（デコーダ出力）
    // ============================================================
    logic [4:0]  id_rs1_addr_w;
    logic [4:0]  id_rs2_addr_w;
    logic [4:0]  id_rd_addr_w;
    logic [31:0] id_imm_w;
    logic [3:0]  id_alu_op_w;
    logic        id_alu_src_b_w;
    logic        id_mem_read_w;
    logic        id_mem_write_w;
    logic [1:0]  id_mem_size_w;
    logic        id_mem_signed_w;
    logic        id_reg_write_w;
    logic [1:0]  id_wb_sel_w;
    logic        id_branch_w;
    logic [2:0]  id_branch_type_w;
    logic        id_jump_w;
    logic        id_jalr_w;
    logic        id_illegal_instr_w;  // NOTE: 現在未使用（将来の例外処理で使用予定）

    // ============================================================
    // ID ステージ（レジスタファイル出力）
    // ============================================================
    logic [31:0] id_rs1_data_w;
    logic [31:0] id_rs2_data_w;

    // ============================================================
    // EX ステージ（ID/EXパイプラインレジスタ出力）
    // ============================================================
    logic [31:0] ex_pc_w;
    logic [31:0] ex_rs1_data_w;
    logic [31:0] ex_rs2_data_w;
    logic [31:0] ex_imm_w;
    logic [4:0]  ex_rs1_addr_w;
    logic [4:0]  ex_rs2_addr_w;
    logic [4:0]  ex_rd_addr_w;
    logic [3:0]  ex_alu_op_w;
    logic        ex_alu_src_b_w;
    logic        ex_mem_read_w;
    logic        ex_mem_write_w;
    logic [1:0]  ex_mem_size_w;
    logic        ex_mem_signed_w;
    logic        ex_reg_write_w;
    logic [1:0]  ex_wb_sel_w;
    logic        ex_branch_w;
    logic [2:0]  ex_branch_type_w;
    logic        ex_jump_w;
    logic        ex_jalr_w;

    // ============================================================
    // EX ステージ（フォワーディングMUX・ALU）
    // ============================================================
    logic [31:0] ex_fwd_rs1_data_w;   // フォワーディング後 rs1データ
    logic [31:0] ex_fwd_rs2_data_w;   // フォワーディング後 rs2データ
    logic [31:0] ex_alu_operand_a_w;  // ALU入力A
    logic [31:0] ex_alu_operand_b_w;  // ALU入力B
    logic [31:0] ex_alu_result_w;     // ALU演算結果
    logic        ex_alu_zero_w;       // ALUゼロフラグ
    logic        ex_alu_negative_w;   // ALU符号ビット

    // ============================================================
    // EX ステージ（分岐・ジャンプ）
    // ============================================================
    logic        ex_branch_taken_w;   // 分岐成立フラグ
    logic [31:0] ex_branch_target_w;  // 分岐・ジャンプ先アドレス
    logic [31:0] ex_pc_plus4_w;       // EXステージ PC + 4

    // ============================================================
    // MEM ステージ（EX/MEMパイプラインレジスタ出力）
    // ============================================================
    logic [31:0] mem_alu_result_w;
    logic [31:0] mem_rs2_data_w;
    logic [4:0]  mem_rd_addr_w;
    logic        mem_mem_read_w;
    logic        mem_mem_write_w;
    logic [1:0]  mem_mem_size_w;
    logic        mem_mem_signed_w;
    logic        mem_reg_write_w;
    logic [1:0]  mem_wb_sel_w;
    logic [31:0] mem_pc4_w;

    // ============================================================
    // MEM ステージ（メモリ読み出しデータ処理）
    // ============================================================
    logic [31:0] mem_rdata_aligned_w; // サイズ・符号拡張済み読み出しデータ
    logic [7:0]  mem_byte_w;          // バイト選択結果
    logic [15:0] mem_half_w;          // ハーフワード選択結果

    // ============================================================
    // WB ステージ（MEM/WBパイプラインレジスタ出力）
    // ============================================================
    logic [31:0] wb_alu_result_w;
    logic [31:0] wb_read_data_w;
    logic [4:0]  wb_rd_addr_w;
    logic        wb_reg_write_w;
    logic [1:0]  wb_wb_sel_w;
    logic [31:0] wb_pc4_w;

    // ============================================================
    // WB ステージ（ライトバックデータ選択）
    // ============================================================
    logic [31:0] wb_data_w;           // 最終ライトバックデータ

    // ============================================================
    // ハザードユニット信号
    // ============================================================
    logic [1:0]  forward_a_w;         // フォワーディング選択 A
    logic [1:0]  forward_b_w;         // フォワーディング選択 B
    logic        stall_if_w;          // IFステージ ストール
    logic        stall_id_w;          // IDステージ ストール（stall_if_wと同値、ポート接続用）
    logic        flush_id_w;          // IF/ID・ID/EX フラッシュ
    logic        flush_ex_w;          // EX/MEM フラッシュ（ポート接続用、実効制御はstall_iで代替）

    // ============================================================
    // フォワーディング信号ラッチ（ID→EX 1サイクル遅延）
    // ハザードユニットはIDステージで検出、EXステージで適用するため
    // ============================================================
    logic [1:0]  ex_forward_a_r;      // EXステージ用 フォワーディング選択 A
    logic [1:0]  ex_forward_b_r;      // EXステージ用 フォワーディング選択 B

    // ============================================================
    // パイプライン制御（pipeline_regs接続用）
    // ============================================================
    logic        pipe_stall_w;        // パイプラインレジスタ ストール信号
    logic        pipe_flush_w;        // パイプラインレジスタ フラッシュ信号

    // ############################################################
    // サブモジュール インスタンス
    // ############################################################

    // ============================================================
    // デコーダ（IDステージ）
    // ============================================================
    decoder u_decoder (
        .instr_i          (id_instr_w),
        .rs1_addr_o       (id_rs1_addr_w),
        .rs2_addr_o       (id_rs2_addr_w),
        .rd_addr_o        (id_rd_addr_w),
        .imm_o            (id_imm_w),
        .alu_op_o         (id_alu_op_w),
        .alu_src_b_o      (id_alu_src_b_w),
        .mem_read_o       (id_mem_read_w),
        .mem_write_o      (id_mem_write_w),
        .mem_size_o       (id_mem_size_w),
        .mem_signed_o     (id_mem_signed_w),
        .reg_write_o      (id_reg_write_w),
        .wb_sel_o         (id_wb_sel_w),
        .branch_o         (id_branch_w),
        .branch_type_o    (id_branch_type_w),
        .jump_o           (id_jump_w),
        .jalr_o           (id_jalr_w),
        .illegal_instr_o  (id_illegal_instr_w)
    );

    // ============================================================
    // レジスタファイル（IDステージ読み出し / WBステージ書き込み）
    // ============================================================
    regfile u_regfile (
        .clk              (clk),
        .rst_n            (rst_n),
        .rs1_addr_i       (id_rs1_addr_w),
        .rs2_addr_i       (id_rs2_addr_w),
        .rd_addr_i        (wb_rd_addr_w),
        .rd_data_i        (wb_data_w),
        .rd_we_i          (wb_reg_write_w),
        .rs1_data_o       (id_rs1_data_w),
        .rs2_data_o       (id_rs2_data_w)
    );

    // ============================================================
    // ALU（EXステージ）
    // ============================================================
    alu u_alu (
        .alu_op_i         (ex_alu_op_w),
        .operand_a_i      (ex_alu_operand_a_w),
        .operand_b_i      (ex_alu_operand_b_w),
        .result_o         (ex_alu_result_w),
        .zero_o           (ex_alu_zero_w),
        .negative_o       (ex_alu_negative_w)
    );

    // ============================================================
    // パイプラインレジスタ（IF/ID, ID/EX, EX/MEM, MEM/WB）
    // ============================================================
    pipeline_regs u_pipeline_regs (
        .clk              (clk),
        .rst_n            (rst_n),
        .stall_i          (pipe_stall_w),
        .flush_i          (pipe_flush_w),

        // IF/ID
        .if_pc_i          (pc_r),
        .if_instr_i       (imem_rdata_i),
        .id_pc_o          (id_pc_w),
        .id_instr_o       (id_instr_w),

        // ID/EX
        .id_pc_i          (id_pc_w),
        .id_rs1_data_i    (id_rs1_data_w),
        .id_rs2_data_i    (id_rs2_data_w),
        .id_imm_i         (id_imm_w),
        .id_rs1_addr_i    (id_rs1_addr_w),
        .id_rs2_addr_i    (id_rs2_addr_w),
        .id_rd_addr_i     (id_rd_addr_w),
        .id_alu_op_i      (id_alu_op_w),
        .id_alu_src_b_i   (id_alu_src_b_w),
        .id_mem_read_i    (id_mem_read_w),
        .id_mem_write_i   (id_mem_write_w),
        .id_mem_size_i    (id_mem_size_w),
        .id_mem_signed_i  (id_mem_signed_w),
        .id_reg_write_i   (id_reg_write_w),
        .id_wb_sel_i      (id_wb_sel_w),
        .id_branch_i      (id_branch_w),
        .id_branch_type_i (id_branch_type_w),
        .id_jump_i        (id_jump_w),
        .id_jalr_i        (id_jalr_w),
        .ex_pc_o          (ex_pc_w),
        .ex_rs1_data_o    (ex_rs1_data_w),
        .ex_rs2_data_o    (ex_rs2_data_w),
        .ex_imm_o         (ex_imm_w),
        .ex_rs1_addr_o    (ex_rs1_addr_w),
        .ex_rs2_addr_o    (ex_rs2_addr_w),
        .ex_rd_addr_o     (ex_rd_addr_w),
        .ex_alu_op_o      (ex_alu_op_w),
        .ex_alu_src_b_o   (ex_alu_src_b_w),
        .ex_mem_read_o    (ex_mem_read_w),
        .ex_mem_write_o   (ex_mem_write_w),
        .ex_mem_size_o    (ex_mem_size_w),
        .ex_mem_signed_o  (ex_mem_signed_w),
        .ex_reg_write_o   (ex_reg_write_w),
        .ex_wb_sel_o      (ex_wb_sel_w),
        .ex_branch_o      (ex_branch_w),
        .ex_branch_type_o (ex_branch_type_w),
        .ex_jump_o        (ex_jump_w),
        .ex_jalr_o        (ex_jalr_w),

        // EX/MEM
        .ex_alu_result_i  (ex_alu_result_w),
        .ex_rs2_data_i    (ex_fwd_rs2_data_w),
        .ex_rd_addr_i     (ex_rd_addr_w),
        .ex_mem_read_i    (ex_mem_read_w),
        .ex_mem_write_i   (ex_mem_write_w),
        .ex_mem_size_i    (ex_mem_size_w),
        .ex_mem_signed_i  (ex_mem_signed_w),
        .ex_reg_write_i   (ex_reg_write_w),
        .ex_wb_sel_i      (ex_wb_sel_w),
        .ex_pc4_i         (ex_pc_plus4_w),
        .mem_alu_result_o (mem_alu_result_w),
        .mem_rs2_data_o   (mem_rs2_data_w),
        .mem_rd_addr_o    (mem_rd_addr_w),
        .mem_mem_read_o   (mem_mem_read_w),
        .mem_mem_write_o  (mem_mem_write_w),
        .mem_mem_size_o   (mem_mem_size_w),
        .mem_mem_signed_o (mem_mem_signed_w),
        .mem_reg_write_o  (mem_reg_write_w),
        .mem_wb_sel_o     (mem_wb_sel_w),
        .mem_pc4_o        (mem_pc4_w),

        // MEM/WB
        .mem_alu_result_i (mem_alu_result_w),
        .mem_read_data_i  (mem_rdata_aligned_w),
        .mem_rd_addr_i    (mem_rd_addr_w),
        .mem_reg_write_i  (mem_reg_write_w),
        .mem_wb_sel_i     (mem_wb_sel_w),
        .mem_pc4_i        (mem_pc4_w),
        .wb_alu_result_o  (wb_alu_result_w),
        .wb_read_data_o   (wb_read_data_w),
        .wb_rd_addr_o     (wb_rd_addr_w),
        .wb_reg_write_o   (wb_reg_write_w),
        .wb_wb_sel_o      (wb_wb_sel_w),
        .wb_pc4_o         (wb_pc4_w)
    );

    // ============================================================
    // ハザードユニット（全ステージ監視）
    // ============================================================
    hazard_unit u_hazard_unit (
        .id_rs1_addr_i    (id_rs1_addr_w),
        .id_rs2_addr_i    (id_rs2_addr_w),
        .ex_rd_addr_i     (ex_rd_addr_w),
        .ex_reg_write_i   (ex_reg_write_w),
        .ex_mem_read_i    (ex_mem_read_w),
        .mem_rd_addr_i    (mem_rd_addr_w),
        .mem_reg_write_i  (mem_reg_write_w),
        .branch_taken_i   (ex_branch_taken_w),
        .jump_i           (ex_jump_w),
        .forward_a_o      (forward_a_w),
        .forward_b_o      (forward_b_w),
        .stall_if_o       (stall_if_w),
        .stall_id_o       (stall_id_w),
        .flush_id_o       (flush_id_w),
        .flush_ex_o       (flush_ex_w)
    );

    // ############################################################
    // ステージロジック
    // ############################################################

    // ============================================================
    // IF ステージ: PCレジスタ・次PC選択MUX
    // ============================================================

    // PC + 4
    assign pc_plus4_w = pc_r + PC_INCR;

    // 次PC選択MUX
    //   分岐成立 or ジャンプ → EXステージ算出のターゲットアドレス
    //   通常               → PC + 4
    always_comb begin
        if (ex_branch_taken_w || ex_jump_w)
            pc_next_w = ex_branch_target_w;
        else
            pc_next_w = pc_plus4_w;
    end

    // PCレジスタ（同期リセット、ストール時保持）
    always_ff @(posedge clk) begin
        if (!rst_n)
            pc_r <= RESET_VECTOR;
        else if (!stall_if_w)
            pc_r <= pc_next_w;
    end

    // 命令メモリアドレス出力
    assign imem_addr_o = pc_r;

    // ============================================================
    // パイプライン制御信号
    // ============================================================
    assign pipe_stall_w = stall_if_w;   // ロードユーズストール
    assign pipe_flush_w = flush_id_w;   // 制御ハザードフラッシュ

    // ============================================================
    // フォワーディング信号ラッチ（ID→EX 1サイクル遅延）
    // ハザードユニットはIDステージで検出し、EXステージで適用する。
    // ストール/フラッシュ時はバブルが入るため FWD_REGFILE にリセット。
    // ============================================================
    always_ff @(posedge clk) begin
        if (!rst_n || pipe_stall_w || pipe_flush_w) begin
            ex_forward_a_r <= FWD_REGFILE;
            ex_forward_b_r <= FWD_REGFILE;
        end else begin
            ex_forward_a_r <= forward_a_w;
            ex_forward_b_r <= forward_b_w;
        end
    end

    // ============================================================
    // EX ステージ: フォワーディングMUX
    //   FWD_REGFILE   → ID/EXレジスタの rs_data（通常パス）
    //   FWD_MEM_STAGE → EX/MEMレジスタの alu_result
    //   FWD_WB_STAGE  → WBステージの wb_data
    // ============================================================
    always_comb begin
        case (ex_forward_a_r)
            FWD_MEM_STAGE: ex_fwd_rs1_data_w = mem_alu_result_w;
            FWD_WB_STAGE:  ex_fwd_rs1_data_w = wb_data_w;
            default:       ex_fwd_rs1_data_w = ex_rs1_data_w;
        endcase
    end

    always_comb begin
        case (ex_forward_b_r)
            FWD_MEM_STAGE: ex_fwd_rs2_data_w = mem_alu_result_w;
            FWD_WB_STAGE:  ex_fwd_rs2_data_w = wb_data_w;
            default:       ex_fwd_rs2_data_w = ex_rs2_data_w;
        endcase
    end

    // ============================================================
    // EX ステージ: ALUオペランド選択
    // ============================================================

    // オペランドA: AUIPCのみPC、それ以外はフォワーディング済みrs1
    always_comb begin
        if (ex_alu_op_w == ALU_AUIPC)
            ex_alu_operand_a_w = ex_pc_w;
        else
            ex_alu_operand_a_w = ex_fwd_rs1_data_w;
    end

    // オペランドB: alu_src_b=1 → 即値、=0 → フォワーディング済みrs2
    always_comb begin
        if (ex_alu_src_b_w)
            ex_alu_operand_b_w = ex_imm_w;
        else
            ex_alu_operand_b_w = ex_fwd_rs2_data_w;
    end

    // ============================================================
    // EX ステージ: 分岐判定
    //   BEQ/BNE  → ALU=SUB、ゼロフラグで判定
    //   BLT/BGE  → ALU=SLT、result[0] で判定
    //   BLTU/BGEU→ ALU=SLTU、result[0] で判定
    // ============================================================
    always_comb begin
        ex_branch_taken_w = 1'b0;
        if (ex_branch_w) begin
            case (ex_branch_type_w)
                3'b000:  ex_branch_taken_w =  ex_alu_zero_w;       // BEQ
                3'b001:  ex_branch_taken_w = !ex_alu_zero_w;       // BNE
                3'b100:  ex_branch_taken_w =  ex_alu_result_w[0];  // BLT
                3'b101:  ex_branch_taken_w = !ex_alu_result_w[0];  // BGE
                3'b110:  ex_branch_taken_w =  ex_alu_result_w[0];  // BLTU
                3'b111:  ex_branch_taken_w = !ex_alu_result_w[0];  // BGEU
                default: ex_branch_taken_w = 1'b0;
            endcase
        end
    end

    // ============================================================
    // EX ステージ: 分岐・ジャンプターゲットアドレス
    //   JALR     → (rs1 + imm) & ~1  ← ALU結果を使用
    //   Branch/JAL → PC_EX + imm
    // ============================================================
    always_comb begin
        if (ex_jalr_w)
            ex_branch_target_w = ex_alu_result_w & JALR_ALIGN_MASK;
        else
            ex_branch_target_w = ex_pc_w + ex_imm_w;
    end

    // EXステージ PC + 4（JAL/JALRリンクアドレス用）
    assign ex_pc_plus4_w = ex_pc_w + PC_INCR;

    // ============================================================
    // MEM ステージ: データメモリインターフェース
    // ============================================================
    assign dmem_addr_o  = mem_alu_result_w;   // アドレス = ALU演算結果(base+offset)
    assign dmem_wdata_o = mem_rs2_data_w;     // ストアデータ = rs2
    assign dmem_we_o    = mem_mem_write_w;    // 書き込みイネーブル
    assign dmem_re_o    = mem_mem_read_w;     // 読み出しイネーブル
    assign dmem_size_o  = mem_mem_size_w;     // アクセスサイズ

    // ============================================================
    // MEM ステージ: ロードデータ アライメント・符号拡張
    //   addr[1:0] に基づきバイト/ハーフワードを抽出し、
    //   mem_signed に応じて符号拡張 or ゼロ拡張する。
    // ============================================================

    // バイト選択（addr[1:0]）
    always_comb begin
        case (mem_alu_result_w[1:0])
            2'b00:   mem_byte_w = dmem_rdata_i[7:0];
            2'b01:   mem_byte_w = dmem_rdata_i[15:8];
            2'b10:   mem_byte_w = dmem_rdata_i[23:16];
            2'b11:   mem_byte_w = dmem_rdata_i[31:24];
            default: mem_byte_w = 8'b0;
        endcase
    end

    // ハーフワード選択（addr[1]）
    always_comb begin
        case (mem_alu_result_w[1])
            1'b0:    mem_half_w = dmem_rdata_i[15:0];
            1'b1:    mem_half_w = dmem_rdata_i[31:16];
            default: mem_half_w = 16'b0;
        endcase
    end

    // サイズに応じた符号/ゼロ拡張
    always_comb begin
        case (mem_mem_size_w)
            MEM_BYTE: mem_rdata_aligned_w = mem_mem_signed_w
                ? {{24{mem_byte_w[7]}},  mem_byte_w}
                : {24'b0,               mem_byte_w};
            MEM_HALF: mem_rdata_aligned_w = mem_mem_signed_w
                ? {{16{mem_half_w[15]}}, mem_half_w}
                : {16'b0,               mem_half_w};
            default:  mem_rdata_aligned_w = dmem_rdata_i;
        endcase
    end

    // ============================================================
    // WB ステージ: ライトバックデータ選択MUX
    //   WB_ALU → ALU演算結果
    //   WB_MEM → メモリ読み出しデータ
    //   WB_PC4 → PC + 4（JAL/JALRリンクアドレス）
    // ============================================================
    always_comb begin
        case (wb_wb_sel_w)
            WB_ALU:  wb_data_w = wb_alu_result_w;
            WB_MEM:  wb_data_w = wb_read_data_w;
            WB_PC4:  wb_data_w = wb_pc4_w;
            default: wb_data_w = wb_alu_result_w;
        endcase
    end

endmodule
