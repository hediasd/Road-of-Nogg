# Arc prototype: real spells and a spell window

2026-12-16. The arc battle prototype (`battle/arc_prototype/`) has a placeholder
Spell list: "one foe", "all foes" and "heal ally". The user ruled them out.
Every spell in Road of Nogg is canonical, so the prototype must use the real
ones. Its fighters become catalog monsters, each with its catalog elements and
spell sets. Its rules learn elements, race matchups, Resonance charge and
cooldowns. Choosing Spell opens a window with one tab per element set; each
tab lists that set's spells as a ladder, with pips that show the charge each
Level calls for. This cycle does not change the canonical runtime
(`BattleSimulator`), the catalogs, or any shared UI. It does not turn the
prototype into a grid battle.

## Outcome

- The eight prototype fighters are catalog monsters, each with the catalog
  monster's elements, race, kit and stats (scaled).
- Choosing Spell opens the spell window:
  - It keeps the "Spell" title tab the user liked.
  - A row of element tabs sits along its top, one per spell set. Each tab
    shows the element's catalog code and a 3-cell Resonance bar.
  - The body lists the selected set's spells, one full-width button per spell.
  - Each spell row shows charge pips in the element's colour:
    - Level I and unlevelled spells: no pips.
    - Level II: one pip. Level III: two. Level IV: three.
- Casting follows the canonical rules: Resonance charge, Level IV needing a
  full bar and emptying it, cooldowns, and race matchups (120% weak, 80%
  resisted).
- The enemy AI casts real spells too.

## Decisions and defaults

User decisions (2026-12-16):
- All Road of Nogg spells are canonical. The prototype uses the catalog
  (`data/spells.json`, `data/monsters.json`), never invented spells.
- **Charge pips:**
  - Count: none for Level I, then one, two, three for Levels II, III, IV.
  - Colour: the element's colour code.
  - Shape: the user's sketch, as round dots 8 art px across with no outline.
    One dot alone. Two on a diagonal: upper-right and lower-left, touching.
    Three in a triangle: one on top, two below.
- **Spell window shape:** one element tab per set, with one ladder per tab.
  It keeps the "Spell" title tab and the main menu's button style.
- **Main menu:** 2x3 in this order: Attack, Spell / Item, A / B, Run. Item,
  A, B and Run stay dim placeholders. Defend is not on the player's menu.

Defaults chosen by the plan author (state them in the commit; the user may
overrule):
- **Roster.** Each sprite gets a catalog monster:

  | Fighter | Sprite | Catalog monster | Elements |
  |---|---|---|---|
  | A1 | Katherine | Walker of the Woods | wood, wind |
  | A2 | Pot Girl | Healer Mage | light |
  | A3 | Hillslingon (32,80) | Polar Weather Wizard | ice |
  | A4 | Hillslingon (0,80) | Paper Cat | steel, fire |
  | B1 | Croak (0,0) | Lilypad Tender | water, wood |
  | B2 | Ice Golem | Snowzilla | ice |
  | B3 | Hillslingon (64,80) | Megidos | fire |
  | B4 | Croak (96,0) | Kraken Summoner | water, darkness |

  Walker of the Woods is on the player's team because its wood set is the
  catalog's only complete Level I–IV ladder. The labels A1–B4 stay as they
  are.
- **Element colours:** `BattleMeshFactory.elementColor()`, read only.
- **Element codes:** the catalog `CODE`s from `data/elements.json`.
- **Pips:** a lit pip is drawn in the element colour. Until the bar holds
  enough charge, the pip is the same colour at 35% brightness.
  - A Level IV row whose pips are not all lit is dim and cannot be chosen.
  - A row on cooldown is dim and shows the turns left at its right edge.
- **Two-element spells:** pips alternate between the two elements' colours.
  Example: Level III wood/wind draws its two pips as wood, then wind.
