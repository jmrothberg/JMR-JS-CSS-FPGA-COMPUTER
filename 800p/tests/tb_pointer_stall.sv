// Drive the C3 serial receiver with real relative reports. Hold the JS
// consumer during a board redraw, then check the delivered DOM events.
module tb_pointer_stall;
    bit clk=0, rst_n=0, rx=1, event_pop=0;
    always #1 clk=!clk;
    wire valid, ready, fault, event_valid;
    wire [9:0] x,y;
    wire [2:0] buttons;
    wire [48:0] data;
    jmr_c3_input #(.CLK_HZ(1152000)) c3(
        .clk,.rst_n,.rx,.mouse_valid(valid),.mouse_ready(ready),
        .mouse_x(x),.mouse_y(y),.mouse_buttons(buttons),.fault,
        .kbd_push(),.kbd_ascii(),.kev_stb(),.kev_down(),.kev_right(),.kev_code());
    jmr_mouse_events events(.clk,.rst_n,.sample_valid(valid),.sample_ready(ready),
        .sample_x(x),.sample_y(y),.sample_buttons(buttons),
        .event_valid,.event_data(data),.event_pop);
    int accepted=0, sent=0, xpos=320, ypos=240;
    always @(posedge clk) if(rst_n && valid && ready) begin
        accepted++;
        xpos=int'(x);
        ypos=int'(y);
    end
    task automatic uart(input logic [7:0] b);
        rx=0; repeat(10) @(negedge clk);
        for(int i=0;i<8;i++) begin
            rx=b[i]; repeat(10) @(negedge clk);
        end
        rx=1; repeat(10) @(negedge clk);
    endtask
    task automatic report(input int dx,dy,btn);
        uart('h57);uart('hab);uart(2);
        uart(btn[7:0]);uart(dx[7:0]);uart(dy[7:0]);uart(0);
        repeat(16) @(negedge clk);
        sent++;
        if(fault || accepted!=sent)
            $fatal(1,"cursor stopped on report %0d at (%0d,%0d)",sent,xpos,ypos);
    endtask
    int mx=320,my=240,edges=0,held=0;
    task automatic consume;
        int ex,ey,kind,mask,button;
        ex=int'(data[45:36]); ey=int'({data[48],data[35:27]});
        kind=int'(data[47:46]); mask=int'(data[26:24]); button=int'(data[23:22]);
        if(kind==0) begin
            mx+=int'($signed(data[21:11])); my+=int'($signed(data[10:0]));
            if(mx!=ex || my!=ey || mask!=held) $fatal(1,"wrong movement or drag state");
        end else begin
            if(mx!=ex || my!=ey) $fatal(1,"movement missing before button event %0d",edges);
            if(edges<6) begin
                if(button!=0 || ex!=428 || ey!=(edges<3?456:344))
                    $fatal(1,"misplaced button event %0d (%0d,%0d)",edges,ex,ey);
                if(kind!=1+edges%3 || mask!=(kind==1?1:0)) $fatal(1,"button order");
            end else begin
                if(button!=2) $fatal(1,"expected DOM right button");
                case(edges)
                    6: if(kind!=1 || mask!=2 || ex!=608 || ey!=524) $fatal(1,"drag start");
                    7: if(kind!=2 || mask!=0 || ex!=0 || ey!=0) $fatal(1,"drag release");
                    default: $fatal(1,"extra button event");
                endcase
            end
            edges++; held=mask;
        end
        event_pop=1; repeat(2) @(negedge clk);
        event_pop=0; repeat(2) @(negedge clk);
    endtask
    initial begin
        logic [48:0] first;
        repeat(5) @(negedge clk);rst_n=1;
        report(1,2,0); first=data;
        repeat(106) report(1,2,0);
        report(1,2,1); report(0,0,0); // e2
        repeat(111) report(0,-1,0);
        report(0,-1,1); report(0,0,0); // e4
        repeat(180) report(1,1,0); // past y=511
        if(!event_valid || data!==first || xpos!=608 || ypos!=524)
            $fatal(1,"unstable event head or pointer lag");
        repeat(128) begin
            if(event_valid) consume();
            else repeat(8) @(negedge clk);
        end
        if(event_valid || edges!=6 || mx!=608 || my!=524 || c3.pointer.dropped_reports!=0)
            $fatal(1,"missing clicks, lost motion or queue did not drain");
        // Drag across both coordinate high bits, clamp, release, then
        // reverse direction. The release must follow the last held move.
        report(0,0,2);
        repeat(80) report(-10,-10,2);
        report(0,0,0);
        report(3,5,0);
        repeat(128) begin
            if(event_valid) consume();
            else repeat(8) @(negedge clk);
        end
        if(event_valid || edges!=8 || mx!=3 || my!=5 || held!=0 || c3.pointer.dropped_reports!=0)
            $fatal(1,"drag or final position lost");
        $display("PASS C3 pointer during JS stall, e2/e4 clicks, drag, clamp and final movement");
        $finish;
    end
    initial begin repeat(500000) @(negedge clk);$fatal(1,"timeout");end
endmodule
