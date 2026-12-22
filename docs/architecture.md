# Genesis architecture

```text
                   ┌───── 16 KiB ROM ─────┐
                   │ fetch      constants │
                   ▼                      ▼
100 MHz ÷ 4 ── RV32I pipeline ─────── data port ─── 128 KiB RAM
                                          │
PS/2 ── scan decoder ── 32-byte FIFO ─────┤
ADXL362 ── SPI ── latest XYZ sample ──────┤
Buttons + switches ── panel ──────────────┤
                      └── LED16, J8       │
                      millisecond timer ──┤
                                          ├── character RAM ── glyphs ──┐
                                          └── GPU ── two banks ── RGB ──┴── VGA
```

## Runtime and memory map

The CPU resets at PC zero. `software/boot/link.ld` places code and read-only
data in the 16 KiB ROM. Its two synchronous ports allow an instruction fetch
and a constant load on the same rising edge. Only PC bits 13:2 index the
instruction port. Keep all executable code in ROM.

The stack starts at 0x80020000, aligned to 16 bytes, and grows downward.
Startup copies initialized data from its ROM load address into RAM, zeroes BSS
and calls `main`. The linker reserves at least 4 KiB for the stack. The build
uses RV32I/ILP32 with no relaxation or small-data addressing. It links compiler
helpers from libgcc, with no hosted C library or OS.

| Byte address | Access | Meaning |
| --- | --- | --- |
| `0x0000_0000–0x0000_3FFF` | R | ROM including string literals and initialization data |
| `0x8000_0000–0x8001_FFFF` | R/W | 128 KiB RAM. Use naturally aligned little-endian loads and stores |
| `0x1000_0000` | LW / SW | Bit 8 valid, bits 7:0 ASCII. A word store pops one key |
| `0x1000_0004` | LW | Unsigned uptime in ms, one tick per 25,000 SoC clocks |
| `0x1000_0008` | SW | Bits 4:0 select the top physical row. Bit 5 highlights the first visible row in gold |
| `0x1000_000C` | SW | Physical cell index for a blinking underline, 0xFFF hides it |
| `0x1000_0010` | LW | ADXL362 snapshot. Bit 31 valid, 30 fault, 29:24 sequence, 23:16 Z, 15:8 Y, 7:0 X |
| `0x1000_0014` | LW / SW | Panel. Read switches and buttons, write RGB state and sound requests |
| `0x2000_0000–0x2000_08BF` | SB | 32 × 70 character cells, byte per cell |
| `0x3000_0000` | LW / SW | Read bit 0 for busy, write a command to start |
| `0x3000_0004` | SW | Origin X in bits 9:0, Y in 25:16 |
| `0x3000_0008` | SW | Width and height, or line endpoint, packed like the origin |
| `0x3000_000C` | SW | Index in bits 23:16, RGB444 in 11:0. Live palette shared by both banks |

Unmapped reads return zero and unmapped writes are ignored. Keep MMIO accesses
volatile. The core has no read strobe, so polling the key register has no side
effects. When full, the FIFO retains its contents and drops new arrivals unless
a pop frees space in the same cycle. Only ASCII-producing keys enter the FIFO.
The decoder consumes each valid PS/2 frame immediately. It tracks left and
right Shift independently. Enter (5A) and keypad Enter (E0 5A) produce
CR (0x0D). Backspace (66) produces BS (0x08). Releases and other extended
keys produce no text. The receiver discards a partial frame after 32,768
idle clocks (about 1.31 ms). Frame errors clear pending E0/F0 prefixes.
The only key queue sits between ASCII conversion and the CPU.

## Controls and sound

[panel.v](../rtl/peripherals/panel.v) synchronizes the inputs twice.
Each bit changes after four matching 1 ms samples. Read bits 7:0 for SW7..0,
then bits 8 through 12 for up, down, left, right and center. Reads do not
clear anything. The firmware polls at approximately the display rate.

