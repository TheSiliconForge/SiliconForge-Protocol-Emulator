`timescale 1ns/1ps
module byte_fifo_tb;
    reg clk=0, clear, push, pop;
    reg [7:0] data_in;
    wire [7:0] head;
    wire full, empty;
    byte_fifo dut (.*);

    // Shift the reference data on a pop, independent of the DUT's wrap bits.
    reg [31:0] queue;
    integer used=0, steps=0;
    task automatic step(input bit flush, put, get);
        bit accept, consume;
        begin
            clear=flush; push=put; pop=get; data_in=steps*37;
            accept=put && used<4;
            consume=get && used>0;
            #5 clk=1;
            if(flush) begin
                used=0;
                queue=0;
            end else begin
                if(consume) begin queue=queue>>8; used=used-1; end
                if(accept) begin queue[used*8+:8]=data_in; used=used+1; end
            end
            #5 clk=0;
            if({full,empty,head} !== {used==4,used==0,queue[7:0]})
                $fatal(1,"step %0d used=%0d head=%h expected=%h full=%b empty=%b",
                       steps,used,head,queue[7:0],full,empty);
            steps=steps+1;
        end
    endtask

    integer depth, request, seed=8321;
    initial begin
        // Every occupancy crossed with all four combinations of requests.
        for(depth=0;depth<=4;depth=depth+1)
            for(request=0;request<4;request=request+1) begin
                step(1,1,1);
                repeat(depth) step(0,1,0);
                step(0,request[1],request[0]);
                repeat(4) step(0,0,1);
            end
        repeat(4096) step(0,$random(seed),$random(seed));
        repeat(4) step(0,0,1);
        $display("PASS byte_fifo steps=%0d",steps);
        $finish;
    end
endmodule
