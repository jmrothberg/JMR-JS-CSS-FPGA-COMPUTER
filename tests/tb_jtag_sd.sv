// Exercise the USER1 transport with TAP-state strobes and a mode-0 SPI slave.
module BSCANE2 #(parameter JTAG_CHAIN=1)(output wire TCK,CAPTURE,SHIFT,UPDATE,SEL,TDI,
    input wire TDO,output wire DRCK,RESET,RUNTEST,TMS);
    assign {TCK,CAPTURE,SHIFT,UPDATE,SEL,TDI} =
        {tb_jtag_sd.tck,tb_jtag_sd.capture,tb_jtag_sd.shift,
         tb_jtag_sd.update,tb_jtag_sd.sel,tb_jtag_sd.tdi};
    assign {DRCK,RESET,RUNTEST,TMS}=0;
endmodule
module BUFG(input wire I,output wire O); assign O=I; endmodule

module tb_jtag_sd;
    bit clk=0,tck=0,reset_n=0,can_acquire=0,capture=0,shift=0,update=0,sel=1,tdi=0;
    always #3 clk=~clk;
    wire owned,mosi,sck,cs_n;
    reg [255:0] slave_tx,slave_rx;
    integer edges=0;
    jmr_jtag_sd dut(.core_clk(clk),.board_reset_n(reset_n),.can_acquire(can_acquire),
        .owned(owned),.miso(slave_tx[255]),.mosi(mosi),.sck(sck),.cs_n(cs_n));
    always @(posedge sck) begin slave_rx={slave_rx[254:0],mosi};edges++; end
    always @(negedge sck) slave_tx={slave_tx[254:0],1'b1};

    task pulse(); #12;tck=1;#12;tck=0; endtask
    logic [287:0] reply;
    task scan(input byte op,input byte count,input logic [255:0] payload);
        logic [287:0] packet;
        packet={16'h4b35,count,op,payload};
        capture=1;pulse();capture=0;shift=1;
        for(int i=0;i<288;i++)begin tdi=packet[i];reply[i]=dut.scan[0];pulse();end
        shift=0;update=1;pulse();update=0;pulse();
        if(reply[287:264]!=24'h4b3501) $fatal(1,"USER1 signature");
    endtask
    localparam [255:0] payload=256'hfefa03112233445566778899aabbccddeeffed5c53fe43440012123466661111;
    initial begin
        #60;reset_n=1;
        scan(1,0,0);repeat(4)pulse();if(owned)$fatal(1,"acquired during active app");
        can_acquire=1;repeat(4)pulse();if(!owned)$fatal(1,"grant");
        scan(3,0,0);if(cs_n)$fatal(1,"card select");
        slave_tx=~payload;scan(5,32,payload);repeat(512)pulse();scan(0,0,0);
        if(edges!=256 || slave_rx!=payload || reply[255:0]!=~payload || reply[263:256]!=6)
            $fatal(1,"SPI exchange or ownership");
        scan(4,0,0);scan(2,0,0);repeat(4)pulse();
        if(owned || !cs_n || sck)$fatal(1,"card release");
        $display("PASS USER1 signature, guarded ownership, 32-byte SPI exchange and release");
        $finish;
    end
endmodule
