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
    for bench in ("tb_units", "tb_gpu", "tb_physics", "tb_top"):
        if bench == "tb_top":
            if unit_only:
                break
            rom.build(work)
        subprocess.run(["iverilog", *options, "-g2012", "-I", "sim", "-s", bench,
                        "-o", work / "test.vvp", "-f", "rtl/files.f", f"sim/{bench}.v"],
                       cwd=rom.ROOT, check=True)
        output = subprocess.check_output(["vvp", "test.vvp"], cwd=work, text=True, timeout=180)
        print(output, end="")
        if "GENESIS PASS" not in output.splitlines():
            sys.exit(f"{bench} failed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--unit", action="store_true", help="only Icarus unit tests (no GCC)")
    group.add_argument("--xsim", action="store_true", help="run the RTL system test in Vivado")
    args = parser.parse_args()
    if not args.xsim and rom.wsl():
        sys.exit(subprocess.call([*rom.wsl(), "scripts/sim.py", *sys.argv[1:]], cwd=rom.ROOT))
    with build.workspace() as tmp:
        if args.xsim:
            build.vivado("xsim", Path(tmp))
        else:
            icarus(Path(tmp), args.unit)
