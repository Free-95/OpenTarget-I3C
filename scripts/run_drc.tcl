# Disable background DRC during GDS read
drc off

gds read integration/spi_opentarget_i3c_top.gds
load spi_opentarget_i3c_top

# Use full GF180MCU sign-off DRC with Euclidean spacing
drc style drc(full)
drc euclidean on
drc on

# Explicitly check the entire top cell and wait for completion
select top cell
drc check
drc catchup

# Create signoff directory if missing
if {![file isdirectory "signoff"]} {
    file mkdir signoff
}

# Open the report file for writing
set report_file [open "signoff/magic_drc_report.rpt" w]

# Get total count and per-rule breakdown
set total_count [drc list count total]
set drc_details [drc list count]

puts $report_file "========================================"
puts $report_file "MAGIC DRC SUMMARY REPORT (drc(full))"
puts $report_file "Total DRC Errors: $total_count"
puts $report_file "========================================\n"

foreach {err_msg err_count} $drc_details {
    puts $report_file "$err_count \t| $err_msg"
}

close $report_file
quit -noprompt

