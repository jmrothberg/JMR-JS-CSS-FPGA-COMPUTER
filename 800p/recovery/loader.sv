// A200T D2-A1. Runs from flash address zero, independent of the JS design.
// The only mutating SPI commands are aligned block erase and page program.
// Neither the UART nor the host ever supplies an absolute address or opcode.
module loader #(
    parameter integer WINDOW=75000000, BEACON=5000000, GAP=25000000
)(
    input wire clk, reset_n, miso, rx_valid, tx_busy,
    input wire [7:0] rx,
    output logic cs_n, sck, mosi, tx_strobe,
    output logic [7:0] tx,
    output logic boot, output wire [23:0] boot_addr,
    output logic active_valid, writing, error
);
    localparam logic [23:0] A=24'h200000, B=24'h900000, LIMIT=24'h6f0000;
    localparam logic [31:0] MAGIC=32'h41324a53; // A2JS, version 1
    function automatic [31:0] crc(input [31:0] old, input [7:0] b);
        reg [31:0] x;
        begin
            x=old^{24'b0,b};
            for (integer i=0;i<8;i=i+1) x=(x>>1)^(x[0]?32'hedb88320:0);
            crc=x;
        end
    endfunction
    function automatic [23:0] base(input bit slot);
        base=slot?B:A;
    endfunction
    function automatic bit legal_size(input [31:0] n);
        legal_size=n!=0 && n<={8'b0,LIMIT} && n[11:0]==0;
    endfunction

    // Byte engine. Mode 0, 6.25 MHz at 25 MHz. Sample at the end of
    // the high phase to allow for the STARTUPE2 clock output delay.
    logic [5:0] ticks;
    logic [7:0] out_shift, spi_byte;
    logic launch;
    logic [7:0] spi_out;
    wire finished=(ticks==32);
    assign mosi=out_shift[7];
    always_ff @(posedge clk) begin
        if(!reset_n) begin ticks<=0; sck<=0; out_shift<=0; spi_byte<=0; end
        else if(launch) begin out_shift<=spi_out; ticks<=1; end
        else if(ticks!=0) begin
            ticks<=finished?0:ticks+1'b1;
            if(ticks[1:0]==2) sck<=1;
            if(ticks[1:0]==3) spi_byte<={spi_byte[6:0],miso};
            if(ticks[1:0]==0) begin sck<=0; out_shift<={out_shift[6:0],1'b0}; end
        end
    end

    typedef enum logic [5:0] {
        INIT, DUMMY, ID, HEAD_A, HEAD_B, CHOOSE, SCAN, CHECK_IMAGE, READY,
        LISTEN, HEADER, DATA, FCS, DISPATCH, REPORT, SEND, TX_END, REBOOT,
        INVALIDATE, BLOCK, PAGE, STEP_PAGE, COMMIT, CONFIRM, CONFIRMED,
        SPI_BEGIN, SPI_NEXT, SPI_END, POLL, POLLED, MUTATE, WREN, FAIL
    } state_t;
    state_t state, after_spi, after_write;
    logic [23:0] jedec, address, left, scan_size, expected, new_size, active_size;
    logic [31:0] countdown, elapsed, watchdog, crc_reg, scan_crc, new_crc,
                 active_crc, generation, highest, arg1, arg2, syncword;
    logic [7:0] op, reply, command;
    logic [31:0] prefix;
    logic [2:0] prefix_len;
    logic [159:0] tail_data, meta_a, meta_b;
    logic [31:0] meta_calc;
    logic [4:0] page;
    logic [11:0] pos;
    logic [7:0] buffer[0:4095];
    logic [191:0] response;
    logic [5:0] sent;
    logic [4:0] count;
    logic [1:0] valid;
    logic active, chosen, held, programming, erase, metadata;
    logic [23:0] dest;
    logic [127:0] record_data;
    logic [159:0] record_full;
    wire [159:0] selected_meta=chosen?meta_b:meta_a;
    wire [23:0] inactive_base=base(!active);
    assign boot_addr=base(active);
    wire flash_ok=jedec==24'hef4018 || jedec==24'hef7018;
    wire meta_valid=tail_data[159:128]==MAGIC && tail_data[127:96]!=0 &&
        legal_size(tail_data[95:64]) && tail_data[31:0]==~meta_calc;
    wire [31:0] next_crc=crc(crc_reg,spi_byte);
    wire [7:0] status={3'b0,flash_ok,error,writing,active_valid,active};
    wire [23:0] page_address=inactive_base+expected+{12'b0,page[3:0],8'b0};
    wire allowed=dest>=inactive_base && dest<=inactive_base+LIMIT &&
        (metadata ? dest==inactive_base+LIMIT :
        (dest<inactive_base+LIMIT && dest[7:0]==0)) && (!erase || dest[15:0]==0);
    // No host-provided path to the loader, even on malformed frames.
    task automatic spi(input logic [7:0] cmd,input logic [23:0] addr,
                       input logic [23:0] length,input state_t ret);
        begin
            command<=cmd; address<=addr; left<=length; after_spi<=ret;
            state<=SPI_BEGIN;
        end
    endtask
    task automatic write_flash(input logic [23:0] addr,input logic er,
                               input logic md,input state_t ret);
        begin
            dest<=addr; erase<=er; metadata<=md; after_write<=ret;
            watchdog<=0; state<=MUTATE;
        end
    endtask
    task automatic respond(input [7:0] value);
        begin reply<=value; state<=REPORT; end
    endtask
    task automatic send_spi(input logic [7:0] b);
        begin launch<=1; spi_out<=b; end
    endtask
    always_ff @(posedge clk) begin
        tx_strobe<=0; launch<=0;
        if(!reset_n) begin
            state<=INIT; cs_n<=1; boot<=0; count<=0; valid<=0;
            writing<=0; held<=0; error<=0; active_valid<=0; active<=0;
            generation<=0; highest<=0; active_crc<=0; active_size<=0;
            expected<=0; elapsed<=0; watchdog<=0; programming<=0;
            syncword<=0; jedec<=0; tx<=0; page<=0;
        end else begin
            if(watchdog<100000000) watchdog<=watchdog+1;
            case(state)
            // STARTUPE2 suppresses the first three CCLK pulses.
            INIT: begin send_spi(8'hff); state<=DUMMY; end
            DUMMY: if(finished) spi(8'h9f,0,3,ID);
            ID: begin
                jedec<=tail_data[23:0];
                spi(8'h03,A+LIMIT,20,HEAD_A);
            end
            HEAD_A: begin
                meta_a<=tail_data; valid[0]<=meta_valid;
                spi(8'h03,B+LIMIT,20,HEAD_B);
            end
            HEAD_B: begin
                meta_b<=tail_data; valid[1]<=meta_valid; state<=CHOOSE;
            end
            CHOOSE: begin
                if(!flash_ok || valid==0) begin error<=!flash_ok; state<=READY; end
                else begin
                    chosen<=valid[1] && (!valid[0] || meta_b[127:96]>meta_a[127:96]);
                    state<=SCAN;
                end
            end
            SCAN: begin
                if(selected_meta[127:96]>highest) highest<=selected_meta[127:96];
                scan_size<=selected_meta[87:64]; scan_crc<=selected_meta[63:32];
                spi(8'h03,base(chosen),selected_meta[87:64],CHECK_IMAGE);
            end
            CHECK_IMAGE: begin
                if(~crc_reg!=scan_crc) begin
                    if(programming) state<=FAIL;
                    else begin valid[chosen]<=0; state<=CHOOSE; end
                end else if(programming) begin
                    record_data<={MAGIC,highest+32'd1,8'b0,new_size,new_crc};
                    count<=0; crc_reg<='1; state<=COMMIT;
                end else begin
                    active<=chosen; active_valid<=1; generation<=selected_meta[127:96];
                    active_size<=scan_size; active_crc<=scan_crc; state<=READY;
                end
            end
            READY: begin countdown<=0; elapsed<=0; syncword<=0; state<=LISTEN; end
            // A host waits passively for a beacon before sending A2UP. A
            // partial frame cannot keep a normal keyboard boot in recovery.
            LISTEN: begin
                countdown<=countdown+1; elapsed<=elapsed+1;
                if(!held && active_valid && elapsed>=WINDOW) state<=REBOOT;
                else if(rx_valid) begin
                    syncword<={syncword[23:0],rx};
                    if({syncword[23:0],rx}==32'h41325550) begin
                        count<=0; crc_reg<='1; watchdog<=0; state<=HEADER;
                    end
                end else if(countdown>=BEACON) begin countdown<=0; respond(0); end
            end
            HEADER: if(rx_valid) begin
                watchdog<=0; crc_reg<=crc(crc_reg,rx);
                if(count==0) op<=rx;
                else if(count<=4) arg1<={arg1[23:0],rx};
                else arg2<={arg2[23:0],rx};
                count<=count+1'b1;
                if(count==8) begin count<=0; pos<=0; state<=op==3?DATA:FCS; end
            end
            DATA: if(rx_valid) begin
                buffer[pos]<=rx; crc_reg<=crc(crc_reg,rx); watchdog<=0;
                pos<=pos+1'b1; if(pos==4095) state<=FCS;
            end
            FCS: if(rx_valid) begin
                watchdog<=0; count<=count+1'b1; syncword<={syncword[23:0],rx};
                if(count==3) state<=DISPATCH;
            end
            DISPATCH: begin
                syncword<=0; countdown<=0;
                if(syncword!=~crc_reg) respond(8'he1);
                else if(op==1) begin held<=1; respond(1); end
                else if(!held || !flash_ok || error) respond(8'he2);
                else case(op)
                    2: if(!writing && legal_size(arg1) && highest!=32'hffffffff) begin
                        new_size<=arg1[23:0]; new_crc<=arg2; expected<=0;
                        writing<=1; state<=INVALIDATE;
                    end else respond(8'he3);
                    3: if(writing && arg1=={8'b0,expected} && expected<new_size && arg2==new_crc) begin
                        page<=0; state<=BLOCK;
                    end else respond(8'he4);
                    4: if(writing && expected==new_size && arg1=={8'b0,new_size} && arg2==new_crc) begin
                        programming<=1; scan_crc<=new_crc;
                        spi(8'h03,inactive_base,new_size,CHECK_IMAGE);
                    end else respond(8'he5);
                    5: if(active_valid && !writing && arg1==generation && arg2==active_crc)
                        respond(5);
                       else respond(8'he6);
                    default: respond(8'hef);
                endcase
            end
            INVALIDATE: begin
                write_flash(inactive_base+LIMIT,1,1,REPORT); reply<=2;
            end
            BLOCK: if(expected[15:0]==0) write_flash(page_address,1,0,PAGE);
                   else state<=PAGE;
            PAGE: write_flash(page_address,0,0,STEP_PAGE);
            STEP_PAGE: begin
                if(page==15) begin expected<=expected+4096; respond(3); end
                else begin page<=page+1'b1; state<=PAGE; end
            end
            COMMIT: begin
                record_full<={record_full[151:0],record_data[127:120]};
                crc_reg<=crc(crc_reg,record_data[127:120]);
                record_data<=record_data<<8; count<=count+1'b1;
                if(count==16) begin
                    record_full<={record_full[127:0],~crc_reg};
                    write_flash(inactive_base+LIMIT,0,1,CONFIRM);
                end
            end
            CONFIRM: spi(8'h03,inactive_base+LIMIT,20,CONFIRMED);
            CONFIRMED: if(meta_valid && tail_data==record_full) begin
                active<=!active; generation<=highest+1; highest<=highest+1;
                active_size<=new_size; active_crc<=new_crc; active_valid<=1;
                programming<=0; writing<=0; respond(4);
            end else state<=FAIL;
            // Flash writes are generated solely from the inactive slot.
            MUTATE: if(allowed && flash_ok && writing) spi(8'h06,0,0,WREN);
                    else state<=FAIL;
            WREN: if(allowed && flash_ok && writing)
                spi(erase?8'hd8:8'h02,dest,erase?0:(metadata?20:256),POLL);
                  else state<=FAIL;
            POLL: spi(8'h05,0,1,POLLED);
            POLLED: if(watchdog>=100000000) state<=FAIL;
                    else if(spi_byte[0]) state<=POLL;
                    else state<=after_write;
            SPI_BEGIN: begin
                cs_n<=0; prefix<={address,8'b0}; crc_reg<='1; meta_calc<='1;
                prefix_len<=(command==8'h03 || command==8'h02 || command==8'hd8)?3:0;
                send_spi(command); state<=SPI_NEXT;
            end
            SPI_NEXT: if(finished) begin
                if(prefix_len!=0) begin
                    send_spi(prefix[31:24]); prefix<=prefix<<8; prefix_len<=prefix_len-1'b1;
                end else if(left==0) state<=SPI_END;
                else begin
                    if(command==8'h02) begin
                        if(metadata) send_spi(record_full[(left[4:0]-1)*8+:8]);
                        else send_spi(buffer[{page[3:0],8'd0-left[7:0]}]);
                    end else send_spi(0);
                    state<=SPI_END;
                end
            end
            SPI_END: if(left==0 || finished) begin
                if(left!=0) begin
                    tail_data<={tail_data[151:0],spi_byte}; crc_reg<=next_crc;
                    if(left==5) meta_calc<=next_crc;
                end
                if(left<=1) begin cs_n<=1; state<=after_spi; end
                else begin
                    left<=left-1'b1;
                    if(command==8'h02) begin
                        if(metadata) send_spi(record_full[(left[4:0]-2)*8+:8]);
                        else send_spi(buffer[{page[3:0],8'd1-left[7:0]}]);
                    end else send_spi(0);
                end
            end
            FAIL: begin error<=1; cs_n<=1; respond(8'hee); end
            REPORT: begin
                response<={32'h41324f4b,reply,status,jedec,expected,generation,8'b0,active_size,active_crc};
                crc_reg<='1; sent<=0; state<=SEND;
            end
            SEND: if(!tx_busy) begin
                tx_strobe<=1;
                if(sent<24) begin
                    tx<=response[191:184]; response<=response<<8;
                    crc_reg<=crc(crc_reg,response[191:184]);
                end else begin tx<=~crc_reg[31:24]; crc_reg<=crc_reg<<8; end
                sent<=sent+1'b1;
                if(sent==27) state<=TX_END;
            end
            TX_END: if(!tx_busy) begin
                if(reply==5) state<=REBOOT;
                else begin countdown<=0; state<=LISTEN; end
            end
            REBOOT: begin cs_n<=1; boot<=1; end
            default: state<=FAIL;
            endcase
            if((state==HEADER || state==DATA || state==FCS) && watchdog>=GAP)
                begin syncword<=0; respond(8'he0); end
        end
    end
endmodule
