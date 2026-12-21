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
GENESIS   /   RV32I   /   25 MHz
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

Run from the repository root. The checked-in `software/boot/boot.hex` is enough
for simulation and FPGA implementation. After changing any firmware source,
**rebuild the ROM before running either simulator or Vivado**.

With Python 3.9+, bare-metal GNU RISC-V GCC and binutils (RV32I/ILP32 multilib),
and Icarus Verilog on PATH:

```sh
python3 scripts/rom.py
python3 scripts/sim.py
```

On Windows use `py -3` for native tools, or run both commands through
`wsl.exe -d Ubuntu --`. The Python tools only use the standard library.
Use `--prefix riscv-none-elf-` or set `CROSS_COMPILE` to select a toolchain.
`scripts/rom.py --check` checks the tracked image against the current compiler.
Different GCC versions can produce different valid firmware.

From a Vivado shell on Windows or Linux with Artix-7 support:

```sh
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs sim
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs build
```

Both simulation paths run the same PS/2-to-VGA testbench. Look for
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
| `software/boot`, `software/include` | Startup code, linker script, ROM and MMIO definitions |
| `software/terminal` | Console and command interpreter |
| `assets`, `constraints` | Glyphs, key tables and Nexys A7-100T XDC |
| `scripts`, `sim` | Firmware build, Vivado and Icarus workflows, RTL tests |

Add synthesizable files to `rtl/files.f`. Use root-relative paths with forward
slashes and matching case. Generated tools and reports stay under `build/`.
