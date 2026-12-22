# Genesis Phase 6 开发与验收

## 日常使用

从仓库根目录运行。Windows PowerShell 使用以下三条命令，Linux 把 `python` 换成 `python3`。

```powershell
python scripts/build.py build
python scripts/build.py prog
python scripts/build.py clean
```

- `build` 先撤下旧的 `build/genesis.bit`，重编 RV32I 固件，再运行综合、布局布线和建立、保持时序检查。检查通过后直接生成 `build/genesis.bit`，不启动仿真。如果失败，先修复错误，再重新构建。
- `prog` 用 Vivado 通过 JTAG 配置 FPGA，断电后失效。只连接一块 Nexys A7-100T。没有比特流、输入文件比它新、JTAG 目标或匹配的 xc7a100t 器件数量不为一时会停止。无需打开 GUI。源码变化后请重新 `build`。
- `clean` 清除 `build/` 下的遗留构建目录和中断留下的 `.work-*` 目录，同时删除顶层的 `.bit`、`.log`、`.jou`、`.wdb`、`.vcd`、`.vvp` 文件和已知仿真截图（`demo.png`、`words.png`、`mix.png`、`sand.png`、`water.png`）。保留 `build/linux-tools/`、本地脚本和其他未识别文件。需要留存的日志和截图请先移出 `build/`。

清理无需安装 Vivado 或 GCC，也无需在每次构建前执行。请等构建、仿真或烧录结束后再清理。普通 `build` 只清除旧的 `genesis.bit` 和遗留构建目录，保留日志、截图和其他进程的工作目录。

固件、ROM、字模副本、实现和仿真中间文件均放在 `build/.work-*` 中，命令退出后自动回收。不要从临时目录手动烧录。构建结果和错误显示在终端。

## 工具准备

本机 Windows 已安装 Vivado 2020.2 和 WSL Ubuntu，`build/linux-tools/usr` 内有解压的交叉编译器和 Icarus。通常可直接使用上面的命令。

- 安装 Python 3.8+ 和支持 Artix-7 的 Vivado。只有 `--xsim` 和 `--pins` 需要 XSim。优先使用 `GENESIS_VIVADO` 指定的可执行文件，其次查找 PATH。Windows 还会尝试检测已注册的 Vivado 安装。Linux 可先加载 Vivado 的 `settings64.sh`。
- 交叉工具链需支持 RV32I/ILP32。自动识别 `riscv64-unknown-elf-`、`riscv32-unknown-elf-` 和 `riscv-none-elf-`，也可用 `CROSS_COMPILE` 指定含末尾连字符的前缀。
- Windows 可直接使用原生工具链。设置 `$env:GENESIS_WSL = 'Ubuntu'` 可将固件编译和 Icarus 交给 WSL，Vivado 留在 Windows。若检测到仓库本地 Linux GCC 且未指定前缀，会自动选择 Ubuntu。
- Ubuntu 下可运行 `sudo apt-get install gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf iverilog`。Icarus 仅用于开发回归。烧录只需要 Vivado 和驱动。

## 开发测试

开发和 CI 使用独立的 `scripts/sim.py`。以下命令均不会改写上板文件。

```powershell
python scripts/sim.py          # Icarus 单元测试和整机仿真
python scripts/sim.py --unit   # 仅 Icarus 单元测试，无需 GCC
python scripts/sim.py --xsim   # XSim RTL 整机仿真
python scripts/sim.py --pins   # 重新综合、布局布线、检查时序，再用 XSim 做引脚功能仿真
```

## 固件与外设

- `software/boot/boot.S` 设置栈指针，复制初始化数据、清零 BSS，再进入 C 的 `main`。
- `software/boot/link.ld` 为代码和常量分配 16 KiB 双端口 ROM，为变量、栈分配 128 KiB RAM。
  **RAM 起点已从 Phase 0 的零地址移至 0x80000000**。旧汇编需重新适配。
- `software/include/board.h` 定义内存映射寄存器，细节见 [地址表](architecture.md)。
  键盘寄存器可重复读取，写入后才出队。队列容量 32 字节，满时丢弃无法入队的新按键。
