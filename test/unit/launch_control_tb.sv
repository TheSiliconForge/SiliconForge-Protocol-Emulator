`timescale 1ns/1ps
module launch_control_tb;
    reg clk=0, reset=1, commit_frame=1, which;
    reg [6:0] op, length0=0, length1=64;
    reg [15:0] data;
    wire clear, start, locked, rejected;
    wire [14:0] mask0, mask1;
    wire [7:0] od0, od1;
    launch_control dut (.*);

    task automatic command(input [7:0] cmd,input [15:0] payload,
                           input bit launch,lock_after,reject_after);
        begin
            {which,op}=cmd; data=payload;
            #4;
            if(start!==launch || clear!==(reset || (commit_frame && op==1)))
                $fatal(1,"cmd=%h data=%h start=%b clear=%b",cmd,data,start,clear);
            #1 clk=1; #5 clk=0;
            if({locked,rejected}!=={lock_after,reject_after})
                $fatal(1,"cmd=%h data=%h locked=%b rejected=%b",cmd,data,locked,rejected);
        end
    endtask
    initial begin
        command(1,0,0,0,0);
        reset=0;
        command(5,0,0,0,1); // no engines
        command(5,1,0,0,1); // zero-length match
        length0=2;
        command(5,{7'd64,7'd1,2'b11},0,0,1);
        command(5,{7'd63,7'd2,2'b11},0,0,1);
        command(3,16'h4001,0,0,1);
        command('h83,16'h4002,0,0,1);
        command(5,9,0,0,1); // inactive engine still owns bit 14
        command('h83,2,0,0,1);
        command(4,1,0,0,1);
        command('h84,2,0,0,1);
        commit_frame=0;
        command(5,9,0,0,1);
        commit_frame=1;
        command(5,{7'd64,7'd2,2'b11},1,1,0);
        command(5,9,0,1,0);
        command(3,0,0,1,0);
        command('h84,0,0,1,0);
        if({mask0,mask1,od0,od1}!=={15'h4001,15'h2,8'h1,8'h2}) $fatal(1,"lock changed");
        command(1,0,0,0,0);
        if({mask0,mask1,od0,od1}!==0) $fatal(1,"CLEAR left configuration");
        command(5,{7'd64,7'd0,2'b10},1,1,0); // ignore length of disabled core
        reset=1;
        command(3,1,0,0,0);
        $display("PASS launch_control");
        $finish;
    end
endmodule
