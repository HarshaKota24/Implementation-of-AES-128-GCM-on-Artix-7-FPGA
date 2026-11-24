# Script to run implementation and generate bitstream
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set proj_file  [file join $root_dir vivado_proj aes_gcm.xpr]

open_project $proj_file

# Reset implementation run if it already ran or failed
reset_run impl_1

# Launch implementation and run through bitstream generation
puts "Starting implementation and bitstream generation..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set status [get_property STATUS [get_runs impl_1]]
puts "Implementation Status: $status"

if {[string match "*write_bitstream Complete*" $status] || [string match "*Complete!*" $status]} {
    puts "SUCCESS: Bitstream generated successfully!"
    open_run impl_1
    report_timing_summary -file [file join $root_dir impl_timing.rpt]
    report_utilization -file [file join $root_dir impl_utilization.rpt]
    puts "Reports saved to impl_timing.rpt and impl_utilization.rpt"
} else {
    puts "ERROR: Implementation failed with status: $status"
    exit 1
}