- `software/terminal/console.c` 负责回显、数字格式化和 32 行环形显存。屏幕显示其中 30 行，滚屏只清空下一行。
- `software/terminal/main.c` 负责命令解析与小游戏。命令区分大小写，单行最多输入 127 个可打印字符。
- `software/graphics/gpu.c` 封装绘制命令。`scene.c` 通过同一套接口绘制湖景和星空文字。两块 320 × 240 显存各用 75 KiB 片上存储，不占 CPU 主存。
- `rtl/peripherals/adxl362.v` 独立初始化板载加速度计并定时采样。固件读一次 `ACCEL_SAMPLE` 得到完整快照。[协议及位定义](architecture.md#tilt-input)。
- 将新 RTL 文件逐行加入 `rtl/files.f`，路径相对于仓库根目录，统一使用正斜杠并匹配大小写。新增固件 C 文件放在 `software/` 中，脚本会自动发现。

## 实板验收顺序

将显示器接入 VGA，将键盘接入 USB Host，接好 JTAG 并上电。运行 `prog`。若使用 Hardware Manager 手动烧录，只选择 `build/genesis.bit`。配置完成后和按下再松开 CPU RESET 后都应看到以下画面。

```text
GENESIS   /   RV32I   /   25 MHz   /   Phase 6
Type genesis to grow a world. Try world [text] or help.

genesis>
```

若标题没有 `Phase 6`，先核对烧录文件。若无法输入，按住 Shift 检查 LED[0] 亮起、松开后熄灭，帮助区分键盘接收与终端处理问题。

### 创世纪演示

将板子平放，输入 `genesis` 并回车。也可以输入 `genesis Hello NJU!`，用自己的文字造景。
演示期间无需按键。下面的时间以每次换帧约 16.8 ms 估算，实际生长位置和开花数量由沙地、水流和种子落点决定。

| 阶段 | 观察内容 |
| --- | --- |
| 开场约 2.3 秒 | 星空中的双叶图案、金色 GENESIS 标题和闪烁的星点。空格跳过，Q 直接返回终端 |
| 沙字停留约 1.5 秒 | 默认两行 Hello World!，底部为覆沙的阶梯岩床。空格可提前释放 |
| 释放后约 4.4 秒 | 沙字堆成地形，F:Rain 变青，蓝色雨滴从上方落下 |
| 释放后约 5.6 秒和 6.3 秒 | 前后两批橙色种子落下。约 9.1 秒时自动停雨，已经生成的水继续流动 |
| 释放后约 10–16 秒 | 沙面附近出现嫩芽和枝叶，部分植株开花。画面继续运行，可倾斜改变水流，观察植株保持固定 |

运行中按空格会冻结物理和演示进度，底栏 Space 变金色。F 或 G 会接管自动降雨和播种，
当时的降雨状态以 F:Rain 的颜色为准。切景或 R 重置会清除降雨和待播种状态并结束自动流程。
Q 返回原终端，再次输入 `genesis` 可重播。

### 手动种植与边界检查

1. 输入 `world Genesis`，按 4 进入 Garden（顶栏 4Grow）。此时保留自定义文字并暂停。
   按 S 锁定向下，空格释放。待地形稳定后按 G，观察干燥的种子落地后保持休眠。
2. 按 F 降雨，约五秒后再按 F 停雨。种子正下方有沙、同一分块中左右相邻处有水时，
   吸收一滴水并扎根。被其他物质阻挡的芽会等待。没有接触到水的种子可以继续休眠。
3. 暂停后按 G，G:Seed 变绿。暂停时重复按 G 只保留一批，恢复后播撒。
   暂停时切换 F 也不应提前产生粒子。四个场景均支持 F 和 G。
4. 依次按 W、A、S、D。新粒子始终从顶栏下方出现，随后受当前重力影响。
   岩石、已经扎根的植株、天空色带和提示栏应保持固定。按 T 恢复倾斜控制。
5. 按 R 回到暂停的 Garden，再按 Q。确认终端历史和光标正常。
   在开场和种植过程中分别测试 CPU RESET，应恢复 Phase 6 终端。

生命规则见[架构文档](architecture.md#rain-and-plants)。降雨没有自动排水，手动持续降雨会逐渐灌满容器。

### 倾斜控制

1. 将滑动开关一边朝向自己，板子平放。输入 `tilt` 回车，查看一次采样，例如
   `X=-3 Y=2 Z=61 seq=18`。XYZ 是带符号原始格数，每格约 16 mg。平放时 X、Y 应接近零，
   Z 绝对值约 62。序号从 63 回到 0。`waiting` 表示还在启动，`fault` 表示初始化或采样失败，
   硬件会自动重试。若持续报错，先核对板卡和四根 ACL 引脚。
2. 依次压低左、右、上、下四边，每次执行一次 `tilt`。当前预计依次以 Y 正、Y 负、X 负、
   X 正为主。首次上板请记录实际读数。若方向不符，在
   [scene.c](../software/graphics/scene.c) 的 `tilt_direction` 中统一调整轴与符号。
3. 输入 `world Hello World!`，沙字初始暂停。压低左边，顶栏 A 应变金色，沙字仍原地不动。
   按空格释放，观察沙粒向左散落，再压低下边，检查是否向下转。依次试四边。
   明显倾斜后目标为 100 ms 内转向，平放 30 秒不误转，沿对角线轻晃不反复跳动。
4. 按 D 后向左倾斜，方向应锁定向右。按 T 恢复跟随，方向转为左。暂停时也能预览。
   `T:Tilt` 青色表示跟随，暗灰表示键盘接管，浅灰表示等待，橙色表示故障。
   故障时保留方向，仍可按 WASD。传感器恢复后不会抢走键盘控制权。

每次进入世界默认启用倾斜，初始向下。平放或两轴接近时保持上次方向。
较强轴至少 16 格，且比另一轴强至少 6 格，连续两次读到不同序号的同向样本才转向。
这组阈值、板卡轴向和响应时间待实板验证。

### 图形和终端回归

图形模式下按键直接生效，无需再按回车。测试初始向下的场景时请把板放平。

| 操作 | 预期结果 |
| --- | --- |
| 输入 `world Hello World!` 回车 | 金色沙粒组成两行放大文字，初始暂停。点按空格开始下落，沙粒被平台分流。再按空格暂停 |
| 在世界中按 2 | 水流沿台阶下落，汇入右侧低处 |
| 按 3 或从终端输入 `world` | 沙水混合场景自动运行。观察沙粒从缺口落入水中并沉底 |
| 点按 W、A、S、D | 重力依次向上、左、下、右，边界不穿透，岩石和提示栏始终固定。暂停时可先选方向再按空格 |
| 按 R、1、Q | R 重建当前场景并恢复向下重力，1 恢复暂停的沙字场景。两者都保留控制模式。Q 返回终端 |
| 输入 `demo` 回车 | 落日、远山、松树、湖面和左下角 GENESIS。云和倒影持续移动，无明显撕裂 |
| 在湖景中点按空格，再点按一次 | 终端文字叠加到湖景上，再恢复全屏湖景。按 Q 返回提示符 |
| 输入 `create` 回车 | 星空中央显示金色 `Hello World!`。按 Q 返回 |
| 输入 `create Genesis`，再试超过 17 个字符的文字 | 显示输入内容。短文字放大两倍，长文字用原尺寸，每 32 个字符换行。按任意可打印键退出 |
| 湖景或沙水场景中按 CPU RESET | 恢复 Phase 6 终端，无图形残留，传感器重新初始化 |
| 在空提示符按退格，再输入 `hellx`、退格、`o`、回车 | 提示符保留，下一行显示 `Hello World!` |
| 空行按主键盘回车，再用小键盘回车提交 `fib 12` | 空行换出一个新提示符，命令输出 144 |
| 隔一秒执行两次 `time` | 显示复位后经过的毫秒数，差值约为输入间隔。32 位计数约 49.7 天回绕 |
| 输入 `fib 0`、`fib 12`、`fib 47` | 分别显示 0、144、2971215073 |
| 输入 `fib 48`、`fib -1` 或 `fib` | 提示范围 0..47，避免无符号 32 位溢出 |
| 输入 `oops` | 显示 `Unknown Command` |
| 执行 `echo` 加一段超过首行宽度的文本，再跨行退格 | 自动换行，能退回前一行，不能删除提示符 |
| 连续回车超过 32 行，然后执行 `clear`、`help` | 滚屏和清屏后首行提示符均为普通命令行颜色，帮助列出命令 |
| 执行 `game` | 在 1..32 中寻找种子，根据 Higher 和 Lower 提示在六次内猜中，或用 `quit` 返回 |
| 再次按 CPU RESET | 恢复开机画面、光标、队列和计时器 |

## 测试边界与持续集成

- `sim/tb_units.v` 单独检查 RAM 字节写使能、符号扩展、错误奇偶校验、半帧超时恢复、12.5 kHz 回车和退格、小键盘回车、左右 Shift、Caps Lock 和 FIFO 满载回绕。
- `sim/tb_gpu.v` 检查矩形裁剪、直线、透明字模、调色板、像素放大、交换时机和天空色带。用岩石覆盖半条生成线，在 320 × 240 显存执行降雨与播种，检查前台保护、后台物质和周期预算。
- `sim/tb_physics.v` 穷举 2,048 组沙水局部组合，检查水面扩散、障碍物阻挡和纯沙场景跳过水流更新。在 16 × 12 网格上连续更新 1,000 步，检查每轮扫描每格只写一次、岩石不动及全部颜色计数守恒。另测种子下沉、耗水、发芽、受阻、弯曲和开花，以及 400 步的干沙播种、降雨与生长。
- `sim/tb_adxl362.v` 通过引脚模型核对 SPI 边沿、命令、等待、三轴整组发布、序号回绕、错误 ID、停更、配置异常、重试及传输中复位。
- `sim/tb_top.v` 运行完整固件。与单元测试共享 `sim/ps2_tasks.vh` 和 `sim/adxl362_model.vh`。终端按预期光标位置推进，超时会显示 PC、当前光标和目标位置。修改提示符或命令输出行数时同步更新断言。
- 普通代码推送运行 Linux CI。拉取请求、标签推送和手动触发增加 Windows CI。仅修改 Markdown 的普通推送和拉取请求跳过仿真。

## 验证边界

Windows Vivado 2020.2 XSim 与 WSL Ubuntu Icarus Verilog 12 共用
`sim/tb_top.v`，成功标志为 `GENESIS PASS`。测试台发出加速的 PS/2 帧，
检查 C 程序写入的字符、VGA 字模采样、消隐、计时器、按键缓存、滚屏、小游戏和热复位。
图形回归通过键盘发送 `create g`、`demo`、`world` 和 `genesis g`，从 VGA 输出检查文字放大、湖景、图层切换、沙粒位移、开场图案及 Garden 沙字。整机仿真跳过片头并手动接管，检查暂停预设、一次性播种、持续降雨、切景复位和退出。自动演示的完整节奏仍需实板目测。
倾斜回归缩短外设等待时间，保留 SPI 位时钟、CPU 和 VGA 时序。模型注入三轴读数，
检查 `tilt` 输出、方向阈值、重复样本、暂停预览、四向 STEP、手动接管、故障恢复和切景。

`--pins` 从当前源码独立生成布线后网表，无需先执行 `build`，也不读取已有的比特流。建议在阶段验收时运行。`sim/tb_pins.v` 从 PS/2 引脚发送带松键码的编辑序列，根据行场同步从 VGA 引脚核对前六行的文字像素。通过标志为 `GENESIS PINS PASS`。这是布线后网表功能仿真，不包含板外信号延迟。

两个 XSim 入口都在全新的临时目录中运行。`xelab --incr` 将编译对象保留到仿真结束，
避免 Windows 上生成模型后立即删除仍被占用的文件。不同运行之间不共享编译结果。

### Phase 6 本机记录

WSL Icarus 单元测试和整机回归、Windows Vivado 2020.2 XSim RTL 整机回归均已通过。
布线后网表功能仿真通过，PS/2 编辑输入、Phase 6 启动文字、`hello` 回显与输出共六行 VGA 像素匹配。
WSL GCC 编译的固件占 11,132 / 16,384 字节 ROM。全分辨率 GPU 单测中，冷启动首次
降雨与播种的 STEP 用时 336,680 个时钟周期，生成 14 粒种子和 4 滴雨。该用例将生成线遮住一半。
Windows Vivado 2020.2 综合使用 84 个 RAMB36、1 个 RAMB18 和 3 个 DSP48E1。
布局布线后最差建立、保持余量分别为 +3.298 ns 和 +0.053 ns，已生成比特流。
DRC 有四条显存地址 DSP 流水线建议（DPIP-1、DPOP-1、DPOP-2），无错误。
时序只覆盖已约束的内部路径。尚未记录 Phase 6 实板演示、外部信号质量或倾斜方向验收结果。

### 历史记录

Phase 4 首版固件在本机 WSL 工具链下使用 8,672 / 16,384 字节 ROM。
WSL Icarus 单元与整机测试、Windows Vivado 2020.2 XSim 整机测试均通过。
单独用未加速的外设等待参数仿真，模型下首样本约在 66 ms 发布，停更约 100 ms 后报错，
恢复供数后可自动重连。另用 RTL 预跑了 `tb_pins`，前六行像素通过。
Phase 4 的布局布线、时序、布线后引脚仿真和实板结果待验证。

Phase 2 首版固件使用 5,860 / 16,384 字节 ROM。综合使用 84 个 RAMB36 和 1 个 RAMB18，
两块显存各用 24 个 RAMB36。Windows Vivado 2020.2 完成布局布线，
最差建立和保持余量分别为 +3.388 ns 和 +0.055 ns。生成比特流时 DPOP-1 和 DPOP-2
建议给显存写地址计算增加 DSP 流水级，该版本 25 MHz 时序已通过。
时序报告针对已约束路径，未建模外部 I/O 延迟。实板效果、原生 Windows GCC/Icarus、
Linux Vivado 与远程 CI 仍需分别验证。
