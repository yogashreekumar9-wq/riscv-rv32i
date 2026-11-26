# --------------------------------------------------------------- mm_sa.S
# Systolic array, tiled. The array only does 4x4 x 4x4, so an N x N matmul
# is split into 4x4 tiles (N must be a multiple of 4):
#
#   C_tile(ti,tj) = sum over kt of  A_tile(ti,kt) x B_tile(kt,tj)
#
# The first kt uses sa.run (clear C, then multiply); later kt use sa.acc
# (add on top), so the partial sums stay inside the array the whole time.
#
#   A_tile row r = A[4ti+r][4kt .. 4kt+3]            -> one lw (4 bytes)
#   B_tile col c = B[4kt .. 4kt+3][4tj+c]
#                = BT[4tj+c][4kt .. 4kt+3]           -> one lw (4 bytes)
#
# Scheduling trick: all 8 loads for the NEXT step are issued before the
# sa.wa/sa.wb that need the array. While the array is busy (10 cycles)
# those loads and the loop bookkeeping run for free, so in steady state
# the core never stalls. Compare with mm_sa_naive.S.

    slli t6, s1, 2              # 4N = bytes in 4 rows of A or BT
    mv   s4, s0                 # pa_tile = &A[4ti][0]
    mv   s5, s3                 # pc_tile = &C[4ti][4tj]
    li   s6, 0                  # 4ti
tile_i:
    mv   s7, s2                 # pb_tile = &BT[4tj][0]
    li   s8, 0                  # 4tj
tile_j:
    mv   a4, s4                 # pa = &A[4ti][4kt]
    mv   a5, s7                 # pb = &BT[4tj][4kt]
    add  a6, s4, s1             # stop when pa reaches &A[4ti][N]
    li   a7, 0                  # 0 = first k-tile (use sa.run)
tile_k:
    lw   t0, 0(a4)              # A rows 4ti+0..3, columns 4kt..4kt+3
    lw   t1, $(N)(a4)
    lw   t2, $(2*N)(a4)
    lw   t3, $(3*N)(a4)
    lw   t4, 0(a5)              # B columns 4tj+0..3, rows 4kt..4kt+3
    lw   t5, $(N)(a5)
    lw   a0, $(2*N)(a5)
    lw   a1, $(3*N)(a5)
    sa.wa t0, 0                 # (stalls here only if the array is busy)
    sa.wa t1, 1
    sa.wa t2, 2
    sa.wa t3, 3
    sa.wb t4, 0
    sa.wb t5, 1
    sa.wb a0, 2
    sa.wb a1, 3
    bnez a7, do_acc
    sa.run                      # C_tile  = A_tile x B_tile
    li   a7, 1
    j    k_next
do_acc:
    sa.acc                      # C_tile += A_tile x B_tile
k_next:
    addi a4, a4, 4
    addi a5, a5, 4
    bne  a4, a6, tile_k

    # Read the finished 4x4 tile out of the array and store it into C.
    # Row r of the tile is 4N*r bytes below the tile's top-left corner.
    sa.rd t0, 0
    sw   t0, 0(s5)
    sa.rd t0, 1
    sw   t0, 4(s5)
    sa.rd t0, 2
    sw   t0, 8(s5)
    sa.rd t0, 3
    sw   t0, 12(s5)
    sa.rd t0, 4
    sw   t0, $(4*N)(s5)
    sa.rd t0, 5
    sw   t0, $(4*N+4)(s5)
    sa.rd t0, 6
    sw   t0, $(4*N+8)(s5)
    sa.rd t0, 7
    sw   t0, $(4*N+12)(s5)
    sa.rd t0, 8
    sw   t0, $(8*N)(s5)
    sa.rd t0, 9
    sw   t0, $(8*N+4)(s5)
    sa.rd t0, 10
    sw   t0, $(8*N+8)(s5)
    sa.rd t0, 11
    sw   t0, $(8*N+12)(s5)
    sa.rd t0, 12
    sw   t0, $(12*N)(s5)
    sa.rd t0, 13
    sw   t0, $(12*N+4)(s5)
    sa.rd t0, 14
    sw   t0, $(12*N+8)(s5)
    sa.rd t0, 15
    sw   t0, $(12*N+12)(s5)

    addi s5, s5, 16             # next tile to the right in C
    add  s7, s7, t6             # next 4 rows of BT
    addi s8, s8, 4
    bne  s8, s1, tile_j

    addi s5, s5, $(12*N)        # skip to the next 4 rows of C
    add  s4, s4, t6             # next 4 rows of A
    addi s6, s6, 4
    bne  s6, s1, tile_i
