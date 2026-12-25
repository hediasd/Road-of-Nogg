# Backlog

Reviewed 2026-09-22 against the current hex battle, catalogs, probe manifests,
recent commits, and active cycles. This file holds actionable work that has no
current implementation owner. Active work belongs in its frozen cycle under
`docs/plans/`; verified findings belong in the owning design document or commit.
Order within a section is a suggested priority, not a commitment to new rules
or art. When taking an item, check the current code and claim its write paths.

## Improve the playable battle

### Explain non-damage spells before confirmation

The hex aim prompt reports `Heals; no damage forecast.` for healing and `Deals
no damage.` for pure buffs, debuffs, and statuses. Use the already authored
effects and resolved targets to state the expected healing, stat change, status,
and duration where they are knowable. Keep simulator eligibility and resolution
authoritative; do not invent a numerical prediction for a random effect.
Acceptance: a player can distinguish the benefits of two legal support spells
before choosing one, including spells aimed at empty cells or several targets.

### Make the whole team's condition readable

The selected-unit readout and STATUS sheet show detailed HP, but comparison
across a full 4v4 still requires inspecting units one at a time. Find a compact
team-level view of HP and ready/spent state, and check it at the battle camera's
normal and awkward angles. Do not restore the health-and-level plates under
every unit; the user rejected and reverted that presentation. Acceptance: the
player can identify the wounded and still-available units in one glance without
obscuring board clicks. Include a live check that critical hits, elemental
weakness, and Resonance changes are noticed at the moment they occur.

### Give existing spells useful homes

`Blue Crowned Pidgeon` still has no spells, while many authored Level 1 spells
are unused. Assign suitable existing spells and validate each kit against its
element and tier rules. Review `Mage Dragon`'s `Think`/`Thought` entries with the
content owner: they read as placeholder self casts and should either gain a
clear purpose or leave the production kit. Then author a small number of
additional complete elemental ladders so more than Wood can reach Resonance
tiers 2-3 and a Level 4 finisher. Acceptance: several distinct roster choices
can build and spend Resonance in a normal battle, with catalog checks passing.
Spell roles and balance values require a deliberate content decision.

### Make levels playable

Growth is live: every monster carries its archetype's default growth
(`docs/GAME_DESIGN.md`, "Level growth"), and scenarios field monsters at levels
1-4. What is missing is choosing levels: the standalone setup screen only plays
authored scenarios. Add per-slot level selection to battle setup and preserve
it through save/reconstruction, defaulting old setup data to the authored level.
Acceptance: a chosen level shows the correct HP/ATK/DEF in setup, simulation,
STATUS and restored state. Whether the archetype defaults should become
per-monster values is a balance decision for the user.

### Review the cube placeholder settings per spell

Every spell that casts a cube placeholder effect carries a presentation-only
`VFX` block (`data/spells.json`, vocabulary in `docs/SPELL_CATALOG_SCHEMA.md`).
The 25 carriers and their settings were proposed and approved in the cycle
that built the library, on the understanding that the user reviews them once
it shipped. Review each with `--spell=<Name>` in the VFX debug scene and in a
live battle. Points noticed during validation to decide on:

- **Cube scale against battle pawns.** Body-bound shapes (frost, cage) scale to
  the body bounds the adapter measures; next to the small pawn models they
  read chunky. Decide whether the world unit (1.6 per sketch unit) or the body
  measurement should change.
- **Single-cell area casts** (Ice Plume, Earth Spike) squeeze their area
  studies into one hex, which keeps them truthful but tight. Decide whether a
  single-target spell should play an area study at all.
- **Range scaling** is provisional: travel beats stretch by
  `clamp(cells / 4, 0.75, 1.5)`. Adjacent casts hit the 0.75 floor.
- **The final validation was not independent.** The session that built the
  library also validated it, at the user's instruction to proceed without
  stopping. A fresh-eyes look at the 24 against the retained sketch is still
  owed.

