"""Renders the mock-up with headless Edge and sets it beside the concept (main window and tooltip).

    python tools/mockup/shot.py CONCEPT.webp OUTDIR

Writes OUTDIR/mock.png, OUTDIR/main.png and OUTDIR/tip.png (concept left, mock-up right) and prints how far
apart the two main windows are (mean difference per colour channel, 0 to 255; lower is closer).
"""

import pathlib
import subprocess
import sys

from PIL import Image, ImageChops, ImageStat

HERE = pathlib.Path(__file__).resolve().parent
EDGE = r"C:\Program Files (x86)\Microsoft\EdgeCore\158.0.4370.61\msedge.exe"
MAIN_CONCEPT = (35, 82, 948, 692)  # the in-game window in the concept
TIP_CONCEPT = (35, 740, 447, 1015)
MAIN_MOCK = (21, 21, 934, 631)


def render(out: pathlib.Path) -> None:
    subprocess.run([EDGE, "--headless", "--disable-gpu", "--hide-scrollbars", "--window-size=1040,1180",
                    f"--screenshot={out}", (HERE / "index.html").as_uri()], capture_output=True, timeout=90)


def side(a: Image.Image, b: Image.Image, out: pathlib.Path) -> None:
    sheet = Image.new("RGB", (a.width + b.width + 10, max(a.height, b.height)), (90, 0, 90))
    sheet.paste(a, (0, 0))
    sheet.paste(b, (a.width + 10, 0))
    sheet.save(out)


def main(concept: str, outdir: str) -> None:
    out = pathlib.Path(outdir)
    out.mkdir(parents=True, exist_ok=True)
    render(out / "mock.png")
    c, m = Image.open(concept).convert("RGB"), Image.open(out / "mock.png").convert("RGB")
    cm, mm = c.crop(MAIN_CONCEPT), m.crop(MAIN_MOCK)
    side(cm, mm, out / "main.png")
    tip_c = c.crop(TIP_CONCEPT)
    tip_m = m.crop((21, 655, 21 + 413, 655 + 275))
    side(tip_c, tip_m, out / "tip.png")
    diff = ImageChops.difference(cm.resize((456, 305)), mm.resize((456, 305)))
    print("main window difference:", [round(v, 1) for v in ImageStat.Stat(diff).mean])


if __name__ == "__main__":
    main(*sys.argv[1:3])
