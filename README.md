# Genesis · 创世纪

**A living world on silicon.** Genesis is a small RV32I computer for the
Digilent Nexys A7-100T. The goal is to turn the pixels of `Hello World!`
into a landscape where sand falls, rain collects and seeds grow as you tilt
the board.

[中文开发指南](docs/development.md) · [Architecture and MMIO](docs/architecture.md) · [Source notes](docs/origins.md)

## What runs today

The five-stage CPU clears a 70 × 30 text screen, prints `Hello World!` in
amber and echoes printable PS/2 keys in mint from row two. VGA is 640 × 480
with a 25 MHz pixel clock. The checked-in 1 KiB boot ROM makes a first build
possible without a RISC-V compiler.

This is the hardware bring-up milestone. Line editing, a C shell, the
2D accelerator, tilt input and the ecosystem are planned. The current
firmware echoes raw character codes, including control keys.

## Quick start

Run commands from the checkout root. Windows and Linux use the same RTL,
testbench, Tcl script and memory images. No Vivado project file is required.

**Open-source simulation** requires Python 3.9+ and Icarus Verilog
(`iverilog` and `vvp` on PATH). On Windows use `python` or `py -3`
in place of `python3` as appropriate.

```sh
python3 scripts/sim.py
```

Look for `GENESIS PASS`. The test drives PS/2 frames through the board top,
checks RAM byte enables and sign extension, verifies the greeting and typed
characters in video memory, and samples active and blank VGA pixels.

**Vivado** requires the Artix-7 device files. Use the Vivado command prompt on
Windows or source the installation's `settings64.sh` on Linux. Run either
command independently.

```sh
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs sim
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs build
```

Use `synth` for synthesis only. A successful full build produces
`build/fpga/genesis.bit`, `timing.rpt` and `utilization.rpt`. Select the
Nexys A7-100T in Vivado Hardware Manager to program the FPGA manually.
Connect a VGA monitor and USB keyboard to the board. Press CPU RESET to
restart. LED 0–3 show left Shift, Ctrl, left Alt and Caps Lock.

## Layout

| Path | Responsibility |
| --- | --- |
| `rtl/core`, `rtl/memory` | Pipeline, instruction ROM, SRAM and character RAM |
| `rtl/soc`, `rtl/top.v` | MMIO, clocks, reset and board connections |
| `rtl/peripherals`, `rtl/gpu` | PS/2 receiver, VGA timing and text layer |
| `software/boot` | Assembly source and reproducible ROM image |
| `assets`, `constraints` | Glyphs, key tables and board XDC |
| `scripts`, `sim` | Portable builds, ROM generation and simulation |
| `docs` | Design decisions, interface contracts and next milestones |

Add synthesizable files to `rtl/files.f` in dependency order. Keep paths
relative to the checkout root, with forward slashes and matching case.
Build products stay outside the source tree under the ignored `build/`.