Writes use bit 0 for scene active, bit 1 for running, bits 3:2 for weather
(0 clear, 1 rain, 2 storm), and bits 6:4 for the selected tool. Bits 7
and 8 trigger a tool note and the opening tone respectively. Germination
can retrigger a higher note once the previous envelope has decayed.
LED16 runs at reduced duty. Amber takes priority when paused.

SW6 enables J8 while a world is active. A 24-bit phase accumulator makes
notes with a decaying envelope. Filtered LFSR noise supplies the rain bed
only while time runs. The 8-bit PWM carrier runs at 25 MHz / 256. The
top-level output drives A11 low or releases it to the external pull-up.
Disabling sound deasserts AUD_SD and releases AUD_PWM.

## Tilt input

[adxl362.v](../rtl/peripherals/adxl362.v) runs continuously on the 25 MHz
clock. SPI mode 0 uses a clock enable every ten cycles for a 1.25 MHz SCLK.
CS is active low. The first bit is ready before the first rising edge.
MOSI shifts on falling edges and MISO passes through two synchronizer stages
before sampling. CS setup, hold and idle each last at least one half period.
The four LVCMOS33 pins are CS D15, SCLK F15, MOSI F14 and MISO E15.

After 10 ms the controller writes 0x52 to SOFT_RESET (0x1F), waits 1 ms and
checks the three ID bytes AD 1D F2. It writes FILTER_CTL (0x2C) = 0x13 for
±2 g at 100 Hz with 25 Hz bandwidth, then POWER_CTL (0x2D) = 0x02 to measure.
After 50 ms settling it polls STATUS (0x0B) at roughly 5 ms intervals.
DATA_READY triggers a burst from 0x08. Each axis holds the high byte of a
signed 12-bit measurement, nominally 16 mg per count. The burst publishes
all three bytes together and increments the six-bit sequence modulo 64,
even for identical values. A single volatile load reads the snapshot.
Reads have no side effects and writes are ignored.

