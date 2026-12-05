# Report reset synchronization and fabric distribution separately. This also
# checks that the implementation retained the two synchronizer registers.
set sync_q [get_pins -hier -regexp {.*vm_reset_release_reg\[1\]/Q}]
set dist_q [get_pins -hier -regexp {.*vm_reset_local_n_reg[^/]*/Q}]
if {![llength $sync_q] || ![llength $dist_q]} {error "Missing VM reset stages"}
set rr [open vm_reset.rpt w]
puts $rr "VM clock period (ns): [get_property PERIOD [get_clocks vm_clk]]"
puts $rr "Distribution registers: [llength $dist_q]"
foreach {label sources} [list synchronizer $sync_q distribution $dist_q] {
    puts $rr "$label setup paths"
    puts $rr [report_timing -from $sources -to [get_clocks vm_clk] -max_paths 3 -return_string]
}
close $rr
