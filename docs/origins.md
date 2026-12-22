# Source provenance

Imported from the author's repo [nju-dlcoexp](https://github.com/FelixFa06/nju-dlcoexp), revision
`57bb75260f7918237d21060a612410422647cb9d`. This checkout builds on its own.

| Origin                                      | Genesis adaptation                                                                                |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Lab10 `rv32ip/rv32ip.v`                     | Five-stage RV32I teaching core, continuous enable, unused debug alias removed                     |
| Lab10 `rv32ip/{imem,dmem}.v`                | Synchronous bootstrap ROM and 128 KiB RAM with four byte banks                                    |
| Lab11 `terminal/{keyboard,vga_ctrl,vram}.v` | PS/2 and VGA timing, reset and synchronizer adjustments, character RAM                            |
| Lab11 `terminal/terminal.v`, `sim/tb_top.v` | Glyph addressing and PS/2 test stimulus adapted for CPU-driven output                             |
| Lab11 `terminal/*.txt`                      | Scan-code, shift and font tables, normalized whitespace                                           |
| Lab11 `terminal/terminal.xdc`               | Active Nexys A7 pins from the Digilent master constraints plus clock and configuration properties |

Board references: [Digilent master constraints](https://github.com/Digilent/digilent-xdc/blob/master/Nexys-A7-100T-Master.xdc)
and [Nexys A7 schematic, sheet 8](https://digilent.com/reference/_media/programmable-logic/nexys-a7/nexys-a7-d3-sch.pdf#page=8).

The SPI controller and test responder follow the
[ADXL362 data sheet](https://www.analog.com/media/en/technical-documentation/data-sheets/adxl362.pdf).
The provisional X/Y swap follows the display axes in Digilent's
[Nexys 4 DDR demo](https://github.com/Digilent/Nexys-4-DDR-OOB/blob/master/src/hdl/AccelDisplay.vhd#L119-L122).

Accelerometer, switch, button, RGB LED16 and audio assignments come from
the Digilent master constraints. The open-drain drive for J8 follows
section 15 of the [Nexys A7 reference manual](https://digilent.com/reference/_media/reference/programmable-logic/nexys-a7/nexys-a7_rm.pdf#page=30).
The sprite shapes and audio synthesis are procedural and need no external
art or sound samples.

Original contributions to Genesis are available under the [MIT License](../LICENSE).
Third-party materials retain their original terms. Redistribution permissions
for course-provided code, tables, fonts and board constraints remain unverified.
