`default_nettype none
// Four slots, one wrap bit. Both requests see the occupancy before the edge.
// A simultaneous pop cannot make room for a push until the next clock.
module byte_fifo (
    input wire clk, clear, push, pop,
    input wire [7:0] data_in,
    output wire [7:0] head,
    output wire full, empty
);
    reg [7:0] slots [0:3];
    reg [2:0] wr, rd;
    assign full = wr == {~rd[2],rd[1:0]};
    assign empty = wr == rd;
    assign head = empty ? 8'b0 : slots[rd[1:0]];

    always @(posedge clk) begin
        if (clear) begin
            wr <= 0;
            rd <= 0;
        end else begin
            if (push && !full) begin
                slots[wr[1:0]] <= data_in;
                wr <= wr + 1'b1;
            end
            if (pop && !empty)
                rd <= rd + 1'b1;
        end
    end
`ifdef FIFO_PROOF
    `include "fifo_properties.vh"
`endif
endmodule
