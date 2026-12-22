"""Developer tests. Run all Icarus benches by default."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil
import subprocess
import sys
from threading import Lock, Timer
from time import perf_counter

import build
import rom

UNITS = ("tb_garden", "tb_units", "tb_rom", "tb_gpu", "tb_physics", "tb_adxl362")
BENCHES = (*UNITS, "tb_top")
OUTPUT = Lock()


def report(message):
    with OUTPUT:
        print(message, flush=True)


def run_bench(bench, work, options, quick):
    start = perf_counter()
    report(f"[{bench}] START")
    try:
        for asset in (rom.ROOT / "assets").glob("*.txt"):
            shutil.copyfile(asset, work / asset.name)
        if bench == "tb_rom":
            shutil.copyfile(rom.ROOT / "sim/rom.hex", work / "boot.hex")
        subprocess.run(["iverilog", *options, "-g2012", "-I", "sim", "-s", bench,
                        "-o", work / "test.vvp", "-f", "rtl/files.f", f"sim/{bench}.v"],
                       cwd=rom.ROOT, check=True)
        # Stream milestones even when the parent process redirects stdout.
        command = ["vvp", "-i", "test.vvp"]
        if quick:
            command.append("+quick")
        timeout = 1800 if bench == "tb_top" else 180
        with subprocess.Popen(command, cwd=work, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT) as proc:
            timer = Timer(timeout, proc.kill)
            timer.start()
            passed = False
            try:
                for line in proc.stdout:
                    report(f"[{bench}] {line.rstrip()}")
                    passed |= line.rstrip() == "GENESIS PASS"
                code = proc.wait()
                timed_out = timer.finished.is_set()
            finally:
                timer.cancel()
            if timed_out:
                raise RuntimeError(f"timeout after {timeout}s")
            if code or not passed:
                raise RuntimeError(f"exit {code}, GENESIS PASS={passed}")
    except (OSError, subprocess.CalledProcessError, RuntimeError) as error:
        report(f"[{bench}] FAIL ({perf_counter() - start:.2f}s) {error}")
        return False
    report(f"[{bench}] PASS ({perf_counter() - start:.2f}s)")
    return True


def icarus(work, args):
    options = []
    if sys.platform.startswith("linux") and not shutil.which("iverilog"):
        os.environ["PATH"] = str(rom.LOCAL / "bin") + os.pathsep + os.getenv("PATH", "")
        ivl = next((rom.LOCAL / "lib").glob("*/ivl/ivl"), None)
        if ivl:
            os.environ.setdefault("IVERILOG_ROOT", str(ivl.parent))
    if os.getenv("IVERILOG_ROOT"):
        options = ["-B", os.environ["IVERILOG_ROOT"]]
    benches = list(dict.fromkeys(args.bench or (UNITS if args.unit else BENCHES)))
    for bench in benches:
        (work / bench).mkdir()
    if "tb_top" in benches:
        # Fail before scheduling any test if the firmware cannot be rebuilt.
        start = perf_counter()
        report("[firmware] START")
        rom.build(work / "tb_top")
        report(f"[firmware] PASS ({perf_counter() - start:.2f}s)")
        if args.jobs > 1:
            benches.remove("tb_top")
            benches.insert(0, "tb_top")
    report(f"Icarus {'quick' if args.quick else 'full'}: {len(benches)} benches, "
           f"{min(len(benches), args.jobs)} workers")
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        tasks = [pool.submit(run_bench, name, work / name, options, args.quick)
                 for name in benches]
        failed = [name for name, task in zip(benches, tasks) if not task.result()]
    if failed:
        sys.exit("Failed: " + ", ".join(failed))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--unit", action="store_true", help="only Icarus unit tests (no GCC)")
    group.add_argument("--xsim", dest="vivado", action="store_const", const="xsim",
                       help="run the RTL system test in Vivado")
    group.add_argument("--pins", dest="vivado", action="store_const", const="pins",
                       help="implement the design and simulate the routed pins in Vivado")
    parser.add_argument("--bench", action="extend", nargs="+", choices=BENCHES,
                        help="select one or more Icarus benches")
    parser.add_argument("--jobs", type=int, default=1, help="parallel Icarus workers (default 1)")
    parser.add_argument("--quick", action="store_true", help="short Icarus smoke tests")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    if args.unit and "tb_top" in (args.bench or []):
        parser.error("--unit excludes tb_top")
    if args.vivado and (args.bench or args.quick or args.jobs != 1):
        parser.error("--bench, --quick and parallel jobs are Icarus-only")
    if not args.vivado and rom.wsl():
        sys.exit(subprocess.call([*rom.wsl(), "scripts/sim.py", *sys.argv[1:]], cwd=rom.ROOT))
    start = perf_counter()
    passed = False
    try:
        with build.workspace() as tmp:
            if args.vivado:
                report(f"[{args.vivado}] START")
                build.vivado(args.vivado, Path(tmp))
            else:
                icarus(Path(tmp), args)
        passed = True
    finally:
        report(f"{args.vivado or 'Icarus'} {'PASS' if passed else 'FAIL'} total "
               f"{perf_counter() - start:.2f}s")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except OSError as error:
        sys.exit(str(error))
