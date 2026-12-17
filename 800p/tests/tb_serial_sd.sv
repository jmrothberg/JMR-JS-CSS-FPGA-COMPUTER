module tb_serial_sd;
    bit clk=0,rst_n=0,rx=1,can_acquire=0;
    wire tx,owned,cs_n,mosi,sck;
    wire [9:0] dump_addr;
    localparam integer PERIOD=100;
    always #1 clk=~clk;
    jmr_serial_sd #(.CLK_HZ(11520000),.TIMEOUT(9000)) dut(
        .clk,.rst_n,.rx,.tx,.can_acquire,.miso(mosi),.dump_data(8'h41),
        .dump_addr,.owned,.cs_n,.sck,.mosi);
    byte queue[$];
    initial forever begin
        byte q;
        @(negedge tx);repeat(PERIOD+PERIOD/2) @(posedge clk);
        for(int i=0;i<8;i++) begin
            q[i]=tx;
            repeat(PERIOD) @(posedge clk);
        end
        if(!tx) $fatal(1,"UART framing");
        queue.push_back(q);
    end
    task automatic put(input byte v);
        rx=0;repeat(PERIOD) @(negedge clk);
        for(int i=0;i<8;i++) begin rx=v[i];repeat(PERIOD) @(negedge clk);end
        rx=1;repeat(PERIOD) @(negedge clk);
    endtask
    task automatic check_byte(input byte v);
        byte got;
        while(queue.size()==0) @(negedge clk);
        got=queue.pop_front();
        if(got!==v) $fatal(1,"expected %h, got %h",v,got);
    endtask
    task automatic unlock;
        put('hf5);put("J");put("M");put("R");put("8");put("F");put("8");put('hfd);
    endtask
    initial begin
        repeat(10) @(negedge clk);rst_n=1;
        check_byte("S");check_byte("0");check_byte(":");check_byte("A");
        unlock();
        if(owned) $fatal(1,"acquired while busy");
        can_acquire=1;unlock();
        repeat(2400) @(negedge clk);
        if(!owned || queue.pop_back()!=8'ha8) $fatal(1,"handshake");
        queue.delete();
        put(3);check_byte('h83);
        if(cs_n) $fatal(1,"not selected");
        for(int i=0;i<16;i++) begin
            put('h9f);
            for(int k=0;k<32;k++) put(8'(k*13+i));
        end
        for(int i=0;i<16;i++)
            for(int k=0;k<32;k++) check_byte(8'(k*13+i));
        put(4);check_byte('h84);
        put(2);check_byte('h82);
        if(owned || !cs_n || sck) $fatal(1,"release");
        unlock();repeat(9500) @(negedge clk);
        if(owned || !cs_n || sck) $fatal(1,"timeout");
        $display("PASS microUSB console rows, Finder interlock, 512-byte SPI loopback, release and timeout");
        $finish;
    end
    initial begin #3000000; $fatal(1,"watchdog");end
endmodule
