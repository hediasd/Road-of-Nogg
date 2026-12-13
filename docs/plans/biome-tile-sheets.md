# Biome tile sheets

Opened 2026-12-13. Henri supplied `tilesource.png`, a 1592x800 hand-painted world
map in the `temp2` art style (`temp2.png` is a crop of its south-west islands).
This cycle cuts its usable art into **exactly three organised sheets, one per
biome: desert, snow and forest**, each a PNG plus a JSON descriptor. It does not
wire the sheets into any running system, build regions from them, touch clouds,
or touch the set-aside world map editor (`map_editor/`) or anything hex.

## Outcome

- `assets/worldmap/biomes/desert.png`, `snow.png`, `forest.png` exist, each with a
  descriptor `data/worldmap/biomes/<biome>.json`, all produced by one builder,
  `tools/build_biome_sheets.gd`, from committed inputs.
- Every sheet is on the 16 px tile grid and holds three sections in order: ground
  tiles (props and decals painted out, deduplicated), decal tiles (transparent
  overlays), props (cleaned standing sprites, painted shadows removed).
- `checks/worldmap/probe_biome_sheets.gd` passes for all three sheets and is
  registered in `checks/manifests/biome_sheets.json`.
- `docs/BIOME_SHEETS.md` documents the sheet contract and how to rebuild.

## Decisions (Henri, 2026-12-13)

- Three sheets only: desert, snow, forest. No separate props, decals or clouds
  sheets.
- Painted shadows are removed from props: the game casts its own
  (`docs/WORLDMAP_DESIGN.md` §9-10). The source keeps them.
- The original is kept untouched at `assets/worldmap/source/tilesource.png`
  (committed with this file; sha256
  `aae95a7b5f5ab44daab67dcf2471ada29d6f0e23096682e6761087d98020bcf1`).

## Defaults (chosen by the plan author; Henri may overrule)

- Folder `assets/worldmap/biomes/`, **not** `assets/worldmap/tilesets/`:
  `map_editor/WorldMapTilesetCatalog.gd` auto-discovers sheets in `tilesets/`
  (`SHEET_DIR`), and these must not entangle with the set-aside editor. Likewise
  descriptors go in `data/worldmap/biomes/`, not `data/tilesets/`.
- Each sheet is self-contained: a piece used by two biomes (the peak, road
  stops) appears in both, under a per-biome ID.
- Left out: the clouds and the palette swatch (west of x=430 and at 700,38), the
  walled moat isle (830,46), the jar on dark teal (1550,686), the green plot
  (1494,334), and the three faded icons drawn over the pines at 1054,262
  (they read as ghosted map-legend marks, not props).
- Groves, rock clusters and pine clusters are placements of single sprites, so
  only singles are cut.
- Labels such as `tower` or `shrine` are working descriptions, not names. Naming
  is Henri's; no item invents a name.

## Present-state facts an executing agent must not "fix"

Measured from the source at authoring time:

- **Grid.** The art is on the 8 px cel grid; terrain blocks mostly align to 16 px
  (colour changes at x%16==0 outnumber x%16==8 about 1.6:1). That is the tile law
  (`docs/WORLDMAP_DESIGN.md` §1): 16 px tile, 8 px cel. Props are placed on 8 px
  points, off the 16 px grid.
- **Ground colours:** `ffd363` sand, `37aeae` sea, `54d8d8` river, `bdd106` grass,
  `ccffca` snow ground, `00a808` dark bush. `0b696a` draws the 1-2 px bank line on
  the top edge of water. `e69900` is both terrain (8 px orange cliff ledges under
  raised sand on the islands) and ink (dune strokes, prop shading, sand shadows).
- **Pasted-sprite backgrounds.** `ffd262` (one step off sand) occurs only around
  props (palm, scrub, shrine, canal lock, long house, road stops): those sprites
  were pasted with their own background box. It is not a ground colour.
- **Twin palettes, kept as is.** `f6fff6`/`08696a` (shrine, canal lock, ripples)
  sit beside `f5fff5`/`0b696a` (houses). Do not merge them.
