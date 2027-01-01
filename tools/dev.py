"""Project-local tooling for Vector One. Run from any working directory."""

import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import time
from urllib.request import urlopen
import venv
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / ".tools"
WIN = os.name == "nt"
EXE = ".exe" if WIN else ""
PYTHON = ROOT / ".venv" / ("Scripts/python.exe" if WIN else "bin/python")
DIST = ROOT / "dist"


def download(name, release, expected):
    target = TOOLS / (name + EXE)
    with urlopen("https://github.com/" + release, timeout=60) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != expected:
        raise SystemExit(f"Unexpected checksum for {name}")
    if release.endswith(".zip"):
        with ZipFile(io.BytesIO(data)) as archive:
            data = archive.read(target.name)
    target.write_bytes(data)
    target.chmod(0o755)


def setup():
    if platform.machine().lower() not in ("amd64", "x86_64") or platform.system() not in ("Windows", "Linux"):
        raise SystemExit("Automatic setup supports Windows and Linux x86-64.")
    TOOLS.mkdir(exist_ok=True)
    system = "windows" if WIN else "linux"
    download(
        "stylua",
        f"JohnnyMorganz/StyLua/releases/download/v2.7.0/stylua-{system}-x86_64.zip",
        "137708771affeb81cafae6f16fdc34c8c180a9948f7fb1782379bc46edc43c50" if WIN
        else "0614b17b21f02f8ac6f39723c5a2f1920c3421ecefa4e5a79e0e7a871d821849",
    )
    download(
        "luacheck",
        "lunarmodules/luacheck/releases/download/v1.2.0/luacheck" + EXE,
        "0f1c69c4d09f1ebb4d8df14c215e4553e2e639bd4cb7bf3c639b0daa6198317b" if WIN
        else "d68da17fca0697d9e2fb04201f3884abd259fa558b3a449bccaed47f1390defc",
    )
    venv.create(ROOT / ".venv", with_pip=True)
    run(PYTHON, "-m", "pip", "install", "--only-binary=:all:", "lupa==2.9")


def run(*cmd):
    subprocess.run(cmd, check=True, cwd=ROOT)


def check():
    run(TOOLS / ("stylua" + EXE), "--check", "lua", "tests")
    run(TOOLS / ("luacheck" + EXE), "lua", "tests", "--no-color")
    run(PYTHON, "tools/test.py")


def payload():
    files = sorted((ROOT / "lua").rglob("*.lua"))
    files.extend([ROOT / "addon.json", ROOT / "LICENSE"])
    result = {}
    for path in files:
        if path.resolve() != path:
            raise SystemExit(f"Unexpected link at {path}")
        name = path.relative_to(ROOT).as_posix()
        if name != name.lower() and name != "LICENSE":
            raise SystemExit(f"Use lowercase addon paths: {name}")
        result[name] = path.read_bytes()
    if "lua/autorun/vector_one.lua" not in result or json.loads(result["addon.json"])["type"] != "vehicle":
        raise SystemExit("Missing entry point or invalid addon type")
    return result


def package():
    files = payload()
    DIST.mkdir(exist_ok=True)
    target = DIST / "vector_one.zip"
    with ZipFile(target, "w") as archive:
        for name, data in files.items():
            entry = ZipInfo("vector_one/" + name, (2027, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED)
    with ZipFile(target) as archive:
        if archive.testzip() or any(archive.read("vector_one/" + k) != v for k, v in files.items()):
            raise SystemExit("Package verification failed")
    print(f"Verified {target} ({len(files)} files)")


def install(game, files):
    game = game.resolve()
    target = game / "addons" / "vector_one"
    if game.name.lower() != "garrysmod" or not target.parent.is_dir() or target.resolve() == ROOT:
        raise SystemExit("Pass the garrysmod directory containing addons and keep the checkout separate.")
    if target.resolve() != target or (target.exists() and any(
        p.resolve() != p or (p.is_file() and p.relative_to(target).as_posix() not in files)
        for p in target.rglob("*")
    )):
        raise SystemExit(f"Refusing to overwrite links or unrecognized files in {target}")
    changes = [name for name, data in files.items()
               if not (target / name).exists() or (target / name).read_bytes() != data]
    if not changes:
        print("Installed files are current.")
        return
    if target.exists():
        backup = DIST / "backups" / str(time.time_ns())
        shutil.copytree(target, backup)
        print(f"Saved previous installation to {backup}")
    # Load modules before refreshing the controller and entry point.
    order = {
        "lua/vectorone/terrain.lua": -2,
        "lua/vectorone/flightdata.lua": -2,
        "lua/vectorone/trajectory.lua": -1,
        "lua/vectorone/timeline.lua": -1,
        "lua/vectorone/flight.lua": 1,
        "lua/autorun/vector_one.lua": 2,
    }
    for name in sorted(changes, key=lambda n: order.get(n, 0)):
        destination = target / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        temp = destination.with_suffix(destination.suffix + ".tmp")
        with temp.open("xb") as stream:
            stream.write(files[name])
        os.replace(temp, destination)
    if any((target / name).read_bytes() != data for name, data in files.items()):
        raise SystemExit("Installed files differ from checkout")
    print(f"Updated {len(changes)} files in {target}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task", choices=["setup", "format", "check", "package", "install", "watch"])
    parser.add_argument("--game", type=Path, help="Path to the garrysmod directory containing addons")
    args = parser.parse_args()
    if args.task == "setup":
        setup()
    elif args.task == "format":
        run(TOOLS / ("stylua" + EXE), "--verify", "lua", "tests")
    elif args.task == "check":
        check()
    elif args.task == "package":
        package()
    else:
        if args.game is None:
            parser.error("--game is required to deploy")
        previous = None
        while True:
            files = payload()
            if files != previous:
                try:
                    check()
                    if files == payload():
                        install(args.game, files)
                        previous = files
                except subprocess.CalledProcessError:
                    if args.task == "install":
                        raise
                    print("Checks failed. Waiting for the next edit.")
                    previous = files
            if args.task == "install":
                return
            time.sleep(1)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
