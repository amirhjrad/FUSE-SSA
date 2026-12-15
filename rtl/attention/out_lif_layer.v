`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module out_lif_layer (
    input  wire                                         s_clk,
    input  wire                                         s_rst,

    input  wire                                         i_valid,
    input  wire [`HEAD_DIM * `OUT_PACKED_WIDTH - 1 : 0] i_acc_flat,

    output reg  [`WORD_WIDTH-1:0]                       o_out_word,
    output wire                                         o_out_valid
);

    wire [`TIME_STEPS-1:0] w_ch_out_spikes [0:`HEAD_DIM-1];
    wire [`HEAD_DIM-1:0]   w_ch_out_valid;

    // 32 Parallel LIF_group units (1 per channel)
    genvar ch;
    generate
        for (ch = 0; ch < `HEAD_DIM; ch = ch + 1) begin : gen_out_lif
            LIF_group #(
                .PACKED_WIDTH ( `OUT_PACKED_WIDTH ) // 48 bits
            ) u_out_lif_group (
                .s_clk          ( s_clk                                                    ),
                .s_rst          ( s_rst                                                    ),
                .i_v_th         ( `OUT_LIF_THRESHOLD                                       ), // 12'd4
                .i_valid        ( i_valid                                                  ),
                .i_packed_in    ( i_acc_flat[ch * `OUT_PACKED_WIDTH +: `OUT_PACKED_WIDTH] ),
                .o_spikes_out   ( w_ch_out_spikes[ch]                                      ),
                .o_spikes_valid ( w_ch_out_valid[ch]                                       )
            );
        end
    endgenerate

    // Re-interleave 32 channels x 4 timesteps into 128-bit word (pure wiring)
    wire [`WORD_WIDTH-1:0] w_reinterleaved_out;
    genvar t_idx, c_idx;
    generate
        for (c_idx = 0; c_idx < `HEAD_DIM; c_idx = c_idx + 1) begin : gen_reint_ch
            for (t_idx = 0; t_idx < `TIME_STEPS; t_idx = t_idx + 1) begin : gen_reint_t
                assign w_reinterleaved_out[4*c_idx + t_idx] = w_ch_out_spikes[c_idx][t_idx];
            end
        end
    endgenerate

    assign o_out_valid = w_ch_out_valid[0];

    always @(posedge s_clk) begin
        if (s_rst)
            o_out_word <= {`WORD_WIDTH{1'b0}};
        else
            o_out_word <= w_reinterleaved_out;
    end

endmodule
