`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

(* use_dsp = "no" *)
module popcount_32_to_6 (
    input  wire                         s_clk,
    input  wire                         s_rst,
    input  wire [`HEAD_DIM-1:0]         i_spikes_32,  // 32-bit ANDed spike vector
    input  wire                         i_valid,
    output reg  [`POPCOUNT_WIDTH-1:0]   o_popcount,   // 6-bit count (0 to 32, no overflow)
    output reg                          o_valid
);

    // Stage 1: Partition 32 bits into four 8-bit chunks (max sum per chunk = 8 -> 4 bits)
    reg [3:0] stage1_sum [0:3];
    reg       stage1_valid;

    integer j;
    always @(posedge s_clk) begin
        if (s_rst) begin
            stage1_valid <= 1'b0;
            for (j = 0; j < 4; j = j + 1)
                stage1_sum[j] <= 4'd0;
        end else begin
            stage1_valid <= i_valid;
            // True Clock-Enable (CE): update registers only when i_valid is high
            if (i_valid) begin
                for (j = 0; j < 4; j = j + 1) begin
                    stage1_sum[j] <= i_spikes_32[j*8 + 0] + i_spikes_32[j*8 + 1] +
                                     i_spikes_32[j*8 + 2] + i_spikes_32[j*8 + 3] +
                                     i_spikes_32[j*8 + 4] + i_spikes_32[j*8 + 5] +
                                     i_spikes_32[j*8 + 6] + i_spikes_32[j*8 + 7];
                end
            end
        end
    end

    // Stage 2: Sum the four 4-bit partial counts into a 6-bit final count (max = 32)
    always @(posedge s_clk) begin
        if (s_rst) begin
            o_popcount <= 6'd0;
            o_valid    <= 1'b0;
        end else begin
            o_valid <= stage1_valid;
            // True Clock-Enable (CE): update output register only when stage1_valid is high
            if (stage1_valid) begin
                o_popcount <= {2'b00, stage1_sum[0]} + {2'b00, stage1_sum[1]} +
                              {2'b00, stage1_sum[2]} + {2'b00, stage1_sum[3]};
            end
        end
    end

endmodule