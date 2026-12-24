"""Bakes the arc spell window's icon tile sheet: assets/ui/arc_spell_icons.png.

The sheet is the one place these icons' look lives (the tile-sheet rule in
docs/VFX_DESIGN.md, applied to HUD icons). ArcSpellWindow.gd only picks tiles
from it. Repaint the PNG by hand or edit the rules here and rerun; the window
reads tile positions from its own TILE table, so keep the grid.

Grid: CELL x CELL pixels per tile, the tile's art at the cell's top-left,
the rest transparent. One texel is one art pixel of the 240-line HUD canvas.

  row 0  target glyphs, 7x7, white: foe, foes, ally, allies, self
  row 1  hourglass, 5x5, white
  row 2  status chips, 9x9, full colour: poison, burn, petrify, up, down
  row 3  the same chips dimmed, for a row that cannot be cast
  row 4  element cubes, 8x8: wind, fire, ice, water, wood, earth, steel,
         darkness, light, thunder, none, the grey uncharged cube, then the
         user's pink mask (column 12)
  row 5  hollow cubes, 8x8, same element order as row 4 up to none: each
         cube with the mask subtracted, leaving its one-pixel coloured
         outline. Shown on spells that need no charge.

The mask is the user's hand-painted tile (2026-12-17, repainted the same day
to close the outline's diagonal gaps), kept here so a rerun keeps it. It is painted at its cell's top-left but subtracted from a cube
MASK_OFFSET to the right, which centres it and leaves an even outline.

RETIRED on 2026-12-24: the PNG is the source now, painted by the user, and this
script refuses to write over it. It stays as the record of how rows 0 to 5 came
to be. The sheet has since gained the user's status chips in row 2 and, from
(0, 64), the area tiles that battle/formation/FormationAreaTiles.gd describes.
Later that day the sheet was put in another order and Wind and Fire got new
colours, so the grid and the palettes below are the old ones:
ui/SpellIconSheet.gd says where the icons are now.

White glyphs are drawn tinted by the window (soft, dim or amber), so white x
tint gives the tint exactly. Deterministic: two runs write identical bytes.

  python -I assets/ui/arc_spell_icons_generate_tiles.py
"""

import sys
from pathlib import Path

from PIL import Image

CELL = 10
COLUMNS = 13
ROWS = 6
# The user resized the sheet to 128x128 when painting the mask; keep that size.
SHEET_SIZE = (128, 128)
OUT = Path(__file__).with_name("arc_spell_icons.png")

WHITE = (255, 255, 255, 255)
OUTLINE = (10, 12, 14, 255)

TARGETS = {
    "foe": ["...#...", "...#...", "...#...", "###.###", "...#...", "...#...", "...#..."],
    "foes": [".......", ".......", "##.##.#", "##.##.#", ".......", "##.##.#", "......."],
    "ally": [".......", "...#...", "...#...", ".#####.", "...#...", "...#...", "......."],
    "allies": [".......", ".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."],
    "self": [".......", "..###..", ".#...#.", ".#.#.#.", ".#...#.", "..###..", "......."],
}
HOURGLASS = ["#####", ".###.", "..#..", ".###.", "#####"]

STATUS_GLYPHS = {
    "poison": ["...#...", "...#...", "..###..", ".#####.", ".#####.", "..###..", "......."],
    "burn": ["...#...", "..##...", "..###..", ".####..", ".#####.", "..###..", "......."],
    "petrify": [".......", ".#####.", ".#.#.#.", ".#####.", ".#.#.#.", ".#####.", "......."],
    "up": ["...#...", "..###..", ".#####.", "...#...", "...#...", "...#...", "......."],
    "down": ["...#...", "...#...", "...#...", ".#####.", "..###..", "...#...", "......."],
}
STATUS_COLORS = {
    "poison": (150, 90, 190),
    "burn": (220, 110, 60),
    "petrify": (150, 140, 120),
    "up": (90, 170, 110),
    "down": (200, 80, 80),
}

