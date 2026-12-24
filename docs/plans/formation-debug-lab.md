# Formation debug Lab

2026-12-24. Henri wants to look at one thing at a time without playing the
game: how a spell animation plays, how a window looks, how monsters react to a
hit. This cycle builds one debug scene for that, the Lab, and connects the
existing cube spell effects to the formation battle. It covers the formation
battle only (`battle/formation/`, `scenes/FormationBattle.tscn`). It is not a
test suite, an editor plugin or a cheat console, and it does not support the
hex battle, the arc prototype, the world map or the map editor.

## Outcome

- One command opens the Lab. In it you pick a reaction, a spell, a window or a
  saved moment, press play, and watch it as often as you like, paused, slowed
  or one frame at a time.
- Whatever the Lab shows is played by the battle's own code, never by a copy.
- A setup is a small file, a **case**. The same case opens in the Lab for
  Henri and renders pictures for an agent.
- Spells play their cube effects in the formation battle, and so in the Lab.
- A key in a running battle saves the moment, and the Lab reopens it.
- Every saved case is opened by a registered check, so a broken Lab is noticed.
- Three one-off formation capture scripts are gone, replaced by cases.

## Decisions and defaults

### Henri's decisions (2026-12-24)

1. The Lab serves the battle he is using now, the formation battle, and nothing
   older.
2. The formation battle keeps the existing cube spell effects.

### Defaults chosen by the plan author (Henri may overrule)

1. The tool is called "the Lab" and lives in `tools/lab/`, which exports leave
   out.
2. Which spell plays which effect stays as `SpellVfxCatalog.specForSpell`
   answers today, from the `VFX` entries in `data/spells.json` and the catalog's
   own fallback. Nothing is reassigned.
3. The caster's flash stays. The effect starts with it, and hits land on the
   effect's own impact beat instead of `CAST_TIME` (0.32 s) after the cast. This
   makes casting slower: most cubes run about 2 s, with the hit past halfway.
   Strikes, Defend and Wait keep their timing.
4. Cubes are drawn at half size, because they were made for 2-unit cells and a
   formation tile is 1 unit. LAB-4 also renders two other sizes for Henri.
5. The moment key is F9, and works only when running from the project.
6. The Lab's own panel uses plain Godot controls. It is a tool, not game UI, so
   the game's window art and `probe_ui_guardrails.gd` do not apply to it.
7. Two capture scripts stay. `capture_formation_stage.gd` measures the camera,
   which the Lab does not do. `capture_formation_spell_sheet.gd` puts every spell
   in one picture, and is what Henri's spell window work is checked with.

## Present-state facts an executing agent must not "fix"

- `scenes/HexBattle.tscn` is still the project's main scene. Leave it.
- The formation battle depends on nine files in `battle/arc_prototype/`. That
  folder is in use. Do not edit, move or delete anything in it.
