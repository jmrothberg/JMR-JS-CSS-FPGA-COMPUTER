module tb_slot_cache #(parameter integer WIDTH=80,OFFSET=2);
    localparam integer BITS=WIDTH*(1<<OFFSET);
    bit clk=0,rst_n=0,vm_ce=0,we=0,ack=0;
    always #1 clk=~clk;
    logic [17:0] ra,wa;
    logic [WIDTH-1:0] wd,rd;
    logic stall,req,wr;
    logic [24:0] addr;
    logic [511:0] data,result;
    logic [BITS-1:0] mem[0:65535];
    logic [WIDTH-1:0] gold[0:262143];
    int delay_count,reads,writes;
    jmr_slot_cache #(.AW(18),.INDEX(WIDTH==80 ? 6 : 10),.DEPTH(WIDTH==80 ? 64 : 1024),.WIDTH(WIDTH),.OFFSET(OFFSET),.BASE(25'h480000)) dut(.*);
    always @(posedge clk) begin
        ack<=0;
        if(req && !ack) begin
            if(addr<25'h480000 || addr>=25'h480000+(25'd32<<(18-OFFSET)) || |addr[4:0]) $fatal(1,"address %h",addr);
            if(delay_count==37) begin
                if(wr) begin
                    mem[(addr-25'h480000)>>5]<=data[BITS-1:0];
                    writes<=writes+1;
                end else begin
                    result<={{(512-BITS){1'b0}},mem[(addr-25'h480000)>>5]};
                    reads<=reads+1;
                end
                ack<=1;
                delay_count<=0;
            end else delay_count<=delay_count+1;
        end
    end
    task automatic op(input logic [17:0] r,w,input bit change,input logic [WIDTH-1:0] value,input bit hot);
        int cycles;
        cycles=0;ra=r;wa=w;we=change;wd=value;vm_ce=1;
        @(negedge clk);vm_ce=0;
        if(hot && stall) $fatal(1,"cache hit stalled");
        while(stall) begin
            @(negedge clk);
            cycles++;
            if(cycles>200) $fatal(1,"timeout");
        end
        @(negedge clk);
        if(rd!==gold[r]) $fatal(1,"read %h expected %h got %h",r,gold[r],rd);
        if(change) gold[w]=value;
    endtask
    // Force array hash collisions and wrap the small object FIFO repeatedly.
    function automatic logic [17:0] collision_address();
        logic [17:0] upper, row, lane;
        upper=18'($urandom) >> (10+OFFSET);
        row=(upper<<10) | (((upper ^ (upper<<2)) ^ 18'($urandom & 15)) & 18'h3ff);
        lane=18'($urandom) & ((18'd1 << OFFSET)-1'b1);
        return (row<<OFFSET) | lane;
    endfunction
    initial begin
        repeat(4) @(negedge clk);rst_n=1;
        op(0,0,1,WIDTH'(80'habcdef00112233445566),0);
        op(0,1,1,WIDTH'(16'hff11),1);
        op(1,1,1,WIDTH'(8'h33),1);
        if(reads!=0 || writes!=0) $fatal(1,"unnecessary cold transfer");
        op(0,((WIDTH==80 ? 18'h822 : 18'h405)<<OFFSET),1,WIDTH'(8'h88),0);
        op(((WIDTH==80 ? 18'h822 : 18'h405)<<OFFSET),0,0,0,1);
        op(1,0,0,0,0);
        op(18'h3ffff,18'h3ffff,1,WIDTH'(16'h5555),0);
        for(int i=0;i<3000;i++) begin
            logic [17:0] r,w;
            r=collision_address();
            w=i%3==0 ? collision_address() : r;
            op(r,w,bit'($urandom),WIDTH'({16'($urandom),$urandom,$urandom}),0);
        end
        if(reads<100 || writes<100) $fatal(1,"insufficient evictions");
        $display("PASS slot cache, read-first collisions, backpressure, high bits, %0d fills and %0d dirty evictions",reads,writes);
        $finish;
    end
endmodule
