# Formation battle UI pass

Opened 2026-12-21. Henri looked at the formation battle's captures (from the
`formation-battle` cycle, still open for its summon spells and its fresh-eyes
validation) and asked for changes to the team selection screen, the Options
window and the camera. He also asked for a review of all the UI built so far,
and to see some other fonts before choosing. This cycle does those things. It
does not touch the rules, the AI, summons or the arc prototype. The other
cycle's FRM-7 and FRM-8 still follow it.

## Outcome

- The team selection screen follows Henri's notes below, and captures show
  several candidate fonts for him to choose from. The font itself does not
  change in this cycle.
- The Options window has no pointer arrow; the chosen value of each row
  carries the menu's selection bar.
- The camera is much closer to the board.
- A written review of every formation UI screen exists, for Henri to pick
  fixes from.

## Henri's decisions (2026-12-21)

1. Text too long for its room is cut, ending in "...". After a while it
   scrolls slowly to show the rest of the text, up to its end. After another
   while it starts again from the beginning.
2. On the selection screen, a spell can be selected by left-clicking it. A
   small extra window then opens to the right of the spell with its details.
3. Remove "Archetype" from the selection screen. It is internal information.
4. Show LUCK as "LCK". Stats go in two columns, tighter, so the room that holds
   4 today can hold 8.
5. Henri does not like the font used for the name, spell names, race, family
   and similar text. He wants to see other options.
6. Chosen monsters lose their number badge. Instead, a light blue outline in
   the window frame's style is drawn over them.
7. The camera must be much closer to the board. His words: "Zoom a lot more on
   the plane, it's too far." This replaces the earlier "big enough" about
   fighter size.
8. On the Options window, the selection bar under the whole row makes no
   sense. Remove the pointer arrow, and put the selection bar on the chosen
   values instead.
9. Review all the UI built so far.

## Defaults chosen by the plan author (Henri may overrule)

- Cut-and-scroll timing: the cut holds 1.5 s, the text scrolls at
  20 design px/s, holds 1.5 s at its end, then returns to the start. On the
  selection screen it applies to every text that does not fit. Nothing outside
  the selection screen changes in this cycle; the review lists other places.
- The four stats shown stay ATK, DEF, SPD and LCK, laid out as two columns of
  four rows; the other four places stay empty until Henri says what goes there.
  `MOVE` and `JUMP` exist on `Monster` but mean nothing in this battle, so they
  are not shown.
- The spell's extra window shows what the battle's spell window shows: target,
  shape (the mini grid), reach, power, cooldown and description. A second
  click, a click elsewhere, Esc or right-click closes it.
- The chosen monsters' outline colour is the existing `MARK_FILL`
  (`Color8(110, 170, 255)`) of `FormationTeamSelect.gd`, drawn with
  `frame(rect, tint)` from `ArcPixelDraw.gd`.
- On the Options window, the focused row keeps its bright label and the other
  labels stay soft. Every row's chosen value carries the selection bar.

## Present-state facts an executing agent must not "fix"

- `battle/arc_prototype/` is a compatibility surface. Nothing in it is edited.
  New behaviour lives in the formation files, which may subclass or copy.
- Families show "TBC" where the catalog has none. That is correct.
- Use `preload`, not `class_name`: the headless class cache does not know new
  classes.
- The pixel HUD is 427x240 design px, scaled x3 at 1280x720 and x4 at
  1920x1080.
- `checks/battle/probe_ui_guardrails.gd` rules apply (see
  `docs/UI_DESIGN.md` §10c): margins, insets, unclipped text, game fonts only.
  A cut text ending in "..." is not clipped text.

## Items

### FUI-1 — Rework the team selection screen, and render font options

- **Model:** Opus 5 / GPT Sol
- **Model rationale:** layout judgement inside a 560-line pixel UI file (fitting
  eight stat places, an extra window beside a spell, a scrolling text that must
  stay crisp at x3 and x4) and choosing which fonts are worth showing Henri; no
  step-by-step answer exists to hand down.
