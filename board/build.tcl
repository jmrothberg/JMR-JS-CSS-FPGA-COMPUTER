set board [file dirname [file normalize [info script]]]
set root [file dirname $board]
set out $root/build/board
if {[info exists ::env(KU5P_BUILD_DIR)]} {set out [file normalize $::env(KU5P_BUILD_DIR)]}
file mkdir $out
cd $out
set part xcku5p-ffvb676-2-i
create_project js_ku5p $out/project -part $part -force
set_param general.maxThreads 2
set files [glob $root/rtl/engines/*pkg.sv]
foreach dir {engines phys video} {
    foreach f [glob $root/rtl/$dir/*.sv] {
        if {$f ni $files} {lappend files $f}
    }
}
add_files [concat $files $root/rtl/jmr_js_core.sv [glob $board/*.sv]]
foreach f [concat [glob $root/vectors/*.hex] $board/hdmi_registers.hex] {
    file copy -force $f $out/[file tail $f]
}
set_property top js_ku5p [current_fileset]
set_property verilog_define SYNTHESIS [current_fileset]
add_files -fileset constrs_1 [list $board/motherboard.xdc $board/core.xdc]
update_compile_order -fileset sources_1
set core_divisor 6
if {[info exists ::env(KU5P_CORE_DIVISOR)]} {set core_divisor $::env(KU5P_CORE_DIVISOR)}
if {$core_divisor ni {6 7 8}} {error "Expected an integer core divider of 6, 7 or 8"}
set vm_period_ns [expr {2.0 * $core_divisor}]
synth_design -generic CORE_DIVISOR=$core_divisor -top js_ku5p -part $part -flatten_hierarchy rebuilt
report_utilization -file utilization_synth.rpt
write_checkpoint -force synth.dcp
source $board/implement.tcl
