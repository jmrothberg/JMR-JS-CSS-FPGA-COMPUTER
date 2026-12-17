# Separate golden design. Never include this source in the application.
set rec [file dirname [file normalize [info script]]]
set root [file dirname $rec]
file mkdir $root/build/loader
cd $root/build/loader
set inputs [list $root/rtl/engines/jmr_uart_link.sv $rec/loader.sv $rec/recovery_top.sv $rec/pins.xdc $rec/build.tcl]
set start [clock seconds]
create_project -in_memory -part xc7a200tfbg484-1
read_verilog -sv [lrange $inputs 0 2]
read_xdc $rec/pins.xdc
synth_design -top recovery_top -part xc7a200tfbg484-1
set_property ASYNC_REG TRUE [get_cells {serial/rx_q_reg serial/rx_qq_reg}]
set_false_path -to [get_pins {serial/rx_q_reg/D startup_pipe_reg[0]/D}]
# 6.25 MHz mode 0. The input is sampled 120 ns after the previous
# falling edge. Bound both data routes well within a 40 ns cycle.
set_max_delay -datapath_only 18 -from [get_ports FLASH_DIN]
set_max_delay -datapath_only 18 -from [get_cells -hier -filter {REF_NAME =~ FD*}] -to [get_ports {FLASH_CS_N FLASH_MOSI}]
set_false_path -to [get_ports {STAT* UART_TX}]
opt_design
place_design
route_design
report_drc -file drc.rpt
report_route_status -file route.rpt
report_timing_summary -file timing.rpt
report_utilization -file utilization.rpt
write_checkpoint -force recovery.dcp
if {[llength [get_drc_violations -quiet -filter {SEVERITY == Error || SEVERITY == "Critical Warning"}]]} {error "Loader DRC failed"}
if {![regexp {# of nets with routing errors\.+\s*:\s*0\s} [report_route_status -return_string]]} {error "Routing errors"}
if {![string match {*All user specified timing constraints are met.*} [report_timing_summary -return_string]]} {error "Timing failed"}
foreach f $inputs {if {[file mtime $f] >= $start} {error "Loader inputs changed"}}
write_bitstream -bin_file -force recovery.bit
if {[file size recovery.bin] > 2097152} {error "Recovery exceeds protected region"}
puts "RECOVERY_BUILD_PASS"
