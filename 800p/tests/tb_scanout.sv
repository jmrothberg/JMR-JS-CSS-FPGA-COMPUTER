`timescale 1ns/1ps
module tb_scanout #(parameter integer HALF_PERIOD_PS=3000, parameter integer STALL=410);
    bit clk=0, pixel_clk=0, rst_n=0, write_valid=0;
    always #(HALF_PERIOD_PS*1ps) clk=~clk;
    always #12.5 pixel_clk=~pixel_clk;
    logic [17:0] addr;
    logic [15:0] pair,read_pixels;
    logic ack,req;
    logic [24:0] read_addr;
    logic [9:0] x,y;
    logic [7:0] pixel;
    `include "tests/front_memory.svh"
    a200t_display_store front(.scan_req,.send_req,.scan_ack,.send_ack,.scan_addr,.send_addr,.result,.send_data,.clk,.rst_n,.write_valid,.write_address(addr),
        .write_pixels(pair),.read_request(req),.read_address(read_addr[17:0]),.read_pixels,.read_ack(ack));
    jmr_fb_scanout #(.FB_SRAM_BASE(0)) scan(.clk,.rst_n,.sram_req(req),
        .sram_addr(read_addr),.sram_rdata(read_pixels),.sram_ack(ack),
        .game_viewport(1'b0),.pixel_clk,.fb_x(x),.fb_y(y),.fb_rdata(pixel));
    function automatic byte pattern(int i); return 8'(i*17+(i>>8)); endfunction
    initial begin
        repeat(4)@(negedge clk);
        rst_n=1; write_valid=1;
        for(int i=0;i<240000;i++)begin addr=18'(i);pair={pattern(i*2+1),pattern(i*2)};@(negedge clk); if (send_req) begin write_valid=0; while(send_req) @(negedge clk); write_valid=1; end end
        write_valid=0;
        for(int row=0;row<628*2;row++) begin
            for(int col=0;col<1056;col++)begin
                x=10'(col); y=10'(row%628); @(posedge pixel_clk); #1;
                if(row>=628 && y<600 && col<800 && pixel!==pattern(int'(y)*800+col))
                    $fatal(1,"scanout pixel (%d,%d) is %h",col,y,pixel);
                @(negedge pixel_clk);
            end
        end
        $display("PASS all 480000 scanout pixels with 40 MHz pixel, %0d ps fabric period, %0d-cycle read stalls", HALF_PERIOD_PS*2, STALL);
        $finish;
    end
endmodule
