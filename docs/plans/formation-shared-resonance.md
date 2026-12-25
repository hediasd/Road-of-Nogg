# Shared Resonance in the formation battle

2026-12-24. Today each fighter climbs its own Resonance bars alone. Henri wants
each team to share one bar per element, so a fighter continues where a teammate
left off. This cycle changes the rules, teaches the AI, gives one pool monster a
kit to try it with, and shows both teams' bars on screen. It covers the
formation battle only (`battle/formation/`). Every other mode is legacy and
keeps bars per monster.

## Outcome

- A team has one bar per element. Anyone on it who has that element raises it,
  spends it, and gets its ATK/DEF bonus.
- One action can cost a team at most one charge.
- The AI climbs for its team and decides when a full bar is worth spending.
- Walker of the Woods and Lilypad Tender can climb Wood together in a real
  battle.
- The player can see their team's bars without opening a window.

## Decisions and defaults

### Henri's decisions (2026-12-24)

1. Charges are shared by the whole team, one bar per element.
2. Everyone sharing the bar gets its full ATK/DEF bonus, whether or not they
   charged it. He was offered the alternative, a bonus only for whoever added
   the charge, and turned it down. Do not bring it back.

### Defaults chosen by the plan author (Henri may overrule)

1. "Sharing" means having the element. A Water fighter gets nothing from the
   Fire bar. An element opened by an extra spell counts.
2. Summons share their team's bars, like any other unit.
3. Charges stay when the fighter who added them falls.
4. A critical or weak hit still costs a charge, but one action costs the team
   one at most, however many units it hits. Otherwise a single area spell could
   empty a bar.
5. That charge is taken after the whole action, so every target of an area spell
   defends with the same bonus.
6. Unchanged: 10% per charge from the unit's highest bar, up to 30%; a Level
   1-3 spell climbs only from the charge just below it; Level 4 needs a full bar
   and empties it; cooldowns belong to the fighter.
7. Lilypad Tender carries `Barricade` (Level 1) and `Thornlash` (Level 2) in the
   pool, on top of its own kit. Both are existing Wood spells.

### Henri's choice of how the bars look (2026-12-24)

He sent a picture of the spell window's tabs: along the bottom of the screen, one such
tab for each element of the **player's** team, with its code and three cubes, and the
cubes turn while the charge is full. This settles SHR-2, which is not needed any more,
and SHR-5 builds it. The enemy's bars were not asked for: ask him before adding them.
SHR-5 takes its cubes from the one script that every charge on screen comes from, and
adds the check that nobody draws their own.

### Open, and not blocking

**Should one element rise by at most two charges per round?** Four fighters of
one element could go from Level 1 to Level 4 in the first round. SHR-3 measures
how often that happens. Report the numbers to Henri; do not add the limit.

## Present-state facts an executing agent must not "fix"

- `content/Monster.gd` is shared with the legacy modes. No item edits it.
- Walker of the Woods has the only complete ladder, and the default team shares
  no element. A default battle therefore plays almost as before.
- The bonus rounds to whole points, and ATK and DEF are small (2 to 8). Walker of
  the Woods and Lilypad Tender gain nothing from the first charge, and one point
  of each at the second. Do not change the rounding; SHR-3 only reports what it
  does to the value of a charge.
- `checks/battle/capture_formation_battle.gd` writes a fighter's
  `resonance_bars` directly, for a picture. That still works. Leave it.
- `docs/GAME_DESIGN.md` says each monster owns its bars. That stays true for the
  other modes; SHR-1 adds the formation battle's rule beside it.
- The working tree holds other sessions' changes and many untracked `.gd.uid`
  files. Leave them alone.

New scripts use `preload` and no `class_name`, like the rest of
`battle/formation/`. Line numbers below are from commit `4e06cfb`.

## Overlap with other active plans

`formation-debug-lab.md` (LAB-6) and `formation-battle.md` (FRM-7, FRM-8) also
write `battle/formation/FormationBattle.gd` and
`checks/battle/probe_formation_battle.gd`, which SHR-5 needs. FRM-7 also writes
`data/formation_pool.json`, which SHR-4 needs. Never run those pairs at the same
time. Before SHR-4 and SHR-5, run `git log -5 -- <path>` and
`git diff -- <path>` on the shared files. If another session has uncommitted
edits there, stop and say so.

## Items

### SHR-1 — One bar per element for the whole team

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** The design is settled and sits in one rules file: one new
dictionary, two small functions and five known call sites, with exact results to
check.

**Depends on:** nothing.

