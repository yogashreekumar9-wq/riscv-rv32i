# Directed test for the systolic-array custom instructions.
#
#   A = [[1, 2, 3, 4], [5, 6, 7, 8], [-1, -2, -3, -4], [127, -128, 0, 1]]
#   B = [[1, 0, 0, -128], [0, 1, 0, -128], [0, 0, 1, 127], [2, 3, -1, 5]]
#   C = A x B = [[9, 14, -1, 17], [21, 30, -1, -479], [-9, -14, 1, -17], [129, -125, -1, 133]]
#
# Each row of A and each column of B is packed into one 32-bit word,
# element k in byte k (bits 8k+7..8k).

    li   t0, 0x04030201        # A row 0 = [1, 2, 3, 4]
    sa.wa t0, 0
    li   t0, 0x08070605        # A row 1 = [5, 6, 7, 8]
    sa.wa t0, 1
    li   t0, 0xfcfdfeff        # A row 2 = [-1, -2, -3, -4]
    sa.wa t0, 2
    li   t0, 0x0100807f        # A row 3 = [127, -128, 0, 1]
    sa.wa t0, 3
    li   t0, 0x02000001        # B col 0 = [1, 0, 0, 2]
    sa.wb t0, 0
    li   t0, 0x03000100        # B col 1 = [0, 1, 0, 3]
    sa.wb t0, 1
    li   t0, 0xff010000        # B col 2 = [0, 0, 1, -1]
    sa.wb t0, 2
    li   t0, 0x057f8080        # B col 3 = [-128, -128, 127, 5]
    sa.wb t0, 3

    sa.run                        # C = A x B (array busy for 10 cycles)
    addi s0, zero, 7              # ordinary instructions keep running...
    addi s0, s0, 1                # ...while the array computes

    # sa.rd right after the run: the core must stall until the array is done.
    li   gp, 1
    sa.rd t1, 0                 # C[0][0]
    li   t2, 9
    bne  t1, t2, fail
    li   gp, 2
    sa.rd t1, 1                 # C[0][1]
    li   t2, 14
    bne  t1, t2, fail
    li   gp, 3
    sa.rd t1, 2                 # C[0][2]
    li   t2, -1
    bne  t1, t2, fail
    li   gp, 4
    sa.rd t1, 3                 # C[0][3]
    li   t2, 17
    bne  t1, t2, fail
    li   gp, 5
    sa.rd t1, 4                 # C[1][0]
    li   t2, 21
    bne  t1, t2, fail
    li   gp, 6
    sa.rd t1, 5                 # C[1][1]
    li   t2, 30
    bne  t1, t2, fail
    li   gp, 7
    sa.rd t1, 6                 # C[1][2]
    li   t2, -1
    bne  t1, t2, fail
    li   gp, 8
    sa.rd t1, 7                 # C[1][3]
    li   t2, -479
    bne  t1, t2, fail
    li   gp, 9
    sa.rd t1, 8                 # C[2][0]
    li   t2, -9
    bne  t1, t2, fail
    li   gp, 10
    sa.rd t1, 9                 # C[2][1]
    li   t2, -14
    bne  t1, t2, fail
    li   gp, 11
    sa.rd t1, 10                 # C[2][2]
    li   t2, 1
    bne  t1, t2, fail
    li   gp, 12
    sa.rd t1, 11                 # C[2][3]
    li   t2, -17
    bne  t1, t2, fail
    li   gp, 13
    sa.rd t1, 12                 # C[3][0]
    li   t2, 129
    bne  t1, t2, fail
    li   gp, 14
    sa.rd t1, 13                 # C[3][1]
    li   t2, -125
    bne  t1, t2, fail
    li   gp, 15
    sa.rd t1, 14                 # C[3][2]
    li   t2, -1
    bne  t1, t2, fail
    li   gp, 16
    sa.rd t1, 15                 # C[3][3]
    li   t2, 133
    bne  t1, t2, fail

    li   gp, 17                  # the overlapped addi's still executed
    li   t2, 8
    bne  s0, t2, fail

    # Accumulate mode: running A x B again with sa.acc must give 2C.
    sa.acc
    li   gp, 18
    sa.rd t1, 0                 # 2*C[0][0]
    li   t2, 18
    bne  t1, t2, fail
    li   gp, 19
    sa.rd t1, 7                 # 2*C[1][3]
    li   t2, -958
    bne  t1, t2, fail
    li   gp, 20
    sa.rd t1, 12                 # 2*C[3][0]
    li   t2, 258
    bne  t1, t2, fail
    li   gp, 21
    sa.rd t1, 15                 # 2*C[3][3]
    li   t2, 266
    bne  t1, t2, fail

    # sa.run must clear the old result: run again, expect C (not 3C).
    sa.run
    li   gp, 22
    sa.rd t1, 15                  # C[3][3]
    li   t2, 133
    bne  t1, t2, fail

    # Overwrite one row of A and recompute: only row 0 of C changes.
    li   t0, 0                    # A row 0 = [0, 0, 0, 0]
    sa.wa t0, 0
    sa.run
    li   gp, 23
    sa.rd t1, 0
    li   t2, 0
    bne  t1, t2, fail
    li   gp, 24
    sa.rd t1, 3
    li   t2, 0
    bne  t1, t2, fail
    li   gp, 25
    sa.rd t1, 4
    li   t2, 21
    bne  t1, t2, fail

    # A buffer write issued while the array runs must WAIT (stall) and must
    # not change the operands of the run in progress. Row 3 of A is still
    # [127, -128, 0, 1]; zero it right after starting a run, then check C[3][3].
    li   t0, 0
    sa.run
    sa.wa t0, 3                   # stalls until the run is finished
    li   gp, 26
    sa.rd t1, 15                  # C[3][3] of the run that used the OLD row 3
    li   t2, 133
    bne  t1, t2, fail
    sa.run                        # now row 3 really is zero
    li   gp, 27
    sa.rd t1, 15
    bnez t1, fail

pass:
    li   a0, 0
    ecall
fail:
    mv   a0, gp
    ecall