Acceptance: each carrier's settings are confirmed or changed by the user, and
any change keeps `checks/battle/probe_vfx_contract.gd`'s carrier table and
the cube placeholder manifest in step.

### Prove existing VFX in real battles

Only once these effects are restored: as of the cube placeholder library, no
spell carries `Fire Storm`, the ice target encasement or the generic
spell-cast aura (`Smoke Tower` and `Ice Statue` now play cube placeholders).
`Fire Storm`, `Ice Statue`'s encasement, and the generic spell-cast aura have
extensive debug-harness evidence but incomplete integrated battle acceptance.
Cast them through the real event/adapter path. Retain the checks particular to
each:

- **Fire Storm (`Smoke Tower`):** test live terrain and units through CRT and
  queue playback; cover overlap/cap, pause, skip, speed, and exit. Extend the
  harness radius sweep beyond 1-2 to radius 3. Capture closely spaced motion
  frames so winding, taper, shrink, and lean can be judged in motion.
- **Ice Statue (Snowzilla):** cast at short and long legal range onto two
  visibly different bodies, including elevated terrain. Check event-time
  placement, cyan readability through CRT, damage-number separation, defeat,
  retrigger, oldest-effect disposal at the live cap, pause, skip, 0.5x/2x
  speed, and exit without a surviving shell.
- **Generic spell-cast aura:** prove true time-zero emergence, several seeds and
  elemental tints, native and retro rendering, camera motion, forward/backward
  seek, identical frames at identical normalized time and seed, pause, skip,
  overlap, replay, disposal, and a real cast. Its longer lifecycle and adapter
  hold fraction need a separate motion judgement; 1.8-2.2 seconds was an
  initial range to test, not an approved duration.

Compare existing caller goldens before touching a shared VFX primitive. Record
the tested revision, visible result, gameplay result, and clean teardown for
each effect. The shutdown reproducer below is a distinct stress case.

### Let a spell declare several elements without damage lines

The spell catalog enforces that a multi-element spell's `ELEMENTS` match its
damage lines, and rejects `ELEMENTS` on a spell with no damage lines. At
runtime, `Spell.getElements()` derives elements from `ELEMENT` and the damage
lines, so a non-damaging spell has no way to be multi-element. Carpet of
Flowers (light/wood) and Area Denial (steel/water) below are both
non-damaging and multi-element. When the spell has damage lines, the declared
elements must still match them exactly. When it has none, they must stand on
their own. Acceptance: a spell with `ELEMENTS` and no damage lines loads.
Casting it requires every declared element, and it charges each of their
Resonance bars. `probe_spell_elements.gd`'s "ELEMENTS with no damage lines"
fixture flips from rejected to accepted, and every other alignment check
still holds.

### Add ground effects, for Carpet of Flowers and Area Denial

Nothing in the battle lasts on a cell: statuses live on units, and no spell
leaves anything on the board. Two designed spells need a ground-effect
mechanic: cells that carry an effect for a number of turns, trigger for units
standing on them, and can be removed.

- **Carpet of Flowers:** Level 2, light/wood. Creates flowers over a radius-3
  area. At the start of the turn of each unit standing there, it heals the
  caster's allies.
- **Area Denial:** Level 2, steel/water. Removes every ground effect within
  radius 3 of the caster.

The creator gave the above. Defaults to confirm when this is built: Carpet of
Flowers targets a cell up to range 3, lasts 3 turns, and heals 2 HP per trigger
(only allies of the caster, never enemies). Area Denial removes effects of both
sides. Both break the Level 2 tier shape (single target). Record them as
exceptions in `docs/GAME_DESIGN.md`, or change the shape, per the creator's
call. This needs the item above first. Acceptance: both spells exist in the
catalog with their register rows. The flowers heal only allies standing in
the area at their turn start, and expire. Area Denial clears them. All of this
is visible on the board, serialized, and deterministic under replay.

### Port the lost turn-boundary and window-scaling work

