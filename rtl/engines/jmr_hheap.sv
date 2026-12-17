// Hardware HyperRAM JS Heap Engine for the KU5P Native JavaScript CPU.
// Owns the upper 24 MiB of the 32 MiB JS heap partition (HyperRAM word addresses
// {1'b1, 24'h400000} .. {1'b1, 24'hFFFFFF}), coexisting cleanly with legacy
// toolbox(13/14/15) offsets in 24'h000000 .. 24'h3FFFFF.
//
// Services (zero URAM, 1 BRAM36 for 512 TypedArray descriptors):
//   - Native TypedArrays (Uint8/Int8/Uint16/Int16/Uint32/Int32/Float32/Float64):
//     alloc (zero-filled), element get/set (with IEEE-754 f32<->f64), fill,
//     subarray (zero-copy view), set-copy, and metadata.
//   - HyperRAM Overflow Arrays (up to 4096 arrays, up to 65535 Value64 elements
//     each, automatic 2x growth): alloc, get, set, push, pop, get/set length.
//   - HyperRAM Overflow Objects (up to 4096 objects, up to 1024 properties each,
//     automatic 2x growth): alloc, get prop, set prop, key-at-index, get/set proto.
module jmr_hheap (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        heap_reset,   // 1-cycle reset on new program load

    // Request interface from jmr_js_vm
    input  logic        req_start,    // 1-cycle pulse to launch command
    input  logic [4:0]  req_cmd,
    input  logic [31:0] req_id,       // tid / hid / hoid / kind
    input  logic [31:0] req_arg0,     // index / len / start / key / dst_off
    input  logic [31:0] req_arg1,     // end / src_tid
    input  logic [63:0] req_val,      // Value64 write operand / proto

    // Response interface to jmr_js_vm
    output logic        resp_done,    // 1-cycle pulse when complete
    output logic        resp_found,   // hit flag for H_OBJ_GET / ok flag for alloc
    output logic [63:0] resp_val,     // primary Value64 or numeric result
    output logic [63:0] resp_aux,     // secondary Value64 (e.g. proto on obj miss)

    // External 16-bit word HyperRAM port (shared with jmr_js_vm)
    output logic        sram_req,
    output logic        sram_we,
    output logic [24:0] sram_addr,
    output logic [15:0] sram_wdata,
    input  logic [15:0] sram_rdata,
    input  logic        sram_ack
);
    import jmr_value_pkg::*;

    // Command encodings (req_cmd[4:0])
    localparam logic [4:0] H_TA_ALLOC    = 5'd0;  // id=kind[2:0], arg0=elem_len -> resp_val=handle
    localparam logic [4:0] H_TA_GET      = 5'd1;  // id=tid, arg0=index -> resp_val=v64
    localparam logic [4:0] H_TA_SET      = 5'd2;  // id=tid, arg0=index, val=v64
    localparam logic [4:0] H_TA_FILL     = 5'd3;  // id=tid, val=v64, arg0=start, arg1=end
    localparam logic [4:0] H_TA_SUBARRAY = 5'd4;  // id=tid, arg0=start, arg1=end -> resp_val=handle
    localparam logic [4:0] H_TA_COPY     = 5'd5;  // id=dst_tid, arg0=dst_off, arg1=src_tid
    localparam logic [4:0] H_TA_META     = 5'd6;  // id=tid, arg0=which(0=len,1=byteLen,2=bpe,3=byteOff,4=kind)

    localparam logic [4:0] H_ARR_ALLOC   = 5'd8;  // arg0=init_len -> resp_val=hid (in [31:0])
    localparam logic [4:0] H_ARR_GET     = 5'd9;  // id=hid, arg0=index -> resp_val=v64
    localparam logic [4:0] H_ARR_SET     = 5'd10; // id=hid, arg0=index, val=v64
    localparam logic [4:0] H_ARR_PUSH    = 5'd11; // id=hid, val=v64 -> resp_val=new_len (in [31:0])
    localparam logic [4:0] H_ARR_POP     = 5'd12; // id=hid -> resp_val=v64
    localparam logic [4:0] H_ARR_LEN     = 5'd13; // id=hid -> resp_val=len (in [31:0])
    localparam logic [4:0] H_ARR_SETLEN  = 5'd14; // id=hid, arg0=new_len

    localparam logic [4:0] H_OBJ_ALLOC   = 5'd16; // val=proto64 -> resp_val=hoid (in [31:0])
    localparam logic [4:0] H_OBJ_GET     = 5'd17; // id=hoid, arg0=key16 -> resp_found, resp_val, resp_aux=proto
    localparam logic [4:0] H_OBJ_SET     = 5'd18; // id=hoid, arg0=key16, val=v64
    localparam logic [4:0] H_OBJ_KEY_AT  = 5'd19; // id=hoid, arg0=idx -> resp_found, resp_val[15:0]=key16, resp_aux[15:0]=len
    localparam logic [4:0] H_OBJ_SETPROTO= 5'd20; // id=hoid, val=proto64

    // Partition layout in upper 24 MiB ({1'b1, addr[23:0]}):
    //   0x400000 .. 0x403FFF : 4096 overflow array descriptors (4 words each = 16K words)
    //   0x404000 .. 0x40BFFF : 4096 overflow object descriptors (8 words each = 32K words)
    //   0x410000 .. 0xFFFFFF : bump-allocated data arena (~23.875 MiB = 12,517,376 words)
    localparam logic [23:0] HARR_DESC_BASE = 24'h400000;
    localparam logic [23:0] HOBJ_DESC_BASE = 24'h404000;
    localparam logic [23:0] HEAP_DATA_BASE = 24'h410000;
    localparam logic [23:0] HEAP_DATA_END  = 24'hffff00;

    localparam int MAX_TA   = 512;
    localparam int MAX_HARR = 4096;
    localparam int MAX_HOBJ = 4096;

    // ── IEEE-754 Float32 <-> Binary64 conversions (pure combinational) ──────
    function automatic logic [63:0] f32_to_f64(input logic [31:0] f);
        logic        s;
        logic [7:0]  e;
        logic [22:0] m;
        begin
            s = f[31]; e = f[30:23]; m = f[22:0];
            if (e == 8'hff) begin
                f32_to_f64 = (m != 23'd0) ? V64_CANON_NAN : {s, 11'h7ff, 52'd0};
            end else if (e == 8'd0) begin
                if (m == 23'd0) begin
                    f32_to_f64 = {s, 63'd0};
                end else begin
                    // Normalize subnormal float32 into normal binary64
                    logic [4:0] lz;
                    logic [23:0] sh;
                    lz = 5'd0;
                    sh = {1'b0, m};
                    for (int k = 22; k >= 0; k--) begin
                        if (m[k]) lz = 5'(22 - k);
                    end
                    // Find highest set bit cleanly
                    begin
                        integer top;
                        top = 0;
                        for (int k = 0; k < 23; k++)
                            if (m[k]) top = k;
                        sh = {1'b0, m} << (23 - top); // bit 23 is now implicit 1
                        f32_to_f64 = {s, 11'(1023 - 126 - (23 - top)), sh[22:0], 29'd0};
                    end
                end
            end else begin
                f32_to_f64 = {s, 11'(11'(e) + 11'd896), m, 29'd0};
            end
        end
    endfunction

    function automatic logic [31:0] f64_to_f32(input logic [63:0] d);
        logic        s;
        logic [10:0] e;
        logic [51:0] m;
        logic signed [12:0] e32;
        logic [24:0] frac;
        logic        g, r, st, inc;
        begin
            if (!v64_is_number(d)) begin
                f64_to_f32 = 32'h7fc00000; // NaN
            end else begin
                s = d[63]; e = d[62:52]; m = d[51:0];
                if (e == 11'h7ff) begin
                    f64_to_f32 = (m != 52'd0) ? 32'h7fc00000 : {s, 8'hff, 23'd0};
                end else if (e == 11'd0 && m == 52'd0) begin
                    f64_to_f32 = {s, 31'd0};
                end else begin
                    e32 = 13'(e) - 13'sd896; // biased f32 exp = e - 1023 + 127
                    if (e32 >= 13'sd255) begin
                        f64_to_f32 = {s, 8'hff, 23'd0}; // overflow -> Inf
                    end else if (e32 <= 13'sd0) begin
                        // Subnormal or underflow to 0
                        integer sh;
                        sh = integer'(13'sd1 - e32);
                        if (sh >= 25) begin
                            f64_to_f32 = {s, 31'd0};
                        end else begin
                            logic [55:0] aligned;
                            aligned = v64_shr_sticky({1'b1, m, 3'd0}, sh + 29);
                            g  = aligned[2]; r = aligned[1]; st = aligned[0];
                            inc = g && (r || st || aligned[3]);
                            frac = {2'd0, aligned[25:3]} + {24'd0, inc};
                            if (frac[23])
                                f64_to_f32 = {s, 8'd1, frac[22:0]};
                            else
                                f64_to_f32 = {s, 8'd0, frac[22:0]};
                        end
                    end else begin
                        g  = m[28];
                        r  = m[27];
                        st = |m[26:0];
                        inc = g && (r || st || m[29]);
                        frac = {2'b01, m[51:29]} + {24'd0, inc};
                        if (frac[24]) begin
                            if (e32 + 13'sd1 >= 13'sd255)
                                f64_to_f32 = {s, 8'hff, 23'd0};
                            else
                                f64_to_f32 = {s, 8'(e32 + 13'sd1), frac[23:1]};
                        end else begin
                            f64_to_f32 = {s, 8'(e32), frac[22:0]};
                        end
                    end
                end
            end
        end
    endfunction

    // Convert unsigned 32-bit integer to exact IEEE-754 binary64 (for Uint32Array)
    function automatic logic [63:0] v64_uint32_number(input logic [31:0] raw);
        logic [52:0] mant;
        integer top;
        begin
            if (raw == 32'd0) begin
                v64_uint32_number = 64'd0;
            end else begin
                top = 0;
                for (int k = 0; k < 32; k++)
                    if (raw[k]) top = k;
                mant = 53'(raw) << (52 - top);
                v64_uint32_number = {1'b0, 11'(top + 1023), mant[51:0]};
            end
        end
    endfunction

    function automatic logic [3:0] ta_bpe(input logic [2:0] k);
        case (k)
            3'd0, 3'd1: ta_bpe = 4'd1;
            3'd2, 3'd3: ta_bpe = 4'd2;
            3'd4, 3'd5, 3'd6: ta_bpe = 4'd4;
            default: ta_bpe = 4'd8;
        endcase
    endfunction

    // Compute element byte-shift: 0 (1B), 1 (2B), 2 (4B), 3 (8B)
    function automatic logic [1:0] ta_shift(input logic [2:0] k);
        case (k)
            3'd0, 3'd1: ta_shift = 2'd0;
            3'd2, 3'd3: ta_shift = 2'd1;
            3'd4, 3'd5, 3'd6: ta_shift = 2'd2;
            default: ta_shift = 2'd3;
        endcase
    endfunction

    // ── TypedArray Descriptor BRAM (512 x 64 bits = 1 BRAM36) ───────────────
    // Layout: {gen[11:0], byte_off[0], kind[2:0], len[23:0], base_word[23:0]}
    (* ram_style = "block" *) logic [63:0] ta_desc [0:MAX_TA-1];
    logic [8:0]  ta_raddr, ta_waddr;
    logic        ta_we;
    logic [63:0] ta_wdata, ta_rdata;
    always_ff @(posedge clk) begin
        if (ta_we) ta_desc[ta_waddr] <= ta_wdata;
        ta_rdata <= ta_desc[ta_raddr];
    end

    logic [MAX_TA-1:0] ta_valid;
    logic [9:0]  ta_next;
    logic [12:0] harr_next, hobj_next;
    logic [23:0] heap_bump;

    // ── FSM State & Working Registers ───────────────────────────────────────
    typedef enum logic [5:0] {
        S_IDLE,
        S_MEM_WAIT,
        // TypedArray states
        S_TA_RD_DESC, S_TA_ALLOC_Z, S_TA_GET_W, S_TA_SET_RMW, S_TA_SET_W,
        S_TA_FILL_LOOP, S_TA_SUB_WR, S_TA_COPY_RD_SRC, S_TA_COPY_LOOP_R, S_TA_COPY_LOOP_W,
        // Overflow Array states
        S_HARR_ALLOC_W, S_HARR_ALLOC_FILL,
        S_HARR_RD_DESC, S_HARR_RD_VAL, S_HARR_WR_VAL, S_HARR_GROW_CPY_R, S_HARR_GROW_CPY_W,
        S_HARR_GAP_FILL, S_HARR_WR_DESC, S_HARR_POP_RD,
        // Overflow Object states
        S_HOBJ_ALLOC_W, S_HOBJ_RD_DESC, S_HOBJ_SCAN_KEY, S_HOBJ_SCAN_VAL,
        S_HOBJ_WR_SLOT, S_HOBJ_GROW_R, S_HOBJ_GROW_W, S_HOBJ_WR_DESC, S_HOBJ_KEY_AT_RD
    } st_t;

    st_t st, mem_ret;

    // Latched request fields
    logic [4:0]  cmd_q;
    logic [31:0] id_q, arg0_q, arg1_q;
    logic [63:0] val_q;

    // Shared multi-word / descriptor working registers
    logic [63:0] desc_q, desc2_q;
    logic [23:0] cur_base, new_base, src_base;
    logic [23:0] cur_len, cur_cap, new_cap, fill_cnt, fill_idx;
    logic [63:0] proto_q, buf64_q, wbuf64_q;
    logic [15:0] wbuf_k16, rd_w0, rd_w1, rd_w2, rd_w3;
    logic [2:0]  sub_beat;
    logic        byte_hi_q, found_q, ta_rd_wait;
    logic [2:0]  ta_kind_q, ta_kind2_q;
    logic        ta_boff_q, ta_boff2_q;
    logic [23:0] ta_len2_q;
    logic [31:0] ta_i32_q;
    logic [23:0] scan_i;
    logic [24:0] copy_word_i, copy_word_n;

    // Issue single 16-bit word HyperRAM read/write in upper 32 MiB ({1'b1, addr24})
    task automatic mem_rd(input logic [23:0] addr24, input st_t ret);
        sram_req  <= 1'b1;
        sram_we   <= 1'b0;
        sram_addr <= {1'b1, addr24};
        mem_ret   <= ret;
        st        <= S_MEM_WAIT;
    endtask

    task automatic mem_wr(input logic [23:0] addr24, input logic [15:0] wdata, input st_t ret);
        sram_req   <= 1'b1;
        sram_we    <= 1'b1;
        sram_addr  <= {1'b1, addr24};
        sram_wdata <= wdata;
        mem_ret    <= ret;
        st         <= S_MEM_WAIT;
    endtask

    task automatic finish(input logic found, input logic [63:0] val, input logic [63:0] aux);
        resp_done  <= 1'b1;
        resp_found <= found;
        resp_val   <= val;
        resp_aux   <= aux;
        st         <= S_IDLE;
    endtask

    // Encode Value64 into raw 64-bit element payload for TypedArray kind
    function automatic logic [63:0] encode_ta_val(input logic [2:0] kind, input logic [63:0] v);
        logic [31:0] i32;
        begin
            i32 = v64_to_int32(v);
            case (kind)
                3'd0, 3'd1: encode_ta_val = {56'd0, i32[7:0]};
                3'd2, 3'd3: encode_ta_val = {48'd0, i32[15:0]};
                3'd4, 3'd5: encode_ta_val = {32'd0, i32};
                3'd6:       encode_ta_val = {32'd0, f64_to_f32(v)};
                default:    encode_ta_val = v64_is_number(v) ? v : V64_CANON_NAN;
            endcase
        end
    endfunction

    // Decode raw 64-bit element payload into Value64 Number for TypedArray kind
    function automatic logic [63:0] decode_ta_val(input logic [2:0] kind, input logic [63:0] raw);
        case (kind)
            3'd0: decode_ta_val = v64_int32_number({24'd0, raw[7:0]});
            3'd1: decode_ta_val = v64_int32_number({{24{raw[7]}}, raw[7:0]});
            3'd2: decode_ta_val = v64_int32_number({16'd0, raw[15:0]});
            3'd3: decode_ta_val = v64_int32_number({{16{raw[15]}}, raw[15:0]});
            3'd4: decode_ta_val = v64_uint32_number(raw[31:0]);
            3'd5: decode_ta_val = v64_int32_number(raw[31:0]);
            3'd6: decode_ta_val = f32_to_f64(raw[31:0]);
            default: decode_ta_val = (raw[62:52] == 11'h7ff && raw[51:0] != 52'd0)
                                     ? V64_CANON_NAN : raw;
        endcase
    endfunction

    // Compute next power-of-2 capacity >= n (min 16)
    function automatic logic [15:0] next_cap16(input logic [15:0] n);
        logic [15:0] c;
        begin
            c = 16'd16;
            for (int k = 4; k < 16; k++) begin
                if (c < n) c = c << 1;
            end
            next_cap16 = (c < n) ? 16'hffff : c;
        end
    endfunction

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st         <= S_IDLE;
            mem_ret    <= S_IDLE;
            resp_done  <= 1'b0;
            resp_found <= 1'b0;
            resp_val   <= 64'd0;
            resp_aux   <= 64'd0;
            sram_req   <= 1'b0;
            sram_we    <= 1'b0;
            sram_addr  <= 25'd0;
            sram_wdata <= 16'd0;
            ta_we      <= 1'b0;
            ta_raddr   <= 9'd0;
            ta_waddr   <= 9'd0;
            ta_wdata   <= 64'd0;
            ta_valid   <= '0;
            ta_next    <= 10'd0;
            harr_next  <= 13'd0;
            hobj_next  <= 13'd0;
            heap_bump  <= HEAP_DATA_BASE;
        end else begin
            resp_done <= 1'b0;
            ta_we     <= 1'b0;

            if (heap_reset) begin
                st        <= S_IDLE;
                sram_req  <= 1'b0;
                sram_we   <= 1'b0;
                ta_valid  <= '0;
                ta_next   <= 10'd0;
                harr_next <= 13'd0;
                hobj_next <= 13'd0;
                heap_bump <= HEAP_DATA_BASE;
            end else begin
                case (st)
                    S_IDLE: if (req_start) begin
                        cmd_q  <= req_cmd;
                        id_q   <= req_id;
                        arg0_q <= req_arg0;
                        arg1_q <= req_arg1;
                        val_q  <= req_val;
                        sub_beat <= 3'd0;

                        case (req_cmd)
                            H_TA_ALLOC: begin
                                if (req_arg1[31]) begin
                                    // Clone/convert from an existing TypedArray (e.g. new Uint32Array(signed))
                                    if (req_arg1[9:0] >= MAX_TA || !ta_valid[req_arg1[8:0]]) begin
                                        finish(1'b0, V64_UNDEFINED, 64'd0);
                                    end else begin
                                        ta_raddr   <= req_arg1[8:0];
                                        ta_rd_wait <= 1'b1;
                                        st         <= S_TA_RD_DESC;
                                    end
                                end else begin
                                    logic [2:0]  kind;
                                    logic [24:0] nbytes, nwords;
                                    kind   = req_id[2:0];
                                    nbytes = 25'(req_arg0[23:0]) << ta_shift(kind);
                                    nwords = (nbytes + 25'd1) >> 1;
                                    if (ta_next >= MAX_TA ||
                                        req_arg0[31:24] != 8'd0 ||
                                        (25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                        finish(1'b0, V64_UNDEFINED, 64'd0);
                                    end else begin
                                        ta_we     <= 1'b1;
                                        ta_waddr  <= ta_next[8:0];
                                        ta_wdata  <= {12'd1, 1'b0, kind, req_arg0[23:0], heap_bump};
                                        ta_valid[ta_next[8:0]] <= 1'b1;
                                        cur_base  <= heap_bump;
                                        fill_cnt  <= nwords[23:0];
                                        fill_idx  <= 24'd0;
                                        heap_bump <= heap_bump + nwords[23:0];
                                        id_q      <= {22'd0, ta_next};
                                        ta_next   <= ta_next + 10'd1;
                                        if (nwords == 25'd0)
                                            finish(1'b1, v64_handle(V64_KIND_TYPED, 12'd1, {22'd0, ta_next}), 64'd0);
                                        else
                                            st <= S_TA_ALLOC_Z;
                                    end
                                end
                            end

                            H_TA_GET, H_TA_SET, H_TA_FILL, H_TA_SUBARRAY, H_TA_COPY, H_TA_META: begin
                                if (req_id >= MAX_TA || !ta_valid[req_id[8:0]]) begin
                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                end else begin
                                    ta_raddr   <= req_id[8:0];
                                    ta_rd_wait <= 1'b1;
                                    st         <= S_TA_RD_DESC;
                                end
                            end

                            // ── Overflow Array Commands ──
                            H_ARR_ALLOC: begin
                                logic [15:0] ilen, cap;
                                logic [24:0] nwords;
                                ilen   = req_arg0[15:0];
                                cap    = next_cap16(ilen);
                                nwords = {7'd0, cap, 2'b00}; // 4 words per Value64
                                if (harr_next >= MAX_HARR || req_arg0[31:16] != 16'd0 ||
                                    (25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                    finish(1'b0, 64'd0, 64'd0);
                                end else begin
                                    id_q      <= {19'd0, harr_next};
                                    harr_next <= harr_next + 13'd1;
                                    cur_base  <= heap_bump;
                                    cur_len   <= {8'd0, ilen};
                                    cur_cap   <= {8'd0, cap};
                                    heap_bump <= heap_bump + nwords[23:0];
                                    fill_idx  <= 24'd0;
                                    sub_beat  <= 3'd0;
                                    st        <= S_HARR_ALLOC_W;
                                end
                            end

                            H_ARR_GET, H_ARR_SET, H_ARR_PUSH, H_ARR_POP, H_ARR_LEN, H_ARR_SETLEN: begin
                                if (req_id >= MAX_HARR || req_id >= {19'd0, harr_next}) begin
                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                end else begin
                                    sub_beat <= 3'd0;
                                    mem_rd(HARR_DESC_BASE + {req_id[11:0], 2'b00}, S_HARR_RD_DESC);
                                end
                            end

                            // ── Overflow Object Commands ──
                            H_OBJ_ALLOC: begin
                                logic [15:0] cap;
                                logic [24:0] nwords;
                                cap    = 16'd16;
                                nwords = 25'(cap) * 25'd5; // 5 words per {key16, val64}
                                if (hobj_next >= MAX_HOBJ ||
                                    (25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                    finish(1'b0, 64'd0, 64'd0);
                                end else begin
                                    id_q      <= {19'd0, hobj_next};
                                    hobj_next <= hobj_next + 13'd1;
                                    cur_base  <= heap_bump;
                                    cur_len   <= 24'd0;
                                    cur_cap   <= 24'd16;
                                    proto_q   <= req_val;
                                    heap_bump <= heap_bump + nwords[23:0];
                                    sub_beat  <= 3'd0;
                                    st        <= S_HOBJ_ALLOC_W;
                                end
                            end

                            H_OBJ_GET, H_OBJ_SET, H_OBJ_KEY_AT, H_OBJ_SETPROTO: begin
                                if (req_id >= MAX_HOBJ || req_id >= {19'd0, hobj_next}) begin
                                    finish(1'b0, V64_UNDEFINED, V64_UNDEFINED);
                                end else begin
                                    sub_beat <= 3'd0;
                                    mem_rd(HOBJ_DESC_BASE + {req_id[11:0], 3'b000}, S_HOBJ_RD_DESC);
                                end
                            end

                            default: finish(1'b0, V64_UNDEFINED, 64'd0);
                        endcase
                    end

                    // ── Shared HyperRAM Ack Wait ────────────────────────────
                    S_MEM_WAIT: begin
                        if (sram_ack) begin
                            sram_req <= 1'b0;
                            sram_we  <= 1'b0;
                            st       <= mem_ret;
                        end
                    end

                    // ════════════════════════════════════════════════════════
                    // TYPED ARRAY ENGINE
                    // ════════════════════════════════════════════════════════
                    S_TA_ALLOC_Z: begin
                        if (fill_idx >= fill_cnt) begin
                            finish(1'b1, v64_handle(V64_KIND_TYPED, 12'd1, id_q), 64'd0);
                        end else begin
                            fill_idx <= fill_idx + 24'd1;
                            mem_wr(cur_base + fill_idx, 16'd0, S_TA_ALLOC_Z);
                        end
                    end

                    S_TA_RD_DESC: if (ta_rd_wait) begin
                        ta_rd_wait <= 1'b0;
                    end else begin
                        logic [23:0] bword, elen;
                        logic [2:0]  ekind;
                        logic        boff;
                        bword = ta_rdata[23:0];
                        elen  = ta_rdata[47:24];
                        ekind = ta_rdata[50:48];
                        boff  = ta_rdata[51];
                        desc_q    <= ta_rdata;
                        cur_base  <= bword;
                        cur_len   <= elen;
                        ta_kind_q <= ekind;
                        ta_boff_q <= boff;

                        case (cmd_q)
                            H_TA_ALLOC: begin
                                // Clone/convert from source TypedArray descriptor in ta_rdata
                                logic [2:0]  dkind;
                                logic [24:0] nbytes, nwords;
                                dkind  = id_q[2:0];
                                nbytes = 25'(elen) << ta_shift(dkind);
                                nwords = (nbytes + 25'd1) >> 1;
                                if (ta_next >= MAX_TA ||
                                    (25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                end else begin
                                    ta_we      <= 1'b1;
                                    ta_waddr   <= ta_next[8:0];
                                    ta_wdata   <= {12'd1, 1'b0, dkind, elen, heap_bump};
                                    ta_valid[ta_next[8:0]] <= 1'b1;
                                    src_base   <= bword;
                                    ta_len2_q  <= elen;
                                    ta_kind2_q <= ekind;
                                    ta_boff2_q <= boff;
                                    cur_base   <= heap_bump;
                                    cur_len    <= elen;
                                    ta_kind_q  <= dkind;
                                    ta_boff_q  <= 1'b0;
                                    heap_bump  <= heap_bump + nwords[23:0];
                                    id_q       <= {22'd0, ta_next};
                                    ta_next    <= ta_next + 10'd1;
                                    arg0_q     <= 32'd0;
                                    fill_idx   <= 24'd0;
                                    fill_cnt   <= elen;
                                    if (elen == 24'd0)
                                        finish(1'b1, v64_handle(V64_KIND_TYPED, 12'd1, {22'd0, ta_next}), 64'd0);
                                    else
                                        st <= S_TA_COPY_LOOP_R;
                                end
                            end

                            H_TA_META: begin
                                case (arg0_q[2:0])
                                    3'd0: finish(1'b1, v64_uint32_number({8'd0, elen}), 64'd0);
                                    3'd1: finish(1'b1, v64_uint32_number({8'd0, elen} << ta_shift(ekind)), 64'd0);
                                    3'd2: finish(1'b1, v64_int32_number({28'd0, ta_bpe(ekind)}), 64'd0);
                                    3'd3: finish(1'b1, v64_int32_number({31'd0, boff}), 64'd0);
                                    default: finish(1'b1, v64_int32_number({29'd0, ekind}), 64'd0);
                                endcase
                            end

                            H_TA_GET: begin
                                if (arg0_q[31] || arg0_q >= {8'd0, elen}) begin
                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                end else begin
                                    logic [24:0] bofs;
                                    bofs = (25'(arg0_q[23:0]) << ta_shift(ekind)) + {24'd0, boff};
                                    byte_hi_q <= bofs[0];
                                    new_base  <= bword + bofs[24:1];
                                    sub_beat  <= 3'd0;
                                    mem_rd(bword + bofs[24:1], S_TA_GET_W);
                                end
                            end

                            H_TA_SET: begin
                                if (arg0_q[31] || arg0_q >= {8'd0, elen}) begin
                                    finish(1'b1, val_q, 64'd0); // OOB set is a no-op
                                end else begin
                                    logic [24:0] bofs;
                                    logic [63:0] enc;
                                    bofs = (25'(arg0_q[23:0]) << ta_shift(ekind)) + {24'd0, boff};
                                    enc  = encode_ta_val(ekind, val_q);
                                    byte_hi_q <= bofs[0];
                                    new_base  <= bword + bofs[24:1];
                                    wbuf64_q  <= enc;
                                    sub_beat  <= 3'd0;
                                    if (ekind == 3'd0 || ekind == 3'd1) begin
                                        // 8-bit element: read-modify-write 16-bit word
                                        mem_rd(bword + bofs[24:1], S_TA_SET_RMW);
                                    end else begin
                                        mem_wr(bword + bofs[24:1], enc[15:0], S_TA_SET_W);
                                    end
                                end
                            end

                            H_TA_FILL: begin
                                logic [23:0] s_idx, e_idx;
                                logic signed [31:0] s_adj, e_adj;
                                s_adj = arg0_q[31] ? ($signed({8'd0, elen}) + $signed(arg0_q)) : $signed(arg0_q);
                                e_adj = arg1_q[31] ? ($signed({8'd0, elen}) + $signed(arg1_q)) : $signed(arg1_q);
                                s_idx = (s_adj < 0) ? 24'd0 : (s_adj >= $signed({8'd0, elen}) ? elen : s_adj[23:0]);
                                e_idx = (e_adj < 0) ? 24'd0 : (e_adj >= $signed({8'd0, elen}) ? elen : e_adj[23:0]);
                                wbuf64_q <= encode_ta_val(ekind, val_q);
                                fill_idx <= s_idx;
                                fill_cnt <= e_idx;
                                sub_beat <= 3'd0;
                                if (s_idx >= e_idx)
                                    finish(1'b1, v64_handle(V64_KIND_TYPED, desc_q[63:52], id_q), 64'd0);
                                else
                                    st <= S_TA_FILL_LOOP;
                            end

                            H_TA_SUBARRAY: begin
                                logic [23:0] s_idx, e_idx, slen;
                                logic signed [31:0] s_adj, e_adj;
                                logic [24:0] bofs;
                                s_adj = arg0_q[31] ? ($signed({8'd0, elen}) + $signed(arg0_q)) : $signed(arg0_q);
                                e_adj = arg1_q[31] ? ($signed({8'd0, elen}) + $signed(arg1_q)) : $signed(arg1_q);
                                s_idx = (s_adj < 0) ? 24'd0 : (s_adj >= $signed({8'd0, elen}) ? elen : s_adj[23:0]);
                                e_idx = (e_adj < 0) ? 24'd0 : (e_adj >= $signed({8'd0, elen}) ? elen : e_adj[23:0]);
                                slen  = (e_idx > s_idx) ? (e_idx - s_idx) : 24'd0;
                                bofs  = (25'(s_idx) << ta_shift(ekind)) + {24'd0, boff};
                                if (ta_next >= MAX_TA) begin
                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                end else begin
                                    ta_we    <= 1'b1;
                                    ta_waddr <= ta_next[8:0];
                                    ta_wdata <= {12'd1, bofs[0], ekind, slen, bword + bofs[24:1]};
                                    ta_valid[ta_next[8:0]] <= 1'b1;
                                    ta_next  <= ta_next + 10'd1;
                                    finish(1'b1, v64_handle(V64_KIND_TYPED, 12'd1, {22'd0, ta_next}), 64'd0);
                                end
                            end

                            H_TA_COPY: begin
                                if (arg1_q >= MAX_TA || !ta_valid[arg1_q[8:0]]) begin
                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                end else begin
                                    ta_raddr   <= arg1_q[8:0];
                                    ta_rd_wait <= 1'b1;
                                    st         <= S_TA_COPY_RD_SRC;
                                end
                            end

                            default: finish(1'b0, V64_UNDEFINED, 64'd0);
                        endcase
                    end

                    S_TA_GET_W: begin
                        case (ta_kind_q)
                            3'd0, 3'd1: begin
                                logic [7:0] b8;
                                b8 = byte_hi_q ? sram_rdata[15:8] : sram_rdata[7:0];
                                finish(1'b1, decode_ta_val(ta_kind_q, {56'd0, b8}), 64'd0);
                            end
                            3'd2, 3'd3: begin
                                finish(1'b1, decode_ta_val(ta_kind_q, {48'd0, sram_rdata}), 64'd0);
                            end
                            3'd4, 3'd5, 3'd6: begin
                                if (sub_beat == 3'd0) begin
                                    rd_w0    <= sram_rdata;
                                    sub_beat <= 3'd1;
                                    mem_rd(new_base + 24'd1, S_TA_GET_W);
                                end else begin
                                    finish(1'b1, decode_ta_val(ta_kind_q, {32'd0, sram_rdata, rd_w0}), 64'd0);
                                end
                            end
                            default: begin // Float64 (4 words)
                                case (sub_beat)
                                    3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(new_base + 24'd1, S_TA_GET_W); end
                                    3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(new_base + 24'd2, S_TA_GET_W); end
                                    3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(new_base + 24'd3, S_TA_GET_W); end
                                    default: finish(1'b1, decode_ta_val(3'd7, {sram_rdata, rd_w2, rd_w1, rd_w0}), 64'd0);
                                endcase
                            end
                        endcase
                    end

                    S_TA_SET_RMW: begin
                        logic [15:0] patched;
                        patched = byte_hi_q ? {wbuf64_q[7:0], sram_rdata[7:0]}
                                            : {sram_rdata[15:8], wbuf64_q[7:0]};
                        mem_wr(new_base, patched, S_TA_SET_W);
                    end

                    S_TA_SET_W: begin
                        if (ta_kind_q <= 3'd3) begin
                            if (cmd_q == H_TA_FILL) begin
                                fill_idx <= fill_idx + 24'd1;
                                st       <= S_TA_FILL_LOOP;
                            end else if (cmd_q == H_TA_COPY || cmd_q == H_TA_ALLOC) begin
                                fill_idx <= fill_idx + 24'd1;
                                st       <= S_TA_COPY_LOOP_R;
                            end else begin
                                finish(1'b1, val_q, 64'd0);
                            end
                        end else if (ta_kind_q <= 3'd6) begin
                            if (sub_beat == 3'd0) begin
                                sub_beat <= 3'd1;
                                mem_wr(new_base + 24'd1, wbuf64_q[31:16], S_TA_SET_W);
                            end else if (cmd_q == H_TA_FILL) begin
                                fill_idx <= fill_idx + 24'd1;
                                sub_beat <= 3'd0;
                                st       <= S_TA_FILL_LOOP;
                            end else if (cmd_q == H_TA_COPY || cmd_q == H_TA_ALLOC) begin
                                fill_idx <= fill_idx + 24'd1;
                                sub_beat <= 3'd0;
                                st       <= S_TA_COPY_LOOP_R;
                            end else begin
                                finish(1'b1, val_q, 64'd0);
                            end
                        end else begin
                            case (sub_beat)
                                3'd0: begin sub_beat <= 3'd1; mem_wr(new_base + 24'd1, wbuf64_q[31:16], S_TA_SET_W); end
                                3'd1: begin sub_beat <= 3'd2; mem_wr(new_base + 24'd2, wbuf64_q[47:32], S_TA_SET_W); end
                                3'd2: begin sub_beat <= 3'd3; mem_wr(new_base + 24'd3, wbuf64_q[63:48], S_TA_SET_W); end
                                default: begin
                                    if (cmd_q == H_TA_FILL) begin
                                        fill_idx <= fill_idx + 24'd1;
                                        sub_beat <= 3'd0;
                                        st       <= S_TA_FILL_LOOP;
                                    end else if (cmd_q == H_TA_COPY || cmd_q == H_TA_ALLOC) begin
                                        fill_idx <= fill_idx + 24'd1;
                                        sub_beat <= 3'd0;
                                        st       <= S_TA_COPY_LOOP_R;
                                    end else begin
                                        finish(1'b1, val_q, 64'd0);
                                    end
                                end
                            endcase
                        end
                    end

                    S_TA_FILL_LOOP: begin
                        if (fill_idx >= fill_cnt) begin
                            finish(1'b1, v64_handle(V64_KIND_TYPED, desc_q[63:52], id_q), 64'd0);
                        end else begin
                            logic [24:0] bofs;
                            bofs = (25'(fill_idx) << ta_shift(ta_kind_q)) + {24'd0, ta_boff_q};
                            byte_hi_q <= bofs[0];
                            new_base  <= cur_base + bofs[24:1];
                            sub_beat  <= 3'd0;
                            if (ta_kind_q == 3'd0 || ta_kind_q == 3'd1)
                                mem_rd(cur_base + bofs[24:1], S_TA_SET_RMW);
                            else
                                mem_wr(cur_base + bofs[24:1], wbuf64_q[15:0], S_TA_SET_W);
                        end
                    end

                    S_TA_COPY_RD_SRC: if (ta_rd_wait) begin
                        ta_rd_wait <= 1'b0;
                    end else begin
                        src_base   <= ta_rdata[23:0];
                        ta_len2_q  <= ta_rdata[47:24];
                        ta_kind2_q <= ta_rdata[50:48];
                        ta_boff2_q <= ta_rdata[51];
                        fill_idx   <= 24'd0;
                        // Clamp copy count to dst remaining space
                        if (arg0_q >= {8'd0, cur_len})
                            finish(1'b1, V64_UNDEFINED, 64'd0);
                        else begin
                            logic [23:0] rem;
                            rem = cur_len - arg0_q[23:0];
                            fill_cnt <= (ta_rdata[47:24] < rem) ? ta_rdata[47:24] : rem;
                            st       <= S_TA_COPY_LOOP_R;
                        end
                    end

                    S_TA_COPY_LOOP_R: begin
                        if (fill_idx >= fill_cnt) begin
                            finish(1'b1,
                                (cmd_q == H_TA_ALLOC)
                                    ? v64_handle(V64_KIND_TYPED, 12'd1, id_q)
                                    : V64_UNDEFINED,
                                64'd0);
                        end else begin
                            logic [24:0] sbofs;
                            sbofs = (25'(fill_idx) << ta_shift(ta_kind2_q)) + {24'd0, ta_boff2_q};
                            byte_hi_q <= sbofs[0];
                            new_base  <= src_base + sbofs[24:1];
                            sub_beat  <= 3'd0;
                            mem_rd(src_base + sbofs[24:1], S_TA_COPY_LOOP_W);
                        end
                    end

                    S_TA_COPY_LOOP_W: begin
                        // Finish reading src element, convert via Value64, then write to dst
                        logic done_rd;
                        logic [63:0] raw_src, v64_elem;
                        done_rd = 1'b0;
                        raw_src = 64'd0;
                        case (ta_kind2_q)
                            3'd0, 3'd1: begin
                                raw_src = {56'd0, byte_hi_q ? sram_rdata[15:8] : sram_rdata[7:0]};
                                done_rd = 1'b1;
                            end
                            3'd2, 3'd3: begin
                                raw_src = {48'd0, sram_rdata};
                                done_rd = 1'b1;
                            end
                            3'd4, 3'd5, 3'd6: begin
                                if (sub_beat == 3'd0) begin
                                    rd_w0 <= sram_rdata; sub_beat <= 3'd1;
                                    mem_rd(new_base + 24'd1, S_TA_COPY_LOOP_W);
                                end else begin
                                    raw_src = {32'd0, sram_rdata, rd_w0};
                                    done_rd = 1'b1;
                                end
                            end
                            default: begin
                                case (sub_beat)
                                    3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(new_base + 24'd1, S_TA_COPY_LOOP_W); end
                                    3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(new_base + 24'd2, S_TA_COPY_LOOP_W); end
                                    3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(new_base + 24'd3, S_TA_COPY_LOOP_W); end
                                    default: begin raw_src = {sram_rdata, rd_w2, rd_w1, rd_w0}; done_rd = 1'b1; end
                                endcase
                            end
                        endcase
                        if (done_rd) begin
                            logic [24:0] dbofs;
                            logic [23:0] didx;
                            didx  = arg0_q[23:0] + fill_idx;
                            dbofs = (25'(didx) << ta_shift(ta_kind_q)) + {24'd0, ta_boff_q};
                            v64_elem = decode_ta_val(ta_kind2_q, raw_src);
                            wbuf64_q <= encode_ta_val(ta_kind_q, v64_elem);
                            byte_hi_q <= dbofs[0];
                            new_base  <= cur_base + dbofs[24:1];
                            sub_beat  <= 3'd0;
                            if (ta_kind_q == 3'd0 || ta_kind_q == 3'd1)
                                mem_rd(cur_base + dbofs[24:1], S_TA_SET_RMW);
                            else
                                mem_wr(cur_base + dbofs[24:1], encode_ta_val(ta_kind_q, v64_elem)[15:0], S_TA_SET_W);
                        end
                    end

                    // ════════════════════════════════════════════════════════
                    // HYPERRAM OVERFLOW ARRAY ENGINE
                    // Descriptor (4 words at HARR_DESC_BASE + hid*4):
                    //   w0 = base[15:0], w1 = {8'd0, base[23:16]}, w2 = len[15:0], w3 = cap[15:0]
                    // ════════════════════════════════════════════════════════
                    S_HARR_ALLOC_W: begin
                        case (sub_beat)
                            3'd0: begin sub_beat <= 3'd1; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b00}, cur_base[15:0], S_HARR_ALLOC_W); end
                            3'd1: begin sub_beat <= 3'd2; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b01}, {8'd0, cur_base[23:16]}, S_HARR_ALLOC_W); end
                            3'd2: begin sub_beat <= 3'd3; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b10}, cur_len[15:0], S_HARR_ALLOC_W); end
                            default: begin
                                sub_beat <= 3'd0;
                                fill_idx <= 24'd0;
                                mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b11}, cur_cap[15:0],
                                       (cur_len == 24'd0) ? S_HARR_ALLOC_FILL : S_HARR_ALLOC_FILL);
                            end
                        endcase
                    end

                    S_HARR_ALLOC_FILL: begin
                        if (fill_idx >= cur_len) begin
                            finish(1'b1, {32'd0, id_q}, 64'd0);
                        end else begin
                            logic [23:0] eaddr;
                            eaddr = cur_base + {fill_idx[21:0], 2'b00};
                            case (sub_beat)
                                3'd0: begin sub_beat <= 3'd1; mem_wr(eaddr,         V64_UNDEFINED[15:0],  S_HARR_ALLOC_FILL); end
                                3'd1: begin sub_beat <= 3'd2; mem_wr(eaddr + 24'd1, V64_UNDEFINED[31:16], S_HARR_ALLOC_FILL); end
                                3'd2: begin sub_beat <= 3'd3; mem_wr(eaddr + 24'd2, V64_UNDEFINED[47:32], S_HARR_ALLOC_FILL); end
                                default: begin
                                    sub_beat <= 3'd0;
                                    fill_idx <= fill_idx + 24'd1;
                                    mem_wr(eaddr + 24'd3, V64_UNDEFINED[63:48], S_HARR_ALLOC_FILL);
                                end
                            endcase
                        end
                    end

                    S_HARR_RD_DESC: begin
                        case (sub_beat)
                            3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(HARR_DESC_BASE + {id_q[11:0], 2'b01}, S_HARR_RD_DESC); end
                            3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(HARR_DESC_BASE + {id_q[11:0], 2'b10}, S_HARR_RD_DESC); end
                            3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(HARR_DESC_BASE + {id_q[11:0], 2'b11}, S_HARR_RD_DESC); end
                            default: begin
                                logic [23:0] abase, alen, acap;
                                abase = {rd_w1[7:0], rd_w0};
                                alen  = {8'd0, rd_w2};
                                acap  = {8'd0, sram_rdata};
                                cur_base <= abase;
                                cur_len  <= alen;
                                cur_cap  <= acap;
                                sub_beat <= 3'd0;

                                case (cmd_q)
                                    H_ARR_LEN: begin
                                        finish(1'b1, {40'd0, alen}, 64'd0);
                                    end
                                    H_ARR_GET: begin
                                        if (arg0_q[31] || arg0_q >= {8'd0, alen}) begin
                                            finish(1'b0, V64_UNDEFINED, 64'd0);
                                        end else begin
                                            new_base <= abase + {arg0_q[21:0], 2'b00};
                                            mem_rd(abase + {arg0_q[21:0], 2'b00}, S_HARR_RD_VAL);
                                        end
                                    end
                                    H_ARR_POP: begin
                                        if (alen == 24'd0) begin
                                            finish(1'b0, V64_UNDEFINED, 64'd0);
                                        end else begin
                                            cur_len  <= alen - 24'd1;
                                            new_base <= abase + {2'b00, alen[19:0] - 20'd1, 2'b00};
                                            mem_rd(abase + {2'b00, alen[19:0] - 20'd1, 2'b00}, S_HARR_POP_RD);
                                        end
                                    end
                                    H_ARR_SET, H_ARR_PUSH: begin
                                        logic [23:0] tidx;
                                        tidx = (cmd_q == H_ARR_PUSH) ? alen : arg0_q[23:0];
                                        if ((cmd_q == H_ARR_SET && arg0_q[31:16] != 16'd0) || tidx >= 24'd65535) begin
                                            finish(1'b0, V64_UNDEFINED, 64'd0);
                                        end else begin
                                            arg0_q <= {8'd0, tidx};
                                            if (tidx >= acap) begin
                                                // Grow capacity 2x (or to next power of 2 >= tidx+1)
                                                logic [15:0] ncap;
                                                logic [24:0] nwords;
                                                ncap   = next_cap16(tidx[15:0] + 16'd1);
                                                nwords = {7'd0, ncap, 2'b00};
                                                if ((25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                                    finish(1'b0, V64_UNDEFINED, 64'd0);
                                                end else begin
                                                    new_base    <= heap_bump;
                                                    new_cap     <= {8'd0, ncap};
                                                    heap_bump   <= heap_bump + nwords[23:0];
                                                    copy_word_i <= 25'd0;
                                                    copy_word_n <= {7'd0, alen[15:0], 2'b00};
                                                    st          <= S_HARR_GROW_CPY_R;
                                                end
                                            end else if (tidx > alen) begin
                                                fill_idx <= alen;
                                                fill_cnt <= tidx;
                                                st       <= S_HARR_GAP_FILL;
                                            end else begin
                                                new_base <= abase + {tidx[21:0], 2'b00};
                                                wbuf64_q <= val_q;
                                                mem_wr(abase + {tidx[21:0], 2'b00}, val_q[15:0], S_HARR_WR_VAL);
                                            end
                                        end
                                    end
                                    H_ARR_SETLEN: begin
                                        logic [15:0] nlen;
                                        nlen = arg0_q[15:0];
                                        if (arg0_q[31:16] != 16'd0) begin
                                            finish(1'b0, V64_UNDEFINED, 64'd0);
                                        end else if ({8'd0, nlen} <= alen) begin
                                            cur_len  <= {8'd0, nlen};
                                            sub_beat <= 3'd2;
                                            mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b10}, nlen, S_HARR_WR_DESC);
                                        end else if ({8'd0, nlen} > acap) begin
                                            logic [15:0] ncap;
                                            logic [24:0] nwords;
                                            ncap   = next_cap16(nlen);
                                            nwords = {7'd0, ncap, 2'b00};
                                            if ((25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                                finish(1'b0, V64_UNDEFINED, 64'd0);
                                            end else begin
                                                new_base    <= heap_bump;
                                                new_cap     <= {8'd0, ncap};
                                                heap_bump   <= heap_bump + nwords[23:0];
                                                copy_word_i <= 25'd0;
                                                copy_word_n <= {7'd0, alen[15:0], 2'b00};
                                                st          <= S_HARR_GROW_CPY_R;
                                            end
                                        end else begin
                                            fill_idx <= alen;
                                            fill_cnt <= {8'd0, nlen};
                                            st       <= S_HARR_GAP_FILL;
                                        end
                                    end
                                    default: finish(1'b0, V64_UNDEFINED, 64'd0);
                                endcase
                            end
                        endcase
                    end

                    S_HARR_RD_VAL: begin
                        case (sub_beat)
                            3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(new_base + 24'd1, S_HARR_RD_VAL); end
                            3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(new_base + 24'd2, S_HARR_RD_VAL); end
                            3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(new_base + 24'd3, S_HARR_RD_VAL); end
                            default: finish(1'b1, {sram_rdata, rd_w2, rd_w1, rd_w0}, 64'd0);
                        endcase
                    end

                    S_HARR_POP_RD: begin
                        case (sub_beat)
                            3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(new_base + 24'd1, S_HARR_POP_RD); end
                            3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(new_base + 24'd2, S_HARR_POP_RD); end
                            3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(new_base + 24'd3, S_HARR_POP_RD); end
                            default: begin
                                buf64_q  <= {sram_rdata, rd_w2, rd_w1, rd_w0};
                                sub_beat <= 3'd2;
                                mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b10}, cur_len[15:0], S_HARR_WR_DESC);
                            end
                        endcase
                    end

                    S_HARR_GROW_CPY_R: begin
                        if (copy_word_i >= copy_word_n) begin
                            cur_base <= new_base;
                            cur_cap  <= new_cap;
                            sub_beat <= 3'd0;
                            if (cmd_q == H_ARR_SETLEN) begin
                                fill_idx <= cur_len;
                                fill_cnt <= {8'd0, arg0_q[15:0]};
                                st       <= S_HARR_GAP_FILL;
                            end else if (arg0_q[23:0] > cur_len) begin
                                fill_idx <= cur_len;
                                fill_cnt <= arg0_q[23:0];
                                st       <= S_HARR_GAP_FILL;
                            end else begin
                                new_base <= new_base + {arg0_q[21:0], 2'b00};
                                wbuf64_q <= val_q;
                                mem_wr(new_base + {arg0_q[21:0], 2'b00}, val_q[15:0], S_HARR_WR_VAL);
                            end
                        end else begin
                            mem_rd(cur_base + copy_word_i[23:0], S_HARR_GROW_CPY_W);
                        end
                    end

                    S_HARR_GROW_CPY_W: begin
                        copy_word_i <= copy_word_i + 25'd1;
                        mem_wr(new_base + copy_word_i[23:0], sram_rdata, S_HARR_GROW_CPY_R);
                    end

                    S_HARR_GAP_FILL: begin
                        if (fill_idx >= fill_cnt) begin
                            sub_beat <= 3'd0;
                            if (cmd_q == H_ARR_SETLEN) begin
                                cur_len <= fill_cnt;
                                st      <= S_HARR_WR_DESC;
                            end else begin
                                new_base <= cur_base + {arg0_q[21:0], 2'b00};
                                wbuf64_q <= val_q;
                                mem_wr(cur_base + {arg0_q[21:0], 2'b00}, val_q[15:0], S_HARR_WR_VAL);
                            end
                        end else begin
                            logic [23:0] eaddr;
                            eaddr = cur_base + {fill_idx[21:0], 2'b00};
                            case (sub_beat)
                                3'd0: begin sub_beat <= 3'd1; mem_wr(eaddr,         V64_UNDEFINED[15:0],  S_HARR_GAP_FILL); end
                                3'd1: begin sub_beat <= 3'd2; mem_wr(eaddr + 24'd1, V64_UNDEFINED[31:16], S_HARR_GAP_FILL); end
                                3'd2: begin sub_beat <= 3'd3; mem_wr(eaddr + 24'd2, V64_UNDEFINED[47:32], S_HARR_GAP_FILL); end
                                default: begin
                                    sub_beat <= 3'd0;
                                    fill_idx <= fill_idx + 24'd1;
                                    mem_wr(eaddr + 24'd3, V64_UNDEFINED[63:48], S_HARR_GAP_FILL);
                                end
                            endcase
                        end
                    end

                    S_HARR_WR_VAL: begin
                        case (sub_beat)
                            3'd0: begin sub_beat <= 3'd1; mem_wr(new_base + 24'd1, wbuf64_q[31:16], S_HARR_WR_VAL); end
                            3'd1: begin sub_beat <= 3'd2; mem_wr(new_base + 24'd2, wbuf64_q[47:32], S_HARR_WR_VAL); end
                            3'd2: begin sub_beat <= 3'd3; mem_wr(new_base + 24'd3, wbuf64_q[63:48], S_HARR_WR_VAL); end
                            default: begin
                                if (arg0_q[23:0] + 24'd1 > cur_len)
                                    cur_len <= arg0_q[23:0] + 24'd1;
                                sub_beat <= 3'd0;
                                st       <= S_HARR_WR_DESC;
                            end
                        endcase
                    end

                    S_HARR_WR_DESC: begin
                        if (cmd_q == H_ARR_POP) begin
                            finish(1'b1, buf64_q, 64'd0);
                        end else if (cmd_q == H_ARR_SETLEN && sub_beat == 3'd2) begin
                            finish(1'b1, {40'd0, cur_len}, 64'd0);
                        end else begin
                            case (sub_beat)
                                3'd0: begin sub_beat <= 3'd1; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b00}, cur_base[15:0], S_HARR_WR_DESC); end
                                3'd1: begin sub_beat <= 3'd2; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b01}, {8'd0, cur_base[23:16]}, S_HARR_WR_DESC); end
                                3'd2: begin sub_beat <= 3'd3; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b10}, cur_len[15:0], S_HARR_WR_DESC); end
                                3'd3: begin sub_beat <= 3'd4; mem_wr(HARR_DESC_BASE + {id_q[11:0], 2'b11}, cur_cap[15:0], S_HARR_WR_DESC); end
                                default: begin
                                    if (cmd_q == H_ARR_PUSH || cmd_q == H_ARR_SETLEN)
                                        finish(1'b1, {40'd0, cur_len}, 64'd0);
                                    else
                                        finish(1'b1, val_q, 64'd0);
                                end
                            endcase
                        end
                    end

                    // ════════════════════════════════════════════════════════
                    // HYPERRAM OVERFLOW OBJECT ENGINE
                    // Descriptor (8 words at HOBJ_DESC_BASE + hoid*8):
                    //   w0=base[15:0], w1={8'd0,base[23:16]}, w2=len[15:0], w3=cap[15:0],
                    //   w4..w7 = proto[63:0]
                    // Slot i (5 words at base + i*5): {key[15:0], val[63:0]}
                    // ════════════════════════════════════════════════════════
                    S_HOBJ_ALLOC_W: begin
                        logic [23:0] da;
                        da = HOBJ_DESC_BASE + {id_q[11:0], 3'b000};
                        case (sub_beat)
                            3'd0: begin sub_beat <= 3'd1; mem_wr(da + 24'd0, cur_base[15:0], S_HOBJ_ALLOC_W); end
                            3'd1: begin sub_beat <= 3'd2; mem_wr(da + 24'd1, {8'd0, cur_base[23:16]}, S_HOBJ_ALLOC_W); end
                            3'd2: begin sub_beat <= 3'd3; mem_wr(da + 24'd2, 16'd0, S_HOBJ_ALLOC_W); end
                            3'd3: begin sub_beat <= 3'd4; mem_wr(da + 24'd3, 16'd16, S_HOBJ_ALLOC_W); end
                            3'd4: begin sub_beat <= 3'd5; mem_wr(da + 24'd4, proto_q[15:0],  S_HOBJ_ALLOC_W); end
                            3'd5: begin sub_beat <= 3'd6; mem_wr(da + 24'd5, proto_q[31:16], S_HOBJ_ALLOC_W); end
                            3'd6: begin sub_beat <= 3'd7; mem_wr(da + 24'd6, proto_q[47:32], S_HOBJ_ALLOC_W); end
                            default: begin
                                mem_wr(da + 24'd7, proto_q[63:48], S_HOBJ_WR_DESC);
                                sub_beat <= 3'd7;
                            end
                        endcase
                    end

                    S_HOBJ_RD_DESC: begin
                        logic [23:0] da;
                        da = HOBJ_DESC_BASE + {id_q[11:0], 3'b000};
                        case (sub_beat)
                            3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(da + 24'd1, S_HOBJ_RD_DESC); end
                            3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(da + 24'd2, S_HOBJ_RD_DESC); end
                            3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(da + 24'd3, S_HOBJ_RD_DESC); end
                            3'd3: begin rd_w3 <= sram_rdata; sub_beat <= 3'd4; mem_rd(da + 24'd4, S_HOBJ_RD_DESC); end
                            3'd4: begin proto_q[15:0]  <= sram_rdata; sub_beat <= 3'd5; mem_rd(da + 24'd5, S_HOBJ_RD_DESC); end
                            3'd5: begin proto_q[31:16] <= sram_rdata; sub_beat <= 3'd6; mem_rd(da + 24'd6, S_HOBJ_RD_DESC); end
                            3'd6: begin proto_q[47:32] <= sram_rdata; sub_beat <= 3'd7; mem_rd(da + 24'd7, S_HOBJ_RD_DESC); end
                            default: begin
                                logic [23:0] obase, olen, ocap;
                                obase = {rd_w1[7:0], rd_w0};
                                olen  = {8'd0, rd_w2};
                                ocap  = {8'd0, rd_w3};
                                proto_q[63:48] <= sram_rdata;
                                cur_base <= obase;
                                cur_len  <= olen;
                                cur_cap  <= ocap;
                                sub_beat <= 3'd0;

                                case (cmd_q)
                                    H_OBJ_SETPROTO: begin
                                        proto_q  <= val_q;
                                        sub_beat <= 3'd4;
                                        st       <= S_HOBJ_WR_DESC;
                                    end
                                    H_OBJ_KEY_AT: begin
                                        if (arg0_q >= {8'd0, olen}) begin
                                            finish(1'b0, 64'd0, {48'd0, olen[15:0]});
                                        end else begin
                                            logic [23:0] saddr;
                                            saddr = obase + ({arg0_q[21:0], 2'b00} + arg0_q[23:0]); // idx * 5
                                            mem_rd(saddr, S_HOBJ_KEY_AT_RD);
                                        end
                                    end
                                    H_OBJ_GET, H_OBJ_SET: begin
                                        scan_i   <= 24'd0;
                                        new_base <= obase;
                                        if (olen == 24'd0) begin
                                            if (cmd_q == H_OBJ_GET) begin
                                                finish(1'b0, V64_UNDEFINED, {sram_rdata, proto_q[47:0]});
                                            end else begin
                                                // Append at slot 0
                                                wbuf_k16 <= arg0_q[15:0];
                                                wbuf64_q <= val_q;
                                                cur_len  <= 24'd1;
                                                sub_beat <= 3'd0;
                                                mem_wr(obase, arg0_q[15:0], S_HOBJ_WR_SLOT);
                                            end
                                        end else begin
                                            mem_rd(obase, S_HOBJ_SCAN_KEY);
                                        end
                                    end
                                    default: finish(1'b0, V64_UNDEFINED, V64_UNDEFINED);
                                endcase
                            end
                        endcase
                    end

                    S_HOBJ_KEY_AT_RD: begin
                        finish(1'b1, {48'd0, sram_rdata}, {48'd0, cur_len[15:0]});
                    end

                    S_HOBJ_SCAN_KEY: begin
                        if (sram_rdata == arg0_q[15:0]) begin
                            // Key hit at new_base!
                            sub_beat <= 3'd0;
                            if (cmd_q == H_OBJ_GET) begin
                                mem_rd(new_base + 24'd1, S_HOBJ_SCAN_VAL);
                            end else begin
                                wbuf_k16 <= arg0_q[15:0];
                                wbuf64_q <= val_q;
                                mem_wr(new_base, arg0_q[15:0], S_HOBJ_WR_SLOT);
                            end
                        end else if (scan_i + 24'd1 < cur_len) begin
                            scan_i   <= scan_i + 24'd1;
                            new_base <= new_base + 24'd5;
                            mem_rd(new_base + 24'd5, S_HOBJ_SCAN_KEY);
                        end else begin
                            // Key miss
                            if (cmd_q == H_OBJ_GET) begin
                                finish(1'b0, V64_UNDEFINED, proto_q);
                            end else if (cur_len >= 24'd1024) begin
                                finish(1'b0, val_q, 64'd0);
                            end else if (cur_len >= cur_cap) begin
                                // Grow object property table 2x
                                logic [15:0] ncap;
                                logic [24:0] nwords;
                                ncap   = (cur_cap[15:0] >= 16'd512) ? 16'd1024 : (cur_cap[15:0] << 1);
                                nwords = 25'(ncap) * 25'd5;
                                if ((25'(heap_bump) + nwords) > 25'(HEAP_DATA_END)) begin
                                    finish(1'b0, val_q, 64'd0);
                                end else begin
                                    new_base    <= heap_bump;
                                    new_cap     <= {8'd0, ncap};
                                    heap_bump   <= heap_bump + nwords[23:0];
                                    copy_word_i <= 25'd0;
                                    copy_word_n <= 25'(cur_len[15:0]) * 25'd5;
                                    st          <= S_HOBJ_GROW_R;
                                end
                            end else begin
                                // Append at slot cur_len
                                new_base <= new_base + 24'd5;
                                cur_len  <= cur_len + 24'd1;
                                wbuf_k16 <= arg0_q[15:0];
                                wbuf64_q <= val_q;
                                sub_beat <= 3'd0;
                                mem_wr(new_base + 24'd5, arg0_q[15:0], S_HOBJ_WR_SLOT);
                            end
                        end
                    end

                    S_HOBJ_SCAN_VAL: begin
                        case (sub_beat)
                            3'd0: begin rd_w0 <= sram_rdata; sub_beat <= 3'd1; mem_rd(new_base + 24'd2, S_HOBJ_SCAN_VAL); end
                            3'd1: begin rd_w1 <= sram_rdata; sub_beat <= 3'd2; mem_rd(new_base + 24'd3, S_HOBJ_SCAN_VAL); end
                            3'd2: begin rd_w2 <= sram_rdata; sub_beat <= 3'd3; mem_rd(new_base + 24'd4, S_HOBJ_SCAN_VAL); end
                            default: finish(1'b1, {sram_rdata, rd_w2, rd_w1, rd_w0}, proto_q);
                        endcase
                    end

                    S_HOBJ_GROW_R: begin
                        if (copy_word_i >= copy_word_n) begin
                            cur_base <= new_base;
                            cur_cap  <= new_cap;
                            // Write new slot at new_base + copy_word_n
                            new_base <= new_base + copy_word_n[23:0];
                            cur_len  <= cur_len + 24'd1;
                            wbuf_k16 <= arg0_q[15:0];
                            wbuf64_q <= val_q;
                            sub_beat <= 3'd0;
                            mem_wr(new_base + copy_word_n[23:0], arg0_q[15:0], S_HOBJ_WR_SLOT);
                        end else begin
                            mem_rd(cur_base + copy_word_i[23:0], S_HOBJ_GROW_W);
                        end
                    end

                    S_HOBJ_GROW_W: begin
                        copy_word_i <= copy_word_i + 25'd1;
                        mem_wr(new_base + copy_word_i[23:0], sram_rdata, S_HOBJ_GROW_R);
                    end

                    S_HOBJ_WR_SLOT: begin
                        case (sub_beat)
                            3'd0: begin sub_beat <= 3'd1; mem_wr(new_base + 24'd1, wbuf64_q[15:0],  S_HOBJ_WR_SLOT); end
                            3'd1: begin sub_beat <= 3'd2; mem_wr(new_base + 24'd2, wbuf64_q[31:16], S_HOBJ_WR_SLOT); end
                            3'd2: begin sub_beat <= 3'd3; mem_wr(new_base + 24'd3, wbuf64_q[47:32], S_HOBJ_WR_SLOT); end
                            3'd3: begin sub_beat <= 3'd4; mem_wr(new_base + 24'd4, wbuf64_q[63:48], S_HOBJ_WR_SLOT); end
                            default: begin
                                sub_beat <= 3'd0;
                                st       <= S_HOBJ_WR_DESC;
                            end
                        endcase
                    end

                    S_HOBJ_WR_DESC: begin
                        logic [23:0] da;
                        da = HOBJ_DESC_BASE + {id_q[11:0], 3'b000};
                        if (cmd_q == H_OBJ_ALLOC) begin
                            finish(1'b1, {32'd0, id_q}, 64'd0);
                        end else if (cmd_q == H_OBJ_SETPROTO) begin
                            case (sub_beat)
                                3'd4: begin sub_beat <= 3'd5; mem_wr(da + 24'd4, proto_q[15:0],  S_HOBJ_WR_DESC); end
                                3'd5: begin sub_beat <= 3'd6; mem_wr(da + 24'd5, proto_q[31:16], S_HOBJ_WR_DESC); end
                                3'd6: begin sub_beat <= 3'd7; mem_wr(da + 24'd6, proto_q[47:32], S_HOBJ_WR_DESC); end
                                default: begin
                                    if (sub_beat == 3'd7) begin
                                        sub_beat <= 3'd0;
                                        mem_wr(da + 24'd7, proto_q[63:48], S_HOBJ_WR_DESC);
                                    end else
                                        finish(1'b1, proto_q, 64'd0);
                                end
                            endcase
                        end else begin
                            case (sub_beat)
                                3'd0: begin sub_beat <= 3'd1; mem_wr(da + 24'd0, cur_base[15:0], S_HOBJ_WR_DESC); end
                                3'd1: begin sub_beat <= 3'd2; mem_wr(da + 24'd1, {8'd0, cur_base[23:16]}, S_HOBJ_WR_DESC); end
                                3'd2: begin sub_beat <= 3'd3; mem_wr(da + 24'd2, cur_len[15:0], S_HOBJ_WR_DESC); end
                                3'd3: begin sub_beat <= 3'd4; mem_wr(da + 24'd3, cur_cap[15:0], S_HOBJ_WR_DESC); end
                                default: finish(1'b1, val_q, 64'd0);
                            endcase
                        end
                    end

                    default: st <= S_IDLE;
                endcase
            end
        end
    end
endmodule
