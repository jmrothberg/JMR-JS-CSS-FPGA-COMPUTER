read_xdc $board/hyperram_io.xdc
read_xdc $board/native_argument_pipeline.xdc
if {[llength [get_clocks -of_objects [get_pins cpu_clock/O]]] != 1} {error "Missing fabric launch clock for SD outputs"}
if {![llength [get_cells -quiet -hierarchical -filter {NAME =~ *call_arg_q_reg* && IS_SEQUENTIAL}]]} {error "Missing native operand captures"}
opt_design
set_param general.maxThreads 8
place_design -directive Explore
write_checkpoint -force placed.dcp
report_timing_summary -file timing_placed.rpt
# Route the HyperRAM clock from the I/O side before optimizing data paths.
# Unroute first or Vivado can silently keep the clock tree chosen by placement.
set ram_net [get_nets -of_objects [get_pins ram_clock/O]]
route_design -unroute -nets $ram_net
set_property USER_CLOCK_ROOT X0Y1 $ram_net
update_clock_routing
if {[get_property CLOCK_ROOT $ram_net] ne "X0Y1"} {error "Unexpected HyperRAM clock root"}
phys_opt_design
route_design -directive Explore
report_route_status -file route.rpt
report_timing_summary -report_unconstrained -file timing.rpt
report_utilization -file utilization.rpt
report_cdc -file cdc.rpt
report_cdc -details -file cdc_details.rpt
report_drc -file drc.rpt
write_checkpoint -force routed.dcp
if {[llength [get_drc_violations -quiet -filter {SEVERITY == Error}]]} {error "Board DRC failed"}
foreach kind {setup hold} {
    set p [get_timing_paths -$kind -max_paths 1]
    if {![llength $p] || [get_property SLACK $p] < 0} {error "Board $kind timing failed"}
}
if {![info exists vm_period_ns]} {set vm_period_ns 12.0}
if {abs([get_property PERIOD [get_clocks vm_clk]] - $vm_period_ns) > 0.001} {error "VM clock constraint missing"}
foreach name {hram_forward hdmi_forward vm_clk} {
    if {[llength [get_clocks -quiet $name]] != 1} {error "Missing $name clock"}
}
set route [report_route_status -return_string]
if {![regexp {# of nets with routing errors\.+\s*:\s*0\s} $route]} {error "Routing errors"}
source $board/report_vm_clock.tcl
write_bitstream -force js_ku5p.bit
puts "Built JS_KU5P. Physical board acceptance remains."

