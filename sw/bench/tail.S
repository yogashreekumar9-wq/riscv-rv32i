# ---------------------------------------------------------------- tail.S
    li   t0, 2
    sw   t0, 0(s11)             # ---- stop timer ----

    # Checksum all of C: h = rotate_left(h, 5) XOR C[n], in row-major order.
    # tools/bench.py computes the same checksum from a Python model and
    # puts the expected value into $(EXPECT).
    li   t1, 0                  # h
    mv   t2, s3
    li   t3, $(4*N*N)
    add  t3, s3, t3             # end of C
csum:
    lw   t4, 0(t2)
    slli t5, t1, 5
    srli t1, t1, 27
    or   t1, t1, t5
    xor  t1, t1, t4
    addi t2, t2, 4
    bne  t2, t3, csum

    li   gp, 1
    li   t5, $(EXPECT)
    bne  t1, t5, fail

pass:
    li   a0, 0
    ecall
fail:
    mv   a0, gp
    ecall
