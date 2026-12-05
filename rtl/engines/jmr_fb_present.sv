// One registered canvas read feeds the private UltraRAM write port per clock.
// A 32-block group is loaded once per 8192 pixels. Each set bit copies
// 128 pixel pairs. A writer marking during snapshot starts the next frame.
module jmr_fb_present (
    input logic clk, rst_n, swap, refresh_all,
    input logic [1874:0] dirty_blocks,
    output logic dirty_clear, busy,
    output logic [18:0] copy_raddr,
    output logic write_valid,
    output logic [17:0] write_address
);
    typedef enum logic [2:0] {IDLE, SETTLE, GROUP_LOAD, BLOCK_TEST, COPY, DRAIN} state_t;
    state_t state;
    logic queued, force_full;
    logic [1:0] wait_count;
    logic [1874:0] snapshot;
    wire [1887:0] padded = {13'b0,snapshot};
    logic [10:0] block_number;
    logic [31:0] group_bits;
    logic [6:0] pair_number;
    assign busy = state != IDLE;
    assign dirty_clear = state == SETTLE && wait_count == 0;
    assign copy_raddr = {block_number,pair_number,1'b0};

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state <= IDLE;
            force_full <= 1;
            queued <= 0;
            write_valid <= 0;
        end else begin
            write_valid <= state == COPY;
            write_address <= {block_number,pair_number};
            if (swap && busy) queued <= 1;
            case (state)
                IDLE: if (swap || queued) begin
                    queued <= 0;
                    wait_count <= 3;
                    state <= SETTLE;
                end
                SETTLE: if (wait_count != 0) wait_count <= wait_count-1'b1;
                    else begin
                        snapshot <= (force_full || refresh_all) ? '1 : dirty_blocks;
                        force_full <= 0;
                        block_number <= 0;
                        state <= GROUP_LOAD;
                    end
                GROUP_LOAD: begin
                    group_bits <= padded[{block_number[10:5],5'b0}+:32];
                    state <= BLOCK_TEST;
                end
                BLOCK_TEST: if (group_bits[0]) begin
                    pair_number <= 0;
                    state <= COPY;
                end
                COPY: pair_number <= pair_number+1'b1;
                DRAIN: state <= IDLE;
                default: state <= IDLE;
            endcase
            if ((state == BLOCK_TEST && !group_bits[0]) ||
                (state == COPY && pair_number == 127)) begin
                block_number <= block_number+1'b1;
                group_bits <= group_bits >> 1;
                if (block_number == 1874) state <= DRAIN;
                else if (&block_number[4:0]) state <= GROUP_LOAD;
                else state <= BLOCK_TEST;
            end
            if (refresh_all) force_full <= 1;
        end
    end
endmodule
