# Batch behavioral simulation of tb_aes_gcm, tb_aes128, and tb_uart_accelerator.
# Usage:
#   vivado -mode batch -source scripts/run_sim.tcl

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]

source [file join $script_dir create_project.tcl]

set_property -name {xsim.simulate.runtime} -value {5ms} -objects [get_filesets sim_1]

# AES-128 primitive test
set_property top tb_aes128 [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
run 5ms
close_sim -quiet

# AES-GCM known-answer test
set_property top tb_aes_gcm [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
run 5ms
close_sim -quiet

# UART Host Accelerator test
set_property top tb_uart_accelerator [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
run 10ms
close_sim -quiet

puts "run_sim.tcl: ALL SIMULATIONS FINISHED SUCCESSFULLY"
