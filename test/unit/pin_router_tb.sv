`timescale 1ns/1ps
module pin_router_tb;
    reg reset, locked, miso;
    reg [14:0] mask0, mask1, driven0, driven1, value0, value1;
    reg [7:0] od0, od1;
    wire [7:0] uio_out, uio_oe, uo_out;
    pin_router dut (.*);
    integer pin, owner, pattern, cases=0;
    reg [14:0] bitmask;
    reg [7:0] expected_oe, expected_out, expected_uo;
    reg request, level, drain;
    initial begin
        // Isolate one lane. The other core actively requests the opposite
        // level and opposite drive mode even though it has no permission.
        for(pin=0;pin<15;pin=pin+1)
            for(owner=0;owner<3;owner=owner+1)
                for(pattern=0;pattern<64;pattern=pattern+1) begin
                    {reset,locked,miso,request,level,drain}=pattern[5:0];
                    bitmask=15'b1<<pin;
                    mask0=owner==1 ? bitmask : 0;
                    mask1=owner==2 ? bitmask : 0;
                    driven0=owner==1 && !request ? 0 : '1;
                    driven1=owner==2 && !request ? 0 : '1;
                    value0={15{owner==1 ? level : !level}};
                    value1={15{owner==2 ? level : !level}};
                    od0={8{owner==1 ? drain : !drain}};
                    od1={8{owner==2 ? drain : !drain}};
                    expected_oe=0; expected_out=0; expected_uo=0;
                    expected_uo[0]=!reset && miso;
                    if(locked && owner!=0 && request) begin
                        if(pin<8) begin
                            // Reset gates OE immediately. Pad data is don't-care then.
                            expected_oe[pin]=!reset && !(drain && level);
                            expected_out[pin]=level && !drain;
                        end else expected_uo[pin-7]=!reset && level;
                    end
                    #1;
                    if({uio_oe,uio_out,uo_out}!=={expected_oe,expected_out,expected_uo})
                        $fatal(1,"pin=%d owner=%d pattern=%b got %h expected %h",
                               pin,owner,pattern[5:0],{uio_oe,uio_out,uo_out},
                               {expected_oe,expected_out,expected_uo});
                    cases=cases+1;
                end
        $display("PASS pin_router cases=%0d",cases);
        $finish;
    end
endmodule
