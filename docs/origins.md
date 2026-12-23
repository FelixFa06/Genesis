# Source provenance

Genesis grew out of Lab 12 at Nanjing University. Earlier components came from
the author's [nju-dlcoexp](https://github.com/FelixFa06/nju-dlcoexp) repository
at revision `57bb75260f7918237d21060a612410422647cb9d`. Genesis builds on its own.

| Origin                                      | Genesis adaptation                                                                                |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Lab10 `rv32ip/rv32ip.v`                     | Five-stage RV32I teaching core, continuous enable, unused debug alias removed                     |
| Lab10 `rv32ip/{imem,dmem}.v`                | Synchronous bootstrap ROM and 128 KiB RAM with four byte banks                                    |
| Lab11 `terminal/{keyboard,vga_ctrl,vram}.v` | PS/2 and VGA timing, reset and synchronizer adjustments, character RAM                            |
| Lab11 `terminal/terminal.v`, `sim/tb_top.v` | Glyph addressing and PS/2 test stimulus adapted for CPU-driven output                             |
| Lab11 `terminal/*.txt`                      | Scan-code, shift and font tables, normalized whitespace                                           |
| Lab11 `terminal/terminal.xdc`               | Active Nexys A7 pins from the Digilent master constraints plus clock and configuration properties |

## Board references

The [Genesis constraints](../constraints/nexys_a7_100t.xdc) use pin assignments from
the [Digilent master XDC](https://github.com/Digilent/digilent-xdc/blob/c8644a9fe31cc803789643124545d56b3bef4600/Nexys-A7-100T-Master.xdc).
See also the [Nexys A7 schematic, sheet 8](https://digilent.com/reference/_media/programmable-logic/nexys-a7/nexys-a7-d3-sch.pdf#page=8).

The SPI controller and test responder follow the
[ADXL362 data sheet](https://www.analog.com/media/en/technical-documentation/data-sheets/adxl362.pdf).
The provisional X/Y swap follows the display axes in Digilent's
[Nexys 4 DDR demo](https://github.com/Digilent/Nexys-4-DDR-OOB/blob/master/src/hdl/AccelDisplay.vhd#L119-L122).

Accelerometer, switch, button, RGB LED16 and audio assignments come from
the Digilent master constraints. The open-drain drive for J8 follows
section 15 of the [Nexys A7 reference manual](https://digilent.com/reference/_media/reference/programmable-logic/nexys-a7/nexys-a7_rm.pdf#page=30).
The sprite shapes and audio synthesis are procedural and need no external
art or sound samples.

## Licensing status

- **Original Genesis contributions** use the [MIT License](../LICENSE).
- **Digilent constraints** carry the [upstream MIT license](https://github.com/Digilent/digilent-xdc/blob/c8644a9fe31cc803789643124545d56b3bef4600/License.txt). The [included notice](Digilent-LICENSE.txt) preserves Digilent's copyright and terms.
- **Course materials** have unresolved licensing questions. No repository-wide license was found at the imported revision. The values in [scancode.txt](../assets/scancode.txt), [shift_ascii.txt](../assets/shift_ascii.txt) and [vga_font.txt](../assets/vga_font.txt) match the Lab 11 copies after whitespace normalization. Their original license and the terms for course-supplied portions of the Lab 10 and 11 code remain unverified.

The [NJU course notes](https://nju-projectn.github.io/dlco-lecture-note/index.html) list CC BY-NC-SA 3.0 China Mainland for the notes. That page does not identify the imported RTL, font or tables. Obtain confirmation from their authors or replace those materials with independently licensed equivalents before relying on permission to redistribute them.
