# Genesis · 创世纪

**A living world on silicon.** Genesis is a five-stage RV32I computer for the
Digilent Nexys A7-100T. Our goal is to turn the pixels of `Hello World!`
into a landscape where sand falls, rain collects and seeds grow as you tilt
the board.

[中文开发与验收指南](docs/development.md) · [Architecture and MMIO](docs/architecture.md) · [Source notes](docs/origins.md)

## Phase 4 — tilt the board to steer gravity

A freestanding C program running on the FPGA handles line editing, wrapping,
scrolling and commands. The 25 MHz processor drives a 70 × 30 text plane
over 640 × 480 VGA. A 32-byte ASCII queue holds incoming keys while the CPU
is busy. The GPU draws into a pair of 320 × 240 indexed framebuffers. Each
world pixel covers 2 × 2 VGA pixels. The native text layer can overlay the
scene. A hardware cellular automaton updates sand and water in those same
banks. A hardware SPI controller samples the onboard ADXL362 accelerometer.
The RV32I firmware selects gravity from the tilt or the keyboard.

```text
GENESIS   /   RV32I   /   25 MHz   /   Phase 4
Type help for commands. Try world or world Hello World!

genesis> hello
Hello World!
genesis> fib 12
144
genesis> echo Let there be light
Let there be light
genesis> game
Find the seed in plots 1..32. Type quit to leave.
plot>
```

| Command | Result |
| --- | --- |
| `hello` | Print `Hello World!` |
| `time` | Milliseconds since reset, modulo 2³² |
| `fib n` | Unsigned Fibonacci for 0 through 47 |
| `echo text` | Print the argument |
| `clear` | Clear the ring and return to the first row |
| `game` | Find the seed in six guesses, or type `quit` |
| `demo` | Animated sunset lake. Space toggles the terminal overlay. Press Q to return |
| `create [text]` | Draw gold letters on a star field. Defaults to `Hello World!`. Press any printable key to return |
| `world [text]` | Run the mixed sand and water scene, or start paused with the supplied text made of sand |
| `tilt` | Print one signed X/Y/Z sample and sequence number, or `waiting` / `fault` |
| `help` | List commands |

Commands are case sensitive. Unknown commands print `Unknown Command`.
Backspace stops at the prompt. A command line accepts 127 printable characters.

Try `world Hello World!` with the switches facing you. Lower one edge and
watch the gold **W/A/S/D** highlight preview gravity (up/left/down/right).
Press **Space** to release the letters. Holding the board flat or close to a
diagonal keeps the last direction. The axis mapping still needs a board check.

Press **W/A/S/D** to take manual control and **T** to follow tilt again.
The **T:Tilt** label turns cyan when tracking, gray under manual control,
light gray while starting and orange on a sensor fault. The keyboard works
throughout. **Space** pauses or resumes, **R** resets the scene and **Q**
returns to the terminal. **1** selects paused sand letters, **2** the
waterfall and **3** the mixed basin. Resetting or switching scenes starts
gravity downward and keeps the control mode.

## Build and program

Run from the repository root with Python 3.8+, bare-metal RISC-V GCC and
Vivado with Artix-7 support. On Windows, replace python3 with python.

```sh
python3 scripts/build.py build    # check timing and generate build/genesis.bit
python3 scripts/build.py prog     # load it into the FPGA over JTAG
python3 scripts/build.py clean    # remove generated output, keep local tools
```

The only published file is `build/genesis.bit`. A rebuild invalidates the previous
image and checks setup and hold timing. To test PS/2 input through VGA pixels,
run `python3 scripts/sim.py --pins` separately. This runs implementation again
and simulates the routed netlist without changing the bitstream. Programming requires one connected
JTAG target with one xc7a100t. It does not write flash.

Connect VGA and a USB keyboard. CPU RESET restores the Phase 4 banner and
prompt. See the [development guide](docs/development.md) for tool selection,
simulation and board checks.

## Repository map

| Path | Contents |
| --- | --- |
| `rtl/core`, `rtl/memory` | Pipeline, dual-port ROM, RAM and load extension |
| `rtl/soc`, `rtl/top.v` | MMIO, clock, reset and board connections |
| `rtl/peripherals`, `rtl/gpu` | PS/2, key queue, ADXL362, GPU, framebuffers, text and VGA |
| `rtl/physics` | Block traversal, gravity and material exchanges |
| `software/boot`, `software/include` | Startup code, linker script and MMIO definitions |
| `software/terminal` | Console and command interpreter |
| `software/graphics` | Drawing API and demo scenes |
| `assets`, `constraints` | Glyphs, key tables and Nexys A7-100T XDC |
| `scripts`, `sim` | Firmware build, Vivado and Icarus workflows, RTL tests |

Add synthesizable files to `rtl/files.f`. Use root-relative paths with forward
slashes and matching case. Build intermediates are temporary.
