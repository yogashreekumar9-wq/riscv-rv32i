// One processing element (PE) of the output-stationary systolic array.
//
// Every enabled clock edge it does three things at once:
//   1. acc   <= acc + a_in * b_in     (one multiply-accumulate, MAC)
//   2. a_out <= a_in                  (pass the A value to the PE on the right)
//   3. b_out <= b_in                  (pass the B value to the PE below)
//
// "Output-stationary" means the result (acc) never moves: PE(i,j) ends the
// computation holding C[i][j]. Only the inputs flow through the grid.
module sa_pe (
    input  wire               clk,
    input  wire               flush,     // clear the a/b pipeline registers
    input  wire               clear_acc, // clear the accumulator (with flush)
    input  wire               en,        // do one MAC step this cycle
    input  wire signed [7:0]  a_in,      // from the left neighbour (or array edge)
    input  wire signed [7:0]  b_in,      // from the top neighbour (or array edge)
    output reg  signed [7:0]  a_out,     // to the right neighbour
    output reg  signed [7:0]  b_out,     // to the bottom neighbour
    output reg  signed [31:0] acc        // the C element this PE owns
);
    // 8-bit x 8-bit signed product fits in 16 bits: (-128)*(-128) = 16384.
    wire signed [15:0] prod = a_in * b_in;

    initial begin
        a_out = 8'sd0;
        b_out = 8'sd0;
        acc   = 32'sd0;
    end

    always @(posedge clk) begin
        if (flush) begin
            a_out <= 8'sd0;
            b_out <= 8'sd0;
            if (clear_acc)
                acc <= 32'sd0;
        end else if (en) begin
            a_out <= a_in;
            b_out <= b_in;
            // Sign-extend the 16-bit product to 32 bits before adding.
            acc   <= acc + {{16{prod[15]}}, prod};
        end
    end
endmodule
