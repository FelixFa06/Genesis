"""Run the same board smoke test with Icarus Verilog on Windows and Linux."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
out = root / "build" / "icarus"
out.mkdir(parents=True, exist_ok=True)
files = (root / "rtl" / "files.f").read_text(encoding="utf-8").splitlines()
sources = [root / name.strip() for name in files if name.strip()]
for name in ("scancode.txt", "shift_ascii.txt", "vga_font.txt"):
    shutil.copyfile(root / "assets" / name, out / name)
shutil.copyfile(root / "software" / "boot" / "boot.hex", out / "boot.hex")

options = []
if os.environ.get("IVERILOG_ROOT"):
    options += ["-B", os.environ["IVERILOG_ROOT"]]
try:
    subprocess.run(["iverilog", *options, "-g2012", "-s", "tb_top", "-o", "smoke.vvp",
                    *sources, root / "sim" / "tb_top.v"], cwd=out, check=True)
    result = subprocess.run(["vvp", "smoke.vvp"], cwd=out, check=True,
                            stdout=subprocess.PIPE, text=True, timeout=60)
except FileNotFoundError as exc:
    sys.exit(f"Missing {exc.filename}. Install Icarus Verilog and add its bin directory to PATH.")
print(result.stdout, end="")
if "GENESIS PASS" not in result.stdout.splitlines():
    sys.exit("Smoke test failed")
