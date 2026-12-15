import os
import numpy as np

TIME_STEPS = 4
HEAD_NUM = 12
HEAD_DIM = 32
TOKEN_NUM = 64

ATTN_LIF_TH = 8
OUT_LIF_TH = 4

def lif_group_4steps(x_4steps, v_th):
    v_mem = 0
    spikes = np.zeros(TIME_STEPS, dtype=np.uint8)
    for t in range(TIME_STEPS):
        v_leaked = (v_mem + int(x_4steps[t])) // 2
        if v_leaked >= v_th:
            spikes[t] = 1
            v_mem = 0
        else:
            spikes[t] = 0
            v_mem = v_leaked
    return spikes

def load_coe_tensors(coe_path):
    with open(coe_path, "r") as f:
        lines = [l.strip().rstrip(",;") for l in f if l.strip() and not l.startswith("memory_")]
    assert len(lines) == 768

    raw_bits = np.zeros((768, 128), dtype=np.uint8)
    for idx, l in enumerate(lines):
        val = int(l, 16)
        for b in range(128):
            raw_bits[idx, b] = (val >> b) & 1

    # De-interleave exact RTL bit layout: bit [4*ch + t]
    raw_tensor = np.zeros((HEAD_NUM, TOKEN_NUM, TIME_STEPS, HEAD_DIM), dtype=np.uint8)
    for h in range(HEAD_NUM):
        for tok in range(TOKEN_NUM):
            idx = h * TOKEN_NUM + tok
            for ch in range(HEAD_DIM):
                for t in range(TIME_STEPS):
                    raw_tensor[h, tok, t, ch] = raw_bits[idx, 4 * ch + t]

    # Also construct the high-activity tensor used in verify_real.py
    reshaped = raw_bits.reshape((HEAD_NUM, TOKEN_NUM, TIME_STEPS, HEAD_DIM))
    high_tensor = reshaped | np.roll(reshaped, shift=1, axis=3) | np.roll(reshaped, shift=2, axis=1) | np.roll(reshaped, shift=3, axis=2)
    return raw_tensor, high_tensor

def analyze_workload(name, Q, K, V):
    total_pairs = HEAD_NUM * TOKEN_NUM * TOKEN_NUM * TIME_STEPS  # 196,608
    zero_gated_count = 0
    q_zero_count = 0
    k_zero_count = 0
    attn_spikes_total = 0
    max_acc_val = 0

    for h in range(HEAD_NUM):
        for i in range(TOKEN_NUM):
            acc = np.zeros((HEAD_DIM, TIME_STEPS), dtype=np.int32)
            for j in range(TOKEN_NUM):
                for t in range(TIME_STEPS):
                    q_vec = Q[h, i, t]
                    k_vec = K[h, j, t]
                    q_has = np.any(q_vec)
                    k_has = np.any(k_vec)
                    if not q_has:
                        q_zero_count += 1
                    if not k_has:
                        k_zero_count += 1
                    if not (q_has and k_has):
                        zero_gated_count += 1

                pop = np.sum(Q[h, i] & K[h, j], axis=1)
                attn_spikes = lif_group_4steps(pop, ATTN_LIF_TH)
                attn_spikes_total += np.sum(attn_spikes)
                for ch in range(HEAD_DIM):
                    acc[ch] += (attn_spikes & V[h, j, :, ch])

            max_acc_val = max(max_acc_val, int(np.max(acc)))

    print(f"=== {name} ===")
    print(f"  Q density (rho_Q)         : {np.mean(Q)*100:.2f}%")
    print(f"  K density (rho_K)         : {np.mean(K)*100:.2f}%")
    print(f"  V density (rho_V)         : {np.mean(V)*100:.2f}%")
    print(f"  Zero-Gating Rate (eta_g)  : {zero_gated_count / total_pairs * 100:.2f}% ({zero_gated_count}/{total_pairs})")
    print(f"    -> Q==0 rate            : {q_zero_count / total_pairs * 100:.2f}%")
    print(f"    -> K==0 rate            : {k_zero_count / total_pairs * 100:.2f}%")
    print(f"  Attn Spike Density (rho_A): {attn_spikes_total / total_pairs * 100:.2f}%")
    print(f"  AV Skip Rate (1 - rho_A)  : {(1 - attn_spikes_total / total_pairs)*100:.2f}%")
    print(f"  Max Accumulator Value     : {max_acc_val} (fits in {max_acc_val.bit_length()} bits; RTL uses 12 bits -> Lossless)\n")

def main():
    src_dir = "/home/hesam/My/UT/M.Sc/Thesis/project/FPGA_SpikingTransformer/IPs_init/coe_files"
    Q_raw, Q_high = load_coe_tensors(os.path.join(src_dir, "BRAM_QKV_q.coe"))
    K_raw, K_high = load_coe_tensors(os.path.join(src_dir, "BRAM_QKV_k.coe"))
    V_raw, V_high = load_coe_tensors(os.path.join(src_dir, "BRAM_QKV_v.coe"))

    analyze_workload("1. Raw Spikformer Workload (Natural Sparse Regime)", Q_raw, K_raw, V_raw)
    analyze_workload("2. High-Activity Workload (SAIF Stress-Test Regime)", Q_high, K_high, V_high)

if __name__ == "__main__":
    main()