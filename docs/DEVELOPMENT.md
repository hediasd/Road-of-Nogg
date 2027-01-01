# Development and Verification

Status: current for Godot 4.4 on Windows. Last verified: 2026-07-31.

This is the executable workflow reference. Start with a clean understanding of
the working tree, but preserve unrelated user changes.

## No test suite, but one command runs every probe

The previous test suite (unit/integration/scene tiers), the GUT addon, the
the former `run_godot_check.ps1` / `check_docs.ps1` runners, and the git
hooks that invoked them were all removed to be rebuilt fresh. What replaced
none of that is a suite: it is a sweep over the probes the cycles already
wrote.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter worldmap
```

If `Start-Process` reports duplicate `Path`/`PATH` keys on this Windows host,
normalize that variable in the current PowerShell process, then rerun the sweep:

```powershell
$pathValue = $env:Path
[Environment]::SetEnvironmentVariable('PATH', $null, 'Process')
[Environment]::SetEnvironmentVariable('Path', $pathValue, 'Process')
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1
```

`checks/run_probe_sweep.ps1` reads every manifest in
`checks/manifests/`, runs each registered probe through
`checks/run_probe.ps1` one at a time, prints a verdict line per
probe and ends with `PROBE_SWEEP_OK <passed>/<gated>` or
`PROBE_SWEEP_FAILED <n>`. A manifest entry names the probe, the exact marker it
prints on success, its timeout, whether a pass or a failure is expected, and
two flags:

- `"gate": false` — **quarantined**. It still runs and is still reported as
  `QUARANTINED-PASS` or `QUARANTINED-FAIL`, but it cannot fail the sweep. The
  `"note"` says why it was quarantined.
- `"renderer": true` — needs a real window, so by default the sweep lists it as
  `SKIP`. Add `-Renderer` to run those too, off the user's screen (see
  [Rendering without a window on screen](#rendering-without-a-window-on-screen)). Pair it with `-Filter` when you touch what they
  check, for example the world map:

  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter worldmap -Renderer
  ```

  Renderer probes run on the project's own renderer (Forward+). Never force
  `--rendering-method gl_compatibility` on them: the world map is only
  palette-exact on the project renderer, and its colour checks fail under
  Compatibility.

The sweep refuses to start if a registered script is missing or registered
twice. Run it with `-Filter` on your area when your item changes code a
registered probe loads, and in full in a cycle's last item. An item that adds a
probe registers it in a manifest in the same commit.

Registered probes are the only automated check that exists. Behaviour, feel and
appearance are still verified by launching the game.

`tools/demo_battle.gd` remains available as a manual, non-automated seeded
console battle. It now runs the same PARTY runtime the playable scene does,
from an authored CPU-vs-CPU scenario. Run it from the repository root through a
waited process and require its explicit `Battle complete` marker; a zero exit
code alone is not sufficient evidence on this Windows host. For anything where
you want to choose the scenario, the seed or the output, use the runners in the
next section instead — they supersede it.

The hex battle cycle also ships bounded headless probes under
`checks/battle/`, each run through `checks/run_probe.ps1` and
each requiring its own exact marker line. They are narrow checks of one item's
own logic, not a test suite and not visual acceptance.

Generated art must be imported before anything loads it. Use
`godot --headless --import --path .`; `--headless --editor --quit` does NOT
work, because `--quit` ends the run after one frame while the filesystem scan
is asynchronous, so it aborts partway and writes no `.import` file.

## Opening the map or the Lab with a double click

Two small EXEs in the project folder start Godot on one part of the game:

- `World Map.exe`: the desert world map, the scene the game opens on.
- `Debug Lab.exe`: the Lab, on the last setup used.

They run the project as it is on disk, so they always show the latest saved state
and are never exported again. They can be copied elsewhere on this machine, for
example to the desktop. They are not committed. This builds them, and is needed
again only when the project folder moved or `tools/launchers/` changed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/launchers/build.ps1
```

## Rendering without a window on screen

Anything that saves pictures needs a renderer, so `--headless` will not do. Run it
through the quiet launcher, which takes Godot's own arguments:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_stage.gd
```

