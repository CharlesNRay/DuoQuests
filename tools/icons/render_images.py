"""Renders the game-icons.net skill icons (tools/icons/image_map.py) to PNG with headless Microsoft Edge.

Every icon: a white symbol with a soft dark shadow on a transparent background, 128 x 128, so the game's coloured
skill tile shows behind it. Output: branding/icons/<set>/<Id>.png (sets: skills, passives, statuses) and a contact sheet
branding/icons/<set>_sheet.png (on coloured tiles, to look at). Needs the icon set unzipped in
tools/icons/vendor-src/icons-master (https://github.com/game-icons/icons, CC BY 3.0; see branding/icons/CREDITS.md).

usage: py -3 tools/icons/render_images.py [skills] [passives] [statuses]   (default: all)
"""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(HERE, "vendor-src", "icons-master")
ICON_ROOT = os.path.join(ROOT, "branding", "icons")
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
TILE = 128
COLS = 13
AUTHOR_ORDER = ["lorc", "delapouite", "skoll", "sbed", "carl-olsen", "caro-asercion", "cathelineau"]

sys.path.insert(0, HERE)
from image_map import SKILL_IMAGES, PASSIVE_IMAGES, STATUS_IMAGES  # noqa: E402
from PIL import Image  # noqa: E402

SETS = {"skills": SKILL_IMAGES, "passives": PASSIVE_IMAGES, "statuses": STATUS_IMAGES}


def find_svg(name):
    if "/" in name:
        return os.path.join(SRC, name + ".svg")
    found = []
    for author in os.listdir(SRC):
        path = os.path.join(SRC, author, name + ".svg")
        if os.path.isfile(path):
            found.append(author)
    if not found:
        raise SystemExit("icon not found: " + name)
    found.sort(key=lambda a: AUTHOR_ORDER.index(a) if a in AUTHOR_ORDER else 99)
    return os.path.join(SRC, found[0], name + ".svg")


def symbol_only(svg):
    # drop the black full-size background square, paint everything else white
    svg = re.sub(r'<path d="M0 0h512v512H0z"\s*/>', "", svg)
    svg = re.sub(r'fill="#[0-9a-fA-F]{3,6}"', 'fill="#fff"', svg)
    svg = svg.replace("<svg ", '<svg width="100%" height="100%" ', 1)
    return svg


def render(set_name, mapping):
    out_dir = os.path.join(ICON_ROOT, set_name)
    ids = sorted(mapping)
    rows = (len(ids) + COLS - 1) // COLS
    cells = []
    for icon_id in ids:
        svg = open(find_svg(mapping[icon_id]), encoding="utf-8").read()
        cells.append('<div class="c">%s</div>' % symbol_only(svg))
    html = """<!doctype html><html><head><style>
html,body{margin:0;background:transparent}
.g{display:grid;grid-template-columns:repeat(%d,%dpx);grid-auto-rows:%dpx}
.c{padding:14px;box-sizing:border-box;filter:drop-shadow(0 3px 2px rgba(0,0,0,.55))}
.c svg{display:block;fill:#fff}
</style></head><body><div class="g">%s</div></body></html>""" % (COLS, TILE, TILE, "".join(cells))
    tmp = tempfile.mkdtemp()
    page = os.path.join(tmp, "grid.html")
    shot = os.path.join(tmp, "grid.png")
    open(page, "w", encoding="utf-8").write(html)
    width, height = COLS * TILE, rows * TILE
    subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--default-background-color=00000000", "--window-size=%d,%d" % (width, height),
                    "--screenshot=" + shot, "file:///" + page.replace("\\", "/")], check=True, timeout=120)
    sheet = Image.open(shot).convert("RGBA")
    os.makedirs(out_dir, exist_ok=True)
    preview = Image.new("RGBA", (width, height), (24, 26, 38, 255))
    for index, icon_id in enumerate(ids):
        x, y = (index % COLS) * TILE, (index // COLS) * TILE
        icon = sheet.crop((x, y, x + TILE, y + TILE))
        icon.save(os.path.join(out_dir, icon_id + ".png"))
        tile = Image.new("RGBA", (TILE - 8, TILE - 8), (70, 90, 130, 255))
        preview.paste(tile, (x + 4, y + 4))
        preview.alpha_composite(icon, (x, y))
    preview.save(os.path.join(ICON_ROOT, set_name + "_sheet.png"))
    print("rendered", len(ids), set_name, "to", out_dir)


def main():
    wanted = sys.argv[1:] or list(SETS)
    for set_name in wanted:
        render(set_name, SETS[set_name])


if __name__ == "__main__":
    main()
