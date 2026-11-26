// Tang Nano 9K top level: core + small on-chip memories + LEDs.
//
// Used for synthesis / place-and-route numbers (area, max clock) and for
// running a test program on the board. The program comes from prog.hex
// (assemble one with tools/asm.py). Memories are small and use
// combinational reads, like the simulation models, so they become LUT RAM.
//
// The instruction memory is writable: a store to an address with bit 31 set
// writes a word into it. This is a program-loading window, and it also
// matters for honest area numbers: a read-only program would let the
// synthesizer treat the instructions as constants and delete decoder logic
// that this particular program happens not to use.
//
// LEDs on the Tang Nano 9K are active-low (0 = on).
//   led[0] on : program reached ECALL with a0 == 0  (PASS)
//   led[1] on : program reached ECALL with a0 != 0  (FAIL)
//   led[2] on : illegal instruction
//   led[3] on : still running
module fpga_top #(
    parameter ENABLE_MUL = 1,
    parameter ENABLE_SA  = 1
) (
    input  wire       clk,      // 27 MHz crystal
    input  wire       btn_rst,  // S1, active-low: hold to reset
    output wire [5:0] led
);
    localparam IWORDS = 256;
    localparam DWORDS = 64;

    // Power-on reset plus the button.
    reg [3:0] por = 4'd0;
    always @(posedge clk) if (!por[3]) por <= por + 4'd1;
    wire rst = !por[3] || !btn_rst;

    wire [31:0] imem_addr, imem_rdata;
    wire [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    wire [3:0]  dmem_be;
    wire        halt, illegal;
    wire [31:0] a0;

    riscv_core #(
        .ENABLE_MUL (ENABLE_MUL),
        .ENABLE_SA  (ENABLE_SA)
    ) u_core (
        .clk        (clk),
        .rst        (rst),
        .imem_addr  (imem_addr),
        .imem_rdata (imem_rdata),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_be    (dmem_be),
        .dmem_rdata (dmem_rdata),
        .halt       (halt),
        .illegal    (illegal),
        .dbg_a0     (a0)
    );

    wire to_imem = dmem_addr[31];

    // Instruction RAM (preloaded with the program)
    reg [31:0] iram [0:IWORDS-1];
    initial $readmemh("prog.hex", iram);
    assign imem_rdata = iram[imem_addr[$clog2(IWORDS)+1:2]];
    always @(posedge clk)
        if (to_imem && dmem_be == 4'b1111)
            iram[dmem_addr[$clog2(IWORDS)+1:2]] <= dmem_wdata;

    // Data RAM (byte-enabled write, combinational read)
    reg [31:0] dram [0:DWORDS-1];
    wire [$clog2(DWORDS)-1:0] didx = dmem_addr[$clog2(DWORDS)+1:2];
    assign dmem_rdata = dram[didx];
    always @(posedge clk) begin
        if (!to_imem) begin
            if (dmem_be[0]) dram[didx][7:0]   <= dmem_wdata[7:0];
            if (dmem_be[1]) dram[didx][15:8]  <= dmem_wdata[15:8];
            if (dmem_be[2]) dram[didx][23:16] <= dmem_wdata[23:16];
            if (dmem_be[3]) dram[didx][31:24] <= dmem_wdata[31:24];
        end
    end

    // Latch the result when the program stops.
    reg done = 1'b0, pass = 1'b0, bad = 1'b0;
    always @(posedge clk) begin
        if (rst) begin
            done <= 1'b0; pass <= 1'b0; bad <= 1'b0;
        end else if (!done && (halt || illegal)) begin
            done <= 1'b1;
            pass <= halt && (a0 == 32'b0);
            bad  <= illegal;
        end
    end

    assign led = ~{2'b00, !done, bad, done && !pass && !bad, pass};
endmodule
