# Copyright (c) 2026 dbontr
# SPDX-License-Identifier: BSD-3-Clause
#
# Usage: vivado -mode batch -source build.tcl -tclargs 8 /path/to/AUP-ZU3 /output/dir validate
# Replace "validate" with "build" to synthesize, implement and export the overlay.
# AMD's board-specific PS initialization is sourced from the pinned AUP-ZU3 tree.

if {[llength $argv] != 4} {
    error "Usage: build.tcl {4|8} <vendor-repo-root> <output-dir> {validate|build}"
}
lassign $argv ddr_size vendor_root output_root action
if {$ddr_size ni {4 8} || $action ni {validate build}} {
    error "DDR size must be 4 or 8; action must be validate or build"
}
if {![string match 2025.2* [version -short]]} {
    error "The AUP-ZU3 PYNQ 4.0 hardware flow requires Vivado 2025.2"
}
set vendor_root [file normalize $vendor_root]
set output_root [file normalize $output_root]
set ps_script [file join $vendor_root AUP-ZU3 petalinux_bsp hardware_project run_create_zynq_ultra_ps.tcl]
if {![file isfile $ps_script]} {
    error "Pinned AUP-ZU3 PS configuration not found: $ps_script"
}
file mkdir $output_root

set design aupzu3_dma64
set project_name "${design}_${ddr_size}gb"
set project_dir [file join $output_root $project_name]
if {[file exists $project_dir]} {
    error "Output project exists: $project_dir. Use a distinct empty output directory."
}
create_project $project_name $project_dir -part xczu3eg-sfvc784-2-e
create_bd_design $design
source $ps_script
create_zynq_ultra_ps $ddr_size

set ps zynq_ultra_ps_e_0
set ps_cell [get_bd_cells $ps]
set expected_width [expr {$ddr_size == 8 ? "8 Bits" : "16 Bits"}]
set expected_group [expr {$ddr_size == 8 ? 2 : 1}]
if {[get_property CONFIG.PSU__DDRC__DRAM_WIDTH $ps_cell] ne $expected_width ||
    [get_property CONFIG.PSU__DDRC__BG_ADDR_COUNT $ps_cell] ne $expected_group} {
    error "The PS DDR parameters do not match the $ddr_size GiB board"
}
set_property -dict [list CONFIG.PSU__USE__M_AXI_GP0 {1} CONFIG.PSU__USE__M_AXI_GP2 {0} \
                         CONFIG.PSU__USE__S_AXI_GP2 {1} \
                         CONFIG.PSU__USE__IRQ0 {1}] $ps_cell
if {[llength [get_bd_intf_pins -quiet ${ps}/S_AXI_HP0_FPD]] != 1 ||
    [llength [get_bd_intf_pins -quiet ${ps}/M_AXI_HPM0_FPD]] != 1} {
    error "Expected PS-PL high-performance interfaces are not enabled"
}

set dma axi_dma_0
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma $dma
set_property -dict [list \
    CONFIG.c_include_sg {0} \
    CONFIG.c_include_mm2s {1} \
    CONFIG.c_include_s2mm {1} \
    CONFIG.c_addr_width {64} \
    CONFIG.c_sg_length_width {23} \
    CONFIG.c_m_axi_mm2s_data_width {64} \
    CONFIG.c_m_axi_s2mm_data_width {64} \
] [get_bd_cells $dma]
if {[get_property CONFIG.c_addr_width [get_bd_cells $dma]] ne "64"} {
    error "AXI DMA 64-bit address setting did not take effect"
}

set fifo axis_data_fifo_0
create_bd_cell -type ip -vlnv xilinx.com:ip:axis_data_fifo $fifo
set_property CONFIG.FIFO_MODE {1} [get_bd_cells $fifo]
connect_bd_intf_net [get_bd_intf_pins ${dma}/M_AXIS_MM2S] [get_bd_intf_pins ${fifo}/S_AXIS]
connect_bd_intf_net [get_bd_intf_pins ${fifo}/M_AXIS] [get_bd_intf_pins ${dma}/S_AXIS_S2MM]

set control_sc axi_smc_ctrl
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect $control_sc
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] [get_bd_cells $control_sc]
connect_bd_intf_net [get_bd_intf_pins ${ps}/M_AXI_HPM0_FPD] [get_bd_intf_pins ${control_sc}/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins ${control_sc}/M00_AXI] [get_bd_intf_pins ${dma}/S_AXI_LITE]

set data_sc axi_smc_ddr
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect $data_sc
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {1}] [get_bd_cells $data_sc]
connect_bd_intf_net [get_bd_intf_pins ${dma}/M_AXI_MM2S] [get_bd_intf_pins ${data_sc}/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins ${dma}/M_AXI_S2MM] [get_bd_intf_pins ${data_sc}/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins ${data_sc}/M00_AXI] [get_bd_intf_pins ${ps}/S_AXI_HP0_FPD]

