# Build Vivado project with dynamic UART host interface, 7-segment display,
# bitstream generation, and updated post-implementation reports.
# Usage (from repository root or Code/):
#   vivado -mode batch -source Code/scripts/build_uart_bitstream.tcl

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set rpt_dir    [file join $root_dir reports]

source [file join $script_dir create_project.tcl]

# Ensure aes_gcm_uart_top and nexys_a7_uart.xdc are active
set_property top aes_gcm_uart_top [current_fileset]
update_compile_order -fileset sources_1

# Run synthesis & implementation through bitstream
reset_run synth_1
reset_run impl_1

puts "Launching synthesis and implementation for aes_gcm_uart_top..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set status [get_property STATUS [get_runs impl_1]]
puts "UART Implementation Status: $status"

if {[string match "*write_bitstream Complete*" $status] || [string match "*Complete!*" $status]} {
    file mkdir $rpt_dir
    open_run impl_1
    report_utilization -file [file join $rpt_dir aes_gcm_uart_top_utilization_placed.rpt]
    report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -max_paths 10 -input_pins -routable_nets -file [file join $rpt_dir aes_gcm_uart_top_timing_summary_routed.rpt]
    puts "SUCCESS: Bitstream generated at:"
    puts "  [file join $root_dir vivado_proj aes_gcm.runs impl_1 aes_gcm_uart_top.bit]"
    puts "SUCCESS: Reports exported to $rpt_dir"
    exit 0
} else {
    puts "ERROR: Implementation failed with status: $status"
    exit 1
}
