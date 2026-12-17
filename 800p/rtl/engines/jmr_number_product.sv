// Finite, nonzero JavaScript Number multiply. OP_MUL resolves specials.
// Four enabled clocks from operand capture to the complete 106-bit product.
// The VM can stall in any phase, including between completion and writeback.
module jmr_number_product (
    input logic clk, rst_n, advance, start,
    input logic [63:0] a, b,
    output logic busy,
    output logic [63:0] result
);
    logic [3:0] phase;
    assign busy = |phase;
    logic sign_q;
    logic [52:0] ma, mb;
    logic [10:0] ea, eb;
    // Each unsigned 18 x 14 partial product fits a single DSP48E1.
    (* use_dsp = "yes" *) logic [31:0] part [0:3][0:2];
    logic [66:0] row [0:3];
    logic [80:0] pair_sum [0:1];
    logic [105:0] product;
    wire [53:0] x = {1'b0,ma};
    wire [55:0] y = {3'b0,mb};

    function automatic logic [5:0] top_bit(input logic [52:0] m);
        top_bit = 0;
        for (int i=0; i<53; i++)
            if (m[i]) top_bit = 6'(i);
    endfunction

    // If operand top bits are i and j, the product's top is i+j or
    // i+j+1. Prepare the lower case during multiplication. A single
    // extra bit in the final window identifies the higher case.
    logic [6:0] top_sum, shift;
    logic [11:0] exp_sum, base_exp;
    logic [106:0] discarded;
    wire [12:0] scaled = {1'b0,exp_sum} + 13'(top_sum);
    wire [11:0] denorm_shift = 12'd1076 - exp_sum;

    always_ff @(posedge clk) begin
        if (!rst_n) phase <= 0;
        else if (advance) begin
            phase <= {phase[2:0],start};
            if (start) begin
                sign_q <= a[63] ^ b[63];
                ea <= a[62:52];
                eb <= b[62:52];
                ma <= {|a[62:52],a[51:0]};
                mb <= {|b[62:52],b[51:0]};
            end
            if (phase[0]) begin
                for (int i=0; i<4; i++)
                    for (int j=0; j<3; j++)
                        part[i][j] <= x[18*j+:18] * y[14*i+:14];
                top_sum <= 7'(top_bit(ma)) + 7'(top_bit(mb));
                exp_sum <= (ea==0 ? 12'd1 : {1'b0,ea}) +
                           (eb==0 ? 12'd1 : {1'b0,eb});
            end
            if (phase[1]) begin
                for (int i=0; i<4; i++)
                    row[i] <= 67'(part[i][0]) + (67'(part[i][1]) << 18)
                            + (67'(part[i][2]) << 36);
                // Each significand has weight 2^(effective exponent - 1075).
                // Use minimum exponent 1 for subnormals. A shift of 107
                // leaves only sticky bits, even for the largest product.
                if (scaled < 13'd1128) begin
                    base_exp <= 12'd1;
                    shift <= denorm_shift > 107 ? 7'd107 : denorm_shift[6:0];
                end else begin
                    base_exp <= scaled[11:0] - 12'd1127;
                    shift <= top_sum - 7'd52;
                end
            end
            if (phase[2]) begin
                for (int i=0; i<2; i++)
                    pair_sum[i] <= 81'(row[2*i]) + (81'(row[2*i+1]) << 14);
                discarded <= ~({107{1'b1}} << shift);
            end
            if (phase[3])
                product <= 106'(pair_sum[0]) + (106'(pair_sum[1]) << 28);
        end
    end

    // window[0] is the guard bit for the lower case. For the higher
    // case it contributes to sticky instead. Round once, ties to even.
    wire [106:0] extended_product = {product,1'b0};
    wire [54:0] window = 55'(extended_product >> shift);
    wire high = window[54];
    wire [52:0] mantissa = high ? window[54:2] : window[53:1];
    wire guard_bit = high ? window[1] : window[0];
    wire sticky = |(extended_product & discarded) || (high && window[0]);
    wire [53:0] rounded = {1'b0,mantissa} + 54'(guard_bit && (sticky || mantissa[0]));
    wire [11:0] exponent = base_exp + 12'(high) + 12'(rounded[53]);
    always_comb begin
        if (exponent >= 12'd2047) result = {sign_q,11'h7ff,52'd0};
        else if (!rounded[53] && !rounded[52]) result = {sign_q,11'd0,rounded[51:0]};
        else result = {sign_q,exponent[10:0],rounded[51:0]};
    end
endmodule
