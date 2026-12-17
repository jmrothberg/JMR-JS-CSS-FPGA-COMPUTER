if {![info exists synthesis_started]} {error "Resource analysis only. Rebuild with board/build.tcl."}
proc check_inputs {} {
    global board root synthesis_started
    foreach f [glob $root/rtl/*/*.sv $root/rtl/*.sv $root/vectors/*.hex $board/*.sv $board/*.xdc $board/*.tcl] {
        if {[file mtime $f] >= $synthesis_started} {error "Inputs changed during build: $f. Rebuild before programming."}
    }
}
check_inputs
read_xdc $board/timing.xdc
if {[llength [get_clocks -of_objects [get_pins bc/O]]] != 1} {error "Missing fabric launch clock for SD outputs"}
if {![llength [get_cells -quiet -hierarchical -filter {NAME =~ *call_arg_q_reg* && IS_SEQUENTIAL}]]} {error "Missing native operand captures"}
opt_design -directive ExploreArea
report_utilization -hierarchical -file hierarchy_opt.rpt
report_utilization -file utilization_opt.rpt
set_param general.maxThreads 8
write_checkpoint -force optimized.dcp
place_design -directive Explore
write_checkpoint -force placed.dcp
report_timing_summary -file timing_placed.rpt
phys_opt_design -directive Explore
write_checkpoint -force post_place.dcp
route_design -directive Explore
write_checkpoint -force post_route.dcp
phys_opt_design -directive Explore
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
if {![info exists vm_period_ns]} {error "Expected VM period missing"}
if {abs([get_property PERIOD [get_clocks vm_clk]] - $vm_period_ns) > 0.001} {error "VM clock constraint missing"}
foreach name {ram_forward pixel_forward_clk vm_clk} {
    if {[llength [get_clocks -quiet $name]] != 1} {error "Missing $name clock"}
}
set route [report_route_status -return_string]
if {![regexp {# of nets with routing errors\.+\s*:\s*0\s} $route]} {error "Routing errors"}
set summary [report_timing_summary -return_string]
if {![string match {*All user specified timing constraints are met.*} $summary]} {error "Timing summary failed, including pulse widths"}
check_inputs
# The C3 recovery loader owns flash address zero. Produce only an application
# and its matching update manifest. Never program a raw image from this flow.
write_bitstream -force a200t_800p.bit
exec python3 -c {import sys; sys.path.insert(0,sys.argv[1]); from tools.a200t_update import seal,APP; seal(APP)} $root
puts "Built A200T_800p. Physical board acceptance remains."

