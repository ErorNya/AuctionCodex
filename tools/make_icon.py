"""Build the Forever Flip coin textures from the same SVGs as the header.

Run npm ci in tools/icons first. Pass an optional preview path and size:
    python tools/make_icon.py out.png 512
"""

from pathlib import Path
import subprocess
import sys

ICONS = Path(__file__).resolve().parent / "icons"


def main():
    subprocess.run(["node", "render.mjs", "--brand-only"], cwd=ICONS, check=True)
    if len(sys.argv) > 1:
        size = int(sys.argv[2]) if len(sys.argv) > 2 else 512
        preview = """
            const fs = require("node:fs"), { Resvg } = require("@resvg/resvg-js");
            const size = Number(process.argv[2]);
            const source = size <= 20 ? "emblem-mini.svg" : "emblem.svg";
            const svg = new Resvg(fs.readFileSync(source), {fitTo: {mode: "width", value: size}});
            fs.writeFileSync(process.argv[1], svg.render().asPng());
        """
        subprocess.run(["node", "-e", preview, str(Path(sys.argv[1]).resolve()), str(size)], cwd=ICONS, check=True)


if __name__ == "__main__":
    main()