- **Basic Attack** stays, non-elemental, unaffected by matchups (canonical).
- **A set's home element**, which its tab shows, is the element every spell
  in the set shares.
  - If none is shared, it is the first element of the set's first spell.
    Walker of the Woods' first set (Stroll, Flourish, Insatiable Famine)
    breaks the catalog's set rule this way, and its tab is wind.
  - Its second set is all wood.
  - RSP-1 exposes the home element; it does not fix the catalog.

## Present-state facts an executing agent must not "fix"

- `ArcBattleRules.gd` is deliberately not `BattleSimulator`. Its header says
  so. Keep it a headless `RefCounted`: no nodes, no presentation imports.
  Reading the content-layer catalogs (`content/SpellReferences.gd`,
  `content/MonsterReferences.gd`, `content/RaceReferences.gd`,
  `content/Spell.gd`) is allowed; they are headless too.
- Only 33 of 68 catalog spells carry `SEQUENCE_LEVEL`. In the default roster,
  only the wood ladder (Gather, Thornlash, Bramble Crown, Roses at Summers End)
  and Stroll do. A spell with `SEQUENCE_LEVEL` 0 has no Level: no pips, and
  it never charges a bar (the canonical rule in `content/Monster.gd`). Do not
  invent Levels for it.
- Catalog damage is single digits and catalog HP is tens. The prototype shows
  HP in thousands for its damage numbers, so it scales the catalog numbers.
  The scale is the prototype's own default and is not a catalog change.
- The capture images change completely and the probe's menu checks change.
  Nobody should try to restore the old numbers.

## Items

### RSP-1 — Run the arc prototype's rules on catalog monsters and spells

**Model:** Opus 5 / GPT Sol

**Model rationale:** The canonical spell model is built for a grid, with
range, radius, height and status effects. This item has to fold it into a
gridless two-sided round without contradicting the canonical Resonance,
matchup and cooldown rules. It also has to pick a damage/HP scale that keeps
battles readable. That takes judgement in several places and defines the data
shape two later items build on.

**Depends on:** none.

**Touches:**
- `battle/arc_prototype/ArcBattleRules.gd`
- `checks/battle/probe_arc_spell_rules.gd` (new)
- `checks/manifests/arc_prototype.json`

**End state:**
- Rules build each fighter from a catalog monster name. The fighter gets the
  monster's race, elements, spell sets (in catalog order), and scaled HP, ATK
  and SPD. Presentation-only keys, such as texture, frame and label, pass
  through untouched.
- A spell is cast through the rules by name. Afterwards:
  - **Charge:** every Resonance bar it charges follows the canonical rule.
  - **Level IV:** it is refused unless all its bars are full, and it empties
    them.
  - **Cooldown:** it is counted in the caster's turns.
  - **Matchups:** damage applies the race multiplier per element
    (`RaceReferences.getDamageMultiplier`).
- Rules expose a read-only spell view per fighter for the presentation:
  - each set's home element and its current charge;
  - for each spell: name, elements, Level, cooldown left, whether it can be
    cast now, and its target kind.
- The AI picks among castable spells and Attack. It may still Defend.
- The old `ACTION_SPELL_ONE`, `ACTION_SPELL_ALL`, `ACTION_HEAL` and their
  labels are gone.
- The new headless probe `probe_arc_spell_rules.gd` prints
  `ARC_SPELL_RULES_OK` and is registered in `checks/manifests/arc_prototype.json`.
  It covers:
  - Walker of the Woods climbs wood 0→1→2→3 through Gather, Thornlash and
    Bramble Crown.
  - Roses at Summers End is refused below 3 charge, and empties the bar when
    cast at 3.
  - A cast out of order (Level III at charge 0) does not charge and does not
    reset.
  - A spell on cooldown is not castable.
  - A weak target takes 120% and a resisting one 80%.
  - The same seed replays the same battle.

**Implementation (brief):**
- **Mapping catalog targeting to a gridless round** is this item's call, and
  is the tension at its heart.
  - Starting point: `TARGET_TYPE` self, single and area map to the caster,
    one chosen fighter, and a whole side.
  - `HEALS` aims a spell at allies.
  - `SELF_RADIUS` > 0 may widen a self spell to the caster's side.
