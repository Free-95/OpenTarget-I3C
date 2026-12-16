drc off

gds read integration/spi_opentarget_i3c_top.gds
load spi_opentarget_i3c_top

# Extract layout to local .ext files and flag any disconnected same-name nets
extract do local
extract unique
extract all

# Configure LVS-clean SPICE output with an explicit top-level .subckt
ext2spice lvs
ext2spice subcircuit top on
ext2spice -o integration/spi_opentarget_i3c_top_extracted.spice

# Clean up all intermediate .ext files generated in the root directory
foreach ext_file [glob -nocomplain *.ext] {
    file delete $ext_file
}

quit -noprompt

