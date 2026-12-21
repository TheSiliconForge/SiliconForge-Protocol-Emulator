`timescale 1ns/1ps
module host_serial_tb;
    reg clk=0, reset=1, cs_n=1, sclk=0, mosi=0;
    reg [15:0] reply_data;
    reg rx_available;
    wire miso, commit_frame, which, pop_valid;
    wire [6:0] op;
    wire [7:0] addr;
    wire [15:0] data;
    host_serial dut (.*);

    integer commits=0;
    reg [31:0] captured;
    reg captured_valid;
    always @(posedge clk) begin
        if(commit_frame) begin
            captured={which,op,addr,data};
            captured_valid=pop_valid;
            commits=commits+1;
        end
    end
    task automatic tick;
        begin #5 clk=1; #5 clk=0; end
    endtask
    task automatic frame(input [31:0] request, input integer bits, input bit available);
        integer k, prior;
        reg [15:0] response;
        begin
            prior=commits; cs_n=0; tick();
            reply_data=16'h95a3; rx_available=available;
            for(k=0;k<bits;k=k+1) begin
                mosi=request[31-(k%32)];
                tick();
                sclk=1;
                if(k>=16 && k<32) response[31-k]=miso;
                repeat(2) tick();
                if(k==15 && {which,op,addr}!==request[31:16])
                    $fatal(1,"bad reply address %h",{which,op,addr});
                sclk=0; tick();
                if(k==15) begin
                    // Change both signals after the snapshot, before commit.
                    reply_data=16'hffff;
                    rx_available=!available;
                end
                if(commits!==prior+(k>=31)) $fatal(1,"commit count at bit %d",k);
            end
            cs_n=1; tick();
            if(miso!==0) $fatal(1,"reply persisted after deselect");
            if(bits>=32 && (captured!==request || captured_valid!==available ||
                            response!==16'h95a3))
                $fatal(1,"request=%h captured=%h valid=%b reply=%h",
                       request,captured,captured_valid,response);
        end
    endtask
    integer n;
    initial begin
        tick(); reset=0;
        for(n=1;n<32;n=n+1) frame(32'h8905fe01,n,1);
        frame(32'h8700a55a,32,0); // a late RX arrival must survive
        frame(32'h07001235,64,1); // no second commit while selected
        frame(32'h823ff00d,32,0);
        if(commits!==3) $fatal(1,"commits %d",commits);
        $display("PASS host_serial aborts=31 commits=%0d",commits);
        $finish;
    end
endmodule
