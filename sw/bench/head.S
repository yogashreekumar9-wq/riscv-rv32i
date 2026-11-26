# ---------------------------------------------------------------- head.S
# Shared setup for every matmul benchmark. tools/bench.py glues
#   head.S + <kernel>.S + tail.S
# together and replaces each $(expr) with its value for the chosen N.
#
# Memory layout (byte addresses in data memory):
#   0x000  A   N x N int8, row-major:   A[i][k]  at 0x000 + i*N + k
#   0x100  BT  N x N int8, B transposed: BT[j][k] = B[k][j] at 0x100 + j*N + k
#   0x200  C   N x N int32, row-major:  C[i][j]  at 0x200 + 4*(i*N + j)
#   0xFFC  mailbox: store 1 = start timer, 2 = stop timer
#
# B is stored transposed so that the K values needed for one output element
# are consecutive in memory for BOTH operands (a common layout for weights).
# All three kernels use exactly this layout, so the comparison is fair.
#
# Registers the kernels may rely on: s0 = A, s1 = N, s2 = BT, s3 = C,
# s11 = mailbox. Everything else is free.

    li   s0, 0x000
    li   s1, $(N)
    li   s2, 0x100
    li   s3, 0x200
    li   s11, 0xFFC

    # Fill A and BT with pseudo-random bytes from xorshift32
    # (x ^= x << 13; x ^= x >> 17; x ^= x << 5). Each byte is an int8.
    li   t0, 0x12345678         # generator state (seed)
    li   t1, $(N*N)             # bytes per matrix

    mv   t3, s0
    add  t4, s0, t1
fill_a:
    slli t5, t0, 13
    xor  t0, t0, t5
    srli t5, t0, 17
    xor  t0, t0, t5
    slli t5, t0, 5
    xor  t0, t0, t5
    sb   t0, 0(t3)
    addi t3, t3, 1
    bne  t3, t4, fill_a

    mv   t3, s2
    add  t4, s2, t1
fill_b:
    slli t5, t0, 13
    xor  t0, t0, t5
    srli t5, t0, 17
    xor  t0, t0, t5
    slli t5, t0, 5
    xor  t0, t0, t5
    sb   t0, 0(t3)
    addi t3, t3, 1
    bne  t3, t4, fill_b

    li   t0, 1
    sw   t0, 0(s11)             # ---- start timer ----
