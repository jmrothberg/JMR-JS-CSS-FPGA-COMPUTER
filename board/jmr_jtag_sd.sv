// USER1 scan register: 32 payload bytes, MSB first on SPI, followed by a
// 32-bit header. The JTAG adapter supplies idle TCKs to finish each transfer.
// No payload bus crosses into the clock domain of the running computer.
module jmr_jtag_sd(
    input wire core_clk, input wire board_reset_n, input wire can_acquire,
    output reg owned = 0, input wire miso, output wire mosi,
    output reg sck = 0, output reg cs_n = 1
);
    wire tck_raw, tck, capture, shift, update, selected, tdi;
    reg [287:0] scan;
    BSCANE2 #(.JTAG_CHAIN(1)) tap(.TCK(tck_raw),.CAPTURE(capture),.SHIFT(shift),
        .UPDATE(update),.SEL(selected),.TDI(tdi),.TDO(scan[0]),
        .DRCK(),.RESET(),.RUNTEST(),.TMS());
    BUFG tap_clock(.I(tck_raw),.O(tck));

    reg request = 0;
    (* ASYNC_REG="TRUE" *) reg [1:0] request_sync = 0, grant_sync = 0;
    always @(posedge core_clk) begin
        request_sync <= {request_sync[0],request};
        if (!board_reset_n || !request_sync[1]) owned <= 0;
        else if (can_acquire) owned <= 1;
    end
    always @(posedge tck) grant_sync <= {grant_sync[0],owned};

    reg [255:0] data;
    reg [8:0] remaining = 0;
    wire [7:0] op = scan[263:256];
    wire [5:0] count = scan[269:264];
    wire busy = |remaining;
    assign mosi = busy ? data[255] : 1'b1;
    always @(posedge tck) begin
        if (selected && capture)
            scan <= {24'h4b3501,5'b0,request,grant_sync[1],busy,data};
        else if (selected && shift)
            scan <= {tdi,scan[287:1]};
        if (busy) begin
            sck <= !sck;
            // Mode 0: sample the stable input at the end of SCK-high.
            if (sck) begin
                data <= {data[254:0],miso};
                remaining <= remaining-1'b1;
            end
        end else if (selected && update && scan[287:272]==16'h4b35) begin
            case (op)
                8'h01: request <= 1;
                8'h02: begin cs_n <= 1; request <= 0; end
                8'h03: if (grant_sync[1]) cs_n <= 0;
                8'h04: cs_n <= 1;
                8'h05: if (grant_sync[1] && count!=0 && count<=32) begin
                    data <= scan[255:0];
                    remaining <= {count,3'b000};
                end
                default: ;
            endcase
        end
    end
endmodule
