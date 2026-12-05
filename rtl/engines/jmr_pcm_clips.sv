// Four independently restartable signed 8-bit PCM voices. The single read port
// serves each voice between I2S frames. The JS CPU only loads or starts clips.
module jmr_pcm_clips(
    input logic clk, rst_n, clear, frame_tick,
    input logic upload, configure_rate, play,
    input logic [15:0] address, input logic [7:0] sample_byte,
    input logic [1:0] voice, input logic [16:0] length,
    input logic [17:0] rate_step,
    output logic [3:0] playing,
    output logic signed [10:0] mix, output logic sample_toggle
);
    (* ram_style="block" *) logic [7:0] samples [0:65535];
    logic [15:0] cursor[4], fraction[4];
    logic [17:0] step[4];
    logic [16:0] remaining[4];
    logic [1:0] lane;
    logic [1:0] state;
    logic [7:0] fetched;
    logic signed [10:0] sum;
    wire [18:0] next_phase = {3'd0,fraction[lane]} + {1'b0,step[lane]};
    wire [2:0] advance = next_phase[18:16];
    wire signed [10:0] addend = playing[lane] ? 11'($signed(fetched)) : 11'sd0;
    always_ff @(posedge clk) begin
        if(upload) samples[address] <= sample_byte;
        fetched <= samples[cursor[lane]];
    end
    always_ff @(posedge clk) begin
        if(!rst_n) begin
            playing<=0; state<=0; mix<=0; sample_toggle<=0; lane<=0; sum<=0;
            for(int i=0;i<4;i++) begin step[i]<=18'd65536;cursor[i]<=0;remaining[i]<=0;fraction[i]<=0;end
        end else begin
            if(configure_rate) step[voice]<=rate_step;
            case(state)
                0: if(frame_tick) begin lane<=0;sum<=0;state<=1;end
                1: state<=2; // synchronous sample read
                2: begin
                    sum<=sum+addend;
                    if(playing[lane]) begin
                        fraction[lane]<=next_phase[15:0];
                        cursor[lane]<=cursor[lane]+16'(advance);
                        if(remaining[lane]<=17'(advance)) playing[lane]<=0;
                        else remaining[lane]<=remaining[lane]-17'(advance);
                    end
                    if(lane==3) begin mix<=sum+addend;sample_toggle<=!sample_toggle;state<=0;end
                    else begin lane<=lane+1'b1;state<=1;end
                end
                default: state<=0;
            endcase
            if(play) begin
                cursor[voice]<=address;remaining[voice]<=length;fraction[voice]<=0;
                playing[voice]<=length!=0;
            end
            if(clear) playing<=0;
        end
    end
endmodule
