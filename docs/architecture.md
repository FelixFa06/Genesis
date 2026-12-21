# Phase 1 architecture

```text
                   ┌───── 16 KiB ROM ─────┐
                   │ fetch      constants │
                   ▼                      ▼
100 MHz ÷ 4 ── RV32I pipeline ─────── data port ─── 128 KiB RAM
                                          │
PS/2 ── scan decoder ── 32-byte FIFO ─────┤
                      millisecond timer ──┤
                                          └── character RAM ── glyphs ── VGA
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

**Migration from the bootstrap** — the data RAM moved from zero to
0x80000000 so C code can access literals in ROM. Rebuild old programs.
The original 1 KiB instruction image is incompatible with these interfaces.

| Byte address | Access | Meaning |
| --- | --- | --- |
| `0x0000_0000–0x0000_3FFF` | R | ROM including string literals and initialization data |
| `0x8000_0000–0x8001_FFFF` | R/W | 128 KiB RAM. Use naturally aligned little-endian loads and stores |
| `0x1000_0000` | LW / SW | Bit 8 valid, bits 7:0 ASCII. A word store pops one key |
| `0x1000_0004` | LW | Unsigned uptime in ms, one tick per 25,000 SoC clocks |
| `0x1000_0008` | SW | Bits 4:0 select the top physical row. Bit 5 highlights the first visible row in gold |
| `0x1000_000C` | SW | Physical cell index for a blinking underline, 0xFFF hides it |
| `0x2000_0000–0x2000_08BF` | SB | 32 × 70 character cells, byte per cell |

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

## Phase 2 boundary

Keep the text layer at native resolution. Add a 160 × 120 world underneath
at 4× scale. Two 16-bit grids would require 75 KiB before RAM packing. Start
with keyboard-controlled gravity, verify material conservation, then add
tilt input. The first visual target is a glyph mask turning into falling sand.
