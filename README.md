# Genesis · 创世纪

**English** | [简体中文](README.zh-CN.md)

**From printing `Hello World!` to creating a world.**

Genesis is a pixel sandbox for the Nexys A7-100T, built around a RISC-V CPU and a custom 2D GPU. Type a few words and watch the letters fall apart into grains of sand. Tilt the board to shape the terrain. Rain collects in the valleys, and seeds take root along the water's edge.

![Hello World! falls into dunes. Rain feeds a garden through the seasons, then a tilt sends the sand sliding.](docs/genesis.gif)

*Accelerated [SoC simulation](docs/development.md#demo-capture) of v1.2.0 with simulated keystrokes and tilt.*

[Build and test](#build-and-test) · [Hardware](#hardware-design) · [Commands](#terminal-commands) · [Controls](#world-controls) · [Seasons](#day-night-and-seasons)

## First run

[Program the board](#build-and-test), lay it flat, then type `genesis` at the `genesis>` prompt and press Enter. Once the garden blooms, lower one edge of the board. Watch what happens to the plants as the sand slips out from under them. Press **C** to change seasons or **Q** to return to the terminal.

Try `genesis Hello NJU!` to start with your own words. To draw on a level bed of sand, enter [`god`](#free-build).

**No board?** With Python 3.8+ and Icarus Verilog, run `python3 scripts/sim.py --unit` to test the hardware modules. See [tool setup](docs/development.md#tools).

## Hardware design

**The framebuffer doubles as the physics grid.** Each cell in the 320 × 240 world holds one byte. The GPU looks up its color in a palette. The physics engine reads the same byte as a material and its state. Draw a letter in sand and its strokes can fall on the very next step.

| Component | How it works |
| --- | --- |
| [RV32I CPU](rtl/core/rv32ip.v) and [firmware](software/graphics/scene.c) | A five-stage pipeline runs bare-metal C at 25 MHz. The firmware reads the keyboard and onboard ADXL362 accelerometer, then sends commands to the GPU through memory-mapped registers. |
| [2D GPU](rtl/gpu/gpu.v) | Hardware draws rectangles, lines and glyphs. Two on-chip buffers swap at the frame boundary. The world scales up 2× for VGA while terminal text stays at 640 × 480. |
| [Physics engine](rtl/physics/physics_engine.v) | Each `STEP` updates 2 × 2 blocks. The grid shifts between steps so grains and droplets can cross block boundaries. A [second pass](rtl/physics/water_sweep.v) spreads pools of water. |
| [Plant sprites](rtl/gpu/plant_sprites.v) | One root cell stores a plant's species and age. The GPU draws stems, leaves and flowers one scanline at a time. A single root can support a tree 62 cells tall. |

See the [architecture guide](docs/architecture.md) for the data paths, memory map and frame budget.

## Terminal commands

Enter lowercase commands at `genesis>` and press Enter. Optional `[text]` defaults to `Hello World!`.

| Command | Action |
| --- | --- |
| `genesis [text]` | Play the opening sequence, from falling sand to rain and seeds, then take control of the garden. |
| `world [text]` | Enter the [sand and water simulation](#sand-and-water), switch scenes and steer gravity. |
| `god` | [Draw terrain](#free-build), plant seeds and change the weather. |
| `demo` | Watch the lake at sunset. Space toggles the terminal overlay. Any other character key exits. |
| `create [text]` | Display gold lettering against a starry sky. Press any character key to exit. |
| `game` | Find a seed hidden between 1 and 32 in six guesses. Enter `quit` to leave. |
| `tilt` | Read the three axes and sample number. `waiting` means startup is in progress. `fault` indicates a sensor error. |
| `hello`, `echo text` | Print `Hello World!` or your text. |
| `time`, `fib n` | Show milliseconds since reset or compute the nth Fibonacci number (0–47). |
| `help`, `clear` | List commands or clear the terminal. |

## World controls

Keys take effect immediately. **Space** pauses or resumes, **Q** returns to the terminal and **CPU RESET** restarts the system.

### Sand and water

`world` starts paused in **1Sand**. Hold the board with the switches facing you. Lower an edge to pull sand and water toward it. The gold letter in the top bar previews gravity even when paused.

| Key | Action |
| --- | --- |
| 1 / 2 / 3 / 4 | Sand letters / waterfall / sand and water / garden. Scenes 1 and 4 start paused. Scenes 2 and 3 run immediately. |
| W / A / S / D | Lock gravity up / left / down / right. |
| T | Return to tilt control. |
| F | Toggle rain, or snow in the winter garden. |
| G | Scatter seeds. While paused, queue one batch for the next step. |
| R | Rebuild the scene with gravity pointing down. Keep the current control mode. |

In `genesis`, press Space to skip the title. The garden starts at dawn in spring. Sand falls, rain starts and two batches of seeds drop. SW9 and SW8 set the clock speed after the sequence. To take over early, press F, G, N or C, move the season switches, reset with R or change scenes.

### Free build

`god` starts with a sand bed and a white cursor. **You can draw while paused.** The firmware reads all switches on entry. Moving a switch later changes only its group, so the highlighted settings on screen reflect any keyboard overrides.

| Action | Keyboard | Board |
| --- | --- | --- |
| Move cursor | W / A / S / D | Up / left / down / right buttons |
| Use tool | E | Center button |
| Pick tool | 1–8 | SW2, SW1 and SW0, listed below |
| Pause / run | Space | SW3 down / up |
| Clear / light / heavy precipitation | F cycles | SW4 and SW5 down for clear skies. SW4 gives light rain, SW5 takes priority for heavy rain. In winter the same setting gives snow. |
| Gravity down / tilt | — | SW7 down / up |
| Rebuild sand bed | R | — |

**Tools** · A switch down reads 0 and up reads 1.

| Key | SW2 SW1 SW0 | Tool | Key | SW2 SW1 SW0 | Tool |
| --- | --- | --- | --- | --- | --- |
| 1 | `000` | Sand | 5 | `100` | Tree seed (Tree) |
| 2 | `001` | Rock | 6 | `101` | Grass seed (Lawn) |
| 3 | `010` | Water (H2O) | 7 | `110` | Eraser (Rub) |
| 4 | `011` | Flower seed (Bud) | 8 | `111` | Snow |

The top bar highlights the tool in gold. The bottom bar highlights Sun, Rain or Snow in cyan. A lit + marks heavy precipitation. Run and Pause show the current state, alongside E:Draw and Q:Exit.

Brushes fill empty cells. Hold the center button to paint sand, rock, water or snow continuously, or to erase. Seeds drop one at a time. Erasing a root removes the whole plant. H2O and Snow work year-round. Outside winter, snow melts as the world runs.

### Day, night and seasons

Enter `world` and press **4**, or enter `god`, to start at noon in spring. The first three physics scenes keep their own lighting and rain rules.

| SW9 SW8 | Clock | Day | Season | Year |
| --- | --- | --- | --- | --- |
| 00 | Stopped | Hold time | Hold season | — |
| 01 | Slow | 3 min | 9 min | 36 min |
| 10 | Normal | 60 s | 3 min | 12 min |
| 11 | Demo | 20 s | 40 s | 2 min 40 s |

Changing speed preserves progress. With **00**, sand, water, clouds, plants, precipitation and melting still advance. **Space** pauses all of them.

- **N** skips to the next time of day. The stops are 05:00 dawn, 06:30 sunrise, 09:00 morning, 12:00 noon, 16:00 afternoon, 18:00 sunset, 19:30 dusk and 22:00 night.
- **C** starts the next season at the current time of day. Change **SW11 SW10** to 00, 01, 10 or 11 for spring, summer, autumn or winter. The switches act only when moved. Preview seasons while paused without changing terrain or plant ages.
- Crowns thicken in summer. In autumn some trees turn gold or red, and leaves and petals drift away. In winter deciduous trees lose their leaves while evergreens stay green. Press **F** to start snowfall. Watch snow slide and pile up, stop the snow, then press **C** for spring. Meltwater can germinate seeds.

### Growth and board feedback

![Plant sprites rendered by the RTL, from grass and flower buds to mature trees](docs/garden.png)

These rules apply to `world`, `genesis` and `god`.

- **Growth** requires sand directly below a seed and water on either side within the same block. The seed consumes one drop and takes root. Snow must melt first. Up to 36 plants can grow at once.
- **[Wilting](https://github.com/FelixFa06/Genesis/releases/tag/v1.2.0)** begins when the sand under a root moves away. Grass shrinks fastest, flowers next and trees last. Restore the sand in time and the plant can recover. Otherwise it becomes a seed of the same species and moves with gravity.
- **Audio** plays through powered speakers connected to J8. Raise SW6 to enable sound or lower it to mute.
- **LED16** glows amber while paused. When running, green means clear, cyan means light precipitation and purple means heavy precipitation.

## Build and test

Connect a VGA display, a keyboard to the USB Host port and a JTAG cable. Install Python 3.8+, a bare-metal RISC-V GCC toolchain with RV32I/ILP32 support and Vivado with Artix-7 support. Run these commands from the repository root. On Windows, use `python` in place of `python3` if needed.

```sh
python3 scripts/build.py build   # Compile firmware, check timing and write build/genesis.bit
python3 scripts/build.py prog    # Program over JTAG until power-off
```

With Icarus Verilog and the cross-compiler installed, run `python3 scripts/sim.py` for unit tests and a full SoC simulation with the firmware.

See the [development guide](docs/development.md) for tool setup, test coverage and board checks.

## Future directions

Once a world can grow from a line of text, what might it do on its own?

- **Weather and sound** could bring lightning, meteor showers and music that follows the sky.
- **Material interactions** could let fire spread through trees, steam condense into rain and lava cool into rock on contact with water.
- **Ecology** could let roots hold soil in place and moisture affect lifespan. Leaves could yellow as plants wilt, and windblown seeds could inherit different tolerances to drought.
- **Terrain and saves** could combine procedural valleys, rivers and caves with worlds saved to an SD card.
- **Hardware** experiments could explore GPU particles and dynamic lighting, larger maps in DDR2, interrupts, caches and a small operating system.

## License and origins

Genesis grew out of Lab 12 of Nanjing University's Digital Logic and Computer Organization course. It builds independently. Original contributions use the [MIT License](LICENSE). Digilent pin assignments retain their [upstream MIT notice](docs/Digilent-LICENSE.txt). Redistribution permissions for some course code, keyboard tables and the bitmap font remain unverified. See [source provenance](docs/origins.md).
