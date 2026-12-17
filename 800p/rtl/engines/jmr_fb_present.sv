// A registered canvas read precedes each write. Drain external bursts before reuse.
// Each block is consumed exactly once during the sweep. Each set bit copies
// 128 pixel pairs. A writer marking during snapshot starts the next frame.
module jmr_fb_present (
    input logic clk, rst_n, swap, refresh_all, front_pending,
    input logic dirty_block,
    output logic dirty_consume,
    output logic dirty_clear, busy,
    output logic [18:0] copy_raddr,
    output logic write_valid,
    output logic [17:0] write_address
);
    typedef enum logic [2:0] {IDLE, SETTLE, BLOCK_TEST, COPY, DRAIN} state_t;
    state_t state;
    logic queued, force_full, throttle;
    logic [1:0] wait_count;
    logic full_frame;
    logic [10:0] block_number;
    wire transfer=full_frame || dirty_block;
    assign dirty_consume=state==BLOCK_TEST && !throttle;
    logic [6:0] pair_number;
    assign busy = state != IDLE;
    assign dirty_clear = state == SETTLE && wait_count == 0;
    assign copy_raddr = {block_number,pair_number,1'b0};

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state <= IDLE;
            force_full <= 1;
            throttle <= 0;
            queued <= 0;
            write_valid <= 0;
        end else begin
            if (swap && busy) queued <= 1;
            if (throttle) begin
                write_valid <= 0;
                if (!write_valid && !front_pending) throttle <= 0;
            end else begin
            write_valid <= state == COPY;
            write_address <= {block_number,pair_number};
            if (state == COPY && &pair_number[4:0] &&
                (|pair_number[6:5])) throttle <= 1;
            case (state)
                IDLE: if (swap || queued) begin
                    queued <= 0;
                    wait_count <= 3;
                    state <= SETTLE;
                end
                SETTLE: if (wait_count != 0) wait_count <= wait_count-1'b1;
                    else begin
                        full_frame <= force_full || refresh_all;
                        force_full <= 0;
                        block_number <= 0;
                        state <= BLOCK_TEST;
                    end
                BLOCK_TEST: if (transfer) begin
                    pair_number <= 0;
                    state <= COPY;
                end
                COPY: pair_number <= pair_number+1'b1;
                DRAIN: state <= IDLE;
                default: state <= IDLE;
            endcase
            if ((state == BLOCK_TEST && !transfer) ||
                (state == COPY && pair_number == 127)) begin
                block_number <= block_number+1'b1;
                if (block_number == 1874) state <= DRAIN;
                else state <= BLOCK_TEST;
            end
            end
            if (refresh_all) force_full <= 1;
        end
    end
endmodule
