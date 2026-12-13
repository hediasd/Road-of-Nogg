"""Generate the cross-filter sparkle tile sheets (native and retro).

The artwork is project-authored from the star rules in this file; no reference
pixels are read or copied. Each sheet holds every star the effect can draw:
columns are brightness levels, rows are arm variants. Pixels are RGB added onto
the scene, so black is empty. Run with Python + Pillow:
``python -I assets/vfx/cross_filter_sparkle_generate_tiles.py``.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image

P1 = (110, 14, 44)    # dark crimson
P2 = (208, 44, 92)    # crimson
P3 = (248, 156, 190)  # light pink

LEVELS = (0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0)

# Per-arm length factors (up-right, down-left, down-right, up-left); 0 = absent.
ARM_ROWS = (
    (1.0, 1.0, 1.0, 1.0),
    (1.0, 1.0, 0.0, 0.0),
    (0.0, 0.0, 1.0, 1.0),
    (1.0, 0.5, 0.7, 0.0),
    (0.6, 1.0, 0.45, 0.8),
    (0.8, 0.7, 1.0, 0.5),
)

DIAG = ((1, -1), (-1, 1), (1, 1), (-1, -1))

# (file stem, tile size, lmax)
SHEETS = (
    ("cross_filter_sparkle_tiles_native", 52, 24),
    ("cross_filter_sparkle_tiles_retro", 20, 8),
)


def draw_star(buf, size, b, lmax, arms):
    cx = cy = size // 2

    def put(x, y, col):
        if 0 <= x < size and 0 <= y < size:
            px = buf[y][x]
            for k in range(3):
                px[k] += col[k]

    side = 1 if b < 0.45 else 2
    o = -(side // 2)
    for i in range(side):
        for j in range(side):
            put(cx + o + i, cy + o + j, P3 if b > 0.25 else P2)
    if b > 0.75:  # cel rim on the core's four sides
        for i in range(side):
            put(cx + o + i, cy + o - 1, P2)
            put(cx + o + i, cy + o + side, P2)
            put(cx + o - 1, cy + o + i, P2)
            put(cx + o + side, cy + o + i, P2)
    length = lmax * b ** 1.1
    for (ax, ay), k in zip(DIAG, arms):
        n = int(length * k)
        for d in range(1, n + 1):
            col = P2 if d <= n // 3 and b > 0.6 else P1
            sx = cx + (o + side - 1 if ax > 0 else o) + ax * d
            sy = cy + (o + side - 1 if ay > 0 else o) + ay * d
            put(sx, sy, tuple(c * (1 - 0.5 * d / (n + 1)) for c in col))


def build_sheet(size, lmax):
    sheet = Image.new("RGB", (size * len(LEVELS), size * len(ARM_ROWS)), (0, 0, 0))
    for r, arms in enumerate(ARM_ROWS):
        for c, b in enumerate(LEVELS):
            buf = [[[0.0, 0.0, 0.0] for _ in range(size)] for _ in range(size)]
            draw_star(buf, size, b, lmax, arms)
            for y in range(size):
                for x in range(size):
                    rgb = tuple(min(255, int(round(v))) for v in buf[y][x])
                    sheet.putpixel((c * size + x, r * size + y), rgb)
    return sheet


def main():
    here = Path(__file__).parent
    for stem, size, lmax in SHEETS:
        build_sheet(size, lmax).save(here / f"{stem}.png", optimize=False)


if __name__ == "__main__":
    main()
