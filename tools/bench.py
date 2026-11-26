#!/usr/bin/env python3
"""Matrix-multiply benchmark: plain core vs. systolic-array accelerator.

For each matrix size N and each kernel it
  1. builds  sw/bench/head.S + sw/bench/<kernel>.S + sw/bench/tail.S,
     replacing every $(expr) outside comments with its value for this N,
  2. computes the expected checksum of C from a Python model
     (same xorshift32 data, same matmul, same checksum),
  3. assembles, runs the Icarus simulation, and reads back the KERNEL cycle
     count (between the two mailbox stores) and PASS/FAIL.

Usage: tools/bench.py [-n 4 8 16] [-k mm_soft mm_mul mm_sa_naive mm_sa]
Run from the repo root after `make build/sim.vvp`.
"""
import argparse
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(__file__))
import asm  # noqa: E402

KERNELS = {
    "mm_soft":     "RV32I, software multiply",
    "mm_mul":      "RV32I + MUL",
    "mm_sa_naive": "Systolic array (naive order)",
    "mm_sa":       "Systolic array (overlapped)",
}
M32 = 0xFFFFFFFF


# ------------------------------------------------------------ golden model
def xorshift_bytes(state, count):
    out = []
    for _ in range(count):
        state ^= (state << 13) & M32
        state ^= state >> 17
        state ^= (state << 5) & M32
        b = state & 0xFF
        out.append(b - 256 if b & 0x80 else b)       # as int8
    return state, out


def golden_checksum(n):
    state, a = xorshift_bytes(0x12345678, n * n)
    state, bt = xorshift_bytes(state, n * n)
    h = 0
    for i in range(n):
        for j in range(n):
            c = sum(a[i * n + k] * bt[j * n + k] for k in range(n)) & M32
            h = (((h << 5) | (h >> 27)) & M32) ^ c
    return h


# ------------------------------------------------------------- build + run
def substitute(text, env):
    """Evaluate $(expr) in the code part of each line (not in comments)."""
    out = []
    for line in text.splitlines():
        code, hash_, comment = line.partition("#")
        code = re.sub(r"\$\(([^()]*)\)", lambda m: str(eval(m.group(1), {}, env)), code)
        out.append(code + hash_ + comment)
    return "\n".join(out) + "\n"


def run(kernel, n, sim="build/sim.vvp"):
    env = {"N": n, "EXPECT": golden_checksum(n)}
    parts = [open(f"sw/bench/{p}.S").read() for p in ("head", kernel, "tail")]
    src = substitute("\n".join(parts), env)
    stem = f"build/{kernel}_n{n}"
    with open(stem + ".S", "w") as f:
        f.write(src)
    words = asm.assemble(src)
    with open(stem + ".hex", "w") as f:
        for _, w, _ in words:
            f.write(f"{w:08x}\n")
    res = subprocess.run(["vvp", "-n", sim, f"+prog={stem}.hex", "+max_cycles=5000000"],
                         capture_output=True, text=True).stdout
    m = re.search(r"KERNEL (\d+) cycles\s+\(sa stalls (\d+)\)", res)
    ok = "PASS" in res
    return (int(m.group(1)) if m else None), (int(m.group(2)) if m else None), ok, len(words)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("-n", type=int, nargs="+", default=[4, 8, 16])
    ap.add_argument("-k", nargs="+", default=list(KERNELS))
    args = ap.parse_args()

    rows = []
    for n in args.n:
        if n % 4 or n * n > 256:
            sys.exit("N must be a multiple of 4 and at most 16 (memory layout)")
        base = {}
        for k in args.k:
            cyc, stalls, ok, size = run(k, n)
            base[k] = cyc
            rows.append((n, k, cyc, stalls, ok, size))

    print(f"{'N':>3}  {'kernel':<30} {'cycles':>9} {'cyc/MAC':>8} "
          f"{'vs soft':>8} {'vs MUL':>7} {'stalls':>7}  result")
    for n, k, cyc, stalls, ok, _ in rows:
        macs = n ** 3
        soft = next((r[2] for r in rows if r[0] == n and r[1] == "mm_soft"), None)
        mul = next((r[2] for r in rows if r[0] == n and r[1] == "mm_mul"), None)
        vs_soft = f"{soft / cyc:7.1f}x" if soft and cyc else "-"
        vs_mul = f"{mul / cyc:6.1f}x" if mul and cyc else "-"
        print(f"{n:>3}  {KERNELS.get(k, k):<30} {cyc:>9} {cyc / macs:>8.2f} "
              f"{vs_soft:>8} {vs_mul:>7} {stalls:>7}  {'PASS' if ok else 'FAIL'}")
    if not all(r[4] for r in rows):
        sys.exit(1)


if __name__ == "__main__":
    main()
