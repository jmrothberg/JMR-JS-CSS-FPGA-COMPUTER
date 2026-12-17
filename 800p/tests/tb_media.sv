module tb_media;
    logic clk=0,rst_n=0,req=0,abort_draw=0,pal_we=0,clip=1,frame_tick=0;
    always #5 clk=!clk;
    logic [4:0] op;
    logic [31:0] a,b,c,result;
    logic [7:0] pal_addr,fb_color,fb_old;
    logic [23:0] pal_rgb;
    logic busy,reply,fb_we,fb_read,fb_ack=0,mem_req,mem_ack=0,pcm_toggle;
    logic signed [10:0] pcm_mix;
    logic [18:0] fb_addr;
    logic [24:0] mem_addr;
    logic [15:0] mem_value;
    logic [7:0] surface[480000];
    jmr_media_span dut(.*,.x0(10'd0),.x1(10'd800),.y0(10'd22),.y1(10'd600));
    logic mclk=0,snd_tgl=0,snd_ack,bclk,lrclk,dac_sdata;
    always #13 mclk=!mclk;
    jmr_psg audio_out(.mclk,.rst_n,.enable(1'b1),.mute(1'b0),.pcm_mix,.pcm_toggle,
        .snd_tgl,.snd_ack,.snd_ch(2'd0),.snd_freq(16'd0),.snd_vol(4'd1),
        .snd_frames(8'd5),.snd_slide(8'd0),.bclk,.lrclk,.dac_sdata);
    task automatic check_slot(input integer expected);
        logic signed [23:0] word;
        repeat(2) @(posedge bclk);
        for(int i=23;i>=0;i--)begin @(posedge bclk);word[i]=dac_sdata;end
        if($signed(word)!=expected)$fatal(1,"I2S word %d wanted %d",word,expected);
    endtask
    always_ff @(posedge clk)begin
        fb_old<=surface[fb_addr];fb_ack<=fb_read && !fb_we;
        if(fb_we)surface[fb_addr]<=fb_color;
        mem_ack<=mem_req && !mem_ack;
        mem_value<=16'h0200;
    end
    task automatic cmd(input int code,x,v,k);
        @(negedge clk);op=5'(code);a=x;b=v;c=k;req=1;
        while(!reply)@(negedge clk);
        if(result==32'hffffffff)$fatal(1,"rejected op %d",code);
        req=0;repeat(2)@(negedge clk);
    endtask
    task automatic set_color(input logic [7:0] index,input logic [23:0] rgb);
        @(negedge clk);pal_we=1;pal_addr=index;pal_rgb=rgb;
        @(negedge clk);pal_we=0;
    endtask
    task automatic check_color(input logic [23:0] rgb,input logic [7:0] expected);
        cmd(21,(26<<16)+10,1,{8'hff,rgb});
        if(surface[20810]!==expected)$fatal(1,"RGB %h returned %d, expected %d",rgb,surface[20810],expected);
    endtask
    task automatic sample(input integer expected);
        frame_tick=1;@(negedge clk);frame_tick=0;repeat(12)@(negedge clk);
        if($signed(pcm_mix)!=expected)$fatal(1,"mix %d wanted %d",pcm_mix,expected);
    endtask
    initial begin
        repeat(3)@(negedge clk);rst_n=1;
        pal_we=1;pal_addr=5;pal_rgb=24'h800080;@(negedge clk);pal_we=0;
        cmd(24,(22<<16)+12,3,32'hff000004);
        cmd(21,(22<<16)+12,2,32'h80ff0000);
        if(surface[17612]!=5 || surface[17613]!=5 || surface[17614]!=4)$fatal(1,"alpha blend");
        cmd(24,(21<<16)+12,2,32'hff000003);
        if(surface[16812]!=0)$fatal(1,"menu clip");
        cmd(26,0,32'hffff0000,0);cmd(26,1,32'hff00ff00,0);
        cmd(20,7,65536,0);cmd(20,8,255,0);cmd(27,(24<<16)+2,2,0);
        if(surface[19202]!=2 || surface[19203]!=3)$fatal(1,"gradient ramp");
        cmd(20,0,0,0);cmd(20,1,0,0);cmd(20,2,65536,0);cmd(20,3,0,0);
        cmd(20,4,768,0);cmd(20,5,2,0);cmd(20,6,1,0);
        cmd(23,(25<<16)+71,2,32'hff000000);
        if(surface[20071]!=0 || surface[20072]!=2)$fatal(1,"texture");
        cmd(20,9,1,0);
        cmd(24,(24<<16)+2,1,32'hff000002);
        if(surface[19202]!=2)$fatal(1,"lighter saturation");
        cmd(20,9,2,0);
        cmd(24,(24<<16)+2,1,32'hff000004);
        if(surface[19202]!=0)$fatal(1,"destination-out");
        cmd(20,9,0,0);
        // Search the last bank and verify that equal distances choose
        // the lower palette index even across different pipeline groups.
        set_color(255,24'h345678);set_color(9,24'h34567a);
        check_color(24'h345678,255);
        check_color(24'h345679,9);
        set_color(10,24'h345279); // same cache address as 345678
        repeat(1026)@(negedge clk);
        check_color(24'h345678,255);check_color(24'h345279,10);
        check_color(24'h345678,255);check_color(24'h00ff00,3);
        check_color(24'h345678,255);
        // A palette upload must invalidate both the last pixel and the RAM.
        set_color(255,24'h101010);
        check_color(24'h345678,9);
        set_color(8,24'h34567a);
        check_color(24'h34567a,8);
        // Touch all lanes and pipeline groups after a complete palette reload.
        for(int i=0;i<256;i++)set_color(8'(i),{8'(i),8'(255-i),8'(i^85)});
        for(int i=0;i<256;i++)check_color({8'(i),8'(255-i),8'(i^85)},8'(i));
        cmd(17,0,10,0);cmd(17,1,8'hfc,0);cmd(17,2,30,0);
        cmd(18,0,65536,3);cmd(19,0,1,2);
        sample(-4);cmd(25,0,1,0);if(result!=1)$fatal(1,"position");
        sample(30);sample(10);sample(-4);sample(30);
        cmd(18,0,65536,0);
        cmd(19,0,0,2);cmd(19,1,2,1);sample(40);sample(-4);sample(0);
        cmd(19,0,0,2);sample(10);cmd(19,0,0,2);sample(10);
        cmd(19,0,0,0);sample(0);
        cmd(19,0,0,1);sample(10);repeat(3)@(posedge lrclk);
        check_slot(5120);@(negedge lrclk);check_slot(5120);
        snd_tgl=1;wait(snd_ack);repeat(3)@(posedge lrclk);
        check_slot(-3072);@(negedge lrclk);check_slot(-3072);
        $display("PASS signed PCM and PSG mix serialized on both I2S channels");
        $display("PASS native span, palette alpha, gradient, sprite transparency, menu clip, overlapping signed PCM, restart and stop");$finish;
    end
endmodule
