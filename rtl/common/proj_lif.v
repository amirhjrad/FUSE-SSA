`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"
// Leaky Integrate-and-Fire (LIF) neuron model with hard reset:
// V[t] = (V[t-1] + X[t]) / 2, where tau = 2.

module proj_lif #(
    parameter MEM_WIDTH = 6
)(
    input  wire                         s_clk,
    input  wire                         s_rst,

    input  wire [MEM_WIDTH - 1 : 0]     i_v_th,      // Firing threshold voltage
    input  wire [MEM_WIDTH - 1 : 0]     i_syn_in,    // Unsigned synaptic input X[t]
    input  wire                         i_valid,
    input  wire [MEM_WIDTH - 1 : 0]     i_v_mem,     // Previous membrane potential V[t-1]

    output reg                          o_spike,     // Output binary spike (0 or 1)
    output reg                          o_valid = 1'b0,
    output reg  [MEM_WIDTH - 1 : 0]     o_v_mem      // Updated membrane potential V[t]
);

    // Extra MSB prevents overflow before right-shifting by 1 (tau = 2)
    wire [MEM_WIDTH : 0]     w_v_sum;
    wire [MEM_WIDTH - 1 : 0] w_v_leaked;

    assign w_v_sum    = {1'b0, i_syn_in} + {1'b0, i_v_mem};
    assign w_v_leaked = w_v_sum[MEM_WIDTH : 1];

    // 1. Spike Firing Logic
    always @(posedge s_clk or posedge s_rst) begin
        if (s_rst)
            o_spike <= 1'b0;
        else if ((w_v_leaked >= i_v_th) && i_valid)
            o_spike <= 1'b1;
        else
            o_spike <= 1'b0;
    end

    // 2. Valid Signal Pipeline Register
    always @(posedge s_clk) begin
        if (s_rst)
            o_valid <= 1'b0;
        else
            o_valid <= i_valid;
    end

    // 3. Membrane Potential Update (Hard Reset to 0 upon firing)
    always @(posedge s_clk or posedge s_rst) begin
        if (s_rst)
            o_v_mem <= {MEM_WIDTH{1'b0}};
        else if ((w_v_leaked < i_v_th) && i_valid)
            o_v_mem <= w_v_leaked;
        else
            o_v_mem <= {MEM_WIDTH{1'b0}};
    end

endmodule
