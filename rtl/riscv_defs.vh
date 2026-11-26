// RV32I opcode and control encodings shared across the core.
`ifndef RISCV_DEFS_VH
`define RISCV_DEFS_VH

// Major opcodes (instr[6:0])
`define OP_LUI     7'b0110111
`define OP_AUIPC   7'b0010111
`define OP_JAL     7'b1101111
`define OP_JALR    7'b1100111
`define OP_BRANCH  7'b1100011
`define OP_LOAD    7'b0000011
`define OP_STORE   7'b0100011
`define OP_IMM     7'b0010011
`define OP_REG     7'b0110011
`define OP_FENCE   7'b0001111
`define OP_SYSTEM  7'b1110011
`define OP_CUSTOM0 7'b0001011   // reserved by RISC-V for custom extensions

// ALU operations, encoded as {funct7[5], funct3} so R-type maps directly
`define ALU_ADD    4'b0000
`define ALU_SUB    4'b1000
`define ALU_SLL    4'b0001
`define ALU_SLT    4'b0010
`define ALU_SLTU   4'b0011
`define ALU_XOR    4'b0100
`define ALU_SRL    4'b0101
`define ALU_SRA    4'b1101
`define ALU_OR     4'b0110
`define ALU_AND    4'b0111
`define ALU_MUL    4'b1111   // M-extension MUL (low 32 bits); unused code

// ALU operand A select
`define A_RS1      2'd0
`define A_PC       2'd1
`define A_ZERO     2'd2

// Writeback select
`define WB_ALU     2'd0
`define WB_MEM     2'd1
`define WB_PC4     2'd2
`define WB_SA      2'd3      // systolic array result (sa.rd)

// Systolic-array custom instructions: funct3 field of a custom-0 R-type
`define SA_WA      3'd0      // sa.wa  rs1, row   load a row of A
`define SA_WB      3'd1      // sa.wb  rs1, col   load a column of B
`define SA_RUN     3'd2      // sa.run            C  = A x B
`define SA_ACC     3'd3      // sa.acc            C += A x B
`define SA_RD      3'd4      // sa.rd  rd, n      rd = C[n]

`endif
