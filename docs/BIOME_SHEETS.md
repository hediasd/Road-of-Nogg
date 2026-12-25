# Biome tile sheets

Three organised sheets, one per biome (desert, snow, forest), first cut from Henri's
hand-painted map `assets/worldmap/source/tilesource.png`. Each sheet is a PNG plus a
JSON descriptor. There are two kinds:

- **Desert is painted by hand.** The sheet is its own source: Henri edits it, and the
  world map takes its art from it. No tool may write it. See "The desert sheet" below.
- **Snow and forest are built.** One builder makes both files from committed inputs.
  Nothing in the game reads them yet.

They are separate from the set-aside world map
editor's tilesets (`assets/worldmap/tilesets/`, `data/tilesets/`): different folders
and no shared code.

| File | What it is | Edited by |
|---|---|---|
| `assets/worldmap/source/tilesource.png` | The source map, 1592x800. Never modified. | nobody |
| `assets/worldmap/source/seafront.aseprite` | A wave on a sand shore: 16x16, 10 frames, 1.6 s loop. Sand above, light sea `54d8d8` below. Not on a map yet: it needs a coast with no grass, and an edge where the light sea meets the dark sea `37aeae`. | Henri |
| `data/worldmap/biomes/props.json` | Every prop: source box, keep mask, foot. | hand |
| `assets/worldmap/biomes/desert.png` | The desert sheet. | Henri |
| `data/worldmap/biomes/desert.json` | Its descriptor. | hand |
| `data/worldmap/biomes/<biome>.picks.json` | Snow and forest: which source areas are ground, which cells are decals. | hand |
| `assets/worldmap/biomes/<biome>.png` | The snow and forest sheets. | builder only |
| `data/worldmap/biomes/<biome>.json` | Their descriptors. | builder only |
| `tools/build_biome_sheets.gd` | The builder. | |
| `checks/worldmap/probe_biome_sheets.gd` | The probe, registered in `checks/manifests/biome_sheets.json`. | |

Never hand-edit the snow or forest sheet or descriptor. Fix the picks, `props.json` or
the builder and rebuild; the probe fails a sheet that differs from a fresh build.

## The desert sheet

`HAND_PAINTED` in `tools/build_biome_sheets.gd` lists the biomes painted by hand. The
builder refuses them, `--out` included, and the probe stops comparing them with the
source map. Desert is the only one. It has no picks file any more, and its entries in
`props.json` only record where the pieces came from.

**Repainting a piece** needs nothing else, as long as it keeps inside its entry's box
and uses colours that `data/worldmap/palette.json` lists. A new colour is added there
first, with its shadow partner.

**Adding a piece:** paint it in free cells on a transparent background, without moving
anything, and add an entry to `desert.json`. A piece made on the sheet has no place in
the source map, so instead of `SOURCE` its entry has `MADE_FROM`, the `ID` of the
entry it was made from. No entry uses it at present.

Never add a piece Henri has not painted or asked for. The level button was once split
into two extra pieces, a closed top and a strip of rim, and he had them removed: the
solid is built from his drawing, `desert.road_stop`, alone.

**Standing a drawing up:** an entry's `FOLD` says which of its pixels lie flat and which
stand, for drawing it as a solid. See section 14 of `docs/WORLDMAP_DESIGN.md`. It counts
pixels from the drawing's top left corner, so after a repaint that moves a roof or a wall,
measure it again.

Any script that adds to the sheet compares the file's hash with the one it read right
before writing, because Henri may have it open. Afterwards, check that only the new
cells differ.

`SOURCE`, `COLOURS`, `COUNT` and `PAINTED` in `desert.json` are a record of the first
cut. Nothing keeps them in step with later edits, so do not rely on them.
`SOURCE_SHA256` is gone, because the sheet cannot go stale.

## Rebuilding snow and forest

```
./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://tools/build_biome_sheets.gd -- <biome>
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter biome_sheets
```

The builder reads `data/worldmap/biomes/<biome>.picks.json`, `props.json` and the
source, writes the sheet and descriptor, prints the tile counts, and exits non-zero
without writing anything on any input error. Two options serve fixtures and
previews: `--in <dir>` reads the picks and `props.json` from another directory, and
`--out <dir>` writes both outputs there. Keep those under `debug/`, which is
ignored. The probe takes `-- --dir <dir>` to check such a directory instead of
`data/worldmap/biomes`.

If the source is ever replaced, both built sheets go stale: their descriptors record
the source's SHA-256 and the probe compares it.

The source folder carries a `.gdignore`. Godot does not import the source as a
texture; the builder and probe decode the PNG from its raw bytes.

## Inputs

**Props**, `data/worldmap/biomes/props.json`:

```json
{
  "SOURCE": "res://assets/worldmap/source/tilesource.png",
  "PROPS": [
    {"ID": "desert.tower", "BIOME": "desert", "LABEL": "tower",
     "RECT": [601, 266, 12, 13], "KEEP": ["..####......", "..."], "FOOT": [5, 12]}
  ]
}
```