- **Painted shadows depend on the ground below.** On sand they are `e69900` to the
  lower right of the body (tower, houses, rock); on grass `5f7b12` (broadleaf);
  on snow `89d689` (pine). `e69900` is also inside bodies as shading and
  outlines, so no colour rule alone separates shadow from body.
- **Road stops have two colourings:** on sand `f8f6d8`/`eba514`/`d36614`, on grass
  `eaf5c6`/`dda502`/`c56502`. Road dots on sand are `d36614`, 4 px per 16 px cell.
- `peak` at 1073,290 and at 1265,450 are the same sprite (identical colour counts).
- 8 px cels: 193 unique in the whole image. 16 px tiles: 438 unique of 1840, high
  only because props are painted across tiles.

Coordinates below are source pixels, `[x, y, w, h]` with the origin top left.

## Shared formats (fixed by this plan; BIO-1 and BIO-2 build against them)

**Props catalogue**, `data/worldmap/biomes/props.json`, owned by BIO-2:

```json
{
  "SOURCE": "res://assets/worldmap/source/tilesource.png",
  "PROPS": [
    {
      "ID": "desert.tower",
      "BIOME": "desert",
      "LABEL": "tower",
      "RECT": [601, 266, 12, 13],
      "KEEP": ["..####......", "..."],
      "FOOT": [5, 12]
    }
  ]
}
```

- `RECT` is the source box. `KEEP` has one string per row of `RECT`, `w`
  characters each: `#` keeps the source pixel, `.` makes it transparent. The
  painted shadow, pasted background and any neighbour's pixels are `.`.
- `FOOT` is the pixel, relative to `RECT`, where the prop meets the ground.
- `ID` is `<biome>.<label>`. `BIOME` is `desert`, `snow` or `forest`.

**Biome picks**, `data/worldmap/biomes/<biome>.picks.json`, one per biome item:

```json
{
  "BIOME": "desert",
  "GROUND_AREAS": [[496, 32, 720, 544]],
  "DECALS": [
    {"LABEL": "dunes", "CELLS": [[608, 144], [624, 144]]}
  ]
}
```

- `GROUND_AREAS` are 16 px aligned rects; every fully opaque 16 px cell inside one
  is a ground candidate. `DECALS` list 16 px cell origins per decal kind.
- Props come from `props.json` filtered by `BIOME`, not from the picks file.

**Builder command** (BIO-1 must implement exactly this interface):

```
./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://tools/build_biome_sheets.gd -- <biome>
```

It reads `data/worldmap/biomes/<biome>.picks.json`, `props.json` and the source,
and writes `assets/worldmap/biomes/<biome>.png` and
`data/worldmap/biomes/<biome>.json`. It exits non-zero on any error.

## Items

### BIO-1 — Builder, sheet contract and probe

**Model:** Opus 5 / GPT Sol

**Model rationale:** This item decides the sheet layout and descriptor schema
that three later items and any future consumer depend on, plus the rule for
painting props and decals out of ground cells, where no colour rule is clean
(`e69900` is both ledge terrain and ink, bank lines are thin). Those are
judgement calls with a boundary impact, not a spec to transcribe.

**Depends on:** none (the source is committed with this file).

**Touches:**
- `tools/build_biome_sheets.gd`, `tools/build_biome_sheets.gd.uid`
- `checks/worldmap/probe_biome_sheets.gd`, `checks/worldmap/probe_biome_sheets.gd.uid`
- `checks/manifests/biome_sheets.json` (new)
- `assets/worldmap/source/tilesource.png.import` or `assets/worldmap/source/.gdignore`
- `docs/BIOME_SHEETS.md` (new)
- `docs/README.md` (one index row)

**End state:** The builder command above works for any biome with a picks file,
and the probe checks every biome sheet that exists. `docs/BIOME_SHEETS.md`
states the contract. The builder has been proved on fixture inputs, and no file
under `assets/worldmap/biomes/` or `data/worldmap/biomes/` exists from this item.

**Implementation (brief):**
- The problem: turn picks, `props.json` and the source into one 16 px sheet per
  biome with three sections, ground then decals then props, and a descriptor a
  future consumer can read without the source.
