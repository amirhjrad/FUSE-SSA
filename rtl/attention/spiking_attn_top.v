`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module spiking_attn_top #(
    parameter HEAD_NUM    = `MULTI_HEAD_NUMS,
    parameter TOKEN_NUM   = `TOKEN_NUM,
    parameter TOTAL_WORDS = `TOTAL_WORDS,
    parameter HEAD_ADDR_W = `HEAD_ADDR_W,
    parameter TOK_ADDR_W  = `TOK_ADDR_W,
    parameter TOT_WORD_W  = `TOT_WORD_W,
    parameter PE_LATENCY  = 7                 // 2 cycles (popcount) + 5 cycles (LIF_group)
)(
    input  wire                     s_clk,
    input  wire                     s_rst,

    // Control Interface
    input  wire                     i_start,
    output wire                     o_done,
    output wire                     o_busy,

    // Parallel Memory Write Interface
    input  wire                     i_q_we,
    input  wire                     i_k_we,
    input  wire                     i_v_we,
    input  wire [TOT_WORD_W-1:0]    i_wr_addr,
    input  wire [`WORD_WIDTH-1:0]   i_q_wr_data,
    input  wire [`WORD_WIDTH-1:0]   i_k_wr_data,
    input  wire [`WORD_WIDTH-1:0]   i_v_wr_data,

    // Final Attention Output Stream
    output wire                     o_out_valid,
    output wire [HEAD_ADDR_W-1:0]   o_out_head,
    output wire [TOK_ADDR_W-1:0]    o_out_token,
    output wire [`WORD_WIDTH-1:0]   o_out_word
);

    wire [TOT_WORD_W-1:0]                        w_q_addr, w_k_addr, w_v_addr;
    wire                                         w_pe_valid;
    wire [`WORD_WIDTH-1:0]                       w_q_word, w_k_word, w_v_word;
    wire [`TIME_STEPS-1:0]                       w_attn_spikes;
    wire                                         w_attn_valid;
    wire [`HEAD_DIM * `OUT_PACKED_WIDTH - 1 : 0] w_acc_flat;
    wire                                         w_acc_valid;
    wire                                         w_lif_layer_valid;

    // 1. Control Unit (FSM & Address Generator)
    attn_controller #(
        .HEAD_NUM    ( HEAD_NUM    ),
        .TOKEN_NUM   ( TOKEN_NUM   ),
        .HEAD_ADDR_W ( HEAD_ADDR_W ),
        .TOK_ADDR_W  ( TOK_ADDR_W  ),
        .TOT_WORD_W  ( TOT_WORD_W  ),
        .PE_LATENCY  ( PE_LATENCY  )
    ) u_controller (
        .s_clk           ( s_clk             ),
        .s_rst           ( s_rst             ),
        .i_start         ( i_start           ),
        .o_busy          ( o_busy            ),
        .o_done          ( o_done            ),
        .o_q_addr        ( w_q_addr          ),
        .o_k_addr        ( w_k_addr          ),
        .o_v_addr        ( w_v_addr          ),
        .o_pe_valid      ( w_pe_valid        ),
        .i_out_lif_valid ( w_lif_layer_valid ),
        .o_out_valid     ( o_out_valid       ),
        .o_out_head      ( o_out_head        ),
        .o_out_token     ( o_out_token       )
    );

    // 2. On-Chip Q, K, V Memory Bank
    qkv_mem_bank #(
        .MEM_DEPTH  ( TOTAL_WORDS ),
        .TOT_WORD_W ( TOT_WORD_W  )
    ) u_mem_bank (
        .s_clk       ( s_clk       ),
        .i_q_we      ( i_q_we      ),
        .i_k_we      ( i_k_we      ),
        .i_v_we      ( i_v_we      ),
        .i_wr_addr   ( i_wr_addr   ),
        .i_q_wr_data ( i_q_wr_data ),
        .i_k_wr_data ( i_k_wr_data ),
        .i_v_wr_data ( i_v_wr_data ),
        .i_q_rd_addr ( w_q_addr    ),
        .i_k_rd_addr ( w_k_addr    ),
        .i_v_rd_addr ( w_v_addr    ),
        .o_q_word    ( w_q_word    ),
        .o_k_word    ( w_k_word    ),
        .o_v_word    ( w_v_word    )
    );

    // 3. Stage 1 Datapath: Fused Attention PE (Q*K Popcount + Attention LIF)
    fused_attn_pe u_fused_attn_pe (
        .s_clk         ( s_clk               ),
        .s_rst         ( s_rst               ),
        .i_v_th        ( `ATTN_LIF_THRESHOLD ),
        .i_valid       ( w_pe_valid          ),
        .i_q_word      ( w_q_word            ),
        .i_k_word      ( w_k_word            ),
        .o_attn_spikes ( w_attn_spikes       ),
        .o_attn_valid  ( w_attn_valid        )
    );

    // 4. Stage 2 Datapath: Circular V Accumulator (A * V without FIFO/BRAM)
    circular_v_accumulator #(
        .TOKEN_NUM  ( TOKEN_NUM  ),
        .TOK_ADDR_W ( TOK_ADDR_W )
    ) u_circular_v_acc (
        .s_clk         ( s_clk         ),
        .s_rst         ( s_rst         ),
        .i_valid       ( w_attn_valid  ),
        .i_attn_spikes ( w_attn_spikes ),
        .i_v_word      ( w_v_word      ),
        .o_acc_flat    ( w_acc_flat    ),
        .o_acc_valid   ( w_acc_valid   )
    );

    // 5. Stage 3 Datapath: 32 Parallel Output LIF_group Units
    out_lif_layer u_out_lif_layer (
        .s_clk       ( s_clk             ),
        .s_rst       ( s_rst             ),
        .i_valid     ( w_acc_valid       ),
        .i_acc_flat  ( w_acc_flat        ),
        .o_out_word  ( o_out_word        ),
        .o_out_valid ( w_lif_layer_valid )
    );

endmodule