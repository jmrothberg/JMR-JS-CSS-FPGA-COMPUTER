// This design has no SD, keyboard, video, or JS dependencies.
module recovery_top(input wire SYS_CLK, UART_RX, FLASH_DIN,
    output wire UART_TX, FLASH_MOSI, FLASH_CS_N, STAT0, STAT1, STAT2);
    wire eos, sck, boot;
    wire [23:0] addr;
    (* ASYNC_REG="TRUE" *) logic [7:0] startup_pipe=0;
    always @(posedge SYS_CLK) startup_pipe<={startup_pipe[6:0],eos};
    wire rst_n=startup_pipe[7];
    STARTUPE2 startup(.CLK(1'b0),.GSR(1'b0),.GTS(1'b0),.KEYCLEARB(1'b1),
        .PACK(1'b0),.USRCCLKO(sck),.USRCCLKTS(1'b0),.USRDONEO(1'b1),
        .USRDONETS(1'b1),.EOS(eos),.CFGCLK(),.CFGMCLK(),.PREQ());
    wire valid, busy, strobe;
    wire [7:0] rx,tx;
    uart_simple #(.CLK_HZ(25000000),.BAUD(1000000)) serial (
        .clk(SYS_CLK),.rst_n,.rx(UART_RX),.tx(UART_TX),.wr_en(strobe),
        .wr_data(tx),.tx_busy(busy),.rx_ready(valid),.rx_pop(valid),.rx_data(rx));
    loader controller(.clk(SYS_CLK),.reset_n(rst_n),.miso(FLASH_DIN),
        .rx_valid(valid),.tx_busy(busy),.rx,.cs_n(FLASH_CS_N),.sck,
        .mosi(FLASH_MOSI),.tx_strobe(strobe),.tx,.boot,.boot_addr(addr),
        .active_valid(STAT0),.writing(STAT1),.error(STAT2));
    // UG470 IPROG. Reverse the bits in each byte, preserving word order.
    logic [3:0] step=0;
    logic [31:0] word;
    always @(posedge SYS_CLK) if(boot && step!=12) step<=step+1'b1;
    always_comb case(step)
        0,1:word=32'hffffffff;
        2:word=32'haa995566;
        4:word=32'h30020001;
        5:word={8'b0,addr};
        6:word=32'h30008001;
        7:word=32'h0000000f;
        default:word=32'h20000000;
    endcase
    wire [31:0] reversed;
    for(genvar i=0;i<32;i=i+1) assign reversed[i]=word[i^7];
    ICAPE2 #(.ICAP_WIDTH("X32"),.DEVICE_ID(32'h03636093)) icap(
        .CLK(SYS_CLK),.CSIB(!boot || step==12),.RDWRB(1'b0),.I(reversed),.O());
endmodule
