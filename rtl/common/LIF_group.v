`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module LIF_group #(
    parameter PACKED_WIDTH = 24
)(
    input  wire                             s_clk,
    input  wire                             s_rst,

    input  wire [PACKED_WIDTH/4 - 1 : 0]    i_v_th,
    input  wire                             i_valid,
    input  wire [PACKED_WIDTH - 1 : 0]      i_packed_in,    // Packed timesteps: {t3, t2, t1, t0}

    output wire [`TIME_STEPS - 1 : 0]       o_spikes_out,   // Aligned 4-bit spikes: {t3, t2, t1, t0}
    output wire                             o_spikes_valid
);

    localparam STEP_WIDTH = PACKED_WIDTH / 4;

    wire w_spike_t0, w_spike_t1, w_spike_t2, w_spike_t3;
    wire w_valid_t0, w_valid_t1, w_valid_t2, w_valid_t3;

    wire [STEP_WIDTH - 1 : 0] w_v_mem_t0;
    wire [STEP_WIDTH - 1 : 0] w_v_mem_t1;
    wire [STEP_WIDTH - 1 : 0] w_v_mem_t2;
    wire [STEP_WIDTH - 1 : 0] w_v_mem_t3;

    // Delay registers to align input timesteps with the sequential membrane chain
    reg [PACKED_WIDTH - 1 : 0] r_data_d0 = 0;
    reg [PACKED_WIDTH - 1 : 0] r_data_d1 = 0;
    reg [PACKED_WIDTH - 1 : 0] r_data_d2 = 0;
    reg [PACKED_WIDTH - 1 : 0] r_data_d3 = 0;

    reg r_valid_d0 = 0;
    reg r_valid_d1 = 0;
    reg r_valid_d2 = 0;
    reg r_valid_d3 = 0;

    // Delay registers to align early spikes (t0, t1, t2) with t3 output
    reg r_spike_t0_d1 = 0, r_spike_t0_d2 = 0, r_spike_t0_d3 = 0;
    reg r_spike_t1_d1 = 0, r_spike_t1_d2 = 0;
    reg r_spike_t2_d1 = 0;

    assign o_spikes_out   = {w_spike_t3, r_spike_t2_d1, r_spike_t1_d2, r_spike_t0_d3};
    assign o_spikes_valid = w_valid_t3;

    always @(posedge s_clk) begin
        r_data_d0  <= i_packed_in;
        r_data_d1  <= r_data_d0;
        r_data_d2  <= r_data_d1;
        r_data_d3  <= r_data_d2;

        r_valid_d0 <= i_valid;
        r_valid_d1 <= r_valid_d0;
        r_valid_d2 <= r_valid_d1;
        r_valid_d3 <= r_valid_d2;

        // Align t0 spike (3 cycles delay)
        r_spike_t0_d1 <= w_spike_t0;
        r_spike_t0_d2 <= r_spike_t0_d1;
        r_spike_t0_d3 <= r_spike_t0_d2;

        // Align t1 spike (2 cycles delay)
        r_spike_t1_d1 <= w_spike_t1;
        r_spike_t1_d2 <= r_spike_t1_d1;

        // Align t2 spike (1 cycle delay)
        r_spike_t2_d1 <= w_spike_t2;
    end

    // Stage 0: Timestep t=0 (Initial membrane potential = 0)
    proj_lif #(
        .MEM_WIDTH ( STEP_WIDTH )
    ) u_lif_t0 (
        .s_clk    ( s_clk                        ),
        .s_rst    ( s_rst                        ),
        .i_v_th   ( i_v_th                       ),
        .i_syn_in ( r_data_d0[STEP_WIDTH - 1 : 0] ),
        .i_valid  ( r_valid_d0                   ),
        .i_v_mem  ( {STEP_WIDTH{1'b0}}           ),
        .o_spike  ( w_spike_t0                   ),
        .o_valid  ( w_valid_t0                   ),
        .o_v_mem  ( w_v_mem_t0                   )
    );

    // Stage 1: Timestep t=1
    proj_lif #(
        .MEM_WIDTH ( STEP_WIDTH )
    ) u_lif_t1 (
        .s_clk    ( s_clk                                     ),
        .s_rst    ( s_rst                                     ),
        .i_v_th   ( i_v_th                                    ),
        .i_syn_in ( r_data_d1[STEP_WIDTH*2 - 1 : STEP_WIDTH]  ),
        .i_valid  ( w_valid_t0                                ),
        .i_v_mem  ( w_v_mem_t0                                ),
        .o_spike  ( w_spike_t1                                ),
        .o_valid  ( w_valid_t1                                ),
        .o_v_mem  ( w_v_mem_t1                                )
    );

    // Stage 2: Timestep t=2
    proj_lif #(
        .MEM_WIDTH ( STEP_WIDTH )
    ) u_lif_t2 (
        .s_clk    ( s_clk                                       ),
        .s_rst    ( s_rst                                       ),
        .i_v_th   ( i_v_th                                      ),
        .i_syn_in ( r_data_d2[STEP_WIDTH*3 - 1 : STEP_WIDTH*2]  ),
        .i_valid  ( w_valid_t1                                  ),
        .i_v_mem  ( w_v_mem_t1                                  ),
        .o_spike  ( w_spike_t2                                  ),
        .o_valid  ( w_valid_t2                                  ),
        .o_v_mem  ( w_v_mem_t2                                  )
    );

    // Stage 3: Timestep t=3
    proj_lif #(
        .MEM_WIDTH ( STEP_WIDTH )
    ) u_lif_t3 (
        .s_clk    ( s_clk                                       ),
        .s_rst    ( s_rst                                       ),
        .i_v_th   ( i_v_th                                      ),
        .i_syn_in ( r_data_d3[PACKED_WIDTH - 1 : STEP_WIDTH*3]  ),
        .i_valid  ( w_valid_t2                                  ),
        .i_v_mem  ( w_v_mem_t2                                  ),
        .o_spike  ( w_spike_t3                                  ),
        .o_valid  ( w_valid_t3                                  ),
        .o_v_mem  ( w_v_mem_t3                                  )
    );

endmodule
