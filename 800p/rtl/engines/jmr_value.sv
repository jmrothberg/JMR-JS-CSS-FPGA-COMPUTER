// Shared Value64 Number/tag helpers — Python twin: hardware_model/js_vm.py
// Frozen ABI: docs/JMR_JS_COMPATIBILITY.md
//
// This package is the Number/tag engine interface. Heap/GC and call frames
// stay in jmr_js_vm.sv until their request/response split lands.
package jmr_value_pkg;
    localparam logic [63:0] V64_CANON_NAN = 64'h7ff8000000000000;
    localparam logic [63:0] V64_UNDEFINED = 64'h7ff9100000000000;
    localparam logic [63:0] V64_NULL = 64'h7ff9200000000000;
    localparam logic [15:0] V64_TAG_PREFIX = 16'h7ff9;
    localparam logic [3:0] V64_KIND_UNDEFINED = 4'd1;
    localparam logic [3:0] V64_KIND_NULL = 4'd2;
    localparam logic [3:0] V64_KIND_BOOL = 4'd3;
    localparam logic [3:0] V64_KIND_STRING = 4'd4;
    localparam logic [3:0] V64_KIND_OBJECT = 4'd5;
    localparam logic [3:0] V64_KIND_ARRAY = 4'd6;
    localparam logic [3:0] V64_KIND_FUNCTION = 4'd7;
    localparam logic [3:0] V64_KIND_ELEMENT = 4'd8;
    localparam logic [3:0] V64_KIND_ENV = 4'd9;
    localparam logic [3:0] V64_KIND_TYPED = 4'd11; // 10 reserved for VALUE_KIND_RECORD in Python model

    function automatic logic v64_is_number(input logic [63:0] v);
        v64_is_number = (v[63:48] != V64_TAG_PREFIX);
    endfunction

    function automatic logic v64_truthy(input logic [63:0] v);
        if (v64_is_number(v))
            v64_truthy = !((v[62:0] == 0) ||
                           (v[62:52] == 11'h7ff && v[51:0] != 0));
        else if (v[47:44] == V64_KIND_UNDEFINED || v[47:44] == V64_KIND_NULL)
            v64_truthy = 1'b0;
        else if (v[47:44] == V64_KIND_BOOL)
            v64_truthy = (v[31:0] != 0);
        else
            v64_truthy = 1'b1;
    endfunction

    function automatic logic v64_equal(
        input logic [63:0] aa,
        input logic [63:0] bb
    );
        if (v64_is_number(aa) && v64_is_number(bb)) begin
            if ((aa[62:52] == 11'h7ff && aa[51:0] != 0) ||
                (bb[62:52] == 11'h7ff && bb[51:0] != 0))
                v64_equal = 1'b0;
            else if (aa[62:0] == 0 && bb[62:0] == 0)
                v64_equal = 1'b1;
            else
                v64_equal = (aa == bb);
        end else
            v64_equal = (aa == bb);
    endfunction

    function automatic logic v64_less(
        input logic [63:0] aa,
        input logic [63:0] bb
    );
        if ((aa[62:52] == 11'h7ff && aa[51:0] != 0) ||
            (bb[62:52] == 11'h7ff && bb[51:0] != 0) ||
            (aa[62:0] == 0 && bb[62:0] == 0))
            v64_less = 1'b0;
        else if (aa[63] != bb[63])
            v64_less = aa[63];
        else if (aa[63])
            v64_less = (aa[62:0] > bb[62:0]);
        else
            v64_less = (aa[62:0] < bb[62:0]);
    endfunction

    function automatic logic [55:0] v64_shr_sticky(
        input logic [55:0] value,
        input integer shift
    );
        logic sticky;
        logic [55:0] shifted;
        begin
            sticky = 1'b0;
            shifted = value;
            if (shift >= 56) begin
                shifted = 56'd0;
                shifted[0] = |value;
            end else if (shift > 0) begin
                // masked tree-reduce (structurally log-depth, like mul_pack)
                logic [55:0] below_mask;
                // A shifted all-ones mask has the same low bits without
                // putting a 56-bit subtractor before the sticky reduction.
                below_mask = ~(56'hffffffffffffff << shift[5:0]);
                sticky = |(value & below_mask);
                shifted = value >> shift;
                shifted[0] = shifted[0] | sticky;
            end
            v64_shr_sticky = shifted;
        end
    endfunction

    function automatic logic [5:0] v64_norm_shift(input logic [52:0] mant);
        // Six bounded binary decisions; zero retains the established 52.
        logic [63:0] scan;
        logic [5:0] count;
        begin
            scan = {mant, 11'd0};
            count = 0;
            if (scan[63:32] == 0) begin count[5]=1; scan=scan<<32; end
            if (scan[63:48] == 0) begin count[4]=1; scan=scan<<16; end
            if (scan[63:56] == 0) begin count[3]=1; scan=scan<<8; end
            if (scan[63:60] == 0) begin count[2]=1; scan=scan<<4; end
            if (scan[63:62] == 0) begin count[1]=1; scan=scan<<2; end
            if (scan[63] == 0) count[0]=1;
            v64_norm_shift = mant == 0 ? 6'd52 : count;
        end
    endfunction

    function automatic logic signed [12:0] v64_unbiased_exp(
        input logic [10:0] exponent,
        input logic [5:0] norm_shift
    );
        if (exponent == 0)
            v64_unbiased_exp = -13'sd1022 - 13'(norm_shift);
        else
            v64_unbiased_exp = 13'(exponent) - 13'sd1023;
    endfunction

    function automatic logic [63:0] v64_handle(
        input logic [3:0] kind,
        input logic [11:0] generation,
        input logic [31:0] index
    );
        v64_handle = {V64_TAG_PREFIX, kind, generation, index};
    endfunction

    // Extract the common unsigned magnitude window [31:-16] with a
    // single shift. Applying the sign *after* slicing preserves JS
    // truncation towards zero for both integer and Q16.16 conversions.
    function automatic logic [47:0] v64_window(input logic [63:0] value);
        logic [10:0] exponent;
        logic [99:0] aligned;
        begin
            exponent = value[62:52];
            aligned = {1'b1,value[51:0],47'd0};
            v64_window = (exponent >= 11'd1007 && exponent <= 11'd1106)
                ? 48'(aligned >> (7'd82 - exponent[6:0])) : 48'd0;
        end
    endfunction

    function automatic logic [31:0] v64_to_uint32(input logic [63:0] value);
        logic [31:0] magnitude;
        begin
            magnitude = v64_window(value)[47:16];
            v64_to_uint32 = value[63] ? (~magnitude + 32'd1) : magnitude;
        end
    endfunction

    // ToInt32 for bitwise ops: Bool → 0/1, Number via v64_to_uint32, else +0.
    // Grouped switch cases compile to BIT_OR of EQ bools.
    function automatic logic [31:0] v64_to_int32(input logic [63:0] value);
        if (!v64_is_number(value)) begin
            if (value[47:44] == V64_KIND_BOOL)
                v64_to_int32 = {31'd0, value[0]};
            else
                v64_to_int32 = 32'd0;
        end else
            v64_to_int32 = v64_to_uint32(value);
    endfunction

    // The leading one is removed after normalization. An integer
    // contributes at most 31 fraction bits to a binary64 result.
    function automatic logic [63:0] v64_integer(input logic [31:0] raw, input logic sign);
        logic [31:0] magnitude, normalized;
        logic [4:0] top;
        begin
            magnitude = sign ? (~raw + 32'd1) : raw;
            top = 0;
            for (int k = 0; k < 32; k++)
                if (magnitude[k]) top = 5'(k);
            normalized = magnitude << (~top);
            v64_integer = magnitude == 0 ? 64'd0 :
                {sign, 11'd1023 + 11'(top), normalized[30:0], 21'd0};
        end
    endfunction

    function automatic logic [63:0] v64_int32_number(input logic [31:0] raw);
        v64_int32_number = v64_integer(raw,raw[31]);
    endfunction

    // Math.floor toward -inf. |x|>=2^31 uses ToInt32 magnitude (title
    // floors are small positives). Do not stash (exponent-1023) in a
    // named signed temp — that pattern stuck at 0 in v64_to_uint32.
    function automatic logic [63:0] v64_floor_number(input logic [63:0] value);
        logic [10:0] exponent;
        logic [51:0] frac_mask;
        logic frac;
        logic [31:0] trunc;
        begin
            exponent = value[62:52];
            frac_mask = 52'd0;
            if (exponent < 11'd1023)
                frac_mask = 52'hfffffffffffff;
            else if (exponent < 11'd1075)
                frac_mask = (52'd1 << (11'd1075 - exponent)) - 52'd1;
            frac = (exponent < 11'd1023) ? (value[62:0] != 0)
                 : (exponent < 11'd1075) && ((value[51:0] & frac_mask) != 0);
            if (!v64_is_number(value))
                v64_floor_number = 64'd0;
            else if (exponent == 11'h7ff)
                v64_floor_number = (value[51:0] != 0) ? V64_CANON_NAN : value;
            else begin
                trunc = v64_to_uint32(value);
                if (value[63] && frac)
                    trunc = trunc - 32'd1;
                v64_floor_number = v64_int32_number(trunc);
            end
        end
    endfunction

    // Math.round: nearest integer, ties toward +inf (ES: floor(x+0.5)).
    // Same ToInt32-magnitude wall as v64_floor_number. Detect the 0.5 bit
    // with the same variable-shift mask floor already uses — no extra RAM.
    function automatic logic [63:0] v64_round_number(input logic [63:0] value);
        logic [10:0] exponent;
        logic [51:0] half_bit, below;
        logic ge_half, gt_half;
        logic [31:0] trunc;
        begin
            exponent = value[62:52];
            ge_half = 1'b0;
            gt_half = 1'b0;
            if (exponent == 11'd1022) begin
                ge_half = 1'b1;
                gt_half = (value[51:0] != 0);
            end else if (exponent > 11'd1022 && exponent < 11'd1075) begin
                half_bit = 52'd1 << (11'd1074 - exponent);
                below = half_bit - 52'd1;
                ge_half = |(value[51:0] & half_bit);
                gt_half = ge_half && |(value[51:0] & below);
            end
            if (!v64_is_number(value))
                v64_round_number = 64'd0;
            else if (exponent == 11'h7ff)
                v64_round_number = (value[51:0] != 0) ? V64_CANON_NAN : value;
            else begin
                trunc = v64_to_uint32(value);
                if (!value[63] && ge_half)
                    trunc = trunc + 32'd1;
                else if (value[63] && gt_half)
                    trunc = trunc - 32'd1;
                v64_round_number = v64_int32_number(trunc);
            end
        end
    endfunction

    function automatic logic [63:0] v64_u32_fraction(input logic [31:0] raw);
        logic [52:0] mant;
        integer top;
        begin
            if (raw == 0) begin
                v64_u32_fraction = 64'd0;
            end else begin
                top = 0;
                for (int k = 0; k < 32; k++)
                    if (raw[k])
                        top = k;
                mant = 53'(raw) << (52 - top);
                v64_u32_fraction =
                    {1'b0, 11'(top - 32 + 1023), mant[51:0]};
            end
        end
    endfunction
    // Build 96: "is this Number exactly an integer 0..255, and which?" read
    // straight from the IEEE bits. Same answer as the original test
    //   v64_is_number(v) && v64_to_int32(v) <= 255 &&
    //   v64_equal(v, v64_int32_number(v64_to_int32(v)))
    // (±0 -> 0; NaN, fractions, negatives, >255 rejected) without the
    // double->int->double round trip (two shifters and a priority encoder
    // in one VM beat). Proven equal by sim/tb_v64_byte (random + edges).
    function automatic logic [8:0] v64_byte_number(input logic [63:0] v);
        logic [10:0] e;
        logic [2:0] k;
        logic [51:0] frac_mask;
        begin
            e = v[62:52];
            k = 3'(e - 11'd1023);
            frac_mask = 52'hfffffffffffff >> k;
            if (!v64_is_number(v))
                v64_byte_number = 9'd0;
            else if (v[62:0] == 63'd0)
                v64_byte_number = 9'h100;              // ok, byte 0
            else if (!v[63] && e >= 11'd1023 && e <= 11'd1030 &&
                     (v[51:0] & frac_mask) == 52'd0)
                v64_byte_number = {1'b1, 8'({1'b1, v[51:45]} >> (3'd7 - k))};
            else
                v64_byte_number = 9'd0;
        end
    endfunction
endpackage