- Fixed by the plan: the input formats and command above, and the three
  sections in that order. A prop takes `ceil(w/16) x ceil(h/16)` cells. The
  descriptor must give, per entry, at least `ID`, `KIND`
  (`ground`/`decal`/`prop`), `CELL`, `SPAN`, its source origin, and `FOOT` for
  props. The descriptor shape beyond that is yours.
- Yours to decide, with reasoning in the commit body:
  - **Painting out.** How a ground cell is painted out: which pixels count as
    foreign, and what replaces them. The facts section lists the traps.
  - **Ground tile order.** How ground tiles are deduplicated and ordered so the
    sheet reads as organised, for example by terrain pair.
  - **Decal pixels.** How decal pixels are separated from the ground under them.
  - **Background colour.** Whether `ffd262` becomes sand.
  - **Prop placement.** Where a prop sits inside its span. Bottom-centre on
    `FOOT` is the expectation, unless you find a reason against it.
- The probe must catch, at minimum:
  - the descriptor disagreeing with the PNG (bounds, overlap, empty cells);
  - any opaque pixel whose colour is not in the source;
  - any prop frame that differs from its `RECT` under `KEEP`;
  - any ground or decal tile that cannot be traced to its source cell.
- With no sheet present it must pass with a note, not vacuously hide a crash.
  Mirror an existing headless probe such as `checks/worldmap/probe_tile_law.gd`,
  and print `BIOME SHEETS OK` on success.
- Prove the builder on a fixture picks file and a fixture props entry, written
  under `user://` or `debug/` (ignored). Never write the real biome outputs,
  which BIO-3 to BIO-5 own.
- Decide whether Godot imports the source. A `.gdignore` keeps a 1592x800
  reference out of the texture import, but check that the builder can still read
  it. Commit whichever file results.
- Do not edit `map_editor/`, `data/tilesets/` or `assets/worldmap/tilesets/`, and
  do not reuse `WorldMapTilesetCatalog`.

**Risk:** A paint-out rule that leaves prop residue in ground tiles, or erases
bank lines. Prove it on cells under a canal lock (822,304) and an island ledge
(576,672).