**Touches:**
- `battle/formation/FormationRules.gd`
- `checks/battle/probe_formation_rules.gd`
- `docs/GAME_DESIGN.md`

**End state:** in `FormationRules.gd`:

- `var _bars: Array[Dictionary] = [{}, {}]`, documented as "Each team's
  Resonance: element -> charge 0-3. Every unit's own bars are a copy, kept by
  `_set_bar`, so the catalog `Monster` can go on answering `can_cast` and its
  bonus."
- `func _set_bar(team: int, element: String, charge: int) -> void` stores
  `clampi(charge, 0, 3)` in `_bars[team][element]`, and writes it to
  `_monsters[id].resonance_bars[element]` of every unit of that team whose
  `resonance_bars` has that element. Fallen units are included.
- `func _dent(targets: Array[int]) -> void` goes through `targets` in order,
  calls `_monsters[target].lose_one_resonance_bar()`, and at the first
  non-empty result calls `_set_bar` with that unit's team, `element` and
  `new_charge`, then returns.
- `func team_charges(team: int) -> Dictionary` returns element -> charge for
  every element a living unit of the team has a bar for, in the order the units
  joined. A fresh copy.
- `setup` resets `_bars` to `[{}, {}]` beside the other lists it clears.
- `_add_unit` (line 301) sets each of the new monster's `resonance_bars` to its
  team's charge, or 0, after the extra spells are added. A summon therefore
  arrives with the team's charge.
- `act` (line 854): right after `monster.record_cast(spell)`, call `_set_bar`
  for every element in the caster's `resonance_bars` with its new charge.
- `_strike` (line 901): the `lose_one_resonance_bar` call becomes
  `_dent([target_id])`.
- `_cast` (line 921): targets with `decay` are collected in an `Array[int]`, and
  `_dent` is called once, after the loop.
- `stand_ready` (line 589): fills bars through `_set_bar`. It first adds the
  element to the monster's `resonance_bars` where it is missing.
- No other line in the file writes `resonance_bars`, except
  `_add_extra_spell`'s starting 0.
- The header comment's canonical/own list says that bars belong to the team, and
  that an action costs a team one charge at most.

In `docs/GAME_DESIGN.md`, "Taxonomy and Resonance", directly after the paragraph
ending "deterministic resolution.", add:

> **Formation battle.** Each team shares one bar per element. Any unit with that
> element raises it, spends it and gets its bonus, summons included. Charges stay
> when the unit that added them falls. One action costs a team at most one
> charge, taken after the action. Cooldowns still belong to each monster. The
> other modes keep a bar per monster.

**Implementation:** Do not edit `content/Monster.gd`, `FormationAI.gd` or any
other file. Do not give several monsters the same dictionary object: a monster's
bonus reads every key in it, so a Water unit would get the Fire bonus. Do not
change a number, a roll, an event or an existing public signature.

In `probe_formation_rules.gd`, add `_check_shared_bars()` after
`_check_catalog_rules()`, listed in the header comment like the others. Build
teams with `_fresh` and `_unit`, and take turns with `_act`, as
`_check_catalog_rules` does. Require that:

1. Walker of the Woods and Lilypad Tender with
   `"extra_spells": ["Barricade", "Thornlash"]` climb Wood together: Walker's
   `Gather` makes it 1 for both, then Lilypad's `Thornlash` makes it 2 for both.
2. With Wood at 2, Lilypad's `get_effective_atk()` is 5, up from 4, also when
   Walker added both charges (`_set_bar` may set that up). Lilypad's `water`
   stays 0. At 1 it is still 4, because the bonus rounds to whole points.
3. A teammate without Wood keeps its ATK, and so does an enemy with Wood.
4. After Walker's `Bramble Crown` and `Roses at Summers End`, Wood is 0 for both.
5. The charge stays after the unit that added it falls (set its `hp` to 0).
6. Walker's `Bramble Crown` on two `Wing of Sanctum` (weak to Wood) standing
   side by side, with their team's `light` set to 3, leaves it at 2.
7. With a team's `fire` at 2 and nobody on it having Fire, the Megidos it summons
   through the probe's `TABLE` (`MONSTER_SPELL`) starts with `fire` at 2.
8. `team_charges` matches `charges(id)` for every living unit of the team.

Line 540 of the probe writes `resonance_bars["light"]` directly. Change that one
line to `rules._set_bar(1, "light", 2)`; its expected result stays 1.

**Risk:** A copy that is not updated gives two teammates different charges.
Check 8 catches it; also run it at every turn of the probe's seeded battles.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation`
  passes. Record the probe's battle lengths and wins before and after.

