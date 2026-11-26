`include "riscv_defs.vh"

module alu #(
    parameter ENABLE_MUL = 1    // 0: no multiplier hardware at all
) (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [3:0]  op,
    output reg  [31:0] result
);
    always @(*) begin
        case (op)
            `ALU_ADD:  result = a + b;
            `ALU_SUB:  result = a - b;
            `ALU_SLL:  result = a << b[4:0];
            `ALU_SLT:  result = {31'b0, $signed(a) < $signed(b)};
            `ALU_SLTU: result = {31'b0, a < b};
            `ALU_XOR:  result = a ^ b;
            `ALU_SRL:  result = a >> b[4:0];
            `ALU_SRA:  result = $signed(a) >>> b[4:0];
            `ALU_OR:   result = a | b;
            `ALU_AND:  result = a & b;
            `ALU_MUL:  result = ENABLE_MUL ? a * b : 32'b0;  // low 32 bits
            default:   result = 32'b0;
        endcase
    end
endmodule
