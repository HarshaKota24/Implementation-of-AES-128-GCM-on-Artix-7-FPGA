# Run synthesis on the project
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set proj_file  [file join $root_dir vivado_proj aes_gcm.xpr]

open_project $proj_file
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
puts "Synthesis Status: [get_property STATUS [get_runs synth_1]]"
open_run synth_1
report_utilization -file [file join $root_dir synth_utilization.rpt]
report_timing_summary -file [file join $root_dir synth_timing.rpt]
puts "Synthesis and reporting finished successfully!"
