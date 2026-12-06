// Rev C KU5P module and single-module motherboard.
module js_ku5p #(parameter integer CORE_DIVISOR = 6) (
    input wire GTREFCLK224_P,GTREFCLK224_N,SYSTEM_RESET_N,
    output wire LED_F1_READY,LED_COMPUTE_ACTIVE,LED_SYSTEM_FAULT,
    output wire HRAM_CK,HRAM_CS_N,HRAM_RESET_N,SD_CS_N,SD_SCK,SD_MOSI,CONSOLE_TX,
    inout wire [7:0] HRAM_DQ, inout wire HRAM_RWDS,
    input wire SD_MISO,KB_HOST_RX,HDMI_HPD, inout wire HDMI_SCL,HDMI_SDA,
    output wire HDMI_CLK,HDMI_PD,HDMI_BCLK,HDMI_LRCLK,HDMI_I2S,LED_F1_DDR_READY,
    output wire VGA_R3,VGA_R2,VGA_R1,VGA_R0,VGA_G3,VGA_G2,VGA_G1,VGA_G0,
    output wire VGA_B3,VGA_B2,VGA_B1,VGA_B0,VGA_HSYNC,VGA_VSYNC,VGA_DE
);
// CLKOUT0 and the CPU change together. Other MMCM outputs keep their
// frequencies and HyperRAM phases. Round the millisecond and UART timebase.
localparam integer CORE_HZ = (1000000000 + CORE_DIVISOR / 2) / CORE_DIVISOR;
localparam integer FRAME_LAST = (CORE_HZ + 30) / 60 - 1;
// SPI half periods. Initialization stays below 400 kHz; transfers stay
// within the card's default-speed limit.
localparam integer SD_INIT_LAST = (CORE_HZ + 781249) / 781250 - 1;
localparam integer SD_RUN_LAST = (CORE_HZ + 39999999) / 40000000 - 1;
wire clk125, ref_div, core_clk, pixel_clk, ramclk, ckphase, sample_clk, initclk, mclk, locked;
IBUFDS_GTE4 #(.REFCLK_HROW_CK_SEL(2'b00)) refbuf(
    .I(GTREFCLK224_P),.IB(GTREFCLK224_N),.CEB(1'b0),.ODIV2(ref_div),.O());
BUFG_GT refglobal(.I(ref_div),.O(clk125),.CE(1'b1),.CEMASK(1'b0),.CLR(1'b0),.CLRMASK(1'b0),.DIV(3'b0));
wire fb, raw_core, raw_pixel, raw_ram, raw_ck, raw_sample, raw_init, raw_audio;
MMCME4_BASE #(.CLKIN1_PERIOD(8.0),.CLKFBOUT_MULT_F(8),.DIVCLK_DIVIDE(1),
    .CLKOUT0_DIVIDE_F(CORE_DIVISOR),.CLKOUT1_DIVIDE(25),.CLKOUT2_DIVIDE(24),
    .CLKOUT3_DIVIDE(24),.CLKOUT3_PHASE(114.375),.CLKOUT4_DIVIDE(24),.CLKOUT4_PHASE(277.5),
    .CLKOUT5_DIVIDE(40),.CLKOUT6_DIVIDE(82)) clocks(.CLKIN1(clk125),.CLKFBIN(fb),.CLKFBOUT(fb),
    .CLKOUT0(raw_core),.CLKOUT1(raw_pixel),.CLKOUT2(raw_ram),.CLKOUT3(raw_ck),
    .CLKOUT4(raw_sample),.CLKOUT5(raw_init),.CLKOUT6(raw_audio),
    .LOCKED(locked),.PWRDWN(1'b0),.RST(1'b0));
BUFG cpu_clock(.I(raw_core),.O(core_clk));
BUFG pixel_clock(.I(raw_pixel),.O(pixel_clk));
BUFG ram_clock(.I(raw_ram),.O(ramclk));
BUFG forwarded_clock(.I(raw_ck),.O(ckphase));
BUFG sample_clock(.I(raw_sample),.O(sample_clk));
BUFG i2c_clock(.I(raw_init),.O(initclk));
BUFG audio_clock(.I(raw_audio),.O(mclk));
wire clock_reset_n=SYSTEM_RESET_N && locked;
(* ASYNC_REG="TRUE" *) reg [2:0] clock_release;
always @(posedge core_clk or negedge clock_reset_n)
 if(!clock_reset_n)clock_release<=0;else clock_release<={clock_release[1:0],1'b1};
wire ram_rst_n=clock_release[2];
wire ram_ready,ram_fault;
wire jtag_sd_owned,maintenance_ready;
wire reset_request_n=ram_rst_n && ram_ready && !ram_fault && !jtag_sd_owned;
(* ASYNC_REG="TRUE" *) reg [1:0] core_reset_release;
always @(posedge core_clk or negedge reset_request_n)
 if(!reset_request_n)core_reset_release<=0;else core_reset_release<={core_reset_release[0],1'b1};
(* max_fanout=400 *) reg core_rst_n_fan;
always @(posedge core_clk or negedge reset_request_n)
 if(!reset_request_n)core_rst_n_fan<=0;else core_rst_n_fan<=core_reset_release[1];
wire rst_n=core_rst_n_fan;
wire bclk,lrclk,sdata;
wire signed [10:0] pcm_mix;wire pcm_toggle;
wire snd_tgl,snd_ack;wire [1:0] snd_ch;wire [15:0] snd_freq;
wire [3:0] snd_vol;wire [7:0] snd_frames,snd_slide;
wire kbd_push,kev_stb,kev_down,kev_right,key_fault,mouse_sample_valid,mouse_core_ready;
wire [7:0] kbd_ascii,kev_code;wire [9:0] mouse_x;wire [9:0] mouse_y;wire [2:0] mouse_buttons;
jmr_c3_input #(.CLK_HZ(CORE_HZ)) input_devices(.clk(core_clk),.rst_n(rst_n),.rx(KB_HOST_RX),
 .kbd_push(kbd_push),.kbd_ascii(kbd_ascii),.kev_stb(kev_stb),.kev_down(kev_down),.kev_right(kev_right),.kev_code(kev_code),
 .mouse_valid(mouse_sample_valid),.mouse_ready(mouse_core_ready),
 .mouse_x(mouse_x),.mouse_y(mouse_y),.mouse_buttons(mouse_buttons),.fault(key_fault));
assign CONSOLE_TX=1'b1;
wire [9:0] pointer_x;wire [9:0] pointer_y;wire pointer_toggle;
wire desktop_keyboard_mode;
wire system_menu,system_keyboard,system_about,system_shift,system_caps,system_ctrl,system_alt,system_hold;
wire [6:0] system_pressed;wire [69:0] system_held;
wire [31:0] system_window,system_window_pixels;
wire system_game_viewport,system_viewport_pixels,system_ui_opaque;wire [23:0] system_ui_rgb;

    logic [9:0] scan_addr, cursor;
    logic [7:0] scan_data, dump_data;
    logic       ready_lit, game_mode, game_view;
    logic [31:0] vm_vdbg;
    logic [31:0] vm_hdbg, vm_fdbg;
    logic        vm_fdbg_v;
    logic [127:0] vm_ftrace;
    logic [47:0]  vm_gdbg;
    logic        vm_vdbg_fault;
    logic [6:0] stor_dbg_state;
    logic [15:0] stor_dbg_op_clk;
    logic [6:0] cons_dbg_state;
    logic [5:0] joy_out;
    logic [18:0] fb_raddr;
    logic [9:0]  fb_x, fb_y;
    logic [7:0]  fb_rdata;
    logic [7:0]  pal_index;
    logic [23:0] pal_rgb;
    // SPI from core storage_engine
    logic sd_sck, sd_mosi, sd_miso, sd_cs_n;
    // Asset SRAM port (core master → MIG bridge)
    logic        sram_req, sram_we, sram_ack;
    logic [24:0] sram_addr;
    logic [15:0] sram_wdata, sram_rdata;
    wire [9:0] cursor_pixels;
    wire game_view_pixels;
    jmr_ui_snapshot #(.WIDTH(44)) u_scan_ui_state(
        .clk(core_clk),.rst_n(rst_n),.pixel_clk(pixel_clk),
        .source({system_window,system_game_viewport,cursor,game_view}),
        .pixels({system_window_pixels,system_viewport_pixels,cursor_pixels,game_view_pixels}));
    jmr_js_core #(.SRAM_INTERNAL(0), .FRAME_DIV(FRAME_LAST), .BOOT_CLOCK_HZ(CORE_HZ), .SD_INIT_DIV(SD_INIT_LAST), .SD_RUN_DIV(SD_RUN_LAST)) u_core (
        .clk(core_clk), .pixel_clk(pixel_clk), .rst_n(rst_n),
        .standalone_mode(1'b1),
        .sd_card_present(1'b1),
        .maintenance_ready_o(maintenance_ready),.stor_dbg_state_o(stor_dbg_state),
        .stor_dbg_op_clk_o(stor_dbg_op_clk),
        .cons_dbg_state_o(cons_dbg_state),
        .game_view_o(game_view),
        .mouse_stb(mouse_sample_valid),.mouse_ready(mouse_core_ready),
        .mouse_x(mouse_x),.mouse_y(mouse_y),.mouse_buttons(mouse_buttons),
        .desktop_keyboard_mode_o(desktop_keyboard_mode),
        .pointer_x_o(pointer_x),.pointer_y_o(pointer_y),.pointer_toggle_o(pointer_toggle),
        .system_status_o(),.system_window_o(system_window),.system_viewport_o(system_game_viewport),.game_source_y_o(),
        .system_overlay_opaque_o(system_ui_opaque),.system_overlay_rgb_o(system_ui_rgb),.system_menu_o(system_menu),.system_keyboard_o(system_keyboard),.system_about_o(system_about),.system_shift_o(system_shift),.system_caps_o(system_caps),
        .system_ctrl_o(system_ctrl),.system_alt_o(system_alt),.system_pressed_o(system_pressed),.system_hold_o(system_hold),.system_held_o(system_held),
        // Nonprinting right modifiers carry a location tag for the game listener.
        .key_evt_char(kev_right && system_window[7:0]==8 ? 8'd1 : kbd_push && kbd_ascii>=32 && kbd_ascii<127?kbd_ascii:8'd0),

        .vdbg_o(vm_vdbg), .vdbg_fault_o(vm_vdbg_fault),
        .vm_hdbg(vm_hdbg), .vm_fdbg(vm_fdbg), .vm_fdbg_v(vm_fdbg_v),
        .vm_ftrace(vm_ftrace), .vm_gdbg(vm_gdbg),
        // both PS/2 keyboards feed the game-event path (main wins a tie)
        .key_evt_stb(kev_stb),
        .key_evt_code(kev_code),
        .key_evt_down(kev_down),
        .kbd_push(kbd_push), .kbd_data(kbd_ascii),
        // Tether KEYBITS OR I2C stick (same 6-bit field as PYTHON)
        .joy_in(6'd0), .joy_out(joy_out),
        .analog_x(8'd128), .analog_y(8'd128), .joy_btn(5'd0),
        .dump_addr(10'd0), .dump_data(dump_data),
        .cursor(cursor), .ready_lit(ready_lit),
        .pcm_frame_clk(lrclk),.pcm_mix,.pcm_toggle,
        .snd_ack(snd_ack), .snd_tgl(snd_tgl), .snd_ch(snd_ch), .snd_freq(snd_freq),
        .snd_vol(snd_vol), .snd_frames(snd_frames), .snd_slide(snd_slide),
        .scan_addr(scan_addr), .scan_data(scan_data),
        .game_mode(game_mode),
        .fb_raddr(fb_raddr), .fb_x(fb_x), .fb_y(fb_y), .fb_rdata(fb_rdata),
        .pal_raddr(pal_index), .pal_rdata(pal_rgb),
        .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_miso(sd_miso), .sd_cs_n(sd_cs_n),
        .sram_ext_req(sram_req), .sram_ext_we(sram_we),
        .sram_ext_addr(sram_addr), .sram_ext_wdata(sram_wdata),
        .sram_ext_rdata(sram_rdata), .sram_ext_ack(sram_ack)
    );

jmr_hyperram_sram memory(.clk(core_clk),.ramclk(ramclk),.ckphase(ckphase),.sample_clk(sample_clk),.rst_n(ram_rst_n),
 .req(sram_req),.we(sram_we),.addr(sram_addr),.wdata(sram_wdata),.rdata(sram_rdata),.ack(sram_ack),
 .ready(ram_ready),.fault(ram_fault),.HR_DQ(HRAM_DQ),.HR_RWDS(HRAM_RWDS),
 .HRAM_CK(HRAM_CK),.HR_CS_N(HRAM_CS_N),.HR_RESET_N(HRAM_RESET_N));
wire host_sck,host_mosi,host_cs_n;
wire sd_quiet = sd_cs_n && !sd_sck && stor_dbg_state==0;
wire can_acquire_sd = sd_quiet && maintenance_ready;
jmr_jtag_sd sd_jtag(.core_clk(core_clk),.board_reset_n(ram_rst_n),
 .can_acquire(can_acquire_sd),.owned(jtag_sd_owned),
 .miso(SD_MISO),.mosi(host_mosi),.sck(host_sck),.cs_n(host_cs_n));
assign SD_SCK=jtag_sd_owned ? host_sck : sd_sck;
assign SD_MOSI=jtag_sd_owned ? host_mosi : sd_mosi;
assign SD_CS_N=jtag_sd_owned ? host_cs_n : sd_cs_n;
assign sd_miso=SD_MISO;
    logic [23:0] vid_pData;
    logic        vid_pVDE, vid_pHSync, vid_pVSync;
    jmr_text_hdmi_scanout #(.FONT_HEX("font_rom.hex")) u_scan (
        .pixel_clk(pixel_clk), .mouse_clk(core_clk), .rst_n(rst_n),
        .vram_rdata(scan_data), .vram_addr(scan_addr),
        .cursor_cell(cursor_pixels),
        .mouse_x(pointer_x),.mouse_y(pointer_y),.mouse_toggle(pointer_toggle),.mouse_show_exit(1'b0),
        .system_window(system_window_pixels),.system_game_viewport(system_viewport_pixels),.system_ui_opaque(system_ui_opaque),.system_ui_rgb(system_ui_rgb),
        .system_menu(system_menu),.system_keyboard(system_keyboard),.system_about(system_about),.system_shift(system_shift),.system_caps(system_caps),
        .system_ctrl(system_ctrl),.system_alt(system_alt),.system_pressed(system_pressed),.system_hold(system_hold),.system_held(system_held),

        .game_mode(game_view_pixels),
        .fb_raddr(fb_raddr), .fb_x(fb_x), .fb_y(fb_y), .fb_rdata(fb_rdata),
        .pal_index(pal_index), .pal_rgb(pal_rgb),
        .vid_pData(vid_pData), .vid_pVDE(vid_pVDE),
        .vid_pHSync(vid_pHSync), .vid_pVSync(vid_pVSync)
    );

assign {VGA_R3,VGA_R2,VGA_R1,VGA_R0}=vid_pData[23:20];
assign {VGA_G3,VGA_G2,VGA_G1,VGA_G0}=vid_pData[15:12];
assign {VGA_B3,VGA_B2,VGA_B1,VGA_B0}=vid_pData[7:4];
assign VGA_HSYNC=vid_pHSync;
assign VGA_VSYNC=vid_pVSync;
assign VGA_DE=vid_pVDE;
ODDRE1 pixel_forward(.Q(HDMI_CLK),.C(pixel_clk),.D1(1'b0),.D2(1'b1),.SR(1'b0));
wire scl_low,sda_low;
(* ASYNC_REG="TRUE" *) logic [1:0] scl_sync,sda_sync;
always_ff @(posedge initclk) begin
    scl_sync <= {scl_sync[0],HDMI_SCL};
    sda_sync <= {sda_sync[0],HDMI_SDA};
end
assign HDMI_SCL=scl_low?1'b0:1'bz;
assign HDMI_SDA=sda_low?1'b0:1'bz;
assign HDMI_PD=0;
hdmi_init transmitter(.clk25(initclk),.reset_n(clock_reset_n),.hpd(HDMI_HPD),
    .scl_i(scl_sync[1]),.sda_i(sda_sync[1]),.scl_low,.sda_low,.ready(LED_F1_DDR_READY));
assign LED_F1_READY=rst_n;
assign LED_COMPUTE_ACTIVE=game_mode;
assign LED_SYSTEM_FAULT=ram_fault || key_fault || vm_vdbg_fault;
(* ASYNC_REG="TRUE" *) reg [1:0] audio_reset,game_sync;
always @(posedge mclk or negedge reset_request_n)
 if(!reset_request_n)begin audio_reset<=0;game_sync<=0;end
 else begin audio_reset<={audio_reset[0],core_reset_release[1]};game_sync<={game_sync[0],game_mode};end
jmr_psg sound(.pcm_mix,.pcm_toggle,.mclk(mclk),.rst_n(audio_reset[1]),.enable(1'b1),.mute(!game_sync[1]),
 .snd_tgl(snd_tgl),.snd_ack(snd_ack),.snd_ch(snd_ch),.snd_freq(snd_freq),
 .snd_vol(snd_vol),.snd_frames(snd_frames),.snd_slide(snd_slide),
 .bclk(bclk),.lrclk(lrclk),.dac_sdata(sdata));
assign HDMI_BCLK=bclk;
assign HDMI_LRCLK=lrclk;
assign HDMI_I2S=sdata;
endmodule
