"""Compile the freestanding RV32I firmware with GNU tools."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "build" / "firmware"
IMAGE = WORK / "boot.hex"
SIZE = 16 * 1024


def build(prefix=None, check=False):
    local = ROOT / "build" / "linux-tools" / "usr" / "bin"
    candidates = ["riscv64-unknown-elf-", "riscv32-unknown-elf-", "riscv-none-elf-"]
    if sys.platform.startswith("linux"):
        candidates.insert(0, str(local / "riscv64-unknown-elf-"))
    prefix = prefix or next((p for p in candidates if shutil.which(p + "gcc")), None)
    if not prefix:
        sys.exit("Install bare-metal RISC-V GCC and binutils or specify --prefix.")
    if os.path.dirname(prefix):
        prefix = os.path.abspath(prefix)

    WORK.mkdir(parents=True, exist_ok=True)

    def run(tool, *argv, **kwargs):
        subprocess.run([prefix + tool, *argv], cwd=WORK, check=True, **kwargs)

    source = ROOT / "software"
    c_files = sorted(source.rglob("*.c"))
    run("gcc", "-march=rv32i", "-mabi=ilp32", "-mstrict-align", "-mno-relax",
        "-msmall-data-limit=0", "-std=c11", "-Os", "-ffreestanding", "-fno-builtin",
        "-fno-stack-protector", "-fno-pic", "-ffunction-sections", "-fdata-sections",
        "-Wall", "-Wextra", "-Werror", "-nostdlib", "-nostartfiles",
        "-I", source / "include", "-T", source / "boot" / "link.ld",
        "-Wl,--gc-sections,--no-relax,--build-id=none,-Map=genesis.map",
        source / "boot" / "boot.S", *c_files, "-lgcc", "-o", "genesis.elf")
    run("size", "genesis.elf")
    with (WORK / "genesis.lst").open("wb") as listing:
        run("objdump", "-d", "-M", "no-aliases", "genesis.elf", stdout=listing)
    run("objcopy", "-O", "binary", "genesis.elf", "genesis.bin")
    data = (WORK / "genesis.bin").read_bytes()
    if not 0 < len(data) <= SIZE:
        sys.exit(f"Invalid ROM size: {len(data)}")
    padded = data.ljust(SIZE, b"\0")
    image = "".join(padded[i:i+4][::-1].hex() + "\n" for i in range(0, SIZE, 4))
    if check:
        if not IMAGE.is_file():
            sys.exit("No build/firmware/boot.hex yet. Run scripts/build.py firmware first.")
        if IMAGE.read_text(encoding="ascii") != image:
            sys.exit("ROM differs. Check toolchain version or rebuild with scripts/rom.py.")
    else:
        temp = IMAGE.with_suffix(".hex.tmp")
        temp.write_bytes(image.encode("ascii"))
        temp.replace(IMAGE)
    print(f"Genesis RV32I ROM: {len(data)} / {SIZE} bytes ({IMAGE.relative_to(ROOT)})")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prefix", default=os.getenv("CROSS_COMPILE"),
                        help="GNU prefix including the final dash")
    parser.add_argument("--check", action="store_true",
                        help="compare with the generated ROM instead of updating it")
    args = parser.parse_args()
    try:
        build(args.prefix, args.check)
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except OSError as error:
        sys.exit(str(error))
