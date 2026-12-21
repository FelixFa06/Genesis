# Genesis Phase 1 开发与验收

## 当前 Windows 电脑

当前工作区的 Ubuntu 裸机 GCC 14.2、binutils 和 Icarus Verilog 12 已解压在
`build/linux-tools/usr`。Windows Vivado 2020.2 直接使用同一份工程。
在 PowerShell 中从仓库根目录执行以下命令。若上一步返回非零退出码，先检查错误，避免使用旧镜像。

```powershell
Set-Location E:\Genesis
wsl.exe -d Ubuntu -- python3 scripts/rom.py
wsl.exe -d Ubuntu -- python3 scripts/sim.py

$vivado = 'D:\Xilinx\Vivado\2020.2\bin\vivado.bat'
& $vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs sim
& $vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs build
```

- 修改 C、头文件、启动汇编或链接脚本后，**先运行第一条编译命令**。Vivado 与 Icarus 都读取 `software/boot/boot.hex`。
- 运行 `wsl.exe -d Ubuntu -- python3 scripts/rom.py --check` 可以重编译并比对当前镜像，不会改写它。同一编译器可复现，不同版本可能产生不同指令序列。
- `build/linux-tools/` 只在本机存在，清理整个 build 目录也会移除工具。恢复方法见下方 Ubuntu 安装步骤。若保留这些工具，按需清理 `build/firmware`、`build/icarus`、`build/sim` 和 `build/fpga` 即可。
- 完整构建成功后，使用 [genesis.bit](../build/fpga/genesis.bit)。构建不会写入开发板。仅查看资源估算可以将 Tcl 参数改成 `synth`。

## 在新环境安装

### Ubuntu 或 WSL Ubuntu

```sh
sudo apt-get update
sudo apt-get install python3 iverilog gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
python3 scripts/rom.py
python3 scripts/sim.py
```

Linux Vivado 需要安装 Artix-7 支持。先加载安装目录中的 `settings64.sh`，再运行以下命令。

```sh
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs sim
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs build
```

### Windows 原生

安装 Python 3.9+、Icarus Verilog 和带 RV32I/ILP32 multilib 的 GNU RISC-V 裸机工具链，
将 `iverilog.exe`、`vvp.exe`、交叉编译器和配套 binutils 加入 PATH。
可以在 PowerShell 中使用以下命令。

```powershell
py -3 scripts/rom.py
py -3 scripts/sim.py
```

脚本自动识别 `riscv64-unknown-elf-`、`riscv32-unknown-elf-`、`riscv-none-elf-`，
也可以通过 `--prefix` 或 `CROSS_COMPILE` 指定工具链前缀，保留最后一个连字符。
用 Vivado 命令提示符调用与 Linux 相同的 Tcl 命令，或者修改上方 PowerShell 示例的安装路径。
仅运行现有固件时不需要交叉编译器。

## 固件与外设

- `software/boot/boot.S` 设置栈指针，复制初始化数据、清零 BSS，再进入 C 的 `main`。
- `software/boot/link.ld` 为代码和常量分配 16 KiB 双端口 ROM，为变量、栈分配 128 KiB RAM。
  **RAM 起点已从 Phase 0 的零地址移至 0x80000000**。旧汇编需重新适配。
- `software/include/board.h` 定义内存映射寄存器，细节见 [地址表](architecture.md)。
  键盘寄存器可重复读取，写入后才出队。队列容量 32 字节，满时丢弃无法入队的新按键。
- `software/terminal/console.c` 负责回显、数字格式化和 32 行环形显存。屏幕显示其中 30 行，滚屏只清空下一行。
- `software/terminal/main.c` 负责命令解析与小游戏。命令区分大小写，单行最多输入 127 个可打印字符。
- `build/firmware/` 中的 `genesis.elf`、`genesis.lst`、`genesis.map` 和 `genesis.bin` 分别用于符号调试、检查指令、查看布局与生成镜像。
- 将新 RTL 文件逐行加入 `rtl/files.f`，路径相对于仓库根目录，统一使用正斜杠并匹配大小写。新增固件 C 文件放在 `software/` 中，脚本会自动发现。

## 实板验收顺序

将显示器接入 VGA，将键盘接入 USB Host。用 Vivado Hardware Manager 选择 Nexys A7-100T，加载本次构建的比特流。按 CPU RESET 后应出现 `GENESIS` 标题和 `genesis> ` 提示符。

| 操作 | 预期结果 |
| --- | --- |
| 在空提示符按退格，再输入 `hellx`、退格、`o`、回车 | 提示符保留，下一行显示 `Hello World!` |
| 隔一秒执行两次 `time` | 显示复位后经过的毫秒数，差值约为输入间隔。32 位计数约 49.7 天回绕 |
| 输入 `fib 0`、`fib 12`、`fib 47` | 分别显示 0、144、2971215073 |
| 输入 `fib 48`、`fib -1` 或 `fib` | 提示范围 0..47，避免无符号 32 位溢出 |
| 输入 `oops` | 显示 `Unknown Command` |
| 执行 `echo` 加一段超过首行宽度的文本，再跨行退格 | 自动换行，能退回前一行，不能删除提示符 |
| 连续回车超过 32 行，然后执行 `clear`、`help` | 滚屏正常，清屏后从第一行重新显示提示，帮助列出命令 |
| 执行 `game` | 在 1..32 中寻找种子，根据 Higher 和 Lower 提示在六次内猜中，或用 `quit` 返回 |
| 再次按 CPU RESET | 恢复开机画面、光标、队列和计时器 |

## 验证边界

Windows Vivado 2020.2 XSim 与 WSL Ubuntu Icarus Verilog 12 均运行同一套
`sim/tb_top.v`，成功标志为 `GENESIS PASS`。测试台发出加速的 PS/2 帧，
检查 C 程序写入的字符、VGA 字模采样、消隐、计时器、按键缓存、滚屏、小游戏和热复位。
初版 Phase 1 的 ROM 使用 2,672 字节。Windows Vivado 完成布局布线，
LUT 占用 3.66%，BRAM 占用 27.04%，最差建立和保持余量分别为 +8.161 ns 和 +0.030 ns。
时序报告针对已约束路径，未建模外部 I/O 延迟。实板效果、原生 Windows GCC/Icarus、
Linux Vivado 与远程 CI 仍需分别验证。
