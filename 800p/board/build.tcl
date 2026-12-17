set synthesis_started [clock seconds]
set board [file dirname [file normalize [info script]]]
set root [file dirname $board]
set out $root/build/board
file mkdir $out
cd $out
set part xc7a200tfbg484-1
create_project top_a200t_d2a1 $out/project -part $part -force
set_param general.maxThreads 8
set files [glob $root/rtl/engines/*pkg.sv]
foreach dir {engines phys video} {
    foreach f [glob $root/rtl/$dir/*.sv] {
        if {$f ni $files} {lappend files $f}
    }
}
add_files [concat $files $root/rtl/jmr_js_core.sv [glob $board/*.sv]]
foreach f [glob $root/vectors/*.hex] {
    file copy -force $f $out/[file tail $f]
}
set_property top top_a200t_d2a1 [current_fileset]
set_property verilog_define SYNTHESIS [current_fileset]
add_files -fileset constrs_1 [list $board/pins.xdc $board/core.xdc]
update_compile_order -fileset sources_1
# Temporary qualification speed. All derived baud rates and the
# animation divider use the same divisor as the physical clock generator.
set core_divisor 16
set vm_period_ns [expr {2.0 * $core_divisor}]
synth_design -generic CORE_DIVISOR=$core_divisor -directive AreaOptimized_high -top top_a200t_d2a1 -part $part -flatten_hierarchy rebuilt
report_utilization -file utilization_synth.rpt
report_utilization -hierarchical -file hierarchy.rpt
write_checkpoint -force synth.dcp
source $board/implement.tcl
