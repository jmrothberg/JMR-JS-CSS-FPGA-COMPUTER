// Four object or eight array slots per aligned HyperRAM burst. A fabric edge between
// VM edges commits a hit. The VM sees the pre-write value, including when
// the read and write hit different lines mapping to the same index.
module jmr_slot_cache #(
    parameter integer WIDTH=80, AW=16, OFFSET=2,
    parameter integer INDEX=(WIDTH==80 ? 12 : 10),
    parameter integer DEPTH=(WIDTH==80 ? 3072 : (1<<INDEX)),
    parameter logic [24:0] BASE=25'h400000
)(
    input logic clk, rst_n, vm_ce, we,
    input logic [AW-1:0] ra, wa,
    input logic [WIDTH-1:0] wd,
    output logic [WIDTH-1:0] rd,
    output logic stall, req, wr,
    output logic [24:0] addr,
    output logic [511:0] data,
    input logic ack,
    input logic [511:0] result
);
    localparam integer N=DEPTH;
    localparam bit PACKED_OBJECTS=WIDTH==80;
    localparam integer LANES=1<<OFFSET;
    localparam integer TAG=AW-OFFSET;
    typedef logic [TAG-1:0] line_t;
    function automatic logic [INDEX-1:0] array_index(input line_t line_no);
        logic [INDEX-1:0] high;
        high=INDEX'(line_no >> INDEX);
        array_index=INDEX'(line_no) ^ high ^ (high<<2);
    endfunction
    // Object storage is sparse. Assign consecutive physical lines only
    // when written. Entry zero denotes an untouched line, always zero.
    // On wrap a stale directory pointer fails the full tag comparison.
    // The backing store then supplies that line to a new FIFO location.
    (* ram_style="block" *) logic [INDEX-1:0] directory[0:(1<<TAG)-1] /*verilator public_flat_rd*/;
    logic [INDEX-1:0] pointer, next_row=1;
    if(PACKED_OBJECTS) begin : init_map
        initial for(integer i=0;i<(1<<TAG);i++) directory[i]='0;
    end
    (* ram_style="block" *) logic [TAG+1:0] tags[0:N-1] /*verilator public_flat_rd*/;
    (* ram_style="block" *) logic [LANES*WIDTH-1:0] rows[0:N-1] /*verilator public_flat_rd*/;
    // The array cache uses a direct hash. A virgin index has no
    // evicted aliases, so its initial zero contents satisfy a cold read.
    initial for(integer i=0;i<N;i++) begin
        tags[i]='0;
        rows[i]='0;
    end
    typedef enum logic [2:0] {IDLE,CHECK,EVICT,FILL,SECOND,MAP,VICTIM,REPLACE} state_t;
    state_t state;
    logic [TAG+1:0] tag;
    logic [AW-1:0] saved_wa;
    logic [LANES*WIDTH-1:0] row;
    line_t key;
    logic [INDEX-1:0] idx;
    logic [OFFSET-1:0] lane;
    logic write_slot, second_access, write_only;
    logic [WIDTH-1:0] saved_wd;
    wire hit=PACKED_OBJECTS ? (idx==0 ? !write_slot : tag[TAG+1] && tag[TAG-1:0]==key)
                            : !tag[TAG+1] || tag[TAG-1:0]==key;
    wire cold=PACKED_OBJECTS && state==FILL && virgin;
    wire refill=state==FILL && (cold || ack);
    wire store=state==CHECK && hit && write_slot;
    line_t previous;
    logic recent, virgin;
    wire begin_op=vm_ce || state==SECOND;
    wire [TAG-1:0] incoming=state==SECOND ? saved_wa[AW-1:OFFSET] : ra[AW-1:OFFSET];
    wire bypass=recent && previous==incoming;
    // Probe the recent object row in parallel with the directory.
    // On a bypass miss MAP reads the correct row before CHECK, so the
    // speculative read is ignored. Keep the wide BRAM enable local.
    wire lookup=begin_op || (PACKED_OBJECTS && (state==MAP || state==VICTIM));
    wire [INDEX-1:0] lookup_idx=PACKED_OBJECTS ?
        (state==VICTIM ? next_row : state==MAP ? pointer : idx) : array_index(incoming);
    if(PACKED_OBJECTS) begin : map_access
        always_ff @(posedge clk) begin
            if(begin_op) pointer<=directory[incoming];
            if(rst_n && refill) begin
                directory[key]<=idx;
                next_row<=next_row==INDEX'(N-1) ? INDEX'(1) : next_row+1'b1;
            end
        end
    end
    assign stall=state!=IDLE && !(state==CHECK && hit && !second_access);
    // The fabric CHECK edge falls between two enabled VM edges. Register
    // the selected word here so the stack sees a single word instead of
    // a path through the BRAM, lane selector and refill mux. The bank
    // write at this edge must not change the read-first result. A second
    // write to a different line must leave that first result alone.
    always_ff @(posedge clk) begin
        if (state==CHECK && hit && !write_only)
            rd<=row[lane*WIDTH+:WIDTH];
        else if (refill && !write_only)
            rd<=cold ? '0 : result[lane*WIDTH+:WIDTH];
    end
    assign req=state==EVICT || (state==FILL && !cold);
    assign wr=state==EVICT;
    assign addr=BASE + (25'(wr ? tag[TAG-1:0] : key)<<5);
    assign data=512'(row);

    always_ff @(posedge clk) begin
        if(lookup) begin
            tag<=tags[lookup_idx];
            row<=rows[lookup_idx];
            idx<=lookup_idx;
        end
        if(rst_n && (store || refill)) tags[idx]<={1'b1,write_slot,key};
    end
    for(genvar i=0;i<LANES;i++) begin : bank
        wire change=write_slot && saved_wa[OFFSET-1:0]==i;
        always_ff @(posedge clk)
            if(rst_n && (refill || (store && change)))
                rows[idx][WIDTH*i+:WIDTH]<=change ? saved_wd : cold ? '0 : result[WIDTH*i+:WIDTH];
    end
    always_ff @(posedge clk) begin
        if(!rst_n) begin
            state<=IDLE;
            recent<=0;
            virgin<=0;
        end else case(state)
            IDLE: if(vm_ce) begin
                key<=ra[AW-1:OFFSET];
                lane<=ra[OFFSET-1:0];
                saved_wa<=wa;
                saved_wd<=wd;
                write_slot<=we && ra[AW-1:OFFSET]==wa[AW-1:OFFSET];
                second_access<=we && ra[AW-1:OFFSET]!=wa[AW-1:OFFSET];
                write_only<=0;
                previous<=incoming;
                recent<=1;
                state<=PACKED_OBJECTS && !bypass ? MAP : CHECK;
            end
            MAP: state<=CHECK;
            CHECK: if(!hit) begin
                       virgin<=PACKED_OBJECTS && idx==0;
                       state<=PACKED_OBJECTS ? VICTIM : (&tag[TAG+1:TAG] ? EVICT : FILL);
                   end
                   else state<=second_access ? SECOND : IDLE;
            VICTIM: state<=REPLACE;
            REPLACE: state<=(&tag[TAG+1:TAG]) ? EVICT : FILL;
            EVICT: if(ack) state<=FILL;
            FILL: if(refill) begin
                state<=second_access ? SECOND : IDLE;
            end
            SECOND: begin
                write_only<=1;
                key<=saved_wa[AW-1:OFFSET];
                second_access<=0;
                write_slot<=1;
                previous<=incoming;
                recent<=1;
                state<=PACKED_OBJECTS && !bypass ? MAP : CHECK;
            end
            default: state<=IDLE;
        endcase
    end
endmodule
