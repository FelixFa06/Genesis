"""Build Genesis from source, or run isolated RTL tests without firmware."""
import argparse
import os
import shutil
import subprocess
import sys

import rom

ROOT = rom.ROOT
LOCAL = ROOT / "build" / "linux-tools" / "usr"


def icarus(unit):
    bench = "tb_units" if unit else "tb_top"
    out = ROOT / "build" / ("unit" if unit else "icarus")
    out.mkdir(parents=True, exist_ok=True)
    # One RTL manifest. Only the selected top and its dependencies are elaborated.
    sources = (ROOT / "rtl/files.f").read_text(encoding="utf-8").splitlines()
    if not unit:
        shutil.copyfile(rom.IMAGE, out / "boot.hex")
    for asset in (ROOT / "assets").glob("*.txt"):
        shutil.copyfile(asset, out / asset.name)

    # WSL can use an extracted Ubuntu package without a system install.
    options = []
    if (sys.platform.startswith("linux") and not shutil.which("iverilog")
            and (LOCAL / "bin/iverilog").is_file()):
        os.environ["PATH"] = str(LOCAL / "bin") + os.pathsep + os.environ.get("PATH", "")
        ivl = next((LOCAL / "lib").glob("*/ivl/ivl"), None)
        if ivl:
            os.environ.setdefault("IVERILOG_ROOT", str(ivl.parent))
    if os.getenv("IVERILOG_ROOT"):
        options = ["-B", os.environ["IVERILOG_ROOT"]]
    rtl = [ROOT / line.strip() for line in sources if line.strip()]
    subprocess.run(["iverilog", *options, "-g2012", "-I", ROOT / "sim", "-s", bench,
                    "-o", "test.vvp", *rtl, ROOT / "sim" / (bench + ".v")],
                   cwd=out, check=True)
    result = subprocess.run(["vvp", "test.vvp"], cwd=out, check=True,
                            stdout=subprocess.PIPE, text=True, timeout=180)
    print(result.stdout, end="")
    if "GENESIS PASS" not in result.stdout.splitlines():
        sys.exit(f"{bench} failed")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=("unit", "firmware", "sim", "xsim", "synth", "build"))
    parser.add_argument("--vivado", default=os.getenv("GENESIS_VIVADO", "vivado"))
    parser.add_argument("--prefix", default=os.getenv("CROSS_COMPILE"),
                        help="GNU toolchain prefix including the trailing dash")
    args = parser.parse_args(argv)
    target = args.target
    vivado = target in ("xsim", "synth", "build")
    launcher = shutil.which(args.vivado) if vivado else None
    if vivado and not launcher:
        sys.exit("Vivado not found. Use --vivado or set GENESIS_VIVADO.")

    # Delegate only the Linux part. Vivado stays on the Windows host.
    distro = os.getenv("GENESIS_WSL")
    use_local = not args.prefix and (LOCAL / "bin/riscv64-unknown-elf-gcc").is_file()
    if os.name == "nt" and (distro or use_local):
        options = ["--prefix", args.prefix] if args.prefix else []
        subprocess.run(["wsl.exe", "-d", distro or "Ubuntu", "--", "python3",
                        "scripts/build.py", "firmware" if vivado else target, *options],
                       cwd=ROOT, check=True)
        if not vivado:
            return
    elif target != "unit":
        rom.build(args.prefix)

    if target in ("unit", "sim"):
        icarus(target == "unit")
    elif vivado:
        action = "sim" if target == "xsim" else target
        subprocess.run([launcher, "-mode", "batch", "-nojournal", "-nolog",
                        "-source", "scripts/genesis.tcl", "-tclargs", action, rom.IMAGE],
                       cwd=ROOT, check=True)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except (OSError, subprocess.TimeoutExpired) as error:
        sys.exit(str(error))
