`default_nettype none
module engine (
    input wire clk, clear, start, locked,
    input wire [12:0] pins,
    input wire [7:0] addr,
    input wire [15:0] data,
    input wire write_word, send, take, peer_event,
    output reg event_out,
    output wire [15:0] read_word,
    output wire [7:0] received,
    output wire [6:0] length,
    output wire [3:0] status,
    output reg [14:0] value, driven
);
    reg [15:0] program_mem [0:63];
    reg [6:0] size, pc;
    reg [11:0] delay_count;
    reg [15:0] timeout_count;
    reg [5:0] remaining;
    reg [7:0] tx_shift, rx_shift;
    reg running, fault;
    reg [7:0] tx [0:3];
    reg [7:0] rx [0:3];
    reg [2:0] tw, tr, rw, rr;
    wire full = tw == {~tr[2],tr[1:0]};
    wire rx_full = rw == {~rr[2],rr[1:0]};
    assign received = rw == rr ? 8'b0 : rx[rr[1:0]];
    assign length = size;
    assign status = {full, rw != rr, fault, running};
    wire [15:0] ins = program_mem[locked ? pc[5:0] : addr[5:0]];
    assign read_word = !locked && addr < {1'b0,size} ? ins : 16'b0;
    wire [3:0] op = ins[15:12];
    wire [3:0] pin_id = ins[11:8];
    wire [15:0] inputs_ext = {3'b0,pins};
    wire sampled = inputs_ext[pin_id];
    wire [6:0] target = {1'b0,ins[5:0]};
    wire waiting = (op == 7 && sampled) || (op == 8 && !sampled)
                 || (ins == 16'hf001 && !peer_event);
    wire illegal = pc >= size || (op >= 1 && op <= 4 && pin_id == 15)
                 || (((op >= 5 && op <= 8) || op == 14) && pin_id > 12)
                 || (op == 15 && ins >= 16'hf003 && ins != 16'hf004);

    always @(posedge clk) begin
        if (clear) begin
            size <= 0;
            running <= 0;
            fault <= 0;
            driven <= 0;
            value <= 0;
            pc <= 0;
            remaining <= 0;
            delay_count <= 0;
            timeout_count <= 0;
            tx_shift <= 0;
            rx_shift <= 0;
            event_out <= 0;
            tw <= 0;
            tr <= 0;
            rw <= 0;
            rr <= 0;
        end else begin
            if (write_word && !locked && size < 64 && addr == {1'b0,size}) begin
                program_mem[addr[5:0]] <= data;
                size <= size + 1'b1;
            end
            if (send && !full) begin
                tx[tw[1:0]] <= data[7:0];
                tw <= tw + 1'b1;
            end
            if (take && rw != rr)
                rr <= rr + 1'b1;
            if (start)
                running <= 1;
            if (running) begin
                if (delay_count != 0)
                    delay_count <= delay_count - 1'b1;
                else if (illegal || (waiting && &timeout_count)) begin
                    running <= 0;
                    fault <= 1;
                    driven <= 0;
                end else if (waiting)
                    timeout_count <= timeout_count + 1'b1;
                else begin
                    timeout_count <= 0;
                    pc <= pc + 1'b1;
                    if (op >= 1 && op <= 8)
                        delay_count <= {4'd0,ins[7:0]};
                    case (op)
                        0: running <= 0;
                        1,2,3,4: begin
                            driven[pin_id] <= 1;
                            value[pin_id] <= op == 1 ? 1'b0 : op == 2 ? 1'b1 :
                                              op == 3 ? tx_shift[7] : tx_shift[0];
                            if (op == 3) tx_shift <= {tx_shift[6:0],1'b0};
                            if (op == 4) tx_shift <= {1'b0,tx_shift[7:1]};
                        end
                        5: rx_shift <= {rx_shift[6:0],sampled};
                        6: rx_shift <= {sampled,rx_shift[7:1]};
                        9: begin
                            if (remaining == 0) begin
                                remaining <= ins[11:6];
                                if (ins[11:6] != 0) pc <= target;
                            end else begin
                                remaining <= remaining - 1'b1;
                                if (remaining != 1) pc <= target;
                            end
                        end
                        10: pc <= target;
                        11: if (tw == tr) pc <= pc;
                            else begin
                                tx_shift <= tx[tr[1:0]];
                                tr <= tr + 1'b1;
                            end
                        12: if (rx_full) pc <= pc;
                            else begin
                                rx[rw[1:0]] <= rx_shift;
                                rw <= rw + 1'b1;
                            end
                        13: delay_count <= ins[11:0];
                        14: if (sampled) pc <= target;
                        15: case (ins[2:0])
                            0: event_out <= 1;
                            2: driven <= 0;
                            4: tx_shift <= ~tx_shift;
                            default: ;
                        endcase
                        default: ;
                    endcase
                end
            end
        end
    end
endmodule
