// Both shifts down, release one, then verify the remaining shift still applies.
module tb_game_keys;
    logic clk=0, rst_n=0, strobe=0;
    logic [7:0] scancode, ascii, kev_code;
    logic ascii_strobe, kev_down, kev_stb;
    always #5 clk = ~clk;
    jmr_c3_set2_decode decoder(.*);
    task automatic send(input logic [7:0] code);
        scancode=code; strobe=1;
        @(negedge clk); strobe=0;
    endtask
    initial begin
        repeat(2) @(negedge clk);
        rst_n=1;
        send(8'h12);
        if(!kev_stb || !kev_down || kev_code!=16) $fatal(1,"Left Shift make");
        send(8'h59);
        if(!kev_stb || !kev_down || kev_code!=16) $fatal(1,"Right Shift make");
        send(8'hf0); send(8'h12);
        if(!kev_stb || kev_down || kev_code!=16) $fatal(1,"Left Shift break");
        send(8'h1c);
        if(!ascii_strobe || ascii!="A" || kev_code!=65) $fatal(1,"Right Shift lost");
        send(8'hf0); send(8'h59); send(8'h1c);
        if(!ascii_strobe || ascii!="a") $fatal(1,"Right Shift stuck");
        send(8'he0); send(8'h27);
        if(!kev_stb || !kev_down || kev_code!=91) $fatal(1,"Right Meta make");
        send(8'he0); send(8'hf0); send(8'h27);
        if(!kev_stb || kev_down || kev_code!=91) $fatal(1,"Right Meta break");
        $display("PASS modifier make, break and simultaneous Shift keys");
        $finish;
    end
endmodule
