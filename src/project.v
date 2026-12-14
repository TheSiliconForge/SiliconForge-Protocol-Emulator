`default_nettype none
module tt_um_siliconforge (
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out, uio_oe,
    input wire ena, clk, rst_n
);
    reg [15:0] meta, synced;
    reg prev;
    wire selected = !synced[0];
    wire rise = synced[1] && !prev;
    wire fall = !synced[1] && prev;
    reg [5:0] count;
    reg [30:0] frame;
    reg [15:0] reply;
    reg pop_valid;
    wire reset = !rst_n || !ena;
    wire commit_frame = selected && rise && count == 31;
    wire [15:0] data = {frame[14:0],synced[2]};
    wire [6:0] op = frame[29:23];
    wire which = frame[30];
    wire clear = reset || (commit_frame && op == 1);
    reg locked, rejected;
    reg [14:0] mask [0:1];
    reg [7:0] od [0:1];
    wire [6:0] length [0:1];
    wire [3:0] status [0:1];
    wire [7:0] received [0:1];
    wire [15:0] read_word [0:1];
    wire [14:0] drive [0:1];
    wire [14:0] value [0:1];
    wire [1:0] events;
    wire valid = |data[1:0] && !(|(mask[0] & mask[1])) &&
                 (!data[0] || (length[0] != 0 && length[0] == data[8:2])) &&
                 (!data[1] || (length[1] != 0 && length[1] == data[15:9]));
    wire start = commit_frame && op == 5 && !locked && valid;
    wire [7:0] addr = commit_frame ? frame[22:15] : frame[7:0];
    wire index = frame[15];
    wire [15:0] snapshot = {rejected,locked,3'b0,length[index],status[index]};
    // Header is complete on the 16th rising edge. Launch reply on falling edges.
    always @(posedge clk) begin
        if (reset) begin
            meta <= 1;
            synced <= 1;
            prev <= 0;
            pop_valid <= 0;
            count <= 0;
            frame <= 0;
            reply <= 0;
        end else begin
            meta <= {uio_in,ui_in};
            synced <= meta;
            prev <= synced[1];
            if (!selected) begin
                count <= 0;
                reply <= 0;
            end else if (rise && count < 32) begin
                frame <= {frame[29:0],synced[2]};
                count <= count + 1'b1;
            end else if (fall && count == 16) begin
                pop_valid <= status[index][2];
                case (frame[14:8])
                    7: reply <= {8'd0,received[index]};
                    8: reply <= snapshot;
                    9: reply <= read_word[index];
                    default: reply <= 0;
                endcase
            end else if (fall && count > 16)
                reply <= {reply[14:0],1'b0};
        end
    end

    always @(posedge clk) begin
        if (clear) begin
            mask[0] <= 0;
            mask[1] <= 0;
            od[0] <= 0;
            od[1] <= 0;
            locked <= 0;
            rejected <= 0;
        end else if (commit_frame && !locked) begin
            case (op)
                3: mask[which] <= data[14:0];
                4: od[which] <= data[7:0];
                5: begin
                    locked <= valid;
                    rejected <= !valid;
                end
                default: ;
            endcase
        end
    end

    genvar i;
    generate for (i=0;i<2;i=i+1) begin : processors
        wire active = commit_frame && which == i;
        wire [14:0] raw;
        engine core(
            .clk(clk), .clear(clear), .locked(locked), .start(start && data[i]),
            .pins({synced[7:3],synced[15:8]}), .addr(addr), .data(data),
            .write_word(active && op == 2), .send(active && op == 6),
            .take(active && op == 7 && pop_valid), .peer_event(events[1-i]), .event_out(events[i]),
            .read_word(read_word[i]), .received(received[i]), .length(length[i]),
            .status(status[i]), .value(value[i]), .driven(raw));
        assign drive[i] = locked ? raw & mask[i] : 15'b0;
    end endgenerate
    wire [14:0] outputs = (drive[0] & value[0]) | (drive[1] & value[1]);
    wire [7:0] drain = (od[0] & mask[0][7:0]) | (od[1] & mask[1][7:0]);
    assign uio_out = outputs[7:0] & ~drain;
    assign uio_oe = reset ? 8'b0 : (drive[0][7:0] | drive[1][7:0]) &
                                   ~(drain & outputs[7:0]);
    assign uo_out = reset ? 8'b0 : {outputs[14:8],reply[15]};
`ifdef FORMAL
    // The proof abstracts both processors to unconstrained port values.
    always @* if (!$initstate) begin
        assert(!locked || !(|(mask[0] & mask[1])));
        assert(!(|(drive[0] & drive[1])));
        assert(!(|(drain & uio_out)));
        assert(locked || (uio_oe == 0 && uo_out[7:1] == 0));
        assert(!reset || (uio_oe == 0 && uo_out == 0));
    end
    always @(posedge clk) begin
        if (!$initstate && $past(locked && !clear)) begin
            assert(locked);
            assert(mask[0] == $past(mask[0]) && mask[1] == $past(mask[1]));
            assert(od[0] == $past(od[0]) && od[1] == $past(od[1]));
        end
    end
`endif
endmodule
