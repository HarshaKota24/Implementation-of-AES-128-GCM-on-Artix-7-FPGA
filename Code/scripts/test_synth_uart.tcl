set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]

set rtl_files [glob -nocomplain [file join $root_dir rtl *.v]]
read_verilog $rtl_files
read_xdc [file join $root_dir constr nexys_a7_uart.xdc]

synth_design -top aes_gcm_uart_top -part xc7a100tcsg324-1

report_utilization
report_timing_summary -max_paths 5

puts "UART_DIRECT_SYNTH_FINISHED_SUCCESSFULLY"
exit 0
