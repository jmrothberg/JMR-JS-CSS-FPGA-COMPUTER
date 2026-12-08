// Optional Canvas span renderer. Addresses are validated in device space.
// RGB blending happens before selecting the nearest title-palette entry.
// Reuse exact RGB results across spans. On a miss, search eight palette
// entries per clock with the same lowest-index tie break as the scalar path.
module jmr_media_span(
    input logic clk,rst_n,req,abort_draw,
    input logic [4:0] op,input logic [31:0] a,b,c,
    input logic pal_we,input logic [7:0] pal_addr,input logic [23:0] pal_rgb,
    input logic clip,input logic [9:0] x0,y0,x1,y1,
    output logic busy,reply,output logic [31:0] result,
    output logic fb_we,fb_read,output logic [18:0] fb_addr,
    output logic [7:0] fb_color,input logic fb_ack,input logic [7:0] fb_old,
    output logic mem_req,output logic [24:0] mem_addr,input logic mem_ack,input logic [15:0] mem_value,
    input logic frame_tick,output logic signed [10:0] pcm_mix,output logic pcm_toggle
);
    typedef enum logic [4:0] {IDLE,DECODE,ROWBASE,PIXEL,TEX_MUL,TEX_ADDR,TEX_READ,
        TEX_WAIT,INK,READ_FB,OLD_RGB,MULTIPLY,BLEND,CACHE_TEST,PAL_ADDR,PAL_DIFF,
        CACHE_TAG,PAL_SCAN,WRITE_PIXEL,NEXT_PIXEL,FINISH,LOOKUP,GRADIENT,GRAD_ALPHA} stage_t;
    stage_t state;
    logic [4:0] command;
    logic [31:0] arg, val, extra, color;
    logic [9:0] x,y;
    logic [10:0] left;
    logic [31:0] config_word[0:8];
    logic signed [31:0] u,v;
    logic [31:0] tex_row,tex_byte;
    logic [7:0] src_index,alpha;
    logic signed [31:0] gradient_pos;
    wire [7:0] grad_index=gradient_pos < 0 ? 8'd0 : (gradient_pos >= 32'sh00ff0000 ? 8'd255 : gradient_pos[23:16]);
    logic [31:0] ramp[256],ramp_q;
    logic [16:0] grad_alpha;
    always_ff @(posedge clk) begin
        if(state==DECODE && command==26 && arg<256) ramp[arg[7:0]]<=val;
        ramp_q<=ramp[grad_index];
    end
    logic [23:0] desired,source_rgb;
    logic [16:0] mix_prod[3];
    logic cache_valid;
    logic [23:0] cache_rgb;
    logic [7:0] cache_index;
    logic [18:0] address;
    logic [7:0] pal_read_address;
    logic [23:0] pal_q;
    (* ram_style="block" *) logic [23:0] palette[256];
    initial begin
        for(int i=0;i<256;i++) palette[i]=0;
        palette[1]=24'hffffff;palette[2]=24'hff0000;palette[3]=24'h00ff00;palette[4]=24'h0000ff;
    end
    always_ff @(posedge clk) begin
        if(pal_we)palette[pal_addr]<=pal_rgb;
        pal_q<=palette[pal_read_address];
    end
    logic [3:0] playing;
    logic [16:0] samples_left;
    logic [1:0] composite; // 0 source-over, 1 lighter, 2 destination-out
    wire dispatch=(state==DECODE);
    wire upload=dispatch && command==17 && arg<65536;
    wire rate=dispatch && command==18 && arg<4 && val>0 && val<262144 && extra<=65536;
    wire play=dispatch && command==19 && arg<4 && val<65536 && extra<=65536-val;
    jmr_pcm_clips pcm(.clk,.rst_n,.clear(abort_draw),.frame_tick,
        .upload,.configure_rate(rate),.play,.address(upload?arg[15:0]:val[15:0]),
        .sample_byte(val[7:0]),.voice(arg[1:0]),.length(extra[16:0]),.rate_step(val[17:0]),
        .playing,.samples_left,.mix(pcm_mix),.sample_toggle(pcm_toggle));
    wire visible=!clip || (x>=x0 && x<x1 && y>=y0 && y<y1);
    wire textured=command==23;
    wire indexed_color=textured || command==24;
    // Full tags prevent hash collisions from changing any pixel. A palette
    // write restarts the scrub. While it runs, misses use the exact search.
    wire [9:0] color_key = desired[9:0] ^ desired[19:10] ^ {desired[23:20],desired[23:20],2'b00};
    (* ram_style="block" *) logic [32:0] color_cache [0:1023];
    logic [32:0] match_q;
    logic [10:0] scrub;
    logic [5:0] group_no;
    logic [17:0] best,group_min;
    wire [17:0] winner = group_min < best ? group_min : best;
    always_ff @(posedge clk) begin
        match_q<=color_cache[color_key];
        if(!rst_n || pal_we) scrub<=0;
        else if(!scrub[10])begin
            color_cache[scrub[9:0]]<=0;
            scrub<=scrub+1'b1;
        end else if(state==PAL_SCAN && group_no==37 && req && !abort_draw)
            color_cache[color_key]<={1'b1,desired,winner[7:0]};
    end

    // Register each step so palette distance and reduction stay off the
    // framebuffer handshake path. Rank by (Manhattan distance, index).
    function automatic logic [7:0] gap(input logic [7:0] lhs,rhs);
        gap=lhs>=rhs ? lhs-rhs : rhs-lhs;
    endfunction
    logic [17:0] scores[8],pairs[4],quads[2];
    for(genvar lane=0;lane<8;lane++)begin : colors
        (* ram_style="distributed" *) logic [23:0] bank[0:31];
        logic [23:0] rgb;
        logic [7:0] dr,dg,db;
        logic [4:0] row_q,row_d;
        initial begin
            for(int i=0;i<32;i++)bank[i]=0;
            case(lane)
                1:bank[0]=24'hffffff;
                2:bank[0]=24'hff0000;
                3:bank[0]=24'h00ff00;
                4:bank[0]=24'h0000ff;
                default:bank[0]=0;
            endcase
        end
        always_ff @(posedge clk)begin
            if(pal_we && pal_addr[2:0]==3'(lane))bank[pal_addr[7:3]]<=pal_rgb;
            if(state==PAL_SCAN)begin
                rgb<=bank[group_no[4:0]];row_q<=group_no[4:0];row_d<=row_q;
                dr<=gap(desired[23:16],rgb[23:16]);
                dg<=gap(desired[15:8],rgb[15:8]);
                db<=gap(desired[7:0],rgb[7:0]);
                scores[lane]<={10'(dr)+10'(dg)+10'(db),row_d,3'(lane)};
            end
        end
    end
    always_ff @(posedge clk) if(state==PAL_SCAN)begin
        for(int i=0;i<4;i++)pairs[i]<=scores[2*i]<scores[2*i+1]?scores[2*i]:scores[2*i+1];
        for(int i=0;i<2;i++)quads[i]<=pairs[2*i]<pairs[2*i+1]?pairs[2*i]:pairs[2*i+1];
        group_min<=quads[0]<quads[1]?quads[0]:quads[1];
    end
    assign fb_addr=address;
    assign reply=state==FINISH;
    always_ff @(posedge clk) begin
        fb_we<=0;
        if(!rst_n) begin
            state<=IDLE;composite<=0;busy<=0;mem_req<=0;fb_read<=0;cache_valid<=0;result<=0;
            for(int i=0;i<9;i++) config_word[i]<=0;
        end else begin
            if(pal_we) cache_valid<=0;
            if(abort_draw) composite<=0;
            if((!req || abort_draw) && state!=IDLE && state!=FINISH && !mem_req) begin
                state<=FINISH;fb_read<=0;result<=32'hffffffff;
            end else case(state)
                IDLE: if(req) begin command<=op;arg<=a;val<=b;extra<=c;busy<=1;state<=DECODE;end
                DECODE: begin
                    result<=32'hffffffff; state<=FINISH;
                    case(command)
                        16: result<=32'h4d454431;
                        17: if(upload)result<=1;
                        18: if(rate)result<=1;
                        19: if(play)result<=1;
                        20: if(arg<9)begin config_word[arg[3:0]]<=val;result<=1;end
                            else if(arg==9 && val<3)begin composite<=val[1:0];result<=1;end
                        21,23,24,27: if(arg[15:0]<800 && arg[31:16]<600 && val<=800-{16'b0,arg[15:0]}) begin
                            x<=arg[9:0];y<=arg[25:16];left<=val[10:0];
                            gradient_pos<=$signed(extra);color<=extra;alpha<=extra[31:24];src_index<=extra[7:0];
                            u<=$signed(config_word[0]);v<=$signed(config_word[1]);
                            result<=val;
                            if(val!=0 && (command==27 || extra[31:24]!=0))state<=ROWBASE;
                        end
                        22: if(arg<256)begin pal_read_address<=arg[7:0];state<=PAL_ADDR;end
                        26:if(arg<256)result<=1;
                        25:if(val==1 && arg<4)result<={15'd0,samples_left};
                           else if(val==2)result<=32'h4d454432;
                           else result<={28'd0,playing};
                        default: ;
                    endcase
                end
                ROWBASE:begin address<=19'(y)*19'd800+19'(x);state<=PIXEL;end
                PIXEL: if(!visible) state<=NEXT_PIXEL;
                       else if(command==27)state<=GRADIENT;
                       else if(textured)state<=TEX_MUL;
                       else if(indexed_color)begin pal_read_address<=src_index;state<=INK;end
                       else begin source_rgb<=color[23:0];state<=READ_FB;end
                GRADIENT:begin source_rgb<=ramp_q[23:0];grad_alpha<=ramp_q[31:24]*config_word[8][7:0]+17'd128;state<=GRAD_ALPHA;end
                GRAD_ALPHA:begin alpha<=8'((grad_alpha+(grad_alpha>>8))>>8);state<=READ_FB;end
                TEX_MUL:begin
                    tex_row<=32'(v[30:16])*config_word[5][15:0];
                    if(u<0 || v<0 || u[30:16]>=config_word[5] || v[30:16]>=config_word[6])state<=NEXT_PIXEL;
                    else state<=TEX_ADDR;
                end
                TEX_ADDR:begin tex_byte<=config_word[4]+tex_row+32'(u[30:16]);state<=TEX_READ;end
                TEX_READ:if(tex_byte<768 || tex_byte>=16777216)state<=NEXT_PIXEL;
                    else begin mem_req<=1;mem_addr<={2'b01,tex_byte[23:1]};state<=TEX_WAIT;end
                TEX_WAIT:if(mem_ack)begin
                    logic [7:0] texel;
                    texel=tex_byte[0]?mem_value[15:8]:mem_value[7:0];
                    mem_req<=0;src_index<=texel;pal_read_address<=texel;
                    state<=texel==0?NEXT_PIXEL:INK;
                end
                INK:if(alpha==255 && composite==0)begin fb_color<=src_index;state<=WRITE_PIXEL;end
                    else state<=LOOKUP;
                LOOKUP:begin source_rgb<=pal_q;state<=READ_FB;end
                READ_FB:if(!alpha)state<=NEXT_PIXEL;
                    else if(alpha==255 && composite==0)begin desired<=source_rgb;state<=CACHE_TEST;end
                    else if(!fb_read)fb_read<=1;
                    else if(fb_ack)begin fb_read<=0;pal_read_address<=fb_old;state<=OLD_RGB;end
                OLD_RGB: state<=MULTIPLY;
                MULTIPLY:begin
                    for(int i=0;i<3;i++) begin
                        mix_prod[i] <= source_rgb[i*8+:8]*(composite==2 ? 8'd0 : alpha)
                            + pal_q[i*8+:8]*(composite==1 ? 8'd255 : 8'd255-alpha)+17'd128;
                    end
                    state<=BLEND;
                end
                BLEND:begin
                    for(int i=0;i<3;i++)desired[i*8+:8]<=mix_prod[i]>=17'd65153 ?
                        8'd255 : 8'((mix_prod[i]+(mix_prod[i]>>8))>>8);
                    state<=CACHE_TEST;
                end
                CACHE_TEST: if(cache_valid && cache_rgb==desired)begin fb_color<=cache_index;state<=WRITE_PIXEL;end
                    else state<=CACHE_TAG;
                CACHE_TAG: if(scrub[10] && match_q[32] && match_q[31:8]==desired)begin
                    cache_valid<=1;cache_rgb<=desired;cache_index<=match_q[7:0];
                    fb_color<=match_q[7:0];state<=WRITE_PIXEL;
                end else begin group_no<=0;best<='1;state<=PAL_SCAN;end
                PAL_ADDR:state<=PAL_DIFF;
                PAL_DIFF:begin result<={8'd0,pal_q};state<=FINISH;end
                PAL_SCAN:begin
                    // Groups 0 through 31 arrive after six pipeline stages.
                    group_no<=group_no+1'b1;
                    if(group_no>=6)best<=winner;
                    if(group_no==37)begin
                        cache_valid<=1;cache_rgb<=desired;cache_index<=winner[7:0];
                        fb_color<=winner[7:0];state<=WRITE_PIXEL;
                    end
                end
                WRITE_PIXEL:begin fb_we<=1;state<=NEXT_PIXEL;end
                NEXT_PIXEL:if(left<=1)state<=FINISH;
                    else begin left<=left-1'b1;x<=x+1'b1;address<=address+1'b1;
                        gradient_pos<=gradient_pos+$signed(config_word[7]);u<=u+$signed(config_word[2]);v<=v+$signed(config_word[3]);state<=PIXEL;end
                FINISH:if(!req)begin state<=IDLE;busy<=0;end
                default:state<=IDLE;
            endcase
        end
    end
endmodule