- Spells whose only effect is something the prototype does not model must
  still be castable and still charge. Examples: Stroll and Empower, which are
  buffs or status effects. The presentation needs an event to show, so add an
  event kind for a cast that changes no HP.
- Reuse the canonical charge logic rather than restating it if you can do so
  without pulling the grid in. `content/Monster.gd` lines ~150–190 implement
  it, and `simulation/CombatResolver.gd` shows how the runtime applies it. If
  you port it instead, say so and why.
- **Scale:** pick one HP/damage scale so a battle lasts roughly as many
  rounds as today, about 4–8. Record the numbers and the reasoning.
- Keep `act()` returning ordered events and keep the seeded `rng` as the only
  randomness.
- **Commit body:** the targeting map, the scale, what is reused against
  ported, every catalog field the rules ignore, and why.

**Risk:**
- The prototype scene still calls the old action constants until RSP-3
  lands. That breaks `probe_arc_prototype.gd` in between, which is expected
  inside this wave.
- Say so in the commit. Do not patch `ArcBattlePrototype.gd`: RSP-3 owns it.

**Validation:**
- Self-contained: `probe_arc_spell_rules.gd` passes (`ARC_SPELL_RULES_OK`).
  Command:
  `./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_arc_spell_rules.gd --rendering-method gl_compatibility --audio-driver Dummy`

### RSP-2 — Draw the spell window with element tabs, ladder rows and charge pips

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** The work is a single new drawing class. Its data
contract, layout numbers, pip shapes and colours are all fixed below, and its
pattern is copied from an existing sibling (`ArcActionMenu.gd`). Nothing in it
is left open.

**Depends on:** none. It draws from a plain data contract and does not read
the rules.

**Touches:**
- `battle/arc_prototype/hud/ArcSpellWindow.gd` (new)
- `checks/battle/capture_arc_spell_window.gd` (new)

**End state:**

1. **Base and API.**
   - `ArcSpellWindow.gd` extends `res://battle/arc_prototype/hud/ArcActionMenu.gd`.
   - It keeps that file's `pitch`, `pad`, `column_gap`, `cell_width`,
     `min_width`, `title`, `window_rect()`, `tab_rect()`, highlight bar and
     frame.
   - It adds `open_sets(sets: Array, set_index: int, row_index: int)`. Each
     entry of `sets` is a Dictionary with these keys:
     - `"element": String` (catalog key, e.g. `"wood"`)
     - `"code": String` (e.g. `"WO"`)
     - `"charge": int` (0–3)
     - `"spells": Array`. Each spell is a Dictionary with:
       - `"name": String`
       - `"elements": Array[String]`
       - `"level": int` (0–4)
       - `"cooldown": int` (turns left, 0 = ready)
       - `"castable": bool`
   - Navigation:
     - `move_set(d: int)` and `move(dx, dy)` both move across sets: `dx`
       changes set (clamped at the ends) and `dy` moves within the ladder.
     - `selected_set() -> int` and `selected_spell() -> Dictionary` report
       the selection.
     - `cell_at(point)` returns the row under a point; `tab_at(point)`
       returns the element tab under a point, or -1.
2. **Element tabs.**
   - The tabs sit in a row on the window's top edge, to the right of the
     "Spell" title tab, 2 art px apart.
   - Each tab is a MenuFull frame (`frame()`) holding:
     - the element code in INK;
     - 3 px to the right of the code, a 3-cell charge bar. Each cell is
       4x6 art px with a 1 px gap. Cells up to `charge` are filled in the
       element colour; the rest are filled `Color8(33, 33, 33)`.
   - The selected tab is drawn full tint. Other tabs are drawn with
     `INACTIVE_TINT`.
3. **Ladder rows.**
   - One button per spell, as in `ArcActionMenu`, with `columns = 1`.
   - The name is drawn at `GUTTER` from the button's left.
   - Pips are drawn inside the button's right end: 4 art px from its right
     edge, vertically centred.
   - Non-castable rows are drawn in DIM. A row with `cooldown > 0` draws
     that number in DIM, left of the pips, 3 px from them.
