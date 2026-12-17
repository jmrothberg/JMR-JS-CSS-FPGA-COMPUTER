# VM clock edges are defined in core.xdc. RAM uses CLKOUT2 and CLKOUT3.
create_generated_clock -name ram_forward -source [get_pins memory/bus/phy/ckP/C] -divide_by 1 [get_ports HR_CK_P_SRC]
create_clock -name ram_rwds -period 20.000 [get_ports HR_RWDS]
# Virtual launch is -5 ns, +5 ns delay: DQ transition window remains
# +/-0.8 ns around physical RWDS. Delayed RWDS captures THIS data edge.
create_clock -name ram_data -period 20.000 -waveform {-5.000 5.000}
set_input_delay -clock ram_data -max 5.800 [get_ports {HR_DQ[*]}]
set_input_delay -clock ram_data -min 4.200 [get_ports {HR_DQ[*]}]
set_input_delay -clock ram_data -clock_fall -add_delay -max 5.800 [get_ports {HR_DQ[*]}]
set_input_delay -clock ram_data -clock_fall -add_delay -min 4.200 [get_ports {HR_DQ[*]}]
set_clock_uncertainty -setup 0.200 [get_clocks ram_rwds]
set_clock_uncertainty -hold 0.200 [get_clocks ram_rwds]
set_output_delay -clock ram_forward -max 1.200 [get_ports {HR_DQ[*] HR_RWDS}]
set_output_delay -clock ram_forward -min -1.200 [get_ports {HR_DQ[*] HR_RWDS}]
set_output_delay -clock ram_forward -clock_fall -add_delay -max 1.200 [get_ports {HR_DQ[*] HR_RWDS}]
set_output_delay -clock ram_forward -clock_fall -add_delay -min -1.200 [get_ports {HR_DQ[*] HR_RWDS}]
set_clock_uncertainty -setup 0.400 [get_clocks ram_forward]
set_clock_uncertainty -hold 0.400 [get_clocks ram_forward]
set_output_delay -clock ram_forward -max 3.000 [get_ports HR_CS_N]
set_output_delay -clock ram_forward -min -1.000 [get_ports HR_CS_N]
# Completed burst mailbox: CK stops, STOP+RECOVER allow >100 ns before
# capture. Bound physical settling to one 50 MHz cycle, not a blanket cut.
set rx_regs [get_cells -hier -regexp {memory/bus/phy/((received|count)_reg.*|g_rx\[[0-7]\].capture)}]
set result_regs [get_cells -hier -regexp {memory/bus/result_reg.*}]
set_max_delay -datapath_only 20.000 -from $rx_regs -to $result_regs
set_false_path -hold -from $rx_regs -to $result_regs
# Only the first stage of each asynchronous status/toggle synchronizer.
set sync_first [get_pins -hier -regexp {.*(command_sync|delay_sync|count_ready|ready_sync|fault_sync|done_sync)_reg\[0\]/D}]
set_false_path -to $sync_first
set rx_clear [get_pins -hier -regexp {memory/bus/phy/(received|count)_reg.*/CLR}]
set_false_path -to $rx_clear
# UART is asynchronous; SD/I2C use existing synchronizing receivers.
set_false_path -from [get_ports UART_RX] -to [get_pins -hier -regexp {input_devices/reports/sync_reg\[0\]/D}]
set_false_path -from [get_ports SD_MISO] -to [get_pins -hier -regexp {.*/miso_sync_reg\[0\]/D}]
set_false_path -from [get_ports I2C_SDA] -to [get_pins -hier -regexp {u_i2c_joy/u_i2c/sda_i_reg/D}]
set_false_path -from [get_ports I2C_SCL] -to [get_pins -hier -regexp {u_i2c_joy/u_i2c/scl_i_reg/D}]
set_false_path -from [get_ports RESET_N]
set_false_path -to [get_ports {STAT* GPIO_OUT* AUD_PWM AUD_SD UART_TX HR_RESET_N}]
set pix [get_clocks -of_objects [get_pins bp/O]]
set fast [get_clocks -of_objects [get_pins bc/O]]
# SCK is fabric / 8. The falling-to-rising interval is four fabric
# periods. UART maintenance SPI runs below 400 kHz.
# Only data flip-flops: IS_SEQUENTIAL also includes MMCM/BUFG primitives,
# which must remain clock propagation objects rather than data starts.
set_max_delay -datapath_only 10.000 -from [get_cells -hier -filter {REF_NAME =~ FD*}] -to [get_ports {SD_SCK SD_MOSI SD_CS_N I2C_SCL I2C_SDA}]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33 [current_design]
# call_arg_q captures on native-call warmup beat 2. Beat 3 only sets
# opnd3_q; the opcode body's earliest result capture is the following edge.
# The operands therefore have two VM periods, with no extra execution beat.
# SRAM address preparation uses the original stack window, not call_arg_q.
# Simulation checks valid capture, instruction identity and operand age.
# Apply only after synthesis, once the generated VM clock is defined.
set native_arg_regs [get_cells -quiet -hierarchical -filter {NAME =~ *call_arg_q_reg* && IS_SEQUENTIAL}]
# Collection/clock validation runs in vivado_build.tcl, because XDC permits
# timing commands but does not support Tcl control-flow commands such as if.
set_multicycle_path 2 -setup -from $native_arg_regs -to [get_clocks vm_clk]
set_multicycle_path 1 -hold -from $native_arg_regs -to [get_clocks vm_clk]

