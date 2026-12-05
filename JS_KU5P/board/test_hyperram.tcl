set board [file dirname [file normalize [info script]]]
set root [file dirname $board]
set model [file normalize [lindex $argv 0]]
if {![file isfile $model]} {error "Pass the S80KS5122 Verilog model as the first Tcl argument"}
create_project -force memory_sim $root/build/memory_sim -part xcku5p-ffvb676-2-i
add_files -fileset sim_1 [list $model $root/rtl/engines/jmr_ui_snapshot.sv $board/jmr_hyperram_phy.sv $board/jmr_hyperram_bus.sv \
    $root/rtl/engines/jmr_ddr3_sram_bridge.sv $board/jmr_hyperram_sram.sv \
    $root/tests/tb_hyperram.sv $root/tests/tb_memory_port.sv]
foreach {top marker} {tb_hyperram HYPERRAM_BUS_PASS tb_memory_port HYPERRAM_PORT_PASS} {
    set_property top $top [get_filesets sim_1]
    if {$top eq "tb_memory_port" && [info exists ::env(KU5P_TEST_HALF_PERIOD_PS)]} {
        set_property generic "FABRIC_HALF_PERIOD_PS=$::env(KU5P_TEST_HALF_PERIOD_PS)" [get_filesets sim_1]
    }
    set_property xsim.simulate.runtime 1ms [get_filesets sim_1]
    launch_simulation
    close_sim
    set handle [open $root/build/memory_sim/memory_sim.sim/sim_1/behav/xsim/simulate.log r]
    set result [read $handle]
    close $handle
    if {[string first $marker $result] < 0} {error "$top did not report $marker"}
}
close_project
