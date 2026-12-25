# Speed curves for the formation battle

2026-12-25. Henri wants to see and change the speed of everything that moves,
grows, shrinks or fades in the formation battle, as a curve on a graph in the
Lab: "I want to be able to tweak the curve, add/remove a dot by clicking on the
curve to add an inflection point etc". Today every speed is a straight line or a
formula in code. This cycle makes a speed plain data (dots on a curve), lets the
battle play by it, and builds the graph in the Lab. Part 1 covers the battle's
own motions and one curve for the whole of each spell effect. Part 2 gives every
movement inside the cube effects a curve of its own. It covers the formation
battle only; the older battles use the same effects and must not change.

## Outcome

- In the Lab, play a spell or a reaction, see its movements by name, click one,
  and its curve opens. Drag a dot, click the line for a new one, remove one, and
  the play shows the result at once.
- Saving writes `data/formation_curves.json`, and the real battle plays it.
- While that file holds no curve, every frame is the same as before this cycle.
- When a curve moves the moment of an effect's impact, the hit and its number
  move with it.

## Words used here

- **Movement:** one thing that changes over time, with a name: "Second cube
  flies", "Knocked back", "Number hops".
- **Owner:** whose movement it is: `battle`, or an effect's profile id, such as
  `cube_arcing_pair`.
- **Curve:** the dots of one movement. Left to right is its time, 0 to 1. Up is
  how far along it is, 0 to 1. Steep is fast, flat is a pause.
- **Usual curve:** what the movement does today.
- **Whole-effect curve:** the movement called `pace` that every effect has. It
  bends the time of the effect as a whole.

Example: Ember Strike's second cube flies for 0.60 s, today in a straight line.
Henri drags a dot to (0.55, 0.24). After 0.33 s the cube has covered a quarter of
the way, and it does the rest in the last 0.27 s: a slow start and a hard
landing. It still lands on the target at the same moment.

## Decisions and defaults

### Henri's decisions (2026-12-25)

1. A curve belongs to the effect, not to one spell. Changing the ring of cubes
   changes Holy Cross, Ice Punch, Peck, Roses at Summers End and Wood Splinter
   alike. There is no "only this spell".

2. The height of the graph is **how far along** the movement is. Henri tried a
   working trial for one spell (`debug/curve_trial.gd`, not in Git) that offered
   both this and a graph of the speed itself, drew their curves this way, and then
   asked for the real thing to be started. Taken from that, not said in so many
   words, so Henri may still overrule it; only the graph in CRV-5 depends on it.
3. Start with a small piece and pause, to see before spending much.

### Defaults chosen by the plan author (Henri may overrule)

1. A battle motion and a whole effect can also be made longer or shorter, by a
   number next to the graph. A movement **inside** an effect keeps its start and
   its end, because others are timed to them: the chips burst when the cube
   lands. Its curve can still be done early and rest.
2. The impact follows the whole-effect curve. A curve inside an effect does not
   move it.
3. Movements that start one after another, such as eleven shots, share a curve.
4. Most curves may go past their end a little and come back. Whole-effect curves
   and movements whose formula cannot go further stop there.
5. All 24 cube effects and the two rituals are covered, not only the 16 effects
   that the pool's monsters use now, since the Lab can cast any spell. The
   cross-filter sparkles (Shine) get the whole-effect curve only.
6. The graph sits at the lower right of the Lab, the movements in the strip below
   the view, where the event list is now. The list stays, as a second tab. The
   window grows to 1704 x 956; the view stays 1280 x 720.
7. Saving is a step of its own (Ctrl+S), so trying things out never changes the
   battle by itself.
8. Movement names are labels of a tool, in plain English. They are not game text.

The accepted layout is
[this picture](references/formation-speed-curves-ember.png), drawn over a real
Lab window. A second one shows
[a shared effect](references/formation-speed-curves-peck.png); its curve is only
drawn, not applied.

## Present-state facts an executing agent must not "fix"