# The falling-edge forwarded clock centers the receiver's sampling edge.
create_generated_clock -name pixel_forward_clk -source [get_pins pixel_forward/C] -divide_by 1 -invert [get_ports PIXEL_CLK]
set_output_delay -clock pixel_forward_clk -max 5 [get_ports {VGA_* VIDEO_DE}]
set_output_delay -clock pixel_forward_clk -min -3 [get_ports {VGA_* VIDEO_DE}]

# Each holding word remains stable until the returned acknowledgement. Pixel
# data samples after request synchronization (two or more 25 ns periods).
set ui_sources [get_cells -hier -filter {NAME =~ */holding_reg* && IS_SEQUENTIAL}]
set ui_destinations [get_cells -hier -filter {(NAME =~ */pixels_reg* || NAME =~ *u_resource_bridge/pixel_addr_reg* || NAME =~ *u_resource_bridge/pixel_data_reg*) && IS_SEQUENTIAL}]
set_max_delay -datapath_only 24 -from $ui_sources -to $ui_destinations

# Only the first sampling flop may absorb an asynchronous transition. The
# next flop and all consumers retain ordinary destination-clock timing.
set_false_path -to [get_pins -hier -regexp {.*reset_pipe_reg\[0\]/D}]
set_false_path -to [get_pins -hier -regexp {.*(request_sync|ack_sync|desk_visible_pix)_reg\[0\]/D}]
# Gray beam position changes one bit per pixel clock. Bound its complete
# path to less than one source period, including clock-domain routing skew.
set_max_delay -datapath_only 20 -from [get_cells -hier -regexp {.*y_gray_p_reg\[[0-9]+\]}] -to [get_cells -hier -regexp {.*y_gray_m1_reg\[[0-9]+\]}]

# Held command mailbox. The request toggle crosses two RAM clock stages
# before start() can use the payload, which remains stable until completion.
set cmd_regs [get_cells -hier -regexp {memory/command_(write|addr|data|mask|wide)_reg.*}]
set_max_delay -datapath_only 20 -from $cmd_regs -to [get_clocks -of_objects [get_pins br/O]]
# The RAM controller posts result in STOP, then counts recovery cycles and
# synchronizes done through two fabric stages before allowing a consumer.
set_max_delay -datapath_only 12 -from $result_regs -to $fast
set_false_path -from [get_ports UART_RX] -to [get_pins -hier -regexp {console/serial/rx_q_reg/D}]
# The serial master samples MISO half a 400 kHz clock after a rising edge.
set_max_delay -datapath_only 20 -from [get_ports SD_MISO] -to [get_cells -hier -regexp {console/(reply|shift)_reg.*}]

# Only the asynchronous assertion inputs of the three-stage RAM reset
# synchronizer. Its output and all functional reset paths remain timed.
set_false_path -to [get_pins -hier -regexp {memory/ram_release_reg\[[0-2]\]/CLR}]
