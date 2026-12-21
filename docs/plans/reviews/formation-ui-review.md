# Formation battle UI review

Written 2026-12-21 for the formation UI pass (`docs/plans/formation-ui-pass.md`).
It reviews the screens as they stood at commit `8f85f22`, before that cycle's
changes. The images are the captures in `battle_output/` from that revision.
The code citations are `git show 8f85f22:<path>` line numbers.

Screens covered: team selection, the stage and its marks, the battle HUD
(prompt, menu, feet bars, boards, damage numbers, Auto plate), the formation
spell window, and Options.

What this review leaves out:

- Everything Henri already asked for in that cycle: the cut-and-scroll text,
  the spell details window, removing Archetype, LCK and the eight stat places,
  the font, the outline on chosen monsters, the closer camera, and the Options
  selection bar.
- Names and wording. Where wording looks like a problem, it is listed as a
  question at the end, with no replacement offered.

The findings are ranked by how much they hurt play. Each one has a suggested
fix and a likely tier. They are suggestions only: this review changes no code.
Three findings may change once the closer camera lands, and they say so.

---

## 1. While aiming, nothing shows how hard each unit will be hit

**Screen:** stage marks while aiming a spell.

**What is wrong:** the spell window's ledger shows the power and which foes are
weak (orange, up) or resist (blue, down). But the window closes as soon as
aiming starts. That is the moment the player picks which units to hit. During
aiming, every unit the blow lands on gets the same yellow arrow. A weak foe and
a resisting foe look the same, and there is no number and no sign of a kill.

**Evidence:**
- `battle_output/formation_battle/aim_big_cross.png`: four identical yellow
  arrows at about (577,105), (668,183), (718,200) and (783,135).
- `battle/formation/FormationBattle.gd:1079`: `_choose_action` calls
  `_close_windows()` before it aims.
- `battle/formation/FormationRules.gd:1214-1219`: the per-foe multipliers
  already exist, for the ledger.

**Suggested fix:** tint each landing arrow with the ledger's colours: orange for
weak, blue for resists, yellow for neutral. Further option: a small forecast
number above each arrow, or a mark when the blow would kill
(`docs/UI_DESIGN.md`, "The forecast says what it actually knows").

**Tier:** Sonnet 5 / GPT Terra for the arrow tint, since the data and colours
already exist. Opus 5 / GPT Sol if a forecast is added, because that needs a
read-only damage preview from the rules that must not change battle state.

## 2. Unit labels are used everywhere but shown almost nowhere

**Screen:** prompt, spell window ledger, stage.

