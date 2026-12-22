`timescale 1ns/1ps
module system_tb;
    reg clk=0, rst_n=0, ena=1;
    always #8.333 clk = ~clk;
    reg [7:0] ui=1, ext=255;
    wire [7:0] uo, val, oe;
    wire [7:0] bus = (val | ~oe) & ext;
    tt_um_siliconforge dut(ui,uo,bus,val,oe,ena,clk,rst_n);
    integer cycles=0;
`ifdef COMPARE_M5
    // Feed both versions the same resolved bus. Sample halfway between
    // active edges, after combinational logic has settled.
    wire [7:0] old_uo, old_val, old_oe;
    m5_wrapper baseline(ui,old_uo,bus,old_val,old_oe,ena,clk,rst_n);
    always @(negedge clk) begin
        if({uo,val,oe}!=={old_uo,old_val,old_oe})
            $fatal(1,"cycle %0d M5 UO/UIO/OE=%h new=%h",cycles,
                   {old_uo,old_val,old_oe},{uo,val,oe});
    end
`endif
    reg od_check=0;
    always @(posedge clk) begin
        cycles <= cycles+1;
        if (cycles > 3000000) $fatal(1,"watchdog");
        if (od_check && (|(val & oe & 3))) $fatal(1,"open drain drove high");
        if (!rst_n && oe !== 0) $fatal(1,"drive during reset");
    end
    task automatic ticks(input integer n);
        repeat(n) @(negedge clk);
    endtask
    task automatic check(input [15:0] actual, expected, input string what);
        begin
            $display("[%0d] %s expected=%h actual=%h",cycles,what,expected,actual);
            if (actual !== expected) $fatal(1,"Mismatch %s",what);
        end
    endtask
    reg [15:0] result;
    task automatic cmd(input [7:0] op,a,input [15:0] d);
        reg [31:0] bits;
        integer k;
        begin
            bits={op,a,d};
            ui[0]=0;
            ticks(5);
            for(k=31;k>=0;k=k-1) begin
                ui[2]=bits[k];
                ticks(5);
                ui[1]=1;
                if(k<16) result[k]=uo[0];
                ticks(5);
                ui[1]=0;
            end
            ticks(5);
            ui[0]=1;
            ticks(5);
        end
    endtask
    reg [6:0] size0,size1;
    task automatic launch(input [1:0] which);
        cmd(5,0,{size1,size0,which});
    endtask
    task automatic load(input string file_name,input [7:0] core,input [14:0] mask,input [7:0] od);
        integer fd,n,r;
        reg [15:0] word_in;
        begin
            fd=$fopen({"build/",file_name,".hex"},"r");
            if(!fd) $fatal(1,"image missing");
            n=0;
            r=$fscanf(fd,"%h",word_in);
            while(r==1) begin
                cmd(core|2,n,word_in);
                cmd(core|9,n,0);
                if(result!==word_in) $fatal(1,"readback %s[%0d] got %h expected %h",file_name,n,result,word_in);
                n=n+1;
                r=$fscanf(fd,"%h",word_in);
            end
            $fclose(fd);
            cmd(core|8,0,0);
            check(result[10:4],n,file_name);
            if(core[7]) size1=n;
            else size0=n;
            cmd(core|3,0,mask);
            cmd(core|4,0,od);
            $display("[%0d] verified %s core=%0d drive=%h od=%h",cycles,file_name,core[7],mask,od);
        end
    endtask
    task automatic spi(input integer mode,input [7:0] tx,rx);
        integer b,stamp;
        reg [7:0] got;
        begin
            cmd(1,0,0);
            load($sformatf("spi%0d",mode),0,11,0);
            cmd(6,0,tx);
            fork
                launch(1);
                begin
                    @(negedge bus[3]);
                    check(bus[0],mode[1],"CPOL");
                    for(b=7;b>=0;b=b-1) begin
                        if(!mode[0]) ext[2]=rx[b];
                        @(bus[0]);
                        if(b!=7 && cycles-stamp!=60) $fatal(1,"SPI bit length %0d",cycles-stamp);
                        stamp=cycles;
                        if(mode[0]) ext[2]=rx[b];
                        else got[b]=bus[1];
                        @(bus[0]);
                        if(cycles-stamp!=30) $fatal(1,"SPI half cycle");
                        if(mode[0]) got[b]=bus[1];
                    end
                    @(posedge bus[3]);
                    check(got,tx,"SPI MOSI");
                    ext[2]=1;
                end
            join
            cmd(7,0,0);
            check(result,rx,"SPI MISO");
        end
    endtask
    task automatic target_byte(input [7:0] expected,input bit ack, input integer period);
        integer j, stamp;
        reg [7:0] captured;
        begin
            for(j=7;j>=0;j=j-1) begin
                @(posedge bus[0]);
                // Exclude the first interval, which can start on the
                // asynchronous release of a stretched clock.
                if(j<=5 && cycles-stamp!=period)
                    $fatal(1,"SCL period %0d expected %0d",cycles-stamp,period);
                stamp=cycles;
                captured[j]=bus[1];
                @(negedge bus[0]);
            end
            check(captured,expected,"I2C target decoded");
            ticks(10);
            ext[1]=!ack;
            @(posedge bus[0]);
            if(ack) begin
                @(negedge bus[0]);
                ticks(10);
                ext[1]=1;
            end
        end
    endtask
    task automatic i2c(input string image,input integer nack_at, input bit parallel_tx);
        integer i, period;
        reg [7:0] response;
        begin
            cmd(1,0,0);
            // 0 = success, 1/2/3 = NACK write address/register/read address.
            period=image=="i2c100" ? 600 : 150;
            od_check=1;
            load(image,0,3,3);
            if(parallel_tx) begin
                load("uart_tx",128,4,0);
                cmd('h86,0,'h52);
            end
            cmd(6,0,'ha0);
            cmd(6,0,'h22);
            cmd(6,0,'ha1);
            response='h96;
            fork
                launch(parallel_tx ? 3 : 1);
                if(parallel_tx) begin : concurrent_uart
                    integer b;
                    reg [7:0] decoded;
                    @(negedge bus[2]);
                    ticks(782);
                    for(b=0;b<8;b=b+1) begin
                        decoded[b]=bus[2];
                        ticks(521);
                    end
                    check(bus[2],1,"concurrent UART stop");
                    check(decoded,'h52,"UART while SCL held low");
                    check(bus[0],0,"target still stretching");
                end
                begin
                    @(negedge bus[1]);
                    check(bus[0],1,"START");
                    @(negedge bus[0]);
                    ext[0]=0;
                    ticks(parallel_tx ? 6000 : 500);
                    check(oe[0],0,"SCL released during stretch");
                    ext[0]=1;
                    target_byte('ha0,nack_at!=1,period);
                    if(nack_at!=1)
                        target_byte('h22,nack_at!=2,period);
                    if(nack_at==0 || nack_at==3) begin
                        @(negedge bus[1]);
                        check(bus[0],1,"repeated START");
                        @(negedge bus[0]);
                        target_byte('ha1,nack_at!=3,period);
                    end
                    if(nack_at==0) begin
                        for(i=7;i>=0;i=i-1) begin
                            ext[1]=response[i];
                            @(posedge bus[0]);
                            @(negedge bus[0]);
                            ticks(10);
                        end
                        ext[1]=1;
                        @(posedge bus[0]);
                        check(bus[1],1,"controller NACK");
                    end
                    @(negedge bus[1]);
                    @(posedge bus[1]);
                    check(bus[0],1,"STOP");
                end
            join
            ticks(300);
            cmd(8,0,0);
            check(result[3:0],nack_at!=0 ? 2 : 4,"I2C status");
            if(nack_at!=0)
                check(oe[1:0],0,"NACK released SCL/SDA");
            if(nack_at==0) begin
                cmd(7,0,0);
                check(result,response,"I2C response");
            end
            od_check=0;
        end
    endtask
    task automatic uart(input [7:0] tx,rx,input integer period,input bit bad);
        reg [7:0] got;
        integer j,k;
        begin
            cmd(1,0,0);
            if(period==6250) begin
                load("uart9600_tx",0,4,0);
                load("uart9600_rx",128,0,0);
            end else begin
                load("uart_tx",0,4,0);
                load("uart_rx",128,0,0);
            end
            cmd(6,0,tx);
            fork
                launch(3);
                begin
                    @(negedge bus[2]);
                    ticks(period==6250 ? 9375 : 782);
                    for(j=0;j<8;j=j+1) begin
                        got[j]=bus[2];
                        ticks(period==6250 ? 6250 : 521);
                    end
                    check(got,tx,"UART TX");
                    check(bus[2],1,"UART stop");
                end
                begin : tx_timing
                    integer bit_index, tick, width;
                    reg [9:0] frame;
                    frame={1'b1,tx,1'b0};
                    width=period==6250 ? 6250 : 521;
                    @(negedge bus[2]);
                    for(bit_index=0;bit_index<10;bit_index=bit_index+1)
                        for(tick=0;tick<width;tick=tick+1) begin
                            @(negedge clk);
                            if(oe[2]!==1 || bus[2]!==frame[bit_index])
                                $fatal(1,"UART TX bit=%0d tick=%0d expected=%b got=%b oe=%b",
                                       bit_index,tick,frame[bit_index],bus[2],oe[2]);
                        end
                end
                begin
                    ticks(671);
                    #3 ext[3]=0;
                    for(k=0;k<8;k=k+1) begin
                        ticks(period);
                        #3 ext[3]=rx[k];
                    end
                    ticks(period);
                    ext[3]=!bad;
                    ticks(period);
                    ext[3]=1;
                end
            join
            cmd('h88,0,0);
            check(result[3:0],bad ? 2 : 4,"UART RX status");
            if(!bad) begin
                cmd('h87,0,0);
                check(result,rx,"UART RX");
            end
        end
    endtask
    task automatic malformed_rx(input bit uart_case);
        integer pin;
        begin
            cmd(1,0,0);
            if(uart_case) begin
                pin=3;
                load("uart_rx",0,0,0);
            end else begin
                pin=4;
                load("manchester_rx",0,0,0);
            end
            launch(1);
            ext[pin]=0;
            if(uart_case) begin
                ticks(50); // shorter than half a start bit
                ext[pin]=1;
                ticks(300);
            end else begin
                ticks(60);
                ext[pin]=1;
                ticks(60);
                ext[pin]=0;
                ticks(60); // first bit lacks its mid-bit transition
                ext[pin]=1;
            end
            cmd(8,0,0);
            if(uart_case) check(result[3:0],2,"UART false start fault, RX empty");
            else check(result[3:0],2,"Manchester missing transition fault, RX empty");
            check(oe,0,"receiver did not drive");
        end
    endtask
    task automatic manchester(input [7:0] payload);
        integer b;
        begin
            cmd(1,0,0);
            load("manchester_tx",0,16,0);
            load("manchester_rx",128,0,0);
            cmd(6,0,payload);
            fork
                launch(3);
                begin
                    @(negedge bus[4]);
                    ticks(90);
                    check(bus[4],1,"Manchester preamble");
                    ticks(45);
                    for(b=7;b>=0;b=b-1) begin
                        check(bus[4],payload[b],"Manchester first half");
                        ticks(30);
                        check(bus[4],!payload[b],"Manchester second half");
                        ticks(30);
                    end
                end
            join
            cmd('h88,0,0);
            check(result[3:0],4,"Manchester status");
            cmd('h87,0,0);
            check(result,payload,"Manchester peer decoder");
        end
    endtask
    task automatic jtag;
        integer k;
        reg [7:0] tdi,tdo;
        reg [18:0] path;
        begin
            cmd(1,0,0);
            load("jtag",0,7,0);
            cmd(6,0,'h39);
            tdo='hb6;
            path=19'b11111_0100_00000001_10;
            fork
                launch(1);
                begin
                    @(negedge bus[0]);
                    for(k=0;k<19;k=k+1) begin
                        if(k>=9 && k<17) ext[3]=tdo[k-9];
                        @(posedge bus[0]);
                        check(bus[1],path[18-k],"JTAG TAP TMS");
                        if(k>=9 && k<17) tdi[k-9]=bus[2];
                        @(negedge bus[0]);
                    end
                    ext[3]=1;
                    check(tdi,'h39,"JTAG TDI");
                end
            join
            cmd(7,0,0);
            check(result,tdo,"JTAG TDO");
        end
    endtask
    task automatic engine_test;
        integer j;
        begin
            cmd(1,0,0);
            ui[3]=1;
            load("echo",0,16,0);
            load("observer",128,256,0);
            for(j=0;j<4;j=j+1) cmd(6,0,8'h30+j);
            cmd(8,0,0);
            check(result[3],1,"TX full");
            cmd(6,0,'hee); // must not overwrite the oldest byte
            launch(3);
            ticks(300);
            check(uo[1],1,"peer sync and dedicated I/O");
            cmd(6,0,'h34);
            cmd(6,0,'h35);
            cmd(8,0,0);
            check(result[3:0],5,"blocked at RX full");
            for(j=0;j<6;j=j+1) begin
                cmd(7,0,0);
                check(result,8'hcf-j,"FIFO order after backpressure");
            end
            cmd(8,0,0);
            check(result[3:0],1,"blocked on TX empty");
            cmd(1,0,0);
            check(oe,0,"abort releases pins");
            ui[3]=0;
            for(j=0;j<64;j=j+1) cmd(2,j, j==0 ? 'ha03f : 'hd000);
            cmd(2,64,'hffff);
            cmd(8,0,0);
            check(result[10:4],64,"store capacity");
            cmd(5,0,257);
            cmd(8,0,0);
            check(result[1:0],2,"fallthrough at address 64 faults");
            ena=0;
            ticks(5);
            ena=1;
            cmd(8,0,0);
            check(result,0,"reselection needs new image");
        end
    endtask
    task automatic loader;
        begin
            cmd(1,0,0);
            cmd(2,1,0);
            cmd(5,0,9);
            cmd(8,0,0);
            check(result,'h8000,"reject empty and nonsequential load");
            // Interrupt a transfer after its first byte. No command may commit.
            ui[0]=0;
            repeat(8) begin
                ticks(5); ui[1]=1;
                ticks(5); ui[1]=0;
            end
            rst_n=0;
            ui=1;
            ticks(5);
            rst_n=1;
            cmd(8,0,0);
            check(result,0,"reset during load");
            cmd(2,0,'h2000);
            cmd(2,1,'h8000);
            cmd(5,0,13);
            cmd(8,0,0);
            check(result[15],1,"truncated image");
            cmd(3,0,1);
            cmd('h83,0,1);
            cmd(5,0,9);
            cmd(8,0,0);
            check(result[15],1,"conflicting masks");
            cmd('h83,0,0);
            ext[0]=0;
            cmd(5,0,9);
            check(oe,1,"started");
            cmd(2,2,0);
            cmd(8,0,0);
            check(result[10:4],2,"locked write");
            ticks(65536);
            cmd(8,0,0);
            check(result[1:0],2,"timeout fault");
            check(oe,0,"fault release");
            ext[0]=1;
            cmd(1,0,0);
            cmd(2,0,'h1000);
            cmd(2,1,'ha001);
            cmd(3,0,1);
            cmd(5,0,9);
            rst_n=0;
            ticks(5);
            rst_n=1;
            cmd(8,0,0);
            check(result,0,"reset invalidated image");
        end
    endtask
    `include "test/interface.svh"
    string suite;
    integer m,seed;
    initial begin
        if(!$value$plusargs("CASE=%s",suite)) suite="system";
        if($test$plusargs("WAVES")) begin
            $dumpfile({"build/",suite,".vcd"});
            $dumpvars(0,system_tb);
        end
        size0=0; size1=0;
        seed=12345;
        $display("CASE=%s seed=%0d clock=60MHz nominal",suite,seed);
        ticks(5);
        rst_n=1;
        ticks(6);
        if(suite=="interface") interface_test();
        if(suite=="engine" || suite=="system") engine_test();
        if(suite=="loader" || suite=="system") loader();
        if(suite=="spi" || suite=="system")
            for(m=0;m<4;m=m+1) spi(m,$random(seed),$random(seed));
        if(suite=="i2c" || suite=="system") begin
            i2c("i2c",0,1);
            i2c("i2c100",0,0);
            i2c("i2c",1,0);
        end
        if(suite=="uart" || suite=="system") begin
            uart('h81,'h7e,6250,0);
            uart('h69,'hc3,512,0);
            uart('h00,'h55,530,0);
            uart('hff,'h01,521,1);
        end
        if(suite=="extra" || suite=="system") begin
            jtag();
            for(m=0;m<4;m=m+1) manchester($random(seed));
        end
        if(suite=="adverse" || suite=="system") begin
            i2c("i2c",2,0);
            i2c("i2c100",3,0);
            malformed_rx(1);
            malformed_rx(0);
        end
        $display("PASS %s cycles=%0d",suite,cycles);
        $finish;
    end
endmodule
