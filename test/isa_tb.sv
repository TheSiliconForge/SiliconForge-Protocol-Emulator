`timescale 1ns/1ps
module isa_tb;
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

    integer fd, cases, i, j, words, cycles, total=0;
    reg [14:0] want_value, want_drive;
    reg want_event;
    reg [3:0] want_status;
    reg [7:0] want_rx;
    wire [42:0] got={value,driven,event_out,status,received};
    wire [42:0] expected={want_value,want_drive,want_event,want_status,want_rx};

    initial begin
        fd=$fopen("build/isa.txt","r");
        if(!fd || $fscanf(fd,"%d",cases)!=1 || cases<1) $fatal(1,"missing vectors");
        for(i=0;i<cases;i=i+1) begin
            if($fscanf(fd,"%d%d%d",words,cycles,data)!=3 || words<1 || cycles<1)
                $fatal(1,"invalid case %0d",i);
            clear=1; locked=0; tick(); clear=0;
            send=1; tick(); send=0;
            write_word=1;
            for(j=0;j<words;j=j+1) begin
                addr=j;
                if($fscanf(fd,"%d",data)!=1) $fatal(1,"truncated program");
                tick();
            end
            write_word=0; start=1; tick(); start=0; locked=1;
            for(j=0;j<cycles;j=j+1) begin
                if($fscanf(fd,"%d%d%d%d%d%d%d",pins,peer_event,want_value,want_drive,
                           want_event,want_status,want_rx)!=7) $fatal(1,"truncated trace");
                tick();
                if(got!==expected)
                    $fatal(1,"case=%0d tick=%0d got=%h expected=%h",i,j,got,expected);
                total=total+1;
            end
        end
        $fclose(fd);
        $display("PASS isa programs=%0d ticks=%0d",cases,total);
        $finish;
    end
endmodule
