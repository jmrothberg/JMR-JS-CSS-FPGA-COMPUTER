module tb_display;
    bit clk=0, rst_n=0, we=0, swap=0, refresh=0, req=0;
    always #1 clk=~clk;
    logic [18:0] wa, copy_addr;
    logic [17:0] word_out, read_addr;
    logic [7:0] value, dump;
    logic [15:0] pair, read_pixels;
    logic [1874:0] dirty;
    logic dirty_clear,busy,write_valid,ack;
    jmr_mini_fb draw(.wr_clk(clk),.rst_n,.we,.address_we(we),.waddr(wa),
        .wdata(value),.dirty_clear,.dirty_blocks(dirty),.copy_raddr(copy_addr),
        .copy_rdata(pair),.dump_raddr(19'b0),.dump_rdata(dump));
    jmr_fb_present present(.clk,.rst_n,.swap,.refresh_all(refresh),
        .dirty_blocks(dirty),.dirty_clear,.busy,.copy_raddr(copy_addr),
        .write_valid,.write_address(word_out));
    ku5p_display_store front(.clk,.rst_n,.write_valid,.write_address(word_out),
        .write_pixels(pair),.read_request(req),.read_address(read_addr),.read_pixels,.read_ack(ack));
    function automatic byte pattern(int i);
        return 8'(i*31+(i>>8)+3);
    endfunction
    task automatic tick; @(negedge clk); endtask
    task automatic frame(int expected_writes);
        int cycles=0, writes=0;
        swap=1; tick(); swap=0;
        do begin
            if(write_valid) writes++;
            tick(); cycles++;
            if(cycles>250000) $fatal(1,"presentation timed out");
        end while(busy);
        if(writes!=expected_writes) $fatal(1,"wrote %d pairs, expected %d",writes,expected_writes);
        $display("present pairs=%d cycles=%d",writes,cycles);
    endtask
    initial begin
        tick();tick();rst_n=1;we=1;
        for(int i=0;i<480000;i++) begin wa=19'(i);value=pattern(i);tick();end
        we=0;frame(240000);frame(0);
        req=1;
        for(int i=0;i<240000;i++) begin
            read_addr=18'(i);
            do tick(); while(!ack);
            if(read_pixels!=={pattern(2*i+1),pattern(2*i)})
                $fatal(1,"front word %d = %h",i,read_pixels);
        end
        req=0; we=1; wa=479999; value=8'h59;tick();we=0;frame(128);
        read_addr=239999;req=1;do tick();while(!ack);
        if(read_pixels!=={8'h59,pattern(479998)}) $fatal(1,"last pixel lost");
        $display("PASS 800x600 full image, clean frame, final dirty block");
        $finish;
    end
endmodule
