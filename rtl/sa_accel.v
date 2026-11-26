`include "riscv_defs.vh"

// 4x4 output-stationary systolic array for int8 matrix multiply, driven
// directly by custom-0 instructions from the core (a tightly coupled
// accelerator: it sits inside the execute stage, not on a memory bus).
//
//   C (4x4, int32) = A (4x4, int8) x B (4x4, int8)
//
// Instructions (funct3 selects the operation, see riscv_defs.vh):
//   sa.wa  rs1, r   a_bufs row r    <= rs1   (A[r][0..3], 4 packed int8)
//   sa.wb  rs1, c   b_bufs column c <= rs1   (B[0..3][c], 4 packed int8)
//   sa.run          clear C, then compute C  = A x B
//   sa.acc          keep C,  then compute C += A x B   (for tiling over K)
//   sa.rd  rd, n    rd <= C[n/4][n%4]
//
// Packing: byte k of a 32-bit word (bits 8k+7 : 8k) holds element k. That
// matches little-endian memory, so one `lw` of four consecutive int8 values
// gives a ready-to-send packed word.
//
// Timing: a run takes STEPS = 3N-2 = 10 cycles. While it runs, busy = 1 and
// the core stalls any further sa.* instruction (normal instructions keep
// going).
module sa_accel (
    input  wire        clk,
    input  wire        rst,
    input  wire        fire,    // the core executes an sa.* instruction now
    input  wire [2:0]  op,      // funct3
    input  wire [4:0]  idx,     // instr[24:20]: row / column / C index
    input  wire [31:0] wdata,   // rs1 value
    output wire [31:0] rdata,   // C[idx], for sa.rd
    output wire        busy
);
    localparam N     = 4;         // 32-bit register / 8-bit element = 4
    localparam STEPS = 3 * N - 2; // cycles for the last PE to see its last pair

    // ------------------------------------------------------ operand buffers
    // a_bufs[32*r +: 32] = row r of A; b_bufs[32*c +: 32] = column c of B.
    reg [32*N-1:0] a_bufs;
    reg [32*N-1:0] b_bufs;

    initial begin
        a_bufs = 0;
        b_bufs = 0;
    end

    always @(posedge clk) begin
        if (fire && op == `SA_WA) a_bufs[32*idx[1:0] +: 32] <= wdata;
        if (fire && op == `SA_WB) b_bufs[32*idx[1:0] +: 32] <= wdata;
    end

    // ----------------------------------------------------------- controller
    // Two states: IDLE (busy = 0) and RUN (busy = 1, t counts 0..STEPS-1).
    wire start     = fire && (op == `SA_RUN || op == `SA_ACC);
    wire clear_acc = fire && (op == `SA_RUN);

    reg       busy_r = 1'b0;
    reg [3:0] t      = 4'd0;
    assign busy = busy_r;

    always @(posedge clk) begin
        if (rst) begin
            busy_r <= 1'b0;
            t      <= 4'd0;
        end else if (start) begin
            busy_r <= 1'b1;
            t      <= 4'd0;
        end else if (busy_r) begin
            if (t == STEPS - 1)
                busy_r <= 1'b0;
            t <= t + 4'd1;
        end
    end

    // ------------------------------------------------------------ the grid
    // a_h: horizontal A wires. Slot (i, j) is the input of PE(i,j) from the
    //      left; slot (i, 0) is the array's left edge, slot (i, N) falls off
    //      the right edge (unused).
    // b_v: vertical B wires. Slot (j, i) is the input of PE(i,j) from above.
    wire [8*N*(N+1)-1:0] a_h;
    wire [8*N*(N+1)-1:0] b_v;
    wire [32*N*N-1:0]    acc_all;

    genvar i, j;
    generate
        // Edge feeders with skew: row i starts i cycles late, column j
        // starts j cycles late. At step t, row i sends A[i][t-i] and column j
        // sends B[t-j][j]; outside 0..N-1 they send 0. The loop index i is
        // used as the row number for A and as the column number for B (the
        // skew is the same for both).
        for (i = 0; i < N; i = i + 1) begin : edge_feed
            wire [3:0] k  = t - i;
            wire       ok = busy_r && (t >= i) && (k < N);
            assign a_h[8*(i*(N+1)) +: 8] = ok ? a_bufs[32*i + 8*k +: 8] : 8'd0;
            assign b_v[8*(i*(N+1)) +: 8] = ok ? b_bufs[32*i + 8*k +: 8] : 8'd0;
        end

        for (i = 0; i < N; i = i + 1) begin : row
            for (j = 0; j < N; j = j + 1) begin : col
                sa_pe u_pe (
                    .clk       (clk),
                    .flush     (start),
                    .clear_acc (clear_acc),
                    .en        (busy_r),
                    .a_in      (a_h[8*(i*(N+1) + j)     +: 8]),
                    .b_in      (b_v[8*(j*(N+1) + i)     +: 8]),
                    .a_out     (a_h[8*(i*(N+1) + j + 1) +: 8]),
                    .b_out     (b_v[8*(j*(N+1) + i + 1) +: 8]),
                    .acc       (acc_all[32*(i*N + j)    +: 32])
                );
            end
        end
    endgenerate

    // ------------------------------------------------------------- readout
    assign rdata = acc_all[32*idx[3:0] +: 32];
endmodule
