// Optional Canvas span renderer. Addresses are validated in device space.
// RGB blending happens before selecting the nearest title-palette entry.
// Cache the previous blend; solid spans and flat backgrounds reuse it.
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
        PAL_SCORE,PAL_MIN,WRITE_PIXEL,NEXT_PIXEL,FINISH,LOOKUP,GRADIENT,GRAD_ALPHA} stage_t;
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
    logic [7:0] search_index,best_index;
    logic [9:0] distance_q,best_distance;
    logic [7:0] delta[3];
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
    wire [7:0] diff_r=desired[23:16]>=pal_q[23:16]?desired[23:16]-pal_q[23:16]:pal_q[23:16]-desired[23:16];
    wire [7:0] diff_g=desired[15:8]>=pal_q[15:8]?desired[15:8]-pal_q[15:8]:pal_q[15:8]-desired[15:8];
    wire [7:0] diff_b=desired[7:0]>=pal_q[7:0]?desired[7:0]-pal_q[7:0]:pal_q[7:0]-desired[7:0];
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
                TEX_READ:if(tex_byte<768 || tex_byte>=6860800)state<=NEXT_PIXEL;
                    else begin mem_req<=1;mem_addr<={3'd0,tex_byte[22:1]};state<=TEX_WAIT;end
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
                    else begin search_index<=0;best_distance<=1023;pal_read_address<=0;state<=PAL_ADDR;end
                PAL_ADDR:state<=PAL_DIFF;
                PAL_DIFF:if(command==22)begin result<={8'd0,pal_q};state<=FINISH;end
                    else begin delta[0]<=diff_r;delta[1]<=diff_g;delta[2]<=diff_b;state<=PAL_SCORE;end
                PAL_SCORE:begin distance_q<=10'(delta[0])+10'(delta[1])+10'(delta[2]);state<=PAL_MIN;end
                PAL_MIN:begin
                    if(distance_q<best_distance)begin best_index<=search_index;best_distance<=distance_q;end
                    if(search_index==255 || distance_q==0)begin
                        cache_valid<=1;cache_rgb<=desired;
                        cache_index<=distance_q<best_distance?search_index:best_index;
                        fb_color<=distance_q<best_distance?search_index:best_index;state<=WRITE_PIXEL;
                    end else begin search_index<=search_index+1'b1;pal_read_address<=search_index+1'b1;state<=PAL_ADDR;end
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
