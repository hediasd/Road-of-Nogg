# World map rework: the graphics

2026-12-25. Henri picked the small desert map composed from his tilesheet as the
game's **world map**. This cycle removes the road system built on it (stops, route,
company token, company panel, battles launched from the panel), draws the dotted path
and the round level buttons as their own pieces, and makes the map read Henri's sheet
directly. It is graphics only. How the map leads into a formation battle is planned
separately, once Henri is satisfied with how this looks.

## Outcome

- Starting the project shows the world map filling the window: no panel, no company,
  no coloured stops or grey route lines.
- Every pixel comes from `assets/worldmap/biomes/desert.png` while the game runs. A
  change Henri saves to the sheet shows up without rebuilding any picture.
- The dotted path is a set of flat sprites with transparent backgrounds, lying just
  above the ground.
- Each level button is a low, round 3D object: Henri's cream disc on top, his orange
  rim around the side.
- The road system is gone from the code, data, checks and docs.

## Henri's decisions

- This map is called "world map" from now on.
- The levels and path system goes, and so does the screen with SETUP and TRAVEL AND
  FIGHT.
- The button becomes a 3D object. The path becomes a separate flat sprite on top of
  the ground.
- Nothing may be cut from the sheet into a derived picture. When a part is missing, the
  sheet itself is edited: the part is separated from its ground and given a transparent
  background. He allowed small edits of the sheet for this.

## Defaults chosen (overrule any of them)

- The four buttons and the path stay where they are painted today. They do nothing when
  clicked in this cycle.
- Houses, towers, rocks and plants stay flat. Raising them has its own backlog entry.
- Clouds stay off and the framing stays that of the old road screen, centred on the
  whole window now that no panel covers the east side.
- The button is 12-sided, like the towers Henri approved on 2026-12-16, and stands 2 map
  pixels tall. WMAP-3 also renders 1 and 3 pixels for him to compare.
- Button and path never take shadow or cloud shadow. `data/worldmap/palette.json`
  already says so: they are overworld items, not terrain.
- The Belief, level-up and ascension code goes with the road, because only the road uses
  it. Its written rules stay in `docs/GAME_DESIGN.md`, marked as not built. **Henri
  confirms this before WMAP-4 runs.**
- The old viewer `scenes/WorldMapDebugScene.tscn` and the `temp2` regions stay.

## Present-state facts an executing agent must not "fix"

- `assets/worldmap/biomes/desert.png` has an edit by Henri that is not committed: 71
  pixels of the twin tower, inside (16,378)-(30,399). It is his work. Never restore or
  rebuild over it.
- Because of that edit `probe_biome_sheets` fails today, with 2 failures, both about
  desert. The old contract ("never hand-edit a sheet") is what is wrong, not the sheet.
- `assets/worldmap/regions/desert_sketch.png` is a composed picture with the path, the
  buttons and every prop baked in. It shows the twin tower from before Henri's edit.
- The sheet already holds the path dots (`desert.decal.road_dots.0` to `.2`, cells
  (0..2, 21)) and the button (`desert.road_stop`, frame (213,376,8,8)) on transparent
  backgrounds. Only the button needs splitting.
- `user://road/` may hold a save from the old road. Leave it alone.

## Items

### WMAP-1 — Make Henri's desert sheet the source, and split the button into top and side

**Model:** Opus 5 / GPT Sol

**Model rationale:** It reverses a contract that a builder, a probe and a document all
enforce, and it edits a file Henri paints, where a mistake loses his work.

**Depends on:** nothing.

**Touches:**
- `assets/worldmap/biomes/desert.png`
- `data/worldmap/biomes/desert.json`
- `data/worldmap/biomes/desert.picks.json`
- `tools/build_biome_sheets.gd`
- `checks/worldmap/probe_biome_sheets.gd`
- `docs/BIOME_SHEETS.md`

**End state:** Henri's twin tower edit is committed. The builder can no longer write the
desert sheet or its descriptor. The sheet holds two new entries, `desert.road_stop_top`
and `desert.road_stop_side`, on transparent backgrounds. `probe_biome_sheets` passes, and
snow and forest are still checked exactly as before.

**Implementation:**
- Commit Henri's sheet first, alone and unchanged, before any other edit. This item
  therefore has two commits; both carry the trailer.
- Put the parts in the free cells (14,23) and (15,23). Move no existing pixel: Henri may
  have the file open in Aseprite, so check the file's hash again right before writing.
- Top, 8x8: the painted disc without its rim. Rows 0 to 4 stay. Rows 5, 6 and 7 become
  copies of rows 2, 1 and 0, so the circle closes using only his pixels.
- Side: a strip 8 wide and 2 tall in the painted rim colour, `d36614`.
- Keep the original `desert.road_stop`, so Henri can compare them and nothing is lost.
- Descriptor entries for the new parts have no source cell. Decide how the descriptor
  and probe mark parts that were made on the sheet, and say why in the commit body.
- For desert the probe must still catch what a hand edit can break: size, overlapping
  entries, pixels outside every entry, half-transparent pixels, colours missing from
  `palette.json`. It stops comparing desert with the source map.

