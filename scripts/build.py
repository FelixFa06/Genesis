"""Genesis for Nexys A7-100T. Build one bitstream, program it over JTAG, or clean."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import rom

ROOT = rom.ROOT
OUT = ROOT / "build"
BIT = OUT / "genesis.bit"
LEGACY_DIRS = {"boot", "build", "firmware", "fpga", "icarus", "pins", "sim", "synth", "unit"}
FRAME_CAPTURES = {"demo.png", "words.png", "mix.png", "sand.png", "water.png"}
OUTPUT_SUFFIXES = {".log", ".jou", ".wdb", ".vcd", ".vvp", ".bit"}


def vivado_path():
    name = os.getenv("GENESIS_VIVADO")
    path = shutil.which(name or "vivado")
    if not path and not name and os.name == "nt":
        # Vivado's Windows installer does not normally add itself to PATH.
        import winreg
        key = r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, key) as apps:
            for i in range(winreg.QueryInfoKey(apps)[0]):
                entry = winreg.EnumKey(apps, i)
                if entry.startswith("Xilinx_Vivado"):
                    with winreg.OpenKey(apps, entry) as app:
                        base = winreg.QueryValueEx(app, "InstallLocation")[0]
                        version = winreg.QueryValueEx(app, "DisplayVersion")[0]
                    exe = Path(base) / "Vivado" / version / "bin/vivado.bat"
                    if exe.is_file():
                        return exe
    if not path:
        sys.exit("Vivado not found. Set GENESIS_VIVADO to the Vivado launcher.")
    return Path(path).resolve()


def workspace():
    if OUT.resolve() != OUT:
        sys.exit("Refusing a redirected build directory.")
    OUT.mkdir(exist_ok=True)
    return tempfile.TemporaryDirectory(dir=OUT, prefix=".work-")


def vivado(action, work):
    launcher = vivado_path()
    if action != "prog":
        rom.build(work)
        for asset in (ROOT / "assets").glob("*.txt"):
            shutil.copyfile(asset, work / asset.name)
    subprocess.run([launcher, "-mode", "batch", "-nojournal", "-nolog",
                    "-source", ROOT / "scripts/genesis.tcl", "-tclargs", action],
                   cwd=work, check=True)


def clean(*, before_build=False):
    if OUT.resolve() != OUT:
        sys.exit("Refusing a redirected build directory.")
    BIT.unlink(missing_ok=True)
    if not OUT.exists():
        return
    for path in OUT.iterdir():
        # A build may run alongside a simulation or redirect its log into OUT.
        if before_build and path.name not in LEGACY_DIRS:
            continue
        if path.name in LEGACY_DIRS or path.name.startswith(".work-"):
            if path.is_dir() and path.resolve() == path:
                shutil.rmtree(path)
        elif path.suffix.lower() in OUTPUT_SUFFIXES or path.name in FRAME_CAPTURES:
            if path.is_file() and not path.is_symlink():
                path.unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "prog", "clean"))
    action = parser.parse_args().action
    if action != "prog":
        # Retire old images before compiling, even on the first build after an upgrade.
        clean(before_build=action == "build")
        if action == "clean":
            return
    with workspace() as tmp:
        work = Path(tmp)
        if action == "build":
            vivado("build", work)
            image = work / BIT.name
            if not image.stat().st_size:
                sys.exit("Vivado produced an empty bitstream.")
            image.replace(BIT)
            print(f"Built {BIT}")
        else:
            if not BIT.is_file() or BIT.is_symlink() or not BIT.stat().st_size:
                sys.exit("Missing build/genesis.bit. Run build first.")
            stamp = BIT.stat().st_mtime_ns
            for folder in ("rtl", "software", "assets", "constraints"):
                if any(p.stat().st_mtime_ns > stamp for p in (ROOT / folder).rglob("*")):
                    sys.exit("Inputs changed. Run build again before prog.")
            vivado("prog", work)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except OSError as error:
        sys.exit(str(error))
