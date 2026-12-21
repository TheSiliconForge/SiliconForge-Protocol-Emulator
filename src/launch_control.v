`default_nettype none
// Shared configuration. Only CLEAR or reset can unlock a running image.
module launch_control (
    input wire clk, reset, commit_frame, which,
    input wire [6:0] op,
    input wire [15:0] data,
    input wire [6:0] length0, length1,
    output wire clear, start,
    output reg locked, rejected,
    output reg [14:0] mask0, mask1,
    output reg [7:0] od0, od1
);
    wire valid = |data[1:0] && !(|(mask0 & mask1)) &&
                 (!data[0] || (length0 != 0 && length0 == data[8:2])) &&
                 (!data[1] || (length1 != 0 && length1 == data[15:9]));
    assign clear = reset || (commit_frame && op == 1);
    assign start = commit_frame && op == 5 && !locked && valid;

    always @(posedge clk) begin
        if (clear) begin
            mask0 <= 0;
            mask1 <= 0;
            od0 <= 0;
            od1 <= 0;
            locked <= 0;
            rejected <= 0;
        end else if (commit_frame && !locked) begin
            case (op)
                3: if (which) mask1 <= data[14:0];
                   else mask0 <= data[14:0];
                4: if (which) od1 <= data[7:0];
                   else od0 <= data[7:0];
                5: begin
                    locked <= valid;
                    rejected <= !valid;
                end
                default: ;
            endcase
        end
    end
endmodule
