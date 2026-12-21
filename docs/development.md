# Genesis 开发指南

## 第一次运行

在仓库根目录运行下列命令。所有脚本都从自身位置寻找 RTL 和字模，无需复制其他实验目录。构建目录和工具路径应尽量简短。旧版 Vivado 对非 ASCII 路径的支持需要单独验证。

### Windows

在 Vivado 命令提示符中运行。如果使用普通 cmd.exe，先执行安装目录下的 `settings64.bat`。在 PowerShell 中也可以直接调用完整路径。

```powershell
# 按本机安装位置修改这一行
$vivado = 'D:\Xilinx\Vivado\2020.2\bin\vivado.bat'
& $vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs sim
& $vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs build
```

如果使用开源仿真器，安装 Python 3.9+ 和 Icarus Verilog，将 `iverilog`、`vvp` 加入 PATH，运行 `py -3 scripts/sim.py`。在 MSYS2 UCRT64 终端中也可以用以下命令。

```sh
pacman -S --needed mingw-w64-ucrt-x86_64-iverilog mingw-w64-ucrt-x86_64-python
python scripts/sim.py
```

### Linux

Ubuntu 下可直接进行 RTL 仿真和启动镜像校验。镜像已纳入版本管理，只有校验和修改汇编时需要 GNU RISC-V binutils。

```sh
sudo apt-get install python3 iverilog binutils-riscv64-unknown-elf
python3 scripts/sim.py
python3 scripts/rom.py --check
```

安装 Vivado 后，先在当前 shell 中加载对应版本的 `settings64.sh`，再运行以下命令。

```sh
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs sim
vivado -mode batch -nojournal -nolog -source scripts/genesis.tcl -tclargs build
```

## 修改与验证

1. 新增可综合 Verilog 文件时，在 `rtl/files.f` 中写入相对于仓库根目录的路径。统一使用正斜杠，区分大小写。仿真文件留在 `sim/`。
2. 修改 `software/boot/boot.S` 后运行 `python3 scripts/rom.py`，将汇编和生成的 `boot.hex` 一起提交。32 位前缀的工具链可以传入 `--prefix riscv32-unknown-elf-`。镜像上限为 256 条 32 位指令。
3. 运行仿真，确认输出 `GENESIS PASS`。程序验证了 CPU 启动、数据 RAM 读写、按键输入、字符显存和 VGA 采样。测试失败时脚本返回非零状态。
4. 修改 RTL 或约束后重新实现。查看 `build/fpga/timing.rpt` 与 `build/fpga/utilization.rpt`，只使用本次成功构建的 `genesis.bit`。如需单独综合，将 Tcl 参数改为 `synth`。
5. 实机验收时，在 Vivado Hardware Manager 中选择 Nexys A7-100T，加载该比特流。接入 VGA 和 USB 键盘，检查第一行显示 Hello World!、第二行回显大小写、按 CPU RESET 重新清屏。构建脚本不会自动写入开发板。

## 接下来的里程碑

- **C 终端**。扩展指令存储器，明确链接地址和栈，补上启动代码、定时器与 ASCII FIFO，完成编辑、滚屏和命令解析。
- **图形硬件**。保留清晰的文字层，增加调色板、绘图命令和低分辨率世界层。先用键盘重力控制验证沙粒守恒，再接 ADXL362。
- **创世纪开场**。从同一份字模中取出 Hello World! 的像素，让它们落成地形。引入雨水和种子，最后加入生态交互。每一步都保留可复现的测试场景。

## 当前验证边界

初始工程用 Windows Vivado 2020.2 完成 XSim 和布局布线，另用 WSL Ubuntu 的 Icarus Verilog 12 运行同一测试。Windows Icarus 与 Linux Vivado 需各自复验。板上键盘兼容性、实际显示和复位仍需实测。外部 I/O 未提供板级延迟模型。
