"""Makes the release zips: python package.py [folder for the zips]

Better-Shopping-<version>.zip is one VISE package folder. The -Overshee one has the same mod as loose files, because
Overshee can only install into VISE's plugins and scripts folders.

Build the plugin first: check.cmd
"""
import json
import re
import sys
import zipfile
from pathlib import Path

ID = "better_shopping"  # as the loose script: VISE then leaves that one out and keeps its saved data

root = Path(__file__).resolve().parent
plugin = (root / "out/better-shopping.asi").read_bytes()
version = re.search(r'"better-shopping", "([\d.]+)"', (root / "src/better_shopping.cpp").read_text(encoding="utf-8")).group(1)
if version.encode() not in plugin:
    sys.exit(f"the plugin is not version {version}: build it again")
if f"## {version} " not in (root / "CHANGELOG.md").read_text(encoding="utf-8"):
    sys.exit(f"CHANGELOG.md has no {version}")

modules = sorted((root / "scripts/lib").glob("*.luau"))
names = {path.stem for path in modules}
pictures = sorted((root / "scripts").glob("*.png"))


def script(path: Path) -> str:
    """The script with the mod's own modules asked for from the package ("@/name")."""
    def own(match: re.Match) -> str:
        return f'require("@/{match[1]}")' if match[1] in names else match[0]
    return re.sub(r'require\("([^"]+)"\)', own, path.read_text(encoding="utf-8"))


# GameUI.map.sprite does not know "@/assets/...", but takes a path from the packages folder.
main = script(root / "scripts/better_shopping.luau")
if main.count("{ image = image,") != 1:
    sys.exit("better_shopping.luau: the place that loads the pictures has changed")
main = main.replace("{ image = image,", f'{{ image = "{ID}/assets/" .. image,')
for name in re.findall(r'"(\w+\.png)"', main):
    if not (root / "scripts" / name).is_file():
        sys.exit(f"no picture {name}")

manifest = {
    "schema": "vise.mod.v1",
    "id": ID,
    "name": "Better Shopping",
    "version": version,
    "entry": "scripts/main.luau",
    "plugins": ["plugins/better-shopping.asi"],
}
files = {
    "vise.mod.json": (json.dumps(manifest, indent=2) + "\n").encode(),
    "plugins/better-shopping.asi": plugin,
    "scripts/main.luau": main.encode(),
}
for path in modules:
    files[f"scripts/lib/{path.name}"] = script(path).encode()
for path in pictures:
    files[f"assets/{path.name}"] = path.read_bytes()
for name in ("README.md", "CHANGELOG.md", "LICENSE"):
    files[name] = (root / name).read_bytes()

LOOSE_README = f"""Better Shopping {version}, the version for Overshee

It needs GTA VI build 1.0.2.1 and VISE (made and tested with 0.9.10).

Where the files go:
  plugins/better-shopping.asi    VISE plugins folder
  everything in scripts/         VISE scripts folder (keep lib as a folder in it)
  README.txt and LICENSE.txt     do not need to be installed

By hand: copy the plugins and scripts folders into the folder with your launcher's .exe
(LMB: the bin folder).

Already have packages/better_shopping? Delete that folder first. Use only one of the two versions.

Restart the game after installing. After loading, give it about half a minute to count everything.

Uninstall by hand: delete plugins/better-shopping.asi, and in scripts every file that starts with
better_shopping, and in scripts/lib every file that starts with shopping_. Leave scripts/lib/mod_settings.luau
there if another mod uses it.
"""
loose = {
    "plugins/better-shopping.asi": plugin,
    f"scripts/{ID}.luau": (root / f"scripts/{ID}.luau").read_bytes(),
    "README.txt": LOOSE_README.encode(),
    "LICENSE.txt": (root / "LICENSE").read_bytes(),
}
for path in modules:
    loose[f"scripts/lib/{path.name}"] = path.read_bytes()
for path in pictures:
    loose[f"scripts/{path.name}"] = path.read_bytes()

folder = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "dist"
folder.mkdir(exist_ok=True)
for suffix, inside, content in (("", f"packages/{ID}/", files), ("-Overshee", "", loose)):
    for name, data in content.items():
        if re.search(rb"[A-Z]:[\\/]Users[\\/]|@gmail", data):
            sys.exit(f"{name} holds a private path or address")
    target = folder / f"Better-Shopping-{version}{suffix}.zip"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as out:
        for name, data in content.items():
            out.writestr(inside + name, data)
    print(target.name, target.stat().st_size // 1024, "KB,", len(content), "files")
