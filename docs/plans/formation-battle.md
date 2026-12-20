# Formation battle

2026-12-20. Henri is replacing the tetris-inspired battle idea with one
inspired by Ogre Battle 64: two teams on facing 3x5 grids, on a thin 4:3 plane.
Spells hit shapes on the grid, allies can be switched to act on their own, and
fighters can summon monsters and turrets that act for their side. It is meant
as the new main battle, but it is still an experiment. So it is built beside
the arc prototype, in its own folder with its own small rules. It does not
change `BattleSimulator`, the monster or spell catalogs, the arc prototype, or
what the game launches into. The blocks, cracks and full-side clears of the
tetris idea are gone.

## Outcome

`scenes/FormationBattle.tscn` plays a full battle, with the arc prototype's
look: its sprites, sky, menu, action window, world boards, feet HP bars,
damage numbers and moving camera.

- Every battle opens on a team selection screen: pick up to four monsters from
  the ones you own, with the selected monster's information beside them.
- Each side stands on a grid 3 tiles deep and 5 lanes wide.
- A fighter may move one tile, then act.
- Where a fighter stands changes what it does and who can reach it.
- Area spells are aimed at a tile and show the tiles they will hit.
- Options holds a whole-team Auto switch and the team's targeting order.
- Summon spells put a turret or a monster on an empty tile of the caster's side.

## Decisions and defaults

### Henri's decisions (2026-12-20)

1. This is the new main battle, still experimental.
2. The tetris rules are gone.
3. Rows follow Ogre Battle 64's approach, and the front protects the back.
4. A fighter can move one tile on its own side and then act.
5. Rounds stay: everyone acts once per round, fastest first.
6. Every spell that is not single-target gets a basic shape.
7. Auto is one switch for the whole team, in Options.
8. A turret stays put and fires down its lane. A monster moves and uses its
   own spells.
9. Each character has a `Summon` number: how many summons it can have out.
   It starts at 1, with at most 2 summons per team (he was tentative on this).
10. Summons usually come from spells.
11. A simple screen at the start of the battle, where the player chooses which
    monsters to bring from a pool of monsters they own. The selection is on the
    right, information on the currently selected monster on the left. His
    sketch is `docs/plans/references/formation-team-select.png`: the left half
    is a status screen from another game, the red strokes on the right are
    monsters, and the circle is the cursor.

### How Ogre Battle 64 does it

