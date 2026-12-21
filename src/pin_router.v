`default_nettype none
// Combinational ownership gates. UO0 is reserved for host replies.
module pin_router (
    input wire reset, locked, miso,
    input wire [14:0] mask0, mask1, driven0, driven1, value0, value1,
    input wire [7:0] od0, od1,
    output wire [7:0] uio_out, uio_oe, uo_out
);
    wire [14:0] drive0 = locked ? driven0 & mask0 : 15'b0;
    wire [14:0] drive1 = locked ? driven1 & mask1 : 15'b0;
    wire [14:0] outputs = (drive0 & value0) | (drive1 & value1);
    wire [7:0] drain = (od0 & mask0[7:0]) | (od1 & mask1[7:0]);
    assign uio_out = outputs[7:0] & ~drain;
    assign uio_oe = reset ? 8'b0 : (drive0[7:0] | drive1[7:0]) &
                                   ~(drain & outputs[7:0]);
    assign uo_out = reset ? 8'b0 : {outputs[14:8],miso};
`ifdef FORMAL
    always @* if (!$initstate) begin
        assert(!(|(drive0 & drive1)));
        assert(!(|(drain & uio_out)));
        assert(locked || (uio_oe == 0 && uo_out[7:1] == 0));
        assert(!reset || (uio_oe == 0 && uo_out == 0));
    end
`endif
endmodule
