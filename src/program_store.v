`default_nettype none
// One read port shared between host readback and instruction fetch.
// The engine checks the full seven-bit PC against length before issue.
module program_store (
    input wire clk, clear, locked, write_word,
    input wire [7:0] addr,
    input wire [15:0] data,
    input wire [5:0] fetch_addr,
    output wire [15:0] instruction, read_word,
    output reg [6:0] length
);
    reg [15:0] words [0:63];
    assign instruction = words[locked ? fetch_addr : addr[5:0]];
    assign read_word = !locked && addr < {1'b0,length} ? instruction : 16'b0;

    always @(posedge clk) begin
        if (clear)
            length <= 0;
        else if (write_word && !locked && length < 64 && addr == {1'b0,length}) begin
            words[addr[5:0]] <= data;
            length <= length + 1'b1;
        end
    end
endmodule
