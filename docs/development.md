# Developing and testing Genesis

**English** | [简体中文](development.zh-CN.md)

[Controls](../README.md#world-controls) · [Architecture and MMIO](architecture.md) · [Source provenance](origins.md) · [Test results](#verification-record)

## Tools

Start with Python 3.8 or later. Choose the tools for the part you want to run.

| Task | Additional tools |
| --- | --- |
| Unit tests | Icarus Verilog (`iverilog` and `vvp`) |
| Icarus SoC simulation | Icarus and bare-metal RISC-V GCC with binutils for RV32I/ILP32 |
| Bitstream build | RISC-V toolchain and Vivado with Artix-7 support |
| RTL or routed pin simulation in Vivado | Same as the build, including XSim |
| Program an existing build | Vivado, cable drivers and a Nexys A7-100T connected over JTAG |

On Ubuntu, install the tools for both Icarus test suites with

```sh
sudo apt-get install gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf iverilog
```

- The scripts search for `riscv64-unknown-elf-`, `riscv32-unknown-elf-` and `riscv-none-elf-`. To use a different prefix, set `CROSS_COMPILE` including the trailing hyphen.
- Set `GENESIS_VIVADO` to the Vivado launcher, or put it on `PATH`. On Linux you can source Vivado's `settings64.sh`. Windows also checks registered installations.
- Windows supports native tools. To run the cross-compiler and Icarus under WSL while keeping Vivado on Windows, set `$env:GENESIS_WSL = 'Ubuntu'` in PowerShell. If the local Linux GCC exists under `build/linux-tools/` and no toolchain prefix is set, the scripts select Ubuntu automatically.

Run all commands from the repository root. On Windows, substitute `python` for `python3` if needed.

## Build and program

```sh
python3 scripts/build.py build
python3 scripts/build.py prog
```

- `build` removes the previous bitstream, compiles the firmware, runs synthesis, placement and routing, and checks setup and hold timing. It reports utilization and timing and writes **`build/genesis.bit`**. Simulation is a separate step.
- `prog` requires a current, valid bitstream, one JTAG target and one matching xc7a100t device. Programming is volatile. Powering off clears the configuration.
- Once all jobs finish, `python3 scripts/build.py clean` removes intermediate workspaces, the bitstream, logs, waveforms and known simulation snapshots. It preserves `build/linux-tools/`. Normal builds clean up their own workspaces.

Add synthesizable modules to [rtl/files.f](../rtl/files.f) with case-sensitive, repository-relative paths and forward slashes. The build discovers C files under `software/` automatically. For MMIO changes, check [board.h](../software/include/board.h), the [SoC](../rtl/soc/genesis_soc.v) and the [memory map](architecture.md#runtime-and-memory-map) together.

## Simulation

[sim.py](../scripts/sim.py) runs independently of the bitstream build. These commands leave `build/genesis.bit` untouched.

```sh
python3 scripts/sim.py --unit                         # Icarus unit tests, no GCC
python3 scripts/sim.py --quick --jobs 6               # Short regression including firmware boot
python3 scripts/sim.py --bench tb_gpu tb_physics --jobs 2
python3 scripts/sim.py                                # All Icarus benches, including the SoC
python3 scripts/sim.py --xsim                         # RTL system test in XSim
python3 scripts/sim.py --pins                         # Implement, check timing and test routed pins
```

Icarus runs full tests serially by default. Repeat `--bench` or list several benches together. Use `--help` for names. `--jobs N` limits concurrency. Each bench has its own directory and reports progress and elapsed time. Only `tb_top` needs firmware. When selected, the script builds it before scheduling any tests and stops if compilation fails. The selection, parallelism and quick options apply only to Icarus.

`--quick` retains panel, plant sprite, ROM, keyboard and SPI checks. It exercises GPU drawing and swapping, local physics rules, barriers and 20 conservation steps across four directions. The system test runs through boot, VGA, backspace and `hello`. Run full benches for long-term conservation, plant life cycles, weather and scene transitions.

Look for `GENESIS PASS` in unit and system tests. The system bench drives the firmware with accelerated PS/2 frames. If the prompt or output line counts change, update the cursor assertions in [tb_top.v](../sim/tb_top.v).

`--pins` builds a separate routed netlist, edits a command over PS/2 and compares the first six VGA lines pixel by pixel. Look for `GENESIS PINS PASS`. This functional simulation excludes off-board delays.

Linux CI also tests the firmware clock using a host C compiler. Synthetic timestamps cross midnight and season and year boundaries immediately.

```sh
cc -std=c11 -Wall -Wextra -Werror -Isoftware/include sim/test_world_time.c -o /tmp/genesis-clock
/tmp/genesis-clock
```

## Board checklist

Connect a VGA display, a keyboard to USB Host and a JTAG cable. Power on and run `prog`. If using Hardware Manager manually, select only `build/genesis.bit`. Check for the following screen after programming and again after pressing and releasing CPU RESET.

```text
GENESIS   /   RV32I   /   25 MHz   /   v1.2.0
Try genesis for the show, god to create, or help.

genesis>
```

If typing has no effect, hold Shift and check that LED[0] lights up, then goes out on release. This helps isolate keyboard reception from terminal processing.

### Build a garden by hand

1. Lower SW0–11 and enter `god`. Look for a sand bed, a white cursor and a paused world. Hold the center button and move with the direction buttons. Sand drawn in midair should stay there on release.
2. Move to empty space. Raise only SW0 and SW1. Check that Bud turns gold. Tap the center button to place one flower seed. Move about 30 world pixels sideways. Lower SW0 and SW1 and raise SW2 to plant a tree. Seeds appear as orange dots.
3. Raise SW3 to run. Start light rain with SW4 or heavy rain with SW5. Once water reaches the seeds and they sprout, turn the rain off. Plants keep growing. Look for four flower colors and buds opening gradually.
4. Lower SW3. Select 7 (Rub) and erase a root. The entire plant should disappear while sand and water stay still. Select 8 (Snow) and draw a stripe of snow. It should stay frozen while paused. Press R to rebuild and Q to exit.

Mix keyboard and board input using the [tool table](../README.md#free-build). Only the switch group you move should take over. Verify LED16 follows pause and weather. Connect powered speakers to J8 and raise SW6. Listen for the title, tool, drawing and germination cues, and for rain intensity. Pausing stops the rain sound. Lowering SW6, quitting or resetting should mute the output.

Brushes fill empty cells. The eraser clears a 9 × 9 area. Roots collide with particles. Water can overlap foliage and rock hides it. At 36 plants, more seeds wait for a free slot. Rainwater does not evaporate, so turn off rain before the basin fills.

To check one plant, lower SW0–11, re-enter `god` and tap S seven times. Press 4 then E to plant a flower, followed by 3 then E at the same position to water it. Press Space and move the cursor away. Reset with R, pause and repeat with 5 for a tree. Mature flowers reach 31–34 cells and a spring tree reaches 62 including the root. Inspect the top of the crown and erase the root to check that all foliage disappears.

### Day, night and seasons

1. With all switches down, enter `world` and press 4. While paused, use N to step from noon through sunset, dusk, night and dawn. Sand letters should stay fixed. Water, branches, rock and controls should remain visible at night. Preview gravity with WASD and finish with S.
2. Press R and Space. With SW9 SW8 at 00, clouds and sand should move while the sun stays at noon. At 11 a day lasts about 20 seconds. Change to 10, 01 and 00 without resetting the sun or moon. Pause and resume to check continuity.
3. In `god` plant several trees and flowers. Press C for summer and select 11 to watch crowns thicken. At autumn, switch to 00. Look for drifting leaves and petals without flicker where plants overlap. Pause and draw. The cursor should move and petals should freeze.
4. Set SW11 SW10 to 11. Compare bare branches and evergreens. Use F or SW4 and SW5 for light and heavy snow. Check Snow, the + indicator and wind on J8. While paused, only the snow brush should add snow. Resume and check accumulation on slopes. In 4Grow use WASD to test all directions and barriers.
5. Leave the winter switches in place and press C while paused. Check that the intensity persists, the footer returns to Rain and snow stays put. Stop precipitation and resume. Snow should melt gradually and feed seeds. Reset with R for spring noon. Recheck scenes 1–3, `create`, `demo` and terminal colors.
6. From spring noon, run at 11 for about 160 seconds. Check four season changes, eight day cycles and continuity of plants and terrain. Repeat with water and all plant slots in use. Record the commit, tool versions, timing and board observations.

### The genesis sequence

Lay the board flat and enter `genesis` or `genesis Hello NJU!`. Let it play. Times assume about 16.8 ms per frame. Terrain and the paths of seeds and water determine where plants grow.

| Stage | What to look for |
| --- | --- |
| Opening, about 2.3 s | Two leaves, a gold GENESIS title and twinkling stars. Space skips ahead and Q exits. |
| Letters held for about 1.5 s | Spring dawn, two lines of `Hello World!` by default and a stepped rock bed covered in sand. Space releases the letters early. |
| 4.4 s after release | Sand forms dunes, F:Rain turns cyan and drops fall from above. |
| 5.6 and 6.3 s | Two batches of orange seeds fall. Rain stops around 9.1 s and existing water keeps flowing. |
| 10–16 s | Shoots, leaves and flowers appear. Tilt the board and watch plants wilt where sand moves away. |

The first 420 running frames advance from dawn to noon. SW9 and SW8 take over the clock after the automatic sequence. Space freezes physics and the sequence together. Check for a gold Space label. F, G, N, C or a season switch takes control early. Read the Rain or Snow color for the current weather. Changing scenes or pressing R clears precipitation and queued seeds. Q restores the terminal. Enter `genesis` to replay.

### Plant life cycle and boundaries

1. Enter `world Genesis` and select 4Grow with 4. Check the custom text and paused state. Press S and Space. Let the terrain settle, then press G. Dry seeds should stay dormant.
2. Press F to start rain. Wait about five seconds, then press F again. A seed with sand below and water next to it in the same block consumes a drop and takes root. Dry seeds can remain dormant.
3. Pause and press G repeatedly. G:Seed should turn green and only one batch should fall on resume. F should produce no particles until the next running step. Test F and G in all four scenes.
4. Try W, A, S and D. New particles should enter under the top bar and follow gravity. Rock, sky bands and controls should stay fixed. Plants with sand beneath their roots should stay anchored. Remove support from mature grass, flowers and trees. Check that they shrink in that order and return to seeds of the same species. Refill sand early to test recovery. Press T for tilt.
5. Press R for a paused garden and Q to check terminal history and cursor position. Test CPU RESET during the opening and during planting.

See [rain and plants](architecture.md#rain-and-plants) for the detailed rules. Continuous rain will eventually fill the basin.

### Tilt

1. Hold the board flat with switches nearest you. Enter `tilt`. A typical reading is `X=-3 Y=2 Z=61 seq=18`. Each signed count represents about 16 mg. Expect X and Y near zero, absolute Z near 62 and sequence wrap from 63 to 0. `waiting` means startup and `fault` indicates initialization or sampling failure. The controller retries automatically. Check the board and four ACL pins if the error persists.
2. Lower the left, right, top and bottom edges in turn and run `tilt` each time. The expected dominant readings are positive Y, negative Y, negative X and positive X. Record actual readings before adjusting `tilt_direction` in [scene.c](../software/graphics/scene.c).
3. Enter `world Hello World!`. Tilt left while paused. A should turn gold without moving sand. Press Space and check for leftward motion, then lower the bottom edge. Test all directions. The targets are a response within 100 ms of a clear tilt, no false turns in 30 seconds flat and no chatter near diagonals.
4. Press D and tilt left. Gravity should stay right until T restores tilt. T:Tilt is cyan for active tracking, dark gray for keyboard control, light gray while waiting and orange on fault. A fault holds the previous direction and leaves WASD available. Recovery should preserve a keyboard override.

`world` and `genesis` start with automatic tilt and downward gravity. Flat or ambiguous readings keep the last direction. The dominant axis must reach 16 counts and exceed the other by at least 6. Two distinct consecutive samples must agree. Confirm the thresholds, axes and response time on hardware.

### Graphics and terminal regression

Start with the board flat. Graphics modes read keys immediately.

| Try | Expected result |
| --- | --- |
| `world`, Space twice | Paused gold letters in 1Sand fall around platforms and pause again. |
| 2, then 3 | A waterfall collects on the right. In the mixed scene, sand sinks through water. |
| W, A, S, D | Gravity follows each key without crossing walls or moving the rock and controls. |
| R, 1, Q | Rebuild with gravity down, restore paused letters and return to the prompt. Reset and scene changes retain the control mode. |
| `demo`, Space twice, Q | Clouds and reflections move over a lake at sunset. The terminal overlay toggles without obvious tearing. |
| `create`, then `create Genesis` and a string longer than 17 characters | Gold text, 2× for short strings and native size for long ones, wrapping at 32 characters. Exit with a printable key. |
| CPU RESET in lake or physics mode | A clean terminal and a restarted sensor. |
| Backspace at an empty prompt, `hellx`, Backspace, `o`, Enter | The prompt stays intact and `Hello World!` appears. |
| Enter on an empty line, then `fib 12` with keypad Enter | One new prompt, then 144. |
| `time` twice a second apart | About 1,000 ms difference. The 32-bit counter wraps after about 49.7 days. |
| `fib 0`, `fib 12`, `fib 47` | 0, 144, 2971215073. |
| `fib 48`, `fib -1` or `fib` | A range hint for 0..47. |
| `oops` | `Unknown Command`. |
| A long `echo` line, then Backspace across the wrap | Editing crosses rows and stops at the prompt. |
| More than 32 empty lines, `clear`, `help` | Scrolling and clearing preserve normal prompt color. Help lists commands. |
| `game` | Guess 1–32 within six attempts using Higher and Lower, or type `quit`. |
| CPU RESET | Boot banner, cursor, queue and timer reset. |

## Regression coverage

| Test | Coverage |
| --- | --- |
| [Host clock](../sim/test_world_time.c) | Speeds, pauses, millisecond wrap, midnight, eight time stops, manual seasons and year wrap |
| [ROM](../sim/tb_rom.v) | Both ports across four 16 KiB regions, last byte, sign extension and unmapped reads at `0x0001_0000` |
| [Units](../sim/tb_units.v) | RAM byte lanes, sign extension, PS/2 errors and timeouts, editing, modifiers, keypad Enter and FIFO wrap |
| [GPU](../sim/tb_gpu.v) | Drawing, scaling, swaps, front-buffer isolation, sky, precipitation, frozen edits and cycle budgets |
| [Physics](../sim/tb_physics.v) | 2,048 local combinations, water flow and barriers, 1,000 steps on a 16 × 12 grid, germination, wilting, recovery, seed motion and snow conservation |
| [Garden](../sim/tb_garden.v) | Buttons, LED16, audio, all 36 sprite slots, clipping, seasonal foliage, petals and representative pixels |
| [Accelerometer](../sim/tb_adxl362.v) | SPI edges, setup, atomic samples, sequence wrap, faults, retry and reset during transfers |
| [SoC](../sim/tb_top.v) | Boot, prompt, graphics, tilt, weather, seasons, planting with switches and buttons, audio pins and exit paths |

[CI](../.github/workflows/smoke.yml) runs Linux on code pushes and adds Windows for pull requests, tags and manual runs. Markdown-only branch pushes and pull requests skip simulation.

## Demo capture

The [README animation](genesis.gif) samples the 640 × 480 RGB output of [genesis_soc](../rtl/soc/genesis_soc.v) running the v1.2.0 firmware under Verilator 5.032. A temporary testbench supplied the VGA scan coordinates, injected `genesis` through the ASCII input and emulated the ADXL362 over SPI. After the automatic sequence, it sent C to advance seasons, toggled winter snow with F, then simulated a left tilt followed by a downward tilt. The GIF skips frames and holds selected views. It illustrates the simulation only. Use the board checklist to assess physical controls and real-time motion.

## Verification record

- **v1.2.0 (`5617b60`)** · Windows with WSL Ubuntu. The seven Icarus benches passed `--quick --jobs 6`. The full `--bench tb_physics` run also passed, including 1,000 conservation steps, wilting on both block alignments, recovery and species-specific seeds. The firmware used 16,156 of 65,536 ROM bytes. This check did not include full SoC regression, Vivado implementation or board testing.
- **v1.1.0, 64 KiB ROM** · The recorded Icarus and XSim regressions and routed pin simulation passed. Vivado 2020.2 reported 5,967 slice LUTs, 1,666 registers, 96.5 BRAM blocks and 3 DSPs. Setup and hold slack at 25 MHz were +1.973 ns and +0.044 ns. The firmware used 15,944 bytes. Physical acceptance was pending.

See the [full historical measurements in Chinese](development.zh-CN.md#验证记录) for tool versions, frame budgets, implementation details and earlier 16 KiB builds.
