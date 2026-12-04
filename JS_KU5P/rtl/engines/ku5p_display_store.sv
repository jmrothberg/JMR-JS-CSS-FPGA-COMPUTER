// 60,000 rows x four little-endian pixel pairs. Two independent synchronous
// ports on the fabric clock. Each pair uses two physical 9-bit write lanes.
module ku5p_display_store (
    input logic clk, rst_n,
    input logic write_valid,
    input logic [17:0] write_address,
    input logic [15:0] write_pixels,
    input logic read_request,
    input logic [17:0] read_address,
    output logic [15:0] read_pixels,
    output logic read_ack
);
    (* ram_style = "ultra" *) logic [71:0] pixels [0:59999];
    logic [71:0] read_row;
    logic [1:0] read_lane;
    for (genvar lane=0; lane<4; lane++) begin
        always_ff @(posedge clk)
            if (write_valid && write_address[1:0] == 2'(lane))
                pixels[write_address[17:2]][18*lane+:18] <=
                    {1'b0,write_pixels[15:8],1'b0,write_pixels[7:0]};
    end
    always_ff @(posedge clk) begin
        read_ack <= rst_n && read_request && !read_ack;
        if (read_request && !read_ack) begin
            read_row <= pixels[read_address[17:2]];
            read_lane <= read_address[1:0];
        end
    end
    wire [17:0] pair = read_row[18*read_lane+:18];
    assign read_pixels = {pair[16:9],pair[7:0]};
endmodule
