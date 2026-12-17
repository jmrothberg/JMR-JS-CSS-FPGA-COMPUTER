// Canvas-space absolute mouse samples -> ordered JavaScript events.
// Packet layout: {y[9], type[1:0], x[9:0], y[8:0], buttons[2:0], button[1:0],
//                 signed movementX[10:0], signed movementY[10:0]}.
// Types: 0 move, 1 down, 2 up, 3 primary click. DOM button numbering.
// Producers must hold/retry a sample until sample_ready. Six queue slots
// are reserved before accepting it, so no button edge is silently lost.
module jmr_mouse_events (
    input logic clk, rst_n,
    input logic sample_valid,
    output logic sample_ready,
    input logic [9:0] sample_x,
    input logic [9:0] sample_y,
    input logic [2:0] sample_buttons,
    output logic event_valid,
    output logic [48:0] event_data,
    input logic event_pop
);
    (* ram_style = "distributed" *) logic [48:0] fifo [0:63];
    logic [5:0] wp, rp;
    logic [6:0] count;
    logic [2:0] phase;
    logic [9:0] old_x, x;
    logic [9:0] old_y, y;
    logic [2:0] old_buttons, buttons, changed;
    logic signed [10:0] dx, dy;
    // Keep short paths intact. During a long JS frame, leave FIFO room
    // for button events. Hold just the latest excess motion in x/y/dx/dy.
    // old_x/y stay at the last committed point so the next movement spans
    // the full displacement, including when a button ends the motion.
    // Preserve a short drag path for drawing clients. With no button
    // held, prefer the current pointer to a queue of stale hover events.
    wire [6:0] motion_limit = old_buttons != 0 ? 7'd4 : 7'd2;
    logic motion_pending;
    wire defer_motion = count >= motion_limit && changed == 0;
    logic enqueue;
    logic [48:0] enqueue_data;
    logic pop_q;
    // Registered first word: queue RAM selection no longer reaches VM dispatch.
    logic [48:0] head_q;
    wire dequeue = event_pop && !pop_q && event_valid;
    // Build 96: event_valid is a flop kept equal to (count != 0) (same
    // clock, no latency) so the VM's dispatch sees a register, not a compare.
    logic valid_q;
    assign event_valid = valid_q;
    assign event_data = head_q;
    assign sample_ready = phase == 0 && count <= 58;
    always_comb begin
        enqueue = 0;
        enqueue_data = 0;
        case (phase)
            1: if (!defer_motion && (dx != 0 || dy != 0)) begin
                enqueue = 1;
                enqueue_data = {y[9],2'd0,x,y[8:0],old_buttons,2'd0,dx,dy};
            end
            2: if (changed[0]) begin
                enqueue = 1;
                enqueue_data = {y[9],buttons[0] ? 2'd1 : 2'd2,x,y[8:0],buttons,2'd0,22'd0};
            end
            3: if (changed[0] && !buttons[0]) begin
                enqueue = 1;
                enqueue_data = {y[9],2'd3,x,y[8:0],buttons,2'd0,22'd0};
            end
            4: if (changed[1]) begin
                enqueue = 1;
                enqueue_data = {y[9],buttons[1] ? 2'd1 : 2'd2,x,y[8:0],buttons,2'd2,22'd0};
            end
            5: if (changed[2]) begin
                enqueue = 1;
                enqueue_data = {y[9],buttons[2] ? 2'd1 : 2'd2,x,y[8:0],buttons,2'd1,22'd0};
            end
            default: ;
        endcase
    end
    always_ff @(posedge clk)
        if (enqueue) fifo[wp] <= enqueue_data;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            head_q <= 0; motion_pending <= 0;
            wp <= 0; rp <= 0; count <= 0; valid_q <= 0; phase <= 0; pop_q <= 0;
            old_x <= 320; old_y <= 240; old_buttons <= 0;
            x <= 320; y <= 240; buttons <= 0; changed <= 0; dx <= 0; dy <= 0;
        end else begin
            pop_q <= event_pop;
            if (dequeue) head_q <= fifo[6'(rp + 6'd1)];
            // Bypass the RAM when filling an empty queue or replacing its last word.
            if (enqueue && (count == 0 || (dequeue && count == 1)))
                head_q <= enqueue_data;
            case ({enqueue,dequeue})
                2'b10: begin count <= count + 1'b1; valid_q <= 1'b1; end
                2'b01: begin count <= count - 1'b1; valid_q <= count != 7'd1; end
                default: ;
            endcase
            if (enqueue) wp <= wp + 1'b1;
            if (dequeue) rp <= rp + 1'b1;
            if (phase == 0) begin
                if (sample_valid && sample_ready) begin
                    x <= sample_x > 799 ? 10'd799 : sample_x;
                    y <= sample_y > 599 ? 10'd599 : sample_y;
                    buttons <= sample_buttons;
                    changed <= old_buttons ^ sample_buttons;
                    dx <= $signed({1'b0,(sample_x > 799 ? 10'd799 : sample_x)}) - $signed({1'b0,old_x});
                    dy <= $signed({1'b0,(sample_y > 599 ? 10'd599 : sample_y)}) - $signed({1'b0,old_y});
                    motion_pending <= 0;
                    phase <= 1;
                end else if (motion_pending && count < motion_limit) begin
                    // Flush even if the physical mouse has stopped.
                    motion_pending <= 0;
                    phase <= 1;
                end
            end else if (phase == 1 && defer_motion) begin
                motion_pending <= dx != 0 || dy != 0;
                phase <= 0;
            end else if (phase == 5) begin
                old_x <= x; old_y <= y; old_buttons <= buttons; phase <= 0;
            end else phase <= phase + 1'b1;
        end
    end
endmodule