### SHR-2 — Sketch the team bars for Henri to choose from (dropped: he chose without it)

**Model:** Opus 5 / GPT Sol

**Model rationale:** It is a visual design question with little room on a busy
screen, and its value is in the judgement of what to show and where.

**Depends on:** nothing. It uses made-up charges.

**Touches:**
- `docs/sketches/<date>-formation-team-bars-options.html` (new)
- `docs/sketches/README.md` (one index row)

**End state:** One page with three options for showing both teams' bars, each
over a real frame of the formation battle at 1280 x 720, in three states: the
default team at the start, one shared bar at 2, and the fullest case (four units
with two elements each, on both teams). One option is recommended, with the
reason. Henri can choose from the page alone.

**Implementation (brief):** Sketch in Godot with a throwaway script in `debug/`
(gitignored), over the real `scenes/FormationBattle.tscn`, as
`checks/battle/capture_formation_battle.gd` opens it. Then embed the pictures in
the page. The constraints:

- All art comes from files under `assets/`. The element cubes already exist and
  mean charge everywhere else, so start from them (`ui/SpellIconSheet.gd`,
  `FormationPainter.cubes_item`). If an option needs art that does not exist, say
  so on the page instead of drawing it.
- Henri finds that informational text takes too much room. Prefer an icon with
  its name on hover.
- He wants the battle to look like a broadcast, not a screen of panels. He moved
  the fighters' cards off the screen for that reason. Bars that shout are wrong.
- It must be plain which team a bar belongs to, and that it is the team's rather
  than one fighter's.
- The tension: always visible, or only when a bar holds a charge. The enemy's
  bars matter most, because a full one warns of a Level 4.
- `docs/UI_DESIGN.md` owns margins, fonts and the guardrails.

Look at each render zoomed in and fix collisions before keeping it.

Record in the commit body: the three ideas, the recommendation and why.

**Risk:** Options that differ only in position. Each should answer "what does
the player need to know" differently.

**Validation:**
- Self-contained: the page opens from disk with no network, and shows three
  options in three states.

### SHR-3 — The AI plays for the team's bars

**Model:** Opus 5 / GPT Sol

**Model rationale:** It is balance work without a known answer: how much a
charge is worth to others, and when to spend a bar the whole team lives on.

**Depends on:** SHR-1.

**Touches:**
- `battle/formation/FormationAI.gd`
- `checks/battle/probe_formation_ai.gd`

**End state:**
- A unit raises a bar for teammates who gain from it, also when it knows no
  Level 4 itself.
- A ready Level 4 is cast when it is worth more than the bonus the team loses.
- Two teammates sharing an element reach Level 4 sooner than one alone.
- The probe plays, over its usual seeds, a team sharing Wood against the present
  enemies and against an equal copy of itself, and prints the measurements below.
- The existing requirements on battle length, first falls and steps still pass.

**Implementation (brief):** `_options` (line 163) scores this today with three
constants. `CLIMB` pays when the unit's own highest bar rises. `LADDER` pays
when the unit itself knows a Level 4 of that bar. `FINALE` spends a ready one at
once. All three look at the caster alone, and that is now wrong in the same way:
the gain and the loss belong to everyone alive who has the element. A bar also
stands still if two teammates both plan its next step, so consider who acts next.

Invariants: choosing changes no state, asking twice gives the same answer, and
the time per choice stays about where it is. The probe checks the first two and
prints the third. The player's Auto uses this same AI, so a wasted bar will
annoy Henri more than a missed point of damage.

Build shared teams with the roster key `extra_spells`; Walker of the Woods has
the full Wood ladder. Add at least one team of four with Wood.

Measure and record in the commit body, for one, two and four fighters sharing
Wood: the median round of the first Level 4, how often it comes in round 1, how
many are cast per battle, battle length, and wins. Say how the constants ended up
and why. These numbers are what Henri needs for the open question.

**Risk:** The AI hoards a full bar for its bonus and never casts. The count of
Level 4 casts shows it.

**Validation:**
- Self-contained: the sweep with `-Filter formation_ai`, then with
  `-Filter formation`, passes.

### SHR-4 — Give Lilypad Tender a Wood kit in the pool

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** One key in one data file, in a format the loader already
reads, with an existing probe to extend.

**Depends on:** SHR-1.

**Touches:**
- `data/formation_pool.json`
- `checks/battle/probe_formation_select.gd`

**End state:**
- The `Lilypad Tender` entry in `OWNED` has
  `"EXTRA_SPELLS": ["Barricade", "Thornlash"]`.
