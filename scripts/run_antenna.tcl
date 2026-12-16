drc off

gds read integration/spi_opentarget_i3c_top.gds
load spi_opentarget_i3c_top

# Extract layout and run the internal antenna check
extract do local
extract all
antennacheck

# Clean up all intermediate .ext files
foreach ext_file [glob -nocomplain *.ext] {
    file delete $ext_file
}

quit -noprompt