**What is wrong:** the prompt ("A4: choose an action.", "Smoke Tower on B2, B1,
B3, B4.") and the ledger's weak and resist list ("▲B1 ▼B4") name units by
label. The only place a label appears is a raised board, and only one or two
boards are up at a time. Nothing on the stage tells the player which unit is
B1.

This is made worse by the fixed enemy side: two frogs (Lilypad Tender and
Kraken Summoner, both from `Croak.png`) and two pale golems (Snowzilla and
Megidos) that look almost the same. So "▲B1 ▼B4" cannot be acted on. Summons
add labels like "AS1".

**Evidence:**
- `battle_output/formation_battle/window.png`: "▲B1 ▼B4" at about
  (1075-1230, 655), with no B1 or B4 visible on the board.
- `battle_output/formation_stage/formation.png`: the enemy side's two look-alike
  pairs.
- `battle/formation/FormationBattle.gd:53-61` (`ENEMIES`).
- `battle/formation/FormationRules.gd:896` and `:1219` (summon labels, and
  matchups by label).

**Suggested fix:** either show each unit's label (or name) on the stage, for
example at the left end of its feet bar, or stop naming units by label in the
prompt and ledger. Which text to show is a question for Henri (see the
questions below). Finding 1's tinted arrows would also make the ledger list
less needed.

**Tier:** Sonnet 5 / GPT Terra once Henri has chosen the text.

## 3. Damage numbers collide in a blow on several units, and on repeated strikes

**Screen:** damage numbers.

**What is wrong:** numbers alternate between two heights by the order they
arrive (`nth % 2`). Neighbours in a shape can still land on the same height
and overlap. In the capture, two numbers merge into an unreadable "22351".

A unit's second strike lands over its first number while that number is still
hopping. The second number also sits over the body, where white digits on the
pale golem lose contrast.

**Evidence:**
- `battle_output/formation_battle/auto.png`: the numbers at about
  (400-525, 290-320) overlap each other and the sprite.
- `battle_output/formation_battle/strikes.png`: frame 4 (top right). "114"
  and "118" touch, and "118" sits on the golem's body.
- `battle/formation/FormationBattle.gd:444-449` (`_spawn_number`).

**Suggested fix:** within one blow, place each new number clear of the screen
rectangles of numbers still on screen. Nudge it sideways or upward, rather
than relying on parity. Only the placement in `_spawn_number` changes.
`effects/HopDamageNumber.gd` is a shared effect and stays as it is.

**Re-check after the closer camera:** the numbers are native-resolution UI and
do not grow with the camera, but the units will spread apart, so some
collisions may disappear on their own.

**Tier:** Sonnet 5 / GPT Terra, with the rule written into the item.

## 4. Feet bars draw over the fighters in front of them

**Screen:** stage, feet bars, active-fighter mark.

**What is wrong:** every feet bar draws above every sprite. A unit further back
has its bar drawn across the body of the unit in front. The active fighter's
two corner brackets sit under the bars and sprites and are mostly hidden. On a
full board the bars become a tangle.

**Evidence:**
- `battle_output/formation_stage/menu.png`: the redhead's bar crosses the
  Walker's body, and the Walker's bar covers the brackets, at about
  (455-520, 320-385).
- `battle_output/formation_battle/full_menu.png`: bars crossing sprites all
  over the enemy side.

**Suggested fix:** draw each bar in depth order with its unit, so a sprite in
front hides the bar behind it. Or keep bars on top but shorten them, and lift
the active fighter's brackets above the bars.

**Re-check after the closer camera:** the closer camera may fix most of this.

**Tier:** Opus 5 / GPT Sol. It is a layering decision across the stage and the
HUD canvas, and it must keep the feet bars readable when units overlap.

## 5. In the real battle, the live board shows through the selection screen

**Screen:** team selection.

**What is wrong:** the standalone captures use a flat green background. In the
battle scene, the selection screen opens over the live stage. Its window
bodies are translucent, so the board's tile lines and edges run behind the
spell names and stats. The standalone captures never show this.

**Evidence:**
- `battle_output/formation_battle/select.png`: board lines behind "Stroll",
  "Flourish", "Gather" and the stats, about (290-770, 230-520).
- Compare `battle_output/formation_select/walker.png`, the same screen on a
  flat background.

**Suggested fix:** while selection is open, dim the stage behind it (a dark
full-screen veil), or hide the stage. Also make the selection capture shoot
over the stage, so later reviews see what the player sees.

**Tier:** Sonnet 5 / GPT Terra.

## 6. Where a monster will stand is decided by a value the screen is about to hide

**Screen:** team selection.

**What is wrong:** a chosen monster's row is set by its archetype: strikers and
defenders go to the front, leaders and controllers to the back. Henri has
asked for Archetype to come off the screen. After that, the player has no way
to know who will stand in front, and no way to change it, until the battle
starts.

**Evidence:**
- `battle/formation/FormationPool.gd:27-30` (`FRONT_TILES`, `BACK_TILES`,
  `FRONT_ARCHETYPES`, `BACK_ARCHETYPES`).

**Suggested fix:** this is a design question for Henri (see the questions
below). Options: a small 3x5 formation preview on the selection screen showing
where each pick will stand, or a front/back mark on each chosen cell, or
letting the player place the team.

**Tier:** Opus 5 / GPT Sol. It is a design decision with layout judgement.

## 7. Pool sprites are shrunk by uneven amounts and lose pixels

**Screen:** team selection, the pool grid.

**What is wrong:** sprites bigger than 32 px are shrunk to fit with
nearest-neighbour at a non-whole ratio, such as 32/47. Some source rows and
columns are dropped and others kept, so outlines break and faces lose pixels.
The portrait, which uses a whole x2 scale, is clean. This breaks the project's
"always look like the pixel art" rule.

**Evidence:**
- `battle_output/formation_select/team.png`: the Healer Mage cell at about
  (1135-1235, 130-235). Its black outline has gaps when zoomed. Compare the
  Paper Cat beside it, which is 31 px and is not shrunk.
- Measured used-art sizes: Healer Mage 47x48 (scaled by 32/48), Snowzilla 44x48,
  both frogs 38x28, Walker 20x39. All of them are shrunk by uneven ratios.
- `battle/formation/FormationTeamSelect.gd:544-551` (`_fit`).

**Suggested fix:** shrink only by whole factors (halve a sprite that is over
32 px), or show the sprite at its own size and crop it like the portrait does.
The arena's own shrink is out of scope; this touches only the selection
screen's copy.

**Tier:** Sonnet 5 / GPT Terra.

## 8. The world boards are see-through, and sprites behind them cross their text

**Screen:** boards (hover, turn and target).

**What is wrong:** a raised board has a translucent body. A sprite standing
behind it shows through, across the label and the HP numbers.

**Evidence:**
- `battle_output/formation_battle/target.png`: the B2 board at about
  (700-880, 145-230), with a frog showing through behind "B2" and
  "1400/1400".

**Suggested fix:** give the formation's boards a more opaque body. The boards
come from `battle/arc_prototype/world/`, which is a compatibility surface, so
the change goes in the formation's own board subclass, not the prototype.

**Tier:** Sonnet 5 / GPT Terra.

## 9. The prompt plate changes width with every sentence

**Screen:** prompt.

**What is wrong:** the plate is sized to its text and centred. Its edges jump
with every message: about 555 px wide in one capture and 940 px in another.
On Auto it changes size every action. `docs/UI_DESIGN.md` §1 (trait 6) and
§4 ("size on open, then hold") ask for docked readouts that do not resize with
their content.

**Evidence:**
- `battle_output/formation_battle/menu.png` (plate x 360-915).
- `battle_output/formation_battle/options.png` (x 230-1050).
- `battle_output/formation_battle/over.png` (x 170-1110).
- `battle/arc_prototype/hud/ArcPromptPlate.gd:22-24`.

**Suggested fix:** give the formation battle a fixed-width prompt, as wide as
its longest sentence, in a formation-owned subclass or copy. The prompt
plate's file is in the arc prototype and stays untouched.

**Tier:** Sonnet 5 / GPT Terra.

## 10. The spell window's tab row has no plan for a large kit

**Screen:** formation spell window.

**What is wrong:** element tabs are laid side by side with nothing to stop them
at the screen edge. A kit with six or more element sets runs the last tab off
the screen.

No monster in today's pool does this: `probe_formation_battle.gd` section 7
checks every pool kit. The capture's injected test kit shows it, though, and
the first larger kit Henri adds will hit it.

**Evidence:**
- `battle_output/formation_battle/window.png`: the "EA" tab is cut by the
  right screen edge at about (1160-1280, 375-430).
- `checks/battle/capture_formation_battle.gd:100` gives the caster every test
  shape as extra spells.

**Suggested fix:** when the tabs do not fit, drop their charge cubes and show
codes only. If they still do not fit, page the tabs. Do this in
`FormationSpellWindow.gd`, not the arc window.

**Tier:** Sonnet 5 / GPT Terra once the rule is chosen.

## 11. The Options prompt explains Auto even while Manual is chosen

**Screen:** Options.

**What is wrong:** the prompt explains the focused row ("Auto: your team acts
on its own."), not the chosen value. With Manual chosen, the top of the screen
reads like a statement that Auto is on.

**Evidence:**
- `battle_output/formation_battle/options.png`: the prompt reads "Auto: ..."
  while "Manual" is chosen.
- `battle/formation/FormationBattle.gd:977` (`_explain_option`).

**Suggested fix:** the wording is Henri's (see the questions below). The
mechanical part is to make the line follow the row's chosen value, one line
per value.

**Tier:** Sonnet 5 / GPT Terra once the lines are chosen.

## 12. One key throws the battle away

**Screen:** battle input.

**What is wrong:** R returns to team selection at any moment, with no
confirmation, and A switches Auto. The only list of these keys is the F1 help
line, in the developer font. A stray R ends the battle.

**Evidence:**
- `battle/formation/FormationBattle.gd:1255-1266` (`_battle_key`).
- `:754` (the help text).

**Suggested fix:** ask before leaving, or move R behind a menu entry (Run
already exists, dimmed). Whether these shortcuts stay at all is a question for
Henri.

**Tier:** Sonnet 5 / GPT Terra.

## 13. The ledger's shape map is fixed in the enemy's direction

**Screen:** formation spell window, the mini grid.

**What is wrong:** the mini grid always draws the front row on the left, which
matches the enemy side, where the front faces left. A spell on the player's
own side shows its shape mirrored, because team A's front faces right. A
front-row heal would light the wrong column.

The orbit turns the board anyway, so this matters only for shapes that are not
the same front and back.

**Evidence:**
- `battle/formation/FormationSpellWindow.gd:72-77`.
- `battle_output/formation_stage/formation.png`: team A's front row, nearest
  the middle gap, is on its right.

**Suggested fix:** mirror the mini grid when the spell lands on the caster's
own side.

**Tier:** Sonnet 5 / GPT Terra.

## 14. Smaller things

- **Selection, cursor on Start:** the left half keeps describing the last
  monster, with no cell lit to say which one (`team.png`). Dim the left half,
  or keep a faint mark on that cell. Sonnet.
- **Battle menu:** Item and Run are always dimmed (`menu.png`). They take two
  of five places without ever working. Keep or hide? A question for Henri.
- **End of battle:** only the prompt line says who won ("Your team wins.
  Enter: choose a team."). There is no summary. Prompts also name keys only
  ("Enter", "Esc") although the mouse works too (`over.png`, `auto.png`).
  Opus if a result window is wanted. Sonnet for the hint wording once Henri
  picks it.
- **Spell window width:** the window is sized to the longest spell name, so its
  width and position change from caster to caster (`formation_spell_window/
  cross.png` against `square3.png`). This matters less than finding 9, since
  it changes only between turns.

## Notes on the evidence

Two captures show test setups, not real game states. Do not mistake them for
defects:

- `formation_battle/full_menu.png` shows a board reading "4424/2000". The
  capture sets each fighter's HP to `400 + 130 * id` after setting the maximum
  to 2000 (`capture_formation_battle.gd:159-161`). The boards do not clamp HP
  above the maximum, but the rules never produce it.
- `formation_battle/window.png` has seven tabs because of the injected test kit
  (finding 10). `formation_spell_window/cross.png` shows a Light spell under a
  "WO" tab, which is the same kind of test setup.

## Questions for Henri

1. Which name should units carry on the stage and in the prompt and ledger:
   the label (A1, B4), the monster's name, or both? See finding 2.
2. Should the selection screen show where each pick will stand, and should the
   player be able to change it? See finding 6.
3. What should the Options prompt say for each value, Manual and Auto, Any,
   Weakest and Strongest? See finding 11.
4. The element appears as a code and as a word on the same screen: "FI", "WO",
   "WI" on the plate, "Fire", "Wood" over the spell list. The elementless tab
   reads "NO". Is that wanted, or should one form be used throughout?
5. Should Item and Run stay on the menu, dimmed, until they do something?
6. Should R (back to team selection) and A (Auto) stay as single keys in the
   battle? See finding 12.
