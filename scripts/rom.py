"""Compile the RV32I firmware into the current build's scratch directory."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / "build/linux-tools/usr"
SIZE = 64 * 1024


def wsl():
    distro = os.getenv("GENESIS_WSL")
    local = not os.getenv("CROSS_COMPILE") and (LOCAL / "bin/riscv64-unknown-elf-gcc").is_file()
    if os.name == "nt" and (distro or local):
        return ["wsl.exe", "-d", distro or "Ubuntu", "--", "python3"]
    return []


def build(work, prefix=None):
    prefix = prefix or os.getenv("CROSS_COMPILE")
    worker = wsl()
    if worker:
        subprocess.run([*worker, "scripts/rom.py", work.relative_to(ROOT).as_posix(),
                        *([prefix] if prefix else [])], cwd=ROOT, check=True)
        return
    candidates = ["riscv64-unknown-elf-", "riscv32-unknown-elf-", "riscv-none-elf-"]
    if sys.platform.startswith("linux"):
        candidates.insert(0, str(LOCAL / "bin/riscv64-unknown-elf-"))
    prefix = prefix or next((p for p in candidates if shutil.which(p + "gcc")), None)
    if not prefix:
        sys.exit("Install bare-metal RISC-V GCC and binutils or set CROSS_COMPILE.")
    if os.path.dirname(prefix):
        prefix = os.path.abspath(prefix)

    source = ROOT / "software"
    subprocess.run([
        prefix + "gcc", "-march=rv32i", "-mabi=ilp32", "-mstrict-align", "-mno-relax",
        "-msmall-data-limit=0", "-std=c11", "-Os", "-flto", "-ffreestanding", "-fno-builtin",
        "-fno-stack-protector", "-fno-pic", "-ffunction-sections", "-fdata-sections",
        "-Wall", "-Wextra", "-Werror", "-nostdlib", "-nostartfiles",
        "-I", source / "include", "-T", source / "boot/link.ld",
        "-Wl,--gc-sections,--no-relax,--build-id=none",
        source / "boot/boot.S", *sorted(source.rglob("*.c")), "-lgcc", "-o", "genesis.elf"
    ], cwd=work, check=True)
    subprocess.run([prefix + "objcopy", "-O", "binary", "genesis.elf", "genesis.bin"],
                   cwd=work, check=True)
    data = (work / "genesis.bin").read_bytes()
    if not 0 < len(data) <= SIZE:
        sys.exit(f"Invalid ROM size: {len(data)}")
    padded = data.ljust(SIZE, b"\0")
    image = "".join(padded[i:i+4][::-1].hex() + "\n" for i in range(0, SIZE, 4))
    (work / "boot.hex").write_bytes(image.encode("ascii"))
    print(f"Genesis RV32I ROM: {len(data)} / {SIZE} bytes")


if __name__ == "__main__":  # Windows-to-WSL worker
    if len(sys.argv) not in (2, 3) or not Path(sys.argv[1]).match("build/.work-*"):
        sys.exit("Use scripts/build.py build.")
    build(ROOT / sys.argv[1], *sys.argv[2:])