It opens Godot on a Windows desktop that is never shown, so the run covers no
window, takes no keyboard focus and has no taskbar button, while the graphics
card renders as usual. It waits for Godot and returns its output and exit code.
After 600 seconds (`NOGG_QUIET_TIMEOUT` changes it) it stops Godot and returns
124. Stopping the launcher closes Godot too.

Many capture scripts draw into a `SubViewport` of their own, so the picture is not
cut to the size of the screen. Opened in the ordinary way, their window is plain
gray throughout: that is the empty window behind the picture, not a failure.

## Simulating battles headlessly, and recording them

The state-contract probe verifies disk persistence of mutable abilities, board
costs, large IDs and RNG state, then continues the restored battle through a
canonical command. Run it twice: the second invocation also reads the first
process's snapshot from battle_output/battles/ai_state_contract.json.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter state_contract
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter forecast
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter rewind
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter replay
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter spatial_cost
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter candidates
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter danger
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter side_policy
```

Active hex state and replay snapshots use version 8. Version 7 state can be
loaded with catalog-restored abilities, but old numeric RNG files cannot prove
lossless continuation. Version 7 replay envelopes fail with an explicit
unsupported-version result.

The forecast probe checks isolated canonical resolution, area damage, damage
reversal, reactive fizzle, stable policy samples and history-copy cost. The
forecast probe also compares a random-consuming sample with its prior-process
artifact on a second run. The
rewind probe restores the same side twice, checks allocator/RNG recovery,
round-trips the branch replay through JSON and finds a deliberately tampered
operation by index. These are technical contracts; interactive rewind UI and
player-facing cost have not been implemented.

The spatial cost probe checks that cached ray geometry is pure and bounded, and
that weighted reachability and A* agree with an exhaustive oracle on a board
wider than the correctness fixture's. It prints `AI_SPATIAL_COST` lines with the
workload it measured; those numbers are observations of the host that ran them,
never pass conditions. Line-of-sight rules are asserted by `-Filter spatial`
against hand-derived cases in `checks/fixtures/los_golden.json`
and a second corner-walking oracle, not against captured output.

The candidates probe checks the separated decision stream: complete legal
enumeration against an independent cell-by-cell sweep of the resolvers, one
shared context that stops answering when the board moves or the timeline
branches, collapse that merges only indistinguishable candidates, a cap that
cannot starve an action class, unknown policy ids refused, and sampling coverage
by class. It also replays the frozen decisions of the shipped side policy from
`checks/fixtures/legacy_decisions.json`. **A failure there means CPU
behaviour moved.** If that was deliberate, regenerate the fixture in the same
commit and say why; if it was not, it is the finding.

### Watching the CPU play

The probes prove the policy decides the same thing however it is sliced and that
a restore rebuilds the board. Neither can say whether a side turn *reads* right.
This needs a renderer, so it is not in the sweep -- run it without `--headless`:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script tools/capture_ai_session.gd
```

It plays a real battle, saves frames to `battle_output/ai_session/`, performs one
technical restore once there is real work to abandon so the rebuild can be seen,
and prints its frame timings. **Treat those timings as the renderer's, not the
AI's** -- on a machine without a GPU they measure software rasterisation. The
AI's own per-frame cost is in
[docs/sketches/2026-09-22-side-turn-restore-and-frame-cost.html](sketches/2026-09-22-side-turn-restore-and-frame-cost.html).

### Policy experiments

A declared experiment runs from a manifest on independent process workers:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/run_policy_tournament.ps1 -Manifest checks/fixtures/tournament_smoke.json -Output battle_output/tournaments/smoke
```

For the exploratory mirrored evaluation, use the committed six-fixture manifest:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/run_policy_tournament.ps1 -Manifest checks/fixtures/evaluation_mirrors_v2.json -Output battle_output/tournaments/pef_v2 -Workers 3
```

