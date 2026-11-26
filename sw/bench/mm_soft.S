# ------------------------------------------------------------- mm_soft.S
# Baseline 1: plain RV32I. The core has no multiply instruction, so every
# a*b calls __mulsi3 -- the exact shift-and-add routine GCC's runtime
# library (libgcc) links in when you compile for -march=rv32i.
#
#   for i:  for j:  sum = 0;  for k: sum += A[i][k] * BT[j][k];  C[i][j] = sum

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
    lb   a0, 0(a4)              # A[i][k]  (sign-extended int8)
    lb   a1, 0(a5)              # B[k][j]
    call mulsi3                 # a0 = a0 * a1
    add  s9, s9, a0
    addi a4, a4, 1
    addi a5, a5, 1
    bne  a4, a6, mm_k
    sw   s9, 0(s5)              # C[i][j] = sum
    addi s5, s5, 4
    add  s7, s7, s1
    addi s8, s8, 1
    bne  s8, s1, mm_j
    add  s4, s4, s1
    addi s6, s6, 1
    bne  s6, s1, mm_i
    j    mm_done

# a0 = a0 * a1 (low 32 bits). Copied from libgcc's riscv/muldi3.S.
# Loops once per bit of a1 up to its highest 1 bit, so a negative a1
# (sign-extended: 0xFFFFFF..) always takes 32 iterations.
mulsi3:
    mv   a2, a0
    li   a0, 0
mul_loop:
    andi a3, a1, 1
    beqz a3, mul_skip
    add  a0, a0, a2
mul_skip:
    srli a1, a1, 1
    slli a2, a2, 1
    bnez a1, mul_loop
    ret

mm_done:
