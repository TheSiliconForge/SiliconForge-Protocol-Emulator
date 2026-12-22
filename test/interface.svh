// Additional pin-only scenarios for system_tb. Reuse its serial host and peers.
task automatic pin_walk;
    integer i;
    reg [12:0] sample;
    reg [14:0] drive;
    begin
        // Drive a one on one external input. A program samples every input
        // in order, packing 8 UIO and then 5 UI levels into two RX bytes.
        for(i=0;i<13;i=i+1) begin : walk_inputs
            integer j;
            sample=13'd1<<i;
            ui[7:3]=sample[12:8];
            ext=sample[7:0];
            cmd(1,0,0);
            for(j=0;j<8;j=j+1) cmd(2,j,16'h6000+(j<<8)); // INR
            cmd(2,8,16'hc000);
            for(j=8;j<13;j=j+1) cmd(2,j+1,16'h6000+(j<<8));
            cmd(2,14,16'hc000);
            cmd(2,15,0);
            cmd(5,0,(16<<2)|1);
            cmd(8,0,0);
            check(result[3:0],4,"pin sampler completed");
            cmd(7,0,0);
            check(result,sample[7:0],"UIO sample order");
            cmd(7,0,0);
            // Five additional INR instructions preserve the top three
            // bits of the first byte in the bottom three positions.
            check(result,{sample[12:8],sample[7:5]},"UI sample order");
            check(oe,0,"sampler passive");
        end
        ui[7:3]=0;
        ext=255;
        for(i=0;i<15;i=i+1) begin
            drive=15'd1<<i;
            cmd(1,0,0);
            cmd(2,0,16'h2000+(i<<8)); // HIGH i 1
            cmd(2,1,0);
            cmd(3,0,15'h7fff);
            cmd(5,0,9);
            check(oe,drive[7:0],"UIO enable");
            check(val,drive[7:0],"UIO value");
            check(uo,{drive[14:8],1'b0},"UO value");
        end
        ena=0; #1;
        check({uo,oe},0,"deselection gates pins before next clock");
        ticks(3); ena=1; ticks(4);
        cmd(8,0,0);
        check(result,0,"deselection clears configuration");
    end
endtask

task automatic ps2(input [7:0] payload,input integer period, input [10:0] corrupt);
    reg [10:0] frame;
    integer k;
    begin
        cmd(1,0,0);
        load("ps2_rx",0,0,0);
        launch(1);
        // Independent serial peer, LSB first with odd parity.
        frame={1'b1,~^payload,payload,1'b0} ^ corrupt;
        for(k=0;k<11;k=k+1) begin
            #3 ext[6]=frame[k];
            ticks(period/4);
            #2 ext[5]=0;
            ticks(period/2);
            ext[5]=1;
            ticks(period/4);
            check(oe,0,"PS/2 passive receiver");
        end
        ext[6]=1;
        cmd(8,0,0);
        check(result[3:0],corrupt!=0 ? 2 : 4,"PS/2 frame status");
        if(!corrupt) begin
            cmd(7,0,0);
            check(result,payload,"PS/2 data");
        end
    end
endtask

task automatic spi_target(input bit abort_frame);
    reg [31:0] request, reply, observed;
    integer k, half_period;
    begin
        cmd(1,0,0);
        ext=8'hfe; // SCK low, CS high
        load("spi_target",0,4,0);
        request=$random(seed);
        reply=$random(seed);
        for(k=3;k>=0;k=k-1) cmd(6,0,reply[8*k+:8]);
        launch(1);
        check(oe,0,"SPI target before select");
        ext[3]=0;
        for(k=31;k>=(abort_frame ? 28 : 0);k=k-1) begin
            // Abort during the first byte. A further rising edge
            // makes CS observable to the firmware before sampling.
            if(abort_frame && k==28) ext[3]=1;
            ext[1]=request[k];
            half_period=20+($unsigned($random(seed))%21);
            ticks(half_period);
            if(!abort_frame || k>28) check(oe,4,"SPI target drives only MISO");
            ext[0]=1;
            observed[k]=bus[2];
            ticks(half_period);
            ext[0]=0;
        end
        ticks(20);
        ext=255;
        check(oe,0,"SPI target releases MISO");
        cmd(8,0,0);
        check(result[3:0],abort_frame ? 2 : 4,"SPI target status");
        if(!abort_frame) begin
            check(observed[31:16],reply[31:16],"SPI target MISO high half");
            check(observed[15:0],reply[15:0],"SPI target MISO low half");
            for(k=3;k>=0;k=k-1) begin
                cmd(7,0,0);
                check(result,request[8*k+:8],"SPI target MOSI order");
            end
            cmd(8,0,0);
            check(result[3:0],0,"SPI target drained");
        end
    end
endtask

task automatic interface_test;
    begin
        pin_walk();
        ps2(8'h00,6000,0);
        ps2(8'h01,4800,0);
        ps2(8'hd3,3600,0);
        ps2(8'ha5,4000,0);
        ps2(8'h5a,4000,11'h001); // invalid start
        ps2(8'h07,4000,11'h200); // bad odd parity
        ps2(8'h66,4000,11'h200); // bad even parity
        ps2(8'h3c,4000,11'h400); // invalid stop
        repeat(3) spi_target(0);
        spi_target(1);
    end
endtask
