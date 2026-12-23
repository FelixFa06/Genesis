# Genesis · 创世纪

## 项目与方向

这是一个独立的 Nexys A7-100T 开源展示项目，起源于南京大学 DLCO Lab12，单人开发。用户主要用中文交流，希望自己能读懂并解释软硬件实现。延续现有工程，不依赖旧实验目录。先看 `git status -sb` 和近期提交，按任务阅读相关文件。

核心叙事是从 Hello World! 到创造世界。用户输入的文字将成为物质，倾斜开发板改变重力，降雨后种子发芽。采用精致的像素艺术风格。特色开发精力约七成用于 GPU 与物理，三成用于生命系统，优先做出完整、稳定的演示。

- **Phase 0–1** 已有五级流水线 RV32I、C 裸机终端、键盘、VGA、定时器和找种子小游戏。保留 `hello`、`time`、`fib n`、未知命令、回显、换行、退格、滚屏。实板验收状态以真实记录为准。
- **Phase 1.5** 已整理键盘和测试，统一构建入口。
- **Phase 2** 已实现 MMIO 二维 GPU，320×240 的 8 位索引双缓冲世界层放大两倍，叠加 640×480 原生文字。保留 `demo` 动态湖景与 `create [text]` 金色字形。实板验收见[开发指南](docs/development.zh-CN.md)。
- **Phase 3** `world [text]` 使用 GPU 的 STEP 命令和交错 2×2 分块更新沙水，WASD 控制重力。保持物质守恒、岩石固定和前后台显存隔离。
- **Phase 4–5** 探索 ADXL362 倾斜控制和简单植物生态，最后打磨创世纪开场。DDR、复杂总线和完整操作系统尚未列入必需范围。

## 设计约定

- 保持简单，按真实需求抽象。模块有清晰职责即可，避免为拆分而增加层级。无关代码保持原样。
- `rtl/top.v` 管板级引脚、时钟和复位，`rtl/soc/genesis_soc.v` 连接 CPU、内存和外设。新外设自己管理寄存器和状态。沿用简单 MMIO，保护已验证的 CPU 与半周期访存时序。
- 25 MHz SoC，64 KiB 双端口 ROM，128 KiB RAM 起于 `0x80000000`。修改地址或协议时同步检查 `software/include/board.h`、链接脚本、RTL、测试及 [架构文档](docs/architecture.md)。
- 固件目标 RV32I/ILP32。C 负责终端和应用策略，硬件负责实时 I/O 和批量运算。新增可综合文件加入 `rtl/files.f`，测试留在 `sim/`。
- Windows 和 Linux 共用 Python 标准库与 Vivado Tcl。路径相对仓库根目录，注意大小写，避免将个人安装路径写入脚本。构建产物不提交。`build/linux-tools/` 可能含本地工具链，清理时保留它。
- 英文 [README](README.md) 与[中文版](README.zh-CN.md) 共用图片。变更功能、按键、构建或测试步骤时，在同一提交中同步两版 README 和相关的[英文](docs/development.md)、[中文](docs/development.zh-CN.md)开发指南，检查相对链接和锚点。
- 第三方材料按[项目来源](docs/origins.md)记录许可。课程提供的代码、键盘表和字模的再分发许可仍待核实。

## Git 提交规范

- 采用 Conventional Commits，标题写成 `type(scope): summary`。用简短的英文祈使句说明改动，末尾不加句号。例如 `fix(vga): restore prompt color after clear`。
- 按实际目的选择 `feat`、`fix`、`refactor`、`test`、`build`、`ci` 或 `docs` 等类型。范围使用模块名，跨模块时可省略。破坏兼容性的变更用 `!` 标记，并在 `BREAKING CHANGE:` 页脚说明迁移方式。
- 每次提交聚焦一个目的，相关测试和文档一起提交。提交前检查暂存差异和 `git diff --cached --check`，避免混入无关改动或生成文件。

## 开发和验证

从仓库根目录运行 `python3 scripts/build.py build|prog|clean`。唯一上板文件为 `build/genesis.bit`。`prog` 会通过 JTAG 配置实板。开发测试独立使用 `python3 scripts/sim.py`，Windows 和 Linux 用法见 [中文指南](docs/development.zh-CN.md)。

| 变化 | 默认验证 |
| --- | --- |
| 文档、注释 | 检查差异和链接 |
| 独立 RTL | 优先 `scripts/sim.py --unit` 或相关模块测试，避免启动整个 SoC |
| C、MMIO、集成行为 | `scripts/sim.py` 或 `scripts/sim.py --xsim` |
| 大型架构变化、阶段里程碑 | 双平台回归，按需用 `scripts/sim.py --pins` 检查布线后引脚功能，准备上板时用 `build` 检查时序并生成比特流 |

`--unit` 无需 GCC。系统仿真和 `build` 自动重编固件，编译失败须停止。测试优先等待可观察事件并设置超时。日常修改不重复跑双平台和布局布线。报告关键结果、未测范围和必要的取舍，区分仿真、实现与实板验证。避免大段日志、重复复述计划或无关扩展。
