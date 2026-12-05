`timescale 1ps/1ps
module tb_memory_port #(parameter integer FABRIC_HALF_PERIOD_PS=3000);
  bit clk=0, ramclk=0, ckphase=0, sample_clk=0, rst_n=0;
  always #(FABRIC_HALF_PERIOD_PS) clk=!clk;
  always #12000 ramclk=!ramclk;
  initial begin #7625;forever #12000 ckphase=!ckphase;end
  initial begin #18500;forever #12000 sample_clk=!sample_clk;end
  wire [7:0] dq;
  wire rwds, ck, cs_n, reset_n, ready, fault, ack;
  bit req=0, we=0;
  logic [24:0] addr;
  logic [15:0] wdata;
  wire [15:0] rdata;
  jmr_hyperram_sram #(.BIST_LAST(25'd56)) dut(.clk,.ramclk,.ckphase,.sample_clk,.rst_n,
      .req,.we,.addr,.wdata,.rdata,.ack,.ready,.fault,.HRAM_CK(ck),.HR_RESET_N(reset_n),
      .HR_CS_N(cs_n),.HR_DQ(dq),.HR_RWDS(rwds));
  s80ks5122 memory(.DQ7(dq[7]),.DQ6(dq[6]),.DQ5(dq[5]),.DQ4(dq[4]),
      .DQ3(dq[3]),.DQ2(dq[2]),.DQ1(dq[1]),.DQ0(dq[0]),.RWDS(rwds),
      .CSNeg(cs_n),.CK(ck),.CKn(1'b0),.RESETNeg(reset_n));
  task automatic word_op(input bit wr,input logic [24:0] address,input logic [15:0] value);
    @(negedge clk);
    we=wr; addr=address; wdata=value; req=1;
    do @(negedge clk); while(!ack);
    if (!wr && rdata!==value) $fatal(1,"read at %h returned %h, expected %h",address,rdata,value);
    req=0;
  endtask
  initial begin
    #1000001;rst_n=1;wait(ready);
    for(int i=0;i<65;i++) word_op(1,25'h1000000+i,16'hbd00+i);
    for(int i=0;i<65;i++) word_op(0,25'h1000000+i,16'hbd00+i);
    // Patch only one word of a prefetched line, force a different burst, then
    // read the same line again. Neighbours and the other die retain their data.
    word_op(1,25'h100000d,16'hffee);
    word_op(1,25'h000000d,16'h1357);
    for(int i=0;i<32;i++) word_op(0,25'h1000000+i,i==13 ? 16'hffee : 16'hbd00+i);
    word_op(0,25'h000000d,16'h1357);
    $display("HYPERRAM_PORT_PASS"); $finish;
  end
  always @(posedge fault) $fatal(1,"HyperRAM fault");
  initial begin #999000000; $fatal(1,"CPU memory port timeout");end
endmodule
