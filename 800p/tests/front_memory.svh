    logic scan_req,send_req,scan_ack,send_ack;
    logic [24:0] scan_addr,send_addr;
    logic [511:0] result,send_data;
    logic [511:0] burst_mem[0:7499];
    // Include wait behind another client's non-preemptible transaction.
    integer wait_read=0,wait_write=0;
    always @(posedge clk) begin
        scan_ack<=0;
        send_ack<=0;
        if(scan_req && !scan_ack) begin
            if(scan_addr<25'd7340032 || scan_addr>=25'd7580032 || scan_addr[4:0]!=0 || scan_addr[6:5]==0) $fatal(1,"read address");
            if(wait_read==STALL) begin
                wait_read<=0;
                scan_ack<=1;
                result<=burst_mem[scan_addr[17:5]];
            end else wait_read<=wait_read+1;
        end
        if(send_req && !send_ack) begin
            if(send_addr<25'd7340032 || send_addr>=25'd7580032 || send_addr[4:0]!=0 || send_addr[6:5]==0) $fatal(1,"write address");
            if(wait_write==208) begin
                wait_write<=0;
                send_ack<=1;
                burst_mem[send_addr[17:5]]<=send_data;
            end else wait_write<=wait_write+1;
        end
    end