# The element cube sheet's silhouette at 8 px: top face D, right face M, left face S.
CUBE = ["...DD...", ".DDDDDD.", "DDDDDDDD", "SSDDDDMM", "SSSSMMMM", "SSSSMMMM", ".SSSMMM.", "...SM..."]
# Copied from CubePlaceholderProfile.ELEMENT_PALETTES (direct, middle, shadow).
CUBE_PALETTES = {
    "wind": ["99e550", "6abe30", "37946e"],
    "fire": ["d95763", "ac3232", "76428a"],
    "ice": ["ffffff", "cbdbfc", "5fcde4"],
    "water": ["5fcde4", "639bff", "3f3f74"],
    "wood": ["d9a066", "8f563b", "4b692f"],
    "earth": ["eec39a", "8a6f30", "45283c"],
    "steel": ["cbdbfc", "9badb7", "3f3f74"],
    "darkness": ["d77bba", "76428a", "323c39"],
    "light": ["ffffff", "fbf236", "d9a066"],
    "thunder": ["fbf236", "df7126", "3f3f74"],
}
CUBE_ORDER = list(CUBE_PALETTES) + ["none", "ghost"]
GHOST = [(78, 86, 90), (52, 58, 62), (38, 43, 46)]

# The user's mask, as painted in column 12 of row 4, and its colour.
# Repainted with a two-pixel top and bottom so the outline left behind is unbroken.
MASK = ["........", "..##....", "######..", "######..", "######..", "######..", "..##....", "........"]
MASK_COLOR = (215, 123, 186, 255)
MASK_OFFSET = (1, 0)
HOLLOW_ORDER = list(CUBE_PALETTES) + ["none"]


def lightened(c, amount):
    """Godot Color.lightened on 0-1 floats."""
    return tuple(v + (1.0 - v) * amount for v in c)


def darkened(c, amount):
    """Godot Color.darkened on 0-1 floats."""
    return tuple(v * (1.0 - amount) for v in c)


def to8(c):
    return tuple(int(round(v * 255.0)) for v in c) + (255,)


def unit(rgb):
    return tuple(v / 255.0 for v in rgb)


def hex_unit(code):
    return tuple(int(code[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def put_glyph(img, ox, oy, rows, color):
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == "#":
                img.putpixel((ox + x, oy + y), color)


def put_chip(img, ox, oy, key, dim):
    base = unit(STATUS_COLORS[key])
    if dim:
        base = darkened(base, 0.45)
    for y in range(9):
        for x in range(9):
            img.putpixel((ox + x, oy + y), OUTLINE)
    inner = to8(darkened(base, 0.5))
    for y in range(1, 8):
        for x in range(1, 8):
            img.putpixel((ox + x, oy + y), inner)
    put_glyph(img, ox + 1, oy + 1, STATUS_GLYPHS[key], to8(lightened(base, 0.3)))


def cube_palette(name):
    if name == "ghost":
        return [c + (255,) for c in GHOST]
    if name == "none":
        neutral = (0.5, 0.5, 0.5)
        return [to8(lightened(neutral, 0.28)), to8(neutral), to8(darkened(neutral, 0.42))]
    return [to8(hex_unit(code)) for code in CUBE_PALETTES[name]]


def put_cube(img, ox, oy, name):
    palette = cube_palette(name)
    for y, row in enumerate(CUBE):
        for x, ch in enumerate(row):
            role = "DMS".find(ch)
            if role >= 0:
                img.putpixel((ox + x, oy + y), palette[role])


def masked(x, y):
    mx, my = x - MASK_OFFSET[0], y - MASK_OFFSET[1]
    return 0 <= my < len(MASK) and 0 <= mx < len(MASK[my]) and MASK[my][mx] == "#"


def put_hollow_cube(img, ox, oy, name):
    palette = cube_palette(name)
    for y, row in enumerate(CUBE):
        for x, ch in enumerate(row):
            role = "DMS".find(ch)
            if role >= 0 and not masked(x, y):
                img.putpixel((ox + x, oy + y), palette[role])


def build():
    img = Image.new("RGBA", SHEET_SIZE, (0, 0, 0, 0))
    for col, name in enumerate(TARGETS):
        put_glyph(img, col * CELL, 0, TARGETS[name], WHITE)
    put_glyph(img, 0, CELL, HOURGLASS, WHITE)
    for col, key in enumerate(STATUS_GLYPHS):
        put_chip(img, col * CELL, 2 * CELL, key, False)
        put_chip(img, col * CELL, 3 * CELL, key, True)
    for col, name in enumerate(CUBE_ORDER):
        put_cube(img, col * CELL, 4 * CELL, name)
    put_glyph(img, len(CUBE_ORDER) * CELL, 4 * CELL, MASK, MASK_COLOR)
    for col, name in enumerate(HOLLOW_ORDER):
        put_hollow_cube(img, col * CELL, 5 * CELL, name)
    return img


def main():
    if OUT.exists():
        sys.exit("%s is painted by hand and is the source: not writing over it" % OUT.name)
    build().save(OUT, format="PNG", optimize=False)
    print("wrote %s" % OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
