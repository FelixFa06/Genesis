# Genesis · 创世纪

**A living world on silicon.** Genesis is a five-stage RV32I computer for the
Digilent Nexys A7-100T. Type `genesis` at its terminal. The letters of
`Hello World!` fall into dunes, rain collects in the valleys and seeds
take root. Tilt the board to redirect the sand and water.

[中文开发与验收指南](docs/development.md) · [Architecture and MMIO](docs/architecture.md) · [Source notes](docs/origins.md)

## Phase 7 — make your own garden

Put SW0–7 down and type `god`. The world opens paused on a seed bed.
Tap **4** then **E** for a flower. Move right with **D**, tap **5** then
**E** for a tree. Press **F** for rain and **Space** to start time.
Watch the seeds fall, take root beside water and grow. Press **F** twice
to pass through storm and return to clear weather.

| Board | Keyboard | Creator control |
| --- | --- | --- |
| Direction buttons | WASD | Move the white pointer |
| Center button | E | Paint or erase. Seeds use one tap each |
| SW2..0, binary 000–111 | 1–8 | Sand, rock, water, flower, tree, grass, erase, mixed seed |
| SW3 | Space | Down pauses, up runs. Space toggles |
| SW4 / SW5 | F | Rain / storm. Storm takes priority. F cycles clear, rain, storm |
| SW6 | | Enable mono sound on J8 in `god`, `genesis` and `world` |
| SW7 | | Up follows tilt, down fixes gravity downward in `god` |
| | R / Q | Rebuild the bed / return to the prompt |

The highlighted labels show your current choices. A changed switch group
overrides the matching keyboard choice. LED16 indicates pause, run, rain
and storm in amber, green, cyan and violet. Plug powered speakers into
J8 to hear placement tones, sprouting and rain. Sound is optional.

Paint fills air. To remove a plant, erase its root. Up to 36 plants can
grow at once. The GPU draws grass, four flower colors and shaded trees
from the roots without storing a second image of the landscape.

## From Hello World! to a living garden

Start with the board flat and the switches facing you. Run `genesis` or
`genesis Let there be light`. Allow about 20 seconds for the opening,
the collapse of the letters, two bursts of seeds and the first flowers.
The garden stays interactive. **Q** returns to your prompt at any time.

| Key | In `genesis` and `world` |
| --- | --- |
| **1 / 2 / 3 / 4** | Sand letters, waterfall, mixed basin or Garden (Grow) |
| **Space** | Skip the title, release the letters, then pause or resume |
| **F** | Toggle rain. Cyan means on |
| **G** | Sow once. While paused, green means one burst is queued |
| **W / A / S / D** | Lock gravity up, left, down or right |
| **T** | Resume tilt control |
| **R / Q** | Reset the scene or quit to the terminal |

To shape your own garden, run `world Your words`, press **4** and release
the letters with **Space**. Tilt to carve a basin, then press **S** to
settle it. Press **G** to scatter seeds and **F** to water them. Stop the
rain with **F** after a few seconds. Seeds need sand underneath and water
beside them. Once rooted, shoots grow toward the top of the screen.

**F** or **G** takes over from the scripted weather and sowing. Resetting
or switching scenes also ends the script. Re-enter `genesis` to replay it.

## The computer

A freestanding C program running on the FPGA handles line editing, wrapping,
scrolling and commands. The 25 MHz processor drives a 70 × 30 text plane
over 640 × 480 VGA. A 32-byte ASCII queue holds incoming keys while the CPU
is busy. The GPU draws into a pair of 320 × 240 indexed framebuffers. Each
world pixel covers 2 × 2 VGA pixels. The native text layer can overlay the
scene. A hardware cellular automaton updates sand, water and plants in those same
banks. A hardware SPI controller samples the onboard ADXL362 accelerometer.
The RV32I firmware selects gravity from the tilt or the keyboard.

```text
GENESIS   /   RV32I   /   25 MHz   /   Phase 7
Try genesis for the show, god to create, or help.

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
| `genesis [text]` | Play the title and grow a garden from the given text or `Hello World!` |
| `god` | Paint, sow, erase and change weather in an interactive garden |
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
throughout. Resetting or switching scenes starts gravity downward and
keeps the control mode. Scenes 1 and 4 start paused, indicated by a gold
**Space** label.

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

Connect VGA and a USB keyboard. CPU RESET restores the Phase 7 banner and
prompt. See the [development guide](docs/development.md) for tool selection,
simulation and board checks.

## Repository map

| Path | Contents |
| --- | --- |
| `rtl/core`, `rtl/memory` | Pipeline, dual-port ROM, RAM and load extension |
| `rtl/soc`, `rtl/top.v` | MMIO, clock, reset and board connections |
| `rtl/peripherals`, `rtl/gpu` | PS/2, key queue, ADXL362, controls, audio, GPU, plant sprites and VGA |
| `rtl/physics` | Block traversal, gravity, particle sources, water and plant growth |
| `software/boot`, `software/include` | Startup code, linker script and MMIO definitions |
| `software/terminal` | Console and command interpreter |
| `software/graphics` | Drawing API and demo scenes |
| `assets`, `constraints` | Glyphs, key tables and Nexys A7-100T XDC |
| `scripts`, `sim` | Firmware build, Vivado and Icarus workflows, RTL tests |

Add synthesizable files to `rtl/files.f`. Use root-relative paths with forward
slashes and matching case. Build intermediates are temporary.

## Release status

The [source notes](docs/origins.md) identify inherited course material,
font and board constraints. Redistribution permissions still need review
before public release. No project-wide license has been chosen.
