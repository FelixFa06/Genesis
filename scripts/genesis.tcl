# Run from any directory. Outputs and all relative $readmemh paths live in build/.
set root [file normalize [file join [file dirname [info script]] ..]]
if {$argc != 1 || [lindex $argv 0] ni {sim synth build}} {
    error "Expected -tclargs sim, synth or build"
}
set action [lindex $argv 0]
# Run from the checkout root so wsl.exe maps the same directory on Windows.
cd $root
if {[info exists ::env(GENESIS_PYTHON)]} {
    set python [list $::env(GENESIS_PYTHON)]
} elseif {$::tcl_platform(platform) ne "windows"} {
    set python [list python3]
} elseif {[info exists ::env(GENESIS_WSL)] || [file isfile build/linux-tools/usr/bin/riscv64-unknown-elf-gcc]} {
    set distro Ubuntu
    if {[info exists ::env(GENESIS_WSL)]} { set distro $::env(GENESIS_WSL) }
    set python [list wsl.exe -d $distro -- python3]
} elseif {[auto_execok py] ne ""} {
    set python [list py -3]
} else {
    set python [list python]
}
# Do not leak Vivado's embedded Python settings into the build interpreter.
exec {*}$python -E scripts/build.py firmware >@stdout 2>@stderr

set out [file join $root build [expr {$action eq "build" ? "fpga" : $action}]]
file mkdir $out
cd $out
set fd [open [file join $root rtl files.f] r]
set rtl {}
foreach line [split [read $fd] "\n"] {
    set line [string trim $line]
    if {$line ne ""} { lappend rtl [file join $root $line] }
}
close $fd
foreach name {vga_font.txt scancode.txt shift_ascii.txt} {
    file copy -force [file join $root assets $name] .
}
file copy -force [file join $root build firmware boot.hex] .

if {$action eq "sim"} {
    exec xvlog {*}$rtl [file join $root sim tb_top.v] >@stdout 2>@stderr
    exec xelab -debug typical -timescale 1ns/1ps -s smoke tb_top >@stdout 2>@stderr
    set output [exec xsim smoke -R 2>@1]
    puts $output
    if {[string first "GENESIS PASS" $output] < 0} { error "Smoke test failed" }
} else {
    foreach file $rtl { read_verilog $file }
    read_xdc [file join $root constraints nexys_a7_100t.xdc]
    synth_design -top top -part xc7a100tcsg324-1
    report_utilization -file utilization_synth.rpt
    if {$action eq "build"} {
        opt_design
        place_design
        route_design
        report_utilization -file utilization.rpt
        report_timing_summary -file timing.rpt
        write_checkpoint -force genesis.dcp
        foreach delay {max min} {
            set path [get_timing_paths -delay_type $delay -max_paths 1]
            if {![llength $path] || [get_property SLACK $path] < 0} {
                error "Failed $delay timing check. See timing.rpt"
            }
        }
        write_bitstream -force genesis.bit
    }
}