- `RECT` is the source box `[x, y, w, h]`, origin top left. `KEEP` has one string
  per row of `RECT`, `w` characters each: `#` keeps the source pixel, `.` makes it
  transparent. Painted shadows, the pasted background box and neighbours' pixels
  are `.`, because the game casts its own shadows. A kept pixel must be opaque.
- `FOOT` is the pixel, relative to `RECT`, where the prop meets the ground.
- `ID` starts with `<BIOME>.`, and `BIOME` is `desert`, `snow` or `forest`. A
  piece used by two biomes appears twice, once per biome. `LABEL` is a working
  description, not a name.

**Picks**, `data/worldmap/biomes/<biome>.picks.json`:

```json
{
  "BIOME": "<biome>",
  "GROUND_AREAS": [[496, 32, 720, 544]],
  "DECALS": [{"LABEL": "dunes", "CELLS": [[608, 144], [624, 144]]}]
}
```

- Every fully opaque 16 px cell inside a ground area is a ground candidate. Areas
  are 16 px aligned on all four numbers and may overlap.
- `DECALS` lists 16 px aligned cell origins per decal kind. Labels must differ
  after slugging (`road dots` becomes `road_dots`).
- Props come from `props.json` filtered by `BIOME`, never from the picks.

**Cells to keep out of ground areas.** There is no exclude list: to leave a cell
out, split the area around it into several rects. Leave out two kinds of cell:

- **Another biome's land.** A ground area covers its biome and the borders it
  shares with others, not a patch of another biome inside the same rect. The
  forest areas skip the orange-ledge cells of the sand plateau at 1088,704,
  which belong to the desert's landforms.
- **Cells under a sprite drawn in ground colours.** Paint-out (below) scores a
  donor by how many of the dirty cel's ground-coloured pixels it reproduces, so a
  body drawn in `00a808`, `0b696a` or `54d8d8` comes back as terrain: palms and
  broadleaf trees become bush checkers, a peak's green face a bush corner, the
  teal house a bank line, the shrine's pool a river strip. After changing the
  picks, look at every ground entry whose `PAINTED` is not empty (only those can
  hold an invented tile) and leave its source cell out if the tile is not real
  terrain. Ledge cells under towers, canal locks and road stops on rivers, and
  stepping stones over water give believable terrain and stay.

## Sheet layout

Tiles are 16 px (the tile law, `WORLDMAP_DESIGN.md` §1), 16 columns wide. Three
sections run top to bottom, each starting on a fresh row:

1. **Ground.** Painted out (below) and deduplicated by exact pixels. Tiles are
   grouped by the ground colours they hold, bank colours aside, and every group
   starts its own row. Groups run from one colour to many, then in the order sand
   `ffd363`, ledge `e69900`, grass `bdd106`, bush `00a808`, snow ground `ccffca`,
   river `54d8d8`, sea `37aeae`. Inside a group the most frequent tile comes first.
2. **Decals.** One row (or more) per decal kind, in picks order. Identical tiles of
   one kind are merged.
3. **Props.** In `props.json` order, shelf-packed left to right. A prop takes
   `ceil(w/16) x ceil(h/16)` cells. Inside that span its `FOOT` sits on the
   bottom-centre pixel (column `span_px / 2`, the bottom row), and the frame is
   clamped to stay inside the span.

Everything outside an entry is transparent. Every pixel is fully opaque or fully
transparent. Every opaque colour of a built sheet occurs in the source; every one of
the desert sheet is listed in `data/worldmap/palette.json`.

## Descriptor

Abridged, as the builder writes it; one entry of each kind:

```json
{
	"BIOME": "desert",
	"SHEET": "res://assets/worldmap/biomes/desert.png",
	"SOURCE": "res://assets/worldmap/source/tilesource.png",
	"SOURCE_SHA256": "…",
	"TILE": 16,
	"COLUMNS": 16,
	"ROWS": 25,
	"SECTIONS": [
		{"KIND":"ground","FIRST_ROW":0,"ROWS":20},
		{"KIND":"decal","FIRST_ROW":20,"ROWS":3},
		{"KIND":"prop","FIRST_ROW":23,"ROWS":2}
	],
	"ENTRIES": [
		{"ID":"desert.ground.000","KIND":"ground","CELL":[0,0],"SPAN":[1,1],"SOURCE":[896,48],"COLOURS":["ffd363"],"COUNT":646,"PAINTED":[]},
		{"ID":"desert.decal.dunes.0","KIND":"decal","LABEL":"dunes","CELL":[0,20],"SPAN":[1,1],"SOURCE":[608,144],"COUNT":1},
		{"ID":"desert.tower","KIND":"prop","LABEL":"tower","CELL":[0,23],"SPAN":[1,1],"SOURCE":[601,266],"FRAME":[6,371,6,13],"FOOT":[2,12]}
	]
}
```

All coordinates are integers. `CELL` and `SPAN` are in tiles; `SOURCE` is in source
pixels; `FRAME` is in sheet pixels.