**Risk:** losing Henri's edit. Compare the finished file with his version: only cells
(14,23) and (15,23) may differ. Put that comparison in the commit body.

**Validation:**
- Self-contained: that pixel comparison; `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter biome_sheets`.

### WMAP-2 — Lay the world map out as data, and put the ground together from the sheet

**Model:** Opus 5 / GPT Sol

**Model rationale:** It adds a new kind of region to the catalog every map scene loads
through, and the data format it settles is what the battle transition will build on.

**Depends on:** WMAP-1.

**Touches:**
- `data/worldmap/maps/world_map.json` (new)
- `worldmap/WorldMapSheetLayout.gd` (new, + `.uid`)
- `worldmap/WorldMapRegionCatalog.gd`
- `data/worldmap/regions.json`
- `assets/worldmap/regions/desert_sketch.png` (+ `.import`, deleted)
- `tools/compose_desert_sketch.py` (deleted)
- `data/roads.json` (the `REGION` of `desert_sketch_road` only)
- `checks/worldmap/probe_world_map_layout.gd` (new, + `.uid`)
- `checks/manifests/worldmap.json`
- `docs/WORLDMAP_DESIGN.md`

**End state:** Region `world_map` replaces `desert_sketch`. Its layout file says which
sheet piece goes where, in separate lists for ground, decals, props, path and buttons.
Loading the region puts ground, decals and props together in memory from `desert.png`.
Path and buttons are handed over as positions and are not in the ground picture. Nothing
writes a picture to disk.

**Implementation:**
- The tension: `loadRegion` returns one texture, and ground, props, shadow partners and
  palette all read it. Keep that return shape, so painted and authored regions and every
  existing caller are untouched. How the new kind fits in is this item's decision.
- `tools/compose_desert_sketch.py` is where the present layout comes from. Convert its
  result once into the layout file, then delete it. Ground is laid out in 8 px cels, each
  a quarter of a sheet tile.
- Refer to props, decals, path and buttons by their descriptor `ID`, not by pixel.
- A change saved to the sheet must reach the map the next time it loads, with no other
  step.
- Fail loudly on an unknown ID, a cel outside the sheet or a missing cel.
- Keep `docs/WORLDMAP_DESIGN.md` section 1, the tile law.

**Risk:** a silent change to the ground. Before deleting `desert_sketch.png`, compare it
with the assembled ground. Only the path, the four buttons and the twin tower may differ.
Record the counts in the commit body.

**Validation:**
- Self-contained: that comparison; the new probe (marker `WORLD MAP LAYOUT OK`), which
  loads the region, checks 256x176 px and 16x11 tiles, and proves with an unknown ID that
  a bad layout is refused; `probe_tile_law`; `probe_road_scene`, which still exists here.
  The three probes are independent: run them side by side.

### WMAP-3 — Draw the path flat and the buttons in 3D, and open the game on the map

**Model:** Opus 5 / GPT Sol

**Model rationale:** Whether an 8-pixel button reads as solid at this camera is a
judgement about looks, and the pieces must agree with the ground's fog and tint without
changing any shared shader.

**Depends on:** WMAP-2.

**Touches:**
- `worldmap/WorldMapPieces.gd` (new, + `.uid`)
- `assets/shaders/worldmap_piece.gdshader` (new, + `.uid`)
- `worldmap/WorldMapScreen.gd` (new, + `.uid`)
- `scenes/WorldMapScreen.tscn` (new)
- `project.godot` (`run/main_scene` only)
- `checks/battle/probe_entrypoints.gd` (`MAIN_SCENE` only)
- `checks/worldmap/probe_world_map_screen.gd` (new, + `.uid`)
- `checks/worldmap/capture_world_map_screen.gd` (new, + `.uid`)
- `checks/manifests/worldmap.json`

**End state:** `scenes/WorldMapScreen.tscn` is the default scene and shows only the map.
Path tiles are flat quads just above the ground, using the sheet with its transparency.
Each button is a 12-sided cylinder with `road_stop_top` as its lid and `road_stop_side`
around it, standing on the ground at its layout position.

**Implementation:**
- Texture both pieces from the sheet with nearest-pixel filtering. One map pixel is 1/16
  of a world unit for them too. No colour may be typed in code: `WorldMapRoadMarkers.gd`
  did that, and it is not a model to copy.
- Fog, distance curve and day tint must match the ground under each piece. Copy what is
  needed from `worldmap_prop.gdshader` into the new shader. Do not edit
  `worldmap_ground.gdshader`, `worldmap_prop.gdshader`, `WorldMapGround.gd` or
  `WorldMapProps.gd`.
- `WorldMapRoadController._loadRegion` shows the order to set the map up in. Take the
  framing from there, without the shift that made room for the panel.
- The path must not flicker against the ground, and must pass under the buttons.
- Keep button nodes reachable by their layout ID, since the battle transition will need
  that. Add no input, state or selection.

**Risk:** at the small render size a low side may shrink to nothing or shimmer. Look at
the pictures enlarged before settling the height.

