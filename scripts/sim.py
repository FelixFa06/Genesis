"""Developer tests. Run all Icarus benches by default."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

import build
import rom


def icarus(work, unit_only):
    options = []
    if sys.platform.startswith("linux") and not shutil.which("iverilog"):
        os.environ["PATH"] = str(rom.LOCAL / "bin") + os.pathsep + os.getenv("PATH", "")
        ivl = next((rom.LOCAL / "lib").glob("*/ivl/ivl"), None)
        if ivl:
            os.environ.setdefault("IVERILOG_ROOT", str(ivl.parent))
    if os.getenv("IVERILOG_ROOT"):
        options = ["-B", os.environ["IVERILOG_ROOT"]]
    for asset in (rom.ROOT / "assets").glob("*.txt"):
        shutil.copyfile(asset, work / asset.name)
    for bench in ("tb_garden", "tb_units", "tb_gpu", "tb_physics", "tb_adxl362", "tb_top"):
        if bench == "tb_top":
            if unit_only:
                break
            rom.build(work)
        subprocess.run(["iverilog", *options, "-g2012", "-I", "sim", "-s", bench,
                        "-o", work / "test.vvp", "-f", "rtl/files.f", f"sim/{bench}.v"],
                       cwd=rom.ROOT, check=True)
        # The firmware bench drives full VGA frames through the garden scenarios.
        # Simulating dozens of frames takes several minutes on slower hosts.
        result = subprocess.run(["vvp", "test.vvp"], cwd=work, text=True, stdout=subprocess.PIPE,
                                timeout=1800 if bench == "tb_top" else 180)
        print(result.stdout, end="")  # Keep the failing SPI transaction or assertion visible.
        if result.returncode or "GENESIS PASS" not in result.stdout.splitlines():
            sys.exit(f"{bench} failed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--unit", action="store_true", help="only Icarus unit tests (no GCC)")
    group.add_argument("--xsim", dest="vivado", action="store_const", const="xsim",
                       help="run the RTL system test in Vivado")
    group.add_argument("--pins", dest="vivado", action="store_const", const="pins",
                       help="implement the design and simulate the routed pins in Vivado")
    args = parser.parse_args()
    if not args.vivado and rom.wsl():
        sys.exit(subprocess.call([*rom.wsl(), "scripts/sim.py", *sys.argv[1:]], cwd=rom.ROOT))
    with build.workspace() as tmp:
        if args.vivado:
            build.vivado(args.vivado, Path(tmp))
        else:
            icarus(Path(tmp), args.unit)
