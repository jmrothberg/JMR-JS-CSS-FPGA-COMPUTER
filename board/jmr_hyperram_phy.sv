// The 41.67 MHz Rev C launch and capture clocks share a PLL. Sample DQ and
// RWDS together. Each valid high/low RWDS pair contributes one burst word.
module jmr_hyperram_phy(
    input wire clk, ckphase, sample_clk, rst_n,
    input wire active, drive_dq, drive_mask, clear_rx,
    input wire [15:0] tx_word, input wire [1:0] tx_mask,
    output logic [511:0] rx_data, output logic [5:0] rx_count,
    output wire delay_ready, HRAM_CK,
    inout wire [7:0] HR_DQ, inout wire HR_RWDS
);
    logic enable_ck, dq_z, mask_z;
    always_ff @(posedge clk) begin
        enable_ck <= rst_n && active;
        dq_z <= !rst_n || !drive_dq;
        mask_z <= !rst_n || !drive_mask;
    end
    ODDRE1 ck(.C(ckphase),.D1(enable_ck),.D2(1'b0),.Q(HRAM_CK),.SR(!rst_n));
    wire [8:0] rising, falling;
    wire [8:0] hi = {tx_mask[1],tx_word[15:8]};
    wire [8:0] lo = {tx_mask[0],tx_word[7:0]};
    for(genvar k=0;k<9;k++) begin : lane
        wire dq_out, dq_in;
        ODDRE1 tx(.C(clk),.D1(hi[k]),.D2(lo[k]),.Q(dq_out),.SR(1'b0));
        if(k==8) begin
            IOBUF pad(.I(dq_out),.O(dq_in),.T(mask_z),.IO(HR_RWDS));
        end else begin
            IOBUF pad(.I(dq_out),.O(dq_in),.T(dq_z),.IO(HR_DQ[k]));
        end
        IDDRE1 #(.DDR_CLK_EDGE("OPPOSITE_EDGE"),.IS_CB_INVERTED(1'b1))
            rx(.C(sample_clk),.CB(sample_clk),.D(dq_in),.Q1(rising[k]),.Q2(falling[k]),.R(1'b0));
    end
    wire sample_reset_n;
    ku5p_reset_sync sample_release(sample_clk,rst_n,sample_reset_n);
    always_ff @(posedge sample_clk) begin
        if(!sample_reset_n || clear_rx) rx_count<=0;
        else if(rising[8] && !falling[8] && rx_count<32) begin
            rx_data[rx_count[4:0]*16+:16] <= {rising[7:0],falling[7:0]};
            rx_count <= rx_count+1'b1;
        end
    end
    assign delay_ready=rst_n;
endmodule
