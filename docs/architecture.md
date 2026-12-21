# Bring-up architecture

```text
100 MHz ── ÷4 ── 25 MHz ── RV32I ── instruction ROM
                            │
PS/2 pins ── decoder ── key latch ─┤ data port
                       data RAM ─┤
                                 └─ text RAM ── glyph lookup ── VGA
```

The instruction and data ports are separate. PC starts at zero. The bootstrap
ROM uses PC[9:2] and aliases every 1024 bytes. The generator rejects larger
programs. Expand the ROM and define a linker map before migrating to C.
The register file and RAM have no general power-on initialization guarantee.
Firmware initializes the registers and memory it reads.

## Data port

| Byte address | Access | Meaning |
| --- | --- | --- |
| `0x0000_0000–0x0001_FFFF` | R/W | 128 KiB little-endian SRAM, naturally aligned byte, halfword and word operations |
| `0x1000_0000` | LW / SW | Bit 8 valid, bits 7:0 ASCII. A store acknowledges the event |
| `0x2000_0000–0x2000_0833` | SB | 2100 character cells, index = row × 70 + column |

Unmapped reads return zero. Unmapped writes are ignored. The text aperture
is write-only. The keyboard latch holds the latest event and is separate
from the raw scan-code FIFO. Reads have no side effects because the CPU bus
does not expose a load strobe. A concurrent arrival wins over an acknowledge.
An ASCII FIFO will be needed before long-running shell commands.

## Timing

Pipeline registers advance at the falling edge. Instruction fetch, SRAM
reads and register writeback use the rising edge. RAM, character stores and
keyboard acknowledgement use the falling edge. Maintain this half-cycle
contract when adding peripherals. The XDC defines the 100 MHz board clock
and a 25 MHz generated clock. The reset input and PS/2 pins are sampled
through synchronizers. Board I/O has no external delay model. Internal
timing closure alone does not establish electrical behavior on a real board.

The text plane uses the first 630 columns of the 640-pixel scan line.
Each character selects 16 rows of a 9-pixel bitmap. Unused columns take
the background color. The 800 × 525 total raster runs at about 59.52 Hz.

## Planned graphics boundary

Keep text at native resolution. Blend a 160 × 120 world underneath at
4 × integer scale. Two 16-bit state grids need 75 KiB of raw storage.
Start with immutable front and working back buffers, swap only at a frame
boundary, and verify conservation when particles compete for a destination.
The first visual target is a glyph mask turning into falling sand. Keep
a keyboard-controlled gravity mode for simulation and board bring-up.