**Validation:**
- Self-contained: the builder succeeds on fixtures; the probe passes on the
  fixtures and fails on a deliberately corrupted copy. Record both in the commit
  body, with the exact probe command:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter biome_sheets`.

### BIO-2 — Clean and catalogue the props

**Model:** Opus 5 / GPT Sol

**Model rationale:** For each of about 20 sprites, it decides which pixels are
painted shadow, which are body shading, and which are a neighbour's. The same
colour (`e69900`) plays both roles in one sprite. That is an art-reading
judgement per prop, and it has to stay consistent across three biomes.

**Depends on:** none (reads only the committed source).

**Touches:**
- `data/worldmap/biomes/props.json` (new)

**End state:** `props.json` follows the shared format and holds exactly the
props below, each with a `KEEP` mask that removes the painted shadow, pasted
background and stray neighbour pixels, and a `FOOT`.

**Implementation (brief):** The search boxes below were measured at authoring
time. Most hold one sprite, but these hold more: hut, canal lock, scrub,
peak_pair, road_stop_grass and broadleaf. Tighten each `RECT` to the prop
itself.

| ID | search box `[x, y, w, h]` | note |
|---|---|---|
| desert.tower | [601, 266, 12, 13] | shadow is the `e69900` blob right of the body |
| desert.twin_tower | [856, 82, 21, 22] | two towers drawn as one sprite |
| desert.long_house | [856, 292, 21, 11] | a road stop starts at y=304; exclude |
| desert.wide_house | [616, 349, 22, 10] | |
| desert.hut | [864, 183, 10, 9] | |
| desert.teal_house | [688, 665, 11, 7] | `temp2`-style house |
| desert.shrine | [816, 192, 21, 15] | |
| desert.canal_lock | [822, 304, 10, 11] | sits on the river |
| desert.rock | [840, 177, 16, 12] | right-side `e69900` is partly body shading |
| desert.peak | [1073, 290, 13, 10] | |
| desert.palm | [936, 344, 8, 8] | crown and trunk are separate components |
| desert.cactus | [761, 280, 6, 7] | stray dune strokes nearby |
| desert.scrub | [768, 288, 8, 8] | |
| desert.road_stop | [820, 208, 8, 8] | sand colouring |
| snow.pine | [1396, 91, 6, 5] | shadow is `89d689` to the right |
| snow.peak_pair | [1436, 213, 38, 27] | pines touch it; exclude them |
| forest.red_hut | [960, 505, 8, 7] | road stop directly below; exclude |
| forest.road_stop | [956, 512, 8, 8] | grass colouring |
| forest.broadleaf | [980, 704, 9, 8] | shadow is `5f7b12` to the right |
| forest.ladder_hut | [950, 782, 18, 18] | broadleaf trees overlap it; keep the hut only |
| forest.peak | [1265, 450, 13, 10] | same sprite as desert.peak |

- Decide per prop what is shadow and what is body. For the hard cases (rock,
  shrine, ladder_hut, peak_pair), state the call in the commit body.
- If a prop cannot be separated cleanly from what overlaps it, leave it out and
  say so in the commit body. Do not repaint pixels: `KEEP` only removes.
- Render a before/after review image of every prop under `debug/` (ignored), and
  look at it before committing.

**Risk:** A shadow left on, or an outline cut off. The validation item judges
both from the sheets.

**Validation:**
- Self-contained: `props.json` parses. Every ID is unique and in the table, every
  `KEEP` has `h` rows of `w` characters, and every `FOOT` is inside its `RECT`.
  Check these with a one-off script and record the result in the commit body.

### BIO-3 — Desert sheet

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** After BIO-1 and BIO-2 this is transcription: write a picks
file with the exact values below, run one command, run one probe. There is
nothing left to decide.

**Depends on:** BIO-1, BIO-2.

**Touches:**
- `data/worldmap/biomes/desert.picks.json`
- `data/worldmap/biomes/desert.json`
- `assets/worldmap/biomes/desert.png`, `assets/worldmap/biomes/desert.png.import`

**End state:** `desert.picks.json` holds exactly the content below. `desert.png`
and `desert.json` are the builder's unedited output, and the probe passes.

```json
{
  "BIOME": "desert",
  "GROUND_AREAS": [[496, 32, 720, 544], [496, 576, 288, 224], [880, 480, 336, 192]],
  "DECALS": [
    {"LABEL": "dunes", "CELLS": [[608, 144], [624, 144], [640, 144], [608, 160], [624, 160], [640, 160], [608, 176]]},
    {"LABEL": "road dots", "CELLS": [[880, 176], [880, 192], [736, 240], [752, 240], [768, 240]]},
    {"LABEL": "water ripples", "CELLS": [[912, 624], [928, 624], [976, 496]]}
  ]
}
```

**Implementation:**
1. Write the file above.
2. Run
   `./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://tools/build_biome_sheets.gd -- desert`.
3. Run
   `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter biome_sheets`.
4. Open `assets/worldmap/biomes/desert.png` and look at it. Record the ground,
   decal and prop counts from the descriptor in the commit body.
5. If the builder or probe fails, do not edit the builder, the probe or
   `props.json` (other items own them). Commit as `wip: BIO-3` with the error
   output in the body.

**Do not:** hand-edit the PNG or the descriptor, or touch the other biomes'
files.

**Risk:** None beyond the builder's own. A count far from expectation (ground
tiles in the hundreds) means paint-out leaked; report it rather than fix it.

**Validation:**
- Self-contained: the probe passes. Record the command and its result.
- Deferred: the sheet's appearance, judged in BIO-6.

### BIO-4 — Snow sheet

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Same transcription as BIO-3 with different values.

**Depends on:** BIO-1, BIO-2.

**Touches:**
- `data/worldmap/biomes/snow.picks.json`
- `data/worldmap/biomes/snow.json`
- `assets/worldmap/biomes/snow.png`, `assets/worldmap/biomes/snow.png.import`

**End state:** as BIO-3, for `snow`, with this picks file:

```json
{
  "BIOME": "snow",
  "GROUND_AREAS": [[1344, 64, 240, 400]],
  "DECALS": [
    {"LABEL": "stepping stones", "CELLS": [[1488, 208], [1504, 208], [1488, 224], [1488, 240]]},
    {"LABEL": "grass tufts", "CELLS": [[1472, 256], [1488, 272]]}
  ]
}
```