4. **Pips.**
   - A pip is an 8x8 disc with these row spans (x ranges per row, inclusive):

     | Row | Span |
     |---|---|
     | 0 | 2–5 |
     | 1 | 1–6 |
     | 2–5 | 0–7 |
     | 6 | 1–6 |
     | 7 | 2–5 |

   - Pip count: level 0 or 1 → none; 2 → one; 3 → two; 4 → three.
   - Layout, in a 14x14 box with x and y relative to its top-left:
     - One pip: (3, 3).
     - Two pips: (6, 0) and (0, 6).
     - Three pips: (3, 0), (0, 7) and (7, 7).
   - Colour: pip `i` takes `BattleMeshFactory.elementColor(elements[i % elements.size()])`.
   - Pips with index < `charge` are drawn at full colour. The rest are drawn
     at that colour multiplied by `Color(0.35, 0.35, 0.35)`. Here `charge`
     is the set's charge.
5. **Capture.** `capture_arc_spell_window.gd` renders the window alone into
   `battle_output/arc_spell_window/`, mirroring `checks/battle/capture_arc_hud.gd`.
   It uses a hand-built `sets` array: Walker of the Woods' two sets with charge
   0 and 2, and its real spell names and levels from `data/spells.json`. It
   writes `ladder_wood.png` and `ladder_wind.png`.

**Implementation:**
- Mirror `ArcActionMenu.gd` for structure, comments and drawing helpers.
  Override `_draw()` and the geometry as needed.
- Do not edit `ArcActionMenu.gd`, `ArcPixelDraw.gd` or any shared file: the
  window's own code holds everything new.
- Preload `res://battle/BattleMeshFactory.gd` and call its static
  `elementColor` only.

**Risk:**
- A long spell name could make the window too wide. "Roses at Summers End" is
  the longest in the default roster, at 20 characters, which is 160 art px.
- The window must still fit inside `SCREEN_MARGIN` on a 427-px-wide canvas.
  Check this in the capture.

**Validation:**
- Self-contained:
  - The capture runs and prints its marker.
  - Read both PNGs. Pip counts must match levels, the Level IV row must show
    three dark pips at charge 2, and the charge cells must match.
  - Record what you saw in the commit.
- Deferred: none beyond RSP-4.

### RSP-3 — Wire the real roster, the spell window and the AI into the prototype scene

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** This is integration against two committed contracts
(RSP-1's spell view, RSP-2's `open_sets`), with the roster table and the menu
behaviour fixed in this file. It is multi-file work with a stated end state,
and no design call is left.

**Depends on:** RSP-1, RSP-2.

**Touches:**
- `battle/arc_prototype/ArcBattlePrototype.gd`
- `checks/battle/probe_arc_prototype.gd`
- `checks/battle/capture_arc_hud.gd`

**End state:**
- **Roster.** `ROSTER` carries a `"monster"` name per fighter, exactly as in
  the Defaults table, and the rules build from it. Textures, frames and
  labels are unchanged.
- **Menu.** `MENU_ENTRIES` Spell opens an `ArcSpellWindow` in the place of
  the main menu. It is fed from the rules' spell view for the acting fighter,
  with title `"Spell"`. This replaces the current `_sub_menu` (an
  `ArcActionMenu` with columns 1) and its sub-list code paths.
- **Input in the spell window:**
  - Left and right change the element tab; up and down change the row.
  - Accept casts the spell if it is castable, and is ignored otherwise.
  - Clicking a tab selects it; clicking a castable row casts it.
  - Esc returns to the main menu.
- **Targeting** follows the spell's target kind from the rules:
  - a single spell asks for a target among the valid ones (cards come out
    as now);
  - a self or whole-side spell casts at once.
- **Prompt and help.** The prompt line reads
  `"%s: %s" % [caster label, spell name]`, plus `" on %s"` for a single
  target. The help text and file header describe the spell window.
