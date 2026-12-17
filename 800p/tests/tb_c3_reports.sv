module tb_c3_reports;
    bit clk=0,reset=1,rx=1,key_ready=0;
    always #1 clk=~clk;
    wire key_valid,fault,mouse_valid;
    wire [9:0] key_event;
    wire [24:0] mouse;
    wire signed [7:0] wheel;
    jmr_c3_reports #(.CLK_HZ(1152000)) dut(.*);
    task automatic send(input logic [7:0] b);
        rx=0;repeat(10) @(negedge clk);
        for(int i=0;i<8;i++) begin
            rx=b[i];repeat(10) @(negedge clk);
        end
        rx=1;repeat(10) @(negedge clk);
    endtask
    task automatic report(input logic [63:0] data);
        send('h57);send('hab);send(1);
        for(int i=0;i<8;i++)send(data[i*8+:8]);
    endtask
    int events=0;
    logic [9:0] expected [0:7];
    always @(posedge clk) if(key_valid && key_ready) begin
        if(events>=8 || key_event!==expected[events]) $fatal(1,"event %d was %h",events,key_event);
        events++;
    end
    initial begin
        expected[0]='h212;expected[1]='h21c;expected[2]='h375;
        expected[3]='h01c;expected[4]='h175;expected[5]='h012;
        expected[6]='h232;expected[7]='h032;
        repeat(4) @(negedge clk);reset=0;
        report(64'h0000000452040002); // left shift, A twice, up
        wait(key_valid); repeat(64) @(negedge clk);
        if(!key_valid || key_event!==expected[0]) $fatal(1,"event lost while stalled");
        key_ready=1;
        report(64'h0000000000010000); // rollover leaves held keys intact
        report(64'h0000000000050000); // release non-modifiers, modifier, then B
        report(0);
        repeat(8000) @(negedge clk);
        if(events!=8 || !fault) $fatal(1,"incomplete key sequence or missed rollover");
        $display("PASS C3 report order, modifiers, rollover, duplicate keys, up arrow, backpressure");
        $finish;
    end
    initial begin repeat(20000) @(negedge clk);$fatal(1,"UART timeout");end
endmodule
