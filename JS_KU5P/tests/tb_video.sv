module tb_video;
    bit pixel_clk=0, rst_n=0;
    always #1 pixel_clk=!pixel_clk;
    logic de,hs,vs;
    logic [9:0] x,y;
    jmr_text_hdmi_scanout scan(.pixel_clk,.mouse_clk(pixel_clk),.rst_n,
        .vram_rdata(8'h20),.cursor_cell(10'd0),.game_mode(1'b1),.fb_rdata(8'd0),
        .pal_rgb(24'h123456),.vid_pVDE(de),.vid_pHSync(hs),.vid_pVSync(vs),
        .fb_x(x),.fb_y(y));
    initial begin
        int index, sx, sy;
        repeat(4) @(negedge pixel_clk);
        rst_n=1;
        wait(scan.pixel_reset_n); @(negedge pixel_clk);
        for(int n=0;n<1056*628*2;n++) begin
            @(negedge pixel_clk);
            if(n>=2) begin
                index=(n-2)%(1056*628);
                sx=index%1056;
                sy=index/1056;
                if(de!==(sx<800 && sy<600) ||
                   hs!==(sx>=840 && sx<968) || vs!==(sy>=601 && sy<605))
                    $fatal(1,"misaligned RGB enable/sync at %d,%d",sx,sy);
            end
        end
        $display("PASS 800x600 beam, positive sync, aligned active and blanking intervals");
        $finish;
    end
endmodule
