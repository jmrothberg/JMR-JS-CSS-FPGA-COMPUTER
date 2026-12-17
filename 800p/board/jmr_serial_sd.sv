// C3 console, 115200 8N1. Normal output is the existing S<hex>: text
// mirror. Input remains CH9350 keyboard/mouse packets until the host sends
// a maintenance key at a safe Finder boundary. JTAG is independent.
module jmr_serial_sd #(
    parameter integer CLK_HZ=166666667, BAUD=115200,
    parameter integer TIMEOUT=CLK_HZ*10
)(
    input wire clk,rst_n,rx,can_acquire,miso,
    input wire [7:0] dump_data,
    output logic [9:0] dump_addr,
    output wire tx,
    output logic owned,cs_n,sck,
    output wire mosi
);
    wire [7:0] in_byte;
    wire received,tx_busy;
    logic send;
    logic [7:0] out_byte;
    uart_simple #(.CLK_HZ(CLK_HZ),.BAUD(BAUD)) serial(
        .clk,.rst_n,.rx,.tx,.wr_en(send),.wr_data(out_byte),.tx_busy,
        .rx_ready(received),.rx_pop(received),.rx_data(in_byte));

    logic [55:0] history;
    logic [30:0] idle;
    logic [6:0] column;
    logic [7:0] count,shift;
    logic [3:0] bits;
    localparam integer HALF=(CLK_HZ+799999)/800000;
    logic [$clog2(HALF+1)-1:0] divider;
    logic [7:0] reply;
    logic pending;
    assign mosi=bits==0 || shift[7];
    wire acquire=received && {history,in_byte}==64'hf54a4d52384638fd;
    wire expired=idle==TIMEOUT-1;
    // Replies are issued after the last falling SPI edge. A pending byte
    // absorbs the small UART clock difference within a 32-byte packet.
    always_ff @(posedge clk) begin
        send<=0;
        if(!rst_n) begin
            history<=0;idle<=0;owned<=0;cs_n<=1;sck<=0;
            count<=0;bits<=0;pending<=0;column<=0;dump_addr<=0;
        end else begin
            if(pending && !tx_busy) begin
                send<=1;out_byte<=reply;pending<=0;
            end
            if(!owned) begin
                idle<=0;
                if(received) history<={history[47:0],in_byte};
                if(acquire && can_acquire) begin
                    owned<=1;reply<=8'ha8;pending<=1;history<=0;
                    column<=0;dump_addr<=0;
                end else if(!tx_busy && !pending) begin
                    send<=1;
                    column<=column==67 ? 0 : column+1'b1;
                    case(column)
                        0:out_byte<="S";
                        1:out_byte<=dump_addr[9:6]>9 ? 8'd55+dump_addr[9:6] : 8'd48+dump_addr[9:6];
                        2:out_byte<=":";
                        67:out_byte<=10;
                        default:begin
                            out_byte<=dump_data>=32 && dump_data<127 ? dump_data : 8'd32;
                            dump_addr<=dump_addr+1'b1;
                        end
                    endcase
                end
            end else if(expired) begin
                owned<=0;cs_n<=1;sck<=0;count<=0;bits<=0;pending<=0;
            end else begin
                idle<=received ? 0 : idle+1'b1;
                if(received && count==0) begin
                    if(in_byte>=8'h80 && in_byte<=8'h9f) count<={3'b0,in_byte[4:0]}+1'b1;
                    else begin
                        pending<=1;reply<=8'h80 | in_byte;
                        case(in_byte)
                            2:begin owned<=0;cs_n<=1;end
                            3:cs_n<=0;
                            4:cs_n<=1;
                            default:reply<=8'hff;
                        endcase
                    end
                end else if(received && bits==0) begin
                    shift<=in_byte;bits<=8;divider<=HALF-1;
                    count<=count-1'b1;
                end else if(bits!=0) begin
                    if(divider!=0) divider<=divider-1'b1;
                    else begin
                        divider<=HALF-1;
                        sck<=!sck;
                        if(sck) begin
                            shift<={shift[6:0],miso};
                            bits<=bits-1'b1;
                            if(bits==1) begin reply<={shift[6:0],miso};pending<=1;end
                        end
                    end
                end
            end
        end
    end
endmodule
