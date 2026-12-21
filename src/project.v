`default_nettype none
module tt_um_siliconforge (
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out, uio_oe,
    input wire ena, clk, rst_n
);
    wire reset = !rst_n || !ena;
    reg [15:0] meta, synced;
    always @(posedge clk) begin
        if (reset) begin
            meta <= 1;  // CS high, SCLK low
            synced <= 1;
        end else begin
            meta <= {uio_in,ui_in};
            synced <= meta;
        end
    end

    wire commit_frame, which, pop_valid, miso;
    wire [6:0] op;
    wire [7:0] addr;
    wire [15:0] data;
    wire clear, start, locked, rejected;
    wire [14:0] mask [0:1];
    wire [7:0] od [0:1];
    wire [6:0] length [0:1];
    wire [3:0] status [0:1];
    wire [7:0] received [0:1];
    wire [15:0] read_word [0:1];
    wire [14:0] driven [0:1];
    wire [14:0] value [0:1];
    wire [1:0] events;

    // The serial port snapshots this mux at the end of the header.
    reg [15:0] reply_data;
    always @* begin
        case (op)
            7: reply_data = {8'd0,received[which]};
            8: reply_data = {rejected,locked,3'b0,length[which],status[which]};
            9: reply_data = read_word[which];
            default: reply_data = 0;
        endcase
    end
    host_serial host (
        .clk(clk), .reset(reset), .cs_n(synced[0]), .sclk(synced[1]),
        .mosi(synced[2]), .miso(miso), .reply_data(reply_data),
        .rx_available(status[which][2]), .pop_valid(pop_valid),
        .commit_frame(commit_frame), .which(which), .op(op), .addr(addr), .data(data));

    launch_control control (
        .clk(clk), .reset(reset), .commit_frame(commit_frame),
        .which(which), .op(op), .data(data), .length0(length[0]), .length1(length[1]),
        .clear(clear), .start(start), .locked(locked), .rejected(rejected),
        .mask0(mask[0]), .mask1(mask[1]), .od0(od[0]), .od1(od[1]));

    genvar i;
    generate for (i=0;i<2;i=i+1) begin : processors
        wire active = commit_frame && which == i;
        engine core (
            .clk(clk), .clear(clear), .locked(locked), .start(start && data[i]),
            .pins({synced[7:3],synced[15:8]}), .addr(addr), .data(data),
            .write_word(active && op == 2), .send(active && op == 6),
            .take(active && op == 7 && pop_valid), .peer_event(events[1-i]), .event_out(events[i]),
            .read_word(read_word[i]), .received(received[i]), .length(length[i]),
            .status(status[i]), .value(value[i]), .driven(driven[i]));
    end endgenerate

    pin_router router (
        .reset(reset), .locked(locked), .miso(miso),
        .mask0(mask[0]), .mask1(mask[1]), .od0(od[0]), .od1(od[1]),
        .driven0(driven[0]), .driven1(driven[1]), .value0(value[0]), .value1(value[1]),
        .uio_out(uio_out), .uio_oe(uio_oe), .uo_out(uo_out));

`ifdef FORMAL
    // The proof abstracts both processors to unconstrained port values.
    always @* if (!$initstate)
        assert(!locked || !(|(mask[0] & mask[1])));
    always @(posedge clk) begin
        if (!$initstate && $past(locked && !clear)) begin
            assert(locked);
            assert(mask[0] == $past(mask[0]) && mask[1] == $past(mask[1]));
            assert(od[0] == $past(od[0]) && od[1] == $past(od[1]));
        end
    end
`endif
endmodule