- **Probe.** `probe_arc_prototype.gd` replaces its sub-list checks with these:
  - The spell window opens with one tab per set of the acting fighter.
  - It stays inside `SCREEN_MARGIN`.
  - Left and right change the set.
  - A non-castable row is not cast on accept.
  - Esc restores the main menu.
  - The probe prints `ARC_PROTOTYPE_OK`.
- **Capture.** `capture_arc_hud.gd` writes `spell.png` with A1 (Walker of
  the Woods) on its wood tab.

**Implementation:**
- Copy the structure of the current `_open_sub`, `_close_sub` and
  `_command_input` paths, switching `_sub_menu` to an `ArcSpellWindow`
  instance.
- Read hit-event elements from RSP-1's events, if it adds them, only to pass
  them through. Recolouring the damage numbers or VFX is out of scope.
- Do not edit `ArcBattleRules.gd`, `ArcSpellWindow.gd`, `ArcActionMenu.gd`,
  `ArcTeamCards.gd` or `ArcPixelDraw.gd`. If one of them needs a change,
  stop, commit `wip: RSP-3` and say what is needed.

**Risk:**
- The AI path calls `choose_ai` and `act`; a mismatch with RSP-1's signature
  stalls the battle.
- The probe's scene run covers this, so run it before committing.

**Validation:**
- Self-contained: `probe_arc_prototype.gd` and `probe_arc_spell_rules.gd`
  both pass. Command:
  `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter arc`
- Deferred: the spell window's look in the running scene, in RSP-4.

### RSP-4 — Validate the spell window and the real-spell battle

**Model:** Sonnet 5 / GPT Terra

**Model rationale:** The acceptance below is a literal checklist read off
captures, plus a scripted battle run. A fresh session that built none of the
items performs it. No design judgement is asked of it; look-and-feel
judgement goes to the user's playtest list.

**Depends on:** RSP-1, RSP-2, RSP-3.

**Touches:**
- none (records findings in its commit body only; commit with `--allow-empty`).

**End state:** a commit `Plan-Item: RSP-4` whose body records the revision
and every check below as pass or fail. A failure is fixed in this session
only if the fix lies within RSP-3's paths; otherwise it is reported.

**Implementation:** run the capture `checks/battle/capture_arc_hud.gd` and
`checks/battle/capture_arc_spell_window.gd`, read the PNGs, and check:
- **Tabs and pips:**
  - A1's spell window shows a wood tab and a wind tab, with codes WO and WI.
  - Pips: Gather none, Thornlash one, Bramble Crown two, Roses at Summers
    End three.
  - The pips are in wood green, dark until charged.
- **Margins:** every window, tab included, sits at least 8 art px from the
  screen edges.
- **Battle run:** an auto-battle (the `A` key path, `auto_team_a = true`, run
  to a winner) ends in a winner with no script errors. Damage events carry
  race multipliers.
- **Playtest list for the user**, in the commit body:
  - tab feel;
  - pip readability;
  - whether cooldown numbers read;
  - battle length;
  - the roster pairings.

**Risk:** none beyond reporting accurately.

**Validation:**
- Deferred: this item is the deferred check for RSP-2 and RSP-3.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | RSP-1, RSP-2 | rules and new probe vs. a new window class and its capture; no shared path |
| 2 | RSP-3 | prototype scene, its probe and capture; needs both contracts |
| 3 | RSP-4 | validation, alone, fresh session (appearance acceptance → standalone) |

Three implementation items: no convergence review is scheduled.

## Deliberately excluded

- **Item, A, B and Run** stay dim placeholders. Their meaning is the user's
  to define.
- **Spell descriptions.** The catalog `DESC` exists, but the window has no
  help line yet: how and where to show it is a later choice.
- **Spell VFX** in the prototype. Its hits keep the prototype's own feedback.
  `VFX` profiles are grid-battle effects and a shared compatibility surface.
- **Status effects and buffs.** They cast and charge but have no modelled
  effect.
- **Weak/resist markers on target cards** were suggested; they are not
  decided.
- **Defend on the player's menu.** Removed at the user's direction; the AI
  keeps it.
