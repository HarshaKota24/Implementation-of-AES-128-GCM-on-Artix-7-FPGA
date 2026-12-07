# Batch behavioral simulation of all verification testbenches.
# Usage (from repository root or Code/):
#   vivado -mode batch -source Code/scripts/run_sim.tcl

set script_dir [file dirname [file normalize [info script]]]

source [file join $script_dir create_project.tcl]

set_property -name {xsim.simulate.runtime} -value {10ms} -objects [get_filesets sim_1]

set tb_list {tb_aes128 tb_gf128_mul_comp tb_seven_seg tb_aes_gcm tb_uart_accelerator}

foreach tb_top $tb_list {
    puts "=== Running behavioral simulation: $tb_top ==="
    set_property top $tb_top [get_filesets sim_1]
    update_compile_order -fileset sim_1
    launch_simulation
    run all
    close_sim -quiet
}

puts "run_sim.tcl: ALL SIMULATIONS FINISHED SUCCESSFULLY"
exit 0
