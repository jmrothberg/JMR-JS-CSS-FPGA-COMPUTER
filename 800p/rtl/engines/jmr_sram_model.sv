// Behavioral 64 MiB external memory — 32M x 16.
// FPGA-SIM implementation of the jmr_sram_port: simple synchronous
// req/ack at core clock. The board swaps this for a MIG DDR3 bridge and
// custom boards for their memory controller — nothing above the port changes.
// Port contract (docs/ARCHITECTURE.md):
//   addr[24:0]  16-bit word address (32M words = 64 MiB)
//   wdata[15:0] / rdata[15:0]
//   we, req     — hold req until ack (1 cycle later); drop on ack
module jmr_sram_model (
    input logic dma_req,dma_we,
    input logic [24:0] dma_addr,
    input logic [511:0] dma_wdata,
    output logic dma_ack,
    output logic [511:0] dma_result,
    input  logic        clk,
    input  logic        rst_n,
    input  logic        req,
    input  logic        we,
    input  logic [24:0] addr,
    input  logic [15:0] wdata,
    output logic [15:0] rdata,
    output logic        ack
);
    // 32M x 16 — Verilator allocates this on the host; never synthesized
    // for the board (the DDR3 bridge replaces it behind the same port).
    logic [15:0] mem [0:33554431] /*verilator public_flat_rw*/;

    // Optional cycle budget for the physical 50 MHz line transfer. The
    // legacy 16-bit port stays behavioral, so this isolates new DMA costs.
    integer wait_count;
    integer dma_latency=0;
`ifdef VERILATOR
    initial void'($value$plusargs("dma_latency=%d",dma_latency));
`endif
    wire complete=rst_n && dma_req && !dma_ack && wait_count==dma_latency;
    always_ff @(posedge clk) begin
        dma_ack<=complete;
        if(!rst_n || !dma_req || dma_ack || complete) wait_count<=0;
        else wait_count<=wait_count+1;
        if(complete)
            for(integer i=0;i<32;i++) begin
                if(dma_we) mem[dma_addr+i]<=dma_wdata[i*16+:16];
                dma_result[i*16+:16]<=mem[dma_addr+i];
            end
        if (!rst_n) begin
            ack   <= 1'b0;
            rdata <= 16'h0;
        end else begin
            ack <= 1'b0;
            if (req && !ack) begin
                if (we) mem[addr] <= wdata;
                rdata <= mem[addr];
                ack <= 1'b1;
            end
        end
    end
endmodule
