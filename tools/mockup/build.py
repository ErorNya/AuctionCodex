"""Builds the Auction Codex mock-up (a page that draws the addon's look outside the game) and compares it
with the concept.

The palette is read from AuctionCodex/UI/UITheme.lua, so the mock-up and the addon cannot drift apart.

    python tools/mockup/build.py            write palette.css next to index.html
    python tools/mockup/build.py compare    also put the concept's crop beside a screenshot of the mock-up
"""

import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
THEME = HERE.parent.parent / "AuctionCodex" / "UI" / "UITheme.lua"


def palette() -> dict[str, str]:
    text = THEME.read_text(encoding="utf-8")
    block = text[text.index("local C = {") : text.index("T.rgb = C")]
    return dict(re.findall(r'(\w+) = hex\("(#[0-9a-fA-F]{6})"\)', block))


def write_css() -> pathlib.Path:
    colours = palette()
    out = HERE / "palette.css"
    out.write_text(":root {\n" + "".join(f"  --{k}: {v};\n" for k, v in colours.items()) + "}\n", encoding="utf-8")
    return out


def compare(shot: str, concept: str, out: str) -> None:
    from PIL import Image

    a, b = Image.open(concept).convert("RGB"), Image.open(shot).convert("RGB")
    height = max(a.height, b.height)
    sheet = Image.new("RGB", (a.width + b.width + 10, height), (80, 0, 80))
    sheet.paste(a, (0, 0))
    sheet.paste(b, (a.width + 10, 0))
    sheet.save(out)


if __name__ == "__main__":
    print("wrote", write_css())
    if sys.argv[1:2] == ["compare"]:
        compare(*sys.argv[2:5])