- `probe_formation_select.gd` requires that a team of slots 0 and 9 has two
  fighters who both know a levelled Wood spell.

**Implementation:** Keep the file's formatting and touch no other entry. If the
entry already has `EXTRA_SPELLS`, add to the list. Do not change `DEFAULT_TEAM`,
the enemies, `data/monsters.json` or `data/spells.json`. The enemy Lilypad
Tender is listed elsewhere and does not get the spells.

**Risk:** The selection screen shows four Wood spells in one set for this
monster. The probe's text and width checks cover that.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation`
  passes.

### SHR-5 — Build the team bars Henri chose

**Model:** Opus 5 / GPT Sol

**Model rationale:** It fits a new always-present element into the battle scene
beside the menu, the boards, the feet bars and a moving camera, at every window
size.

**Depends on:** SHR-1. Henri has chosen the look; see "Henri's choice" above.

**Touches:**
- `ui/ElementCharges.gd` (new)
- `battle/formation/FormationTeamBars.gd` (new)
- `battle/formation/FormationBattle.gd`
- `battle/arc_prototype/hud/ArcSpellWindow.gd`
- `checks/battle/probe_ui_standards.gd` (new) and `checks/manifests/formation.json`
- `AGENTS.md`
- `checks/battle/probe_formation_battle.gd`
- `docs/UI_DESIGN.md`

**End state:**
- The battle shows the player's team's bars as Henri chose, read from
  `FormationRules.team_charges`.
- A bar changes when the action that changed it is seen, not when the rules
  compute it.
- Nothing overlaps the command menu, the spell window or the prompt at
  1280 x 720 and 1920 x 1080, in the fullest case.
- The probe checks that the bars shown equal the rules' after every action, and
  that they keep the screen margin.
- `docs/UI_DESIGN.md` describes the bars beside the other formation rules.

**Implementation (brief):** The drawing lives in the new file, and the scene only
hands it the two teams' charges. `act` returns after the rules have settled and
before playback, so decide which moment of playback the bars follow; a Level 4
should visibly empty the bar it spends. Use the painter, fonts and margin tokens
the other formation windows use. The Lab puts still rosters on this same scene
without a turn; the bars must cope with that.

Record in the commit body: the moment chosen, and anything that had to differ
from the sketch.

**Risk:** The bars cover fighters when the camera comes close. Check the aiming
frames, not only the opening one.

**Validation:**
- Self-contained: the sweeps with `-Filter formation`, `-Filter ui_guardrails`
  and `-Filter art_from_assets` pass.
- Deferred: how the bars read in a moving battle.

### SHR-6 — Look at it with fresh eyes

**Model:** Opus 5 / GPT Sol

**Model rationale:** Acceptance is a judgement about readability and pace that
the sessions that built it cannot fairly make.

**Depends on:** SHR-1, SHR-3, SHR-4 and SHR-5.

**Touches:**
- `battle/formation/FormationTeamBars.gd` (small fixes)
- `BACKLOG.md`
- `docs/plans/formation-shared-resonance.md` (deleted at closure)

**End state:**
- Pictures were rendered and looked at: a shared climb from 0 to 3, a Level 4
  emptying the bar, a charge lost to a weak hit, and the fullest case, at both
  sizes.
- The full sweep has run, and its result is in the commit body.
- Henri has a short playtest list: pick Walker of the Woods and Lilypad Tender,
  climb Wood with both, spend it, then let the team play on Auto.
- `BACKLOG.md`, "Give existing spells useful homes", says that partial ladders
  now count when teammates share an element.

**Implementation (brief):** Judge as a player who has not read this plan: is it
plain whose bar it is, that both fighters feed it, and why ATK changed? Fix small
things in the listed file. Put larger ones in the backlog or to Henri.

**Risk:** Judging the rule by the numbers alone. Say whether climbing together is
interesting to watch.

**Validation:**
- Self-contained:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1`
- Deferred: this item is the cycle's validation.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | SHR-1 | — |
| 2 | SHR-3, SHR-4, SHR-5 | the AI and its probe vs. the pool file and its probe vs. the battle scene |
| 3 | — | convergence review |
| 4 | SHR-6 | validation, standalone: acceptance is a judgement of look and feel |

## Deliberately excluded

- **Charges with owners**, where only whoever charged gets the bonus. Henri chose
  against it.
- **A limit on charges per round.** Measured first, then Henri decides.
- **New spells or ladders.** A Fire ladder, for example, needs spells whose names
  and meanings are Henri's. The backlog already asks for more ladders.
- **The legacy modes**, and `content/Monster.gd`.
