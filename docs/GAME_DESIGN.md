# Game Design Baseline

Status: confirmed rules and approved first-playable direction as of 2026-09-07.
Creative details and balance values not recorded here still require user input.

The sections labeled **current square baseline** describe the implementation
being preserved for reference. The approved hex rules are the product direction;
they remain a target until the migration is implemented and validated.

## Approved initial hex battle target

Brigandine: The Legend of Forsena is the principal reference for commander-led
troops, grouped activation, hex battle layout, and commander-driven outcomes.
Brigandine: The Legend of Runersia also informs terrain and zone of control.
These sources guide the structure; the exact Road of Nogg rules below are the
approved project contract. See the [Forsena manual](https://www.videogamemanual.com/ps1/Brigandine%20-%20The%20Legend%20of%20Forsena%20%28USA%29.pdf)
and [Runersia game-system reference](https://brigandine.happinet-games.com/gamesystem/?lang=en).

### Sides, rounds, and unit actions

- A party has exactly one commander, a deterministic party ID, and zero or more
  other members. Initial test scenarios may designate existing monsters as
  commanders; the migration does not require new characters, names, classes,
  or artwork.
- Every surviving side receives one turn per round, in ascending deterministic
  team-ID order. Party commander level and SPD do not schedule turns.
- During its side turn, the player may select any living, non-withdrawn,
  unspent unit from any party on that team, in any order. Switching away from
  a unit that has not moved is free. Once a unit has moved, the player's next
  selection or click outside what it can still do ends its turn as a Wait.
  The simulator itself still accepts resuming a moved unit; the rule is the
  interactive controller's.
- Moving alone does not spend a unit. Its move may be undone until it acts,
  unless another unit now occupies the saved origin. Attack is legal after a
  move; magic is legal only before moving. Acting or **Wait** spends the unit,
  and a spent unit cannot move.
- **End turn** converts every remaining ready unit into Wait in deterministic
  unit-ID order. Dead or withdrawn units receive no action and no timing tick.
- Status durations, cooldowns, and end-turn passives advance once when their
  unit acts, waits, is skipped, or is consumed by End turn. An effect created
  during a side turn follows the same rule; one unit's action never advances
  another unit's clocks. Victory is checked after each fully resolved action
  and timing step, before another unit is selected.

Side turns remove SPD from scheduling entirely. A later balance decision may
give SPD another use, such as accuracy or evasion; no replacement benefit is
part of this change.

Examples make the scheduling edge cases explicit:

- Team 1 acts before Team 2 each round, regardless of commander or unit SPD.
- If unit 12 waits, unit 12 is spent while another ready unit remains
  selectable. If End turn is then chosen with units 9 and 20 ready, their
  waits resolve in ID order: 9, then 20.
- If only one ready unit remains, that unit may act or wait normally; resolving
  it ends the side turn exactly once.

### Defeat, withdrawal, and battle outcome

- Defeating an ordinary member does not end its party. Defeating a commander
  forces every surviving member of that party to withdraw; withdrawal does not
  kill those members.
- A team loses when all of its commanders are defeated or withdrawn. If one
  fully resolved effect removes every team's last commander simultaneously,
  the result is a draw.
- For example, defeating the last commander on Team 2 withdraws that
  commander's surviving members and ends the battle before another member is
  selected. If the same resolved effect also removes Team 1's last commander,
  neither side wins.

### Hex board, movement, and targeting

- The initial board permits one unit per valid flat-top hex. Occupied cells
  block both passage and stopping. Traversable terrain initially costs one
  movement point; obstacles and abyss remain blocked according to their terrain
  contracts. Integer height and JUMP limit traversal.
- The movement API is weighted even while production costs are uniform. It
  distinguishes traversal, stopping, cost, and movement termination so later
  terrain and movement types do not require replacement pathfinding.
- Zone of control is part of the first playable battle. Entering a hex adjacent
  to a living hostile unit ends the mover's movement.
- Range uses hex distance. A circle is a hex disc, and a minimum range cuts a
  ring from it. A cross is the center plus six axial rays. A line follows the
  selected axial direction and excludes the caster. Self-centered and passive
  radial effects use hex discs. Every existing area shape must receive a
  supported mapping or an explicit unsupported result; square geometry must not
  survive silently.
- Line of sight uses symmetric supercover. Intervening cells touched by the
  line can block it; source and target cells are excluded. A ray exactly on a
  cell edge or vertex includes every touched intervening cell, producing a
  conservative deterministic result rather than an angle-dependent gap.

### Square grid option

The same battle can be played on a square grid instead of hex: the same side
turns, commanders, withdrawal, HUD and AI, on the same map cells, heights and
terrain, read as square cells. Maps stay authored as hex; square reads their
stored cells column by column and row by row. Embedded road and world-map
battles stay hex.

- A cell has four neighbours, orthogonal only. Distance is `|dx| + |dy|`.
- Height, JUMP and terrain costs are unchanged. Entering a cell orthogonally
  adjacent to a living hostile ends movement. Melee needs orthogonal adjacency
  and keeps the height limit.
- Range uses square distance. A circle of radius r is the diamond of cells at
  most r steps away, and a minimum range cuts a ring from it as on hex. A cross
  is the centre plus four orthogonal rays. A line follows the orthogonal
  direction nearest the aimed cell (horizontal on an exact diagonal) and
  excludes the caster. Self-centred and passive radial effects use the same
  diamond.
- Line of sight is the same symmetric conservative supercover over square
  cells. A ray through a corner includes every cell meeting at that corner;
  source and target are excluded.
- Deployment cells come from the scenario unchanged.

### Presentation and deferred systems

The battlefield keeps the retro 2.5D direction with an oblique view over a
flat-top hex layout. Mouse remains the primary pointer. Keyboard and gamepad
navigation must reach all six neighbours under the camera transform. A
party/member display replaces the individual speed portrait rail.

The initial migration does not include voluntary retreat, command-radius
penalties, enclosure bonuses, allied pass-through, flying or aquatic traversal,
terrain defence/evasion, capture, resurrection, turn limits, reinforcements,
campaign consequences, or additional victory objectives. They are optional
follow-on systems rather than implied parts of the first playable.

### Commanding a member

A member's turn opens on its command menu rather than on a bare cursor. Every
aim is entered from that menu and cancelled back to it, so a key never means two
different things depending on state the player cannot see.

- **Move** and **Attack** begin an aim. Each spell the member can currently cast
  is its own row.
- **Undo move** appears while the move is still the only thing that has
  happened. It is offered exactly when the simulation would accept it.
- **End turn** closes the turn. Waiting consumes a member's turn exactly as
  acting does.

Move and action may happen in either order, and the menu offers whichever is
still unspent. A turn that has spent both closes on its own.

While aiming:

- Arrow keys or WASD step the cursor one hex. Direction is resolved against the
  camera as it currently sits, so "up-left" means the neighbour that is up and
  left on screen, at any rotation.
- Moving the mouse points the cursor at the cell under it. Clicking aims and
  confirms in one gesture.
- Enter or Space confirms the cursor's cell. Escape backs out to the menu.
- Q and E rotate the camera; the wheel zooms. These stay live during an aim.

**One cursor, and the last device to move it owns it.** Mouse and keyboard drive
the same cursor rather than each keeping its own, so there is exactly one
selected cell and a confirm can only mean that cell. Neither device locks the
other out: reaching for the mouse moves the cursor to what the mouse is over,
and a following arrow key steps from there instead of jumping back. Making one
device authoritative would leave the visible cursor and the device in the
player's hand disagreeing, which is worse than either occasionally moving the
other's selection.

Input reaches a unit only while the player's side turn is open.

## Current square baseline: battle format

- Battles use a square grid and currently support two teams.
- The first playable slice is fixed 4v4 with automatic deployment.
- Setup offers CPU vs CPU by default and Player vs CPU as the interactive mode.
  Team 1 is the player side in the first slice.
- Meadow is the default map. The animated sky background loads before the setup
  overlay so configuration never opens onto a blank scene.
- Duplicate monsters are allowed but should be discouraged by the UI.
- Seeded random team presets must be reproducible.

The detailed setup, dropdown, controller, and cursor contracts are in
[`ARCHITECTURE.md`](./ARCHITECTURE.md).

## Current square baseline: turn and victory flow

1. A round queues all living entities by speed, highest first. Equal-speed ties
   use deterministic entity ID order.
2. On a turn, an entity may move and then optionally attack, cast, or wait.
3. End-of-turn status/passive processing runs for the acting entity.
4. When the queue is empty, living entities are sorted again for a new round.
5. Battle ends when only one team has living entities.

CPU decisions and player input converge on the same validated
command contract. A controller proposes a command; the simulator validates,
executes, and records it.

**Approved CPU character.** A unit takes a trade when what it deals is worth
what the enemy can realistically answer with, so it will not spend half its
health to land a single point of damage. It will not move somewhere a realistic
reply would take it off the board, unless the action ends the battle or fells a
commander. It aims for the distance its own abilities work at rather than
charging blindly: a unit whose damage is a sword closes, one whose damage comes
from range holds that range, and neither has that preference typed in per role.
With two comparable options it takes the one that touches a commander, because
felling one withdraws a party, but it does not abandon position to hunt them. A
heal is worth casting only when it keeps somebody standing who would otherwise
fall; a heal that changes nobody's survival loses to attacking. These are
balance-facing choices, decided deliberately rather than falling out of weights;
the tuning that implements them lives in
[Nogg AI architecture](./AI_ARCHITECTURE.md).

## Current square baseline: actions

- **Move:** Orthogonal grid pathfinding, limited by MOVE.
- **Basic attack:** Always available, currently adjacent/melee and based on ATK.
- **Spell:** Uses a monster’s spell set with range, area, effect, and element.
- **Wait:** Completes a turn without an attack or spell.
- **Items and defend:** Future systems, not first-slice blockers.

The current basic damage floor is expressed as
`max(1, attacker.atk + action_power - target.def)`. Resolver-specific elemental,
passive, multi-hit, healing, and status behavior may modify the result.

## Current square baseline: board and terrain

- `TERRAIN_CLEAR`: walkable and does not block line of sight.
- `TERRAIN_OBSTACLE`: unwalkable and blocks line of sight.
- `TERRAIN_ABYSS`: unwalkable but does not block line of sight.
- Tile elevations are integers from 0 through 8. Cardinal movement costs one,
  and each step must remain within the acting monster's JUMP value.
- Basic melee requires cardinal adjacency and at most one elevation step.
  Spells define their own maximum height delta; bypassing LoS never bypasses it.
- Direct damage gains 10% from higher ground and loses 10% from lower ground,
  using deterministic integer rounding before target-side reductions.
- Meadow rises around its central pond, Crossroads has a raised central bridge,
  and Forest climbs toward a broad wooded center. All three profiles use
  symmetric elevation steps from 0 through 2 and remain traversable at JUMP 1.
- Facing, variable movement costs, special traversal, and manual deployment
  remain future extensions.

## Entities and elements

Entities have deterministic IDs and currently expose level, HP, ATK, DEF, SPD, MOVE, JUMP,
team, position, spell sets, passive data, and elemental affinities. Current
standard element keys are `fire`, `ice`, `wood`, `steel`, `darkness`, `light`,
`earth`, `water`, `thunder`, `wind`, and `none`.

A monster's race defines its elemental matchups. A resisted element deals 80% of
its damage and a weak element deals 120%; every other element is neutral at
100%. The multiplier applies to elemental damage only, so basic attacks are
unaffected. Race matchups are the only source of these multipliers.

### Level growth

A monster's HP, ATK and DEF grow with level by its catalog `*_GROWTH` values,
counted in hundredths per level above 1 and rounded down
(`MonsterStatCalculator.derive`). Every monster takes the default for its
archetype. The values were chosen as defaults on 2026-10-08 and can be
overruled; three levels come to roughly one default ascension step.

| Archetype | HP_GROWTH | ATK_GROWTH | DEF_GROWTH |
|---|---|---|---|
| defender | 400 | 34 | 67 |
| striker | 250 | 67 | 34 |
| controller | 300 | 50 | 50 |
| leader | 300 | 34 | 50 |

A level 4 striker therefore has +7 HP, +2 ATK and +1 DEF over its level 1
numbers. Level 1 numbers do not change.


### Taxonomy and Resonance

Playable monster definitions use `race -> family -> species`. Ascended entries
remain independently selectable when present and record their immediate
`ascends_from` relationship.

#### Default ascension step

A new ascension line starts from this default unless its design says
otherwise. Each stage keeps its predecessor's race, family, archetype and
brain, and its Level 1 stats rise by one step. Elements are not pinned
across stages: a later stage may add, drop, or swap an element when that is
the design (its kit and Resonance sets follow whatever elements it ends up
with). The Bigua line kept its elements because nothing called for a change,
not because the default requires it.

| Stat | Gain per stage |
|---|---|
| HP | +10 |
| ATK, DEF, LUCK | +1 each |
| SPD or MOVE | +1 to one of them, alternating between stages |

The kit carries over and may add at most one spell. The Bigua line (Lesser,
Sunshower, Suncrowned) is the reference. The earlier Paper Cat to Samarkand
Stalker step is larger and predates this default. Nothing enforces it
automatically.

Each monster owns a separate Resonance bar for each of its elements. Casting a
Level 1-3 spell raises that element's bar only when the spell level equals the
current charge plus one. Other casts do not reset progress. A Level 4 spell
requires three charge and depletes that element's bar when cast.

A spell with several elements resonates on all of them, each bar under the
same rule. A Level 1-3 cast raises every one of its bars that stands at the
spell level minus one; a Level 4 spell needs all of its bars full and depletes
each when cast. A spell's elements are always its damage lines' elements (see
[`SPELL_CATALOG_SCHEMA.md`](./SPELL_CATALOG_SCHEMA.md)). Unless the spell names
a single `RESONANCE_ELEMENT` (no spell does), those are exactly the bars it
charges.


A monster owns one to four spell sets. Each set has one home element and holds
at most one spell per Level from 1 through 4. Every spell in a set must include
the home element, either alone or alongside others: a light set may hold a
light/wood spell, but not a wood-only one. Every step of the ladder therefore
charges the home bar, so a set's Resonance climb always works. A multi-element
Level 4 spell still needs every one of its bars full, including bars its own
set never charges. A set does not have to fill every Level: partial sets are
legal, so a monster may cover any subset of the tiers it has been authored for.

#### Tier contract

Each Level has a fixed shape so the ladder does not drift as it is extended to
further elements. This is currently a design contract only — there is no
automated check enforcing it (see [`MONSTER_CATALOG_SCHEMA.md`](./MONSTER_CATALOG_SCHEMA.md)):

| Level | Role | Required shape |
|---|---|---|
| 1 | Setup | Targets the caster at range 0. Self-centred AOE allowed when explicitly defined. |
| 2 | Engage | Single-target, range 1 or greater. |
| 3 | Commit | Area spell, cooldown 3 or greater. |
| 4 | Ascension | Area spell, radius 2 or greater, cooldown 6 or greater. Requires three charge and empties the bar. |

Wood is the reference implementation and the only complete ladder today:
`Gather` → `Thornlash` → `Bramble Crown` → `Roses at Summers End`, carried by
`Walker of the Woods`. The remaining nine elements are authoring work against
this contract.
The highest charged element grants a non-stacking 10%, 20%, or 30% bonus to ATK
and DEF. A critical hit or elemental weakness removes at most one charge from the target per resolved action.

Critical hits scale with Luck: each point grants 1% critical chance, capped at 15%. A critical hit deals 1.25x damage.
When several bars tie, decay uses alphabetical element order for deterministic resolution.

**Formation battle.** Each team shares one bar per element. Any unit with that
element raises it, spends it and gets its bonus, summons included. Charges stay
when the unit that added them falls. One action costs a team at most one charge,
taken after the action. Cooldowns still belong to each monster. The other modes
keep a bar per monster.

### Implementation status

The rules above are the confirmed target design. Some are fully reachable
through normal play today; others are implemented and tested but cannot yet
be reached because the authored content doesn't exist. This table exists so
"documented" is never mistaken for "playable" — remove a row once its
corresponding content lands.

| Mechanic | Status | Why |
|---|---|---|
| Resonance charge to 1 (+10% ATK/DEF) | Live | Any monster with a Level 1 spell for an owned element can reach charge 1 in normal play. |
| Resonance tiers 2-3 (+20%/+30%) and Level 4 ascension | Partial | Reachable since 2026-07-28, but only through the Wood ladder on `Walker of the Woods` — the only complete Level 1-4 set in the catalog. The other nine elements still stop at charge 1. |
| Elemental weakness/critical Resonance decay | Live | Fires correctly whenever a charge exists to decay. |
| Critical hits | Live | Implemented and tested. Luck (range 2–10 across the roster) drives critical chance via `min(luck * 1%, 15%)`. |
| Level-based stat growth | Live | Since 2026-10-08 every monster carries its archetype's growth (see "Level growth"). Every scenario fields monsters at levels 1-4, so those battles are mixed-level. The standalone setup screen still cannot choose levels. |
| Race elemental resistance (±20%) | Live | Every monster now has a race, including the default preset, so a default CPU vs CPU battle exercises resistances and weakness-driven Resonance decay. |
| Resonance charge UI | Live | Docked status windows show each owned element's catalog code and a three-cell charge bar. In-world critical and weakness feedback remains deferred. |

## The road (first slice)

Status: built 2026-10-08 on placeholder content. **Every rule in this section
is a default chosen when it was built**, stated so it can be overruled. None is
a confirmed design decision yet. The constants named here live in
`road/RoadRules.gd`, and the road itself is `first_road` in `data/roads.json`.

The road connects battles into one journey on the world map. A company of
monsters walks a linear road of stops. Each stop is a hex battle against
authored enemy parties on a committed battle map. Winning the next stop opens
the one after it, a cleared stop can be fought again, and a loss or draw leaves
the company where it is. HP does not carry between battles and no monster is
lost for good. Progress is saved after every change and resumes when the road
is opened again.

**The field.** Up to four company monsters are fielded, as one party on team
1; one of them is its captain (the party commander), whose fall loses the
battle as in any battle. The player chooses both on the road screen.

**Belief.** The lore makes belief what lets a creature ascend, and the
player's attachment its catalyst. Belief therefore measures how much the
player leaned on a monster. A battle pays each fielded monster
`BELIEF_FIELDED` (1). It pays `BELIEF_STANDING` (1) more if the monster is
standing at the end, `BELIEF_PER_FELLED` (1) per enemy it felled, and
`BELIEF_PER_COMMANDER_FELLED` (2) more for each of those that was a commander.
On a win every fielded monster also earns `BELIEF_WIN` (1). A monster left out
earns nothing, and a battle left before its end pays nothing.

**Level.** Level comes from total Belief: reaching level L costs
`LEVEL_STEP × (L−1) × L / 2` (3, 9, 18, 30, 45, 63, 84, 108, 135), capped at
`LEVEL_CAP` (10). Level raises stats through the catalog's growth (see "Level
growth").

**Ascension.** A monster whose species has an ascended form (a catalog entry
whose `ASCENDS_FROM` names it) may ascend once its Belief reaches
`ASCENSION_BELIEF`: 18 for the first ascension and 63 for the second (the totals
for levels 4 and 7). Ascension is offered, never automatic. The monster becomes
the ascended species and keeps its Belief and level. The lore also names relics
and elemental dominance as conditions of ascension; neither is modelled yet.

**The first road's content**, all defaults: the company is Walker of the
Woods (captain), Lesser Bigua, Paper Cat, Healer Mage (fielded), Humility and
Kraken Summoner. The two ascension lines and the one complete Resonance ladder
are in it on purpose. The four stops alternate `proving_ground` and `hexmap`
with enemy levels 1 to 4, on the temp2 region beside its painted buildings.

**Not decided, and the user's to decide:** the road's name, its stops' names
(their `TITLE` fields read `TBC`), any story or place it represents, and
whether "Belief" is the word the player sees.

## Scalability constraints

- Simulation is headless and separate from presentation.
- Base reference data stays immutable during battle.
- Seeds, IDs, commands, effects, and state required for replay must remain
  serializable.
- Local Player vs Player, online play, inventory, and manual deployment follow
  the first Player vs CPU slice.

Comparative research is indexed in
[`references/tactical_rpg_turn_systems.md`](../references/tactical_rpg_turn_systems.md).
It informs design but does not override confirmed Road of Nogg decisions.
