`include "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/rtl/common/attn_hyper_para.v"
(* use_dsp = "no" *)
module attn_controller #(
    parameter HEAD_NUM    = `MULTI_HEAD_NUMS,
    parameter TOKEN_NUM   = `TOKEN_NUM,
    parameter HEAD_ADDR_W = `HEAD_ADDR_W,
    parameter TOK_ADDR_W  = `TOK_ADDR_W,
    parameter TOT_WORD_W  = `TOT_WORD_W,
    parameter PE_LATENCY  = 7                 // 2 cycles (popcount) + 5 cycles (LIF_group)
)(
    input  wire                     s_clk,
    input  wire                     s_rst,

    // External Control Signals
    input  wire                     i_start,
    output reg                      o_busy,
    output reg                      o_done,

    // Memory Read Addresses & Pipeline Control
    output wire [TOT_WORD_W-1:0]    o_q_addr,
    output wire [TOT_WORD_W-1:0]    o_k_addr,
    output wire [TOT_WORD_W-1:0]    o_v_addr,
    output reg                      o_pe_valid,

    // Output Layer Handshake & Coordinate Tracking
    input  wire                     i_out_lif_valid,
    output reg                      o_out_valid,
    output reg  [HEAD_ADDR_W-1:0]   o_out_head,
    output reg  [TOK_ADDR_W-1:0]    o_out_token
);

    // Explicit FSM States
    localparam [1:0] S_IDLE  = 2'd0,
                     S_RUN   = 2'd1,
                     S_FLUSH = 2'd2;

    reg [1:0] r_state;

    // Input Address Counters (Head -> Query Row -> Key Token)
    reg [HEAD_ADDR_W-1:0] r_head_cnt;
    reg [TOK_ADDR_W-1:0]  r_q_cnt;
    reg [TOK_ADDR_W-1:0]  r_k_cnt;

    // Arithmetic address calculation (works for any TOKEN_NUM, including non-power-of-2 like 196)
    assign o_q_addr = (r_head_cnt * TOKEN_NUM[TOT_WORD_W-1:0]) + r_q_cnt;
    assign o_k_addr = (r_head_cnt * TOKEN_NUM[TOT_WORD_W-1:0]) + r_k_cnt;

    // 7-Stage Delay Line to align V-memory read with fused_attn_pe latency
    reg [TOT_WORD_W-1:0] r_v_addr_pipe [0:PE_LATENCY-1];
    assign o_v_addr = r_v_addr_pipe[PE_LATENCY-1];

    // Output Coordinate Counters
    reg [HEAD_ADDR_W-1:0] r_out_head_cnt;
    reg [TOK_ADDR_W-1:0]  r_out_tok_cnt;

    wire w_last_k    = (r_k_cnt == (TOKEN_NUM - 1));
    wire w_last_q    = (r_q_cnt == (TOKEN_NUM - 1));
    wire w_last_head = (r_head_cnt == (HEAD_NUM - 1));

    integer p;
    always @(posedge s_clk) begin
        if (s_rst) begin
            r_state        <= S_IDLE;
            o_busy         <= 1'b0;
            o_done         <= 1'b0;
            o_pe_valid     <= 1'b0;
            r_head_cnt     <= {HEAD_ADDR_W{1'b0}};
            r_q_cnt        <= {TOK_ADDR_W{1'b0}};
            r_k_cnt        <= {TOK_ADDR_W{1'b0}};
            r_out_head_cnt <= {HEAD_ADDR_W{1'b0}};
            r_out_tok_cnt  <= {TOK_ADDR_W{1'b0}};
            o_out_valid    <= 1'b0;
            o_out_head     <= {HEAD_ADDR_W{1'b0}};
            o_out_token    <= {TOK_ADDR_W{1'b0}};
            for (p = 0; p < PE_LATENCY; p = p + 1)
                r_v_addr_pipe[p] <= {TOT_WORD_W{1'b0}};
        end else begin
            o_done <= 1'b0;

            // 1. Main Control FSM
            case (r_state)
                S_IDLE: begin
                    o_busy <= 1'b0;
                    if (i_start) begin
                        r_state    <= S_RUN;
                        o_busy     <= 1'b1;
                        r_head_cnt <= {HEAD_ADDR_W{1'b0}};
                        r_q_cnt    <= {TOK_ADDR_W{1'b0}};
                        r_k_cnt    <= {TOK_ADDR_W{1'b0}};
                    end
                end

                S_RUN: begin
                    o_busy <= 1'b1;
                    if (w_last_k) begin
                        r_k_cnt <= {TOK_ADDR_W{1'b0}};
                        if (w_last_q) begin
                            r_q_cnt <= {TOK_ADDR_W{1'b0}};
                            if (w_last_head) begin
                                r_head_cnt <= {HEAD_ADDR_W{1'b0}};
                                r_state    <= S_FLUSH;
                            end else begin
                                r_head_cnt <= r_head_cnt + 1'b1;
                            end
                        end else begin
                            r_q_cnt <= r_q_cnt + 1'b1;
                        end
                    end else begin
                        r_k_cnt <= r_k_cnt + 1'b1;
                    end
                end

                S_FLUSH: begin
                    o_busy <= 1'b1;
                    if (o_done) begin
                        r_state <= S_IDLE;
                        o_busy  <= 1'b0;
                    end
                end

                default: r_state <= S_IDLE;
            endcase

            // 2. Align PE valid signal & V-address delay line
            o_pe_valid       <= (r_state == S_RUN);
            r_v_addr_pipe[0] <= o_k_addr;
            for (p = 1; p < PE_LATENCY; p = p + 1)
                r_v_addr_pipe[p] <= r_v_addr_pipe[p-1];

            // 3. Track Output Coordinates when valid rows exit the pipeline
            o_out_valid <= i_out_lif_valid;
            if (i_out_lif_valid) begin
                o_out_head  <= r_out_head_cnt;
                o_out_token <= r_out_tok_cnt;

                if (r_out_tok_cnt == (TOKEN_NUM - 1)) begin
                    r_out_tok_cnt <= {TOK_ADDR_W{1'b0}};
                    if (r_out_head_cnt == (HEAD_NUM - 1)) begin
                        r_out_head_cnt <= {HEAD_ADDR_W{1'b0}};
                        o_done         <= 1'b1;
                    end else begin
                        r_out_head_cnt <= r_out_head_cnt + 1'b1;
                    end
                end else begin
                    r_out_tok_cnt <= r_out_tok_cnt + 1'b1;
                end
            end
        end
    end

endmodule