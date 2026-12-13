# Square Grid Toggle

2026-12-12. The battle moved from a square grid to a hex grid, and the square
battle was removed from the live code. It survives only as a frozen,
independently runnable zip in `references/square-battle/`, and
`docs/ARCHITECTURE.md` records that the project "exposes no square/hex runtime
toggle". The user now wants to switch between the two whenever they like. They
chose (2026-12-12): **board shape only** — the same battle as today (side turns,
commanders, withdrawal, zone of control, the current HUD and AI) played on
square cells; a **Grid: Hex / Square** choice on the battle setup screen, so any
map plays either way; **four neighbours** (orthogonal only) on square; and the
live square mode gets **its own probes**. This cycle does not bring back the old
square battle's speed-ordered individual turns, its fixed 4v4, or its HUD, and
it does not load anything from the frozen archive. The archive may be read as a
source of square geometry; it is never launched, extracted or compared against.

**Revision, 2026-12-13 (user-approved).** GRID-3 found that spell effects
which read a footprint are not only hex-shaped on square but **misplaced**:
`HexVfxFootprint.fromCells` builds its own hex layout, so on far columns the
footprint lands about 7 units off. The user chose to fix it in this cycle. This
revision adds GRID-6 and moves validation after it. GRID-1 to GRID-4 were
already committed when it was written; nothing else in their items changed.

## Outcome

The setup screen has a Grid choice, default Hex. Picking Square plays the chosen
scenario on the same map cells, heights and terrain, read as a four-neighbour
square lattice: movement, zone of control, melee reach, spell range and area,
line of sight and the AI all use square geometry, and the board is drawn as
square cells. Hex battles behave exactly as before, to the byte: same replays,
same fuzz results, same pictures. Saves and replays record which grid they were
played on and always restore on that grid. Restarting a battle keeps its grid.
Embedded battles (road, world map) stay hex.

## Defaults chosen for this plan (the user may overrule)

These are rules defaults, not artistic choices; they are written here so the
executing sessions do not each invent their own.

- **Distance** on square is Manhattan (`|dx| + |dy|`), matching four-way
  movement.
- **Circle** of radius r is the Manhattan diamond; a **minimum range** cuts a
  ring from it the same way it does on hex.
- **Cross** is the centre plus four orthogonal rays. **Line** follows the chosen
  orthogonal direction and excludes the caster.
- **Line of sight** is a symmetric supercover on the square lattice. A ray that
  runs exactly through a corner includes every touched intervening cell, the
  same conservative rule hex uses. Source and target cells are excluded.
- **Zone of control**: entering a cell orthogonally adjacent to a living
  hostile ends movement. **Melee** needs orthogonal adjacency and keeps the
  existing height limit. Height, JUMP and terrain costs are unchanged.
- **Deployment** cells from the scenario are reused as they are.
- **Scenery**: a map's hand-authored hex scenery (`visualScenePath`) is not
  shown on square; the board is drawn procedurally from `validCells()`.
- Where the frozen square reference already defines a shape the same way, its
  geometry is the source to mirror. Where it differs from the list above, the
  list wins — the old square battle is not the target.

## Present-state facts an executing agent must not "fix"

- `BattleMapDefinition.gridKind` and `BattleMapFactory.GRID_KIND` stay
  `"hex_flat"`. They describe how the map is **authored and stored**, not how it
  is **played**. The played grid lives on `BattleState.gridKind`. Square maps,
  square authoring and a square map-file format are out of scope.
- `BattleSimulator.RULESET_ID` stays `"hex_side_turn_v1"` on square games. The
  rules are the same; renaming it would break every existing replay.
- `simulation/HexGrid.gd` keeps its public API and stays the hex authority that
  `WorldMapHexGrid` and the map editor depend on. Do not change it.
- The "Current square baseline" sections of `docs/GAME_DESIGN.md` describe the
  frozen reference. Leave them; the live square mode gets its own section.
- `references/square-battle/` is not touched, launched or extracted. The saved
  "don't test the square battle" rule still applies to that archive.
