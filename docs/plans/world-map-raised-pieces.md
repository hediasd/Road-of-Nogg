# World map: the button and the buildings, raised from Henri's own drawings

2026-12-25. Follows `world-map-rework.md`. Henri saw that the level button was not his
drawing and said: "Use my authored art, NEVER build art without asking approval", and to
pick the buildings from the tilesheet and raise them in 3D "as we were doing before",
meaning the look he approved on 2026-12-16. Graphics only.

## Outcome

- The button is built from `desert.road_stop` exactly as Henri painted it. The two parts
  made by an agent are off the sheet.
- The town's buildings stand up in 3D, each from its own drawing on `desert.png`.
- From the default camera both look like the painted art. When the camera tilts, they are
  solid.

## The rule every item obeys

**No art is made.** No pixel is added to, changed on or recoloured on the sheet, except
removing the two parts named in RAISE-1. No colour is typed in code. Every visible surface
samples opaque pixels of the piece's own drawing. Surfaces the drawing does not show (the
sides and back) repeat the drawing's own edge pixels, as in the approved prototype. If a
piece cannot be raised without a pixel that is not on the sheet, leave that piece flat,
finish the rest and report it. Do not fill the gap.

## Approved look (2026-12-16; also in `BACKLOG.md`, "Stand the world map's props up in 3D")

- Boxes: roof rows lie flat on top, wall rows stand at the base line. A wall painted
  `rows` high stands `rows / 16 x tan(60 degrees)` tall, so the default 60 degree camera
  shows the painted pixels.
- Towers, and both halves of the twin tower: 12-sided cylinders, wall art projected
  straight on, the painted ring as the lid, open onto a floor 2 px down in the drawing's
  own `e69900`.
- Shrine (the pool building): the pool lies flat in a 2 px basin; the small house behind
  it is a box of its own.
- `debug/fold/fold_proto.gd` (git-ignored, read it, do not ship it) has the numbers:
  `FOLDS`, `_box`, `_cylinder`. Its twin tower numbers are older than Henri's repaint in
  commit 7cab1c7: measure that one again on the present sheet.

## Items

### RAISE-1 — Build the button from the painted button

**Model:** Opus 5 / GPT Sol

**Model rationale:** Turning an 8x8 drawing into a solid without adding or losing a pixel
is a geometry judgement, and the item removes pixels from a sheet Henri paints.

**Depends on:** nothing.

**Touches:**
- `assets/worldmap/biomes/desert.png`, `data/worldmap/biomes/desert.json`
- `data/worldmap/maps/world_map.json`
- `worldmap/WorldMapSheetLayout.gd`, `worldmap/WorldMapPieces.gd`
- `checks/worldmap/probe_world_map_layout.gd`, `checks/worldmap/probe_world_map_screen.gd`
- `checks/worldmap/capture_world_map_screen.gd`
- `docs/WORLDMAP_DESIGN.md`, `docs/BIOME_SHEETS.md`

**End state:** Buttons name `desert.road_stop` and nothing else. The solid follows the
drawing's stepped pixel outline, with every painted pixel whole, the yellow-orange corners
included. The cream area is the top; the painted rim pixels are the front of the side. The
rim is one row, so the side stands `tan(60 degrees)` px. `desert.road_stop_top` and
`desert.road_stop_side` are gone from the sheet and descriptor.

**Implementation:** Before touching the sheet, check that it still equals the committed
one and that cells (14,23) and (15,23) hold only what commit 2b5ad7c added. If Henri has
painted there or the file has changed, leave the sheet alone and report. Afterwards the
sheet must equal the one in commit 7cab1c7 pixel for pixel. Keep `button(id)`.

**Validation:**
- Self-contained: that pixel comparison; both world map probes and the biome sheet probe,
  side by side.
- Deferred: the comparison in RAISE-2.

### RAISE-2 — Raise the buildings

**Model:** Opus 5 / GPT Sol

**Model rationale:** Seven differently shaped drawings, one of them repainted since the
prototype, must become solids that still match the painted art.

**Depends on:** RAISE-1 (same files; one lane, one session).

**Touches:** everything in RAISE-1 except `desert.png` and `docs/BIOME_SHEETS.md`, plus
- `worldmap/WorldMapBuildings.gd` (new, + `.uid`)
- `worldmap/WorldMapScreen.gd`
- `BACKLOG.md` (only "Stand the world map's props up in 3D")

**End state:** `desert.tower`, `desert.twin_tower`, `desert.long_house`,
`desert.wide_house`, `desert.hut`, `desert.teal_house` and `desert.shrine` can be raised,
and every one placed on the map is. They are out of the ground picture, with whole ground
beneath them. How a drawing folds is data in the descriptor, not a branch in code. Rocks,
peaks, plants and the canal lock stay flat. The backlog entry keeps only what is not built.

**Implementation:** Use the pieces' shader and `matchGround`, unedited where possible, so
fog and tint agree with the ground. Shared ground and prop shaders and scripts stay
untouched. Transparent pixels inside a drawing (the twin tower's rings, the long house's
windows) showed ground before: decide what is behind each from the approved look above, and
list each case in the commit body.

**Risk:** neighbouring buildings are close; check none cuts into another.

**Validation:**
- Self-contained: the probes of RAISE-1, side by side.
- Deferred, pass or fail: a large render from the default 60 degree camera of each raised
  piece beside the same drawing laid flat, showing the same painted pixels in the same
  order, none missing and no colour that is not in the drawing. Then pictures for Henri:
  default view, a 40 degree tilt, the town close up, and the button next to his drawing
  enlarged. `probe_art_from_assets` is known to fail on `WorldMapSheetLayout.gd`, which
  waits for Henri: do not change that probe, and add nothing new that it flags.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | RAISE-1, then RAISE-2 | one session, one lane; validation folded, since its acceptance is pass or fail. Henri judges the look |

## Deliberately excluded

- Mountains, plants and the canal lock. Henri named the buildings.
- Shadows cast by the buildings.
- Clicking a button, and the map-to-battle transition.
