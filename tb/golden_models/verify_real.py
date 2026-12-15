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

def pack_128bit(spikes_t_ch):
    word = 0
    for ch in range(HEAD_DIM):
        for t in range(TIME_STEPS):
            if spikes_t_ch[t, ch]:
                word |= (1 << (4 * ch + t))
    return word

def load_coe_combined_timesteps(coe_path):
    with open(coe_path, "r") as f:
        lines = [l.strip().rstrip(",;") for l in f if l.strip() and not l.startswith("memory_")]
    assert len(lines) == 768

    raw_bits = np.zeros((768, 128), dtype=np.uint8)
    for idx, l in enumerate(lines):
        val = int(l, 16)
        for b in range(128):
            raw_bits[idx, b] = (val >> b) & 1

    reshaped = raw_bits.reshape((HEAD_NUM, TOKEN_NUM, TIME_STEPS, HEAD_DIM))
    tensor = reshaped | np.roll(reshaped, shift=1, axis=3) | np.roll(reshaped, shift=2, axis=1) | np.roll(reshaped, shift=3, axis=2)
    return tensor

def main():
    src_dir = "/home/hesam/My/UT/M.Sc/Thesis/project/FPGA_SpikingTransformer/IPs_init/coe_files"
    out_dir = "/home/hesam/My/UT/M.Sc/Thesis/project/FUSE-SSA/tb/vectors"
    os.makedirs(out_dir, exist_ok=True)

    Q = load_coe_combined_timesteps(os.path.join(src_dir, "BRAM_QKV_q.coe"))
    K = load_coe_combined_timesteps(os.path.join(src_dir, "BRAM_QKV_k.coe"))
    V = load_coe_combined_timesteps(os.path.join(src_dir, "BRAM_QKV_v.coe"))

    print(f"Prepared Spiking Workload -> Q density: {np.mean(Q)*100:.2f}%, K density: {np.mean(K)*100:.2f}%, V density: {np.mean(V)*100:.2f}%")

    OUT = np.zeros((HEAD_NUM, TOKEN_NUM, TIME_STEPS, HEAD_DIM), dtype=np.uint8)

    for h in range(HEAD_NUM):
        for i in range(TOKEN_NUM):
            acc = np.zeros((HEAD_DIM, TIME_STEPS), dtype=np.int32)
            for j in range(TOKEN_NUM):
                pop = np.sum(Q[h, i] & K[h, j], axis=1)
                attn_spikes = lif_group_4steps(pop, ATTN_LIF_TH)
                for ch in range(HEAD_DIM):
                    acc[ch] += (attn_spikes & V[h, j, :, ch])

            for ch in range(HEAD_DIM):
                OUT[h, i, :, ch] = lif_group_4steps(acc[ch], OUT_LIF_TH)

    with open(os.path.join(out_dir, "real_q.hex"), "w") as fq, \
         open(os.path.join(out_dir, "real_k.hex"), "w") as fk, \
         open(os.path.join(out_dir, "real_v.hex"), "w") as fv, \
         open(os.path.join(out_dir, "golden_out.hex"), "w") as fo:
        for h in range(HEAD_NUM):
            for tok in range(TOKEN_NUM):
                fq.write(f"{pack_128bit(Q[h, tok]):032x}\n")
                fk.write(f"{pack_128bit(K[h, tok]):032x}\n")
                fv.write(f"{pack_128bit(V[h, tok]):032x}\n")
                fo.write(f"{pack_128bit(OUT[h, tok]):032x}\n")

    print(f"Saved .hex vectors to: {out_dir}")
    print(f"Output spike density: {np.mean(OUT)*100:.2f}%")
    print(f"Sample Head 0, Token 0 Golden Output: {pack_128bit(OUT[0, 0]):032x}")

if __name__ == "__main__":
    main()