It schedules 72 matches: A/A and B/B kits on three existing maps, at six
seeds with both policy assignments. All cases are inspected development data;
the run has no holdout and cannot establish a general policy-strength claim.

Add `-Resume` to finish an interrupted run, `-Workers <n>` to override the
manifest's worker count and `-TimeoutSeconds <n>` its watchdog. Output lands in
the given directory: one `shard_NN.jsonl` per worker, merged into
`results.jsonl` in canonical match order, with `summary.json` beside it and
worker logs under `logs/`.

The manifest names the scenarios, seeds, both policies and the side assignment,
and declares budgets and acceptance criteria **before** any result exists. An
unknown policy id is refused rather than defaulted. Each row carries the
manifest identity and a hash of the simulation and content that produced it, so
an experiment launched from a tree somebody is editing cannot silently mix two
programs.

Three distinctions the runner keeps, because collapsing any of them biases a
win rate: a **match id** names work and an **attempt id** names one try at it,
so a resume neither loses a retried match nor counts it twice; **timing and host
data** live in `telemetry` outside the deterministic result bytes, so a slow
machine cannot make a run look irreproducible; and an **infrastructure failure**
-- a crash or a watchdog kill -- is recorded as itself and stays visible after a
successful retry, never filed as a loss.

A worker killed mid-write leaves an unterminated final line. That line is
dropped on read and the shard is rewritten before anything is appended, because
appending to it would weld the next row onto the broken one. Verified: one
worker and three workers produce byte-identical deterministic results, and a run
interrupted after two of four matches and resumed reproduces the uninterrupted
bytes exactly.

Analysis reads the merged rows and writes three files beside them:

```powershell
./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://tools/analyze_policy_tournament.gd -- --manifest=res://checks/fixtures/evaluation_mirrors_v2.json --results=res://battle_output/tournaments/pef_v2
```

Wait for `POLICY_ANALYSIS_OK` before reading `analysis.json` for machines,
`matches.csv` for a spreadsheet, or `report.md` for a person. The report is
built to be hard to over-read. **The sample unit is the
position, not the match:** one scenario at one seed played with the sides
swapped is a single paired comparison, so eight matches over four positions are
four units and not eight. Positions the policies split -- each winning from side
one -- carry no information about which is better and are excluded from the
tally rather than counted as halves. Below the manifest's declared minimum of
decisive positions no interval is printed at all, because a range that wide gets
read as an estimate anyway.

Round-cap finishes stay out of the strength tally; they measure pacing and the
cap. Infrastructure failures are counted against every scheduled match, so a run
that lost a third of its matches cannot look clean over the survivors. Every
report lists what its data cannot support, and names representative losses with
the command to reproduce them.

Two runners under `tools/`. Both write to `battle_output/` at the
project root by default: single battles under `battle_output/battles/`,
championships under `battle_output/championships/`. See the next section.

One battle, both outputs — the readable log and the machine record:

```powershell
./Godot_v4.4-stable_win64.exe --headless --path . --script tools/run_battle.gd -- res://data/scenarios/proving_ground_cpu_cpu.json 7
```

Many seeds into one corpus plus a run summary:

```powershell
./Godot_v4.4-stable_win64.exe --headless --path . --script tools/run_championship.gd -- res://data/scenarios/proving_ground_cpu_cpu.json 1000 8
```

