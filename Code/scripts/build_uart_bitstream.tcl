# Build Vivado project with dynamic UART host interface and generate bitstream
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set proj_file  [file join $root_dir vivado_proj aes_gcm.xpr]

open_project $proj_file

# Add new UART RTL and XDC files
set new_rtl [list \
    [file join $root_dir rtl uart_rx.v] \
    [file join $root_dir rtl uart_tx.v] \
    [file join $root_dir rtl gf128_mul_8bit.v] \
    [file join $root_dir rtl aes_gcm_uart_top.v] \
]
set new_xdc [file join $root_dir constr nexys_a7_uart.xdc]

add_files -norecurse $new_rtl
add_files -fileset constrs_1 -norecurse $new_xdc

# Set aes_gcm_uart_top as the top module
set_property top aes_gcm_uart_top [current_fileset]
update_compile_order -fileset sources_1

# Run synthesis & implementation through bitstream
reset_run synth_1
reset_run impl_1

puts "Launching synthesis and implementation for UART top..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set status [get_property STATUS [get_runs impl_1]]
puts "UART Implementation Status: $status"

if {[string match "*write_bitstream Complete*" $status] || [string match "*Complete!*" $status]} {
    puts "SUCCESS: UART Bitstream generated successfully at:"
    puts "[file join $root_dir vivado_proj aes_gcm.runs impl_1 aes_gcm_uart_top.bit]"
} else {
    puts "ERROR: Implementation failed with status: $status"
    exit 1
}