- Battle AI was tuned on hex. Square play may feel different; retuning it is
  not this cycle's work.
- Names like `HexBattleController` and `configureHexState` stay. Renaming the
  hex-prefixed battle files is a separate, cosmetic cycle.

## Items

### GRID-1 — Put the battle's geometry behind a lattice chosen by grid kind

**Model:** Opus 5 / GPT Sol

**Model rationale:** This is the boundary every later item builds on. It
changes how roughly fifty call sites across seven simulation and six AI files
reach geometry, it has to pick where the lattice lives and how hot paths
(pathfinding, threat maps, deliberation) get it without slowing down, and it
must prove hex output is byte-identical. Square shape and line-of-sight rules
need judgement where the defaults above leave edge cases.

**Depends on:** —

**Touches:**
- `simulation/GridLattice.gd` (new) and any other new `simulation/*Lattice.gd`
- `simulation/BattleState.gd`
- `simulation/AStarPathfinder.gd`
- `simulation/BFSFloodFill.gd`
- `simulation/CombatResolver.gd`
- `simulation/HexReachability.gd`
- `simulation/LineOfSight.gd`
- `simulation/MovementResolver.gd`
- `simulation/ShapeCaster.gd`
- `ai/BattleCommandEvaluator.gd`
- `ai/CommandDeliberation.gd`
- `ai/CommandUtility.gd`
- `ai/DangerQuery.gd`
- `ai/DecisionContext.gd`
- `ai/EngagementBand.gd`
- `checks/battle/probe_lattice.gd` (new)
- `checks/manifests/square_grid.json` (new)
- `docs/GAME_DESIGN.md` (a new "Square grid option" section only)
- `docs/ARCHITECTURE.md` ("Shared hex lattice" section only)

**End state:** Simulation and AI no longer call `HexGrid` statics directly for
battle geometry; they ask the lattice for the state they are working on. Two
lattices exist, hex and square, selected from `BattleState.gridKind`
(`"hex_flat"` or `"square"`). A unit-level probe proves the square lattice's
neighbours, distance, disc, rays and line of sight, and proves hex results did
not move.

**Interface later items rely on (fixed by this plan):**
- `class_name GridLattice` in `simulation/GridLattice.gd`, with
  `static func forKind(kind: String) -> GridLattice` that fails loudly on an
  unknown kind.
- Instance methods `kind() -> String`, `neighbours(cell: Vector2i) ->
  Array[Vector2i]`, `distance(a: Vector2i, b: Vector2i) -> int`,
  `disc(center: Vector2i, radius: int) -> Array[Vector2i]`, and
  `lineCells(from: Vector2i, to: Vector2i) -> Array[Vector2i]` (the cells a
  straight line walks, endpoints included, used by presentation).
- `BattleState.lattice() -> GridLattice`, consistent with `gridKind` at every
  moment, including after `gridKind` is reassigned.

Everything else about the abstraction is this session's call.

**Implementation (brief):** The hex battle was built with geometry as static
`HexGrid` calls, plus hex-only assumptions that do not call `HexGrid` at all —
the six axial directions in `ShapeCaster`, cube rounding in `LineOfSight`, and
"six neighbours" reasoning in AI comments and constants. Find them all; a
missed one is a silent hex rule inside a square game. The tension is between a
clean per-state lattice and the hot loops in pathfinding, reachability and AI
deliberation, which run many times per decision: keep allocation and dispatch
out of those loops. `HexGrid` stays untouched and the hex lattice delegates to
it. Spell area shapes must each get a square mapping or an explicit unsupported
result; hex geometry must not survive silently in square, just as square
geometry was not allowed to survive in hex. The frozen archive's
`ShapeCaster`/`LineOfSight` may be read for square geometry (from
`references/square-battle/source.zip`, read without extracting into the
project). Record in the commit body where the lattice lives and why, how hot
paths reach it, and every hex assumption you found outside `HexGrid` calls.

**Risk:** A subtle change to hex tie-breaking or neighbour order shifts AI
choices and breaks replays. Notice it through the replay, fuzz and AI probes,
which must still pass unchanged, and through hex expectations in the new probe.