The corpus is **JSONL, one battle per line**, written by `BattleRecordAdapter`.
A single battle is simply a one-line file, so there is one schema rather than
two. Each line carries the identity needed to tie it back to what produced it
(scenario, map id and revision, map source fingerprint, content fingerprint,
seed, engine), the board (every valid cell's terrain and height, plus the
terrain table), the parties as deployed, a `roster` of what each monster is
(level, speed, luck, race, elements, passives with their parameters, and every
spell's range, area, damage, cooldown and effects), which brain drove each
member, every decision, and the outcome. The outcome's `end_reason` is
`elimination` or `round_limit_survivor_count`; the second is a tally at the
round cap, not a result, and a scorer should treat it that way.

**The round cap counts whole rounds** (30 in both runners). The last round
plays to its end, so every party still standing has activated the same number
of times. At the cap the team with more monsters on the board wins; **a tie is
a draw**, recorded as `winner_team` 0 with `draw: true`. Team ids start at 1,
so 0 never names a team; it is also what an elimination with nobody left
returns. Records before version 3 were scored differently: the cap stopped
after the first party of the last round, and a tie went to the first-listed
team. The CPU brains also changed with version 3: a heal counts only when its
target could fall before acting again, and a harmful effect a spell puts on its
caster's own side counts as a cost. Do not pool version 2 records with
version 3 ones.

A decision answers four questions: what the actor saw (`observation`, including
each monster's effects in full, its resonance, and whether it is `withdrawn` —
alive but off the board at (-1, -1) because its commander fell), what it could
legally have done (`legal` — reachable cells with costs, attackable positions,
and the actor's spell menu with cooldowns, indexed the way a command addresses
it; plus `eligible_members` and the round's `party_order`), what it did
(`chosen`, `result`), and what changed (`changed`, and `withdrawals` when the
decision killed a commander). Legal movement and attacks come from
`ReachQuery`, the same query the player's own overlay reads, so the corpus says
exactly what the game offered.

What a record does not carry: the legal *spell target cells* per destination
(derive them from the roster's spell ranges and the board), and the rule tables
the ruleset names, such as race-versus-element damage multipliers. The headless
loop always activates the first eligible member, so member choice in a corpus
is that rule, not a policy's decision.

**A scenario with a player-controlled party is refused**, because a console has
nobody to choose. Use the `_cpu_cpu` scenario of a pair.

**Records are deterministic**: two runs at one seed produce byte-identical
lines, asserted by `checks/battle/probe_battle_runner.gd`. The
championship *summary* deliberately is not — it carries wall-clock timings.
The summary tallies `winners` by team id, with draws under `"draw"` rather than
as a team `"0"`, and counts `end_reasons` beside it; each battle entry carries
its own `draw` and `end_reason`.

The championship flushes the corpus after every battle, so a run that dies
partway keeps every finished line.

**Seeds barely change a battle today.** The only random draw in the simulation
is the critical-hit roll, and the CPU brains are deterministic, so on a fixed
scenario most seeds replay the same fight. Twenty seeds on `hexmap_cpu_cpu`
gave one winner twenty times and five distinct decision sequences (record
version 2). Five seeds under version 3 gave one winner, one end reason and one
decision sequence; only a critical roll's damage differed. A corpus
that needs varied outcomes needs variety from somewhere else first.

**The variety comes from the brain, not the seed.** `--brain=<BrainName>`
replaces every unit's authored brain for that run, and `--brain-team=<teamID>`
limits the replacement to one side. Both runners take them, and the
championship puts the brain in the output file name so a random corpus and a
policy corpus can never be confused on disk.

```powershell
./Godot_v4.4-stable_win64.exe --headless --path . --script tools/run_championship.gd -- res://data/scenarios/proving_ground_cpu_cpu.json 1 100 --brain=RandomLegalBrain
```

`RandomLegalBrain` picks uniformly among the legal commands the evaluator
enumerates, with waiting added to the pool, and the side picks which unit acts
at random too. It is a **fuzzer, not an opponent**: it walks the branches a
scored policy never reaches — waiting with an enemy in reach, walking away,
casting from an odd tile — which is where a rules bug hides. A random battle at
one seed still replays byte for byte.

**Its draws come from a generator seeded out of the position** (battle seed,
unit, history length), never from `state.rng`. Deliberation is a pure query and
`StateRevision` counts `rng.state` as state, so drawing from the battle's own
generator made every deliberation stale, the side discarded the proposal, and
the unit waited instead. The first version of this brain played 24,000
consecutive waits and passed a fuzz probe that only checked that battles ended.
Assert the operation mix, not just termination.

Two more things to keep straight. A random run and a policy run diverge from
the first decision, so **their records must never be pooled**; the corpus names
each member's brain, so it always says which it is. And win rates against
random play measure nothing about balance, because a random policy loses to
every real one.

`checks/battle/probe_fuzz.gd` is the smoke-sized version: random play
across every CPU-vs-CPU scenario, asserting each battle ends by elimination or
at the cap, violates no invariant, replays identically at one seed, and differs
from the policy run. It also drives `undoMovePhase()` directly, which no CPU
path can reach.

Measured numbers worth knowing before planning a large run, on this host:

| Measure | `proving_ground_cpu_cpu` | `hexmap_cpu_cpu` |
|---|---|---|
| Time per battle | ~90 s (before FHB-12) | ~48 s at seed 14 after FHB-12 (was ~82 s just before it; 76–79 s over 5 seeds, v3; 79–135 s over 20 seeds, v2) |
| Record size per battle | — | ~200 KB raw, ~12 KB gzipped (v3, 8 rounds); ~330 KB raw, ~15 KB gzipped (v2) |

The time is CPU deliberation, not the recording or the rules. Profiling one
`hexmap` battle: 92.9 s of 93.2 s went to the brains choosing, 0.2 s to the
recorder, 0.1 s to resolving commands. Inside deliberation the cost is line of
sight, and most of it is the threat map, not `_emitSpell`: in the first 12
decisions at seed 14, 28.1 s of 33.0 s was the threat phase and 4.9 s the
actor's own spells. FHB-12 memoizes LoS for one deliberation, which took those
12 decisions to 19.1 s. What is left is mostly each distinct LoS check's hex
line geometry. A thousand battles is now about half a day of wall clock and
about 15 MB of gzipped corpus.

## Where battle output goes

**Every file a battle writes goes under `battle_output/` at the project root**,
and nowhere else. That covers the human log, the machine record, championship
corpora and summaries, the console demo's log, and anything the playable scene
writes about a battle in future. The folder is gitignored and carries a tracked
`.gdignore`, so Godot does not scan or import what lands there.

| Folder | Written by |
|---|---|
| `battle_output/battles/` | `run_battle.gd`: one record and one log per run |
| `battle_output/championships/` | `run_championship.gd`: one corpus and one summary per run |
| `battle_output/demo/` | `demo_battle.gd` |
| `battle_output/played/` | reserved for the playable scene |
| `battle_output/lab/` | the Lab: one folder of pictures per case, and `last.json`, the last setup used |
| `battle_output/lab/moments/` | F9 in a formation battle: one case per saved moment |

A new writer asks `battle/BattleOutputPaths.gd` for its path instead
of choosing one. An exported build cannot write to `res://`, so there the same
layout lives under `user://battle_output/`. Probe fixtures are not battle
output: they stay in memory or under `user://`.

## The Lab: looking at one thing of the formation battle or the world map

The Lab shows one reaction, spell or window without playing up to it. It runs
the game's own scenes, so what it shows is what the game shows. It has four
stations:

- **Reactions:** a hit, a miss, a fall or a push made by hand, or a real spell cast
  by the rules.
- **UI:** one window, or the battle stopped at a menu, an aim, the end screen and
  so on. The window states draw nothing of their own, so they follow the battle's
  windows as those change.
- **Moments:** a battle that was really played, put up again just before its last
  action.
- **World map:** the map, with a control for everything about how it is looked at:
  camera, round earth, sky, haze, light and blur.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1 -Case reactions_hit
powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1 -Case "reactions_*" -Shots
powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1 -List
```

The first opens it on the last setup used, the second on a case. `-Shots` renders
a case's pictures into `battle_output/lab/<case>/`, with all of them on
`sheet.png`, and quits; the same case gives the same files every time. `-List`
prints every case. Start it with the script or `Debug Lab.exe`, not from the editor: only then is
every frame 1/60 s of battle time.

| Key | Does |
|---|---|
| Space | play, pause |
| P | play again from the start |
| . | one frame forward, then paused |
| 1, 2, 3 | speed 0.1, 0.25, 1 |
| L | loop |
| Backspace | back to the start, paused |
| Page Up, Page Down | the case before, the next case |

Every other key and the mouse go to the battle. Saving `data/spells.json`,
`data/formation_spells.json` or `data/formation_pool.json` opens the case again
with the change. A file with a mistake is named on the panel until it is mended.

**To add a case,** put a file in `tools/lab/cases/`, named after its station. What
`setup` leaves out takes the field's default. The panel writes its present setup
to `battle_output/lab/last.json`, which can be copied and given a title.

```json
{"station": "reactions", "title": "Reactions: a hit", "view": [1280, 720],
 "setup": {"way": "hand", "event": "hit", "targets": ["B1"], "amount": 150},
 "shots": [0.0, 0.05, 0.13, 0.4]}
```

`shots` are seconds of battle time after the play began, 0.0 the state before it.
`-Shots` fails a case whose pictures all come before its first event: they show
nothing of it.

**To find a look for the world map,** open one of its cases and move the sliders. The
map changes while you drag them, and the mouse moves the camera as in the game, with
the sliders following. Numbers can be typed, a right click on a slider takes it back
to the game's value, and resting on a name tells what it does. Example: from
`worldmap_sunset_horizon`, moving Tilt from 32 to 60 flattens the earth and the sky is
gone; "Is round: Never" does it at any tilt.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1 -Case worldmap_sunset_horizon
```

What was changed is the `setup` in `battle_output/lab/last.json`. Copied into
`data/worldmap/view.json`, which has the same keys, it becomes the game's.

**To keep something seen while playing,** press F9 in a formation battle started
from the project. The prompt names the file, `moment_1` for the first, and it is
in `battle_output/lab/moments/`. Open it from the panel's list, where the saved
moments come after the kept cases, or by name:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/lab/lab.ps1 -Case moment_1
```

The rules replay the battle up to the last action and stop. Example: A2 casts Holy
Cross, the numbers look wrong, you press F9; the Lab opens with A2 about to cast,
and P plays the same cast with the same numbers as often as you like. "Stop before"
goes back to an earlier action, and "Then play" can let the battle go on by hand.
If a spell or a monster changed since, a replay that turns into another battle is
refused and says where it went differently.

`tools/lab/cases/moment_summon_and_fall.json` is such a moment, kept for good: a
summon stands and a fighter has fallen. A new rule can refuse its commands; then
`probe_lab.gd` says that it no longer opens. This plays that battle again and
records it anew:

```powershell
./Godot_v4.4-stable_win64.exe --headless --disable-crash-handler --path . --script res://checks/battle/probe_formation_battle.gd --rendering-method gl_compatibility --audio-driver Dummy -- --keep
```

**To add a station,** put a script in `tools/lab/stations/` that extends
`tools/lab/LabStation.gd`, which says what each function owes the Lab.
`ReactionsStation.gd` is one to copy from. The Lab finds both by itself. A station
that can change while it is open, as `WorldMapStation.gd` does, answers `adjust`.

`checks/battle/probe_lab.gd` plays every case there is, so a new one is checked
without being registered.

## Exporting a map's battle products without the editor

`tools/export_battle_products.gd` publishes an authored hex
map's battle products the same way the editor's own Export Battle action does,
without opening the editor:

```powershell
./Godot_v4.4-stable_win64.exe --headless --path . --script tools/export_battle_products.gd -- hexmap
```

The argument is a map id under `data/authored/<id>.noggmap.json` — the
versioned envelope format the editor's own Save/Save As write. It reads that
one format only; a pre-migration bare `.json` region such as `proving_ground`
predates the envelope and is out of scope for this script, the same as it is
for the editor's own Open dialog.

It runs `godot --headless --import --path .` itself between baking and
exporting, so the command above really is the whole thing — no separate import
step to remember. That nested pass logs its own `ERROR: Do not use progress
dialog...` lines to stderr; this is the same headless-import noise named above,
not a sign the export failed. Trust the exit code and the final
`HEX_EXPORT_OK <mapID>` line.

**Re-exporting an already-scenario'd map makes those scenarios stale.**
`BattleScenarioFactory` refuses to load a scenario whose recorded map
fingerprint no longer matches — correct behaviour, not a bug — and the command
prints a reminder naming every scenario under `data/scenarios` that
needs its `MAP` block updated to match.

`hexmap` itself no longer exports this way: its battlefield was derived from
its art before explicit tactical layers existed, so its source has no
`tactical` layer and the command refuses it. Its committed battle map is the
battlefield; only its scene can be rebuilt, with the tool below.

## Rebuilding the battle scenes

The visual scene of every battle map is committed under `scenes/generated/`.
`tools/export_battle_scenes.gd` rebuilds those scenes from each map's authored
source and committed bake. It never writes the battle map, so no scenario goes
stale. It reads both the envelope format and the legacy bare `.json` sources.

```powershell
./Godot_v4.4-stable_win64.exe --headless --path . --script tools/export_battle_scenes.gd
./Godot_v4.4-stable_win64.exe --headless --path . --script tools/export_battle_scenes.gd -- hexmap
```

With no argument it rebuilds every map that names a `VISUAL_SCENE_PATH`; with
map ids, only those. It needs no import pass, because the bakes are committed
and already imported. It ends with `HEX_SCENES_OK <count>`. Commit the
rewritten scenes with the change that caused them.
`checks/battle/probe_battle_scene_parity.gd` fails when a committed scene no
longer matches a rebuild.

## Seeing the world map

To look around yourself, open `scenes/WorldMapDebugScene.tscn`. Its header in
`worldmap/WorldMapDebugController.gd` lists the shortcuts and every
command-line option.

To get a picture without opening the editor, use `tools/capture_worldmap.gd`.
It opens that same debug scene, hides the panel and saves the window as a PNG,
so it takes every option the scene does (`--preset=`, `--region=`,
`--tile-grid`, and an override per framing key such as `--time_of_day=`,
`--cloud_count=` or `--clouds=off`):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script tools/capture_worldmap.gd -- --preset=closer --time_of_day=16 --out=debug/worldmap/captures/closer.png
```

Its own options are `--out=`, `--size=1280x720`, `--frames=`, `--show-hud` and
`--raw=` (the internal render buffer before upscaling). It needs a window, so
never pass `--headless`, and don't force `--rendering-method`: colours are only
exact on the project renderer. `debug/` is ignored by git, so captures there
are scratch.

## The world map

The game opens on `scenes/WorldMapScreen.tscn`, so F5 shows the map. Its probes
are headless:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter world_map
powershell -NoProfile -ExecutionPolicy Bypass -File checks/run_probe_sweep.ps1 -Filter embedded
```

`probe_world_map_layout` checks the layout and how the ground is put together,
and `probe_world_map_screen` checks the path, the buttons, the buildings, the plants and mountains, the
mouse, the round earth, and the battles the buttons open, in the real scene.
`probe_embedded_battle` proves the battle scene's embedding contract on its
own.

To get pictures of the map without opening a window, run the capture script; it
writes to `debug/wm_rework/`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/worldmap/capture_world_map_screen.gd
```

## Validation timing

AGENTS.md governs, and this section is subordinate to it. Plan files are frozen
once a cycle opens, so there is no "Resolution" field to update: an item's
evidence lives in its own commit body, ending with its `Plan-Item:` trailer.

Each item runs its OWN self-contained checks -- the ones its plan entry names --
before committing. What is deferred to the validation item is only what cannot
be established without launching the game: appearance, timing, feel, and
integration across subsystems. Deferring a check the item could have run itself
is not permitted.

The plan's final validation item launches the game once all implementation
items are committed. It exercises the combined affected paths, deduplicates
overlapping checks, fixes any integration defect it finds, and changes covered
items from pending validation to done. A narrow compile/load smoke probe is
allowed earlier only when a later item cannot safely proceed against code that
might not parse; it is not acceptance evidence.

A single-item plan performs its manual validation at the end of that item.

## Windows execution safeguards

These apply whenever you launch the bundled Godot binary or generate edits
through nested Windows tooling:

- Do not treat `$LASTEXITCODE` from a direct interactive launch of the bundled
  Windows Godot binary as completion evidence. The host can return before the
  detached process finishes. Wait for the exact process and require a known
  output/log marker.
- Run from the repository root and pass `--path .`; PowerShell argument handling
  can split absolute paths containing spaces.
- Godot writes logs and caches under AppData. If the sandbox reports AppData
  access failures or an access-violation exit, rerun the same bounded command
  with the required permission before diagnosing project code.
- Treat `--editor --quit` as an import diagnostic, not a runtime smoke test. It
  can hit progress-dialog or message-queue errors during import.
- If the patch helper reports an infrastructure error such as
  `windows sandbox failed: helper_unknown_error`, inspect the target immediately
  and stop retrying the same path. After confirming the file is unchanged, use
  one exact, asserted workspace-scoped replacement and review its focused diff.
- Do not generate a `git diff --no-index` patch against a temp file outside the
  repository on Windows: the diff can contain an absolute drive path that
  `git apply` rejects. Keep any fallback temp next to the target or avoid that
  route.
- Avoid inline source generation across JavaScript, PowerShell, and Python when
  the payload contains escape sequences. Outer layers can consume `\"`,
  `\n`, or `\t` before the inner language sees them. Prefer a short temporary
  helper file, single-quoted diagnostics, and character APIs such as
  `[char]10` / `chr(10)`.
- Force generated text to LF. PowerShell and Python on Windows can translate
  line endings to CRLF, which this repository's `git diff --check` reports as
  trailing whitespace. In Python, open with `newline=chr(10)`; in PowerShell,
  normalize before `WriteAllText`.
- Keep native process windows hidden unless the user needs to interact with
  them. Keep reusable logs in the temp directory rather than tracked source.
- Workspace edit permission does not imply permission for external executables
  or Git index writes; honor the permission boundary shown by the tool.

## Failure-triage order

1. Classify the failure as project code, sandbox/permission, process waiting,
   patch infrastructure, or multi-layer quoting before changing source.
2. Inspect the intended target and `git status`; do not assume a failed helper
   either changed nothing or completed successfully.
3. Change execution strategy once. Repeatedly trying equivalent patch/temp/
   launch variants creates more uncertainty than evidence.
4. After the environment is trustworthy, capture the originating parser/runtime
   error from Godot's output or AppData log and fix that exact defect.
5. Run the relevant validation only at the plan's final validation boundary.

## Implementation-item checkpoint

1. Run the item's own self-contained checks and record their results.
2. Inspect `git status` and the focused diff over the item's owned paths.
3. Run `git diff --check`.
4. Stage only task-owned files and commit the item, with implementation,
   assumptions found false, intentional exclusions, commands and results, and
   any deferred check in the body, ending with `Plan-Item: <id>`.

## Final validation checklist

1. Start from all implementation items committed and a clean working tree.
2. Launch the game through a bounded, waited process.
3. Exercise the union of affected behavior once, using integrated flows where
   possible.
4. Fix and rerun only the failed/relevant combined checks.
5. Run `git diff --check` and commit the validation evidence and fixes.
