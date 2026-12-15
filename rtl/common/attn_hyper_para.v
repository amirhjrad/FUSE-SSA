`ifndef ATTN_HYPER_PARA_V
`define ATTN_HYPER_PARA_V

`define CLK_PERIOD          10      // 100 MHz
`define TIME_STEPS          4       // T = 4
`define HEAD_DIM            32      // d_h = 32 (Fixed hardware tile width)
`define WORD_WIDTH          128     // 32 channels * 4 timesteps = 128 bits

// =========================================================================
// Scalable Network Configuration Macros (Change here for DSE / Scaling)
// Examples:
//   Tiny  (D=192): MULTI_HEAD_NUMS=6,  TOT_WORD_W=9,  ATTN_WT_W=11, MLP_WT_W=13
//   Base  (D=384): MULTI_HEAD_NUMS=12, TOT_WORD_W=10, ATTN_WT_W=13, MLP_WT_W=15
//   Large (D=768): MULTI_HEAD_NUMS=24, TOT_WORD_W=11, ATTN_WT_W=15, MLP_WT_W=17
// =========================================================================
`define TOKEN_NUM           64      // N = 64
`define MULTI_HEAD_NUMS     12      // H = 12 (Number of 32-ch groups per token)
`define MLP_RATIO           4       // MLP expansion ratio (4x)

// Derived Network Dimensions
`define EMBED_DIM           (`MULTI_HEAD_NUMS * `HEAD_DIM)       // D = 384
`define MLP_HIDDEN_DIM      (`EMBED_DIM * `MLP_RATIO)           // 1536
`define GROUPS_PER_TOK      (`EMBED_DIM / `HEAD_DIM)            // 12 (= MULTI_HEAD_NUMS)
`define MLP_HIDDEN_GROUPS   (`MLP_HIDDEN_DIM / `HEAD_DIM)       // 48
`define TOTAL_WORDS         (`TOKEN_NUM * `MULTI_HEAD_NUMS)     // 768

// Derived Address Bit-Widths (Verilog-2001 Safe)
`define TOK_ADDR_W          6       // clog2(TOKEN_NUM) = 6 for N=64
`define HEAD_ADDR_W         4       // clog2(MULTI_HEAD_NUMS) = 4 for H=12
`define GRP_ADDR_W          6       // Max group index width (covers up to 64 groups / D=2048)
`define TOT_WORD_W          10      // clog2(TOTAL_WORDS) = 10 for 768 words
`define ATTN_WT_ADDR_W      13      // clog2(GROUPS_PER_TOK * EMBED_DIM) = 13 for 4,608
`define MLP_WT_ADDR_W       15      // clog2(MLP_HIDDEN_GROUPS * EMBED_DIM) = 15 for 18,432

// Pop-count & LIF Widths
`define POPCOUNT_WIDTH      6       
`define ATTN_PACKED_WIDTH   24      // 4 timesteps * 6 bits (0..32)
`define OUT_PACKED_WIDTH    48      // 4 timesteps * 12 bits (0..64)

// Firing Thresholds
`define ATTN_LIF_THRESHOLD  6'd8   
`define OUT_LIF_THRESHOLD   12'd4

`endif