- The sweep's `-Filter` goes by a probe's script name, not by its manifest.
- Everything under `effects/` is a compatibility surface (`AGENTS.md`, "Working
  safely"). Part 1 adds one new file there and edits none. Part 2 is the
  explicitly scoped exception, for the files its items name.
- Callers of the cube effects and rituals: `battle/formation/FormationSpellEffects.gd`,
  `battle/HexBattleCombatFeedback.gd` and `battle/HexBattleVisualAdapter.gd` with
  `effects/HexBattleVfxBridge.gd`, `effects/VFXDebugController.gd`, and the probes
  in `checks/vfx/` and `checks/battle/`. Only the first ever hands over curves, so
  for all others nothing changes by construction. Keep it that way.
- `effects/HopDamageNumber.gd` also serves the arc prototype. Do not edit it.
- `battle/arc_prototype/` has a motion table that looks the same as
  `FormationPlayback`'s. It is a frozen copy. Do not edit it.
- Knocked back is abrupt on purpose: out at once, a stay, back at once. Its usual
  curve is flat at 100%.
- Which effect a spell has stays as `SpellVfxCatalog.specForSpell` answers.
- `cube_ceiling_collapse` and others keep some turning or drifting that runs with
  the clock (`t * 14.0`, `t * 32.0`, a trembling size). Those are not movements
  with a start and an end, and get no curve.
- `docs/VFX_DESIGN.md` holds uncommitted edits by Henri. No item touches it.
- The working tree holds changes and deletions from other sessions, and many
  untracked `.gd.uid` files. Leave them alone.

New scripts use `preload` and no `class_name`, like the rest of
`battle/formation/`.

## Overlap with other active plans

- The Lab's own cycle is closed, so `tools/lab/` and
  `battle/formation/FormationSpellEffects.gd` are free.
- `docs/plans/formation-shared-resonance.md` has SHR-6 open. It touches
  `FormationTeamBars.gd`, `BACKLOG.md` and its own file. Nothing here writes the
  first; only the last item here writes `BACKLOG.md`.
- `docs/plans/formation-battle.md` has FRM-7 and FRM-8 open, on
  `FormationBattle.gd`. No item here writes that file.

## Shared contract

CRV-1 implements the first two. The rest rely on all of it as written.

### `effects/MotionCurve.gd`

`extends RefCounted`. The dots of one movement and the sums on them.

```gdscript
## How a movement goes without a curve.
enum Shape {LINEAR, SMOOTH, SQUARE, CUBE}

## [time, height, slope in, slope out] of each dot, by time. The first is at 0, the last at 1.
var dots: Array[PackedFloat64Array] = []

static func from_rows(rows: Array) -> RefCounted   # null when problem(rows) != ""
static func problem(rows: Variant) -> String       # what is wrong in words, or ""
static func usual(shape: Shape) -> Array           # rows, see below
static func undo_shape(shape: Shape, height: float) -> float
func rows() -> Array                               # plain arrays of floats, for JSON
func at(time: float) -> float                      # the height; time is held to 0..1
func slope(time: float) -> float                   # the speed, 1.0 being the average
func first_reaching(height: float) -> float        # the earliest time at() >= height, or 1.0
```

Between two dots `a` and `b`, `w` apart, with `u` running from 0 to 1, the height
is the cubic that has the dots' heights and slopes:

```gdscript
(2*u*u*u - 3*u*u + 1) * a.height + (u*u*u - 2*u*u + u) * w * a.slope_out \
	+ (3*u*u - 2*u*u*u) * b.height + (u*u*u - u*u) * w * b.slope_in
```

This is chosen because today's formulas are exactly two dots of it:

| Shape | Formula | Rows |
|---|---|---|
| LINEAR | `q` | `[0,0,1,1], [1,1,1,1]` |
| SMOOTH | `q*q*(3-2*q)` | `[0,0,0,0], [1,1,0,0]` |
| SQUARE | `q*q` | `[0,0,0,0], [1,1,2,2]` |
| CUBE | `q*q*q` | `[0,0,0,0], [1,1,3,3]` |

`undo_shape` answers at which `q` a shape is that high: `height`;
`0.5 - sin(asin(1 - 2*h) / 3)` with `h` held to 0..1; `sqrt(maxf(h, 0))`;
`signf(h) * pow(absf(h), 1.0/3.0)`.

### `battle/formation/FormationCurves.gd` and `data/formation_curves.json`

```json
{
	"battle": {"walk": {"LENGTH": 1.0, "DOTS": [[0, 0, 0, 0], [1, 1, 0, 0]]}},
	"cube_arcing_pair": {"pace": {"LENGTH": 0.8, "DOTS": [[0, 0, 1, 1], [1, 1, 1, 1]]}}
}
```

`LENGTH` is how many times as long as usual. The file starts as `{}`, and a
movement that is not in it plays as today. All functions are static, and what is
loaded is shared by everything that runs:

```gdscript
const PATH := "res://data/formation_curves.json"
const BATTLE := "battle"
const PACE := "pace"
## The battle's own movements: name -> {"label", "seconds", "rows", "free"}. See CRV-1.
const MOVEMENTS := {...}

static func curve(owner: String, movement: String) -> RefCounted   # a MotionCurve, or null
static func length(owner: String, movement: String) -> float       # 1.0 when there is none
static func of(owner: String) -> Dictionary       # name -> MotionCurve, of all it has
static func put(owner: String, movement: String, rows: Array, length: float) -> void
static func forget(owner: String, movement: String) -> void
static func data() -> Dictionary                  # everything, as in the file; a copy
static func take(data: Variant) -> String         # replaces everything; what is wrong, or ""
static func reload() -> String                    # from PATH; what is wrong, or ""
static func save() -> String                      # to PATH; what is wrong, or ""
static func clear() -> void                       # as if the file were {}
```

The file is read at the first question. A file with a mistake is reported with
`push_error` and counts as `{}`.

**Every check that compares with today's look calls `FormationCurves.clear()`
first**, or it would fail as soon as Henri saves a curve.

### What moved, for the Lab

`FormationPlayback` and `FormationSpellEffects` each have

```gdscript
## A movement begins, or for an effect: all of them are known. For the Lab.
signal moved(movement: Dictionary)
```

with `{"owner", "name", "label", "unit": the unit's id or -1, "from": seconds of
battle time after the play began, "seconds": how long it takes, "usual": how long
without its LENGTH, "rows": its usual curve, "free": whether its ends may be at any
height, "bent": whether time in it can be made longer}`.

## Items

### CRV-1 — A curve as data

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Two small scripts, a data file and a probe, whose names,
formulas and values are all written out above and below. Nothing is left to judge.

**Depends on:** nothing.

**Touches:**
- `effects/MotionCurve.gd` (new)
- `battle/formation/FormationCurves.gd` (new)
- `data/formation_curves.json` (new)
- `checks/battle/probe_formation_curves.gd` (new)
- `checks/manifests/formation_curves.json` (new)

**End state:** Both scripts have exactly the constants and functions of "Shared
contract". `data/formation_curves.json` is `{}` and a line break.
`FormationCurves.MOVEMENTS` holds, in this order:

| Name | Label | Seconds | Rows | Free |
|---|---|---|---|---|
| `walk` | Walks to a tile | 0.22 | LINEAR | false |
| `lunge` | Lunges | 0.20 | `[0,0,2,2], [0.5,1,2,-2], [1,0,-2,-2]` | false |
| `flash` | Flashes | 0.32 | the same as `lunge` | false |
| `knock` | Knocked back | 0.16 | `[0,1,0,0], [1,1,0,0]` | true |
| `dodge` | Dodges: how far | 0.44 | `[0,0,s,s], [a,1,s,0], [b,1,0,-r], [1,0,-r,-r]` | false |
| `dodge_hop` | Dodges: how high | 0.44 | `[0,0,4*s,4*s], [a,0,-4*s,0], [b,0,0,2*r], [1,0,-2*r,-2*r]` | false |
| `push` | Pushed to a tile | 0.16 | LINEAR | false |
| `fall` | Fades out | 0.45 | LINEAR | false |
| `appear` | Fades in | 0.24 | LINEAR | false |
| `appear_glow` | Its glow fades | 0.16 | LINEAR | false |
| `hop` | Number hops | 0.20 | `[0,0,4,4], [1,0,-4,-4]` | false |

where `a = 0.14 / 0.44`, `b = 0.26 / 0.44`, `s = 1 / a`, `r = 1 / (1 - b)`, written
as constant expressions. Heights are shares of the distance, height, colour or
opacity that the motion has in `FormationPlayback.gd` today.

**Implementation:**

- `problem` refuses, naming the dot: anything that is not a list of at least two
  lists of four finite numbers; a first time that is not 0 or a last that is not 1;
  two times less than 0.01 apart or out of order; a height outside -0.5 to 1.5.
- `at` finds the segment with a loop and allocates nothing.
- `slope` is the derivative of the cubic, divided by nothing: a straight line from
  0 to 1 has 1.0.
- `first_reaching` looks at 257 equal times for the first that is high enough,
  then halves the step before it 20 times.
- `take` checks everything before it replaces anything: owners and movements are
  not empty, `LENGTH` is a number from 0.1 to 10, `DOTS` passes `problem`, there
  are no other keys, and every movement of `battle` is in `MOVEMENTS`. Names of
  effects are not checked here, since this script must not load the effect catalog.
- `save` writes `JSON.stringify(data(), "\t")` and a line break, with owners and
  movements sorted by name and numbers rounded to 4 decimals (`snappedf`).
- Copy the way of `content/SpellReferences.gd` for "read once, and again on
  `reload`", but do not reuse its loader.
- Do not change `FormationPlayback.gd`. Its constants stay until CRV-3.

`probe_formation_curves.gd` (`extends SceneTree`, marker `FORMATION_CURVES_OK`,
failures as `FORMATION_CURVES_FAILURE: ...` on stderr and exit code 1, like
`checks/battle/probe_formation_grid.gd`) checks:
1. Each shape's rows give its formula at 1001 times within 1e-9, and `undo_shape`
   gives the time back within 1e-6.
2. `lunge`, `dodge` and `dodge_hop` match the formulas in `FormationPlayback.gd`
   (`dodge_offset`, with away 1 and height 1) at 1001 times within 1e-6.
3. `slope` agrees with a numerical one within 1e-3; `first_reaching` on LINEAR is
   the height itself within 1e-5, and on `lunge` with height 1.0 it is 0.5 within
   1e-3.
4. `problem` and `take` refuse one example of each mistake above, and `take`
   leaves the earlier curves in place then.
5. `data`, `take` and a file written elsewhere (`user://`, removed afterwards)
   give the same curves back. The probe never writes `PATH`.
6. The file at `PATH` is valid.

Register it in the new manifest with
`{"script": "res://checks/battle/probe_formation_curves.gd", "marker":
"FORMATION_CURVES_OK", "timeout": 60, "expect": "pass", "gate": true, "renderer":
false, "note": ""}`, in the form of `checks/manifests/formation.json`.

**Risk:** 32-bit numbers. `Vector4` and `Curve` would lose the precision that
"the same as today" rests on; use `PackedFloat64Array`.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation_curves`

### CRV-2 — Record how everything moves today

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** Two recording probes with a stated content, built after
existing probes that already solve the hard part (equal frames). No product code
and no judgement.

**Depends on:** nothing. It must be committed before CRV-3 and CRV-7 change any
moving code.

**Touches:**
- `checks/battle/probe_formation_motion.gd` (new)
- `checks/fixtures/formation_motion.json` (new)
- `checks/vfx/probe_effect_poses.gd` (new)
- `checks/fixtures/effect_poses.json` (new)
- `checks/manifests/formation_motion.json` (new)

**End state:** Two gating probes compare today's movement with a recording made
from the code before this cycle. Both pass.

**Implementation:**

`probe_formation_motion.gd` (marker `FORMATION_MOTION_OK`): copy the way
`checks/battle/probe_formation_effects.gd` runs itself a second time with
`--fixed-fps` and `--inner`, with 60 frames a second. Open
`res://scenes/FormationBattle.tscn`, and for each play below call
`stand(roster, 0)` with that probe's `_roster(0)`, wait 0.3 s, start
`_scene.play(0, action, events, {}, fighters)`, and record 80 frames. Events have
the keys that `tools/lab/stations/ReactionsStation.gd`, `_event`, gives them. The
foe is the first living unit of team B.

| Play | Action | Events |
|---|---|---|
| hit | Punch | a hit of 150 |
| critical | Punch | a critical hit of 999 |
| strikes | Punch | hit, miss, hit on one foe, strikes 0, 1, 2 |
| miss | Punch | a miss |
| heal | "" | a heal of 40 on the actor |
| effect | "" | an effect on the foe |
| down | Punch | a hit, then the foe is down |
| push | Punch | a hit, then a push one tile back |
| move | "" | the actor moves to a free neighbouring tile |
| summon | "" | a summon next to the actor, its entry passed in `fighters` |
| leave | "" | the foe leaves |

Per frame, for the actor, the foe and a summoned unit: the root's position minus
its position at the start, the sprite's `modulate` and whether the root is
visible; and for the first child of the number layer the `position.y` of each
glyph minus that of the first frame it is seen in. Round to 4 decimals and write a
row only when it differs from the unit's row before, as `[frame, ...]`.

`probe_effect_poses.gd` (marker `EFFECT_POSES_OK`): for every row of
`SpellVfxCatalog.entries()` except `cross_filter_sparkles`, create the effect with
`SpellVfxCatalog.create` on a `Node3D` at the origin, with the element colour
white, `configure_cast_context` with a source at the origin, an impact at
`Vector3(5.5, 0, 1.0)` and one target there with
`VfxCastContext.DEFAULT_TARGET_BODY_BOUNDS`, and `play(7, "battle")`. Seek to
`n / 240` for `n` from 0 to 240. Of a cube effect take `count` and the used part of
`ids`, `positions`, `sizes`, `yaws` and `roles` of `get_pose_buffer()`; of a ritual
the `position`, `scale`, `frame` and `visible` of its Sprite3D children. Store for
each effect six SHA-256 sums, one per 40 steps, over `var_to_bytes` of the values,
and `get_total_duration()` and the hold as numbers. A failure names the effect and
the sixth of the time that differs.

Both probes write their fixture instead of comparing when started with
`-- --record`, say so in their header, and say when that is right: after a
deliberate change of the look, never to silence a failure. If
`res://battle/formation/FormationCurves.gd` exists, both call its `clear()` first,
through `load`, not `preload`, since CRV-1 may not be committed yet.

Record, then run each probe twice more to see that it passes. Keep
`formation_motion.json` below 400 KB.

Do not edit any script outside `checks/`.

**Risk:** A recording that is not the same twice. The camera's orbit moves the
numbers on screen; that is why glyphs are recorded relative to themselves.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation_motion`,
  then the same with `-Filter effect_poses`

### CRV-3 — The battle's own motions play by curves

**Model:** Opus 5 / GPT Sol

**Model rationale:** It replaces every tween of a script whose timing carries the
rules' events, where overlapping motions interrupt each other, and it has to come
out frame for frame the same.

**Depends on:** CRV-1, CRV-2.

**Touches:**
- `battle/formation/FormationPlayback.gd`
- `battle/formation/FormationHopNumber.gd` (new)
- `battle/formation/FormationCurves.gd` (only its `MOVEMENTS`, if one has to be
  corrected)
- `checks/battle/probe_formation_battle.gd` (only if it names a constant that goes)

**End state:**
- Each of the eleven movements of `FormationCurves.MOVEMENTS` plays by its curve
  and its `LENGTH`, or by its usual rows when it has none. There is one way to
  play a movement, not one with and one without a curve.
- The motion times in `FormationPlayback.gd` that `MOVEMENTS` now holds are gone
  from it. Distances, delays, gaps and reading times stay.
- What waits for a movement waits for its present length: a strike lands when the lunge first is at its farthest; a push
  starts when the knock is over; `play` returns when the last is over.
- `moved` is emitted as each movement begins.
- `probe_formation_motion.gd` passes with its fixture untouched.

**Implementation (brief):** The knock is a jump, a stay and a jump, and its two
ends may be at any height: after the last dot the unit is back at rest at once.
The flash blends white with `FLASH_COLOR`, and today starts from whatever colour
the sprite has when two overlap; keep that, or show that the recording and the
Lab's strikes do not change. A turret's blow is the flash at the lunge's length.
Opacity and colour are held to 0..1; positions may overshoot.

`FormationHopNumber.gd` extends `res://effects/HopDamageNumber.gd` and replaces only
how a digit's height follows from time, and how long the number lives when the hop
has another length. That donor file is not edited. The lead-in, the stagger
between digits and the final stay are not movements and stay.

Yours to decide: how a movement is driven (one tween with a method, or something
of its own), and whether reading curves needs a small helper. Record both in the
commit body, and anything in `MOVEMENTS` that turned out to be wrong.

**Risk:** The kill-and-replace rule of `_motion`, where a knock cuts a dodge short
and the unit must still end at its `rest`.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation`.
  Also put a curve on each movement in a throwaway script and read positions back:
  a `walk` with a flat first half has not moved at a quarter of its time, and a
  `lunge` whose peak comes at 0.8 lands its hit then.
- Deferred: whether changed curves look right, for CRV-6.

### CRV-4 — One curve for the whole of an effect

**Model:** Opus 5 / GPT Sol

**Model rationale:** It bends the clock of three kinds of effect from outside,
without touching them, and moves the impact that the whole battle waits for.

**Depends on:** CRV-1, CRV-2.

**Touches:**
- `battle/formation/FormationSpellEffects.gd`
- `checks/battle/probe_formation_effects.gd`

**End state:**
- An effect with a curve called `pace` shows, at each moment, what it usually
  shows at the time the curve says, and lasts `LENGTH` times as long.
- `cast` returns the moment at which that first reaches the usual impact.
- An effect without one plays by its own clock, as now: the same code path.
- `moved` is emitted once by `cast`, for `pace`.
- Nothing under `effects/` is edited.

**Implementation (brief):** An effect is a function of one normalised time
(`seek_normalized`), so it can be led from here instead of running by itself. Mind
that reaching 1.0 ends an effect for good (`is_finished`), while a curve may touch
1.0 before its end; that an effect's own clock must not run beside yours; and that
time standing still (`Engine.time_scale` 0) must stop it as before. The curve is
held to 0..1 and ends at 1. A long throw takes longer than a short one, which is
why `LENGTH` is a share and not seconds.

Extend `probe_formation_effects.gd`: it clears the curves first; then for one spell
of each entry in its `KINDS` it sets a curve with a late impact and a `LENGTH` of
1.5, and requires that the first event comes at the returned moment and that the
effect at that moment shows its usual impact.

**Risk:** A number that shows at the wrong moment. The hold is used by
`FormationPlayback.play` only through the returned value.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation`
- Deferred: whether a changed pace looks right on a cube effect and a ritual, for
  CRV-6.

### CRV-5 — The graph in the Lab

**Model:** Opus 5 / GPT Sol

**Model rationale:** An editor used by hand, where the feel of the mouse decides
whether it is any good, joined to a panel, a clock and stations that already
interact closely.

**Depends on:** CRV-1, CRV-3, CRV-4.

**Touches:**
- `tools/lab/` (all of it)
- `checks/battle/probe_lab.gd`
- `docs/DEVELOPMENT.md` ("The Lab" and the table of outputs)

**End state:**

*The strip below the view* has two tabs, Movements and Events. Movements has one
row per movement of the last play, in the order they began, with its name, its
seconds and a bar for each time it happened, drawn where it happened, with the
curve in it. A line shows the present moment and another where the hit lands. A
movement that has a curve is marked. Clicking a row opens it.

*The graph* at the lower right shows the open movement: its curve, its dots, the
usual curve dashed, the speed faintly behind it, the present moment, time in
seconds below and per cent at the side.

| Do | And |
|---|---|
| click the line | a new dot there; the line does not change until it is dragged |
| drag a dot | it moves; its neighbours limit its time |
| drag a handle of the chosen dot | the slope there; with Alt only on that side, for a corner |
| double click a dot | its slope follows from its neighbours again |
| right click a dot, or Delete | it goes; the first and last stay |
| Ctrl+Z, Ctrl+Y | undo, redo |
| Ctrl+S | save |

A button puts the movement back to the original, and a number sets its seconds
where that is possible. For an effect, a line names every spell the curve changes.
First and last dots move only in height, and only where `free` allows it.

*Seeing it:* after each change the play runs again by itself. When the Lab was
paused, it stops again at the same moment, so the same instant is seen with the new
curve.

*Keeping it:* changes play in the Lab before they are saved. What is not saved is
marked, and closing the window then asks. `data/formation_curves.json` is one of
the files the Lab watches; its own saving does not count as a change from outside.

**Implementation (brief):** The picture named under "Decisions and defaults" is the
accepted layout. The throwaway script that drew it is `debug/curve_editor_sketch.gd`
(not in Git); its drawing may be copied, but it is a still picture, not a design.

A working trial of the graph for one spell is `debug/curve_trial.gd` (not in Git
either; its window opens with `debug/curve_trial.ps1`). Henri used it and had the
real one started, so it is the reference for how the mouse feels. What it settled:
a new dot's slope follows by itself from its neighbours, smooth and never past a
dot's own height (its `Bend.settle`), so that dragging a dot is enough; dragging a
handle makes that slope the user's own, and a double click on the dot gives it back.
The file holds only slopes: a dot read from it counts as automatic when its slopes
are within 0.001 of the ones that would follow by themselves. The curves Henri drew
in it are in `debug/curve_trial.json`.

The rule of the Lab holds: it shows what the battle's code plays. So the graph puts
its curve into `FormationCurves` and plays the case again; it never moves anything
itself. A station hands on what `moved` tells, through a function or signal of
`LabStation` that you design; the Lab still knows nothing about battles. The names
of the spells that share an effect come from `SpellVfxCatalog.specForSpell`.

While a play is on, a dragged dot must not restart it for each pixel. Undo covers
every change of a session, also across movements. Keys go through the Lab's
`_take_key`, and typing in a field must not reach it. `quiet` runs (the pictures
and the probe) write nothing and ask nothing.

Extend `probe_lab.gd`: cases are opened with the curves cleared; the movements of
`reactions_hit` and of one spell are listed with the right names and times; adding,
moving, removing, undoing and restoring a dot through the graph's own functions
gives the expected rows; nothing is written to the data file.

Look at your work: render the whole window with
`tools/godot_quiet.ps1 --fixed-fps 60 --script <a script in debug/>`, as the sketch
does, in at least these states: a battle motion, a cube effect's pace, a corner, an
overshoot, a message about a mistake. Read the pictures and correct what is
unclear.

`docs/DEVELOPMENT.md` gets the strip, the graph, the mouse and key table, and an
example: make the walk start slowly, see it, save it, play a battle.

**Risk:** `Lab.gd` already has 700 lines. The graph and the strip are scripts of
their own.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter probe_lab`,
  then the same with `-Filter formation`; and the check that a data file with a
  mistake is named on the panel.
- Deferred: how it feels to use, for CRV-6.

### CRV-6 — Look at Part 1 with fresh eyes, and let Henri try it

**Model:** Opus 5 / GPT Sol

**Model rationale:** Whether an editor is quick and clear is a judgement that the
session that built it cannot make fairly, and Part 2 multiplies whatever is wrong.

**Depends on:** CRV-3, CRV-4, CRV-5.

**Touches:**
- `tools/lab/`, `battle/formation/FormationPlayback.gd`,
  `battle/formation/FormationSpellEffects.gd` (small fixes)

**End state:** The deferred checks of CRV-3 to CRV-5 are answered from pictures.
Henri has tried the graph, and what he says is dealt with. Part 2 starts after his
word.

**Implementation (brief):** Render the window as CRV-5 did. For one curve each on
`walk`, `knock`, `hop` and the pace of a cube effect and a ritual, compare frames
before and after: does the picture do what the graph says? Is it plain which
movement is open, whether it is saved, and which spells it changes? Leave
`data/formation_curves.json` as you found it.

Finish with a short list for Henri: open the Lab on Ember Strike, make its pace end
in a rush, add and remove a dot, undo, save, and see it in a real battle; then put
it back.

**Risk:** Starting Part 2 before he has tried Part 1.

**Validation:**
- Deferred: this item is the validation of Part 1.

### CRV-7 — Named movements inside the effects

**Model:** Opus 5 / GPT Sol

**Model rationale:** It opens a compatibility surface that older battles share, and
sets the pattern that two cheaper items then repeat over 23 files. The rituals need
judgement about what their movements are.

**Depends on:** CRV-6 and Henri's word to go on.

**Touches:**
- `effects/cube_placeholders/CubePlaceholderComposition.gd`
- `effects/cube_placeholders/CubePlaceholderFrame.gd`
- `effects/cube_placeholders/CubePlaceholderEffect.gd`
- `effects/cube_placeholders/TravelComposition.gd`
- `effects/cube_placeholders/ImpactComposition.gd`
- `effects/cube_placeholders/ArcingPair.gd`
- `effects/ElementalCubeRitualEffect.gd`
- `battle/formation/FormationSpellEffects.gd`
- `checks/vfx/probe_effect_movements.gd` (new) and
  `checks/manifests/cube_vfx_movements.json` (new)

**End state:** Exactly these additions, on which CRV-8 and CRV-9 rely:

```gdscript
# CubePlaceholderFrame
var curves := {}          # movement -> MotionCurve; empty unless a caller gives some
## How far a movement is: by its curve, or `usual`, today's value.
func eased(movement: StringName, q: float, usual: float) -> float
## `q` itself, or, with a curve, the `q` at which `shape` is as far as the curve is now.
func timed(movement: StringName, q: float, shape := MotionCurve.Shape.LINEAR) -> float

# CubePlaceholderComposition
## {"name", "label", "start", "end", "span", "shape"}: sketch time in which the
## first begins and the last ends, how long one takes, and its usual shape.
func movements() -> Array[Dictionary]
static func grown(frame, movement: StringName, t: float, a: float, b: float) -> float
# debris and areaDebris: one more parameter at the end, movement := &""
# throwCube: two more at the end, grows := &"" and flies := &""

# CubePlaceholderEffect and ElementalCubeRitualEffect
func configure_curves(curves: Dictionary) -> void
func movements() -> Array[Dictionary]   # with "start" and "end" as shares of the play
```

- `grown` is `sizeIn` with a name: `frame.eased(movement, phase(t, a, b),
  smooth(phase(t, a, b)))`. `1.0 - grown(...)` is `tail`.
- `timed` is for a movement that decides several things at once (place, arc, turn,
  size): they stay together, and a pause holds all of them.
- Arcing Pair has its six movements, and both rituals have theirs.
- `FormationSpellEffects.cast` hands over `FormationCurves.of(profile)` without
  `pace`, and emits `moved` for each movement, at times that include the pace.
- With no curves, `probe_effect_poses.gd` passes with its fixture untouched, and so
  does every probe in `checks/vfx/` that names a cube.

Arcing Pair, as the model for the tables below:

| Name | Label | Start | End | Span | Shape |
|---|---|---|---|---|---|
| `first_grows` | First cube grows | 0.08 | 0.16 | 0.08 | SMOOTH |
| `first_flies` | First cube flies | 0.16 | 0.55 | 0.39 | LINEAR |
| `first_chips` | First chips | 0.55 | 0.82 | 0.27 | LINEAR |
| `second_grows` | Second cube grows | 0.20 | 0.28 | 0.08 | SMOOTH |
| `second_flies` | Second cube flies | 0.28 | 0.68 | 0.40 | LINEAR |
| `second_chips` | Second chips | 0.68 | 0.95 | 0.27 | LINEAR |

**Implementation (brief):** The invariants of the substrate stay: `sample` is a pure
function of `t` and the frame, and allocates nothing. With `curves` empty, both new
functions return their argument as it came, so today's sums are the same to the
last bit. Time tests in the effects (`if t < b`) stay as they are.

`peakCubes` was measured with today's sizes. A curve can show more cubes at once,
for example when all grow early. Make room for that when there are curves, instead
of reporting an overflow.

The rituals hold ten of the pool's spells. Crownburst's movements are the
cubes appearing, the ring opening, the ring turning, flying apart and vanishing.
Spiral's hang on one path; decide which of climbing, appearing, widening and
vanishing can be told apart by someone watching, and leave out the rest. Their
turning (`_orbitProgress`) is no cubic: give it as many usual dots as keep it
within 0.01, as `"rows"` in place of `"shape"`. The live tunables of the debug
scene must go on working.

`probe_effect_movements.gd` (marker `EFFECT_MOVEMENTS_OK`) requires, for every
effect that declares movements, at 241 times and with the cast of
`probe_effect_poses.gd`: names are unique, labels not empty, `start < end`,
`0 < span <= end - start`; with every movement given its usual dots, each cube is
where it is without them within 0.005; and with one movement given
`[0,0,0,0], [0.5,0.1,0.4,0.4], [1,1,3,3]`, something is different between its start
and end, and nothing is before its start or after its end. Effects that declare
none are printed and counted. The last item makes that a failure.

Record in the commit body why the rituals got the movements they have.

**Risk:** An older battle that looks different. The recorded poses and the callers
listed at the top are the proof; name them in the commit.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter probe_cube`,
  then the same with `-Filter probe_effect`, `-Filter vfx_contract` and `-Filter formation`
- Deferred: whether bending one ritual movement looks right, for CRV-10.

### CRV-8 — The travel and impact effects name their movements

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** The same small substitution in eleven files, each named with
its expression, name, times and shape. The probe from CRV-7 proves every line.

**Depends on:** CRV-7.

**Touches:** in `effects/cube_placeholders/`: `Scattershot.gd`, `CorkscrewBolt.gd`,
`ReturningThrow.gd`, `SkippingStone.gd`, `FlankingVolley.gd`, `CeilingCollapse.gd`,
`GroundTeeth.gd`, `ExpandingShockwave.gd`, `Implosion.gd`, `RollingAvalanche.gd`,
`StaggeredBombardment.gd`.

**End state:** Each file has a `movements()` with exactly its rows below, in this
order, written as in `ArcingPair.gd`, and `sample` uses each name once as told.
"grown" stands for `grown(frame, &"<name>", t, a, b)` with the present two times.

| File | Name | Label | Start | End | Span | Shape | In `sample` |
|---|---|---|---|---|---|---|---|
| Scattershot | `shots_grow` | Shots grow | 0.08 | 0.24 | 0.08 | SMOOTH | `throwCube`'s `grows` |
| | `shots_fly` | Shots fly | 0.16 | 0.61 | 0.33 | LINEAR | `throwCube`'s `flies` |
| | `chips_fly` | Chips fly | 0.49 | 0.79 | 0.18 | LINEAR | `debris` |
| CorkscrewBolt | `bolt_grows` | Bolt grows | 0.02 | 0.14 | 0.12 | SMOOTH | grown for the 0.36 cube's `sizeIn` |
| | `wake_grows` | Wake grows | 0.08 | 0.20 | 0.12 | SMOOTH | grown for the 0.11 cubes' `sizeIn` |
| | `bolt_flies` | Bolt flies | 0.16 | 0.64 | 0.48 | SMOOTH | `q := grown(...)` for `smooth(phase(...))` |
| | `burst` | Bursts | 0.64 | 0.91 | 0.27 | LINEAR | `debris` |
| ReturningThrow | `blade_grows` | Blade grows | 0.02 | 0.12 | 0.10 | SMOOTH | grown for `sizeIn` |
| | `blade_out` | Blade flies out | 0.12 | 0.505 | 0.385 | SMOOTH | outbound: `p = frame.timed(&"blade_out", p, SMOOTH)` right after `p` is set |
| | `blade_back` | Blade flies back | 0.505 | 0.89 | 0.385 | SMOOTH | not outbound: the same with `&"blade_back"` |
| | `blade_vanishes` | Blade vanishes | 0.89 | 0.98 | 0.09 | SMOOTH | `1.0 - grown` for `tail` |
| | `chips_fly` | Chips fly | 0.505 | 0.705 | 0.20 | LINEAR | `debris` |
| SkippingStone | `stone_hops` | Stone hops | 0.12 | 0.78 | 0.22 | LINEAR | `q := frame.timed(&"stone_hops", phase(...))` |
| | `chips_fly` | Chips fly | 0.34 | 0.96 | 0.18 | LINEAR | `debris` |
| FlankingVolley | `cubes_grow` | Cubes grow | 0.02 | 0.13 | 0.11 | SMOOTH | grown for `sizeIn` |
| | `cubes_fly` | Cubes fly around | 0.14 | 0.70 | 0.56 | LINEAR | `q := frame.timed(...)` |
| | `chips_fly` | Chips fly | 0.70 | 0.97 | 0.27 | LINEAR | `debris` |
| CeilingCollapse | `dust_falls` | Dust falls | 0.04 | 0.50 | 0.30 | SQUARE | dust: `frame.eased(..., q, q * q)` for the `q * q` in `mix`; its other uses of `q` stay |
| | `heavy_grows` | Heavy cubes grow | 0.27 | 0.36 | 0.09 | SMOOTH | grown for `sizeIn` |
| | `heavy_falls` | Heavy cubes fall | 0.40 | 0.655 | 0.22 | SQUARE | heavy: as for the dust |
| | `heavy_vanishes` | Heavy cubes vanish | 0.77 | 0.96 | 0.19 | SMOOTH | `1.0 - grown` for `tail` |
| | `rubble_flies` | Rubble flies | 0.62 | 0.895 | 0.24 | LINEAR | `areaDebris` |
| GroundTeeth | `teeth_grow` | Teeth grow | 0.18 | 0.42 | 0.06 | SMOOTH | grown for `sizeIn` |
| | `teeth_rise` | Teeth rise | 0.18 | 0.53 | 0.17 | SMOOTH | `frame.eased(..., q, smooth(q))` for the `smooth(q)` in `h` |
| | `teeth_vanish` | Teeth vanish | 0.65 | 0.90 | 0.19 | SMOOTH | `1.0 - grown` for `tail` |
| | `crumbs_fly` | Crumbs fly | 0.71 | 1.00 | 0.23 | LINEAR | `areaDebris` |
| ExpandingShockwave | `core_grows` | Core appears | 0.00 | 0.07 | 0.07 | SMOOTH | grown for `sizeIn` |
| | `core_shrinks` | Core shrinks | 0.07 | 0.29 | 0.22 | LINEAR | `frame.eased(..., q, q)` with `q := phase(t, 0.07, 0.29)` in the `mix` |
| | `ring_spreads` | Ring spreads | 0.30 | 0.85 | 0.55 | LINEAR | `q := frame.timed(...)` |
| | `ring_vanishes` | Ring vanishes | 0.63 | 0.90 | 0.27 | SMOOTH | `1.0 - grown` for `tail` |
| Implosion | `shell_grows` | Shell appears | 0.03 | 0.20 | 0.17 | SMOOTH | grown for `sizeIn` |
| | `shell_closes` | Shell closes in | 0.29 | 0.69 | 0.40 | CUBE | `frame.eased(..., q, q * q * q)` for `q * q * q` |
| | `core_grows` | Core appears | 0.65 | 0.70 | 0.05 | SMOOTH | grown for `sizeIn` |
| | `core_vanishes` | Core vanishes | 0.74 | 0.91 | 0.17 | SMOOTH | `1.0 - grown` for `tail` |
| RollingAvalanche | `boulders_roll` | Boulders roll | 0.08 | 0.813 | 0.59 | LINEAR | `q := frame.timed(...)` |
| | `rubble_flies` | Rubble flies | 0.64 | 0.93 | 0.29 | LINEAR | `areaDebris` |
| StaggeredBombardment | `strikes_grow` | Strikes grow | 0.03 | 0.561 | 0.035 | SMOOTH | grown for `sizeIn` |
| | `strikes_fall` | Strikes fall | 0.03 | 0.766 | 0.24 | SQUARE | `q := frame.timed(..., SQUARE)` |
| | `rubble_flies` | Rubble flies | 0.27 | 0.976 | 0.21 | LINEAR | `areaDebris` |

**Implementation:** Change nothing else: no number, no order of cubes, no time test,
no comment that quotes the sketch. `Shape` names are reached as in `ArcingPair.gd`.
Where the table's `In sample` says `timed`, every later use of that variable stays
as it is. In a table row a time may be off by rounding; the code is right, and the
probe tells. Correct the row then and say so in the commit body. Do not edit the
shared files of CRV-7, the probes, `ArcingPair.gd` or a file of CRV-9.

**Risk:** Wrapping a value twice, so a curve counts double. The probe's "every
movement given its usual dots" catches it.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter probe_cube`,
  then the same with `-Filter probe_effect` (the recorded poses and the movements).

### CRV-9 — The control and restore effects name their movements

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** As CRV-8: twelve files, every substitution written out, proved
by the same probe.

**Depends on:** CRV-7.

**Touches:** in `effects/cube_placeholders/`: `RisingBarricade.gd`, `ClosingCage.gd`,
`ClimbingCoil.gd`, `LiftingVortex.gd`, `ClappingSlabs.gd`, `EncasingFrost.gd`,
`RepairMend.gd`, `InterceptingGuard.gd`, `Siphon.gd`, `Cleanse.gd`,
`BlinkTransfer.gd`, `ChargeRelease.gd`.

**End state:** As in CRV-8, with these rows.

| File | Name | Label | Start | End | Span | Shape | In `sample` |
|---|---|---|---|---|---|---|---|
| RisingBarricade | `blocks_rise` | Blocks rise | 0.07 | 0.45 | 0.19 | SMOOTH | grown for `sizeIn` |
| | `wall_withdraws` | Wall withdraws | 0.80 | 0.98 | 0.18 | SMOOTH | `1.0 - grown` for `tail` |
| ClosingCage | `posts_rise` | Posts rise | 0.05 | 0.395 | 0.18 | SMOOTH | grown for `sizeIn` |
| | `lid_closes` | Lid closes | 0.42 | 0.65 | 0.23 | SMOOTH | `closing := grown(...)` |
| | `cage_vanishes` | Cage vanishes | 0.84 | 0.99 | 0.15 | SMOOTH | `1.0 - grown` for `tail` |
| ClimbingCoil | `cubes_appear` | Cubes appear | 0.04 | 0.623 | 0.10 | SMOOTH | grown for `sizeIn` |
| | `coil_tightens` | Coil tightens | 0.62 | 0.80 | 0.18 | SMOOTH | grown for the `smooth(phase(...))` in `r` |
| | `coil_vanishes` | Coil vanishes | 0.87 | 0.99 | 0.12 | SMOOTH | `1.0 - grown` for `tail` |
| LiftingVortex | `cubes_appear` | Cubes appear | 0.015 | 0.328 | 0.07 | SMOOTH | grown for `sizeIn` |
| | `cubes_climb` | Cubes climb | 0.015 | 0.823 | 0.565 | LINEAR | `frame.timed(...)` for `p`, in `sample` and in `radiusAt` |
| | `cubes_vanish` | Cubes vanish | 0.70 | 0.992 | 0.13 | SMOOTH | `1.0 - grown` for `tail` |
| ClappingSlabs | `slabs_build` | Slabs build up | 0.04 | 0.285 | 0.16 | SMOOTH | grown for `sizeIn` |
| | `slabs_slam` | Slabs slam | 0.38 | 0.62 | 0.24 | CUBE | `frame.eased(..., q, pow(q, 3.0))` in `slabRadius` |
| | `fragments_fly` | Fragments fly | 0.63 | 0.94 | 0.31 | LINEAR | `debris` |
| EncasingFrost | `crystals_grow` | Crystals grow | 0.02 | 0.56 | 0.13 | SMOOTH | grown for `sizeIn` |
| | `shell_vanishes` | Shell vanishes | 0.83 | 0.98 | 0.15 | SMOOTH | `1.0 - grown` for `tail` |
| | `chips_fly` | Chips fly | 0.85 | 0.99 | 0.14 | LINEAR | `debris` |
| RepairMend | `fragments_appear` | Fragments appear | 0.00 | 0.09 | 0.09 | SMOOTH | grown for the 0.11 cubes' `sizeIn` |
| | `fragments_gather` | Fragments gather | 0.04 | 0.57 | 0.53 | SMOOTH | `q := grown(...)` for `smooth(phase(...))` |
| | `blocks_grow` | Blocks grow | 0.53 | 0.65 | 0.12 | SMOOTH | grown for the 0.27 cubes' `sizeIn` |
| | `blocks_vanish` | Blocks vanish | 0.80 | 0.97 | 0.17 | SMOOTH | `1.0 - grown` for `tail` |
| InterceptingGuard | `guards_appear` | Guards appear | 0.00 | 0.10 | 0.10 | SMOOTH | grown for the 0.25 cubes' `sizeIn` |
| | `guards_step_in` | Guards step in | 0.25 | 0.49 | 0.24 | SMOOTH | grown for the first half of `engagement` |
| | `guards_return` | Guards return | 0.66 | 0.84 | 0.18 | SMOOTH | grown inside the second half, `1.0 - grown` |
| | `guards_vanish` | Guards vanish | 0.90 | 1.00 | 0.10 | SMOOTH | `1.0 - grown` for `tail` |
| | `incoming_grows` | Incoming cube grows | 0.15 | 0.23 | 0.08 | SMOOTH | grown for the 0.3 cube's `sizeIn` |
| | `incoming_flies` | Incoming cube flies | 0.23 | 0.55 | 0.32 | LINEAR | `q := frame.timed(...)` |
| | `chips_fly` | Chips fly | 0.55 | 0.73 | 0.18 | LINEAR | `debris` |
| Siphon | `stream_appears` | Stream appears | 0.07 | 0.43 | 0.04 | SMOOTH | grown for the 0.15 cubes' `sizeIn` |
| | `stream_flies` | Stream flies | 0.07 | 0.75 | 0.36 | LINEAR | `q := frame.timed(...)` |
| | `absorber_appears` | Absorber appears | 0.12 | 0.25 | 0.13 | SMOOTH | grown for `absorberSize`'s `sizeIn` |
| | `absorber_swells` | Absorber swells | 0.38 | 0.76 | 0.38 | LINEAR | `frame.eased(..., q, q)` with `q := phase(t, 0.38, 0.76)` in `absorberSize` |
| | `absorber_vanishes` | Absorber vanishes | 0.84 | 0.98 | 0.14 | SMOOTH | `1.0 - grown` for `absorberSize`'s `tail` |
| Cleanse | `cubes_appear` | Cubes appear | 0.00 | 0.10 | 0.10 | SMOOTH | grown for `sizeIn` |
| | `cubes_leave` | Cubes fly off | 0.32 | 0.846 | 0.40 | LINEAR | `q := frame.timed(...)` |
| BlinkTransfer | `cubes_appear` | Cubes appear | 0.00 | 0.09 | 0.09 | SMOOTH | grown for `sizeIn` |
| | `cubes_cross` | Cubes cross | 0.20 | 0.636 | 0.31 | SMOOTH | `q := grown(...)` for `smooth(phase(...))` |
| | `cubes_vanish` | Cubes vanish | 0.86 | 0.99 | 0.13 | SMOOTH | `1.0 - grown` for `tail` |
| ChargeRelease | `motes_appear` | Motes appear | 0.00 | 0.05 | 0.05 | SMOOTH | grown for the 0.11 cubes' `sizeIn` |
| | `motes_gather` | Motes gather | 0.02 | 0.36 | 0.34 | LINEAR | `q := frame.timed(...)` |
| | `charge_grows` | Charge grows | 0.19 | 0.42 | 0.23 | SMOOTH | grown for the 0.6 cube's `sizeIn` |
| | `charge_fires` | Charge fires | 0.55 | 0.76 | 0.21 | SQUARE | `frame.eased(..., p, pow(p, 2.0))` with `p := phase(t, FIRE_START, FIRE_END)` |
| | `chips_fly` | Chips fly | 0.76 | 0.98 | 0.22 | LINEAR | `debris` |

**Implementation:** As in CRV-8. The static functions `slabRadius`, `radiusAt`,
`engagement` and `absorberSize` get `frame: CubePlaceholderFrame = null` as their last
parameter, `sample` passes it, and without a frame they answer as today, because
`checks/vfx/probe_cube_control.gd` calls one of them that way. Do not edit the
shared files of CRV-7, the probes or a file of CRV-8.

**Risk:** As in CRV-8.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter probe_cube`,
  then the same with `-Filter probe_effect` (the recorded poses and the movements).

### CRV-10 — Look at the whole with fresh eyes, and close

**Model:** Opus 5 / GPT Sol

**Model rationale:** It judges looks and use across everything built, as someone who
built none of it.

**Depends on:** CRV-7, CRV-8, CRV-9.

**Touches:**
- `tools/lab/`, `battle/formation/FormationSpellEffects.gd` (small fixes)
- `checks/vfx/probe_effect_movements.gd` (an effect without movements now fails,
  except `cross_filter_sparkles`)
- `docs/DEVELOPMENT.md`, `docs/README.md`, `docs/ARCHITECTURE.md` (where a new file
  belongs in a list)
- `docs/sketches/` (the accepted picture with what it settled, if it passes the bar
  in that folder's README)
- `BACKLOG.md`
- `docs/plans/formation-speed-curves.md` and
  `docs/plans/references/formation-speed-curves-*.png` (deleted at closure)

**End state:**
- For Ember Strike, Ice Plume, Ooze Shield, Peck and Gather, one movement each was
  bent, rendered and looked at: the picture does what the graph says, and the hit
  still lands when the effect does.
- The strip stays readable with the most movements an effect has (seven, plus the
  battle's own).
- The full sweep has run, and its result is in the commit body.
- Henri has a short playtest list.
- The cycle is closed as `AGENTS.md` describes.

**Implementation (brief):** Judge as Henri would: he picks a spell, wants "the cube
should wait and then slam", and has never read this file. Fix small things. Larger
ones go to him or to the backlog. Leave `data/formation_curves.json` as you found
it; what he saved in it is his.

**Risk:** Recording a fixture again to get past a failure. The two recordings hold
for the empty file and must pass as CRV-2 made them.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1`
- Deferred: this item is the validation of Part 2.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | CRV-1, CRV-2 | new scripts and data vs. new probes and fixtures, each with a manifest of its own |
| 2 | CRV-3, CRV-4 | the units' playback vs. the effects on the board; convergence review after it |
| 3 | CRV-5 | the Lab, on top of both |
| 4 | CRV-6 | early validation, standalone; Henri tries Part 1 and says whether to go on |
| 5 | CRV-7 | the shared part of the effects; both next items build on it |
| 6 | CRV-8, CRV-9 | different effect files, listed one by one |
| 7 | CRV-10 | validation, standalone: acceptance is a judgement of look and use |

CRV-2 is best recorded right before wave 2: the battle's motions are still being
changed by other sessions, and a recording of an older look would be a false alarm.

## Deliberately excluded

- **A curve for one spell only.** Henri chose the effect.
- **Moving the start and end of a movement inside an effect.** Others are timed to
  them. Making a whole effect longer or shorter is covered.
- **The camera's glide and orbit, windows fading, bars counting down, running
  text.** They can become movements of `battle` later, in the same way.
- **Delays**, such as the gap between two strikes. They are waits, not movements.
- **How far, how high, how many and how large.** This is about speed. An effect's
  other numbers stay in its code.
- **The older battles and the arc prototype.** They play the usual curves.
- **Godot's own `Curve` resource and its editor.** It works in 32-bit numbers, and
  its editor exists only inside the Godot editor.
