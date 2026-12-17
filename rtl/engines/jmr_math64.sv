// Hardware IEEE-754 binary64 transcendental math unit for the KU5P JS CPU.
// Serves Math.sqrt, sin, cos, tan, asin, acos, atan, atan2, exp, log, pow, hypot
// off the single-cycle S_V64_EXEC path using a registered micro-ALU (DSP48E2s,
// zero BRAM/URAM) with full binary64 precision and ES2020 special-case handling.
module jmr_math64 (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,
    input  logic [3:0]  op,
    input  logic [63:0] a,
    input  logic [63:0] b,
    output logic        done,
    output logic [63:0] result
);
    import jmr_value_pkg::*;

    localparam logic [3:0] MATH_SQRT  = 4'd0;
    localparam logic [3:0] MATH_SIN   = 4'd1;
    localparam logic [3:0] MATH_COS   = 4'd2;
    localparam logic [3:0] MATH_TAN   = 4'd3;
    localparam logic [3:0] MATH_ASIN  = 4'd4;
    localparam logic [3:0] MATH_ACOS  = 4'd5;
    localparam logic [3:0] MATH_ATAN  = 4'd6;
    localparam logic [3:0] MATH_ATAN2 = 4'd7;
    localparam logic [3:0] MATH_EXP   = 4'd8;
    localparam logic [3:0] MATH_LOG   = 4'd9;
    localparam logic [3:0] MATH_POW   = 4'd10;
    localparam logic [3:0] MATH_HYPOT = 4'd11;

    localparam logic [63:0] K_POS_ZERO   = 64'h0000000000000000;
    localparam logic [63:0] K_NEG_ZERO   = 64'h8000000000000000;
    localparam logic [63:0] K_POS_INF    = 64'h7ff0000000000000;
    localparam logic [63:0] K_NEG_INF    = 64'hfff0000000000000;
    localparam logic [63:0] K_ONE        = 64'h3ff0000000000000;
    localparam logic [63:0] K_NEG_ONE    = 64'hbff0000000000000;
    localparam logic [63:0] K_TWO        = 64'h4000000000000000;
    localparam logic [63:0] K_HALF       = 64'h3fe0000000000000;
    localparam logic [63:0] K_PI         = 64'h400921fb54442d18;
    localparam logic [63:0] K_PIO2       = 64'h3ff921fb54442d18;
    localparam logic [63:0] K_PIO4       = 64'h3fe921fb54442d18;
    localparam logic [63:0] K_3PIO4      = 64'h4002d97c7f3321d2;
    localparam logic [63:0] K_PIO6       = 64'h3fe0c152382d7365;
    localparam logic [63:0] K_INV_PIO2   = 64'h3fe45f306dc9c883;
    localparam logic [63:0] K_PIO2_HI    = 64'h3ff921fb50000000;
    localparam logic [63:0] K_PIO2_LO    = 64'h3e5110b4611a6263;
    localparam logic [63:0] K_SQRT2      = 64'h3ff6a09e667f3bcd;
    localparam logic [63:0] K_SQRT3      = 64'h3ffbb67ae8584caa;
    localparam logic [63:0] K_ATAN_SPLIT = 64'h3fd126145e9ecd58;
    localparam logic [63:0] K_INV_LN2    = 64'h3ff71547652b82fe;
    localparam logic [63:0] K_LN2_HI     = 64'h3fe62e42f8000000;
    localparam logic [63:0] K_LN2_LO     = 64'h3e4be8e7bcd5e4f2;
    localparam logic [63:0] K_EXP_MAX    = 64'h408633ce8fb9f87d; // ~710.48
    localparam logic [63:0] K_EXP_MIN    = 64'hc0874910d52d3052; // ~-745.13

    localparam logic [63:0] K_SIN1 = 64'hbfc5555555555555;
    localparam logic [63:0] K_SIN2 = 64'h3f81111111111111;
    localparam logic [63:0] K_SIN3 = 64'hbf2a01a01a01a01a;
    localparam logic [63:0] K_SIN4 = 64'h3ec71de3a556c734;
    localparam logic [63:0] K_SIN5 = 64'hbe5ae64567f544e4;
    localparam logic [63:0] K_SIN6 = 64'h3de6124613a86d09;
    localparam logic [63:0] K_SIN7 = 64'hbd6ae7f3e733b81f;

    localparam logic [63:0] K_COS1 = 64'hbfe0000000000000;
    localparam logic [63:0] K_COS2 = 64'h3fa5555555555555;
    localparam logic [63:0] K_COS3 = 64'hbf56c16c16c16c17;
    localparam logic [63:0] K_COS4 = 64'h3efa01a01a01a01a;
    localparam logic [63:0] K_COS5 = 64'hbe927e4fb7789f5c;
    localparam logic [63:0] K_COS6 = 64'h3e21eed8eff8d898;
    localparam logic [63:0] K_COS7 = 64'hbda93974a8c07c9d;

    localparam logic [63:0] K_ATN1 = 64'hbfd5555555555555;
    localparam logic [63:0] K_ATN2 = 64'h3fc999999999999a;
    localparam logic [63:0] K_ATN3 = 64'hbfc2492492492492;
    localparam logic [63:0] K_ATN4 = 64'h3fbc71c71c71c71c;
    localparam logic [63:0] K_ATN5 = 64'hbfb745d1745d1746;
    localparam logic [63:0] K_ATN6 = 64'h3fb3b13b13b13b14;
    localparam logic [63:0] K_ATN7 = 64'hbfb1111111111111;
    localparam logic [63:0] K_ATN8 = 64'h3fae1e1e1e1e1e1e;
    localparam logic [63:0] K_ATN9 = 64'hbfaaf286bca1af28;  // -1/19
    localparam logic [63:0] K_ATN10 = 64'h3fa8618618618618; //  1/21
    localparam logic [63:0] K_ATN11 = 64'hbfa642c8590b2164; // -1/23

    localparam logic [63:0] K_EXP02 = 64'h3fe0000000000000;
    localparam logic [63:0] K_EXP03 = 64'h3fc5555555555555;
    localparam logic [63:0] K_EXP04 = 64'h3fa5555555555555;
    localparam logic [63:0] K_EXP05 = 64'h3f81111111111111;
    localparam logic [63:0] K_EXP06 = 64'h3f56c16c16c16c17;
    localparam logic [63:0] K_EXP07 = 64'h3f2a01a01a01a01a;
    localparam logic [63:0] K_EXP08 = 64'h3efa01a01a01a01a;
    localparam logic [63:0] K_EXP09 = 64'h3ec71de3a556c734;
    localparam logic [63:0] K_EXP10 = 64'h3e927e4fb7789f5c;
    localparam logic [63:0] K_EXP11 = 64'h3e5ae64567f544e4;
    localparam logic [63:0] K_EXP12 = 64'h3e21eed8eff8d898;
    localparam logic [63:0] K_EXP13 = 64'h3de6124613a86d09;

    localparam logic [63:0] K_LOG1 = 64'h3fd5555555555555;
    localparam logic [63:0] K_LOG2 = 64'h3fc999999999999a;
    localparam logic [63:0] K_LOG3 = 64'h3fc2492492492492;
    localparam logic [63:0] K_LOG4 = 64'h3fbc71c71c71c71c;
    localparam logic [63:0] K_LOG5 = 64'h3fb745d1745d1746;
    localparam logic [63:0] K_LOG6 = 64'h3fb3b13b13b13b14;
    localparam logic [63:0] K_LOG7 = 64'h3fb1111111111111;

    // ── IEEE-754 helpers ────────────────────────────────────────────────────
    function automatic logic fp_is_nan(input logic [63:0] v);
        fp_is_nan = (v[62:52] == 11'h7ff) && (v[51:0] != 52'd0);
    endfunction
    function automatic logic fp_is_inf(input logic [63:0] v);
        fp_is_inf = (v[62:52] == 11'h7ff) && (v[51:0] == 52'd0);
    endfunction
    function automatic logic fp_is_zero(input logic [63:0] v);
        fp_is_zero = (v[62:0] == 63'd0);
    endfunction
    function automatic logic [63:0] fp_abs(input logic [63:0] v);
        fp_abs = {1'b0, v[62:0]};
    endfunction
    function automatic logic [63:0] fp_neg(input logic [63:0] v);
        fp_neg = {~v[63], v[62:0]};
    endfunction

    // Round-to-nearest-even packer for normalized 56-bit significand {sig[55:3], g, r, s}
    // where sig[55] is bit 52 (the implicit 1) and unbiased exponent is `uexp`.
    function automatic logic [63:0] fp_pack_rne(
        input logic              sign,
        input logic signed [13:0] uexp,
        input logic [55:0]       sig56
    );
        logic [55:0] s_adj;
        logic [53:0] m_rnd;
        logic signed [13:0] e_adj;
        logic lsb, g, r, s, inc;
        integer shift;
        begin
            if (sig56 == 56'd0) begin
                fp_pack_rne = {sign, 63'd0};
            end else if (uexp > 14'sd1023) begin
                fp_pack_rne = {sign, 11'h7ff, 52'd0};
            end else if (uexp < -14'sd1022) begin
                shift = integer'(-14'sd1022 - uexp);
                if (shift >= 56) begin
                    fp_pack_rne = {sign, 63'd0};
                end else begin
                    s_adj = v64_shr_sticky(sig56, shift);
                    lsb = s_adj[3]; g = s_adj[2]; r = s_adj[1]; s = s_adj[0];
                    inc = g && (r || s || lsb);
                    m_rnd = {1'b0, s_adj[55:3]} + {53'd0, inc};
                    if (m_rnd[52])
                        fp_pack_rne = {sign, 11'd1, m_rnd[51:0]};
                    else
                        fp_pack_rne = {sign, 11'd0, m_rnd[51:0]};
                end
            end else begin
                lsb = sig56[3]; g = sig56[2]; r = sig56[1]; s = sig56[0];
                inc = g && (r || s || lsb);
                m_rnd = {1'b0, sig56[55:3]} + {53'd0, inc};
                e_adj = uexp;
                if (m_rnd[53]) begin
                    m_rnd = m_rnd >> 1;
                    e_adj = e_adj + 14'sd1;
                end
                if (e_adj > 14'sd1023)
                    fp_pack_rne = {sign, 11'h7ff, 52'd0};
                else
                    fp_pack_rne = {sign, 11'(e_adj + 14'sd1023), m_rnd[51:0]};
            end
        end
    endfunction

    // Round finite binary64 `x` (|x| < 2^30) to nearest signed 32-bit integer (ties away from 0).
    function automatic logic signed [31:0] fp_round_s32(input logic [63:0] v);
        logic [10:0] e;
        logic [52:0] m;
        logic [31:0] mag;
        logic half;
        integer sh;
        begin
            e = v[62:52];
            m = {1'b1, v[51:0]};
            if (e < 11'd1022) begin
                mag = 32'd0;
            end else if (e == 11'd1022) begin
                mag = 32'd1;
            end else if (e >= 11'd1053) begin
                mag = 32'h3fffffff;
            end else begin
                sh = integer'(11'd1075 - e);
                mag = 32'(m >> sh);
                half = m[sh - 1];
                if (half) mag = mag + 32'd1;
            end
            fp_round_s32 = v[63] ? -$signed(mag) : $signed(mag);
        end
    endfunction

    // Check if finite binary64 `v` is an exact integer, and whether it is odd.
    function automatic logic [1:0] fp_int_kind(input logic [63:0] v);
        // returns {is_int, is_odd}
        logic [10:0] e;
        logic [51:0] frac_mask;
        logic [52:0] m;
        integer sh;
        begin
            e = v[62:52];
            m = {1'b1, v[51:0]};
            if (fp_is_zero(v))
                fp_int_kind = 2'b10; // 0 is even integer
            else if (e == 11'h7ff)
                fp_int_kind = 2'b00;
            else if (e < 11'd1023)
                fp_int_kind = 2'b00;
            else if (e >= 11'd1075)
                fp_int_kind = 2'b10; // >= 2^52 is always even integer
            else begin
                sh = integer'(11'd1075 - e);
                frac_mask = (52'd1 << sh) - 52'd1;
                if ((v[51:0] & frac_mask) != 52'd0)
                    fp_int_kind = 2'b00;
                else
                    fp_int_kind = {1'b1, m[sh]};
            end
        end
    endfunction

    // Scale a finite normal/subnormal binary64 by 2^k (exact exponent shift, clamps to 0/Inf).
    function automatic logic [63:0] fp_ldexp(
        input logic [63:0]        v,
        input logic signed [31:0] k
    );
        logic [52:0] m;
        logic [5:0]  ns;
        logic signed [31:0] ue;
        logic [55:0] sig56;
        begin
            if (fp_is_nan(v)) fp_ldexp = V64_CANON_NAN;
            else if (fp_is_inf(v) || fp_is_zero(v)) fp_ldexp = v;
            else begin
                m = (v[62:52] == 11'd0) ? {1'b0, v[51:0]} : {1'b1, v[51:0]};
                ns = (v[62:52] == 11'd0) ? v64_norm_shift(m) : 6'd0;
                m = m << ns;
                ue = ((v[62:52] == 11'd0) ? -32'sd1022 - 32'(ns) : 32'(v[62:52]) - 32'sd1023) + k;
                sig56 = {m, 3'd0};
                if (ue > 32'sd1023)
                    fp_ldexp = {v[63], 11'h7ff, 52'd0};
                else if (ue < -32'sd1080)
                    fp_ldexp = {v[63], 63'd0};
                else
                    fp_ldexp = fp_pack_rne(v[63], ue[13:0], sig56);
            end
        end
    endfunction

    // Count leading zeros of 57-bit value (for add/sub normalization).
    function automatic logic [5:0] clz57(input logic [56:0] x);
        logic [63:0] s;
        logic [5:0] c;
        begin
            s = {x, 7'd0};
            c = 6'd0;
            if (s[63:32] == 32'd0) begin c[5] = 1'b1; s = s << 32; end
            if (s[63:48] == 16'd0) begin c[4] = 1'b1; s = s << 16; end
            if (s[63:56] == 8'd0)  begin c[3] = 1'b1; s = s << 8;  end
            if (s[63:60] == 4'd0)  begin c[2] = 1'b1; s = s << 4;  end
            if (s[63:62] == 2'd0)  begin c[1] = 1'b1; s = s << 2;  end
            if (s[63]    == 1'b0)  c[0] = 1'b1;
            clz57 = (x == 57'd0) ? 6'd57 : c;
        end
    endfunction

    // ── Registered IEEE-754 Binary64 Micro-ALU ──────────────────────────────
    typedef enum logic [3:0] {
        ALU_IDLE,
        ALU_ADD1, ALU_ADD2, ALU_ADD3,
        ALU_MUL1, ALU_MUL2, ALU_MUL3,
        ALU_DIV1, ALU_DIV2,
        ALU_SQRT1, ALU_SQRT2
    } alu_st_t;
    localparam logic [1:0] AOP_ADD  = 2'd0;
    localparam logic [1:0] AOP_MUL  = 2'd1;
    localparam logic [1:0] AOP_DIV  = 2'd2;
    localparam logic [1:0] AOP_SQRT = 2'd3;

    alu_st_t     alu_st;
    logic        alu_start;
    logic [1:0]  alu_op;
    logic [63:0] alu_a, alu_b;
    logic        alu_done;
    logic [63:0] alu_res;

    // Shared micro-ALU registers
    logic        a_sa, a_sb, a_res_s, a_sub;
    logic signed [13:0] a_ea, a_eb, a_res_e;
    logic [55:0] a_ma, a_mb;
    logic [56:0] a_sum;
    logic [26:0] m_ah, m_bh;
    logic [25:0] m_al, m_bl;
    logic [53:0] m_hh;
    logic [52:0] m_hl, m_lh;
    logic [51:0] m_ll;
    logic [105:0] m_prod;
    // Division & sqrt bit-serial registers
    logic [55:0] d_rem, d_div, d_quo;
    logic [5:0]  d_cnt;
    logic [109:0] sq_rad;
    logic [56:0]  sq_rem, sq_root;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            alu_st   <= ALU_IDLE;
            alu_done <= 1'b0;
            alu_res  <= 64'd0;
        end else begin
            alu_done <= 1'b0;
            case (alu_st)
                ALU_IDLE: begin
                    if (alu_start) begin
                        logic sa, sb;
                        logic [10:0] ea_raw, eb_raw;
                        logic [52:0] ma_raw, mb_raw;
                        logic [5:0]  nsa, nsb;
                        logic signed [13:0] uea, ueb;
                        sa = alu_a[63]; sb = alu_b[63];
                        ea_raw = alu_a[62:52]; eb_raw = alu_b[62:52];
                        ma_raw = (ea_raw == 11'd0) ? {1'b0, alu_a[51:0]} : {1'b1, alu_a[51:0]};
                        mb_raw = (eb_raw == 11'd0) ? {1'b0, alu_b[51:0]} : {1'b1, alu_b[51:0]};
                        nsa = (ea_raw == 11'd0) ? v64_norm_shift(ma_raw) : 6'd0;
                        nsb = (eb_raw == 11'd0) ? v64_norm_shift(mb_raw) : 6'd0;
                        uea = (ea_raw == 11'd0) ? (-14'sd1022 - 14'(nsa)) : (14'(ea_raw) - 14'sd1023);
                        ueb = (eb_raw == 11'd0) ? (-14'sd1022 - 14'(nsb)) : (14'(eb_raw) - 14'sd1023);

                        case (alu_op)
                            AOP_ADD: begin
                                if (fp_is_nan(alu_a) || fp_is_nan(alu_b)) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if (fp_is_inf(alu_a) && fp_is_inf(alu_b)) begin
                                    alu_res <= (sa == sb) ? alu_a : V64_CANON_NAN; alu_done <= 1'b1;
                                end else if (fp_is_inf(alu_a)) begin
                                    alu_res <= alu_a; alu_done <= 1'b1;
                                end else if (fp_is_inf(alu_b)) begin
                                    alu_res <= alu_b; alu_done <= 1'b1;
                                end else if (fp_is_zero(alu_a) && fp_is_zero(alu_b)) begin
                                    alu_res <= {sa & sb, 63'd0}; alu_done <= 1'b1;
                                end else if (fp_is_zero(alu_a)) begin
                                    alu_res <= alu_b; alu_done <= 1'b1;
                                end else if (fp_is_zero(alu_b)) begin
                                    alu_res <= alu_a; alu_done <= 1'b1;
                                end else begin
                                    // Put larger magnitude in (a_res_s, a_ea, a_ma)
                                    logic a_ge_b;
                                    a_ge_b = (alu_a[62:0] >= alu_b[62:0]);
                                    a_res_s <= a_ge_b ? sa : sb;
                                    a_sub   <= (sa != sb);
                                    a_ea    <= a_ge_b ? uea : ueb;
                                    a_eb    <= a_ge_b ? ueb : uea;
                                    a_ma    <= {(a_ge_b ? (ma_raw << nsa) : (mb_raw << nsb)), 3'd0};
                                    a_mb    <= {(a_ge_b ? (mb_raw << nsb) : (ma_raw << nsa)), 3'd0};
                                    alu_st  <= ALU_ADD1;
                                end
                            end

                            AOP_MUL: begin
                                logic ps;
                                ps = sa ^ sb;
                                if (fp_is_nan(alu_a) || fp_is_nan(alu_b)) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if ((fp_is_inf(alu_a) && fp_is_zero(alu_b)) ||
                                             (fp_is_zero(alu_a) && fp_is_inf(alu_b))) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if (fp_is_inf(alu_a) || fp_is_inf(alu_b)) begin
                                    alu_res <= {ps, 11'h7ff, 52'd0}; alu_done <= 1'b1;
                                end else if (fp_is_zero(alu_a) || fp_is_zero(alu_b)) begin
                                    alu_res <= {ps, 63'd0}; alu_done <= 1'b1;
                                end else begin
                                    logic [52:0] na, nb;
                                    na = ma_raw << nsa;
                                    nb = mb_raw << nsb;
                                    a_res_s <= ps;
                                    a_res_e <= uea + ueb;
                                    m_ah <= na[52:26]; m_al <= na[25:0];
                                    m_bh <= nb[52:26]; m_bl <= nb[25:0];
                                    alu_st <= ALU_MUL1;
                                end
                            end

                            AOP_DIV: begin
                                logic ps;
                                ps = sa ^ sb;
                                if (fp_is_nan(alu_a) || fp_is_nan(alu_b)) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if ((fp_is_inf(alu_a) && fp_is_inf(alu_b)) ||
                                             (fp_is_zero(alu_a) && fp_is_zero(alu_b))) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if (fp_is_inf(alu_a) || fp_is_zero(alu_b)) begin
                                    alu_res <= {ps, 11'h7ff, 52'd0}; alu_done <= 1'b1;
                                end else if (fp_is_zero(alu_a) || fp_is_inf(alu_b)) begin
                                    alu_res <= {ps, 63'd0}; alu_done <= 1'b1;
                                end else begin
                                    logic [52:0] na, nb;
                                    na = ma_raw << nsa;
                                    nb = mb_raw << nsb;
                                    a_res_s <= ps;
                                    if (na >= nb) begin
                                        a_res_e <= uea - ueb;
                                        d_rem   <= {3'd0, na};
                                    end else begin
                                        a_res_e <= uea - ueb - 14'sd1;
                                        d_rem   <= {2'd0, na, 1'b0};
                                    end
                                    d_div  <= {3'd0, nb};
                                    d_quo  <= 56'd0;
                                    d_cnt  <= 6'd55; // 55 quotient bits + sticky from final rem
                                    alu_st <= ALU_DIV1;
                                end
                            end

                            AOP_SQRT: begin
                                if (fp_is_nan(alu_a)) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if (fp_is_zero(alu_a)) begin
                                    alu_res <= alu_a; alu_done <= 1'b1; // preserves -0
                                end else if (sa) begin
                                    alu_res <= V64_CANON_NAN; alu_done <= 1'b1;
                                end else if (fp_is_inf(alu_a)) begin
                                    alu_res <= K_POS_INF; alu_done <= 1'b1;
                                end else begin
                                    logic [52:0] na;
                                    logic signed [13:0] e_even;
                                    na = ma_raw << nsa;
                                    a_res_s <= 1'b0;
                                    // Make unbiased exponent even; top pair [109:108] holds 1 (even) or 2..3 (odd)
                                    if (uea[0]) begin
                                        e_even  = (uea - 14'sd1) >>> 1;
                                        sq_rad  <= {na, 57'd0};        // na[52] at bit 109 -> 2..4
                                    end else begin
                                        e_even  = uea >>> 1;
                                        sq_rad  <= {1'b0, na, 56'd0};  // na[52] at bit 108 -> 1..2
                                    end
                                    a_res_e <= e_even;
                                    sq_rem  <= 57'd0;
                                    sq_root <= 57'd0;
                                    d_cnt   <= 6'd55; // produce 55 root bits -> {root[54:0], sticky}
                                    alu_st  <= ALU_SQRT1;
                                end
                            end
                        endcase
                    end
                end

                // ── ADD pipeline (3 cycles) ──
                ALU_ADD1: begin
                    logic signed [13:0] diff;
                    logic [55:0] mb_sh;
                    diff = a_ea - a_eb;
                    mb_sh = (diff > 14'sd56) ? v64_shr_sticky(a_mb, 56)
                                             : v64_shr_sticky(a_mb, integer'(diff));
                    a_mb   <= mb_sh;
                    alu_st <= ALU_ADD2;
                end
                ALU_ADD2: begin
                    a_sum  <= a_sub ? ({1'b0, a_ma} - {1'b0, a_mb})
                                    : ({1'b0, a_ma} + {1'b0, a_mb});
                    alu_st <= ALU_ADD3;
                end
                ALU_ADD3: begin
                    if (a_sum == 57'd0) begin
                        alu_res <= K_POS_ZERO;
                    end else if (a_sum[56]) begin
                        alu_res <= fp_pack_rne(a_res_s, a_ea + 14'sd1,
                                               {a_sum[56:2], a_sum[1] | a_sum[0]});
                    end else begin
                        logic [5:0] lz;
                        logic [56:0] norm;
                        lz = clz57(a_sum); // lz >= 1 because bit 56 == 0
                        norm = a_sum << (lz - 6'd1); // leading 1 at bit 55
                        alu_res <= fp_pack_rne(a_res_s, a_ea - 14'(lz - 6'd1), norm[55:0]);
                    end
                    alu_done <= 1'b1;
                    alu_st   <= ALU_IDLE;
                end

                // ── MUL pipeline (3 cycles, DSP48E2 friendly) ──
                ALU_MUL1: begin
                    m_hh <= m_ah * m_bh;
                    m_hl <= m_ah * m_bl;
                    m_lh <= m_al * m_bh;
                    m_ll <= m_al * m_bl;
                    alu_st <= ALU_MUL2;
                end
                ALU_MUL2: begin
                    m_prod <= ({m_hh, 52'd0}) +
                              ({27'd0, m_hl, 26'd0}) +
                              ({27'd0, m_lh, 26'd0}) +
                              ({54'd0, m_ll});
                    alu_st <= ALU_MUL3;
                end
                ALU_MUL3: begin
                    logic [55:0] sig56;
                    logic signed [13:0] e_out;
                    if (m_prod[105]) begin
                        sig56 = {m_prod[105:51], |m_prod[50:0]};
                        e_out = a_res_e + 14'sd1;
                    end else begin
                        sig56 = {m_prod[104:50], |m_prod[49:0]};
                        e_out = a_res_e;
                    end
                    alu_res  <= fp_pack_rne(a_res_s, e_out, sig56);
                    alu_done <= 1'b1;
                    alu_st   <= ALU_IDLE;
                end

                // ── DIV bit-serial (55 steps + pack) ──
                ALU_DIV1: begin
                    logic [55:0] next_rem;
                    logic qbit;
                    qbit = (d_rem >= d_div);
                    next_rem = qbit ? (d_rem - d_div) : d_rem;
                    d_quo <= {d_quo[54:0], qbit};
                    d_rem <= {next_rem[54:0], 1'b0};
                    if (d_cnt == 6'd1)
                        alu_st <= ALU_DIV2;
                    else
                        d_cnt <= d_cnt - 6'd1;
                end
                ALU_DIV2: begin
                    // d_quo[54:0] has 55 bits with d_quo[54] == 1; append sticky from d_rem != 0
                    alu_res  <= fp_pack_rne(a_res_s, a_res_e, {d_quo[54:0], (d_rem != 56'd0)});
                    alu_done <= 1'b1;
                    alu_st   <= ALU_IDLE;
                end

                // ── SQRT bit-serial (55 steps + pack) ──
                ALU_SQRT1: begin
                    logic [56:0] rem_in, trial;
                    rem_in = {sq_rem[54:0], sq_rad[109:108]};
                    trial  = {sq_root[54:0], 2'b01};
                    sq_rad <= {sq_rad[107:0], 2'b00};
                    if (rem_in >= trial) begin
                        sq_rem  <= rem_in - trial;
                        sq_root <= {sq_root[55:0], 1'b1};
                    end else begin
                        sq_rem  <= rem_in;
                        sq_root <= {sq_root[55:0], 1'b0};
                    end
                    if (d_cnt == 6'd1)
                        alu_st <= ALU_SQRT2;
                    else
                        d_cnt <= d_cnt - 6'd1;
                end
                ALU_SQRT2: begin
                    alu_res  <= fp_pack_rne(1'b0, a_res_e, {sq_root[54:0], (sq_rem != 57'd0)});
                    alu_done <= 1'b1;
                    alu_st   <= ALU_IDLE;
                end

                default: alu_st <= ALU_IDLE;
            endcase
        end
    end

    // ── Outer Transcendental Sequencer FSM ──────────────────────────────────
    typedef enum logic [5:0] {
        M_IDLE,
        M_WAIT_ALU,
        // Trig: sin/cos/tan range reduction + polynomial
        M_TRIG_MUL, M_TRIG_K, M_TRIG_SUB1, M_TRIG_SUB2, M_TRIG_SUB3, M_TRIG_SUB4,
        M_TRIG_PH_LOAD, M_TRIG_PH_ALIGN, M_TRIG_PH_STEP, M_TRIG_PH_PACK,
        M_TRIG_R2, M_TRIG_POLY_MUL, M_TRIG_POLY_ADD, M_TRIG_FIN1, M_TRIG_FIN2,
        M_TAN_COS_START, M_TAN_DIV,
        // Atan / Atan2 / Asin / Acos
        M_ASINCOS_X2, M_ASINCOS_SUB, M_ASINCOS_SQRT,
        M_ATAN2_DIV, M_ATAN_ENTRY,
        M_ATAN_RECIP, M_ATAN_SPLIT_N1, M_ATAN_SPLIT_N2, M_ATAN_SPLIT_D, M_ATAN_SPLIT_DIV,
        M_ATAN_X2, M_ATAN_POLY_MUL, M_ATAN_POLY_ADD, M_ATAN_FIN_MUL,
        M_ATAN_UNSPLIT, M_ATAN_UNRECIP, M_ATAN_QUAD,
        // Exp
        M_EXP_K_MUL, M_EXP_K_CVT, M_EXP_SUB1, M_EXP_SUB2, M_EXP_SUB3, M_EXP_SUB4,
        M_EXP_POLY_MUL, M_EXP_POLY_ADD, M_EXP_SCALE,
        // Log
        M_LOG_ENTRY, M_LOG_NUM, M_LOG_DEN, M_LOG_U, M_LOG_U2,
        M_LOG_POLY_MUL, M_LOG_POLY_ADD, M_LOG_MUL2U, M_LOG_ADD_LO, M_LOG_MUL_HI, M_LOG_FIN,
        // Pow
        M_POW_LOG_DONE, M_POW_MUL_Y,
        // Hypot
        M_HYP_DIV, M_HYP_SQ, M_HYP_ADD1, M_HYP_SQRT, M_HYP_MUL
    } m_st_t;

    m_st_t m_st, m_ret;
    logic [3:0]  op_q;
    logic [63:0] xa, xb;
    logic [63:0] reg_r, reg_r2, reg_acc, reg_k, reg_tmp, reg_sin, reg_e;
    logic signed [31:0] k_int;
    logic [1:0]  trig_quad;
    logic        trig_do_cos;
    logic        atan_neg, atan_recip, atan_split;
    logic [1:0]  atan2_quad; // 0: q1/q4 (x>0), 1: q2 (x<0,y>=0), 2: q3 (x<0,y<0)
    logic        atan2_active;
    logic        pow_active, pow_neg_res;
    logic        hyp_direct;
    logic [3:0]  poly_i;

    // Payne-Hanek exact range reduction registers (for |x| >= 2^20 up to 1.797e308)
    logic [255:0] ph_win;
    logic [132:0] ph_buf;
    logic [79:0]  ph_acc;
    logic [52:0]  ph_m;
    logic [5:0]   ph_cnt;
    logic [4:0]   ph_k0;
    logic signed [11:0] ph_e;

    // 1280 bits of 2/pi in 64-bit chunks: word k holds bits 64*k+1 .. 64*k+64
    function automatic logic [63:0] two_over_pi_w(input logic [4:0] idx);
        case (idx)
            5'd 0: two_over_pi_w = 64'ha2f9836e4e441529;
            5'd 1: two_over_pi_w = 64'hfc2757d1f534ddc0;
            5'd 2: two_over_pi_w = 64'hdb6295993c439041;
            5'd 3: two_over_pi_w = 64'hfe5163abdebbc561;
            5'd 4: two_over_pi_w = 64'hb7246e3a424dd2e0;
            5'd 5: two_over_pi_w = 64'h06492eea09d1921c;
            5'd 6: two_over_pi_w = 64'hfe1deb1cb129a73e;
            5'd 7: two_over_pi_w = 64'he88235f52ebb4484;
            5'd 8: two_over_pi_w = 64'he99c7026b45f7e41;
            5'd 9: two_over_pi_w = 64'h3991d639835339f4;
            5'd10: two_over_pi_w = 64'h9c845f8bbdf9283b;
            5'd11: two_over_pi_w = 64'h1ff897ffde05980f;
            5'd12: two_over_pi_w = 64'hef2f118b5a0a6d1f;
            5'd13: two_over_pi_w = 64'h6d367ecf27cb09b7;
            5'd14: two_over_pi_w = 64'h4f463f669e5fea2d;
            5'd15: two_over_pi_w = 64'h7527bac7ebe5f17b;
            5'd16: two_over_pi_w = 64'h3d0739f78a5292ea;
            5'd17: two_over_pi_w = 64'h6bfb5fb11f8d5d08;
            5'd18: two_over_pi_w = 64'h56033046fc7b6bab;
            5'd19: two_over_pi_w = 64'hf0cfbc209af4361d;
            default: two_over_pi_w = 64'd0;
        endcase
    endfunction

    function automatic logic [5:0] clz64(input logic [63:0] x);
        logic [63:0] s;
        logic [5:0]  c;
        begin
            s = x;
            c = 6'd0;
            if (s[63:32] == 32'd0) begin c[5] = 1'b1; s = s << 32; end
            if (s[63:48] == 16'd0) begin c[4] = 1'b1; s = s << 16; end
            if (s[63:56] == 8'd0)  begin c[3] = 1'b1; s = s << 8;  end
            if (s[63:60] == 4'd0)  begin c[2] = 1'b1; s = s << 4;  end
            if (s[63:62] == 2'd0)  begin c[1] = 1'b1; s = s << 2;  end
            if (s[63]    == 1'b0)  c[0] = 1'b1;
            clz64 = c;
        end
    endfunction

    // Polynomial coefficient lookup
    function automatic logic [63:0] sin_coeff(input logic [3:0] idx);
        case (idx)
            4'd7: sin_coeff = K_SIN7;
            4'd6: sin_coeff = K_SIN6;
            4'd5: sin_coeff = K_SIN5;
            4'd4: sin_coeff = K_SIN4;
            4'd3: sin_coeff = K_SIN3;
            4'd2: sin_coeff = K_SIN2;
            4'd1: sin_coeff = K_SIN1;
            default: sin_coeff = K_ONE;
        endcase
    endfunction
    function automatic logic [63:0] cos_coeff(input logic [3:0] idx);
        case (idx)
            4'd7: cos_coeff = K_COS7;
            4'd6: cos_coeff = K_COS6;
            4'd5: cos_coeff = K_COS5;
            4'd4: cos_coeff = K_COS4;
            4'd3: cos_coeff = K_COS3;
            4'd2: cos_coeff = K_COS2;
            4'd1: cos_coeff = K_COS1;
            default: cos_coeff = K_ONE;
        endcase
    endfunction
    function automatic logic [63:0] atn_coeff(input logic [3:0] idx);
        case (idx)
            4'd11: atn_coeff = K_ATN11;
            4'd10: atn_coeff = K_ATN10;
            4'd9:  atn_coeff = K_ATN9;
            4'd8:  atn_coeff = K_ATN8;
            4'd7:  atn_coeff = K_ATN7;
            4'd6:  atn_coeff = K_ATN6;
            4'd5:  atn_coeff = K_ATN5;
            4'd4:  atn_coeff = K_ATN4;
            4'd3:  atn_coeff = K_ATN3;
            4'd2:  atn_coeff = K_ATN2;
            4'd1:  atn_coeff = K_ATN1;
            default: atn_coeff = K_ONE;
        endcase
    endfunction
    function automatic logic [63:0] exp_coeff(input logic [3:0] idx);
        case (idx)
            4'd13: exp_coeff = K_EXP13;
            4'd12: exp_coeff = K_EXP12;
            4'd11: exp_coeff = K_EXP11;
            4'd10: exp_coeff = K_EXP10;
            4'd9:  exp_coeff = K_EXP09;
            4'd8:  exp_coeff = K_EXP08;
            4'd7:  exp_coeff = K_EXP07;
            4'd6:  exp_coeff = K_EXP06;
            4'd5:  exp_coeff = K_EXP05;
            4'd4:  exp_coeff = K_EXP04;
            4'd3:  exp_coeff = K_EXP03;
            4'd2:  exp_coeff = K_EXP02;
            default: exp_coeff = K_ONE;
        endcase
    endfunction
    function automatic logic [63:0] log_coeff(input logic [3:0] idx);
        case (idx)
            4'd7: log_coeff = K_LOG7;
            4'd6: log_coeff = K_LOG6;
            4'd5: log_coeff = K_LOG5;
            4'd4: log_coeff = K_LOG4;
            4'd3: log_coeff = K_LOG3;
            4'd2: log_coeff = K_LOG2;
            4'd1: log_coeff = K_LOG1;
            default: log_coeff = K_ONE;
        endcase
    endfunction

    task automatic call_alu(
        input logic [1:0]  aop,
        input logic [63:0] lhs,
        input logic [63:0] rhs,
        input m_st_t       next_st
    );
        alu_start <= 1'b1;
        alu_op    <= aop;
        alu_a     <= lhs;
        alu_b     <= rhs;
        m_ret     <= next_st;
        m_st      <= M_WAIT_ALU;
    endtask

    task automatic finish(input logic [63:0] val);
        result <= val;
        done   <= 1'b1;
        m_st   <= M_IDLE;
    endtask

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_st         <= M_IDLE;
            m_ret        <= M_IDLE;
            done         <= 1'b0;
            result       <= 64'd0;
            alu_start    <= 1'b0;
            alu_op       <= AOP_ADD;
            alu_a        <= 64'd0;
            alu_b        <= 64'd0;
            op_q         <= 4'd0;
            pow_active   <= 1'b0;
            atan2_active <= 1'b0;
        end else begin
            done      <= 1'b0;
            alu_start <= 1'b0;

            case (m_st)
                M_IDLE: if (start) begin
                    op_q         <= op;
                    xa           <= a;
                    xb           <= b;
                    pow_active   <= 1'b0;
                    pow_neg_res  <= 1'b0;
                    atan2_active <= 1'b0;
                    atan2_quad   <= 2'd0;

                    case (op)
                        MATH_SQRT: begin
                            call_alu(AOP_SQRT, a, 64'd0, M_IDLE);
                        end

                        MATH_SIN, MATH_COS, MATH_TAN: begin
                            if (fp_is_nan(a) || fp_is_inf(a)) begin
                                finish(V64_CANON_NAN);
                            end else if (fp_is_zero(a)) begin
                                finish(op == MATH_COS ? K_ONE : a);
                            end else if (a[62:52] >= 11'd1043) begin
                                // |x| >= 2^20: exact Payne-Hanek range reduction (up to 1.797e308)
                                logic signed [11:0] e_tmp;
                                e_tmp  = $signed({1'b0, a[62:52]}) - 12'sd1075;
                                ph_e   <= e_tmp;
                                ph_k0  <= (e_tmp >= 12'sd2) ? 5'((e_tmp - 12'sd2) >>> 6) : 5'd0;
                                ph_cnt <= 6'd0;
                                ph_win <= 256'd0;
                                m_st   <= M_TRIG_PH_LOAD;
                            end else begin
                                call_alu(AOP_MUL, a, K_INV_PIO2, M_TRIG_K);
                            end
                        end

                        MATH_ASIN, MATH_ACOS: begin
                            if (fp_is_nan(a) || v64_less(K_ONE, fp_abs(a))) begin
                                finish(V64_CANON_NAN);
                            end else if (fp_is_zero(a)) begin
                                finish(op == MATH_ASIN ? a : K_PIO2);
                            end else if (fp_abs(a) == K_ONE) begin
                                if (op == MATH_ASIN)
                                    finish({a[63], K_PIO2[62:0]});
                                else
                                    finish(a[63] ? K_PI : K_POS_ZERO);
                            end else begin
                                call_alu(AOP_MUL, a, a, M_ASINCOS_X2);
                            end
                        end

                        MATH_ATAN: begin
                            if (fp_is_nan(a)) finish(V64_CANON_NAN);
                            else if (fp_is_zero(a)) finish(a);
                            else if (fp_is_inf(a)) finish({a[63], K_PIO2[62:0]});
                            else begin
                                reg_r <= a;
                                m_st  <= M_ATAN_ENTRY;
                            end
                        end

                        MATH_ATAN2: begin
                            // a = y, b = x (ES2020 Math.atan2(y, x))
                            if (fp_is_nan(a) || fp_is_nan(b)) begin
                                finish(V64_CANON_NAN);
                            end else if (fp_is_inf(a) && fp_is_inf(b)) begin
                                finish({a[63], (b[63] ? K_3PIO4[62:0] : K_PIO4[62:0])});
                            end else if (fp_is_inf(a)) begin
                                finish({a[63], K_PIO2[62:0]});
                            end else if (fp_is_inf(b)) begin
                                finish({a[63], (b[63] ? K_PI[62:0] : 63'd0)});
                            end else if (fp_is_zero(a)) begin
                                finish({a[63], (b[63] ? K_PI[62:0] : 63'd0)});
                            end else if (fp_is_zero(b)) begin
                                finish({a[63], K_PIO2[62:0]});
                            end else begin
                                atan2_active <= 1'b1;
                                atan2_quad   <= !b[63] ? 2'd0 : (a[63] ? 2'd2 : 2'd1);
                                call_alu(AOP_DIV, a, b, M_ATAN2_DIV);
                            end
                        end

                        MATH_EXP: begin
                            if (fp_is_nan(a)) finish(V64_CANON_NAN);
                            else if (fp_is_zero(a)) finish(K_ONE);
                            else if (fp_is_inf(a)) finish(a[63] ? K_POS_ZERO : K_POS_INF);
                            else if (!a[63] && v64_less(K_EXP_MAX, a)) finish(K_POS_INF);
                            else if (a[63] && v64_less(a, K_EXP_MIN)) finish(K_POS_ZERO);
                            else begin
                                reg_r <= a;
                                call_alu(AOP_MUL, a, K_INV_LN2, M_EXP_K_CVT);
                            end
                        end

                        MATH_LOG: begin
                            if (fp_is_nan(a)) finish(V64_CANON_NAN);
                            else if (fp_is_zero(a)) finish(K_NEG_INF);
                            else if (a[63]) finish(V64_CANON_NAN);
                            else if (fp_is_inf(a)) finish(K_POS_INF);
                            else if (a == K_ONE) finish(K_POS_ZERO);
                            else begin
                                reg_r <= a;
                                m_st  <= M_LOG_ENTRY;
                            end
                        end

                        MATH_POW: begin
                            // a = base x, b = exponent y (ES2020 Math.pow(x, y))
                            logic [1:0] yk;
                            yk = fp_int_kind(b);
                            if (fp_is_nan(b)) begin
                                finish(V64_CANON_NAN);
                            end else if (fp_is_zero(b)) begin
                                finish(K_ONE);
                            end else if (fp_is_nan(a)) begin
                                finish(V64_CANON_NAN);
                            end else if (fp_is_inf(b)) begin
                                if (fp_abs(a) == K_ONE)
                                    finish(V64_CANON_NAN);
                                else if ((v64_less(K_ONE, fp_abs(a))) ^ b[63])
                                    finish(K_POS_INF);
                                else
                                    finish(K_POS_ZERO);
                            end else if (fp_is_inf(a)) begin
                                if (b[63])
                                    finish({(a[63] && yk == 2'b11), 63'd0});
                                else
                                    finish({(a[63] && yk == 2'b11), 11'h7ff, 52'd0});
                            end else if (fp_is_zero(a)) begin
                                if (b[63])
                                    finish({(a[63] && yk == 2'b11), 11'h7ff, 52'd0});
                                else
                                    finish({(a[63] && yk == 2'b11), 63'd0});
                            end else if (a[63] && !yk[1]) begin
                                finish(V64_CANON_NAN);
                            end else if (a == K_ONE) begin
                                finish(K_ONE);
                            end else if (b == K_ONE) begin
                                finish(a);
                            end else if (fp_abs(a) == K_ONE) begin
                                finish((a[63] && yk == 2'b11) ? K_NEG_ONE : K_ONE);
                            end else begin
                                pow_active  <= 1'b1;
                                pow_neg_res <= a[63] && yk[0];
                                reg_r       <= fp_abs(a);
                                m_st        <= M_LOG_ENTRY;
                            end
                        end

                        MATH_HYPOT: begin
                            logic [63:0] aa, bb;
                            aa = fp_abs(a); bb = fp_abs(b);
                            if (fp_is_inf(aa) || fp_is_inf(bb)) finish(K_POS_INF);
                            else if (fp_is_nan(aa) || fp_is_nan(bb)) finish(V64_CANON_NAN);
                            else if (fp_is_zero(aa)) finish(bb);
                            else if (fp_is_zero(bb)) finish(aa);
                            else if (aa[62:52] >= 11'd523 && aa[62:52] <= 11'd1523 &&
                                     bb[62:52] >= 11'd523 && bb[62:52] <= 11'd1523) begin
                                // Safe range [2^-500, 2^500]: direct sqrt(a*a + b*b) avoids divide rounding & is 2x faster
                                hyp_direct <= 1'b1;
                                reg_tmp    <= bb;
                                call_alu(AOP_MUL, aa, aa, M_HYP_DIV);
                            end else begin
                                // Extreme magnitude: overflow/underflow-safe max * sqrt(1 + (min/max)^2)
                                hyp_direct <= 1'b0;
                                if (v64_less(aa, bb)) begin
                                    reg_k   <= bb;
                                    reg_tmp <= aa;
                                    call_alu(AOP_DIV, aa, bb, M_HYP_DIV);
                                end else begin
                                    reg_k   <= aa;
                                    reg_tmp <= bb;
                                    call_alu(AOP_DIV, bb, aa, M_HYP_DIV);
                                end
                            end
                        end

                        default: finish(V64_CANON_NAN);
                    endcase
                end

                M_WAIT_ALU: begin
                    if (alu_done) begin
                        if (m_ret == M_IDLE)
                            finish(alu_res);
                        else
                            m_st <= m_ret;
                    end
                end

                // ── TRIG: sin / cos / tan ───────────────────────────────────
                M_TRIG_K: begin
                    logic signed [31:0] ki;
                    ki = fp_round_s32(alu_res);
                    k_int     <= ki;
                    trig_quad <= ki[1:0];
                    reg_k     <= v64_int32_number(ki);
                    call_alu(AOP_MUL, v64_int32_number(ki), K_PIO2_HI, M_TRIG_SUB1);
                end
                M_TRIG_SUB1: begin
                    call_alu(AOP_ADD, xa, fp_neg(alu_res), M_TRIG_SUB2);
                end
                M_TRIG_SUB2: begin
                    reg_r <= alu_res;
                    call_alu(AOP_MUL, reg_k, K_PIO2_LO, M_TRIG_SUB3);
                end
                M_TRIG_SUB3: begin
                    call_alu(AOP_ADD, reg_r, fp_neg(alu_res), M_TRIG_R2);
                end
                M_TRIG_PH_LOAD: begin
                    case (ph_cnt[1:0])
                        2'd0: ph_win[255:192] <= two_over_pi_w(ph_k0);
                        2'd1: ph_win[191:128] <= two_over_pi_w(ph_k0 + 5'd1);
                        2'd2: ph_win[127:64]  <= two_over_pi_w(ph_k0 + 5'd2);
                        2'd3: ph_win[63:0]    <= two_over_pi_w(ph_k0 + 5'd3);
                    endcase
                    if (ph_cnt[1:0] == 2'd3)
                        m_st <= M_TRIG_PH_ALIGN;
                    else
                        ph_cnt <= ph_cnt + 6'd1;
                end
                M_TRIG_PH_ALIGN: begin
                    if (ph_e >= 12'sd2) begin
                        logic [5:0] rem;
                        logic [255:0] shw;
                        rem = 6'(ph_e - 12'sd2);
                        shw = ph_win << rem;
                        ph_buf <= shw[255:123];
                    end else begin
                        logic [5:0] lz;
                        lz = 6'(12'sd2 - ph_e);
                        ph_buf <= ph_win[255:123] >> lz;
                    end
                    ph_acc <= 80'd0;
                    ph_m   <= {1'b1, xa[51:0]};
                    ph_cnt <= 6'd53;
                    m_st   <= M_TRIG_PH_STEP;
                end
                M_TRIG_PH_STEP: begin
                    if (ph_m[0])
                        ph_acc <= ph_acc + ph_buf[132:53];
                    ph_m   <= {1'b0, ph_m[52:1]};
                    ph_buf <= {ph_buf[131:0], 1'b0};
                    if (ph_cnt == 6'd1)
                        m_st <= M_TRIG_PH_PACK;
                    else
                        ph_cnt <= ph_cnt - 6'd1;
                end
                M_TRIG_PH_PACK: begin
                    logic [1:0]  q;
                    logic [63:0] f64, norm64, f_fp;
                    logic        f_neg;
                    logic [5:0]  lz64;
                    logic [55:0] sig56;
                    logic signed [13:0] ue;
                    q   = ph_acc[79:78];
                    f64 = ph_acc[77:14];
                    if (f64[63]) begin
                        q     = q + 2'd1;
                        f64   = 64'd0 - f64;
                        f_neg = 1'b1;
                    end else begin
                        f_neg = 1'b0;
                    end
                    if (xa[63]) begin
                        q     = 2'd0 - q;
                        f_neg = ~f_neg;
                    end
                    trig_quad <= q;
                    if (f64 == 64'd0) begin
                        f_fp = {f_neg, 63'd0};
                    end else begin
                        lz64   = clz64(f64);
                        norm64 = f64 << lz64;
                        sig56  = {norm64[63:9], (norm64[8:0] != 9'd0)};
                        ue     = -14'sd1 - $signed({8'd0, lz64});
                        f_fp   = fp_pack_rne(f_neg, ue, sig56);
                    end
                    call_alu(AOP_MUL, f_fp, K_PIO2, M_TRIG_R2);
                end
                M_TRIG_R2: begin
                    reg_r <= alu_res;
                    // For SIN: quad 0/2 -> sin(r), quad 1/3 -> cos(r)
                    // For COS: quad 0/2 -> cos(r), quad 1/3 -> sin(r)
                    // For TAN: compute sin(r) first, then cos(r)
                    if (op_q == MATH_TAN)
                        trig_do_cos <= trig_quad[0]; // numerator is sin(x)
                    else if (op_q == MATH_SIN)
                        trig_do_cos <= trig_quad[0];
                    else
                        trig_do_cos <= ~trig_quad[0];
                    call_alu(AOP_MUL, alu_res, alu_res, M_TRIG_POLY_MUL);
                    poly_i  <= 4'd7;
                    reg_acc <= 64'd0;
                end
                M_TRIG_POLY_MUL: begin
                    if (poly_i == 4'd7) begin
                        reg_r2  <= alu_res;
                        reg_acc <= trig_do_cos ? cos_coeff(4'd7) : sin_coeff(4'd7);
                        poly_i  <= 4'd6;
                        call_alu(AOP_MUL, trig_do_cos ? cos_coeff(4'd7) : sin_coeff(4'd7),
                                 alu_res, M_TRIG_POLY_ADD);
                    end else begin
                        reg_acc <= alu_res;
                        call_alu(AOP_MUL, alu_res, reg_r2, M_TRIG_POLY_ADD);
                    end
                end
                M_TRIG_POLY_ADD: begin
                    if (poly_i == 4'd0) begin
                        call_alu(AOP_ADD, alu_res, K_ONE, M_TRIG_FIN1);
                    end else begin
                        poly_i <= poly_i - 4'd1;
                        call_alu(AOP_ADD, alu_res,
                                 trig_do_cos ? cos_coeff(poly_i) : sin_coeff(poly_i),
                                 M_TRIG_POLY_MUL);
                    end
                end
                M_TRIG_FIN1: begin
                    if (trig_do_cos) begin
                        reg_tmp <= alu_res;
                        m_st    <= M_TRIG_FIN2;
                    end else begin
                        call_alu(AOP_MUL, reg_r, alu_res, M_TRIG_FIN2);
                    end
                end
                M_TRIG_FIN2: begin
                    logic [63:0] val;
                    logic flip;
                    val = trig_do_cos ? reg_tmp : alu_res;
                    if (op_q == MATH_SIN) begin
                        flip = trig_quad[1];
                        finish(flip ? fp_neg(val) : val);
                    end else if (op_q == MATH_COS) begin
                        flip = (trig_quad == 2'd1 || trig_quad == 2'd2);
                        finish(flip ? fp_neg(val) : val);
                    end else begin
                        // MATH_TAN: first pass saved sin(x), second pass computes cos(x)
                        if (trig_do_cos == trig_quad[0]) begin
                            flip = trig_quad[1];
                            reg_sin     <= flip ? fp_neg(val) : val;
                            trig_do_cos <= ~trig_quad[0];
                            poly_i      <= 4'd6;
                            call_alu(AOP_MUL, (~trig_quad[0]) ? cos_coeff(4'd7) : sin_coeff(4'd7),
                                     reg_r2, M_TRIG_POLY_ADD);
                        end else begin
                            flip = (trig_quad == 2'd1 || trig_quad == 2'd2);
                            call_alu(AOP_DIV, reg_sin, flip ? fp_neg(val) : val, M_IDLE);
                        end
                    end
                end

                // ── ASIN / ACOS / ATAN / ATAN2 ──────────────────────────────
                M_ASINCOS_X2: begin
                    call_alu(AOP_ADD, K_ONE, fp_neg(alu_res), M_ASINCOS_SUB);
                end
                M_ASINCOS_SUB: begin
                    call_alu(AOP_SQRT, alu_res, 64'd0, M_ASINCOS_SQRT);
                end
                M_ASINCOS_SQRT: begin
                    if (op_q == MATH_ASIN) begin
                        // asin(x) = atan(x / sqrt(1 - x^2))
                        call_alu(AOP_DIV, xa, alu_res, M_ATAN2_DIV);
                    end else begin
                        // acos(x) = atan2(sqrt(1 - x^2), x)
                        atan2_active <= 1'b1;
                        atan2_quad   <= xa[63] ? 2'd1 : 2'd0;
                        call_alu(AOP_DIV, alu_res, xa, M_ATAN2_DIV);
                    end
                end
                M_ATAN2_DIV: begin
                    reg_r <= alu_res;
                    m_st  <= M_ATAN_ENTRY;
                end
                M_ATAN_ENTRY: begin
                    logic [63:0] ax;
                    atan_neg   <= reg_r[63];
                    ax = fp_abs(reg_r);
                    reg_r <= ax;
                    if (v64_less(K_ONE, ax)) begin
                        atan_recip <= 1'b1;
                        call_alu(AOP_DIV, K_ONE, ax, M_ATAN_RECIP);
                    end else begin
                        atan_recip <= 1'b0;
                        if (v64_less(K_ATAN_SPLIT, ax)) begin
                            atan_split <= 1'b1;
                            call_alu(AOP_MUL, K_SQRT3, ax, M_ATAN_SPLIT_N1);
                        end else begin
                            atan_split <= 1'b0;
                            call_alu(AOP_MUL, ax, ax, M_ATAN_X2);
                        end
                    end
                end
                M_ATAN_RECIP: begin
                    reg_r <= alu_res;
                    if (v64_less(K_ATAN_SPLIT, alu_res)) begin
                        atan_split <= 1'b1;
                        call_alu(AOP_MUL, K_SQRT3, alu_res, M_ATAN_SPLIT_N1);
                    end else begin
                        atan_split <= 1'b0;
                        call_alu(AOP_MUL, alu_res, alu_res, M_ATAN_X2);
                    end
                end
                M_ATAN_SPLIT_N1: begin
                    call_alu(AOP_ADD, alu_res, K_NEG_ONE, M_ATAN_SPLIT_N2);
                end
                M_ATAN_SPLIT_N2: begin
                    reg_tmp <= alu_res;
                    call_alu(AOP_ADD, K_SQRT3, reg_r, M_ATAN_SPLIT_D);
                end
                M_ATAN_SPLIT_D: begin
                    call_alu(AOP_DIV, reg_tmp, alu_res, M_ATAN_SPLIT_DIV);
                end
                M_ATAN_SPLIT_DIV: begin
                    reg_r <= alu_res;
                    call_alu(AOP_MUL, alu_res, alu_res, M_ATAN_X2);
                end
                M_ATAN_X2: begin
                    reg_r2 <= alu_res;
                    poly_i <= 4'd10;
                    call_alu(AOP_MUL, atn_coeff(4'd11), alu_res, M_ATAN_POLY_ADD);
                end
                M_ATAN_POLY_MUL: begin
                    call_alu(AOP_MUL, alu_res, reg_r2, M_ATAN_POLY_ADD);
                end
                M_ATAN_POLY_ADD: begin
                    if (poly_i == 4'd0) begin
                        call_alu(AOP_ADD, alu_res, K_ONE, M_ATAN_FIN_MUL);
                    end else begin
                        poly_i <= poly_i - 4'd1;
                        call_alu(AOP_ADD, alu_res, atn_coeff(poly_i), M_ATAN_POLY_MUL);
                    end
                end
                M_ATAN_FIN_MUL: begin
                    call_alu(AOP_MUL, reg_r, alu_res, M_ATAN_UNSPLIT);
                end
                M_ATAN_UNSPLIT: begin
                    if (atan_split) begin
                        atan_split <= 1'b0;
                        call_alu(AOP_ADD, alu_res, K_PIO6, M_ATAN_UNSPLIT);
                    end else if (atan_recip) begin
                        atan_recip <= 1'b0;
                        call_alu(AOP_ADD, K_PIO2, fp_neg(alu_res), M_ATAN_UNRECIP);
                    end else begin
                        reg_tmp <= atan_neg ? fp_neg(alu_res) : alu_res;
                        m_st    <= M_ATAN_QUAD;
                    end
                end
                M_ATAN_UNRECIP: begin
                    reg_tmp <= atan_neg ? fp_neg(alu_res) : alu_res;
                    m_st    <= M_ATAN_QUAD;
                end
                M_ATAN_QUAD: begin
                    if (!atan2_active || atan2_quad == 2'd0)
                        finish(reg_tmp);
                    else if (atan2_quad == 2'd1)
                        call_alu(AOP_ADD, reg_tmp, K_PI, M_IDLE);
                    else
                        call_alu(AOP_ADD, reg_tmp, fp_neg(K_PI), M_IDLE);
                end

                // ── EXP ─────────────────────────────────────────────────────
                M_EXP_K_CVT: begin
                    logic signed [31:0] ki;
                    ki = fp_round_s32(alu_res);
                    k_int <= ki;
                    reg_k <= v64_int32_number(ki);
                    call_alu(AOP_MUL, v64_int32_number(ki), K_LN2_HI, M_EXP_SUB1);
                end
                M_EXP_SUB1: begin
                    call_alu(AOP_ADD, reg_r, fp_neg(alu_res), M_EXP_SUB2);
                end
                M_EXP_SUB2: begin
                    reg_r <= alu_res;
                    call_alu(AOP_MUL, reg_k, K_LN2_LO, M_EXP_SUB3);
                end
                M_EXP_SUB3: begin
                    call_alu(AOP_ADD, reg_r, fp_neg(alu_res), M_EXP_SUB4);
                end
                M_EXP_SUB4: begin
                    reg_r  <= alu_res;
                    poly_i <= 4'd12;
                    call_alu(AOP_MUL, exp_coeff(4'd13), alu_res, M_EXP_POLY_ADD);
                end
                M_EXP_POLY_MUL: begin
                    call_alu(AOP_MUL, alu_res, reg_r, M_EXP_POLY_ADD);
                end
                M_EXP_POLY_ADD: begin
                    if (poly_i == 4'd0) begin
                        call_alu(AOP_ADD, alu_res, K_ONE, M_EXP_SCALE);
                    end else begin
                        poly_i <= poly_i - 4'd1;
                        call_alu(AOP_ADD, alu_res, exp_coeff(poly_i), M_EXP_POLY_MUL);
                    end
                end
                M_EXP_SCALE: begin
                    logic [63:0] sc;
                    sc = fp_ldexp(alu_res, k_int);
                    finish((pow_active && pow_neg_res) ? fp_neg(sc) : sc);
                end

                // ── LOG (and POW step 1) ────────────────────────────────────
                M_LOG_ENTRY: begin
                    logic [10:0] er;
                    logic [52:0] mr;
                    logic [5:0]  ns;
                    logic signed [31:0] e_unb;
                    logic [63:0] m_norm;
                    er = reg_r[62:52];
                    mr = (er == 11'd0) ? {1'b0, reg_r[51:0]} : {1'b1, reg_r[51:0]};
                    ns = (er == 11'd0) ? v64_norm_shift(mr) : 6'd0;
                    mr = mr << ns;
                    e_unb = (er == 11'd0) ? (-32'sd1022 - 32'(ns)) : (32'(er) - 32'sd1023);
                    m_norm = {1'b0, 11'd1023, mr[51:0]}; // in [1.0, 2.0)
                    if (v64_less(K_SQRT2, m_norm)) begin
                        m_norm = {1'b0, 11'd1022, mr[51:0]}; // in [sqrt(0.5), 1.0)
                        e_unb  = e_unb + 32'sd1;
                    end
                    reg_r <= m_norm;
                    reg_e <= v64_int32_number(e_unb);
                    call_alu(AOP_ADD, m_norm, K_NEG_ONE, M_LOG_NUM);
                end
                M_LOG_NUM: begin
                    reg_tmp <= alu_res; // m - 1
                    call_alu(AOP_ADD, reg_r, K_ONE, M_LOG_DEN);
                end
                M_LOG_DEN: begin
                    call_alu(AOP_DIV, reg_tmp, alu_res, M_LOG_U);
                end
                M_LOG_U: begin
                    reg_r <= alu_res; // u = (m - 1) / (m + 1)
                    call_alu(AOP_MUL, alu_res, alu_res, M_LOG_U2);
                end
                M_LOG_U2: begin
                    reg_r2 <= alu_res; // u^2
                    poly_i <= 4'd6;
                    call_alu(AOP_MUL, log_coeff(4'd7), alu_res, M_LOG_POLY_ADD);
                end
                M_LOG_POLY_MUL: begin
                    call_alu(AOP_MUL, alu_res, reg_r2, M_LOG_POLY_ADD);
                end
                M_LOG_POLY_ADD: begin
                    if (poly_i == 4'd0) begin
                        call_alu(AOP_ADD, alu_res, K_ONE, M_LOG_MUL2U);
                    end else begin
                        poly_i <= poly_i - 4'd1;
                        call_alu(AOP_ADD, alu_res, log_coeff(poly_i), M_LOG_POLY_MUL);
                    end
                end
                M_LOG_MUL2U: begin
                    // 2 * u * poly: scale u by 2^1 via fp_ldexp
                    call_alu(AOP_MUL, fp_ldexp(reg_r, 32'sd1), alu_res, M_LOG_ADD_LO);
                end
                M_LOG_ADD_LO: begin
                    reg_tmp <= alu_res; // log(m)
                    call_alu(AOP_MUL, reg_e, K_LN2_LO, M_LOG_MUL_HI);
                end
                M_LOG_MUL_HI: begin
                    call_alu(AOP_ADD, reg_tmp, alu_res, M_LOG_FIN);
                end
                M_LOG_FIN: begin
                    reg_tmp <= alu_res; // log(m) + e * LN2_LO
                    call_alu(AOP_MUL, reg_e, K_LN2_HI, M_POW_LOG_DONE);
                end
                M_POW_LOG_DONE: begin
                    if (!pow_active) begin
                        call_alu(AOP_ADD, alu_res, reg_tmp, M_IDLE);
                    end else begin
                        call_alu(AOP_ADD, alu_res, reg_tmp, M_POW_MUL_Y);
                    end
                end
                M_POW_MUL_Y: begin
                    call_alu(AOP_MUL, alu_res, xb, M_EXP_K_MUL);
                end
                M_EXP_K_MUL: begin
                    // Second stage of pow: exp(y * log(|x|))
                    if (fp_is_nan(alu_res)) finish(V64_CANON_NAN);
                    else if (fp_is_zero(alu_res)) finish(pow_neg_res ? K_NEG_ONE : K_ONE);
                    else if (!alu_res[63] && (fp_is_inf(alu_res) || v64_less(K_EXP_MAX, alu_res)))
                        finish(pow_neg_res ? K_NEG_INF : K_POS_INF);
                    else if (alu_res[63] && (fp_is_inf(alu_res) || v64_less(alu_res, K_EXP_MIN)))
                        finish(pow_neg_res ? K_NEG_ZERO : K_POS_ZERO);
                    else begin
                        reg_r <= alu_res;
                        call_alu(AOP_MUL, alu_res, K_INV_LN2, M_EXP_K_CVT);
                    end
                end

                // ── HYPOT ───────────────────────────────────────────────────
                M_HYP_DIV: begin
                    if (hyp_direct) begin
                        reg_k <= alu_res; // aa*aa
                        call_alu(AOP_MUL, reg_tmp, reg_tmp, M_HYP_SQ);
                    end else begin
                        call_alu(AOP_MUL, alu_res, alu_res, M_HYP_SQ);
                    end
                end
                M_HYP_SQ: begin
                    if (hyp_direct)
                        call_alu(AOP_ADD, reg_k, alu_res, M_HYP_ADD1);
                    else
                        call_alu(AOP_ADD, alu_res, K_ONE, M_HYP_ADD1);
                end
                M_HYP_ADD1: begin
                    if (hyp_direct)
                        call_alu(AOP_SQRT, alu_res, 64'd0, M_IDLE);
                    else
                        call_alu(AOP_SQRT, alu_res, 64'd0, M_HYP_SQRT);
                end
                M_HYP_SQRT: begin
                    call_alu(AOP_MUL, reg_k, alu_res, M_IDLE);
                end

                default: m_st <= M_IDLE;
            endcase
        end
    end
endmodule
