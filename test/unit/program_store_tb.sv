`timescale 1ns/1ps
module program_store_tb;
    reg clk=0, clear=1, locked=0, write_word=1;
    reg [7:0] addr=0;
    reg [15:0] data=16'hffff;
    reg [5:0] fetch_addr=0;
    wire [15:0] instruction, read_word;
    wire [6:0] length;
    program_store dut (.*);
    task automatic write(input [7:0] a, input [15:0] word_in, input [6:0] expected);
        begin
            addr=a; data=word_in;
            #5 clk=1; #5 clk=0;
            if(length!==expected) $fatal(1,"append %h length %d expected %d",a,length,expected);
        end
    endtask

    integer i;
    initial begin
        write(0,1,0); // clear wins
        clear=0;
        write(1,1,0);
        write(128,1,0);
        write(0,16'hbe00,1);
        write(0,0,1);
        locked=1;
        write(1,1,1);
        locked=0;
        for(i=1;i<64;i=i+1) write(i,16'hbe00+i,i+1);
        write(64,0,64);
        write_word=0;
        for(i=0;i<256;i=i+1) begin
            addr=i; #1;
            if(read_word!==(i<64 ? 16'hbe00+i : 0))
                $fatal(1,"readback %0d got %h",i,read_word);
        end
        locked=1; addr=7;
        for(i=0;i<64;i=i+1) begin
            fetch_addr=i; #1;
            if(instruction!==16'hbe00+i || read_word!==0)
                $fatal(1,"fetch %0d got %h host %h",i,instruction,read_word);
        end
        clear=1; write_word=1; write(0,1,0);
        clear=0; locked=0;
        write(0,16'h1234,1);
        addr=1; #1;
        if(read_word!==0) $fatal(1,"old program visible after reload");
        $display("PASS program_store host_addresses=256 fetch_addresses=64");
        $finish;
    end
endmodule
