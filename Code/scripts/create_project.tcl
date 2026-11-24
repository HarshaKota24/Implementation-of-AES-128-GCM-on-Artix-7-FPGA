# Create or open a Vivado project for AES-128-GCM on xc7a100tcsg324-1.
# Usage (Vivado Tcl console or batch):
#   vivado -mode batch -source scripts/create_project.tcl

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set proj_dir   [file join $root_dir vivado_proj]
set proj_file  [file join $proj_dir aes_gcm.xpr]
set part       xc7a100tcsg324-1

if {[current_project -quiet] eq ""} {
    if {[file exists $proj_file]} {
        puts "Opening existing project: $proj_file"
        open_project $proj_file
    } else {
        file mkdir $proj_dir
        create_project aes_gcm $proj_dir -part $part
        set rtl_files [glob -nocomplain [file join $root_dir rtl *.v]]
        set tb_files  [glob -nocomplain [file join $root_dir tb *.v]]
        set xdc_files [glob -nocomplain [file join $root_dir constr *.xdc]]

        add_files -norecurse $rtl_files
        add_files -fileset sim_1 -norecurse $tb_files
        add_files -fileset constrs_1 -norecurse $xdc_files

        set_property top aes_gcm_fpga_top [current_fileset]
        update_compile_order -fileset sources_1

        set_property top tb_aes_gcm [get_filesets sim_1]
        update_compile_order -fileset sim_1
        puts "Created project: $proj_file"
    }
} else {
    puts "Project already open: [current_project]"
}
