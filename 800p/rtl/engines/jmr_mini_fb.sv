// A200T persistent 800x600 indexed drawing surface.
module jmr_mini_fb (
    input  logic        wr_clk,
    input  logic        rst_n,
    input  logic        we,
    input  logic        address_we, // raw writer owns address even if scissor suppresses write
    input  logic [18:0] waddr,
    input  logic [7:0]  wdata,
    input  logic        dirty_clear,
    output logic dirty_block,
    input logic dirty_consume,
    // present-copy read port (core clk, sequential)
    input  logic [18:0] copy_raddr,
    output logic [15:0] copy_rdata,
    // tether/IMGD dump port (core clk) — shares Port A with writes
    input  logic [18:0] dump_raddr,
    output logic [7:0]  dump_rdata
);
    localparam int BANKS = 118;
    localparam int GROUPS = (BANKS + 2) / 3;
    wire [18:0] a0 = address_we ? waddr : dump_raddr;
    logic [BANKS-1:0] select_a, select_b;
    wire [7:0] data_a[0:GROUPS*3-1];
    wire [15:0] data_b[0:GROUPS*3-1];
    for (genvar bank=0; bank<GROUPS*3; bank++) begin: g_bank
        if (bank < BANKS) begin: ram
            (* ram_style="block" *) logic [15:0] mem[0:2047] /*verilator public_flat_rd*/;
            logic [15:0] qa, qb;
            logic odd;
            always_ff @(posedge wr_clk) begin
                if (we && waddr[18:12]==7'(bank) && waddr < 19'd480000)
                    begin
                        if (a0[0]) mem[a0[11:1]][15:8] <= wdata;
                        else mem[a0[11:1]][7:0] <= wdata;
                    end
                qa <= mem[a0[11:1]];
                odd <= a0[0];
                qb <= mem[copy_raddr[11:1]];
                select_a[bank] <= a0[18:12]==7'(bank);
                select_b[bank] <= copy_raddr[18:12]==7'(bank);
            end
            assign data_a[bank] = (odd ? qa[15:8] : qa[7:0]) & {8{select_a[bank]}};
            assign data_b[bank] = qb & {16{select_b[bank]}};
        end else begin
            assign data_a[bank] = 0;
            assign data_b[bank] = 0;
        end
    end
    wire [7:0] a_first[0:GROUPS-1];
    wire [15:0] b_first[0:GROUPS-1];
    for(genvar g=0; g<GROUPS; g++) begin
        assign a_first[g]=data_a[3*g] | data_a[3*g+1] | data_a[3*g+2];
        assign b_first[g]=data_b[3*g] | data_b[3*g+1] | data_b[3*g+2];
    end
    always_comb begin
        dump_rdata=0;
        copy_rdata=0;
        for(int g=0; g<GROUPS; g++) begin
            dump_rdata |= a_first[g];
            copy_rdata |= b_first[g];
        end
    end
    // Read-first Port A already returns the old byte of a draw write.
    // Pipeline the selected old byte, comparison and 256-byte block mark,
    // updating only when contents changed. No additional framebuffer port or
    // image copy is introduced. The first present always transfers all.
    // Build 96: the old byte is captured after the FIRST mux level (25
    // group registers beside the banks) instead of after the full 75-bank
    // mux: the bank output no longer crosses the chip in one clock. The
    // remaining two OR levels join the byte compare in the next stage, so
    // the mark still lands three clocks after the write (jmr_fb_present
    // waits four).
    // Alternate the active write map and the presenter's snapshot. A
    // mark coincident with the swap goes to the new frame. Each map is
    // completely drained by BLOCK_TEST before it becomes writable again.
    logic writer;
    (* ram_style="distributed" *) logic map0 [0:2047], map1 [0:2047];
    initial for(integer i=0; i<2048; i++) begin map0[i]=0; map1[i]=0; end
    wire [10:0] scan_block=copy_raddr[18:8];
    wire mark_bank=writer ^ dirty_clear;
    assign dirty_block=writer ? map0[scan_block] : map1[scan_block];
    logic dirty_we_q;
    logic [18:0] dirty_addr_q;
    logic [7:0] dirty_data_q;
    logic [7:0] dirty_new_q;
    logic [7:0] dirty_first_q[0:GROUPS-1];
    logic [7:0] dirty_old;
    logic dirty_compare_q;
    logic [10:0] dirty_compare_block_q;
    logic dirty_changed_q;
    logic [10:0] dirty_block_q;
    always_ff @(posedge wr_clk)
        for (int g = 0; g < GROUPS; g++) dirty_first_q[g] <= a_first[g];
    always_comb begin
        dirty_old = 8'd0;
        for (int g = 0; g < GROUPS; g++) dirty_old = dirty_old | dirty_first_q[g];
    end
    always_ff @(posedge wr_clk) begin
        if (!rst_n) begin
            writer <= 0;
            dirty_we_q <= 1'b0;
            dirty_changed_q <= 1'b0;
            dirty_compare_q <= 1'b0;
        end else begin
            dirty_we_q <= we;
            dirty_addr_q <= waddr;
            dirty_data_q <= wdata;
            // Keep bank selection, byte comparison and block decoding in
            // separate stages, each with an ordinary 100 MHz requirement.
            dirty_new_q <= dirty_data_q;
            dirty_compare_q <= dirty_we_q && dirty_addr_q < 19'd480000;
            dirty_compare_block_q <= dirty_addr_q[18:8];
            dirty_changed_q <= dirty_compare_q && dirty_old != dirty_new_q;
            dirty_block_q <= dirty_compare_block_q;
            if (dirty_clear) writer <= ~writer;
        end
    end

    always_ff @(posedge wr_clk) begin
        if (rst_n && (mark_bank ? dirty_consume : dirty_changed_q))
            map0[mark_bank ? scan_block : dirty_block_q] <= !mark_bank;
        if (rst_n && (mark_bank ? dirty_changed_q : dirty_consume))
            map1[mark_bank ? dirty_block_q : scan_block] <= mark_bank;
    end
endmodule
