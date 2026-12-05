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
create_generated_clock -name hdmi_forward -source [get_pins pixel_forward/C] -divide_by 1 -invert [get_ports HDMI_CLK]
set_output_delay -clock hdmi_forward -max 5 [get_ports VGA_*]
set_output_delay -clock hdmi_forward -min -3 [get_ports VGA_*]
set_false_path -from [get_ports SD_MISO] -to [get_pins -hier -regexp {.*miso_sync_reg\[0\]/D}]
set_max_delay -datapath_only 12 -from [get_clocks -of_objects [get_pins cpu_clock/O]] -to [get_ports {SD_MOSI SD_SCK SD_CS_N}]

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
