"""Every check before a release: check.cmd [quick]

quick   the scripts only: syntax, tests, VISE's validator
(none)  also builds the plugin

Nothing here needs the game. All output goes to out/.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent
# the live game folder, for VISE's shared scripts and validator
RUNNER = Path(os.environ.get("VISE_GAME", Path.home() / "AppData/Local/LARP/LarpMoreBetter-0.8.1/bin"))
VISE = Path(os.environ.get("VISE_SRC", ROOT.parent / "vise-src"))
OUT = ROOT / "out"
LUAU = ROOT.parent / "atm-mod/tools/luau.exe"
COMPILE = ROOT.parent / "atm-mod/tools/luau-compile.exe"
SCRIPTS = [ROOT / "scripts/better_shopping.luau", *sorted((ROOT / "scripts/lib").glob("*.luau"))]
TESTS = ["shopping_rules_test", "shopping_icons_test", "shopping_settings_test"]


def run(*command, cwd=ROOT, limit=300):
    """(worked, all output)"""
    try:
        done = subprocess.run([str(part) for part in command], cwd=cwd, timeout=limit, stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except (OSError, subprocess.TimeoutExpired) as problem:
        return False, str(problem)
    return done.returncode == 0, done.stdout.decode("utf-8", "replace").strip()


def quote(text):
    """A Luau string holding any text."""
    level = "="
    while f"]{level}]" in text:
        level += "="
    return f"[{level}[\n{text}]{level}]"


def syntax():
    for path in SCRIPTS + [ROOT / f"tests/{name}.luau" for name in TESTS]:
        good, text = run(COMPILE, "--null", path)
        if not good:
            return False, text
    return True, f"{len(SCRIPTS) + len(TESTS)} files"


def script_test(name, folder):
    """Runs one test with the mod's real modules and a stand-in for `vise`."""
    modules = ",\n".join(f"[ {quote(p.stem)} ] = {quote(p.read_text(encoding='utf-8'))}" for p in SCRIPTS[1:])
    bundle = (ROOT / "tests/standalone.luau").read_text(encoding="utf-8")
    bundle = bundle.replace("--[[MODULES]]", modules).replace(
        "--[[TEST]]", quote((ROOT / f"tests/{name}.luau").read_text(encoding="utf-8")))
    file = Path(folder) / f"{name}.luau"
    file.write_text(bundle, encoding="utf-8")
    good, text = run(LUAU, file, limit=60)
    result = re.search(r"(\d+) checks, (\d+) failed", text)
    if good and result and int(result[1]) > 0 and result[2] == "0":
        return True, f"{result[1]} checks"
    return False, text or "no result"


def validator(folder):
    """VISE's validator wants the shared scripts beside ours."""
    lib = Path(folder) / "scripts/lib"
    shutil.copytree(RUNNER / "scripts/lib", lib)
    for path in SCRIPTS[1:]:
        shutil.copy(path, lib)
    main = shutil.copy(SCRIPTS[0], lib.parent)
    good, text = run(sys.executable, RUNNER / "tools/validate-luau-scripts.py", main,
                     *(lib / path.name for path in SCRIPTS[1:]))
    return good, text.splitlines()[-1] if good and text else text


def plugin():
    good, text = run("cmd", "/c", ROOT / "build.cmd")
    return good, "built" if good else text


def main():
    quick = sys.argv[1:] == ["quick"]
    if sys.argv[1:] and not quick:
        sys.exit(__doc__)
    if not LUAU.exists() or not COMPILE.exists():
        sys.exit("tools/ needs luau.exe and luau-compile.exe: luau-windows.zip from https://github.com/luau-lang/luau/releases")
    if not quick and not (VISE / "sdk/include").is_dir():
        sys.exit(f"no VISE source at {VISE}: put it there or set VISE_SRC")
    start = time.monotonic()
    failed = 0
    with tempfile.TemporaryDirectory() as tests, tempfile.TemporaryDirectory() as checked, \
            ThreadPoolExecutor(6) as pool:
        jobs = [("syntax", pool.submit(syntax))]
        jobs += [(name, pool.submit(script_test, name, tests)) for name in TESTS]
        jobs += [("VISE validator", pool.submit(validator, checked))]
        if not quick:
            jobs += [("plugin", pool.submit(plugin))]
        for name, job in jobs:
            failed += report(name, job)
    print(f"{'FAILED' if failed else 'all passed'} in {time.monotonic() - start:.0f} s")
    return 1 if failed else 0


def report(name, job):
    try:
        good, text = job.result()
    except Exception as problem:  # a check that cannot run has not passed
        good, text = False, repr(problem)
    print(f"{'ok  ' if good else 'FAIL'}  {name}: {text}", flush=True)
    return 0 if good else 1


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.exit(main())
