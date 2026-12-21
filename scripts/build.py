"""Genesis build entry point. All actions compile the current firmware."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
LOCAL_BIN = ROOT / "build" / "linux-tools" / "usr" / "bin"


def run(*command, **kwargs):
    subprocess.run(command, cwd=ROOT, check=True, **kwargs)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=("firmware", "sim", "xsim", "synth", "build"),
                        help="sim uses Icarus, xsim/synth/build use Vivado")
    parser.add_argument("--vivado", default=os.environ.get("GENESIS_VIVADO", "vivado"),
                        help="Vivado launcher, e.g. the full path to vivado.bat")
    parser.add_argument("--prefix", help="GNU toolchain prefix, including trailing dash")
    args = parser.parse_args(argv)
    if args.prefix:
        os.environ["CROSS_COMPILE"] = args.prefix

    if args.target in ("firmware", "sim"):
        # In this setup WSL owns GCC and Icarus, while Vivado runs on Windows.
        # An explicit native compiler prefix takes precedence over local WSL tools.
        local_wsl = (os.name == "nt" and not os.getenv("CROSS_COMPILE")
                     and (LOCAL_BIN / "riscv64-unknown-elf-gcc").is_file())
        distro = os.getenv("GENESIS_WSL")
        if os.name == "nt" and (distro or local_wsl):
            prefix = os.getenv("CROSS_COMPILE")
            options = ["--prefix", prefix] if prefix else []
            run("wsl.exe", "-d", distro or "Ubuntu", "--", "python3",
                "scripts/build.py", args.target, *options)
            return
        run(sys.executable, "-E", "scripts/rom.py")
        if args.target == "sim":
            from sim import simulate
            simulate()
        return

    vivado = shutil.which(args.vivado)
    if not vivado:
        sys.exit("Vivado not found. Use --vivado or set GENESIS_VIVADO.")
    # The Tcl entry point always builds firmware before loading RTL, even
    # when launched by hand. Give it the same Python as this process.
    action = "sim" if args.target == "xsim" else args.target
    env = dict(os.environ, GENESIS_PYTHON=sys.executable)
    run(vivado, "-mode", "batch", "-nojournal", "-nolog", "-source",
        "scripts/genesis.tcl", "-tclargs", action, env=env)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except OSError as error:
        sys.exit(str(error))