Three commits from 2026-09-20 (`f529879`, `f17b59f`, `77cb0ea`) never reached
`main`. They sit on `claude/turn-auto-end-darkening-rk687y`, which is also
meant to be archived as the tag `archive/turn-auto-end-darkening`. That branch
predates the 2026-09-18 re-import and the flat layout, so it cannot be merged.
Re-implement on current code what `main` still lacks:

- **Window scaling.** A fixed 1280x720 canvas stretched to the window, opening
  at 1600x900, with `aspect = expand`, and UI scale derived from the canvas so
  the engine's scaling is not applied twice. The commit body argues for
  `viewport` over `canvas_items` stretch: the baked game fonts lose their glyph
  cache when oversampling changes. Re-check that against today's font code.
- **Turn announcement.** "NEXT TURN" then "TURN #n" across the screen at each
  side turn. It ignores the mouse and never blocks playback.
- **Instant turn-end controls.** Clear the action arc, forecasts and End turn
  on `side_turn_ended`, instead of waiting for the next side to open.
- **Petrified player side.** Check whether a player side whose only ready units
  are petrified can still get stuck. If it can, end that side automatically.

Do not port the branch's shader-based two-shade darkening: `main` rebuilt it
(`73b2f0d`). Its playback timing, where a unit darkens when the animation queue
reaches its action, and undo brightening, are worth comparing against `main`'s
turn-phase approach. Acceptance: each ported behaviour works on the current
layout, passes `checks/battle/probe_ui_guardrails.gd` and the hex-battle probes,
and leaves `main`'s darkening unchanged.

### Settle the road's open design questions

The road shipped on stated defaults (`docs/GAME_DESIGN.md`, "The road (first
slice)"). The user still owes decisions on these:

- the road's name and its stops' names (`TITLE` reads `TBC` in
  `data/roads.json`);
- what place or story the road is, if any;
- whether "Belief" is the word the player sees;
- whether relics and elemental dominance, which the lore names beside belief,
  also gate ascension;
- whether the Belief, level and ascension numbers stand.

Lore goes through the Lorekeeper. Acceptance: each default is marked confirmed
or replaced in GAME_DESIGN, the titles are filled, and the road probes still
pass with any changed constant updated in `probe_road_rules`.

### Unclip the setup screen's team lists

A 1280x720 capture on 2026-10-08 shows "(Captain)" cut to "(Capta" in both team
columns of the battle setup screen. `probe_ui_guardrails` does not cover those
rows. Acceptance: no clipped roster text at 1280x720 or at the smallest
supported window, with the guardrail extended to the setup rows rather than
exempting them.

## Make authoring and verification dependable

### Accept the world-map editor end to end

The editor implements paint, history, recovery, save/reopen, and battle export,
but its fresh-eyes interactive pass is still pending. Author one representative
region through the UI, including height and objects; save, reopen, export, and
play the exported battle. Check larger-map responsiveness after the redraw
optimization. Acceptance: no lost edits or manual file repair, and the battle
matches the authored terrain and walkability. Record any observed failure at its
own narrow write path rather than reviving the older broad editor plan.

### Restore trustworthy probe coverage

The registered probe manifests under `checks/manifests/` own the current
quarantine list and failure notes. The active AI cycle owns the old battle
corpus and round-cap probes. Investigate the world-map and editor probes still
marked `gate: false`; a failure may be an obsolete assertion or a product
defect, so establish which before changing the gate. The sweep currently skips
renderer-bound probes: add a renderer-capable run path. Until then, perform and
record explicit non-interactive window checks; do not count `SKIP` as a pass.
Give the unregistered renderer-bound foundation acceptance probe a success
marker and register it only when the sweep can actually run it. Acceptance:
each repaired probe passes in its required environment and is gated, or is
replaced with a current-rule check that proves the same useful contract. Keep
the manifest as the single source for exact probe names and status.

### Diagnose the synthetic VFX shutdown fault

