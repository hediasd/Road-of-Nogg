"""Compose the `desert_sketch` world map region from the desert biome sheet.

Ground: every 8 px cel is a real cel taken from the desert sheet's ground tiles, chosen by
matching the cel's terrain class and its neighbours' classes against where that cel occurs in
the source map. Decals and props are pasted from the sheet unchanged.

Rebuild from the repository root (needs Pillow):

    python -I tools/compose_desert_sketch.py . assets/worldmap/regions/desert_sketch.png \
        debug/desert_sketch_layout.json

The JSON is a side report of where the town and the level discs landed, in map pixels and in
world tiles, for wiring a road to this region later. It is not read by the game.
"""
import json
import sys
from collections import defaultdict
from PIL import Image

ROOT, OUT_PNG, OUT_JSON = sys.argv[1], sys.argv[2], sys.argv[3]
SHEET = Image.open(f"{ROOT}/assets/worldmap/biomes/desert.png").convert("RGBA")
SRC = Image.open(f"{ROOT}/assets/worldmap/source/tilesource.png").convert("RGBA")
DESC = json.load(open(f"{ROOT}/data/worldmap/biomes/desert.json"))
ENTRY = {e["ID"]: e for e in DESC["ENTRIES"]}

TW, TH = 16, 11            # tiles: the size the road scene's framing fits beside its panel
CW, CH = TW * 2, TH * 2    # cels
CLASS_OF = {
    (0xff, 0xd3, 0x63): "S", (0xbd, 0xd1, 0x06): "G", (0x54, 0xd8, 0xd8): "R",
    (0x37, 0xae, 0xae): "W", (0x0b, 0x69, 0x6a): "W", (0x00, 0xa8, 0x08): "B",
    (0xe6, 0x99, 0x00): "L", (0xcc, 0xff, 0xca): "N",
}


def cel_class(img, x, y):
    px = img.load()
    votes = defaultdict(int)
    for j in range(y, y + 8):
        for i in range(x, x + 8):
            p = px[i, j]
            if p[3] == 0:
                return "X"
            c = CLASS_OF.get(p[:3])
            if c:
                votes[c] += 1
    return max(votes, key=votes.get) if votes else "X"


