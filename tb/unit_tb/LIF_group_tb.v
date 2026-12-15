`timescale 1ns / 1ps
`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module tb_lif_group;

  localparam PACKED_W = `ATTN_PACKED_WIDTH; // 24 bits

  reg                       s_clk;
  reg                       s_rst;
  reg  [PACKED_W/4 - 1 : 0] i_v_th;
  reg                       i_valid;
  reg  [PACKED_W - 1 : 0]   i_packed_in;

  wire [`TIME_STEPS-1:0]    o_spikes_out;
  wire                      o_spikes_valid;

  LIF_group #(
              .PACKED_WIDTH ( PACKED_W )
            ) u_dut (
              .s_clk          ( s_clk          ),
              .s_rst          ( s_rst          ),
              .i_v_th         ( i_v_th         ),
              .i_valid        ( i_valid        ),
              .i_packed_in    ( i_packed_in    ),
              .o_spikes_out   ( o_spikes_out   ),
              .o_spikes_valid ( o_spikes_valid )
            );

  initial
    s_clk = 1'b0;
  always #(`CLK_PERIOD / 2) s_clk = ~s_clk;

  initial
  begin
    s_rst       = 1'b1;
    i_v_th      = 6'd8;
    i_valid     = 1'b0;
    i_packed_in = 24'd0;

    #50;
    s_rst = 1'b0;
    #20;

    @(posedge s_clk);
    i_valid     <= 1'b1;
    i_packed_in <= {6'd10, 6'd12, 6'd10, 6'd10};

    @(posedge s_clk);
    i_valid     <= 1'b1;
    i_packed_in <= {6'd20, 6'd20, 6'd20, 6'd20};

    @(posedge s_clk);
    i_valid     <= 1'b1;
    i_packed_in <= {6'd4, 6'd4, 6'd4, 6'd4};

    @(posedge s_clk);
    i_valid     <= 1'b0;
    i_packed_in <= 24'd0;

    #100;
    $finish;
  end

  integer out_cnt = 0;
  always @(posedge s_clk)
  begin
    if (o_spikes_valid)
    begin
      out_cnt = out_cnt + 1;
      case (out_cnt)
        1:
          $display("[Test 1] Output = %b | Expected = 0100 -> %s",
                   o_spikes_out, (o_spikes_out === 4'b0100) ? "PASS" : "FAIL");
        2:
          $display("[Test 2] Output = %b | Expected = 1111 -> %s",
                   o_spikes_out, (o_spikes_out === 4'b1111) ? "PASS" : "FAIL");
        3:
          $display("[Test 3] Output = %b | Expected = 0000 -> %s",
                   o_spikes_out, (o_spikes_out === 4'b0000) ? "PASS" : "FAIL");
      endcase
    end
  end

endmodule
