// INPUT mouse state, in the peripheral clock domain. Movement coalesces;
// button transitions retain their coordinates in a bounded synchronous FIFO.
// The VM requests an atomic snapshot by toggling req. All response buses
// remain stable until the next request; ack crosses through two VM flops.
module jmr_mouse_input (
    input logic clk, rst_n, flush,
    input logic report_stb, report_present,
    input logic signed [15:0] report_dx, report_dy,
    input logic [2:0] report_buttons,
    input logic req,
    output logic ack, overflow,
    output logic [9:0] x, event_x,
    output logic [8:0] y, event_y,
    output logic signed [31:0] total_dx, total_dy,
    output logic [2:0] buttons, event_buttons,
    output logic present, event_valid
);
    logic [9:0] cursor_x;
    logic [8:0] cursor_y;
    logic signed [31:0] sum_x, sum_y;
    logic [2:0] held;
    logic connected;
    (* ASYNC_REG = "TRUE" *) logic req1, req2;
    logic pending;
    (* ram_style = "distributed" *) logic [21:0] edges [0:63];
    logic [5:0] wp, rp;
    logic [6:0] count;
    logic [21:0] edge_q;
    logic signed [31:0] nx, ny;
    logic [2:0] next_buttons;
    logic push, pop;
    always_comb begin
        nx = $signed({1'b0, cursor_x}) + (report_present ? report_dx : 16'sd0);
        ny = $signed({1'b0, cursor_y}) + (report_present ? report_dy : 16'sd0);
        if (nx < 0) nx = 0;
        if (nx > 639) nx = 639;
        if (ny < 0) ny = 0;
        if (ny > 479) ny = 479;
        next_buttons = report_present ? report_buttons : 3'd0;
        pop = pending && count != 0;
        push = report_stb && next_buttons != held && (count < 64 || pop);
    end
    // One registered read and one write; no asynchronous memory peek.
    always_ff @(posedge clk) begin
        edge_q <= edges[rp];
        if (rst_n && push && !flush) edges[wp] <= {nx[9:0], ny[8:0], next_buttons};
    end
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            req1 <= 0; req2 <= 0; ack <= 0; pending <= 0;
            cursor_x <= 320; cursor_y <= 240; sum_x <= 0; sum_y <= 0;
            held <= 0; connected <= 0; wp <= 0; rp <= 0; count <= 0;
            overflow <= 0; x <= 320; y <= 240; total_dx <= 0; total_dy <= 0;
            buttons <= 0; present <= 0; event_valid <= 0;
            event_x <= 320; event_y <= 240; event_buttons <= 0;
        end else begin
            req1 <= req; req2 <= req1;
            if (report_stb) begin
                cursor_x <= nx[9:0]; cursor_y <= ny[8:0];
                sum_x <= sum_x + (report_present ? report_dx : 16'sd0);
                sum_y <= sum_y + (report_present ? report_dy : 16'sd0);
                held <= next_buttons; connected <= report_present;
                if (next_buttons != held && !push) overflow <= 1;
            end
            if (push) wp <= wp + 1'b1;
            if (pop) rp <= rp + 1'b1;
            case ({push, pop})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: ;
            endcase
            if (!pending && req2 != ack) pending <= 1;
            if (pending) begin
                pending <= 0; ack <= req2;
                x <= cursor_x; y <= cursor_y;
                total_dx <= sum_x; total_dy <= sum_y;
                buttons <= held; present <= connected;
                event_valid <= count != 0;
                event_x <= edge_q[21:12]; event_y <= edge_q[11:3];
                event_buttons <= edge_q[2:0];
            end
            if (flush) begin
                wp <= 0; rp <= 0; count <= 0; sum_x <= 0; sum_y <= 0;
                overflow <= 0; pending <= 0; ack <= req2; event_valid <= 0;
            end
        end
    end
endmodule
