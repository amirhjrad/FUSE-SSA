`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module fused_attn_pe (
    input  wire                         s_clk,
    input  wire                         s_rst,

    input  wire [`POPCOUNT_WIDTH-1:0]   i_v_th,          // 6-bit firing threshold
    input  wire                         i_valid,
    input  wire [`WORD_WIDTH-1:0]       i_q_word,        // 128-bit interleaved Q token
    input  wire [`WORD_WIDTH-1:0]       i_k_word,        // 128-bit interleaved K token

    output wire [`TIME_STEPS-1:0]       o_attn_spikes,   // 4-bit binary attention output
    output wire                         o_attn_valid
);

    // 1. De-interleave 128-bit words into four 32-bit vectors (pure wiring, 0 LUTs)
    wire [`HEAD_DIM-1:0] w_q_t [0:`TIME_STEPS-1];
    wire [`HEAD_DIM-1:0] w_k_t [0:`TIME_STEPS-1];

    genvar t, ch;
    generate
        for (t = 0; t < `TIME_STEPS; t = t + 1) begin : gen_deinterleave_t
            for (ch = 0; ch < `HEAD_DIM; ch = ch + 1) begin : gen_deinterleave_ch
                assign w_q_t[t][ch] = i_q_word[4*ch + t];
                assign w_k_t[t][ch] = i_k_word[4*ch + t];
            end
        end
    endgenerate

    // 2. Operand Isolation (True Clock-Enable via i_valid gating) & Parallel 32-to-6 Popcount
    wire [`POPCOUNT_WIDTH-1:0] w_popcount       [0:`TIME_STEPS-1];
    wire [`POPCOUNT_WIDTH-1:0] w_popcount_gated [0:`TIME_STEPS-1];
    wire [`TIME_STEPS-1:0]     w_pop_valid;

    // Track unconditional i_valid for 2 cycles (matching popcount_32_to_6 latency)
    // so LIF_group receives a continuous valid stream even when a lane is zero-gated.
    reg [1:0] r_valid_pipe;
    always @(posedge s_clk) begin
        if (s_rst)
            r_valid_pipe <= 2'b00;
        else
            r_valid_pipe <= {r_valid_pipe[0], i_valid};
    end

    generate
        for (t = 0; t < `TIME_STEPS; t = t + 1) begin : gen_popcount_t
            wire q_has_spike = |w_q_t[t];
            wire k_has_spike = |w_k_t[t];
            wire active_mask = q_has_spike & k_has_spike;

            // Gate i_valid to disable Popcount registers via CE when Q_t or K_t is all-zero
            wire gated_valid = i_valid & active_mask;

            wire [`HEAD_DIM-1:0] qk_and = w_q_t[t] & w_k_t[t];

            popcount_32_to_6 u_popcount (
                .s_clk       ( s_clk          ),
                .s_rst       ( s_rst          ),
                .i_spikes_32 ( qk_and         ),
                .i_valid     ( gated_valid    ),
                .o_popcount  ( w_popcount[t]  ),
                .o_valid     ( w_pop_valid[t] )
            );

            // Clamp score to 0 when the lane was gated (w_pop_valid[t] == 0)
            assign w_popcount_gated[t] = w_pop_valid[t] ? w_popcount[t] : {`POPCOUNT_WIDTH{1'b0}};
        end
    endgenerate

    // 3. Pack 4x6-bit scores into 24-bit word and stream directly into LIF_group
    wire [`ATTN_PACKED_WIDTH-1:0] w_packed_scores;
    assign w_packed_scores = {w_popcount_gated[3], w_popcount_gated[2], w_popcount_gated[1], w_popcount_gated[0]};

    LIF_group #(
        .PACKED_WIDTH ( `ATTN_PACKED_WIDTH )
    ) u_attn_lif_group (
        .s_clk          ( s_clk           ),
        .s_rst          ( s_rst           ),
        .i_v_th         ( i_v_th          ),
        .i_valid        ( r_valid_pipe[1] ),
        .i_packed_in    ( w_packed_scores ),
        .o_spikes_out   ( o_attn_spikes   ),
        .o_spikes_valid ( o_attn_valid    )
    );

endmodule