# In-memory synthesis to test synthesis speed, utilization, and timing
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]

set rtl_files [glob -nocomplain [file join $root_dir rtl *.v]]
read_verilog $rtl_files
read_xdc [file join $root_dir constr nexys_a7.xdc]

synth_design -top aes_gcm_fpga_top -part xc7a100tcsg324-1

report_utilization -file [file join $root_dir synth_utilization.rpt]
report_timing_summary -file [file join $root_dir synth_timing.rpt]

puts "DIRECT_SYNTH_FINISHED_SUCCESSFULLY"
