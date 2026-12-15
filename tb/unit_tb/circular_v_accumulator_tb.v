`timescale 1ns / 1ps
`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module tb_circular_v_accumulator;

    reg                                          s_clk;
    reg                                          s_rst;
    reg                                          i_valid;
    reg  [`TIME_STEPS-1:0]                       i_attn_spikes;
    reg  [`WORD_WIDTH-1:0]                       i_v_word;

    wire [`HEAD_DIM * `OUT_PACKED_WIDTH - 1 : 0] o_acc_flat;
    wire                                         o_acc_valid;

    circular_v_accumulator u_dut (
        .s_clk         ( s_clk         ),
        .s_rst         ( s_rst         ),
        .i_valid       ( i_valid       ),
        .i_attn_spikes ( i_attn_spikes ),
        .i_v_word      ( i_v_word      ),
        .o_acc_flat    ( o_acc_flat    ),
        .o_acc_valid   ( o_acc_valid   )
    );

    initial s_clk = 1'b0;
    always #(`CLK_PERIOD / 2) s_clk = ~s_clk;

    // Extract 12-bit value for a specific channel and timestep from o_acc_flat
    wire [11:0] ch0_t0  = o_acc_flat[0*48 + 0  +: 12];
    wire [11:0] ch0_t1  = o_acc_flat[0*48 + 12 +: 12];
    wire [11:0] ch0_t2  = o_acc_flat[0*48 + 24 +: 12];
    wire [11:0] ch0_t3  = o_acc_flat[0*48 + 36 +: 12];
    wire [11:0] ch31_t3 = o_acc_flat[31*48 + 36 +: 12];

    integer j;
    initial begin
        s_rst         = 1'b1;
        i_valid       = 1'b0;
        i_attn_spikes = 4'd0;
        i_v_word      = 128'd0;

        #50;
        s_rst = 1'b0;
        #20;

        // Row 0: 64 back-to-back tokens
        // attn_spikes = 4'b0101 (t0=1, t1=0, t2=1, t3=0)
        // v_word = all 1s -> Expected sums: t0=64, t1=0, t2=64, t3=0
        for (j = 0; j < 64; j = j + 1) begin
            @(posedge s_clk);
            i_valid       <= 1'b1;
            i_attn_spikes <= 4'b0101;
            i_v_word      <= {128{1'b1}};
        end

        // Row 1 (immediately on next cycle, zero-stall): 64 back-to-back tokens
        // attn_spikes = 4'b1111 (all 1s)
        // v_word = active only on even tokens (j[0] == 0) -> Expected sums: 32 for all timesteps
        for (j = 0; j < 64; j = j + 1) begin
            @(posedge s_clk);
            i_valid       <= 1'b1;
            i_attn_spikes <= 4'b1111;
            i_v_word      <= (j % 2 == 0) ? {128{1'b1}} : 128'd0;
        end

        @(posedge s_clk);
        i_valid <= 1'b0;

        #60;
        $finish;
    end

    integer row_cnt = 0;
    always @(posedge s_clk) begin
        if (o_acc_valid) begin
            row_cnt = row_cnt + 1;
            if (row_cnt == 1) begin
                $display("[Row 0] ch0 = {t3:%0d, t2:%0d, t1:%0d, t0:%0d} | Expected = {0, 64, 0, 64} -> %s",
                         ch0_t3, ch0_t2, ch0_t1, ch0_t0,
                         (ch0_t3==0 && ch0_t2==64 && ch0_t1==0 && ch0_t0==64) ? "PASS" : "FAIL");
            end else if (row_cnt == 2) begin
                $display("[Row 1] ch0_t0 = %0d, ch31_t3 = %0d | Expected = 32, 32 -> %s",
                         ch0_t0, ch31_t3,
                         (ch0_t0==32 && ch31_t3==32) ? "PASS" : "FAIL");
            end
        end
    end

endmodule
