# Invoked by Python in a fresh build/.work-* directory.
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build]
if {[file dirname [pwd]] ne $out || ![string match .work-* [file tail [pwd]]]} {
    error "Run scripts/build.py from the repository root."
}

if {$argv eq "prog"} {
    set bit [file join $out genesis.bit]
    if {![file isfile $bit]} { error "Run build first." }
    open_hw_manager
    connect_hw_server
    set targets [get_hw_targets -quiet]
    if {[llength $targets] != 1} {
        error "Expected one JTAG target, found [llength $targets]. Connect only the Nexys A7-100T."
    }
    open_hw_target [lindex $targets 0]
    set devices [get_hw_devices -quiet xc7a100t_*]
    if {[llength $devices] != 1} {
        error "Expected one xc7a100t, found [llength $devices]."
    }
    set device [lindex $devices 0]
    set_property PROGRAM.FILE $bit $device
    program_hw_devices $device
    close_hw_target
    disconnect_hw_server
    close_hw_manager
    puts "Programmed $device from $bit"
    return
}

if {$argv ni {build xsim pins} || ![file isfile boot.hex]} { error "Missing action or firmware." }
set fd [open [file join $root rtl files.f] r]
set rtl {}
foreach line [split [read $fd] "\n"] {
    set line [string trim $line]
    if {$line ne ""} { lappend rtl [file join $root $line] }
}
close $fd

proc simulate {bench files libraries} {
    global root
    set sim [file join $root sim]
    exec xvlog -i $sim {*}$files [file join $sim $bench.v] 2>@1
    # Keep objects in this invocation's fresh workspace until XSim exits.
    # On Windows, parallel xelab workers can still hold files during cleanup.
    exec xelab --incr -timescale 1ns/1ps -s smoke $bench {*}$libraries 2>@1
    set stream [open {|xsim smoke -R 2>@1} r]
    set passed 0
    while {[gets $stream line] >= 0} {
        puts $line
        flush stdout
        if {[regexp {^GENESIS (PINS )?PASS\r?$} $line]} { set passed 1 }
    }
    close $stream
    if {!$passed} { error "$bench failed" }
}

if {$argv eq "xsim"} {
    simulate tb_top $rtl {}
    return
}

foreach file $rtl { read_verilog $file }
read_xdc [file join $root constraints nexys_a7_100t.xdc]
synth_design -top top -part xc7a100tcsg324-1
opt_design
place_design
route_design
foreach delay {max min} {
    set path [get_timing_paths -delay_type $delay -max_paths 1]
    if {![llength $path]} { error "Missing $delay timing path" }
    set slack [get_property SLACK $path]
    puts "Worst $delay slack: $slack ns"
    if {$slack < 0} { error "Failed $delay timing check" }
}

if {$argv eq "pins"} {
    write_verilog -mode funcsim routed.v
    simulate tb_pins {routed.v} {-L unisims_ver glbl}
    return
}
# Show packed resources after routing, including any constant ROM optimisation.
report_utilization
report_timing_summary -max_paths 1
write_bitstream genesis.bit