set reset rst_pl0
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset $reset
connect_bd_net [get_bd_pins ${ps}/pl_resetn0] [get_bd_pins ${reset}/ext_reset_in]
set clock [get_bd_pins ${ps}/pl_clk0]
set clock_sinks [list \
    ${ps}/maxihpm0_fpd_aclk ${ps}/saxihp0_fpd_aclk \
    ${dma}/s_axi_lite_aclk ${dma}/m_axi_mm2s_aclk ${dma}/m_axi_s2mm_aclk \
    ${fifo}/s_axis_aclk ${control_sc}/ACLK ${control_sc}/S00_ACLK ${control_sc}/M00_ACLK ${data_sc}/ACLK ${data_sc}/S00_ACLK ${data_sc}/S01_ACLK ${data_sc}/M00_ACLK \
    ${reset}/slowest_sync_clk]
foreach sink $clock_sinks {
    if {[llength [get_bd_pins -quiet $sink]] != 1} {
        error "Expected clock pin not found: $sink"
    }
    connect_bd_net $clock [get_bd_pins $sink]
}
connect_bd_net [get_bd_pins ${reset}/peripheral_aresetn] \
    [get_bd_pins ${dma}/axi_resetn] [get_bd_pins ${fifo}/s_axis_aresetn]
connect_bd_net [get_bd_pins ${reset}/interconnect_aresetn] \
    [get_bd_pins ${control_sc}/ARESETN] [get_bd_pins ${control_sc}/M00_ARESETN] [get_bd_pins ${data_sc}/ARESETN] [get_bd_pins ${data_sc}/M00_ARESETN]

set interrupt xlconcat_dma
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat $interrupt
set_property CONFIG.NUM_PORTS {2} [get_bd_cells $interrupt]
connect_bd_net [get_bd_pins ${dma}/mm2s_introut] [get_bd_pins ${interrupt}/In0]
connect_bd_net [get_bd_pins ${dma}/s2mm_introut] [get_bd_pins ${interrupt}/In1]
connect_bd_net [get_bd_pins ${interrupt}/dout] [get_bd_pins ${ps}/pl_ps_irq0]

assign_bd_address
validate_bd_design
save_bd_design
set address_report [file join $output_root "${project_name}-address-map.txt"]
# Record the actual mapped AXI address segments, including high DDR.
set report [open $address_report w]
try {
    foreach space_name [list ${dma}/Data_MM2S ${dma}/Data_S2MM] {
        set spaces [get_bd_addr_spaces -quiet $space_name]
        if {[llength $spaces] != 1} {
            error "Cannot identify DMA address space: $space_name"
        }
        set upper_seen 0
        foreach segment [get_bd_addr_segs -quiet -of_objects $spaces] {
            set offset [get_property OFFSET $segment]
            set length [get_property RANGE $segment]
            puts $report "$space_name [get_property NAME $segment] OFFSET=$offset RANGE=$length"
            if {$offset ne "" && [expr {wide($offset)}] >= 0x800000000} {
                set upper_seen 1
            }
        }
        if {!$upper_seen} {
            error "High DDR not mapped for $space_name; inspect the Vivado Address Editor"
        }
    }
} finally {
    close $report
}
puts "DMA64_BD_VALIDATED=$ddr_size GB"
puts "DMA64_ADDRESS_REPORT=$address_report"
if {$action eq "validate"} {
    exit 0
}

set bd_file [get_files "${design}.bd"]
make_wrapper -files $bd_file -top
set wrapper [file join $project_dir "${project_name}.gen" sources_1 bd $design hdl "${design}_wrapper.v"]
add_files -norecurse $wrapper
set_property top "${design}_wrapper" [current_fileset]
update_compile_order -fileset sources_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set status [get_property STATUS [get_runs impl_1]]
if {![string match "*Complete*" $status]} {
    error "Implementation did not finish successfully: $status"
}
set artifact_prefix [file join $output_root "${project_name}"]
write_hw_platform -include_bit -force -fixed "${artifact_prefix}.xsa"
set bit_file [file join $project_dir "${project_name}.runs" impl_1 "${design}_wrapper.bit"]
set hwh_file [file join $project_dir "${project_name}.gen" sources_1 bd $design hw_handoff "${design}.hwh"]
foreach input [list $bit_file $hwh_file] {
    if {![file isfile $input]} {error "Missing expected Vivado output: $input"}
}
file copy -force $bit_file "${artifact_prefix}.bit"
file copy -force $hwh_file "${artifact_prefix}.hwh"
puts "DMA64_XSA=${artifact_prefix}.xsa"
puts "DMA64_BIT=${artifact_prefix}.bit"
puts "DMA64_HWH=${artifact_prefix}.hwh"
