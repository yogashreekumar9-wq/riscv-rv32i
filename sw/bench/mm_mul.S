# -------------------------------------------------------------- mm_mul.S
# Baseline 2: RV32I + the M extension's MUL (one cycle on this core).
# Same loops as mm_soft.S; only the multiply changes. This is the FAIR
# baseline: any real core you'd pair with an accelerator has a multiplier.

    mv   s4, s0                 # pa_row = &A[i][0]
    mv   s5, s3                 # pc     = &C[i][0]
    li   s6, 0                  # i
mm_i:
    mv   s7, s2                 # pb_row = &BT[j][0]
    li   s8, 0                  # j
mm_j:
    li   s9, 0                  # sum
    mv   a4, s4                 # pa = &A[i][k]
    mv   a5, s7                 # pb = &BT[j][k]
    add  a6, s4, s1             # stop when pa reaches &A[i][N]
mm_k:
    lb   a0, 0(a4)              # A[i][k]
    lb   a1, 0(a5)              # B[k][j]
    mul  a0, a0, a1
    add  s9, s9, a0
    addi a4, a4, 1
    addi a5, a5, 1
    bne  a4, a6, mm_k           # 7 instructions = 7 cycles per MAC
    sw   s9, 0(s5)
    addi s5, s5, 4
    add  s7, s7, s1
    addi s8, s8, 1
    bne  s8, s1, mm_j
    add  s4, s4, s1
    addi s6, s6, 1
    bne  s6, s1, mm_i