| Field | Kinds | Meaning |
|---|---|---|
| `ID` | all | `<biome>.ground.<nnn>`, `<biome>.decal.<label slug>.<n>`, or the prop's own ID. Ground and decal numbers follow sheet order and shift when the picks change. |
| `CELL`, `SPAN` | all | Top-left tile and size in tiles. |
| `SOURCE` | all | Ground and decal: the source cell the tile was cut from. Prop: the `RECT` origin. |
| `MADE_FROM` | desert only | In place of `SOURCE`: the entry this piece was made from on the sheet. |
| `COLOURS` | ground | Every colour in the tile, in the group order above, bank colours last. |
| `COUNT` | ground, decal | How many picked cells produced this exact tile. |
| `PAINTED` | ground | `[qx, qy, x, y]` per 8 px cel replaced in paint-out: the cel's offset in the tile (0 or 8 each) and the source origin of its donor cel. Empty for an untouched tile. |
| `LABEL` | decal, prop | The working description from the picks or `props.json`. |
| `FRAME` | prop | Where `RECT` landed on the sheet, `[x, y, w, h]`. |
| `FOOT` | prop | As in `props.json`, relative to `FRAME`. |

For a ground tile, the representative `SOURCE` is the occurrence with the fewest
painted cels, then the first in reading order.

## Paint-out

The source paints props, roads and marks straight onto the ground, so a ground cell
must have them removed. The art is on the 8 px cel grid and its ground is made of a
small set of cels (37 distinct clean ones in the whole source), so paint-out works
per cel.

**Which pixels are foreign.** A pixel is ground when its colour is one of `ffd363`,
`37aeae`, `54d8d8`, `bdd106`, `ccffca`, `00a808`, `0b696a`, with two colours
decided by their surroundings:

- `e69900` is ledge terrain and ink at once. A 4-connected `e69900` component is a
  ledge when it meets ground other than sand along at least 8 pixel edges. Real
  ledges meet water or grass along a whole cel side (16 to 30 edges); dune strokes,
  sand shadows and prop shading meet it on 3 at most.
- `021500` is sprite outline ink, and also the bank line on some river corners. An
  8-connected `021500` component is a bank line when it touches water and touches
  nothing but ground. Sprite outlines always touch a sprite colour.

Every other colour is foreign, including the pasted-background colour `ffd262`. It
is never ground and never a decal; under paint-out it ends up as sand because sand
is the donor that matches around it.

**Clean cels and donors.** A cel is clean when none of its pixels is foreign. The
donor library is every distinct clean cel that lies in a fully opaque 16 px cell and
holds at least one colour other than the bank colours. That keeps out the palette
swatch's isolated squares and the dark teal block under the jar at 1550,686.

A dirty cel is replaced **whole** by the library cel that scores highest: 4 points
for each of the dirty cel's own ground pixels it reproduces, plus 1 for each pixel
on the cel's border that continues a ground pixel just outside. Ties go to the more
frequent cel, then to the earlier one in reading order. A cel fully covered by a
sprite is decided by its border alone. Under the canal lock at 824,304 this gives
sand, from the sand on both sides, and the bank line in the cel below stays
untouched because that cel is clean.

Only foreign pixels mark a cel dirty, but the replacement is whole because sprites
are drawn partly in ground colours: pine and broadleaf bodies in `00a808`, house
outlines in `0b696a`, sand inside sprites. Keeping a dirty cel's "ground" pixels
would keep that residue. The cost is that a covered cel's ground is approximated by
the nearest clean cel. The builder prints how many painted cels differ from their
donor in visible ground-coloured pixels. Most of those differences are sprite bodies
that were removed correctly. The count does not single out bodies the donor
reproduced as terrain; "Cells to keep out of ground areas" under Inputs says how to
find those.

So every 8 px cel of every ground tile is a clean cel of the source: either the one
at its own position or the donor that `PAINTED` names.

**Decal pixels.** A decal tile keeps the foreign pixels of its picked cell and drops
`ffd262` and any pixel a `props.json` prop keeps (any biome). Everything else becomes
transparent, so the decal holds only the marks. A picked cell with no such pixel is
an error.

## What the probe checks

`checks/worldmap/probe_biome_sheets.gd` checks every descriptor in
`data/worldmap/biomes/`, and fails any PNG in `assets/worldmap/biomes/` that has no
descriptor:

- Shape. The PNG matches `COLUMNS` x `ROWS`, and the sections run ground, decal,
  prop with no gap. Entries stay inside the grid and their own section and never
  overlap. No entry is empty, and no opaque pixel lies outside every entry.
- Palette. Every pixel is fully opaque or fully clear, in a colour the source holds
  (desert: a colour `palette.json` lists).
- Desert only. A ground tile has no hole, no prop pixel lies outside its `FRAME`, `FOOT`
  is inside `FRAME`, and `MADE_FROM` names another entry of the sheet.
- Snow and forest only: trace. Each ground cel equals its source cel or its named donor, and that cel is
  clean. Each decal pixel equals the source pixel. Each prop span is exactly `RECT`
  under `KEEP` at `FRAME`, its `FOOT` matches, and every prop of the biome is on the
  sheet once.
- Snow and forest only: rebuild. A fresh build from the picks, `props.json` and the source gives the same
  PNG bytes and the same descriptor text.

With no sheet present it still decodes the source, runs the classifier and
validates `props.json`, then passes with a note.
