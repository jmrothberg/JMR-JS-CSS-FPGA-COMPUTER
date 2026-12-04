set here [file dirname [file normalize [info script]]]
set build [file normalize $here/../build/display_fit]
file mkdir $build
read_verilog -sv $here/../rtl/engines/ku5p_display_store.sv
synth_design -mode out_of_context -part xcku5p-ffvb676-2-i -top ku5p_display_store
create_clock -period 8.000 [get_ports clk]
opt_design
place_design
route_design
report_utilization -file $build/utilization.rpt
report_timing_summary -file $build/timing.rpt
set urams [get_cells -hier -filter {REF_NAME =~ URAM288*}]
if {[llength $urams] == 0} {error "Framebuffer did not map to UltraRAM"}
set paths [get_timing_paths -max_paths 1]
if {![llength $paths] || [get_property SLACK $paths] < 0} {error "Framebuffer missed 125 MHz timing"}
puts "PASS UltraRAM blocks [llength $urams], 125 MHz display memory"
