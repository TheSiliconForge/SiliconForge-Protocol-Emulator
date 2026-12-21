`timescale 1ns/1ps
module engine_tb;
    reg clk=0, clear=0, start=0, locked=0;
    reg [12:0] pins=0;
    reg [7:0] addr;
    reg [15:0] data;
    reg write_word=0, send=0, take=0, peer_event=0;
    wire event_out;
    wire [15:0] read_word;
    wire [7:0] received;
    wire [6:0] length;
    wire [3:0] status;
    wire [14:0] value, driven;
    engine dut (.*);

    task automatic tick;
        begin #5 clk=1; #5 clk=0; end
    endtask
    task automatic reload;
        begin
            clear=1; locked=0; pins=0; peer_event=0; addr=0;
            tick(); clear=0;
            if({status,driven,event_out,length}!==0) $fatal(1,"clear");
        end
    endtask
    task automatic append(input [15:0] word_in);
        begin
            data=word_in; write_word=1; tick(); write_word=0; addr=addr+1;
        end
    endtask
    task automatic launch;
        begin
            start=1; tick(); start=0; locked=1;
            if(status[1:0]!==1 || driven!==0) $fatal(1,"START");
        end
    endtask
    task automatic check_fault(input [15:0] bad);
        begin
            reload(); append(16'h2000); append(bad); launch();
            tick();
            if(driven!==1) $fatal(1,"missing initial drive");
            repeat(2) tick();
            if(status!==2 || driven!==0) $fatal(1,"fault %h status=%h drive=%h",bad,status,driven);
        end
    endtask

    initial begin
        check_fault(16'h2f00); // output index 15
        check_fault(16'h5d00); // input index 13
        check_fault(16'hef00); // invalid branch pin
        check_fault(16'hf003); // explicit FAIL
        check_fault(16'hf005); // reserved
        check_fault(16'ha03f); // jump past length

        // The last possible successful wait must not time out.
        reload(); append(16'h8c01); append(16'h2e00); append(0); launch();
        repeat(65535) tick();
        if(status!==1) $fatal(1,"early timeout");
        pins[12]=1;
        repeat(2) tick();
        if(status!==1 || driven!==0) $fatal(1,"WAIT1 hold");
        tick();
        if(driven!==15'h4000 || value!==15'h4000) $fatal(1,"WAIT1 deadline");
        tick();
        if(status!==0 || driven!==15'h4000) $fatal(1,"HALT lost outputs");

        reload(); append(16'h2000); append(16'hf001); launch();
        tick(); repeat(65535) tick();
        if(status!==1 || driven!==1) $fatal(1,"early SYNC timeout");
        tick();
        if(status!==2 || driven!==0) $fatal(1,"SYNC missed timeout");

        // A decoded PULL must leave the queue intact during the full delay.
        reload(); append(16'hdfff); append(16'hb000); append(16'h30ff);
        append(16'hf002); append(0); append(16'hc000);
        data=8'h80; send=1; tick(); data=0; repeat(3) tick(); send=0;
        launch(); repeat(4096) tick();
        if(status!==9) $fatal(1,"early PULL");
        tick();
        if(status!==1) $fatal(1,"late PULL");
        repeat(256) tick();
        if({driven[0],value[0]}!==2'b11) $fatal(1,"OUT timing or data");
        tick();
        if(driven!==0) $fatal(1,"RELEASE");
        repeat(3) tick();
        if(status!==0) $fatal(1,"PUSH after HALT");

        // A push held behind a timer must enqueue exactly once.
        reload(); append(16'h5003); append(16'hc000); append(0);
        pins=1; launch(); repeat(4) tick();
        if(status!==1) $fatal(1,"early PUSH");
        tick();
        if(status!==5 || received!==1) $fatal(1,"bad PUSH");
        take=1; tick(); take=0;
        if(status!==0 || received!==0) $fatal(1,"duplicate PUSH");
        $display("PASS engine illegal_and_fault_cases=6 wait_boundary=65536");
        $finish;
    end
endmodule
