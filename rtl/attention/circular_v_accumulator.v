`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module circular_v_accumulator #(
    parameter TOKEN_NUM  = `TOKEN_NUM,
    parameter TOK_ADDR_W = `TOK_ADDR_W
)(
    input  wire                                         s_clk,
    input  wire                                         s_rst,

    // Inputs from fused_attn_pe and V-matrix memory (synchronized)
    input  wire                                         i_valid,
    input  wire [`TIME_STEPS-1:0]                       i_attn_spikes, // 4-bit A[i,j] spikes {t3,t2,t1,t0}
    input  wire [`WORD_WIDTH-1:0]                       i_v_word,      // 128-bit interleaved V[j] token

    // Accumulated outputs for all 32 channels (each channel has 4x12-bit = 48-bit packed word)
    output reg  [`HEAD_DIM * `OUT_PACKED_WIDTH - 1 : 0] o_acc_flat,
    output reg                                          o_acc_valid
);

    localparam STEP_OUT_W = `OUT_PACKED_WIDTH / `TIME_STEPS; // 12 bits per timestep
    localparam ACC_W      = TOK_ADDR_W + 1;                   // e.g., 7 bits for N=64, 9 bits for N=196

    // De-interleave 128-bit V token into [timestep][channel] (pure wiring, 0 LUTs)
    wire [`HEAD_DIM-1:0] w_v_t [0:`TIME_STEPS-1];
    genvar t, ch;
    generate
        for (t = 0; t < `TIME_STEPS; t = t + 1) begin : gen_v_deint_t
            for (ch = 0; ch < `HEAD_DIM; ch = ch + 1) begin : gen_v_deint_ch
                assign w_v_t[t][ch] = i_v_word[4*ch + t];
            end
        end
    endgenerate

    // Token counter (0 to TOKEN_NUM - 1)
    reg [TOK_ADDR_W-1:0] r_tok_cnt;

    // Circular accumulator registers: 32 channels x 4 timesteps x ACC_W bits
    reg [ACC_W-1:0] r_acc [0:`HEAD_DIM-1][0:`TIME_STEPS-1];

    // Combinational next-step values (current binary product + previous accumulation)
    wire [ACC_W-1:0] w_term [0:`HEAD_DIM-1][0:`TIME_STEPS-1];
    wire [ACC_W-1:0] w_sum  [0:`HEAD_DIM-1][0:`TIME_STEPS-1];

    generate
        for (ch = 0; ch < `HEAD_DIM; ch = ch + 1) begin : gen_calc_ch
            for (t = 0; t < `TIME_STEPS; t = t + 1) begin : gen_calc_t
                // Binary multiplication: A[i,j,t] & V[j,ch,t]
                assign w_term[ch][t] = {{(ACC_W-1){1'b0}}, (i_attn_spikes[t] & w_v_t[t][ch])};
                // Circular feedback: start fresh on r_tok_cnt == 0, else accumulate
                assign w_sum[ch][t]  = (r_tok_cnt == {TOK_ADDR_W{1'b0}}) ? w_term[ch][t] : (r_acc[ch][t] + w_term[ch][t]);
            end
        end
    endgenerate

    integer c_idx, t_idx;
    always @(posedge s_clk) begin
        if (s_rst) begin
            r_tok_cnt   <= {TOK_ADDR_W{1'b0}};
            o_acc_valid <= 1'b0;
            o_acc_flat  <= {(`HEAD_DIM * `OUT_PACKED_WIDTH){1'b0}};
            for (c_idx = 0; c_idx < `HEAD_DIM; c_idx = c_idx + 1) begin
                for (t_idx = 0; t_idx < `TIME_STEPS; t_idx = t_idx + 1) begin
                    r_acc[c_idx][t_idx] <= {ACC_W{1'b0}};
                end
            end
        end else begin
            o_acc_valid <= 1'b0; // Default pulse low

            if (i_valid) begin
                // Update circular accumulators for all 32 channels and 4 timesteps
                for (c_idx = 0; c_idx < `HEAD_DIM; c_idx = c_idx + 1) begin
                    for (t_idx = 0; t_idx < `TIME_STEPS; t_idx = t_idx + 1) begin
                        r_acc[c_idx][t_idx] <= w_sum[c_idx][t_idx];
                    end
                end

                // Check if all tokens (0 .. TOKEN_NUM-1) for the current row have been accumulated
                if (r_tok_cnt == (TOKEN_NUM - 1)) begin
                    r_tok_cnt   <= {TOK_ADDR_W{1'b0}};
                    o_acc_valid <= 1'b1;

                    // Latch final sums into packed 48-bit output per channel (zero-extended to 12 bits)
                    for (c_idx = 0; c_idx < `HEAD_DIM; c_idx = c_idx + 1) begin
                        o_acc_flat[c_idx * `OUT_PACKED_WIDTH +: `OUT_PACKED_WIDTH] <= {
                            {(STEP_OUT_W-ACC_W){1'b0}}, w_sum[c_idx][3],
                            {(STEP_OUT_W-ACC_W){1'b0}}, w_sum[c_idx][2],
                            {(STEP_OUT_W-ACC_W){1'b0}}, w_sum[c_idx][1],
                            {(STEP_OUT_W-ACC_W){1'b0}}, w_sum[c_idx][0]
                        };
                    end
                end else begin
                    r_tok_cnt <= r_tok_cnt + 1'b1;
                end
            end
        end
    end

endmodule