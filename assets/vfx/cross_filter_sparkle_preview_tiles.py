"""Preview the cross-filter sparkle tile sheets as animated GIFs.

Draws the sparkle tile sheet specification's choreography over two clean plates
of the VFX debug scene, blitting each star from the committed sheet at the
column and row the tile-pick rule gives. The art and the choreography are
project-authored; nothing external is read. Run with Python + Pillow::

    python -I assets/vfx/cross_filter_sparkle_preview_tiles.py <output folder>

The folder, or its parent, must also hold ``plate_native.png`` and
``plate_retro.png``, which the debug scene writes (see the capture commands in the cycle notes: the same
flags with ``--layers=none --capture-at=0.5 --capture-out=user://plate_native``
or ``plate_retro``). Output: ``sparkle_tiles_native.gif`` and
``sparkle_tiles_retro.gif`` in that folder.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops

HERE = Path(__file__).parent
LEVELS = (0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0)
ROW_WEIGHTS = (0.40, 0.12, 0.12, 0.12, 0.12, 0.12)

COUNT = 115
ENTRANCE_COUNT = 34
FPS = 12
FRAMES = 32
DURATION = FRAMES / FPS
LAST_HOLD_MS = 700

NATIVE_SIZE = (1152, 648)
NATIVE_CENTRE = (580, 283)
NATIVE_HALF = (42, 68)
RETRO_SIZE = (320, 240)
RETRO_SCALE = 648 / 240
VIEW_BOX = (415, 155, 735, 395)  # native region shown, at 2x

# name: (sheet file, tile size)
SHEETS = {
    "native": ("cross_filter_sparkle_tiles_native.png", 52),
    "retro": ("cross_filter_sparkle_tiles_retro.png", 20),
}


def make_sparkles(rng: random.Random):
    sparkles = []
    for i in range(COUNT):
        if i < ENTRANCE_COUNT:
            born = rng.uniform(0.0, 0.35)
            peak = min(1.0, rng.random() ** 1.4 + 0.25)
        else:
            born = rng.uniform(0.2, DURATION - 0.6)
            peak = rng.random() ** 1.4
        life = rng.uniform(0.45, 1.2)
        phase = rng.uniform(0.0, math.tau)
        angle = rng.uniform(0.0, math.tau)
        if rng.random() < 0.10:
            radius = rng.uniform(0.3, 1.0)
        else:
            radius = 1.3 + abs(rng.gauss(0.0, 0.55))
        row = rng.choices(range(len(ROW_WEIGHTS)), weights=ROW_WEIGHTS)[0]
        sparkles.append((born, peak, life, phase, angle, radius, row))
    return sparkles


def brightness(sp, t):
    born, peak, life, phase, _, _, _ = sp
    age = t - born
    if age < 0.0 or age >= life:
        return 0.0
    b = peak * min(1.0, age / 0.08) * (1.0 - age / life) ** 1.3
    b *= 0.85 + 0.15 * math.cos(phase + 40.0 * t)
    if t > DURATION - 0.5:
        b *= max(0.0, (DURATION - t) / 0.5)
    return b


def column_for(b):
    col = 0
    for i, level in enumerate(LEVELS):
        if level <= b:
            col = i
    return col


def draw_frame(plate, sheet, tile, sparkles, t, centre, half):
    layer = Image.new("RGB", plate.size, (0, 0, 0))
    for sp in sparkles:
        b = brightness(sp, t)
        if b <= 0.03:
            continue
        born, _, _, _, angle, radius, row = sp
        age = t - born
        x = centre[0] + math.cos(angle) * radius * half[0]
        y = centre[1] + math.sin(angle) * radius * half[1]
        y -= 0.15 * half[1]
        y -= 0.18 * half[1] * age
        px, py = int(round(x)), int(round(y))
        col = column_for(b)
        src = sheet.crop((col * tile, row * tile, (col + 1) * tile, (row + 1) * tile))
        piece = Image.new("RGB", plate.size, (0, 0, 0))
        piece.paste(src, (px - tile // 2, py - tile // 2))
        layer = ImageChops.add(layer, piece)
    return ImageChops.add(plate, layer)


def durations():
    out, acc = [], 0.0
    for k in range(FRAMES):
        acc += 1000.0 / FPS
        ms = int(round(acc / 10.0)) * 10 - sum(out)
        out.append(ms)
    out[-1] = LAST_HOLD_MS
    return out


def render(name, folder: Path):
    sheet_file, tile = SHEETS[name]
    sheet = Image.open(HERE / sheet_file).convert("RGB")
    plate_path = folder / f"plate_{name}.png"
    if not plate_path.exists():
        plate_path = folder.parent / f"plate_{name}.png"
    plate = Image.open(plate_path).convert("RGB")
    if name == "retro":
        mask = plate.convert("L").point(lambda v: 255 if v > 0 else 0)
        left = mask.getbbox()[0]
        area = plate.crop((left, 0, left + 864, 648))
        plate = area.resize(RETRO_SIZE, Image.NEAREST)
        centre = ((NATIVE_CENTRE[0] - left) / RETRO_SCALE, NATIVE_CENTRE[1] / RETRO_SCALE)
        half = (NATIVE_HALF[0] / RETRO_SCALE, NATIVE_HALF[1] / RETRO_SCALE)
    else:
        left = 0
        centre, half = NATIVE_CENTRE, NATIVE_HALF
    sparkles = make_sparkles(random.Random(11))
    frames = []
    for k in range(FRAMES):
        frame = draw_frame(plate, sheet, tile, sparkles, k / FPS, centre, half)
        if name == "retro":
            frame = frame.resize((864, 648), Image.NEAREST)
            box = (VIEW_BOX[0] - left, VIEW_BOX[1], VIEW_BOX[2] - left, VIEW_BOX[3])
        else:
            box = VIEW_BOX
        view = frame.crop(box)
        frames.append(view.resize((view.width * 2, view.height * 2), Image.NEAREST))
    out = folder / f"sparkle_tiles_{name}.gif"
    frames[0].save(out, save_all=True, append_images=frames[1:], duration=durations(),
                   loop=0, disposal=1)
    print(out)


def main():
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for name in SHEETS:
        render(name, folder)


if __name__ == "__main__":
    main()
