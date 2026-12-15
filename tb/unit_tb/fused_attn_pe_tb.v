`timescale 1ns / 1ps
`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module tb_fused_attn_pe;

    reg                         s_clk;
    reg                         s_rst;
    reg  [`POPCOUNT_WIDTH-1:0]  i_v_th;
    reg                         i_valid;
    reg  [`WORD_WIDTH-1:0]      i_q_word;
    reg  [`WORD_WIDTH-1:0]      i_k_word;

    wire [`TIME_STEPS-1:0]      o_attn_spikes;
    wire                        o_attn_valid;

    fused_attn_pe u_dut (
        .s_clk         ( s_clk         ),
        .s_rst         ( s_rst         ),
        .i_v_th        ( i_v_th        ),
        .i_valid       ( i_valid       ),
        .i_q_word      ( i_q_word      ),
        .i_k_word      ( i_k_word      ),
        .o_attn_spikes ( o_attn_spikes ),
        .o_attn_valid  ( o_attn_valid  )
    );

    initial s_clk = 1'b0;
    always #(`CLK_PERIOD / 2) s_clk = ~s_clk;

    function [`WORD_WIDTH-1:0] pack_interleaved;
        input [31:0] v_t0, v_t1, v_t2, v_t3;
        integer c;
        begin
            for (c = 0; c < 32; c = c + 1) begin
                pack_interleaved[4*c + 0] = v_t0[c];
                pack_interleaved[4*c + 1] = v_t1[c];
                pack_interleaved[4*c + 2] = v_t2[c];
                pack_interleaved[4*c + 3] = v_t3[c];
            end
        end
    endfunction

    initial begin
        s_rst    = 1'b1;
        i_v_th   = 6'd8;
        i_valid  = 1'b0;
        i_q_word = 128'd0;
        i_k_word = 128'd0;

        #50;
        s_rst = 1'b0;
        #20;

        // Test 1: Full Match -> Expected: 4'b1111
        @(posedge s_clk);
        i_valid  <= 1'b1;
        i_q_word <= pack_interleaved(32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
        i_k_word <= pack_interleaved(32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF);

        // Test 2: Zero Gating -> Expected: 4'b0000
        @(posedge s_clk);
        i_valid  <= 1'b1;
        i_q_word <= pack_interleaved(32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
        i_k_word <= 128'd0;

        // Test 3: Temporal Accumulation -> Expected: 4'b0100
        @(posedge s_clk);
        i_valid  <= 1'b1;
        i_q_word <= pack_interleaved(32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
        i_k_word <= pack_interleaved(32'h0000_03FF, 32'h0000_03FF, 32'h0000_0FFF, 32'h0000_03FF);

        @(posedge s_clk);
        i_valid  <= 1'b0;
        i_q_word <= 128'd0;
        i_k_word <= 128'd0;

        #120;
        $finish;
    end

    integer res_cnt = 0;
    always @(posedge s_clk) begin
        if (o_attn_valid) begin
            res_cnt = res_cnt + 1;
            case (res_cnt)
                1: $display("[Test 1 - Full Match ] Spikes = %b | Expected = 1111 -> %s", o_attn_spikes, (o_attn_spikes === 4'b1111) ? "PASS" : "FAIL");
                2: $display("[Test 2 - Zero Gated ] Spikes = %b | Expected = 0000 -> %s", o_attn_spikes, (o_attn_spikes === 4'b0000) ? "PASS" : "FAIL");
                3: $display("[Test 3 - Temporal   ] Spikes = %b | Expected = 0100 -> %s", o_attn_spikes, (o_attn_spikes === 4'b0100) ? "PASS" : "FAIL");
            endcase
        end
    end

endmodule