**Validation:**
- Self-contained: the new probe (marker `WORLD MAP SCREEN OK`): four buttons and every
  path tile of the layout present at their positions, all textured from `desert.png`;
  `probe_entrypoints`.
- Deferred: pictures of the map at the default framing, at a lower camera tilt and close
  up on one button, with button heights of 1, 2 and 3 px.

### WMAP-4 — Remove the road system

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** The files and the end state are fully listed. It is deletion with a
search to prove nothing is left, and no design judgement.

**Depends on:** WMAP-3, and Henri's answer about the Belief code (see Defaults).

**Touches:**
- `road/**` (deleted)
- `content/RoadReferences.gd` (+ `.uid`, deleted)
- `data/roads.json` (deleted)
- `ui/RoadPanel.gd` (+ `.uid`, deleted)
- `worldmap/WorldMapRoadController.gd`, `worldmap/WorldMapRoadMarkers.gd` (+ `.uid`, deleted)
- `scenes/Road.tscn` (deleted)
- `checks/road/**`, `checks/manifests/road.json` (deleted)
- `battle/HexBattleController.gd`, `battle/HexBattleSetupUI.gd`
- `docs/ARCHITECTURE.md`, `docs/DEVELOPMENT.md`, `docs/GAME_DESIGN.md`, `docs/MODULE_MAP.md`
- `docs/plans/first-road.md` (deleted)

**End state:**
- The deleted files are gone.
- In `HexBattleController.gd`: the `ROAD_SCENE` constant, the `roadAvailable` line, the
  `road_requested` connection and `_onRoadRequested` are gone.
- In `HexBattleSetupUI.gd`: `road_requested`, `roadAvailable` and the `RoadButton` block
  are gone.
- `docs/GAME_DESIGN.md`, "The road (first slice)", becomes "Belief, levels and ascension
  (not built)". It keeps the Belief, Level and Ascension paragraphs with their numbers
  written out, and drops the road, field and first-road-content paragraphs.
- The other three documents describe `scenes/WorldMapScreen.tscn` where they described
  the road.

**Implementation:** Delete with `git rm -- <path>`, naming each path. Do **not** touch
`embedded` or `EMBEDDED_LEAVE_LABEL` in `HexBattleController.gd`, nor
`checks/battle/probe_embedded_battle.gd`: that is how one scene hosts a battle, and the
hex battle's own checks use it. Do not touch `WorldMapDebugScene.tscn`, the `temp2`
regions, `docs/plans/formation-battle.md` or anything in `user://`.

**Risk:** a leftover reference that only fails at load.

**Validation:**
- Self-contained: `git grep -nE "RoadState|RoadRules|RoadBattle|RoadSave|RoadReferences|RoadPanel|WorldMapRoad|Road\.tscn|roads\.json|ROAD_SCENE|roadAvailable" -- . ":!docs/plans"` prints nothing.
- Self-contained: these are independent, so run them side by side:
  `probe_entrypoints`, `probe_embedded_battle`, `probe_world_map_screen`, and the
  headless start from `AGENTS.md`, "Running the checks".

### WMAP-5 — Look at the finished map with fresh eyes

**Model:** Opus 5 / GPT Sol

**Model rationale:** Acceptance is how the map looks, judged by someone who did not
build it.

**Depends on:** WMAP-1 to WMAP-4.

**Touches:**
- `worldmap/WorldMapPieces.gd`, `worldmap/WorldMapScreen.gd`, `assets/shaders/worldmap_piece.gdshader` (defects only)
- `BACKLOG.md` (only the entry "Stand the world map's props up in 3D")

**End state:** The pictures were looked at enlarged: buttons read as solid, path dots are
whole and evenly spaced, no flicker, seam or leftover dot in the ground, and the colours
are the sheet's own. The world map and biome probes pass. The backlog entry says the map
is now the real one, so raising the props no longer waits for that.

**Implementation:** Render with
`powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/worldmap/capture_world_map_screen.gd`.
Fix defects here. Return the pictures to the orchestrator, which shows them to Henri with
the three button heights. The cycle closes when Henri says the map looks right.

**Risk:** approving a picture that is right only at the default camera tilt.

**Validation:**
- Self-contained: `run_probe_sweep.ps1` with `-Filter biome_sheets` and `-Filter world_map`, side by side.
- Deferred: the picture review above, then Henri's own look with F5.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | WMAP-1 | the sheet everything else reads |
| 2 | WMAP-2 | needs the new sheet parts |
| 3 | WMAP-3 | needs the layout |
| 4 | WMAP-4 | the new scene must exist before the old one goes |
| 5 | WMAP-5 | validation, standalone: a judgement of looks |

Four implementation items, so no scheduled convergence review.

## Deliberately excluded

- Clicking a button, moving on the map, any progress, and starting a battle. That is the
  next plan.
- Raising houses, towers and mountains.
- Names for the map, the town or the levels. They are Henri's to give.
- A shadow under the buttons. If they look like they float, WMAP-5 reports it and Henri
  decides.
