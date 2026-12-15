`timescale 1ns / 1ps
`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module tb_popcount;

    reg                       s_clk;
    reg                       s_rst;
    reg  [`HEAD_DIM-1:0]      i_spikes_32;
    reg                       i_valid;

    wire [`POPCOUNT_WIDTH-1:0] o_popcount;
    wire                       o_valid;

    popcount_32_to_6 u_dut (
        .s_clk       ( s_clk       ),
        .s_rst       ( s_rst       ),
        .i_spikes_32 ( i_spikes_32 ),
        .i_valid     ( i_valid     ),
        .o_popcount  ( o_popcount  ),
        .o_valid     ( o_valid     )
    );

    initial s_clk = 1'b0;
    always #(`CLK_PERIOD / 2) s_clk = ~s_clk;

    initial begin
        s_rst       = 1'b1;
        i_spikes_32 = 32'd0;
        i_valid     = 1'b0;

        #50;
        s_rst = 1'b0;
        #20;

        // Test 1: All zeros -> Expected: 0
        @(posedge s_clk);
        i_valid     <= 1'b1;
        i_spikes_32 <= 32'h0000_0000;

        // Test 2: Alternating bits (0101...) -> Expected: 16
        @(posedge s_clk);
        i_valid     <= 1'b1;
        i_spikes_32 <= 32'h5555_5555;

        // Test 3: All ones (32 bits = 1) -> Expected: 32 (Fixes reference overflow bug!)
        @(posedge s_clk);
        i_valid     <= 1'b1;
        i_spikes_32 <= 32'hFFFF_FFFF;

        // Test 4: Specific pattern (1 + 2 + 3 + 4 = 10 ones) -> Expected: 10
        @(posedge s_clk);
        i_valid     <= 1'b1;
        i_spikes_32 <= 32'h0F_07_03_01;

        @(posedge s_clk);
        i_valid     <= 1'b0;
        i_spikes_32 <= 32'd0;

        #100;
        $finish;
    end

    integer test_idx = 0;
    always @(posedge s_clk) begin
        if (o_valid) begin
            test_idx = test_idx + 1;
            case (test_idx)
                1: $display("[Test 1] Popcount = %0d | Expected = 0  -> %s", o_popcount, (o_popcount === 6'd0)  ? "PASS" : "FAIL");
                2: $display("[Test 2] Popcount = %0d | Expected = 16 -> %s", o_popcount, (o_popcount === 6'd16) ? "PASS" : "FAIL");
                3: $display("[Test 3] Popcount = %0d | Expected = 32 -> %s", o_popcount, (o_popcount === 6'd32) ? "PASS" : "FAIL");
                4: $display("[Test 4] Popcount = %0d | Expected = 10 -> %s", o_popcount, (o_popcount === 6'd10) ? "PASS" : "FAIL");
            endcase
        end
    end

endmodule