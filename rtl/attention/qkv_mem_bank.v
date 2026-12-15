`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"

module qkv_mem_bank #(
    parameter MEM_DEPTH  = `TOTAL_WORDS,
    parameter TOT_WORD_W = `TOT_WORD_W
)(
    input  wire                     s_clk,

    // Parallel Write Interface (1-cycle simultaneous Q, K, V writes)
    input  wire                     i_q_we,
    input  wire                     i_k_we,
    input  wire                     i_v_we,
    input  wire [TOT_WORD_W-1:0]    i_wr_addr,
    input  wire [`WORD_WIDTH-1:0]   i_q_wr_data,
    input  wire [`WORD_WIDTH-1:0]   i_k_wr_data,
    input  wire [`WORD_WIDTH-1:0]   i_v_wr_data,

    // Synchronous Read Interface
    input  wire [TOT_WORD_W-1:0]    i_q_rd_addr,
    input  wire [TOT_WORD_W-1:0]    i_k_rd_addr,
    input  wire [TOT_WORD_W-1:0]    i_v_rd_addr,
    output reg  [`WORD_WIDTH-1:0]   o_q_word,
    output reg  [`WORD_WIDTH-1:0]   o_k_word,
    output reg  [`WORD_WIDTH-1:0]   o_v_word
);

    reg [`WORD_WIDTH-1:0] q_mem [0:MEM_DEPTH-1];
    reg [`WORD_WIDTH-1:0] k_mem [0:MEM_DEPTH-1];
    reg [`WORD_WIDTH-1:0] v_mem [0:MEM_DEPTH-1];

    always @(posedge s_clk) begin
        // Parallel Write Port
        if (i_q_we) q_mem[i_wr_addr] <= i_q_wr_data;
        if (i_k_we) k_mem[i_wr_addr] <= i_k_wr_data;
        if (i_v_we) v_mem[i_wr_addr] <= i_v_wr_data;

        // Synchronous 1-Cycle Read Port
        o_q_word <= q_mem[i_q_rd_addr];
        o_k_word <= k_mem[i_k_rd_addr];
        o_v_word <= v_mem[i_v_rd_addr];
    end

endmodule