# Build with Vivado 2024.1:
# vivado -mode batch -source build.tcl -tclargs /path/to/Xilinx/AUP-ZU3 8 /output/directory
#
# Source the AMD AUP-ZU3 PS configuration rather than inventing DDR settings.
if {$argc != 3} {
    error "Usage: build.tcl VENDOR_AUP_ZU3_ROOT {4|8} OUTPUT_DIRECTORY"
}
lassign $argv vendor_root ddr_size output_dir
if {$ddr_size ni {4 8}} { error "DDR size must be 4 or 8" }
set vendor_ps [file join $vendor_root base run_create_zynq_ultra_ps.tcl]
if {![file isfile $vendor_ps]} { error "Missing vendor PS configuration: $vendor_ps" }
if {[version -short] ne "2024.1"} { error "Requires Vivado 2024.1" }
file mkdir $output_dir
set output_dir [file normalize $output_dir]
create_project dma_irq_qualification [file join $output_dir project] -part xczu3eg-sfvc784-2-e -force
create_bd_design dma_irq_qualification
source $vendor_ps
create_zynq_ultra_ps $ddr_size

set ps [get_bd_cells zynq_ultra_ps_e_0]
set_property -dict [list \
    CONFIG.PSU__USE__M_AXI_GP0 {1} \
    CONFIG.PSU__USE__S_AXI_GP2 {1} \
    CONFIG.PSU__USE__IRQ0 {1} \
    CONFIG.PSU__USE__IRQ1 {0} \
    CONFIG.PSU__FPGA_PL0_ENABLE {1} \
    CONFIG.PSU__CRL_APB__PL0_REF_CTRL__FREQMHZ {100} \
] $ps

set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_0]
set_property -dict [list CONFIG.c_include_sg {0} \
    CONFIG.c_include_mm2s {1} CONFIG.c_include_s2mm {1} \
    CONFIG.c_m_axi_mm2s_data_width {64} CONFIG.c_m_axi_s2mm_data_width {64} \
    CONFIG.c_m_axis_mm2s_tdata_width {64} CONFIG.c_s_axis_s2mm_tdata_width {64} \
    CONFIG.c_sg_length_width {23}] $dma
set slice [create_bd_cell -type ip -vlnv xilinx.com:ip:axis_register_slice:1.1 loopback_slice]
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXIS_MM2S] [get_bd_intf_pins $slice/S_AXIS]
connect_bd_intf_net [get_bd_intf_pins $slice/M_AXIS] [get_bd_intf_pins $dma/S_AXIS_S2MM]

set ctrl [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 ctrl_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $ctrl
connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_HPM0_FPD] [get_bd_intf_pins $ctrl/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $ctrl/M00_AXI] [get_bd_intf_pins $dma/S_AXI_LITE]

set mem [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 dma_memory_interconnect]
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {1}] $mem
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXI_MM2S] [get_bd_intf_pins $mem/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXI_S2MM] [get_bd_intf_pins $mem/S01_AXI]
# In Zynq UltraScale+ IP Integrator, PS S_AXI_HP0_FPD is the first noncoherent HP slave.
connect_bd_intf_net [get_bd_intf_pins $mem/M00_AXI] [get_bd_intf_pins $ps/S_AXI_HP0_FPD]

set reset [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 peripheral_reset]
connect_bd_net [get_bd_pins $ps/pl_clk0] [get_bd_pins $reset/slowest_sync_clk]
connect_bd_net [get_bd_pins $ps/pl_resetn0] [get_bd_pins $reset/ext_reset_in]
connect_bd_net [get_bd_pins $ps/pl_clk0] \
    [get_bd_pins $dma/s_axi_lite_aclk] [get_bd_pins $dma/m_axi_mm2s_aclk] \
    [get_bd_pins $dma/m_axi_s2mm_aclk] [get_bd_pins $slice/aclk] \
    [get_bd_pins $ctrl/aclk] [get_bd_pins $mem/aclk] \
    [get_bd_pins $ps/maxihpm0_fpd_aclk] [get_bd_pins $ps/saxihp0_fpd_aclk]
connect_bd_net [get_bd_pins $reset/peripheral_aresetn] \
    [get_bd_pins $dma/axi_resetn] [get_bd_pins $slice/aresetn]
connect_bd_net [get_bd_pins $reset/interconnect_aresetn] \
    [get_bd_pins $ctrl/aresetn] [get_bd_pins $mem/aresetn]

set concat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 dma_interrupts]
set_property CONFIG.NUM_PORTS {2} $concat
connect_bd_net [get_bd_pins $dma/mm2s_introut] [get_bd_pins $concat/In0]
connect_bd_net [get_bd_pins $dma/s2mm_introut] [get_bd_pins $concat/In1]
connect_bd_net [get_bd_pins $concat/dout] [get_bd_pins $ps/pl_ps_irq0]

assign_bd_address
validate_bd_design
save_bd_design
set bd [get_files -quiet */dma_irq_qualification.bd]
generate_target all $bd
make_wrapper -files $bd -top
add_files -norecurse [glob [file join $output_dir project dma_irq_qualification.gen sources_1 bd dma_irq_qualification hdl dma_irq_qualification_wrapper.v]]
set_property top dma_irq_qualification_wrapper [current_fileset]
update_compile_order -fileset sources_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property STATUS [get_runs synth_1]] ne "synth_design Complete!"} {
    error "Synthesis did not complete successfully"
}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "Implementation did not complete successfully"
}
set bitfile [get_property DIRECTORY [get_runs impl_1]]
set bitfile [file join $bitfile dma_irq_qualification_wrapper.bit]
if {![file isfile $bitfile]} { error "Bitstream not found: $bitfile" }
file copy -force $bitfile [file join $output_dir dma_irq_qualification.bit]
set hwh [file join $output_dir project dma_irq_qualification.gen sources_1 bd dma_irq_qualification hw_handoff dma_irq_qualification.hwh]
if {![file isfile $hwh]} { error "HWH not found: $hwh" }
file copy -force $hwh [file join $output_dir dma_irq_qualification.hwh]
write_hw_platform -fixed -include_bit -force -file [file join $output_dir dma_irq_qualification.xsa]
puts "VIVADO_BUILD=PASS; PHYSICAL_DMA_AND_IRQ=NOT_TESTED"
puts "The XSA export alone does not prove a programmed FPGA, DMA transfer, or IRQ."