**Validation:**
- Self-contained: `probe_lattice.gd` registered in the new
  `checks/manifests/square_grid.json`, marker `GRID_LATTICE_OK`, gated. This is
  a cross-layer change, so sweep every battle and AI probe (all live under
  `checks/battle/`; `-Filter` matches the probe's script path):
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter checks/battle/`
  and record that every previously gated probe still passes with the same
  reported numbers. Grep audit: no `HexGrid` call remains under
  `simulation/` or `ai/` outside the hex lattice and `HexGrid.gd` itself.

### GRID-2 — Carry the chosen grid from setup through state, saves and replays

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Four headless files and one probe, each change named
below with its constant and value. The design judgement (where the lattice
lives) was made in GRID-1; this item threads one string through known places.

**Depends on:** GRID-1.

**Touches:**
- `simulation/BattleSetupConfig.gd`
- `simulation/BattleSimulator.gd`
- `simulation/BattleStateSerializer.gd`
- `simulation/BattleReplayRunner.gd`
- `checks/battle/probe_square_battle.gd` (new)
- `checks/manifests/square_grid.json`

**End state:**
- In `simulation/BattleSimulator.gd`, replace `const GRID_KIND := "hex_flat"`
  (line 14) with:
  ```gdscript
  const GRID_KIND_HEX := "hex_flat"
  const GRID_KIND_SQUARE := "square"
  const SUPPORTED_GRID_KINDS := [GRID_KIND_HEX, GRID_KIND_SQUARE]
  const COORDINATE_CONVENTION_SQUARE := "square_xy"
  ```
  Keep `COORDINATE_CONVENTION := "odd_q_offset"` and `RULESET_ID` as they are.
  Add `static func coordinateConventionFor(gridKind: String) -> String`
  returning `COORDINATE_CONVENTION` for `GRID_KIND_HEX`,
  `COORDINATE_CONVENTION_SQUARE` for `GRID_KIND_SQUARE`, and `""` otherwise.
  The only readers of the old name today are `BattleSimulator.gd` lines 132,
  1165, 1224 and `BattleReplayRunner.gd` line 169 (the `GRID_KIND` hits under
  `map_editor/`, `tools/` and `checks/worldmap/` are unrelated tileset keys;
  leave them).
- `configureHexState()` (line 132 today): replace `state.gridKind = GRID_KIND`
  and the `coordinateConvention` line with
  `state.gridKind = str(setupData.get("gridKind", GRID_KIND_HEX))`, an
  `assert(state.gridKind in SUPPORTED_GRID_KINDS, ...)`, and
  `state.coordinateConvention = coordinateConventionFor(state.gridKind)`.
  These lines stay before `_rebuildRuntimeDependencies()`.
- `createReplaySnapshot()` (line 1165) writes `state.gridKind` and
  `state.coordinateConvention` instead of the constants.
- `_replayIdentityError()` (line 1224) and `BattleReplayRunner._identityError()`
  (line 169): a snapshot's `gridKind` must be in `SUPPORTED_GRID_KINDS`
  (otherwise `"grid_kind_mismatch"`), and its `coordinateConvention` must equal
  `coordinateConventionFor(gridKind)` (otherwise
  `"coordinate_convention_mismatch"`). The existing check that the embedded
  `currentState` carries the same `gridKind` and `coordinateConvention` stays.
  A restore loads the grid recorded in the snapshot; it never compares with the
  grid of the simulator it is restored into.
- `simulation/BattleStateSerializer.gd`: add
  `const SQUARE_GRID_KIND := "square"` and
  `const SQUARE_COORDINATE_CONVENTION := "square_xy"`. In `serialize()` (line
  105) and `deserialize()` (line 161), accept `gridKind` of
  `HEX_GRID_KIND` or `SQUARE_GRID_KIND`, and assert the coordinate convention
  is `HEX_COORDINATE_CONVENTION` for hex and `SQUARE_COORDINATE_CONVENTION` for
  square. Do not bump the format version; older hex files load unchanged.
- `simulation/BattleSetupConfig.gd` gains `var gridKind: String = "hex_flat"`,
  written by `serialize()` under the key `"gridKind"` and checked by
  `validate()`: any value other than `"hex_flat"` or `"square"` is a
  validation error. Because the probes and diagnostics pass
  `config.serialize()` as `setupData`, this is how they choose a grid.
- Hex is the default everywhere: a caller that passes no grid kind gets hex.

**Implementation:** Build the new probe by copying
`checks/battle/probe_replay.gd`: its `_simulator()` for setup (set
`config.gridKind = "square"` before `createHexState`) and its
`_checkFoughtBattleReplays()` for fighting a battle to the end. The probe uses
`res://data/scenarios/hexmap_cpu_cpu.json`, seed 42, and checks, in order:
1. Before the fight, connect `simulator.events.monster_moved(monsterID, path)`
   and require every consecutive pair of cells in every `path` to differ by
   exactly 1 in x or exactly 1 in y, not both.
2. The battle reaches a finished result within the round cap.
3. `BattleStateSerializer.deserialize(BattleStateSerializer.serialize(state))`
   keeps `gridKind == "square"` and `coordinateConvention == "square_xy"`.
4. `BattleReplayRunner.replay(simulator.createReplaySnapshot())` succeeds and
   reproduces the same outcome, and the restored state's `gridKind` is
   `"square"` and `lattice().kind()` is `"square"`.
5. A copy of the snapshot with top-level `gridKind` changed to `"hex_flat"`
   (embedded state left as square) fails with `grid_kind_mismatch` or
   `coordinate_convention_mismatch`; a copy with `gridKind` `"octagon"` fails
   with `grid_kind_mismatch`.
6. The same scenario and seed with no grid kind set runs as hex
   (`state.gridKind == "hex_flat"`) and finishes.
Print `SQUARE_BATTLE_OK` on success. Append it to
`checks/manifests/square_grid.json` in the same shape as the entries in
`checks/manifests/battle.json`: `"marker": "SQUARE_BATTLE_OK"`,
`"timeout": 120`, `"expect": "pass"`, `"gate": true`, `"renderer": false`,
`"note": ""`. Do **not** touch presentation, `BattleState.gd`, the lattice
files, the setup UI or `HexBattleController.gd`; do not rename `RULESET_ID`;
do not change hex behaviour.

**Risk:** Any reader of the old `GRID_KIND` constant left behind breaks at
parse time; the headless code check catches it. If a hex replay probe changes
its reported numbers, something other than grid plumbing changed — stop and
report it rather than adjusting the probe.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter probe_square_battle`,
  then the same with `-Filter probe_replay` and `-Filter probe_state_contract`; then the
  headless check
  `./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --quit-after 5 --rendering-method gl_compatibility --audio-driver Dummy`.

### GRID-3 — Draw and drive a square board

**Model:** Opus 5 / GPT Sol

**Model rationale:** The board's whole look — cell placement, cell meshes, the
ground shader's grid lines, the cursor and picking, the camera framing, target
previews, and where spell effects land — is built on hex layout. Square has to
come in without changing a single hex pixel, under the rule that shared
presentation code and every existing VFX are a compatibility surface. Finding a
seam that satisfies both is judgement, not a recipe.

**Depends on:** GRID-1, GRID-2.

**Touches:**
- `battle/HexBattleLayout.gd`
- `battle/HexBattleBoardView.gd`
- `battle/HexBattleMeshFactory.gd`
- `battle/HexBattleStage.gd`
- `battle/HexBattleCursor.gd`
- `battle/HexBattleCamera.gd`
- `battle/HexBattleVisualAdapter.gd`
- `battle/HexTargetPreviews.gd`
- `battle/HexBattleController.gd`
- new `battle/SquareBattle*.gd`
- `checks/battle/probe_square_board.gd` (new)
- `checks/manifests/square_board.json` (new)

**End state:** With `BattleState.gridKind == "square"`, the battle scene draws
one square cell per valid cell at the right height, hides the map's authored
hex scenery, puts units, cursor, hover, selection, reach and target previews on
square cells, picks the right cell under the mouse, walks the keyboard cursor
over four neighbours, and frames the camera on the square board. With `"hex_flat"`
every one of those is unchanged. `HexBattleController.startBattle` takes a third
parameter `gridKind: String = "hex_flat"`, passes it to `configureHexState` as
`setupData["gridKind"]`, remembers it next to `_scenarioPath` and `_seedValue`,
and `restartBattle()` reuses it. Existing two-argument callers (probes, the
embedded battle) keep getting hex.

**Implementation (brief):** Positions all come from `HexBattleLayout`, through
the visual adapter; the board view, mesh factory, stage shader, cursor and
camera each also know hex shape. Pick the seam (a sibling layout with the same
surface, a layout chosen by grid kind, or something better) and say why in the
commit body. Constraints:
- Every existing VFX, shared factory (`BattleMeshFactory`), theme token and
  effect under `effects/` is a compatibility surface. Do not edit them. Effects
  that take their positions from the layout will follow square cell centres;
  effects that draw hex footprints (`effects/HexVfxFootprint.gd` and its users)
  will still draw hex shapes. That is accepted for this cycle: list which
  effects look wrong on square in the commit body, and the closing item puts a
  backlog entry for square footprints.
- `HexBattleLayout`'s existing API and its hex output stay exactly as they are;
  `effects/HexVfxFootprint.gd` and `effects/VfxDebugWorld.gd` call it.
- The square board must read as clearly as the hex one at the default native
  render and at the harshest retro preset.
- The probe starts a real square battle through
  `startBattle(scenario, seed, "square")` (GRID-2 has made the simulator accept
  it). It checks cell placement, picking round trip for every valid cell, four-way
  cursor steps, and that hex board output matches what `probe_board_view.gd`
  already expects. Marker `SQUARE_BOARD_OK`, gated, registered in the new
  `checks/manifests/square_board.json`.
Do not touch the HUD windows, the setup UI form, or anything under `ui/`.

**Risk:** A hex regression in the board, camera or picking. The gated hex
probes (`probe_board_view`, `probe_board_cues`, `probe_board_terrain`,
`probe_stage`, `probe_camera_opening`, `probe_ui_guardrails`) catch most of it;
the validation item looks at the rest.

**Validation:**
- Self-contained: `run_probe_sweep.ps1 -Filter probe_square_board`, then each hex probe named under Risk,
  then the headless code check.
- Deferred: square and hex boards look right and read clearly in play, at the
  native default and the harshest retro preset; spell effects land on the right
  square cells.

### GRID-4 — Add the Grid choice to the setup screen and document it

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** One option on an existing form, one signal argument
passed to a controller method that already accepts it, and documentation edits
whose wording is set below. Nothing is left to decide.

**Depends on:** GRID-2, GRID-3.

**Touches:**
- `battle/HexBattleSetupUI.gd`
- `battle/HexBattleController.gd`
- `checks/battle/probe_setup_validation.gd`
- `docs/ARCHITECTURE.md`
- `docs/HEX_BATTLE.md`
- `BACKLOG.md` (append only)

**End state:**
- `HexBattleSetupUI` has a `Grid` label and an `OptionButton` named
  `GridOption` in the same `generalGrid` as the seed field, items `Hex` (id 0,
  selected by default) and `Square` (id 1). New
  `func selectedGridKind() -> String` returns `"hex_flat"` or `"square"`.
  The signal becomes
  `signal battle_requested(scenarioPath: String, seedValue: int, gridKind: String)`.
- `HexBattleController._onBattleRequested(scenarioPath, seedValue, gridKind)`
  passes `gridKind` to `startBattle` (GRID-3 already added that parameter).
  Change nothing else in the controller.
- `checks/battle/probe_setup_validation.gd`: its `battle_requested` lambda
  (line 17) takes the third `gridKind: String` argument and records it; add a
  `_checkGridOption()` step that requires a node named `GridOption`, requires
  `selectedGridKind() == "hex_flat"` by default, selects id 1, presses start,
  and requires the recorded request's grid kind to be `"square"`. Keep the
  marker `HPR_SETUP_OK`.
- `docs/ARCHITECTURE.md`: replace "The active project does not load it and
  exposes no square/hex runtime toggle." with a short paragraph saying the
  frozen reference is still not loaded, and that the live battle can be played
  on a square lattice chosen at setup, with `BattleState.gridKind` as the owner
  and the map still authored as hex.
- `docs/HEX_BATTLE.md`: one short section on the Grid option and that the
  square board reuses the map's cells and hides its hex scenery.
- `BACKLOG.md`: append one entry, "Square footprints for spell effects", with
  the list of effects GRID-3's commit named, acceptance "every spell's ground
  footprint draws square cells on a square board, hex unchanged".
- Follow `docs/UI_DESIGN.md` spacing tokens and game fonts; mirror how the
  seed field is built (`battle/HexBattleSetupUI.gd`, around `seedLabel`).
  Do not touch any other window, the HUD, or simulation files.

**Risk:** The new option clips or breaks the setup layout. `probe_ui_guardrails`
covers the battle HUD; the setup form is covered by eye in validation.

**Validation:**
- Self-contained: run each with
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter <name>`
  for `probe_setup_validation`, `probe_entrypoints`, `probe_embedded_battle`
  and `probe_ui_guardrails`, then the headless code check. Every relative link
  added to the two docs points at an existing file.
- Deferred: the Grid option fits the setup form at the target window sizes.

### GRID-6 — Land footprint spell effects on the battle's own cells

**Model:** Opus 5 / GPT Sol

**Model rationale:** This is a shared-contract migration of a VFX helper that a
whole library of effects reads. The session has to choose how the battle's
layout reaches `HexVfxFootprint` without changing a single hex frame, enumerate
every caller, and prove that with the existing VFX probes. That is boundary
judgement under a strict compatibility rule, not a recipe.

**Depends on:** GRID-3.

**Touches:**
- `effects/HexVfxFootprint.gd`
- `effects/HexBattleVfxBridge.gd`
- `battle/HexBattleCombatFeedback.gd`
- `effects/cube_placeholders/*.gd` (only where an effect computes cell
  geometry itself instead of asking the footprint)
- `checks/vfx/probe_square_footprint.gd` (new) and its `.uid`
- `checks/manifests/square_board.json`
- `BACKLOG.md` (remove only the "Square footprints for spell effects" entry
  GRID-4 appended, or narrow it to what remains)

**End state:** On a square board, every effect that reads a spell's footprint
centres and spreads over the square cells the spell actually hit, and
`containsWorldPoint` and the other footprint queries answer for square cells.
On hex, every effect's appearance, timing, playback and lifecycle are
unchanged.

**Implementation (brief):** Read GRID-3's commit body first: it lists the
twelve affected cube compositions (six in `ImpactComposition`, six in
`ControlComposition`), the five dormant hex area effects and the ground wash,
and explains that `SquareBattleLayout` subclasses `HexBattleLayout` and is
chosen by the visual adapter. Today `HexVfxFootprint.fromCells(cells, map)`
builds a fresh `HexBattleLayout`; `HexBattleVfxBridge` and
`effects/VfxDebugWorld.gd` call it. The tension: the battle's layout has to
reach the footprint, but the footprint is a compatibility surface, and
`VfxDebugWorld.gd` and the batch-capture tools must keep working untouched
(they are not in this Touches list). An optional layout argument that defaults
to today's behaviour is the obvious seam; choose it or something better, and
say why in the commit body. Footprint queries that assume a hex cell shape
(`containsWorldPoint`, `worldDiameter`, `densityRadiusHint`) need a square
answer when the layout is square. The dormant effects need no work beyond what
the footprint gives them for free. Enumerate every caller of what you change in
the commit body.

The new probe builds footprints for the same cells under the hex layout and
under `SquareBattleLayout`, and checks: square centres equal
`SquareBattleLayout.cellCenter`, square containment matches square cells, and
hex results equal what `fromCells(cells, map)` returns today. Marker
`SQUARE_FOOTPRINT_OK`, gated, appended to `checks/manifests/square_board.json`.

**Risk:** Any hex frame that moves breaks the shared-contract rule. The cube
VFX probes and any stored goldens catch it; a probe that changes its reported
numbers on hex is a failure, not something to re-baseline.

**Validation:**
- Self-contained: `run_probe_sweep.ps1 -Filter probe_square_footprint`, then
  `-Filter checks/vfx/` (every cube VFX probe), then `probe_vfx_contract`
  (quarantined; record that its output is unchanged), `probe_square_board`,
  and the headless code check.
- Deferred: on a square battle, the twelve compositions visibly centre on the
  cells the spell hit.

### GRID-5 — Validate square and hex side by side

**Model:** Opus 5 / GPT Sol

**Model rationale:** Acceptance is a judgement about how readable the square
board looks and whether play feels right on it, across work from two waves —
the session judging it must not be one that built it.

**Depends on:** GRID-1, GRID-2, GRID-3, GRID-4, GRID-6.

**Touches:**
- `debug/square-grid-validation/` (new, scratch captures; not committed unless
  a sketch earns promotion)
- `docs/sketches/` (only if a capture settles a judgement call)
- any file a defect fix needs, limited to the Touches lists of GRID-1, GRID-2,
  GRID-3, GRID-4 and GRID-6, plus `simulation/PassiveSkillResolver.gd`

**End state:** A recorded pass or fail for each deferred check above, with the
revision and any unrelated in-flight changes. On pass, the cycle closes: the
cycle file is deleted in the same commit, and open items are named to the user.

**Implementation (brief):** Run the full probe sweep (this is the cycle's last
item). Capture a square and a hex battle on the same scenario and seed at the
native default and the harshest retro preset, including a spell with an area
footprint. Judge the square board on its own terms: can a player read cells,
heights, reach, targets and zone of control at a glance? Do not compare against
the frozen square archive. Fix defects within the owned paths and record them
in this commit. Leave a short playtest list for the user: start a square battle
from setup, move, melee, cast an area spell, save and reload.

**Risk:** —

**Validation:**
- Self-contained: full `checks/run_probe_sweep.ps1`.
- Deferred: this item is the deferred validation.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | GRID-1 | boundary item; everything after depends on the lattice |
| 2 | GRID-2 | the simulator must accept `"square"` before the board can start a square battle |
| 3 | GRID-3 | needs GRID-2 to start a real square battle; owns `HexBattleController.gd` |
| 4 | GRID-4 | reuses `HexBattleController.gd` after GRID-3 is committed |
| 5 | GRID-6 | added by the 2026-12-13 revision; effect files no other item owns |
| 6 | GRID-5 | validation, standalone, alone in a quiet tree |

Every wave is one item: each depends on the one before, so nothing here can run
in parallel. Five implementation items after the revision, so one convergence
review is due after item 2. That point was already passed when the revision
was written, so the review runs at the next wave boundary: before GRID-6 is
dispatched. Run by subagent
dispatch (see `AGENTS.md`, "Running a cycle through subagents"): GRID-1,
GRID-3, GRID-6 and GRID-5 on Opus; GRID-2 and GRID-4 on Sonnet.

## Deliberately excluded

- **The old square ruleset** (speed-ordered individual turns, fixed 4v4, old
  HUD). The user chose board shape only.
- **Square maps and square authoring** in the map editor. Maps stay hex-authored;
  square reads the same cells. A per-map grid would be its own cycle.
- **Eight-neighbour square.** The user chose four.
- **Square footprints in spell VFX** were excluded at first and brought in by
  the 2026-12-13 revision as GRID-6, because the footprints were misplaced, not
  only hex-shaped.
- **AI retuning for square**, and renaming the hex-prefixed battle files.
- **Square in road and world-map embedded battles.** They stay hex.
