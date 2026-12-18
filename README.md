# FUSE-SSA: A Fused Zero-Stall Spiking Self-Attention Accelerator Eliminating Intermediate Attention Buffers on FPGA

[![HDL](https://img.shields.io/badge/HDL-Verilog--2001-blue.svg)]()
[![Target](https://img.shields.io/badge/FPGA-Xilinx%20Zynq%20UltraScale%2B%20XCZU7EV-green.svg)]()
[![EDA](https://img.shields.io/badge/Tools-Vivado%202023.2%20%7C%20QuestaSim-orange.svg)]()
[![DSP Usage](https://img.shields.io/badge/DSP48E2-0%20(Multiplier--Free)-brightgreen.svg)]()

Official RTL hardware implementation, cycle-accurate Python golden model, and verification testbenches for **FUSE-SSA**, a fused, zero-stall, bufferless hardware accelerator for multi-head **Spiking Self-Attention (SSA)** in Spiking Vision Transformers.

---

## Key Architectural Highlights

Conventional FPGA accelerators for Spiking Self-Attention decouple the $Q \cdot K^T$ dot-product stage from the $A \cdot V$ accumulation stage, requiring quadratic $\mathcal{O}(T \cdot N^2)$ on-chip Block RAM (BRAM) to buffer intermediate attention maps and deep per-channel FIFOs that serialize neuronal integration. **FUSE-SSA** resolves these bottlenecks through four microarchitectural techniques:

1. **Fused Single-Pass SSA Dataflow:** Merges the $Q \cdot K^T$ binary inner-product engine, temporal attention LIF neurons ($U[t] = \lfloor(U[t-1] + S[t])/2\rfloor$ with hard reset), and $A \cdot V$ accumulation into a continuous single-cycle-initiation pipeline, avoiding **intermediate attention score BRAMs** (saving 5 BRAM36 blocks + 32 FIFOs at $N=64$).
2. **Cycle-Aligned 7-Stage Address Delay Line:** The fused attention datapath requires 8 clock cycles from BRAM address assertion ($C_0$) to valid attention spike emission ($C_8$: 1-cycle BRAM read + 2-cycle Popcount + 5-cycle cascaded temporal LIF chain). Value ($V$) retrieval is synchronized by delaying compact $\lceil \log_2(HN) \rceil$-bit read addresses through a 7-stage shift register instead of wide 128-bit data words (reducing alignment registers by 92.2%).
3. **Low-Overhead Clock-Enable Operand Isolation:** Uses true clock-enable (CE) gating on both pipeline stages of the 32-to-6 Popcount registers whenever $Q_t = \mathbf{0}_{32}$ or $K_t = \mathbf{0}_{32}$ ($\text{act}_t = (\bigvee Q_t) \wedge (\bigvee K_t)$), preventing spurious transitions inside the adder tree while incurring only **+2.5% LUT overhead** and **+0.6% FF overhead**. Gates 35.85% of evaluations on natural Spikformer workloads.
4. **32-Channel Parallel Output LIF Array & Circular Accumulator:** Replaces serialized FIFO drainage with a 128-entry circular partial-sum register bank and 32 parallel temporal LIF units, sustaining a stall-free latency of $H \cdot N^2 + 15$ cycles (**49,167 cycles** for 12 heads at $N=64$).

---

## Repository Structure

```text
FUSE-SSA/
├── rtl/
│   ├── common/
│   │   ├── attn_hyper_para.v         # Scalable network & bit-width parameters (N, H, d, T)
│   │   ├── popcount_32_to_6.v        # 2-stage pipelined 32-to-6 Popcount with CE operand isolation
│   │   ├── proj_lif.v                # Hardware-friendly LIF neuron (1-bit shift leak, hard reset)
│   │   └── LIF_group.v               # 4-stage cascaded temporal LIF chain (t=0..3) with output alignment
│   └── attention/
│       ├── spiking_attn_top.v        # Top-level FUSE-SSA accelerator core
│       ├── attn_controller.v         # FSM, address generator, and 7-stage V-address delay line
│       ├── qkv_mem_bank.v            # Bit-interleaved 128-bit Q, K, V memory bank (1-cycle parallel write)
│       ├── fused_attn_pe.v           # CE-isolated 4-lane Q*K^T Popcount + Attention LIF unit
│       ├── circular_v_accumulator.v  # 128-entry circular A*V partial-sum accumulator
│       └── out_lif_layer.v           # 32-channel parallel output LIF array with bit re-interleaving
├── tb/
│   ├── golden_models/
│   │   ├── verify_real.py            # Cycle-accurate Python golden model & .hex vector generator
│   │   └── analyze_stats.py          # Sparsity, zero-gating rate, and accumulator bit-width analyzer
│   ├── unit_tb/
│   │   ├── popcount_32_to_6_tb.v     # Unit testbench for pipelined 32-to-6 Popcount
│   │   ├── LIF_group_tb.v            # Unit testbench for 4-timestep cascaded LIF chain
│   │   ├── fused_attn_pe_tb.v        # Unit testbench for operand isolation and attention spike generation
│   │   ├── circular_v_accumulator_tb.v # Unit testbench for stall-free circular accumulation
│   │   └── spiking_attn_top_tb.v     # Full 12-head bit-accurate top-level verification testbench
│   └── vectors/                      # Generated Q, K, V, and golden reference .hex files
└── synth/
    ├── constraints.xdc               # Timing constraints (200 MHz nominal / 277.8 MHz high-freq)
    └── reports/                      # Post-implementation Vivado utilization, timing, and SAIF power reports

```

---

## Post-Implementation Results (Xilinx XCZU7EV)

All results are obtained **post-place-and-route (Out-of-Context)** using Xilinx Vivado 2023.2 on the Zynq UltraScale+ **XCZU7EV-2FFVC1156** MPSoC (ZCU104 platform) for base Spikformer dimensions ($D=384, H=12, d=32, T=4$). Both **FUSE-SSA (200 MHz)** and the decoupled two-stage baseline ([`tooddler/FPGA_SpikingTransformer`](https://github.com/tooddler/FPGA_SpikingTransformer)) are evaluated under identical OOC, 200 MHz, and SAIF-annotated (*High* confidence) conditions.

| Metric | Decoupled 2-Stage Baseline | FUSE-SSA (w/o Zero-Gate) | **FUSE-SSA (200 MHz)** | **FUSE-SSA (277.8 MHz)** | **FUSE-SSA ($N=196$)** |
| --- | --- | --- | --- | --- | --- |
| **Pipeline Architecture** | 2-Stage + FIFOs | Fused (No Gate) | Fused Zero-Stall | Fused Zero-Stall | Fused Zero-Stall |
| **CLB LUTs** | 5,224 | 2,796 | **2,866 (-45.1%)** | 2,797 | 3,713 |
| **CLB Registers (FFs)** | 3,790 | 4,066 | **4,092 (+8.0%)** | 4,066 | 5,109 |
| **Intermediate Attn. Buffer** | 5 BRAM36 + 32 FIFOs | 0 | **0 (-100%)** | **0** | **0** |
| **Total On-Chip Memory** | 17 BRAM36 | 12 BRAM36 | **12 BRAM36** | 12 BRAM36 | 6 URAM288 (Input $QKV$) |
| **DSP48E2 Slices** | 0 | 0 | **0** | **0** | **0** |
| **WNS / $F_{\max}$** | +2.180 ns / 354.6 MHz (OOC) | 289.3 MHz | **+0.764 ns / 347.8 MHz** | +0.725 ns / **347.8 MHz** | +1.895 ns / **322.1 MHz** |
| **12-Head Latency (Cycles)** | 73,728 | 49,167 | **49,167 (-33.3%)** | **49,167** | 461,007 |
| **Execution Time** | 368.64 µs | 245.84 µs | **245.84 µs (1.50×)** | **177.00 µs (2.08×)** | 2,305.0 µs |
| **Net Core Dynamic Power (OOC)** | 128 mW | 76 mW | **77 mW (-39.8%)** | 76 mW | — |
| **Total On-Chip Power (OOC)** | 0.720 W | 0.669 W | **0.669 W (-7.1%)** | 0.669 W | 0.720 W |
| **Layer Dynamic Energy ($E_{\text{layer}}$)** | 47.19 µJ | 18.68 µJ | **18.93 µJ (-59.9%)** | **13.45 µJ** | — |
| **Token Energy ($E_{\text{token}}$)** | 737.3 nJ | 291.9 nJ | **295.8 nJ (2.49×)** | **210.2 nJ** | — |

---

## Getting Started

### 1. Prerequisites

* **Simulation:** QuestaSim / ModelSim or Xilinx Vivado XSim
* **Synthesis & Implementation:** Xilinx Vivado 2023.2 (or newer)
* **Python Golden Model:** Python 3.8+ with `numpy`

### 2. Generate Golden Vectors & Sparsity Statistics

Run the Python golden model to generate the bit-interleaved input tensors (`real_q.hex`, `real_k.hex`, `real_v.hex`) and expected output reference (`golden_out.hex`):

```bash
cd tb/golden_models
python3 verify_real.py
python3 analyze_stats.py

```

### 3. Run RTL Simulation (Bit-Accurate Verification)

Compile all RTL sources in `rtl/common/` and `rtl/attention/` along with `tb/unit_tb/spiking_attn_top_tb.v`. Running `tb_spiking_attn_top` verifies all **768 output tokens** ($12 \text{ heads} \times 64 \text{ tokens} \times 128 \text{ bits}$) against `golden_out.hex` over exactly `49,167` active cycles:

```tcl
vlog +incdir+rtl/common rtl/common/*.v rtl/attention/*.v tb/unit_tb/spiking_attn_top_tb.v
vsim -c work.tb_spiking_attn_top -do "run -all; quit"

```

### 4. Scaling Network Dimensions

To configure FUSE-SSA for different sequence lengths (e.g., $N=196$ for $224 \times 224$ ImageNet patches) or head counts, update the macros in `rtl/common/attn_hyper_para.v`:

```verilog
`define TOKEN_NUM           196     // Sequence length N
`define MULTI_HEAD_NUMS     12      // Number of heads H (D = 384)
`define TOK_ADDR_W          8       // ceil(log2(N))
`define TOT_WORD_W          12      // ceil(log2(H * N))

```

```

```