- Everything under `effects/` is a compatibility surface (`AGENTS.md`, "Working
  safely"). No item here edits a file in it.
- `CubePlaceholderAtlas.gd` and `ElementalCubeRitualEffect.gd` make art in code.
  They are on the known list in `probe_art_from_assets.gd` and stay there.
- `FormationBattle.gd` is on that list too, with 5, for `fit_sprite`,
  `_unit_art` and the drawn markers. Moving any of them to another file makes
  the check fail, and only Henri may change the list. Leave them where they are.
- `Engine.time_scale` slows both the battle's tweens and its
  `create_timer` waits. Pausing the scene tree does not stop those timers.
- After LAB-4, battles last longer in seconds, not in rounds. Do not restore the
  old timing.
- The working tree holds changes and deletions from other sessions, and many
  untracked `.gd.uid` files. Leave them alone.

New scripts use `preload` and no `class_name`, like the rest of
`battle/formation/`.

## Overlap with other active plans

`docs/plans/formation-battle.md` still has FRM-7 and FRM-8 open, and both write
`battle/formation/FormationBattle.gd`. Do not run either at the same time as
LAB-1 or LAB-6. Before LAB-1 and LAB-6, check
`git log -5 -- battle/formation/FormationBattle.gd` and
`git diff -- battle/formation/FormationBattle.gd`. If another session has
uncommitted edits there, stop and say so.

## Shared contract

LAB-3 implements this. LAB-5 and LAB-6 rely on it as written.

**Files.** The Lab finds stations by listing `tools/lab/stations/*.gd`, and
cases by listing `tools/lab/cases/*.json`. Adding either never edits `Lab.gd`.

**A station** extends `res://tools/lab/LabStation.gd`, which extends `Node`:

```gdscript
## One thing visible started, for the Lab's event list.
signal beat(what: String, detail: String)

func id() -> String                       # "reactions"; also the case's "station"
func title() -> String                    # the button's text
func fields() -> Array[Dictionary]        # the controls, see below
func open(setup: Dictionary) -> void      # awaited; builds the state, stands still
func play() -> void                       # awaited; plays once, from the opened state
func close() -> void                      # frees everything it built
```

A field is `{"key": String, "label": String, "kind": "choice" | "number" |
"toggle" | "text", "options": Array, "default": Variant}`. `options` is
`[min, max]` for a number and absent for a toggle or a text. A key missing from
`setup` takes the field's default. A station whose state only stands still
returns from `play()` at once.

**A case** is
`{"station": String, "title": String, "view": [width, height], "setup": {},
"shots": [seconds, ...]}`. `shots` are seconds of battle time after `play()`
starts; `0.0` is the opened state. File names start with the station's id.

**The command** is `tools/lab/lab.ps1`:

| Call | Does |
|---|---|
| `lab.ps1` | opens the Lab on the last setup used |
| `lab.ps1 -Case <name>` | opens that case |
| `lab.ps1 -Case <name> -Shots` | renders its pictures and quits |
| `lab.ps1 -List` | prints every case with its title |

`-Case` accepts a wildcard with `-Shots`. Pictures go to
`battle_output/lab/<case>/<seconds>.png`, plus `sheet.png` with all of them side
by side. A picture is drawn in a viewport of the case's `view` size, so a smaller
screen does not cut it.

## Items

### LAB-1 — Move playback out of the battle script

**Model:** Opus 5 / GPT Sol

**Model rationale:** It draws a new boundary through a 1,657-line script where
playback, camera, windows and input share private state, and every later item
builds on where that line falls.

**Depends on:** nothing.

**Touches:**
- `battle/formation/FormationBattle.gd`
- `battle/formation/FormationPlayback.gd` (new)
- `checks/battle/probe_formation_battle.gd`
- `checks/battle/capture_formation_battle.gd`
- `checks/battle/capture_formation_stage.gd`

**End state:**
- `FormationPlayback.gd` turns one action's list of events, in the format of
  `FormationRules._event`, into what is seen: lunges, knocks, dodges, flashes,
  numbers, pushes, falls and summons.
- It can be handed a list written by hand, for events no rule produced. What it
  needs to know about a unit comes from the entry it was given, not from asking
  the rules whether the event is possible.
- It signals each visible start: the event, and the seconds since the action
  began.
- `FormationBattle.gd` offers a public way to put a roster on the board and
  stand still, without starting turns, and to play one list of events there.
- A battle looks exactly as before, to the frame.

**Implementation (brief):** Today `_perform` asks the rules, `_play` schedules
the reactions on timers, `_react` and the motion functions move the units, and
all of them read `_units`, `_boards`, `_stage` and `_generation`. The tension is
where the unit table belongs: the camera, the feet bars, the boards and the
input all read it too. Decide that, and keep the interface small enough that a
later change to how a hit looks touches only the new file. LAB-4 will add spell
effects working only inside `FormationPlayback.gd` and a file of its own, so
playback must already reach the stage, the arena node and the caster's and
targets' positions, and the wait before a spell's hits must be in its hands.

Invariants: leaving a battle in the middle of an action stays safe (the
generation check), the phases and `focus_point`/`camera_frame` stay in the
scene, and `acted` still fires before playback. `_unit_art`, `fit_sprite` and
the drawn markers stay in `FormationBattle.gd` (see the present-state facts).
Checks read private members of the scene (`_units`, `_root`, `_forward`,
`_boards`, `_number_layer`, `_landing`); update the three listed scripts only
where a member they read has moved.

Prove "exactly as before" with a throwaway script in `debug/` (gitignored). Run
the same seeded battle on Auto with `--fixed-fps 60`, before and after the
change, and write every unit's position and sprite colour and the count of
numbers for each frame. The two files must be identical.

Record in the commit body: the interface (function names and what each expects),
where the unit table went and why, and the comparison's result.

**Risk:** A timer that fires in another order moves a number by a frame. The
frame comparison shows it.

**Validation:**
- Self-contained: the frame comparison above, and
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation`
  and the same with `-Filter art_from_assets`.

### LAB-2 — The rules remember their commands and can replay them

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Two files, no design left open: a list appended to in four
known functions, one function that runs it again, and an exact equality check.

**Depends on:** nothing.

**Touches:**
- `battle/formation/FormationRules.gd`
- `checks/battle/probe_formation_rules.gd`

**End state:**
- `FormationRules.gd` has `var history: Array[Dictionary] = []`, documented as
  "every command this battle has taken, in order. Read only."
- `setup` empties `history` and keeps deep copies of its three arguments in
  `var _start := {}` under the keys `roster`, `seed` and `table`.
- These functions append one entry each, only when the command was accepted:

  | Function | Entry |
  |---|---|
  | `begin_turn` (when it returns a unit) | `{"do": "turn"}` |
  | `move` | `{"do": "move", "id": id, "tile": tile}` |
  | `undo_move` | `{"do": "undo", "id": id}` |
  | `act` | `{"do": "act", "id": actor_id, "action": action, "aim": aim}` |

- `func moment() -> String` returns `var_to_str` of
  `{"roster", "seed", "table", "history"}`.
- `func replay(text: String, count: int = -1) -> bool` reads that with
  `str_to_var`, calls `setup`, then runs the first `count` entries, or all of
  them for -1. It returns false with a `push_error` starting
  `"FormationRules: replay"` when the text is not such a dictionary or a command
  is refused.
- `func stand_ready(id: int) -> void`, documented as "Opens the unit's turn with
  everything it knows castable. For checks and the Lab; not part of `history`."
  It calls `_open_turn(id)` and clears `_monsters[id].spell_cooldowns` and
  `_basic_cooldowns[id]`. Then, for every spell in `_monsters[id].spellSets`, it
  adds each of `spell.getElements()` that `_monsters[id].elements` lacks, and
  sets `_monsters[id].resonance_bars` to 3 for each of
  `spell.getResonanceElements()`. The elements matter: `Monster.can_cast`
  refuses a spell of an element the monster does not have.

**Implementation:** Use `var_to_str`, not JSON. JSON turns `Vector2i` into text
and whole numbers into floats, and `act` refuses an aim of another type. In
`move`, `undo_move` and `act`, append right after the existing refusal branch.
`setup` already clears every other list near line 223; clear `history` there.
Write a replayed command by calling the same public function, so it is checked
again.

Do not record `forecast`, `affected` or anything the AI asks. Do not change any
number, roll, event or existing function signature. Do not edit
`FormationAI.gd` or `FormationBattle.gd`.

In the probe, add one section and list it in the header comment like the others:
let `FormationAI.choose` play both sides of a battle for 30 turns, including a
`move` whenever it returns one, with one `move` followed by `undo_move`. Take
`moment()`, replay it on a new rules object, and require equal `fighters`,
`current_id`, `round_number`, `rng.state` and `history`. Then play one more
identical `act` on both and require equal events. Also require that `replay` of
`"{}"` returns false. Last, give a fighter a spell of an element it lacks through
`extra_spells`, and require that `can_use` refuses that spell before
`stand_ready` and allows it, and every other spell it has, after.

**Risk:** A command changed by a check that writes `fighters` directly is not in
the history. That is expected; the history covers play, not edits.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation_rules`
  passes, and so does `-Filter formation_ai`.

### LAB-3 — The Lab, with its first station: reactions

**Model:** Opus 5 / GPT Sol

**Model rationale:** It designs the shell that every station plugs into, and its
value rests on judgement: time controls that do not change what is shown, and a
panel that is quick to use.

**Depends on:** LAB-1, LAB-2.

**Touches:**
- `tools/lab/Lab.tscn`, `tools/lab/Lab.gd`, `tools/lab/LabStation.gd` (new)
- `tools/lab/LabTime.gd`, `tools/lab/LabCase.gd`, `tools/lab/LabShots.gd` (new)
- `tools/lab/lab.ps1` (new)
- `tools/lab/stations/ReactionsStation.gd` (new)
- `tools/lab/cases/reactions_*.json` (new)
- `battle/BattleOutputPaths.gd`
- `checks/battle/probe_lab.gd`, `checks/manifests/lab.json` (new)
- `docs/DEVELOPMENT.md`

**End state:**
- The shared contract above works as written, from the command line and by hand.
- Time controls: pause, one frame forward, speeds 0.1, 0.25 and 1, play again,
  and loop. All have keys, listed on the panel.
- An event list shows each `beat` with its time in seconds.
- `Reactions` offers two ways to play:
  - **By hand:** an attacker, one or more targets, an event and an amount. Every
    kind in `FormationRules.EVENT_KINDS` can be picked, plus a critical hit and
    several strikes in a row, whether or not a rule would allow it.
  - **A real action:** any fighter of the pool uses any basic action or any
    spell of `data/spells.json` on any legal aim. It is always castable: charges
    are filled and cooldowns cleared.
- The monsters and spells offered come from the data files, so a new one appears
  without touching the Lab.
- Saving `data/spells.json`, `data/formation_spells.json` or
  `data/formation_pool.json` while the Lab is open shows the change in the case
  that is open. The icon sheet already does this (`FormationSheetReload.gd`).
- There is a case for every event kind, one for a critical hit, one for a miss
  among three strikes, and one for an area spell on four targets.
- `probe_lab.gd` opens every case in the folder headless, plays it to its end
  and closes it, and fails on an unknown station, an unknown key in `setup`, an
  error, or a node left behind. Marker `LAB_OK`, failures `LAB_FAILURE`.
- `docs/DEVELOPMENT.md` has a short section on the Lab: the command, the keys,
  and how to add a case and a station.

**Implementation (brief):** The Lab hosts the real `scenes/FormationBattle.tscn`
and drives it through the public functions LAB-1's commit names. For a real
action, give the fighter the spell with the roster key `extra_spells`, then call
`FormationRules.stand_ready`, which LAB-2 adds. If something
cannot be reached that way, do not reach into private members to get it: commit
`wip: LAB-3` and report which door is missing.

The time controls are the hard part. Use `Engine.time_scale`, since the battle's
waits ignore a paused tree. Check that the panel stays usable at a scale of 0,
and that "one frame" moves the same amount every time. Nothing here can play
backwards; "play again" from an identical opening is the substitute, so opening
a case twice must give the same picture. Render pictures with `--fixed-fps 60`,
so the same case gives the same images on every run.

Whether changed data is read again in place or by restarting on the same case is
yours to decide; a scene starts in about 1.3 s here. `SpellReferences` and
`MonsterReferences` may keep what they read.

`lab.ps1` runs without a prompt and passes Godot's exit code on. Give
`BattleOutputPaths.gd` a `LAB := "lab"` constant and use it for pictures and for
the last setup used. Register the probe in `checks/manifests/lab.json`, in the
format of `checks/manifests/formation.json`.

Do not start an interactive window yourself. `-Shots` opens one briefly, as the
capture scripts do, and is fine.

Record in the commit body: how one frame is stepped, how changed data is read,
and anything in the shared contract that had to be read more narrowly.

**Risk:** The Lab slowly becomes a second battle. If a station computes damage,
places a unit or times a hit, it is doing the battle's work.

**Validation:**
- Self-contained: `-Filter lab` and `-Filter formation` sweeps pass; two runs of
  `-Case "reactions_*" -Shots` give identical files; read the sheets and say in
  the commit body what they show.
- Deferred: whether the panel and its keys are quick to use by hand.

### LAB-4 — Cube effects in the formation battle

**Model:** Opus 5 / GPT Sol

**Model rationale:** Effects made for another board, camera and unit size have
to look right on this one without editing them, and timing the hit to the effect
changes the battle's rhythm.

**Depends on:** LAB-1, LAB-3.

**Touches:**
- `battle/formation/FormationSpellEffects.gd` (new)
- `battle/formation/FormationPlayback.gd`
- `checks/battle/probe_formation_effects.gd` (new)
- `checks/manifests/formation.json`
- `tools/lab/cases/reactions_spell_*.json` (new)

**End state:**
- Casting a spell in the formation battle plays the effect
  `SpellVfxCatalog.specForSpell` gives it, on the tiles and units it lands on.
- Hits, heals and statuses start on the effect's impact beat:
  `get_action_hold_seconds()` where the effect has it, otherwise its duration
  times `SpellVfxCatalog.actionHoldFraction`.
- An area effect covers the tiles hit, the empty ones included, and no others.
- Effects obey the Lab's pause and slow motion, and are gone when a battle is
  left in the middle of a cast.
- Basic actions, turrets' shots, Defend and Wait are unchanged.
- There is one Lab case for each spell the ten pool monsters know (25 today),
  each with shots before, on and after the impact.

**Implementation (brief):** `HexBattleCombatFeedback._startCast` shows a full
cast: context, footprint, spec, facing, seed, live cap, hold. Mirror what it
does, not its queue. What is known:

- `VfxCastContext` takes world positions and body boxes and knows no board.
- `HexVfxFootprint` can be filled by hand, field by field, with `cell_shape`
  square; only its `fromCells` needs a map.
- `SpellVfxSpec.frontToward` gives the facing.
- The cubes assume 2-unit cells (`CELL_PITCH_U`) and bodies about 1.5 units
  tall. Here a tile is 1 unit and a sprite about 1. An effect cannot be told
  another unit size.
- `CubePlaceholderEffect._writeInstances` writes each cube relative to the
  effect's own position, and its shader takes a cube's size from the model
  matrix. So an effect under a parent scaled to one half, given a context and a
  footprint enlarged twice about its own position, should land in the right
  place at half size. That comes from reading the code and has not been run.
  Check it for the two rituals and the cross-filter sparkle too, which are other
  classes.

The board is turned 40 degrees, so tiles are not aligned with the world axes.
Look at whether a square area still reads as one. The camera comes close and
frames the caster and the landing tiles; check that tall effects stay in view,
and report it if they do not, rather than changing the camera.

Decide the default size by looking, starting from one half. Render the same
three spells (one single target, one 3 x 3, one whole side) at the chosen size
and at one smaller and one larger, into `battle_output/lab/cube_sizes/`, for
Henri.

`effects/` is not to be edited. If an effect cannot be made to work from
outside, leave that spell on the caster's flash, say which, and say why.

Record in the commit body: the size chosen and why, the seconds from cast to hit
for each of the 25 spells, and every spell whose effect does not fit well.

**Risk:** Casting becomes slow enough to bore. The measured seconds let Henri
judge that. Live effects are the other risk: `max_live` must hold when an Auto
battle runs fast.

**Validation:**
- Self-contained: `probe_formation_effects.gd` (marker `FORMATION_EFFECTS_OK`)
  casts all 25 spells headless and checks that an effect was made, that its
  first hit starts within one frame of the hold, that its footprint is exactly
  the tiles of `rules.affected`, and that nothing is left after leaving in the
  middle of a cast. `-Filter formation`, `-Filter lab` and `-Filter vfx` sweeps
  pass. `git diff --stat HEAD -- effects` is empty.
- Deferred: how the cubes look and how fast a cast feels.

### LAB-5 — The UI station

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** The states, how to build each one and the station format are
all fixed below, and existing scripts already build every state.

**Depends on:** LAB-3.

**Touches:**
- `tools/lab/stations/UiStation.gd` (new)
- `tools/lab/cases/ui_*.json` (new)

**End state:** `UiStation.gd` has id `"ui"`, title `"UI"`, and these fields:

| Key | Kind | Options | Default |
|---|---|---|---|
| `state` | choice | the ten states below | `"select_empty"` |
| `slot` | choice | the pool's monsters by name, stored as slot number | 0 |
| `spell` | choice | that monster's action and spell names | its first |
| `hp` | choice | `"full"`, `"half"`, `"one"` | `"full"` |

| State | How to build it | Mirror |
|---|---|---|
| `select_empty` | the selection screen, nobody chosen | `capture_formation_select.gd`, `_run` |
| `select_full` | the same with `pool.default_team` | the same |
| `select_refused` | full team, then a fifth pick | the `refused` shot there |
| `select_card` | `[slot]` chosen, `spell` clicked | `_click_spell` there |
| `spell_window` | the battle's window on `spell`, over a flat backdrop | `capture_formation_spell_sheet.gd`, `_run` |
| `spell_long` | that window on the pool's spell with the longest name, then the one with the longest description | the same |
| `options` | the Options window from `Battle.OPTION_ROWS` | `FormationBattle._open_options` |
| `battle_menu` | a battle at `slot`'s first turn, menu open | `capture_formation_battle.gd`, `_shoot_turn` |
| `battle_aim` | the same, aiming `spell` | `_shoot_shapes` and `_open_spell` there |
| `battle_full` | twelve units, menu open | `_shoot_full_board` there |

There is one case per state at 1280x720, named `ui_<state>.json`, and
`ui_battle_menu_hd.json`, `ui_battle_aim_hd.json` and `ui_select_full_hd.json`
at 1920x1080. `spell_long` has shots at `0.0` and `2.5`, so the scrolling text
is seen both ways. `select_refused` has shots at `0.0` and `0.14`. Every other
case has the one shot `0.0`.

**Implementation:** Extend `res://tools/lab/LabStation.gd` and mirror
`tools/lab/stations/ReactionsStation.gd` for structure. Copy the building code
from the scripts named above. For the three `battle_*` states send real key
events to the scene, as `capture_formation_battle.gd` does in `_key`, and wait
for the camera as its `_settle` does, before `open()` returns. For `hp`, set
every fighter's `hp` after the battle starts and call `_boards.sync`, as
`_shoot_full_board` does; `"one"` is 1 HP. `hp` has no effect on the other
states. `play()` returns at once, except in `select_refused`, where it makes the
fifth pick, and `spell_long`, where it waits 3 seconds.

`spell_long` finds the two spells by measuring the names and descriptions of the
pool's monsters. Write no new text, name or description anywhere.

Do not edit any window, `FormationBattle.gd`, `Lab.gd`, `LabStation.gd` or the
capture scripts, even to remove what this copies; the last item deals with them. If
a state cannot be built without editing one of them, leave it out, commit the
rest, and name it in the commit body.

**Risk:** A window with nothing drawn passes the check. Look at every picture.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter lab`
  passes. Then run
  `powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1 -Case "ui_*" -Shots`,
  read every picture, and say in the commit body that each shows its state, or
  which does not.

### LAB-6 — Save a moment from a battle and reopen it

**Model:** Opus 5 / GPT Sol

**Model rationale:** Rebuilding a scene in the middle of a battle touches the
turn loop, the unit table, summons and the fallen at once, and where to stop the
replay so the bug can be seen again is a judgement.

**Depends on:** LAB-1, LAB-2, LAB-3.

**Touches:**
- `battle/formation/FormationBattle.gd`
- `checks/battle/probe_formation_battle.gd`
- `tools/lab/stations/MomentStation.gd` (new)
- `tools/lab/cases/moment_*.json` (new)

**End state:**
- F9 in a battle writes a case for the `moment` station to
  `battle_output/lab/moments/` and says so on the prompt for a moment. It does
  nothing on the selection screen or in an exported game. The key is in the F1
  help.
- `lab.ps1 -Case <path or name>` opens it. The station shows the battle just
  before the last action and plays that action the way the battle did, with the
  same numbers.
- A field picks any earlier command as the stopping point.
- From there the battle can also simply go on, played by hand.
- A moment that no longer fits the data, say because a spell changed, is
  reported in words and does not open half built.
- One moment with a summon and a fallen unit is kept as
  `tools/lab/cases/moment_summon_and_fall.json`.

**Implementation (brief):** LAB-2 gives `FormationRules.moment()` and
`replay(text, count)`. Keep that text whole, as one string under `"moment"` in
the case's `setup`; taking it apart into JSON would lose its types.

The history holds an action as soon as the rules take it, while the screen is
still playing it. A bug is usually noticed during or just
after the action, so the useful place to reopen is before the last `act`, not
after it.

The scene needs a way to stand up a battle whose rules are already in the
middle: units on their current tiles, summons with their boards, the fallen out
of sight, the acting unit stepped forward, and the right phase. Prefer extending
the public door LAB-1 made over adding a second one.

The Auto switch and the orders are the scene's, not the rules'. They do not
change what replays, because the AI's choices are in the history. Decide whether
going on by hand should restore them.

If `-Case` with a path needs a change in a file LAB-3 owns, do not make it.
Write moments where the Lab's own lookup finds them, or report it.

**Risk:** A replay that looks right but differs in numbers. Compare events, not
pictures.

**Validation:**
- Self-contained: extend `probe_formation_battle.gd`: after a dozen turns with a
  summon and a fall, press F9, reopen before the last action, play it, and
  require the same events and the same `fighters` afterwards. `-Filter
  formation` and `-Filter lab` sweeps pass.
- Deferred: whether saving and reopening feels quick in real play.

### LAB-7 — Look at it with fresh eyes, then retire the old captures

**Model:** Opus 5 / GPT Sol

**Model rationale:** Whether the cubes suit the board and the Lab is quick to
use are judgements that the sessions that built them cannot make fairly.

**Depends on:** LAB-1 to LAB-6.

**Touches:**
- `checks/battle/capture_formation_battle.gd` (deleted)
- `checks/battle/capture_formation_select.gd` (deleted)
- `checks/battle/capture_formation_spell_window.gd` (deleted)
- `docs/DEVELOPMENT.md`
- `tools/lab/` and `battle/formation/FormationSpellEffects.gd` (small fixes)
- `BACKLOG.md`
- `docs/plans/formation-debug-lab.md` (deleted at closure)

**End state:** The deferred checks of LAB-3, LAB-4 and LAB-6 are answered from
pictures of the Lab's cases. The three scripts are deleted, each only after its
pictures are matched by cases. The cycle is closed as `AGENTS.md` describes.

**Implementation (brief):** Render every case and read the sheets. Judge the
cubes: do they cover what is hit, hide the monsters, or leave the picture, and
does the hit land when it looks like it should? Compare the three sizes from
LAB-4 and say which reads best, but leave the choice to Henri.

Before deleting a capture script, check `git log -3` and `git diff` on it: other
sessions have been changing the spell window and its captures. If one shows
something no case shows, add the case first. The font comparison in
`capture_formation_select.gd` is settled (basis33) and needs no replacement.

Run the whole probe sweep once; this is the cycle's last item. Finish with a
short list for Henri to try by hand: the panel and its keys, a cast at normal
speed, and F9 in a real battle.

**Risk:** Redesigning instead of validating. Anything that changes a default in
this file goes to Henri as a question.

**Validation:**
- Deferred: this item is the validation.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | LAB-1, LAB-2 | the scene and its playback vs. the rules; no shared path |
| 2 | LAB-3 | the shell everything else plugs into; convergence review after it |
| 3 | LAB-4, LAB-5, LAB-6 | playback and effects vs. a station vs. the scene and another station; case files differ by prefix |
| 4 | LAB-7 | validation, standalone: acceptance is a judgement of look and feel |

## Deliberately excluded

- **A general test suite.** The probes already cover the rules. The Lab is for
  looking.
- **An editor plugin or an in-game cheat console.** More to maintain, for what
  the Lab already does.
- **Reloading scripts while running.** Opening the same case again is quick
  enough.
- **Playing backwards.** The battle runs on timers and tweens. Playing again
  from an identical opening does the job.
- **Older battles, the world map and the map editor.** Not in use now.
- **New effects or a new effect for any spell.** Henri kept the cubes. Changing
  which spell uses which is a separate decision.
- **The spell effect debug scene** (`scenes/VFXDebugScene.tscn`) stays as it is.
  It is still where an effect itself is tuned.
