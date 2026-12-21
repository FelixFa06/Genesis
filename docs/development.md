# Genesis Phase 1 开发与验收

## 统一构建入口

统一入口为 `scripts/build.py`。每次按改动范围选一个目标即可。改键盘、FIFO 或 RAM 时先跑 `unit`，改终端命令或 MMIO 时跑一次 `sim`。重大变更或里程碑再做双平台回归。准备上板时用 `build`。

除 `unit` 外，每个目标在启动下游工具前自动重编一次固件。编译失败时立即停止，旧镜像不会用于本次构建。

| 目标 | 操作 | 主要输出 |
| --- | --- | --- |
| `unit` | Icarus 测键盘、FIFO、RAM，不启动 CPU，不依赖 GCC | `build/unit/` |
| `firmware` | 编译并链接 RV32I 固件 | `build/firmware/boot.hex` |
| `sim` | Icarus Verilog 仿真 | `build/icarus/` |
| `xsim` | Vivado XSim 仿真 | `build/sim/` |
| `synth` | Vivado 综合 | `build/synth/utilization_synth.rpt` |
| `build` | Vivado 综合、实现、时序检查并生成比特流 | `build/fpga/genesis.bit` |

`boot.hex` 由本机生成，Git 忽略整个 `build/`。系统级目标会复制最新的镜像到自己的工作目录，供 Verilog 的 `$readmemh` 读取。各测试通过时均输出 `GENESIS PASS`。构建不会自动烧录开发板。

## 当前 Windows 电脑

本机的 Windows Vivado 2020.2 自带 Python 3.8。Ubuntu GCC 和 Icarus 已解压在 `build/linux-tools/usr`。在 PowerShell 中设置以下会话变量，然后按需任选一个目标。

```powershell
Set-Location E:\Genesis
$tools = 'D:\Xilinx\Vivado\2020.2'
$python = "$tools\tps\win64\python-3.8.3\python.exe"
$env:GENESIS_VIVADO = "$tools\bin\vivado.bat"
$env:GENESIS_WSL = 'Ubuntu'

& $python scripts/build.py unit
& $python scripts/build.py firmware
& $python scripts/build.py sim
& $python scripts/build.py xsim
& $python scripts/build.py synth
& $python scripts/build.py build
```

若要保留本地解压的工具链，请勿清空整个 `build/` 目录。也可按下文在 WSL 内安装工具。Windows 入口在发现本地 Linux 工具链且未指定交叉编译器时会自动使用 Ubuntu。显式设置 `GENESIS_WSL` 可选择发行版，Vivado 仍运行在 Windows。

## 在新环境安装

### Ubuntu 或 WSL Ubuntu

```sh
sudo apt-get update
sudo apt-get install python3 iverilog gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
python3 scripts/build.py unit
python3 scripts/build.py sim
```

Linux 下使用 Vivado 时，安装 Artix-7 支持并先加载安装目录中的 `settings64.sh`，再运行 `python3 scripts/build.py xsim`、`synth` 或 `build`。仅使用 Windows Vivado 时，从 Windows Python 调用这些目标。

### Windows 原生

安装 Python 3.8+、Icarus Verilog 和带 RV32I/ILP32 multilib 的 GNU RISC-V 裸机工具链。将工具加入 PATH，在 PowerShell 中执行 `py -3 scripts/build.py sim`。若使用 MSYS2 UCRT64，可在其终端内运行以下命令。

```sh
pacman -S --needed mingw-w64-ucrt-x86_64-python mingw-w64-ucrt-x86_64-iverilog mingw-w64-ucrt-x86_64-riscv64-unknown-elf-gcc
python scripts/build.py sim
```

### 选项与兼容入口

- 脚本自动识别 `riscv64-unknown-elf-`、`riscv32-unknown-elf-`、`riscv-none-elf-`。可用 `--prefix` 或 `CROSS_COMPILE` 指定前缀，保留末尾连字符。如果配置了 `GENESIS_WSL`，使用该 Linux 发行版内的前缀。
- Vivado 可通过 PATH、`GENESIS_VIVADO` 或 `--vivado` 选择。调用旧 Tcl 入口时可通过 `GENESIS_PYTHON` 指定 Python 可执行文件。
- 旧的 `python3 scripts/sim.py` 和 `vivado -mode batch -source scripts/genesis.tcl -tclargs sim` 仍自动编译固件，前者使用 Icarus，后者使用 XSim。
- `python3 scripts/rom.py --check` 重新编译并比对本地已有镜像，不改写 `boot.hex`。没有镜像时请先运行任意构建目标。不同版本的编译器可能生成不同指令序列。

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
| 空行按主键盘回车，再用小键盘回车提交 `fib 12` | 空行换出一个新提示符，命令输出 144 |
| 隔一秒执行两次 `time` | 显示复位后经过的毫秒数，差值约为输入间隔。32 位计数约 49.7 天回绕 |
| 输入 `fib 0`、`fib 12`、`fib 47` | 分别显示 0、144、2971215073 |
| 输入 `fib 48`、`fib -1` 或 `fib` | 提示范围 0..47，避免无符号 32 位溢出 |
| 输入 `oops` | 显示 `Unknown Command` |
| 执行 `echo` 加一段超过首行宽度的文本，再跨行退格 | 自动换行，能退回前一行，不能删除提示符 |
| 连续回车超过 32 行，然后执行 `clear`、`help` | 滚屏正常，清屏后从第一行重新显示提示，帮助列出命令 |
| 执行 `game` | 在 1..32 中寻找种子，根据 Higher 和 Lower 提示在六次内猜中，或用 `quit` 返回 |
| 再次按 CPU RESET | 恢复开机画面、光标、队列和计时器 |

## 测试边界与持续集成

- `sim/tb_units.v` 单独检查 RAM 字节写使能、符号扩展、错误奇偶校验、半帧超时恢复、12.5 kHz 回车和退格、小键盘回车、左右 Shift、Caps Lock 和 FIFO 满载回绕。
- `sim/tb_top.v` 运行完整固件。两套测试共享 `sim/ps2_tasks.vh`。终端按预期光标位置推进，超时会显示 PC、当前光标和目标位置。修改提示符或命令输出行数时同步更新断言。
- 普通代码推送运行 Linux CI。拉取请求、标签推送和手动触发增加 Windows CI。仅修改 Markdown 的普通推送和拉取请求跳过仿真。

## 验证边界

Windows Vivado 2020.2 XSim 与 WSL Ubuntu Icarus Verilog 12 共用
`sim/tb_top.v`，成功标志为 `GENESIS PASS`。测试台发出加速的 PS/2 帧，
检查 C 程序写入的字符、VGA 字模采样、消隐、计时器、按键缓存、滚屏、小游戏和热复位。
以下资源与时序数字来自 Phase 1，Phase 1.5 调整键盘后须重新实现才能用于上板。初版 Phase 1 的 ROM 使用 2,672 字节。Windows Vivado 完成布局布线，
LUT 占用 3.66%，BRAM 占用 27.04%，最差建立和保持余量分别为 +8.161 ns 和 +0.030 ns。
时序报告针对已约束路径，未建模外部 I/O 延迟。实板效果、原生 Windows GCC/Icarus、
Linux Vivado 与远程 CI 仍需分别验证。