- **Depends on:** nothing.
- **Touches:** `battle/formation/FormationTeamSelect.gd`,
  `battle/formation/FormationPool.gd`,
  `checks/battle/probe_formation_select.gd`,
  `checks/battle/capture_formation_select.gd`,
  `checks/manifests/formation_select.json`.
- **End state:** decisions 1 to 6 hold on the selection screen, with the
  defaults above. The public interface `FormationBattle.gd` uses (`confirmed`,
  `open`, `close`, `handle_input`, `chosen`, `cursor`, `is_on_start`,
  `refusal`, `cell_rect`) keeps its signatures. The capture also writes one
  image of the selection screen per candidate font into
  `battle_output/formation_select/fonts/`, plus one sheet putting them side by
  side, each labelled with the font's file name.
- **Implementation:** the problem is a status screen that has to fit more in
  the same room and read better. Decide how the eight stat places, the spell's
  extra window and the cut text sit. For fonts, look at every font in
  `assets/fonts/`, keep the pixel fonts that render crisply at a whole size
  fitting the screen's line height, and show the best six to ten in place of
  the font used now for names, spell names and race and family values. The font
  override exists only for the capture. The screen's real font does not change.
  Record in the commit body the size used for each candidate and why each
  rejected font was left out.
- **Risk:** scrolling text must move in whole design pixels, or it smears at
  x3/x4. The extra window must stay inside the screen margin for the rightmost
  spell.
- **Validation:**
  - Self-contained: `probe_formation_select.gd` extended to cover a spell click
    opening and closing the extra window, the cut text's "..." and its scroll
    returning to the start, no number badge, and LCK. The sweep
    `run_probe_sweep.ps1 -Filter formation` passes. `probe_ui_guardrails.gd`
    passes. Captures read by the item itself.
  - Deferred: Henri looks at the reworked screen and picks a font.

### FUI-2 — Options window: selection bar on the chosen values

- **Model:** Sonnet 5 / GPT Terra
- **Model rationale:** one 122-line file, an exact change to `_draw` and to
  widths, with a stated end state; no judgement beyond what is written here.
- **Depends on:** nothing.
- **Touches:** `battle/formation/FormationOptionsWindow.gd`.
- **End state:**
  - `_draw` no longer calls `pointer(...)` and no longer calls
    `_highlight(cell_rect(_index))`.
  - For every row, the chosen value's box `value_rect(row, _chosen[row])` gets
    `_highlight(box)`. The method comes from
    `battle/arc_prototype/hud/ArcActionMenu.gd:189`; call it, don't change it.
    The chosen value's text is `INK`; the others are `DIM`.
  - Row labels stay as now: `INK` for the focused row (`_index`), `SOFT` for the
    others.
  - The pointer's room is gone. `POINTER_W` and `POINTER_GAP` are removed.
    `_value_width` becomes the text width plus 2 × `VALUE_PAD`, with a new
    `const VALUE_PAD := 4`. The text is drawn `VALUE_PAD` px in from the box's
    left edge.
  - The header comment no longer mentions the pointer.
  - The public interface is unchanged: `open_rows`, `value`, `set_value`,
    `shift_value`, `cycle_value`, `value_at`, `value_rect`.
- **Must not:** edit any other file, including the arc prototype's menu or the
  battle scene, or change how input moves rows and values.
- **Validation:**
  - Self-contained, run from the repository root, and recorded in the commit
    body:
    - `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter formation_battle`
      prints `PROBE_SWEEP_OK`.
    - `./Godot_v4.4-stable_win64.exe --path . --script res://checks/battle/capture_formation_battle.gd`
      runs. Then read `battle_output/formation_battle/options.png`: no arrow,
      and a bar around "Manual" and around "Any".
    - `powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter ui_guardrails`
      passes, if that probe is registered.
  - The capture is only run, never edited; FUI-3 owns it. If FUI-3 has
    committed changes to it in the meantime, run whatever it now is.

