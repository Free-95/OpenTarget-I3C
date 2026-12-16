set pdk_root $::env(PDK_ROOT)
set scl "gf180mcu_fd_sc_mcu7t5v0"

# Circuit 1: Layout-extracted SPICE
set circuit1 [readnet spice integration/spi_opentarget_i3c_top_extracted.spice]

# Circuit 2: Standard cell SPICE library + powered Verilog netlist
set circuit2 [readnet spice "$pdk_root/gf180mcuD/libs.ref/$scl/spice/$scl.spice"]
readnet verilog integration/spi_opentarget_i3c_top.pnl.v $circuit2

# Run LVS using the PDK setup file
lvs "$circuit1 spi_opentarget_i3c_top" "$circuit2 spi_opentarget_i3c_top" \
    "$pdk_root/gf180mcuD/libs.tech/netgen/gf180mcuD_setup.tcl" \
    signoff/lvs_report.rpt

quit