Shipped hex paths previously exited cleanly, including completed battles, but
`checks/battle/probe_shutdown.gd` still reproduces an exit-time access
violation when a particular mix of hex and donor effects is loaded in one
process. A single effect and larger mixes can exit cleanly, so volume alone is
not the cause. Capture the retained-object/resource graph before cleanup loses
the report, identify the ownership cycle, and prove repeated exit code 0 with
no leak reports. Keep the probe quarantined until that proof exists.

## Later, when a concrete use calls for them

### Make area VFX match resolved hex footprints

Ground washes and particle fields do not consistently depict non-disc areas;
`cross` and `line` need exact cast direction/affected cells, and some effects
still assume a fixed radius. Before introducing runtime radius modifiers,
define modifier ownership and snapshot behavior. Then carry the resolved hex
footprint through presentation and verify edges, shape, and effect budgets for
each area carrier. This is one feature; avoid separate radius and particle
shape work that would change the same interface twice.

### Repair the v1 technique-aura tuning controls

Several `TechniqueChargeAuraV1Effect` sliders labelled live update only their
override dictionary; their shader uniforms change only after rebuild. Mirror
the proven v2 live-update path and verify an interactive slider drag at a fixed
seed and time. Keep the debug-only effect's production telegraph decision out
of this bug fix.

### Build a fresh policy-comparison corpus

Mirroring the two existing kits across three maps separated some roster effects
from seat effects, but the technical A kit favoured legacy at every seed,
Proving Ground A favoured tactical at every seed, and both B kits stayed fully
seat split. Repeating seeds on these inspected maps is not a new holdout.
Author new map, deployment and roster combinations without looking at their
policy outcomes first. Screen development cases with same-policy play from
both seats, then reserve distinct, uninspected cases for the final paired run.
Acceptance: the manifest declares independent held-out cases and both policy
assignments in advance; the report shows seat balance, decisive pairs,
failures and caps by fixture, with no claim based on a viewed development set.

### Define paired draw and cap scoring before another strength claim

The mirrored run included a tactical win paired with a draw, which the current
analyzer counts as a tactical-favouring position even though its estimand says
the policy wins outright from both seats. `PairedOutcomes` can also count a
win paired with a round cap, contrary to the report's claim that capped matches
stay out of the strength tally. Decide the exact pair categories and update the
analyzer, prose and hand-checked probe cases together. Acceptance: win/draw and
win/cap pairs have explicit, tested classifications, and the reported
estimand matches the code before a fresh holdout is evaluated.

### Improve battle input access

Validate keyboard and gamepad navigation, focus indicators, and all six
camera-relative hex directions in an actual battle. Add user-facing remapping
only after the concrete navigation gaps are known. Acceptance: every available
command and legal target can be reached and confirmed without a mouse.

### Square footprints for the dormant ground wash

Spell footprints now carry the board's cell shape: on a square battle the
cube placeholder effects centre and spread over the square cells the spell hit.
Two pieces still assume hex cells and are not reachable today:
- `effects/HexVfxGroundWash.gd` rasterises every footprint as hexagons
  (`_coverageAt`), and its cache key (cell metrics plus cells) does not include
  the footprint's `cell_shape`, so a square footprint could reuse a hex mask. Only
  the parked area adapters (HexIceStorm, HexFireStorm, HexMagentaReduction,
  HexSolarStorm, HexAuroraVeil) use it. Trigger: un-parking any of them.
- `HexBattleVisualAdapter.playSpell` builds its footprint without the adapter's
  layout. It has no callers; pass `layout` if it gets one.

Acceptance: an un-parked area effect on a square battle washes square cells,
and hex washes are unchanged (render the donor and every caller).

### Stand the world map's props up in 3D

Desert props are pasted flat into the ground art. On 2026-12-16 the user
reviewed a throwaway prototype on the `desert_sketch` test map and picked a
look, to build once there is a real map rather than a test one:

