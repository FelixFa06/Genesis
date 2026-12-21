# Genesis · 创世纪

**A living world on silicon.** Genesis is a five-stage RV32I computer for the
Digilent Nexys A7-100T. Our goal is to turn the pixels of `Hello World!`
into a landscape where sand falls, rain collects and seeds grow as you tilt
the board.

[中文开发与验收指南](docs/development.md) · [Architecture and MMIO](docs/architecture.md) · [Source notes](docs/origins.md)

## Phase 1 — a bare-metal C terminal

A freestanding C program running on the FPGA handles line editing, wrapping,
scrolling and commands. The 25 MHz processor drives a 70 × 30 text plane
over 640 × 480 VGA. A 32-byte ASCII queue holds incoming keys while the CPU
is busy. Hardware graphics, gravity and ecosystem simulation are future work.

```text
GENESIS   /   RV32I   /   25 MHz   /   Phase 1
Type help for commands.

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
| `help` | List commands |

Commands are case sensitive. Unknown commands print `Unknown Command`.
Backspace stops at the prompt. A command line accepts 127 printable characters.

## Build and test

Run from the repository root with Python 3.8+. For a quick local check,
`unit` needs only Icarus Verilog. It tests RAM, the PS/2 decoder and the
ASCII FIFO without booting the CPU. Other targets rebuild the firmware
once with bare-metal GNU RISC-V GCC and binutils (RV32I/ILP32). Compilation
failures stop the build before simulation or synthesis.

Choose one target for the change you are making.

```sh
python3 scripts/build.py unit      # fast RTL checks without RISC-V GCC
python3 scripts/build.py firmware  # generate build/firmware/boot.hex
python3 scripts/build.py sim       # compile and run Icarus Verilog
python3 scripts/build.py xsim      # compile and run Vivado XSim
python3 scripts/build.py synth     # Vivado synthesis only
python3 scripts/build.py build     # Vivado through bitstream
```

Each command works independently. Select a GNU prefix with `--prefix` or
`CROSS_COMPILE`. Use a Vivado shell with Artix-7 support, set
`GENESIS_VIVADO`, or pass `--vivado` with the path to the launcher.
The optional `python3 scripts/rom.py --check` recompiles and compares
the existing local ROM. Different compilers may produce different images.

On Windows use `py -3` in place of `python3`. Native tools work from PATH.
To use Ubuntu GCC and Icarus alongside Windows Vivado, set
`$env:GENESIS_WSL = 'Ubuntu'` in PowerShell. Run the Windows Python entry
point for Vivado targets. See the [development guide](docs/development.md)
for commands using Vivado's bundled Python.

The legacy `scripts/sim.py` and `scripts/genesis.tcl` commands also regenerate
the ROM. The Tcl action `sim` selects XSim. Generated images and per-tool
copies live under the ignored `build/` directory.

The `sim` and `xsim` targets run the same PS/2-to-VGA testbench. Look for
`GENESIS PASS`. The `build` command checks internal setup and hold timing,
then writes `build/fpga/genesis.bit`. Use `synth` for synthesis only.
Select the Nexys A7-100T in Hardware Manager and program it manually.
Connect a VGA monitor and USB keyboard. CPU RESET restarts the terminal.

## Repository map

| Path | Contents |
| --- | --- |
| `rtl/core`, `rtl/memory` | Pipeline, dual-port ROM, RAM and load extension |
| `rtl/soc`, `rtl/top.v` | MMIO, clock, reset and board connections |
| `rtl/peripherals`, `rtl/gpu` | PS/2, key queue, VGA timing and text layer |
| `software/boot`, `software/include` | Startup code, linker script and MMIO definitions |
| `software/terminal` | Console and command interpreter |
| `assets`, `constraints` | Glyphs, key tables and Nexys A7-100T XDC |
| `scripts`, `sim` | Firmware build, Vivado and Icarus workflows, RTL tests |

Add synthesizable files to `rtl/files.f`. Use root-relative paths with forward
slashes and matching case. Generated tools and reports stay under `build/`.