# ---- library: cels of the sheet's ground tiles, with every context they occur in --------------
sw, sh = SRC.size
src_class = {}
for y in range(0, sh - 7, 8):
    for x in range(0, sw - 7, 8):
        src_class[(x // 8, y // 8)] = cel_class(SRC, x, y)

lib = {}  # cel bytes -> {"img", "cls", "contexts": [dict]}
for e in DESC["ENTRIES"]:
    if e["KIND"] != "ground":
        continue
    cx, cy = e["CELL"]
    for oy in (0, 8):
        for ox in (0, 8):
            cel = SHEET.crop((cx * 16 + ox, cy * 16 + oy, cx * 16 + ox + 8, cy * 16 + oy + 8))
            key = cel.tobytes()
            if key not in lib:
                lib[key] = {"img": cel, "cls": cel_class(cel, 0, 0), "contexts": []}
# find every occurrence of each library cel in the source, to learn its neighbours
for y in range(0, sh - 7, 8):
    for x in range(0, sw - 7, 8):
        key = SRC.crop((x, y, x + 8, y + 8)).tobytes()
        if key in lib:
            gx, gy = x // 8, y // 8
            lib[key]["contexts"].append({
                (dx, dy): src_class.get((gx + dx, gy + dy), "X")
                for dx in (-1, 0, 1) for dy in (-1, 0, 1) if (dx, dy) != (0, 0)})
by_class = defaultdict(list)
for key, item in lib.items():
    if item["contexts"]:
        by_class[item["cls"]].append(item)

# ---- layout, in cels --------------------------------------------------------------------------
grid = [["S"] * CW for _ in range(CH)]


def fill(x0, y0, x1, y1, c):
    for y in range(max(0, y0), min(CH, y1)):
        for x in range(max(0, x0), min(CW, x1)):
            grid[y][x] = c


# The road scene draws its panel over the region's east side, so the levels and the town stay
# west of tile 10 and the east is scenery: the peaks and the bay.
RIVER_X = 16                       # one cel wide, x 128..136 px
fill(0, 19, CW, CH, "W")           # sea along the bottom
fill(25, 13, CW, 19, "W")          # bay in the south-east
fill(RIVER_X, 0, RIVER_X + 1, 19, "W")
fill(22, 1, 30, 8, "G")            # grass rise for the peaks


def ring(target, c):
    """Grass a one-cel band of land next to water."""
    marks = []
    for y in range(CH):
        for x in range(CW):
            if grid[y][x] != "S":
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < CW and 0 <= ny < CH and grid[ny][nx] == target:
                    marks.append((x, y))
                    break
    for x, y in marks:
        grid[y][x] = c


ring("W", "G")
for x, y in ((15, 2), (17, 9), (15, 14), (23, 18), (8, 18), (22, 2), (29, 7)):
    grid[y][x] = "B"                # bush clumps on the banks

# ---- choose a source cel per target cel -------------------------------------------------------
W_ORTH, W_DIAG = 3, 1
out = Image.new("RGBA", (TW * 16, TH * 16))
for y in range(CH):
    for x in range(CW):
        want = grid[y][x]
        ctx = {(dx, dy): (grid[y + dy][x + dx] if 0 <= x + dx < CW and 0 <= y + dy < CH else want)
               for dx in (-1, 0, 1) for dy in (-1, 0, 1) if (dx, dy) != (0, 0)}
        best, best_score = None, -1
        for item in by_class[want]:
            score = max(sum((W_DIAG if dx and dy else W_ORTH) * (c[(dx, dy)] == ctx[(dx, dy)])
                            for (dx, dy) in ctx) for c in item["contexts"])
            score = score * 1000 + len(item["contexts"])
            if score > best_score:
                best, best_score = item, score
        out.paste(best["img"], (x * 8, y * 8))


def paste_tile(entry_id, px, py):
    e = ENTRY[entry_id]
    cx, cy = e["CELL"]
    tile = SHEET.crop((cx * 16, cy * 16, cx * 16 + 16, cy * 16 + 16))
    out.alpha_composite(tile, (px, py))


def paste_prop(entry_id, fx, fy):
    """Stand a prop with its FOOT on map pixel (fx, fy)."""
    e = ENTRY[entry_id]
    x, y, w, h = e["FRAME"]
    frame = SHEET.crop((x, y, x + w, y + h))
    out.alpha_composite(frame, (fx - e["FOOT"][0], fy - e["FOOT"][1]))


# ---- decals -----------------------------------------------------------------------------------
for tx, ty, n in ((0, 7, 0), (1, 7, 1), (2, 7, 3), (1, 8, 4)):
    paste_tile(f"desert.decal.dunes.{n}", tx * 16, ty * 16)
for tx, ty, n in ((3, 10, 0), (9, 10, 1), (13, 8, 0), (15, 9, 1)):
    paste_tile(f"desert.decal.water_ripples.{n}", tx * 16, ty * 16)

# ---- road: town, then four levels, every leg straight -----------------------------------------
TOWN = (80, 96)
LEVELS = [(24, 96), (24, 32), (160, 32), (160, 112)]
path = [TOWN] + LEVELS
H_DOTS, V_DOTS = "desert.decal.road_dots.2", "desert.decal.road_dots.0"
for (ax, ay), (bx, by) in zip(path, path[1:]):
    if ay == by:
        lo, hi = min(ax, bx) + 8, max(ax, bx) - 8
        if (ax, ay) == TOWN or (bx, by) == TOWN:
            hi = min(hi, TOWN[0] - 32)
        for x in range(lo, hi, 16):
            if abs(x + 8 - (RIVER_X * 8 + 4)) < 12:
                continue
            paste_tile(H_DOTS, x, ay - 3)
    else:
        for y in range(min(ay, by) + 8, max(ay, by) - 8, 16):
            paste_tile(V_DOTS, ax - 11, y)

props = []
props.append(("desert.canal_lock", RIVER_X * 8 + 4, 36))
for lx, ly in LEVELS:
    props.append(("desert.road_stop", lx, ly + 4))
# the town, gathered around its square
props += [
    ("desert.shrine", 80, 84), ("desert.twin_tower", 58, 92), ("desert.long_house", 104, 90),
    ("desert.wide_house", 70, 116), ("desert.hut", 96, 112), ("desert.hut", 108, 118),
    ("desert.tower", 50, 112), ("desert.tower", 114, 104), ("desert.palm", 46, 86),
    ("desert.palm", 112, 74),
]
# mountains: rocks in the north-west, peaks on the north-east grass
props += [("desert.rock", x, y) for x, y in ((12, 18), (52, 16), (72, 26), (14, 64), (60, 56))]
props += [("desert.peak", x, y) for x, y in ((196, 22), (216, 38), (192, 52), (222, 58))]
# the coast and the river
props += [("desert.palm", x, y) for x, y in ((40, 149), (112, 149), (150, 144), (180, 124),
                                               (148, 92))]
props += [("desert.scrub", x, y) for x, y in ((106, 56), (184, 84), (60, 136))]
props += [("desert.cactus", x, y) for x, y in ((88, 50), (176, 100), (14, 132))]
for entry_id, fx, fy in sorted(props, key=lambda p: p[2]):
    paste_prop(entry_id, fx, fy)

out.save(OUT_PNG)
json.dump({"TILES": [TW, TH], "TOWN_PX": TOWN, "LEVELS_PX": LEVELS,
           "TOWN_TILE": [TOWN[0] / 16, TOWN[1] / 16],
           "LEVEL_TILES": [[x / 16, y / 16] for x, y in LEVELS]},
          open(OUT_JSON, "w"), indent=1)
print("ok", out.size, "library cels", sum(len(v) for v in by_class.values()),
      {k: len(v) for k, v in by_class.items()})