- Buildings fold into boxes: roof rows lie flat on top, wall rows stand at the
  base line, and wall height is the painted rows / 16 × tan(60°), so the default
  60° camera still shows exactly the painted pixels.
- Towers (the desert tower and both halves of the twin tower) are 12-sided
  cylinders with the wall art projected straight on and the painted ring as the
  lid, open onto a warm `e69900` floor 2 px down.
- The pool building's pool lies flat in a 2 px basin; its small house is a
  separate box.
- Rocks and peaks use the DS Pokémon tree trick: the whole sprite sits on one
  quad hinged at its bottom edge and leaning back 70° from the ground, of
  length rows / 16 × sin 60° / sin(70° + 60°). Do not lay a base row flat as
  DS trees do: at low camera tilts a flat row shrinks below one pixel and
  vanishes, which reads as the mountain being cut off. Standing them upright,
  voxels and stepped terrain were all rejected.
- A mountain's painted shadow stays flat on the ground. The body is a cone
  around the summit (centre: middle of the top opaque row); in each row, pixels
  right of the left edge mirrored about that centre are shadow. Future mountain
  art will not paint this shadow, so the props must cast one onto the ground.
- Props need the ground's fog, day tint and cloud shadows, with the fixed
  shadow partners of `data/worldmap/palette.json` (white walls go khaki).

Not decided: whether palms, cacti and scrub become leaning cards too. The
prototype script was `debug/fold/fold_proto.gd`, which is git-ignored and may
be gone; the numbers above are enough to rebuild it. Acceptance: from the
default camera the map matches the painted art; tilting the camera shows
solid buildings and leaning mountains with shadows on the ground, and nothing
goes off-palette under clouds.

### Measure again whether an element may rise only so far in a round

In the formation battle a team shares one Resonance bar per element, so several
fighters can climb it in one round. A limit of two charges per element per round
was considered and left out on 2026-12-25, and the user wants to look at it again.
Then only the Walker of the Woods knew a Level 3 and a Level 4 of one element, so
no team could cast a Level 4 in round 1. Four fighters given the whole Wood ladder
and made to rush did so in 63 of 100 battles, and lost all 100 to the same team
played normally by the AI. Take it up when a second monster gets Levels 3 and 4 of
an element, or when spell costs or damage change. `checks/battle/probe_formation_ai.gd`
prints the first Level 4's round and the wins for one, two and four sharers; the
forced rush has to be written again. Acceptance: the user has the new numbers for
real rosters, with the rush, and has decided for or against the limit.

### Settle how some spell effects land in the formation battle

Spells play their cube effects there since 2026-12-24, at half size, which the user
chose. A review of pictures found four things that need the user's decision, since
each changes an effect, its catalog entry or when a hit lands. Look at them with
`tools/lab/lab.ps1 -Case reactions_spell_<name>`:

- **Ice Plow:** the block reaches the first foe at about 1.1 s, but its number comes
  at 1.38 s, when the block is a tile further. A spell has one moment of impact, and
  the other foes follow 0.1 s apart wherever the block is.
- **Splash:** cast from the left, the stone goes over the foe and is hidden behind it
  when the number comes.
- **Aurora Veil:** it hits a whole row but cages only the middle tile, because its
  catalog entry asks for no spreading.
- **The two rituals:** ten of the pool's spells, Peck, Ice Punch, Holy Cross and Roses
  at Summers End among them, circle the caster for 1.6 s and show nothing where they
  land.

Older modes play the same effects and must keep their look. Acceptance: the user has
decided on each, and in the Lab's pictures every number comes when its foe is seen hit.

### Let the formation AI's check pass on a busy machine

`checks/battle/probe_formation_ai.gd` fails when a single decision takes too long by
the wall clock, so it fails beside other sweeps (174 and 270 ms on 2026-12-24) and
passes alone. Acceptance: it gives the same answer beside five other sweeps as alone,
and still notices a choice that became several times slower.
