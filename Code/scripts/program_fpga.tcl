# Auto-program Nexys A7 FPGA with aes_gcm_uart_top.bit
set bit_file [file normalize [file join [file dirname [info script]] ".." "vivado_proj" "aes_gcm.runs" "impl_1" "aes_gcm_uart_top.bit"]]

if {![file exists $bit_file]} {
    puts "ERROR: Bitstream file not found at: $bit_file"
    exit 1
}

puts "=== Opening Vivado Hardware Manager ==="
open_hw_manager
connect_hw_server -allow_non_jtag

puts "=== Searching for Hardware Targets ==="
if {[catch {open_hw_target} err]} {
    puts "[-] No active JTAG hardware target found. Please ensure:"
    puts "    1. The Nexys A7 USB cable is plugged into your PC (port J6)."
    puts "    2. The board power switch (SW16) is toggled to ON."
    puts "    3. The JTAG jumper (JP1) is set to 'USB'."
    disconnect_hw_server
    close_hw_manager
    exit 1
}

set device [lindex [get_hw_devices xc7a100t*] 0]
if {$device eq ""} {
    puts "ERROR: No xc7a100t FPGA target detected! Check USB connection and power switch."
    close_hw_target
    disconnect_hw_server
    close_hw_manager
    exit 1
}

puts "=== Programming FPGA Device: $device ==="
current_hw_device $device
refresh_hw_device -update_hw_probes false $device
set_property PROGRAM.FILE $bit_file $device
program_hw_devices $device
refresh_hw_device $device

puts "=== SUCCESS: FPGA successfully programmed with AES-GCM UART Accelerator ==="
close_hw_target
disconnect_hw_server
close_hw_manager
exit 0
