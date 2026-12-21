"""Regenerate the checked-in smoke ROM with GNU RISC-V binutils."""
import argparse
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--prefix", default="riscv64-unknown-elf-")
parser.add_argument("--check", action="store_true", help="verify without updating boot.hex")
args = parser.parse_args()
work = root / "build" / "boot"
work.mkdir(parents=True, exist_ok=True)
boot = root / "software" / "boot"


def run(tool, *argv):
    subprocess.run([args.prefix + tool, *argv], cwd=work, check=True)


run("as", "-march=rv32i", "-mabi=ilp32", "-o", "boot.o", boot / "boot.S")
run("ld", "-m", "elf32lriscv", "-Ttext=0", "-o", "boot.elf", "boot.o")
run("objcopy", "-O", "binary", "-j", ".text", "boot.elf", "boot.bin")
data = (work / "boot.bin").read_bytes()
if not data or len(data) > 1024 or len(data) % 4:
    raise SystemExit("Expected at most 256 complete RV32I instructions")
rom = data.ljust(1024, b"\0")
image = "".join(rom[i:i+4][::-1].hex() + "\n" for i in range(0, len(rom), 4))
target = boot / "boot.hex"
if args.check:
    if target.read_text(encoding="ascii") != image:
        raise SystemExit("boot.hex differs from boot.S")
else:
    target.write_bytes(image.encode("ascii"))
print(f"ROM verified: {len(data) // 4} instructions")