From a fan mechanics write-up (lparchive.org, Ogre Battle 64, "Game Mechanics
Megadump"); it is not an official source.

- The unit stands on a 3x3 grid. Agility sets the order and the front row goes
  first.
- A class has 1 to 4 attacks per battle. Both the count and the kind of attack
  depend on its row. A Fighter has 2/1/1 (front/middle/back), a Wizard 1/1/2.
- A character reaches its own column and the ones beside it.
- Melee must go through whoever stands in front in that column. Ranged attacks
  must first clear whoever stands behind the target.
- A critical hit pushes its target back one row if that tile is empty.
- The battle ends when all attacks are spent; the side that dealt more damage
  usually wins.

This cycle takes the rows, the reach, the blocking and the push. It does not
take the fixed number of attacks or the win by damage, because Henri kept
rounds: the battle runs until one side has no fighters left.

### Defaults chosen by the plan author (Henri may overrule)

**Coordinates.** A tile is `Vector2i(depth, lane)` on one side's own grid.
Depth 0 is the front row (nearest the enemy), 1 the middle, 2 the back. Lane is
0 to 4, and lane N faces the enemy's lane N.

**The pool**, in this order: the road's company of six
(`data/roads.json`), then the other four fighters of the arc prototype. All
are Level 1. It is its own data file for now; connecting it to the road's saved
company comes later.

| Slot | Catalog monster | Sprite sheet (`assets/textures/`) | Frame x, y, w, h |
|---|---|---|---|
| 1 | Walker of the Woods | Katherine with Hoshigami Style.png | 22, 0, 42, 64 |
| 2 | Lesser Bigua | Hillslingon.png (stand-in) | 16, 48, 16, 16 |
| 3 | Paper Cat | Hillslingon.png | 0, 80, 32, 32 |
| 4 | Healer Mage | Pot Girl.png | whole image |
| 5 | Humility | Hillslingon.png (stand-in) | 0, 48, 16, 16 |
| 6 | Kraken Summoner | Croak.png | 96, 0, 48, 32 |
| 7 | Polar Weather Wizard | Hillslingon.png | 32, 80, 32, 32 |
| 8 | Snowzilla | Ice Golem.png | whole image |
| 9 | Megidos | Hillslingon.png | 64, 80, 32, 32 |
| 10 | Lilypad Tender | Croak.png | 0, 0, 48, 32 |

Lesser Bigua and Humility have no sprite yet. Their stand-ins are placeholders
to be replaced by Henri's art, not a design choice.

**Choosing a team.** One to four monsters, each slot at most once. The enemy
team is fixed, and may hold the same monsters. The first battle opens with
slots 1, 4, 7 and 3 chosen (the arc prototype's team); later battles open with
the last team chosen. R and the end of a battle lead back to this screen.

**Placing the team.** Automatic, in the order chosen. Strikers and defenders
take the first free tile of (0, 2), (0, 1), (0, 3), (0, 4). Leaders and
controllers take the first free tile of (2, 2), (2, 1), (2, 3), (2, 0). The
first turn's Move can adjust it. Fighters are labelled A1 to A4 in that order.

**Enemy formation** (the arc prototype's enemies):

| Fighter | Catalog monster | Archetype | Tile (depth, lane) |
|---|---|---|---|
| B1 | Lilypad Tender | defender | (0, 2) |
| B2 | Snowzilla | striker | (0, 1) |
| B3 | Megidos | striker | (0, 3) |
| B4 | Kraken Summoner | controller | (2, 2) |

**Rows**, by catalog archetype, as front/middle/back:

| Archetype | Strikes per elementless action | Spell power |
|---|---|---|
| striker | 3 / 2 / 1 | 100% / 100% / 100% |
| defender | 2 / 1 / 1 | 100% / 100% / 100% |
| controller | 1 / 1 / 1 | 75% / 100% / 125% |
| leader | 1 / 1 / 1 | 75% / 100% / 125% |

Each strike starts at 60% of a full hit, and rolls its own hit and crit.

**Reach of an action that hits one foe:**
- It may aim into its own lane or a neighbouring lane. If all of those are
  empty of foes, it may aim into the nearest lanes that hold one.
- Melee (the elementless actions, and spells with catalog `RANGE` 0 or 1) hits
  the foremost foe of the lane.
- Ranged (spells with `RANGE` 2 or more) hits the rearmost foe of the lane.
- A spell on one ally reaches any ally, wherever it stands.

**Shapes.** An area spell may be aimed at any of the 15 tiles of the side it
affects, even an empty one. Nothing blocks it, it never crosses to the other
side, and there is no friendly fire.

| Shape | Tiles |
|---|---|
| `lane` | all 3 tiles of one lane |
| `row` | all 5 tiles of one row |
| `cross` | the aim and its 4 neighbours |
| `square2` | 2x2 |
| `square3` | 3x3 around the aim |
| `big_cross` | the aim's whole lane and whole row (7) |
| `row_pair` | two neighbouring rows (10) |
| `all` | all 15 |

Damage share per target: `lane`, `row`, `cross`, `square2` 85%; `square3`,
`big_cross`, `row_pair` 70%; `all` 60%. Heals and buffs are never shared down.

| Spell | Shape | Placed |
|---|---|---|
| Ice Plow | `lane` | aimed |
| Dark Nova | `cross` | aimed |
| Bramble Crown | `square3` | aimed |
| Roses at Summers End | `all` | aimed |
| Corallitic Acid Reflux | `all` | aimed |
| Wicker Man | `cross` | aimed |
| Closing of the Third Sanctuary | `square3` | aimed |
| Opening of the Third Sanctuary | `square3` | aimed (own side) |
| Holy Cross | `cross` | aimed |
| Smoke Tower | `big_cross` | aimed |
| Sudden Storm | `square2` | aimed |
| Corrupting Splatter | `square2` | aimed |
| Magenta Reduction | `row` | aimed |
| Aurora Veil | `row` | aimed |
| Solar Storm | `row_pair` | aimed |
| Falling Ceiling | `square3` | aimed |
| Chill | `lane` | the enemy lane facing the caster |
| Shine, Cheers, Gather, Ooze Shield | `square3` | around the caster |

**Movement.** One step up, down, left or right onto an empty tile of the
fighter's own side, at most once per turn and only before acting. Moving does
not end the turn. Fighters do not swap places. Moving can be undone until the
fighter acts.

**Turn order.** SPD, then the row nearer the front, then id.

**Push.** A crit from an action that hits one foe pushes a surviving target
back one tile if that tile exists and is empty. Turrets are never pushed.

**Summons.**
- `Summon` is a roster number, 1 unless the roster says otherwise. The team
  cap is 2. At either limit the summon spell cannot be cast.
- Summons are cast onto an empty tile of the caster's side. They act from the
  next round on, always on their own, even for a team under manual control.
- They are built from a catalog monster, so their stats and spells are real.
- They leave when defeated or when their summoner falls. They never count
  towards winning or losing.
- A summon spell still charges its bar and cools down like any other spell.
- A turret never moves and uses only its first elementless action, down its
  own lane alone, hitting the foremost foe. With no foe in the lane it waits.

**Menu.** Same 2x3 menu: Action, Item, Move, Options, Run. Move and Options
take the A and B slots. Item and Run stay dim.

**Orders** in Options: Any, Weakest (lowest HP), Strongest (highest HP). They
guide the AI of the player's whole team, summons included.

## Open decision: blocks FRM-7 only

Which spells summon, what each one summons, and which fighters carry them. No
catalog spell is a summon today, and spell meanings and names are Henri's. The
existing names that could fit are Ice Statue (Snowzilla already knows it),
Wicker Man, Barricade and Pillar; apart from Ice Statue, no monster knows any
of them yet. FRM-1 to FRM-6 do not need the answer: their probes inject their
own summon table. The answer goes into this section before FRM-7 is
dispatched; if execution has started by then, it goes into FRM-7's dispatch.

## Present-state facts an executing agent must not "fix"

- `battle/arc_prototype/` stays exactly as it is and keeps passing its probes.
  This cycle preloads its unchanged pieces and copies the ones it must change.
  No item edits a file in that folder.
- The formation rules are deliberately not `BattleSimulator`. They move into
  the simulation layer only if Henri keeps the mode.
- `data/spells.json` `RADIUS`, `AREA_SHAPE` and `SELF_RADIUS` belong to the
  other battle. Radius 2 would cover 11 of 15 tiles here, which is why shapes
  live in their own file. Do not edit the spell or monster catalogs.
- Statuses and timed buffs are not modelled, as in the arc prototype: such a
  spell casts, charges, cools down and reports `EVENT_EFFECT`.
- Other sessions' uncommitted changes (`assets/ui/arc_spell_icons.png`, world
  map images, `docs/VFX_DESIGN.md` and more) are not part of this cycle.

## Items

### FRM-1 — Grid geometry, spell shapes and their data file

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Pure static geometry plus a data table, both fully written
out above. Every result can be checked literally, with no judgement left.

**Depends on:** none.

**Touches:**
- `battle/formation/FormationGrid.gd` (new)
- `data/formation_spells.json` (new)
- `checks/battle/probe_formation_grid.gd` (new)
- `checks/manifests/formation.json` (new)

**End state:**
- `FormationGrid.gd` extends `RefCounted`, has no node or presentation
  dependency, and provides:
  - `const DEPTH := 3`, `const LANES := 5`.
  - `const SHAPES := ["lane", "row", "cross", "square2", "square3", "big_cross", "row_pair", "all"]`.
  - `const SHARES := {"lane": 0.85, "row": 0.85, "cross": 0.85, "square2": 0.85, "square3": 0.7, "big_cross": 0.7, "row_pair": 0.7, "all": 0.6}`.
  - `static func contains(tile: Vector2i) -> bool`.
  - `static func all_tiles() -> Array[Vector2i]`, depth first, then lane.
  - `static func neighbours(tile: Vector2i) -> Array[Vector2i]`: the up to four
    orthogonal neighbours on the grid.
  - `static func tiles(shape: String, aim: Vector2i) -> Array[Vector2i]`: the
    shape's tiles on the grid, sorted depth first, then lane. `cross` and
    `square3` are clipped at the edges. `square2` covers depth d, d+1 and lanes
    l, l+1, with d clamped to 0..1 and l to 0..3. `row_pair` covers depth d and
    d+1, with d clamped to 0..1. An unknown shape calls `push_error` and
    returns an empty array.
  - `static func load_spells(path := "res://data/formation_spells.json") -> Dictionary`:
    the file's `SPELLS` object; `push_error` and `{}` if it cannot be parsed.
- `data/formation_spells.json` is `{"SPELLS": {<spell name>: {"SHAPE": <shape>, "PLACED": <placed>}}}`,
  one entry for each of the 21 spells in the shapes table above. `PLACED` is
  `"aim"`, `"caster_lane"` (Chill only) or `"caster"` (Shine, Cheers, Gather,
  Ooze Shield). Tab-indented.
- `checks/manifests/formation.json` registers `probe_formation_grid.gd` with
  marker `FORMATION_GRID_OK`, in the shape of `checks/manifests/arc_prototype.json`.

**Implementation:** Copy the probe skeleton (`_init`, `_require`, `_finish`)
from `checks/battle/probe_arc_spell_rules.gd`. The probe checks:
- Tile counts at aim (1, 2): lane 3, row 5, cross 5, square2 4, square3 9,
  big_cross 7, row_pair 10, all 15.
- At the corner (2, 4): cross 3, square3 4, square2 4, row_pair 10.
- Every tile returned, for every shape and every aim, is on the grid and
  unique.
- Every name in the data file exists in `SpellReferences`; every `SHAPE` is in
  `SHAPES`; every `PLACED` is one of the three.
- Every catalog spell with `TARGET_TYPE` `"area"` or `SELF_RADIUS` > 0 has an
  entry, and no other spell does, except entries carrying a `SUMMON` key.

Do not add summon data, rules or anything visual.

**Risk:** A spell added to the catalog later fails the last check. That is
intended: it needs a shape.

**Validation:**
- Self-contained:
  `./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_formation_grid.gd --rendering-method gl_compatibility --audio-driver Dummy`
  prints `FORMATION_GRID_OK`.

### FRM-2 — The stage: a thin 4:3 board, two grids and the camera

**Model:** Opus 5 / GPT Sol

**Model rationale:** The board's angle, the camera height and the tile marks
are visual calls that trade off against each other (sprites hiding tiles,
everyone staying on screen, room for the menu). They need rendering, looking
and adjusting.

**Depends on:** none. It takes plain tiles and teams, not the rules.

**Touches:**
- `battle/formation/FormationStage.gd` (new)
- `checks/battle/capture_formation_stage.gd` (new)

**End state:**
- `FormationStage.gd` extends `Node3D`. It builds the sky, the slab, both
  grids and the camera, in the arc prototype's look.
- The slab is 8x6 tiles: two 3x5 grids, a one-tile gap between them and a
  half-tile rim. It reads as a thin plane.
- Public interface, which FRM-6 builds on:
  - `tile_position(team: int, tile: Vector2i) -> Vector3`
  - `toward_enemy(team: int) -> Vector3` (unit vector)
  - `tile_at(screen: Vector2) -> Dictionary`: `{"team", "tile"}`, or `{}` when
    the point is on neither grid
  - `set_marks(marks: Array)`: each `{"team", "tile", "kind"}`, with kinds
    `"reach"` (can be chosen), `"aim"` (will be hit) and `"active"` (the
    acting fighter's tile). An empty array clears them.
  - `camera() -> Camera3D`, `set_focus(point: Variant)` (null for none),
    `restart_orbit()`, `var orbit_enabled`
- The capture writes to `battle_output/formation_stage/`: the empty board; the
  starting formation; a `square3` aim; a `big_cross` aim; and the two orbit
  extremes with a fighter on every corner tile. Print its marker when done.

**Implementation (brief):**
- Start from `_build_world`, the orbit and the lean in
  `battle/arc_prototype/ArcBattlePrototype.gd` (copy, do not edit). Its
  comments explain what each constant is for.
- The tension: that camera looks down at about 28 degrees, where a one-tile
  sprite covers most of the tile behind it. On a grid, every tile must be
  recognisable and every fighter's feet visible. Raising the camera flattens
  the sprites and pushes the far row towards the top of the screen. Pick the
  angle, the board turn and the orbit range together.
- Teams keep their places: A nearer the bottom-left, B the top-right, unless
  the captures show that a straight view is clearly better. Say which you
  chose and why.
- Sprites stay 32 px at `SPRITE_PIXEL_SIZE` 0.03, about one tile wide.
- Marks are flat tile fills and edges in the existing theme's colours. Follow
  the house rules: no decorative glow, no pixel-art outlines, crisp pixels.
- FRM-1 runs in the same wave, so write the capture's two aims as literal tile
  lists instead of loading `FormationGrid.gd`.
- Invariant: at every orbit pose and with focus on any tile, all 30 tiles stay
  on screen at 1280x720.
- Commit body: the angles and sizes chosen, what the rejected ones looked
  like, and the interface as built.

**Risk:** The menu covers the bottom of the screen. Leave the near tiles clear
of it; compare with `_board_keep_out` in the arc scene.

**Validation:**
- Self-contained: the capture runs, the images are read and described in the
  commit, and it prints how many tiles left the screen over the orbit (must be
  0).
- Deferred: the camera in motion during a real battle.

### FRM-3 — The action window shows each spell's shape

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** One small subclass with a fixed data contract and fixed
pixel sizes, drawn with helpers that already exist.

**Depends on:** none.

**Touches:**
- `battle/formation/FormationSpellWindow.gd` (new)
- `checks/battle/capture_formation_spell_window.gd` (new)

**End state:**
- `FormationSpellWindow.gd` extends
  `res://battle/arc_prototype/hud/ArcSpellWindow.gd` and overrides only
  `_draw_ledger(spell, tint)`, `ledger_reach(spell)` and, if needed,
  `ledger_text(spell)`.
- A spell Dictionary may carry `"tiles": Array[Vector2i]` (depth, lane) and
  `"reach": String`.
- `ledger_reach` uses `spell["reach"]` in place of the `TARGET_WORDS` word when
  it is present and not empty. The rest of the line is unchanged.
- `_draw_ledger` calls `super` and then, when `tiles` is not empty, draws a
  mini grid in the ledger's lower right:
  - 3 columns (depth, front row leftmost) by 5 rows (lane 0 on top).
  - Each cell is 3x3 art px with a 1 px gap, so the grid is 11x19 art px.
  - Its right edge is at `ledger_rect().end.x - FRAME_BORDER - LEDGER_PAD`. Its
    bottom edge is 15 art px above `ledger_rect().end.y - FRAME_BORDER`, which
    leaves the matchup line clear.
  - Cells in `tiles` are `WEAK`; the others are `Color8(60, 66, 68)`. Both
    follow the ledger's fade.
- The capture renders four images into `battle_output/formation_spell_window/`:
  `lane.png`, `cross.png`, `square3.png` and `single.png` (no `tiles`).

**Implementation:** Mirror `checks/battle/capture_arc_spell_window.gd`. Use
real spells and hand-written tile lists: Ice Plow as `lane`, Holy Cross as
`cross`, Bramble Crown as `square3` and Thornlash as single. Include `desc`,
`power`, `target`, `bar`, `charge_before`, `charge_after` and `matchups`, so
the ledger is as full as in play. If the mini grid overlaps the third
description line, cut the text by overriding `ledger_text` so that line 3
stops 4 px before the grid. Do not edit any file in `battle/arc_prototype/`.

**Risk:** Overlap with the description or the reach line. Look for it in
`square3.png`, which has the longest text.

**Validation:**
- Self-contained: run
  `./Godot_v4.4-stable_win64.exe --path . --script checks/battle/capture_formation_spell_window.gd`,
  read the four images, and record in the commit that the shapes match and
  nothing overlaps.

### FRM-4 — Formation rules: rows, reach, shapes, movement and summons

**Model:** Opus 5 / GPT Sol

**Model rationale:** It turns a gridless round into a positional one and sets
the interface the AI and the scene build on. Damage has to be rebalanced
around rows and shapes, and the summon lifecycle has many edge cases.

**Depends on:** FRM-1.

**Touches:**
- `battle/formation/FormationRules.gd` (new)
- `checks/battle/probe_formation_rules.gd` (new)
- `checks/manifests/formation.json`

**End state:**
- A headless `RefCounted` that plays every rule under "Decisions and
  defaults": rows, reach, shapes, shares, movement, turn order, push, summons.
- Everything the arc rules do with catalog monsters still holds: Resonance
  charge, Level IV gating, cooldowns, race matchups, crits, heals, Defend.
- The same seed and the same choices replay the same battle.
- The interface offers at least:
  - setup from a roster with tiles, `summon` numbers and an optional
    `extra_spells` list (catalog spells the fighter carries on top of its
    monster's kit), plus an optional spell-and-summon table so probes can
    inject one;
  - the legal moves of the acting fighter, moving it, and undoing that move;
  - for an action: whether it needs a tile, a fighter or nothing; the legal
    aims; and the tiles and fighters a given aim would affect, without
    changing state;
  - acting, which returns ordered events, with new kinds for move, push,
    summon and leave;
  - the spell view for `FormationSpellWindow`, including `tiles` and `reach`
    as FRM-3 defines them;
  - a forecast of an action's expected damage or healing without using the
    random generator, for FRM-5.
- No AI lives in this file.

**Implementation (brief):**
- Copy from `battle/arc_prototype/ArcBattleRules.gd`; do not extend it, since
  its targeting and turn order are exactly what changes. Keep its header's
  honesty about what is canonical and what is not.
- A summon entry in `data/formation_spells.json` is
  `"SUMMON": {"MONSTER": <catalog name>, "BEHAVIOUR": "turret" | "monster", "TEXTURE": <path>, "FRAME": [x, y, w, h]}`.
  On a spell that has one, it replaces the spell's normal effect.
- Yours to decide: how ids work for units that appear mid-battle (the
  presentation keys everything by id, and ids must never be reused); whether
  effects with no HP change should still report every unit they touch; and the
  numbers. Start from the tables above and tune the strike share, shape shares
  and scales until seeded battles with random legal choices mostly end in 4 to
  10 rounds. `FormationGrid.gd` belongs to FRM-1: if its `SHARES` need other
  values, override them here. A back-row caster must be worth protecting, but
  a front row must not be a death sentence.
- Invariants: never two units on one tile; every unit on its own side's grid;
  a dead unit frees its tile; the winner depends on fighters only, never on
  summons.
- Commit body: the final interface with signatures, the tuned numbers with
  before and after, the round-count spread over the seeds, and any rule above
  that turned out unclear and how you read it.

**Risk:** Reach with empty lanes, a summoner falling to the same spell as its
summon, and a push onto a tile freed in the same action. Probe each one.

**Validation:**
- Self-contained: `probe_formation_rules.gd` prints `FORMATION_RULES_OK` and is
  registered in the manifest. It covers each rule with a built position, the
  edge cases under Risk, the summon caps, and at least 100 seeded random
  battles that hold the invariants and end. The command is FRM-1's with the
  script changed. `probe_formation_grid.gd` still passes.

### FRM-5 — An AI that aims, moves and follows orders

**Model:** Opus 5 / GPT Sol

**Model rationale:** The arc AI picks at random. This one weighs moves, aims
and shapes against each other and must feel sensible without being slow or
perfect, which is a balance call.

**Depends on:** FRM-4.

**Touches:**
- `battle/formation/FormationAI.gd` (new)
- `checks/battle/probe_formation_ai.gd` (new)
- `checks/manifests/formation.json`

**End state:**
- One headless entry point takes the rules, the acting unit and an order
  (`any`, `weakest`, `strongest`) and returns a move (or none), an action and
  an aim, all legal.
- It serves the enemy, the player's team on Auto, and monsters. Turrets follow
  their fixed rule through the same entry point.
- It prefers shapes that catch more foes, heals when someone needs it, climbs
  its Resonance ladder, spends a ready Level IV, and moves when that clearly
  helps (a better row for its archetype, a better aim, or cover behind an
  ally).
- Orders change who single-target actions hit, and break ties between aims.

**Implementation (brief):**
- The space is small: at most 5 positions, a dozen actions and 15 aims. Score
  it through the rules' forecast and keep a little seeded randomness, so
  battles differ.
- The AI must not change state or use the battle's own random stream in a way
  that makes a replay differ when the player only looks at options.
- Do not reuse `ai/`: those brains are tied to `BattleState` and its maps.
- Commit body: the scoring terms and weights, win rates of this AI against
  random legal play from both sides, the time per decision, and what it still
  does badly.

**Risk:** Everyone huddling in the back row forever, or stepping back and forth
every turn. Measure both over the seeded battles.

**Validation:**
- Self-contained: `probe_formation_ai.gd` prints `FORMATION_AI_OK` and is
  registered. It checks that every choice is legal over at least 100 seeded
  battles with an injected turret and monster; that each order is followed in
  a built position; that the same seed replays the same battle; that it beats
  random play clearly; and that no decision takes longer than 50 ms.

### FRM-6 — The battle scene: turns, aiming, moving, summons and Options

**Model:** Opus 5 / GPT Sol

**Model rationale:** It joins five pieces into one playable flow, with new
input states and a new Options window, and the feel of aiming and moving is a
judgement call.

**Depends on:** FRM-2, FRM-3, FRM-4, FRM-5, FRM-9.

**Touches:**
- `battle/formation/FormationBattle.gd` (new)
- `battle/formation/FormationOptionsWindow.gd` (new)
- `scenes/FormationBattle.tscn` (new)
- `checks/battle/probe_formation_battle.gd` (new)
- `checks/battle/capture_formation_battle.gd` (new)
- `checks/manifests/formation.json`

**End state:**
- The scene opens on FRM-9's selection screen over the empty stage. Start
  closes it, places the team by the rule in "Placing the team" and begins the
  battle. R, and accept once the battle is over, lead back to it.
- The scene plays from start to finish with keyboard and mouse, in the arc
  prototype's look and pacing.
- The menu is Action, Item, Move, Options, Run.
- **Aiming:** area spells move an aim tile by tile and show every tile they
  will hit; the mouse does the same, and a click confirms. Single-target
  actions cycle through legal targets as they do now.
- **Moving:** Move marks the legal tiles; after a step the menu returns with
  Move dim. Cancel on the main menu undoes the step.
- **Options:** two rows, Allies (Manual / Auto) and Orders (Any / Weakest /
  Strongest). It opens on a player's turn. Esc, or the A key as a shortcut for
  Auto, also takes control back while the team is on Auto; the change applies
  from the next fighter's turn.
- **Summons** appear on their tile, get a feet bar and a world board, act
  visibly on their turn, and leave when they fall or their summoner does.
- Multi-strike actions show one number per strike.

**Implementation (brief):**
- Copy the turn loop, unit motion and input structure of
  `battle/arc_prototype/ArcBattlePrototype.gd`. Preload its unchanged HUD
  pieces (`ArcActionMenu`, `ArcFeetBars`, `ArcPromptPlate`, `ArcPixelDraw`,
  `ArcWorldBoards`) and `effects/HopDamageNumber.gd` as they are. Leave out
  the side cards and the number-style test keys.
- `ArcWorldBoards.setup` takes the full list of units once. Find a way to add
  summons mid-battle without editing that file, and say what you did.
- `FormationOptionsWindow.gd` is drawn with the same window art, fonts and
  highlight as the action menu. Follow `docs/UI_DESIGN.md` section 10c: one
  screen margin, measured text, game fonts only.
- The scene reads the rules and plays back events; it never changes battle
  state on its own.
- Commit body: the input states, how Auto hands control over and back, how
  summons join the boards, and anything in FRM-2 to FRM-5's interfaces that
  did not fit.

**Risk:** With summons out there can be 12 units, so boards, bars and numbers
may collide. Auto switched in the middle of aiming must not act twice.

**Validation:**
- Self-contained: `probe_formation_battle.gd` prints `FORMATION_BATTLE_OK` and
  is registered. It loads the scene; picks a team of two and then of four and
  checks their tiles; walks menu, move, undo, aim, cancel and
  cast with real input events; toggles Auto during aiming; injects a summon
  table and checks that a turret and a monster appear, act and leave; runs a
  whole battle on Auto; and checks that windows keep the screen margin. The
  arc and formation probes still pass:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation`
  and the same with `-Filter arc`.
- Deferred: how aiming, moving, Auto and a full board with summons look and
  feel.

### FRM-7 — Put the chosen summon spells into the game

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Once Henri has chosen the spells and creatures, this is
data entry against a fixed format.

**Depends on:** FRM-6, and **Henri's answer to "Open decision" (blocking)**.

**Touches:**
- `data/formation_spells.json`
- `data/formation_pool.json`
- `battle/formation/FormationBattle.gd` (the enemy roster constant only)
- `checks/battle/probe_formation_battle.gd`

**End state:**
- Each chosen spell has a `SUMMON` entry in the format given in FRM-4, with
  exactly the creature and behaviour Henri named.
- Each fighter he named carries its spell: through the roster key
  `"extra_spells": [<name>]` (`"EXTRA_SPELLS"` in the pool file) if the catalog
  monster does not already know it.
- At least one monster in the player's pool can summon.
- The probe casts every real summon spell once and checks that the right
  creature appears.

**Implementation:** Edit only the four files above. Do not edit the rules, the
spell catalog or the monster catalog, and invent no name. If a spell cannot be
expressed in the format, commit `wip: FRM-7` and report it.

**Risk:** A chosen spell that also has a shape entry keeps its `SHAPE` key;
the rules ignore it when `SUMMON` is present.

**Validation:**
- Self-contained: the `-Filter formation` sweep from FRM-6 passes.

### FRM-8 — Look at the whole battle with fresh eyes

**Model:** Opus 5 / GPT Sol

**Model rationale:** Acceptance is about how the battle reads and feels, which
the sessions that built it cannot judge fairly.

**Depends on:** FRM-7.

**Touches:**
- `battle/formation/FormationStage.gd`
- `battle/formation/FormationBattle.gd`
- `battle/formation/FormationOptionsWindow.gd`
- `battle/formation/FormationSpellWindow.gd`
- `battle/formation/FormationTeamSelect.gd`
- `checks/battle/capture_formation_battle.gd`

**End state:** The deferred checks of FRM-2, FRM-6 and FRM-9 are answered from
captures of real play at the default settings, small defects are fixed, and
larger ones are reported.

**Implementation (brief):** Capture the selection screen, a manual turn (menu, move, aim with each
shape, cast), an Auto battle, and a board at its fullest with summons on both
sides. Read the images. Look for: tiles hidden by sprites, marks that do not
say what will be hit, boards or bars that collide, numbers that cannot be told
apart, and text outside its window. Run the formation and arc sweeps once.
Finish with a short playtest list for Henri.

**Risk:** Redesigning instead of validating. Anything that changes a default
in this file goes to Henri as a question.

**Validation:**
- Deferred: this item is the validation.

### FRM-9 — The team selection screen

**Model:** Opus 5 / GPT Sol

**Model rationale:** The sketch gives the arrangement but not the design. What
to show about a monster, and how to make it read at 240 lines in the game's own
style, has to be worked out by measuring, rendering and looking.

**Depends on:** none. It reads the catalogs and its own pool file, not the
rules.

**Touches:**
- `battle/formation/FormationTeamSelect.gd` (new)
- `battle/formation/FormationPool.gd` (new)
- `data/formation_pool.json` (new)
- `checks/battle/probe_formation_select.gd` (new)
- `checks/battle/capture_formation_select.gd` (new)
- `checks/manifests/formation_select.json` (new)

**End state:**
- `data/formation_pool.json` holds the pool table above as
  `{"TEAM_SIZE": 4, "DEFAULT_TEAM": [0, 3, 6, 2], "OWNED": [{"MONSTER", "LEVEL", "TEXTURE", "FRAME", "EXTRA_SPELLS"}]}`,
  with `FRAME` left out for whole images and `EXTRA_SPELLS` optional.
- `FormationPool.gd` is a headless `RefCounted` that loads the file, refuses a
  bad one with a clear error, returns the information of one owned monster as
  plain data, and turns a chosen list of slots into roster entries with
  `label`, `team`, `monster`, `texture`, `frame`, `tile` and `extra_spells`,
  placed by the rule in "Placing the team".
- `FormationTeamSelect.gd` draws the screen from that plain data and emits
  `confirmed(slots: Array)`.
  - **Right half:** the pool as sprites in a grid of 4 columns, a cursor, a
    mark with the pick order on every chosen monster, how many are chosen out
    of four, and Start.
  - **Left half:** the selected monster, arranged like the reference. On top, a
    plate with its sprite as a portrait, name, Level, element cubes and HP.
    Below it, two panes: ATK, DEF, SPD and LUCK with race, family and
    archetype as separate fields; and its spells by element set, then its
    passives.
- Arrow keys and the mouse move the cursor, and the left half follows at once.
  Accept or click chooses or removes a monster. A fifth pick is refused
  visibly. Start works with at least one chosen.

**Implementation (brief):**
- Measure the reference image before laying anything out: the proportions of
  the plate, panes, rows and gaps. Take its arrangement, not its art or fonts.
- Draw with `battle/arc_prototype/hud/ArcPixelDraw.gd`, the MenuFull window art
  and the game fonts, so it belongs with the action window. Follow
  `docs/UI_DESIGN.md` section 10c. Do not edit anything in
  `battle/arc_prototype/`.
- The cast-iron constraint is width: the canvas is 427x240 art px and the
  longest spell name is 160 art px wide. Walker of the Woods has seven spells
  in two sets, so it is the case to design for. Lilypad Tender and Snowzilla
  cover short lists and passives.
- HP is shown as in battle: the catalog value times `HP_SCALE` (50, from
  `ArcBattleRules.gd`).
- A catalog value of `TBC` or a missing one is shown as `TBC`. Never invent text.
- Commit body: the measurements, the layout chosen and why, and what was left
  off the screen.

**Risk:** Too much text on the left. Cutting information beats shrinking or
clipping it; say what was cut.

**Validation:**
- Self-contained: `probe_formation_select.gd` prints `FORMATION_SELECT_OK` and
  is registered in its own manifest. It checks the pool file against the
  catalog and the sheets, the placement rule for several teams (four strikers,
  four leaders, one alone), real input for choosing, removing, refusing a fifth
  and starting, and that no text leaves its window for any of the ten monsters
  at 1280x720 and 1920x1080. The capture renders Walker of the Woods, Snowzilla
  and a full team; read the images and describe them in the commit.
- Deferred: how the screen feels in use, for FRM-8.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | FRM-1, FRM-2, FRM-3, FRM-9 | geometry and data vs. stage vs. action window vs. selection screen; no shared path. Convergence review after this wave |
| 2 | FRM-4 | the rules boundary; the AI and the scene depend on it |
| 3 | FRM-5 | needs the rules; shares the manifest with FRM-4 and FRM-6 |
| 4 | FRM-6 | joins everything |
| 5 | FRM-7 | data on top of the finished scene; waits for Henri's answer |
| 6 | FRM-8 | validation, standalone: the acceptance is a judgement of look and feel |

## Deliberately excluded

- Launching the game into this battle, or connecting it to the road and world
  map. That follows once Henri keeps the mode, together with moving the rules
  into the simulation layer and retiring the arc prototype.
- Arranging the formation before the battle. The selection screen picks who
  fights; the tiles are assigned automatically.
- Owning, gaining or levelling monsters. The pool is a fixed list.
- Ogre Battle 64's limited attacks per battle and win by damage dealt.
- Auto per fighter, an "attack the leader" order, items, running away, large
  units that fill several tiles, tiles that keep burning, shapes that cross
  sides, and friendly fire.
- Changes to `docs/GAME_DESIGN.md`. It records confirmed rules, and these are
  still an experiment.
