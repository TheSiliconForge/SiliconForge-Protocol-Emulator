`default_nettype none
// Synchronized mode-0 inputs. SCLK is sampled as data in the clk domain.
module host_serial (
    input wire clk, reset, cs_n, sclk, mosi,
    input wire [15:0] reply_data,
    input wire rx_available,
    output wire miso, commit_frame, which,
    output wire [6:0] op,
    output wire [7:0] addr,
    output wire [15:0] data,
    output reg pop_valid
);
    reg prev;
    reg [5:0] count;
    reg [30:0] frame;
    reg [15:0] reply;
    wire rise = sclk && !prev;
    wire fall = !sclk && prev;

    // Header at the falling edge of bit 16, then shifted by 15 positions
    // just before the final rising edge. MOSI supplies the last data bit.
    assign commit_frame = !cs_n && rise && count == 31;
    assign {which,op,addr} = commit_frame ? frame[30:15] : frame[15:0];
    assign data = {frame[14:0],mosi};
    assign miso = reply[15];

    always @(posedge clk) begin
        if (reset) begin
            prev <= 0;
            pop_valid <= 0;
            count <= 0;
            frame <= 0;
            reply <= 0;
        end else begin
            prev <= sclk;
            if (cs_n) begin
                count <= 0;
                reply <= 0;
            end else if (rise && count < 32) begin
                frame <= {frame[29:0],mosi};
                count <= count + 1'b1;
            end else if (fall && count == 16) begin
                // A later arrival must survive a read of an empty queue.
                pop_valid <= rx_available;
                reply <= reply_data;
            end else if (fall && count > 16)
                reply <= {reply[14:0],1'b0};
        end
    end
endmodule