### FUI-3 — Bring the camera much closer

- **Model:** Opus 5 / GPT Sol
- **Model rationale:** a framing decision across the stage and the scene. The
  first cycle chose its camera under a constraint Henri has now dropped. The
  replacement has to weigh closeness against aiming, the windows and the orbit,
  and it changes what two probes measure.
- **Depends on:** nothing.
- **Touches:** `battle/formation/FormationStage.gd`,
  `battle/formation/FormationBattle.gd`,
  `checks/battle/capture_formation_stage.gd`,
  `checks/battle/probe_formation_battle.gd`,
  `checks/battle/capture_formation_battle.gd`.
- **Context:** commit 95131ce records why the camera is where it is. The whole
  board had to fit between the prompt and the action menu, so sprites are
  about 70 px wide at 1280x720, against 110 in the arc battle. It also lists the
  angles tried and rejected. Henri now finds the board too far away (decision
  7). The board no longer has to be wholly visible at every moment.
- **The session's decision:** how close the camera comes, and what it does so
  the player still sees what matters. That might mean following the active
  fighter, framing the enemy side while aiming, or pulling back for a blow on
  many units; the session chooses. Invariants:
  - Every tile that can be chosen at a given moment is on screen and not
    under a window while it can be chosen.
  - The acting fighter and the units an action lands on are visible while it
    plays, and so are their damage numbers.
  - `tile_at` stays correct, and the orbit and lean still read as the arc
    prototype's.
  - The action window hides while a tile is being aimed.
- **Record in the commit body:** the framing chosen, what was tried and
  rejected, and the sprite width at 1280x720. Render two other distances worth
  offering Henri, with images under
  `battle_output/formation_stage/alternatives/`.
- **Validation:**
  - Self-contained: both capture scripts run. The stage capture's measurements
    are updated to the new invariants; old numbers such as "0 tiles left the
    screen" may legitimately change. `run_probe_sweep.ps1 -Filter formation`
    passes. Captures read by the item.
  - Deferred: Henri judges the closeness when he plays.

### FUI-4 — Review all formation UI

- **Model:** Opus 5 / GPT Sol
- **Model rationale:** a fresh-eyes judgement of look, readability and
  consistency across five screens, against the project's own UI rules.
- **Depends on:** nothing. It reviews the screens as they were before this
  cycle's changes, at commit 8f85f22.
- **Touches:** `docs/plans/reviews/formation-ui-review.md`.
- **Scope:** the team selection screen, the stage and its marks, the battle
  HUD (prompt, menu, feet bars, boards, damage numbers, Auto plate), the
  formation spell window, and the Options window. Use the captures in
  `battle_output/formation_select/`, `formation_stage/`, `formation_battle/`
  and `formation_spell_window/`. Rerun the capture scripts if a folder is
  missing. Also read the code, `docs/UI_DESIGN.md`, `docs/VFX_DESIGN.md` and
  this file.
- **Leave out:** anything Henri already asked for (decisions 1 to 8 above).
- **Output:** findings ranked by how much they hurt play. Each finding says the
  screen, what is wrong, the evidence (an image and where in it, or a file and
  line), and a suggested fix with its likely tier. Fixes are suggestions; this
  item changes no code. Names and wording are Henri's to choose: list them as
  questions, never invent replacements. Commit the review file alone.
- **Validation:** self-contained. Every finding cites evidence that exists.

## Waves

| Wave | Items | Why disjoint |
|------|-------|--------------|
| 1 | FUI-1, FUI-2, FUI-3, FUI-4 | selection screen and pool; Options window; stage and scene; one new review file. FUI-2 runs, but never writes, FUI-3's capture |

Convergence review: none, as a 4-item cycle. Validation is not folded,
because four sessions run. The deferred checks are Henri's own judgements of
look and font; the orchestrator reads every capture before showing him. No
separate validation item exists, because acceptance is Henri's choice and
FRM-8 of `formation-battle` later validates the whole battle with fresh eyes.
