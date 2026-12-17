// One local and three external 64-pixel stripes per 256 pixels. While
// consuming a stripe, fetch its successor into a second line register.
// Each side holds one outstanding transaction until its own completion.
module a200t_display_store (
    input logic clk, rst_n, write_valid,
    input logic [17:0] write_address,
    input logic [15:0] write_pixels,
    input logic read_request,
    input logic [17:0] read_address,
    output logic [15:0] read_pixels,
    output logic read_ack,
    output logic scan_req, send_req,
    output logic [24:0] scan_addr,send_addr,
    output logic [511:0] send_data,
    input logic scan_ack,send_ack,
    input logic [511:0] result
);
    localparam logic [24:0] BASE=25'h700000;
    wire [15:0] wi={write_address[17:7],write_address[4:0]};
    wire [15:0] ri={read_address[17:7],read_address[4:0]};
    wire ext_read=|read_address[6:5];
    wire ext_write=|write_address[6:5];
    (* ram_style="block" *) logic [15:0] pixels[0:59999] /*verilator public_flat_rd*/;
    logic [15:0] local_q, ext_q;
    logic [511:0] line_q, lookahead;
    logic [12:0] line_tag, look_tag;
    logic valid, look_valid, external_q;
    wire [12:0] stripe=read_address[17:5];
    wire [12:0] successor=stripe+(&stripe[1:0] ? 13'd2 : 13'd1);
    wire cached=valid && stripe==line_tag;
    wire prefetched=look_valid && stripe==look_tag;
    assign read_pixels=external_q ? ext_q : local_q;
    // Only the tag and valid flag need reset. Keep the reset tree off
    // the 512-bit transfer between the two line registers.
    always_ff @(posedge clk) begin
        if (scan_ack) lookahead<=result;
        if (read_request && !read_ack && ext_read && !cached &&
            !scan_req && !(send_ack && send_addr[17:5]==stripe) && prefetched)
            line_q<=lookahead;
    end
    always_ff @(posedge clk) begin
        if(write_valid && !ext_write)
            pixels[wi]<=write_pixels;
        // The consumer samples only on read_ack. Keep the RAM read
        // independent of the scan request and its long enable route.
        local_q<=pixels[ri];
        if(write_valid && ext_write)
            send_data[write_address[4:0]*16+:16]<=write_pixels;
        if(!rst_n) begin
            scan_req<=0;
            send_req<=0;
            valid<=0;look_valid<=0;
            read_ack<=0;
        end else begin
            read_ack<=0;
            if(write_valid && ext_write && &write_address[4:0]) begin
                send_addr<=(BASE | {7'b0,write_address[17:5],5'b0});
                send_req<=1;
            end
            if(send_ack) begin
                send_req<=0;
                if(send_addr[17:5]==line_tag) valid<=0;
                if(send_addr[17:5]==look_tag) look_valid<=0;
            end
            if(scan_ack) begin
                look_tag<=scan_addr[17:5];
                look_valid<=1;
                scan_req<=0;
            end
            if(read_request && !read_ack) begin
                external_q<=ext_read;
                if(!ext_read || cached) begin
                    read_ack<=1;
                    ext_q<=line_q[read_address[4:0]*16+:16];
                end else if(!scan_req && !(send_ack && send_addr[17:5]==stripe)) begin
                    if(prefetched) begin
                        line_tag<=look_tag;
                        valid<=1;
                        look_valid<=0;
                        if(successor<7500) begin
                            scan_addr<=BASE | {7'b0,successor,5'b0};
                            scan_req<=1;
                        end
                    end else begin
                        scan_addr<=BASE | {7'b0,stripe,5'b0};
                        scan_req<=1;
                    end
                end
            end
        end
    end
endmodule