Reset clears the word. A bad ID, STATUS bit 7 after configuration or 20
consecutive empty polls (about 100 ms) clears valid and sets fault. After
500 ms the controller retries initialization. Fault persists until a full
sample arrives. Ignore all axes while invalid. The `tilt` command prints
one snapshot without waiting. See the [ADXL362 data sheet](https://www.analog.com/media/en/technical-documentation/data-sheets/adxl362.pdf)
for SPI timing and register definitions.

[scene.c](../software/graphics/scene.c) maps Y to horizontal and X to
vertical, provisionally positive left and down. The stronger axis must
reach 16 counts and exceed the other magnitude by at least six. Two
successive observations with distinct sequence numbers must agree before
turning. Flat, ambiguous or invalid samples cancel a pending turn and keep
gravity unchanged. In `world` and `genesis`, WASD selects a direction and locks out the sensor until
T. Rebuilding a scene resets gravity to down and keeps the mode.

In these two modes, running frames choose gravity before STEP. Paused frames poll keys and
refresh the preview every 16 ms or on a key. The first resumed step uses
the preview. Rock colors 0x35–0x38 mark S/A/W/D in STEP order and 0x39
marks the mode. Only palette writes are needed during preview. No STEP,
framebuffer writes or flips occur while waiting.

## Timing and display

Pipeline registers advance at the falling edge. Fetch, memory reads and
register writeback use the rising edge. RAM stores and MMIO writes use the
falling edge. Preserve the half-cycle timing contract when adding peripherals.
The XDC describes a 100 MHz board clock and a generated 25 MHz clock.
External I/O delays are not modeled. Inspect waveform and hardware behavior
in addition to checking internal setup and hold slack.

The raster totals 800 × 525 pixels at about 59.52 Hz. Each 9 × 16 glyph is
addressed by ASCII code and pixel row. The CPU addresses a visible cell as
`((base + row) % 32) * 70 + column`. On scroll it blanks the incoming row
and advances the base. The VGA reader consumes 30 consecutive physical rows
with wraparound. The last ten pixels of each line retain the background.
Firmware sets bit 5 only for the startup banner. Clearing the screen or
scrolling writes just the row index, restoring the regular text color even
when the ring wraps back to row zero.

## GPU programming

Use [gpu.h](../software/include/gpu.h) from C. The GPU accepts one task at
a time. Poll until idle before writing any registers. Writes while busy are
ignored. Set the origin and any arguments first, then write the command.
Bits 7:0 select the operation. Bits 15:8 give the palette index for drawing.
Coordinates are unsigned, with (0,0) at the top left. Writes outside the
world are clipped. Unknown commands do nothing.

| Opcode | Operation |
| --- | --- |
| 1 | Fill a rectangle, one cell per cycle. Zero dimensions skip drawing. A pixel is 1 × 1 and a clear is 320 × 240 |
| 2 | Bresenham line including both endpoints, one step per cycle |
| 3 | Transparent 9 × 16 glyph. Bits 23:16 select the character, bits 25:24 select 1×, 2×, 4× or 8× scale |
| 4 | Present at the next start of vertical sync. Bit 8 enables the world and swaps banks, bit 9 enables text, bit 10 enables the sky, bit 11 enables the pointer |
| 5 | Step into the back bank. Bits 9:8 choose down (0), left (1), up (2) or right (3). Bits 10–15 request rain, sowing, growth, freeze, strong rain and painting. Bits 23:16 select brush material |
| 6 | Latch the current origin as the live pointer position. Does not write either bank |

Each BRAM bank contains 76,800 indices at `320*y+x`. GPU state advances
on the falling edge and writes commit on the next rising edge. The front
bank reads on that rising edge as the raster advances. Prefetching the next
column and reading column zero during horizontal blanking aligns synchronous
BRAM with the existing text and sync signals. Text ink and the cursor cover
the world, including after terminal scrolling. Blank text reveals the world
or the original terminal background.

Reset selects text only and cancels pending work. Initialize palette entries
and draw the entire back bank before first use. Palette writes take effect
immediately. Present stays busy until the frame boundary. The demo redraws
the entire scene for each flip. Selecting
text alone leaves the front bank unchanged.

With the sky enabled, a zero pixel displays palette entry
`0x80 + (VGA_y >> 5)`. The 15 bands stay aligned to the horizon while
air moves through the simulation. All other indices use the ordinary
palette. This option needs no extra framebuffer or CPU drawing pass.

## Physics

The C application initializes the palette and draws a complete scene, then
presents it. Each running frame issues STEP followed by PRESENT. During STEP
one synchronous port continues VGA scanout. The other reads the same front
bank for physics and writes the new state to the separate back bank. The
single command slot excludes simultaneous drawing or swaps. Pausing stops
updates except for explicit edits in `god`. A frozen STEP copies the
front cells through the block engine, skipping motion, sources, growth,
random state advance, phase changes and water redistribution.

Painting uses the current origin with a 9 × 9 square, clipped to rows
18–221. It fills only air after block motion. Seeds use the center cell
alone. Material zero explicitly erases any cell inside the square. The
brush has priority over the sky source. Moving the pointer alone while
paused requires no flip. A running edit can also trigger the water sweep.

In `world`, `genesis` and `god` the upper nibble of each index selects a material.
Swaps carry the whole byte. The rock strips containing the controls stay
fixed under any gravity direction.

| Index | Meaning |
| --- | --- |
| 0x00 | Air |
| 0x10–12 | Sand in three shades |
| 0x20–21 | Water and bright rain |
| 0x30–3F | Rock, ledges, control bar and indicators |
| 0x40–43 | Mixed, grass, flower and tree seeds |
| 0x50–5F | Grass root, age 0–15 |
| 0x60–6F | Flower root, age 0–15 |
| 0x70–7F | Tree root, age 0–15 |

[physics_engine.v](../rtl/physics/physics_engine.v) partitions the bank into
disjoint 2 × 2 blocks. Origins shift between passes, changing relative X/Y
parity every eight steps to expose both diagonals. Out-of-bounds cells are
fixed rock and never written. Each block takes four reads, one rule cycle
and four writes, at most 161 × 121 × 9 = 175,329 clocks per pass.

[material_rules.v](../rtl/physics/material_rules.v) rotates each block to
downward gravity. Sand falls through air or water, water through air.
Seeds fall through air and sink through water when LFSR bit 6 is set. Try
vertical pairs first, then a diagonal unless two fixed cells seal the corner.
Otherwise a seeded LFSR gates sideways water/air swaps. Inverse rotation
restores screen coordinates. Each result permutes the four original bytes.
With one write per real cell per pass this preserves every palette count
in the absence of painting, particle sources and biological events.

Only steps containing water add a [water sweep](../rtl/physics/water_sweep.v)
before clearing BUSY. It reads and writes the back bank in strips of 16
lanes, starting at the gravity-facing edge. The strips shift by eight lanes
on alternate steps. Water can trade with air eight lanes away if the path
is clear and it has support or two neighbouring water cells in that direction.
Then water drops into gaps in the row below. A pair of row registers lets
each vacated space propagate up the column in the same pass. Sand and rocks
never move in this pass. This approximates spreading without pressure state.

At 34 clocks per strip row including one drain row per strip, the worst
shapes cost 21 × 241 × 34 or 16 × 321 × 34 clocks. Both passes together
take at most 349,953 clocks (14.0 ms at 25 MHz) before command and flip
overhead, within a 420,000-clock display frame.

## Rain and plants

On the first pass, the engine tests the outgoing cells at world row 19,
just below the header. The LFSR chooses one column of each two-column
block. Sowing selects about one in eight candidates, rain one in 32,
and storm rain one in eight.
The two patterns are disjoint. Only air can receive a particle. A new
drop also triggers the water sweep in an otherwise dry frame. The source
stays at the top of the screen as gravity changes.

[Plant rules](../rtl/physics/plant_rules.v) examine the original block in
screen coordinates in parallel with the gravity rules. A biological event
takes precedence for that block, so a particle cannot move into a cell
claimed by a plant in the same step.

On a running step a seed above sand absorbs one adjacent drop in the
same upper row and becomes a fixed root. Every ninth running frame GROW
increments the root age up to 15. Germination takes priority over aging
within the block. Growth consumes no additional water. Only roots take
part in collisions. Leaves and flowers can overlap water, and rock hides
the artwork. Removing a root removes its entire plant on the next flip.

## Plant sprites

[plant_sprites.v](../rtl/gpu/plant_sprites.v) captures each root once
during the first pass and swaps the list with the matching framebuffer.
Each new root reserves a slot before the four writes. At 36 plants,
remaining seeds stay loose and do not consume water. An erasure releases
its slot on the next presentation.

VGA repeats every world row twice. While scanning these two lines,
the renderer prepares the next world row in alternating line buffers.
It clears 320 cells and evaluates 36 × 32 sprite columns plus one pipeline
cycle within 1,600 clocks. Nonzero pixels keep the plant whose root is lower
on screen (then further right), so overlapping plants win consistently even
though the physics scan order alternates between frames. Indices
0xA1–AF cover greens, bark, four pairs of petal shades and pollen. The
root coordinates select hue and height, so a flower keeps its color.
The four-petal silhouette opens over ages 13–15 to 11 × 11 cells.

A mature flower spans 31–34 cells including the root. The tree crown
center rises by three cells per age level, from height 4 to 49. Its final
radius is 12, giving a total height of 62 cells. The renderer rejects
heights above 63 before using the low six coordinate bits, so the canopy
cannot repeat farther up the screen.