**Implementation:** BIO-3's steps 1 to 5, with `snow` for `desert` and
`wip: BIO-4`.

**Do not:** as BIO-3.

**Risk:** as BIO-3.

**Validation:**
- Self-contained: the probe passes. Record the command and its result.
- Deferred: the sheet's appearance, judged in BIO-6.

### BIO-5 — Forest sheet

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Same transcription as BIO-3 with different values.

**Depends on:** BIO-1, BIO-2.

**Touches:**
- `data/worldmap/biomes/forest.picks.json`
- `data/worldmap/biomes/forest.json`
- `assets/worldmap/biomes/forest.png`, `assets/worldmap/biomes/forest.png.import`

**End state:** as BIO-3, for `forest`, with this picks file (forest has no
decals in the source):

```json
{
  "BIOME": "forest",
  "GROUND_AREAS": [[784, 688, 416, 112], [1216, 352, 64, 160]],
  "DECALS": []
}
```

**Implementation:** BIO-3's steps 1 to 5, with `forest` for `desert` and
`wip: BIO-5`.

**Do not:** as BIO-3.

**Risk:** as BIO-3.

**Validation:**
- Self-contained: the probe passes. Record the command and its result.
- Deferred: the sheet's appearance, judged in BIO-6.

### BIO-6 — Validate the three sheets and close the cycle

**Model:** Opus 5 / GPT Sol

**Model rationale:** Acceptance is a fresh-eyes judgement about how cut art
looks: whether shadows are fully gone, outlines intact, and ground tiles free of
residue. The sessions that cut the art cannot fairly make that call about their
own work.

**Depends on:** BIO-1, BIO-2, BIO-3, BIO-4, BIO-5.

**Touches:** every path listed by BIO-1 to BIO-5 (for fixes found here), plus
`docs/plans/biome-tile-sheets.md` (deleted at closure) and `BACKLOG.md` (append
only).

**End state:** each sheet has been checked against the source at 4x zoom, and
any defect has been fixed and rebuilt. The full probe sweep has run, and the
cycle file is deleted.

**Implementation (brief):**
- Render each sheet at 4x beside the matching source areas, under `debug/`, and
  inspect:
  - props: no painted shadow left, no outline lost;
  - ground tiles: no prop or decal residue, and bank lines intact;
  - decals: transparent around the marks;
  - sections in the contracted order.
- Fix defects at their owner's input (`props.json`, a picks file or the builder),
  rebuild, and record each fix in this item's commit body.
- Run the full sweep:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1`.
  Report failures outside this cycle's paths in one line each, without fixing
  them.
- Close the cycle:
  - Delete this file.
  - Append to `BACKLOG.md` only the follow-ups that are verified and actionable
    (a likely one: a consumer that places props from `props.json` on a region).
  - Promote the review image to `docs/sketches/` only if it meets that README's
    bar.
- Playtest list for Henri: open the three PNGs and judge the cut.

**Risk:** Fixing in the wrong layer, for example hand-editing a PNG. Every fix
goes through the builder's inputs.

**Validation:**
- Self-contained: the full sweep and the visual review, both recorded in the
  commit body.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | BIO-1, BIO-2 | builder, probe and docs vs. `props.json` only |
| 2 | BIO-3, BIO-4, BIO-5 | each owns only its own biome's picks, descriptor and PNG |
| 3 | BIO-6 | validation, alone, standalone (appearance judgement) |

Five implementation items: a convergence review after wave 1 (item 2 of 5), by
whoever commits wave 1's last item, before wave 2 is dispatched.

## Deliberately excluded

- Clouds: they have their own sheet and catalog (`WorldMapCloudCatalog`), and
  the source's clouds are painted together with their shadows at 80% opacity.
  That is a separate job if wanted.
- Any consumer: no region, editor or runtime reads the sheets in this cycle.
- `map_editor/`, `data/tilesets/`, `assets/worldmap/tilesets/` and everything hex
  (set aside 2026-12-13).
- Repainting or recolouring art: cutting only removes pixels, it never invents
  them, except where BIO-1's paint-out fills ground under a removed prop.
